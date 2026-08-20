using LagMic.Core.Audio;
using LagMic.Core.Network;

namespace LagMic.Core.Processing;

/// <summary>
/// Allocation-free, single-owner voice transport and network impairment simulator.
/// Construction, configuration publication, and metrics reads may occur off the audio
/// thread; <see cref="Process"/> owns all mutable DSP state.
/// </summary>
public sealed class LagSimulationEngine : IAudioProcessor
{
    public const int CanonicalSampleRate = 48_000;
    public const int QuantumFrames = 480;

    private const int MaximumCommandsPerQuantum = 32;
    private const int EditFadeFrames = 240;
    private const int TransportCrossfadeFrames = 96;
    private const int MinimumTransportEditFrames = 120;
    private const int MaximumTransportSkipFrames = 720;
    private const int TransportEditCooldownFrames = 4_800;
    private const float LimiterCeiling = 0.98f;
    private readonly int _maximumLatencyMs;
    private readonly AudioHistoryBuffer _history;
    private readonly SpscCommandQueue _commands;
    private ProcessingConfig _publishedConfig;
    private ProcessingConfig _activeConfig;
    private NetworkConditionModel _networkModel;
    private AudioFormat _format;
    private bool _runtimeLagEnabled;
    private bool _observedConfigEnabled;
    private int _returnToCleanRequested;
    private int _framesUntilPlan;
    private float _targetDelayFrames;
    private long _readCursor;
    private bool _readCursorInitialized;
    private long _transportHoldStart;
    private int _transportHoldLength;
    private int _transportHoldPhase;
    private int _transportHoldOverlapFrames;
    private int _transportHoldFramesRemaining;
    private int _transportHoldExitFramesRemaining;
    private long _transportSkipOldCursor;
    private int _transportSkipFadeFramesRemaining;
    private int _transportEditCooldown;
    private float _lastTransportSample;
    private TapMode _tapMode;
    private long _tapStart;
    private int _tapLength;
    private int _tapPhase;
    private int _tapFramesRemaining;
    private readonly PacketLossConcealer _packetLossConcealer;
    private int _pendingPacketLossFrames;
    private MuteEnvelope _cut;
    private float _qualityTarget;
    private float _quality;
    private float _lowPassState;
    private float _lowPassAlpha = 1f;
    private float _lowPassAlphaTarget = 1f;
    private float _wetMix;
    private float _limiterGain = 1f;
    private long _processedSamples;
    private long _historyUnderruns;
    private long _invalidInputSamples;
    private long _commandsRejected;
    private float _publishedDelayMs;
    private float _publishedInputPeak;
    private float _publishedOutputPeak;
    private int _publishedState;
    private bool _disposed;

    public LagSimulationEngine(
        ProcessingConfig? initialConfig = null,
        int maximumLatencyMs = 2_000,
        int commandCapacity = 64,
        int seed = 1)
    {
        if (maximumLatencyMs is < 0 or > 10_000)
        {
            throw new ArgumentOutOfRangeException(nameof(maximumLatencyMs));
        }

        _maximumLatencyMs = maximumLatencyMs;
        var delayFrames = checked((maximumLatencyMs * CanonicalSampleRate) / 1000);
        var replayGuardFrames = (5 * CanonicalSampleRate) + QuantumFrames + EditFadeFrames;
        _history = new AudioHistoryBuffer(checked(delayFrames + replayGuardFrames));
        _commands = new SpscCommandQueue(commandCapacity);
        _packetLossConcealer = new PacketLossConcealer();
        _publishedConfig = (initialConfig ?? ProcessingConfig.Default).Normalize(maximumLatencyMs);
        _activeConfig = _publishedConfig;
        _format = AudioFormat.Canonical;
        _networkModel = new NetworkConditionModel(CanonicalSampleRate, seed);
        Reset(_format, seed);
    }

    /// <summary>Validates and atomically publishes a new control-side snapshot.</summary>
    public void PublishConfig(ProcessingConfig config)
    {
        ArgumentNullException.ThrowIfNull(config);
        var normalized = config.Normalize(_maximumLatencyMs);
        Volatile.Write(ref _publishedConfig, normalized);
    }

    /// <summary>Queues a non-safety one-shot control command without blocking.</summary>
    public bool TryEnqueueCommand(ProcessingCommand command)
    {
        if (_commands.TryEnqueue(command))
        {
            return true;
        }

        Interlocked.Increment(ref _commandsRejected);
        return false;
    }

    /// <summary>
    /// Requests immediate clean routing. This safety action cannot be lost when the
    /// bounded regular command queue is full.
    /// </summary>
    public void RequestReturnToClean() => Interlocked.Exchange(ref _returnToCleanRequested, 1);

    public ProcessingMetrics GetMetrics() => new(
        Interlocked.Read(ref _processedSamples),
        (NetworkConditionState)Volatile.Read(ref _publishedState),
        Volatile.Read(ref _publishedDelayMs),
        Volatile.Read(ref _publishedInputPeak),
        Volatile.Read(ref _publishedOutputPeak),
        Interlocked.Read(ref _historyUnderruns),
        Interlocked.Read(ref _invalidInputSamples),
        Interlocked.Read(ref _commandsRejected));

    public void Reset(AudioFormat format, int seed)
    {
        ThrowIfDisposed();
        format.Validate();
        if (format != AudioFormat.Canonical)
        {
            throw new NotSupportedException("LagMic.Core accepts canonical 48 kHz mono audio only.");
        }

        _format = format;
        _history.ResetLogical();
        _commands.Clear();
        _networkModel.Reset(seed);
        _packetLossConcealer.Reset(seed ^ 0x504C_4301);
        _activeConfig = Volatile.Read(ref _publishedConfig);
        _observedConfigEnabled = _activeConfig.Enabled;
        _runtimeLagEnabled = _activeConfig.Enabled;
        _returnToCleanRequested = 0;
        _framesUntilPlan = 0;
        _targetDelayFrames = 0f;
        _readCursor = 0L;
        _readCursorInitialized = false;
        ClearActiveImpairments();
        _qualityTarget = 0f;
        _quality = 0f;
        _lowPassState = 0f;
        _lowPassAlpha = 1f;
        _lowPassAlphaTarget = 1f;
        _wetMix = _runtimeLagEnabled && _activeConfig.MasterIntensity > 0f ? 1f : 0f;
        _limiterGain = 1f;
        _processedSamples = 0;
        _historyUnderruns = 0;
        _invalidInputSamples = 0;
        _publishedDelayMs = 0f;
        _publishedInputPeak = 0f;
        _publishedOutputPeak = 0f;
        _publishedState = (int)NetworkConditionState.Good;
    }

    public void Process(
        ReadOnlySpan<float> input,
        Span<float> output,
        in ProcessingContext context)
    {
        ThrowIfDisposed();
        if (output.Length < input.Length)
        {
            throw new ArgumentException("The output span must be at least as long as the input span.", nameof(output));
        }

        if (context.SamplePosition < 0)
        {
            throw new ArgumentOutOfRangeException(nameof(context), "Sample position cannot be negative.");
        }

        if (context.IsInputDiscontinuous)
        {
            ReleaseTimelineEffects();
            _history.ResetLogical();
        }

        var inputPeak = 0f;
        var outputPeak = 0f;

        for (var index = 0; index < input.Length; index++)
        {
            if (_framesUntilPlan <= 0)
            {
                BeginQuantum();
            }

            var dry = input[index];
            if (!float.IsFinite(dry))
            {
                dry = 0f;
                _invalidInputSamples++;
            }

            inputPeak = Math.Max(inputPeak, MathF.Abs(dry));
            _history.Write(dry);

            var transported = ReadTransportSample();
            var selected = ReadTapSample(transported);
            var concealed = _packetLossConcealer.Process(selected);
            var impaired = ApplyQuality(concealed * _cut.NextGain());
            impaired = ApplyLimiter(impaired);

            var wetTarget = _runtimeLagEnabled && _activeConfig.MasterIntensity > 0f ? 1f : 0f;
            _wetMix = MoveTowards(_wetMix, wetTarget, 1f / EditFadeFrames);
            var mixed = (dry * (1f - _wetMix)) + (impaired * _wetMix);
            mixed = float.IsFinite(mixed) ? Math.Clamp(mixed, -1f, 1f) : 0f;
            output[index] = mixed;
            outputPeak = Math.Max(outputPeak, MathF.Abs(mixed));

            _framesUntilPlan--;
            _processedSamples++;
        }

        Volatile.Write(ref _publishedInputPeak, inputPeak);
        Volatile.Write(ref _publishedOutputPeak, outputPeak);
        Volatile.Write(ref _publishedDelayMs, EffectiveDelayFrames() * 1000f / _format.SampleRate);
        Volatile.Write(
            ref _publishedState,
            (int)(_runtimeLagEnabled ? _networkModel.State : NetworkConditionState.Good));
    }

    public void Dispose() => _disposed = true;

    private void BeginQuantum()
    {
        var latest = Volatile.Read(ref _publishedConfig);
        if (!ReferenceEquals(latest, _activeConfig))
        {
            _activeConfig = latest;
            if (_activeConfig.Enabled != _observedConfigEnabled)
            {
                _observedConfigEnabled = _activeConfig.Enabled;
                _runtimeLagEnabled = _activeConfig.Enabled;
                if (!_runtimeLagEnabled)
                {
                    ReleaseTimelineEffects();
                    _networkModel.ReturnToGood();
                }
            }
        }

        var commandCount = 0;
        while (commandCount < MaximumCommandsPerQuantum && _commands.TryDequeue(out var command))
        {
            ApplyCommand(command);
            commandCount++;
        }

        // Safety clean is applied after regular commands so queued severe/cut actions
        // can never override it in the same quantum.
        if (Interlocked.Exchange(ref _returnToCleanRequested, 0) != 0)
        {
            ReturnToClean();
            _commands.Clear();
        }

        var plan = _runtimeLagEnabled
            ? _networkModel.Advance(_activeConfig)
            : new NetworkFramePlan { State = NetworkConditionState.Good };
        _targetDelayFrames = _activeConfig.LatencyEnabled ? plan.TargetDelayFrames : 0f;
        _qualityTarget = _activeConfig.QualityLossEnabled ? plan.Quality : 0f;
        UpdateQualityTarget(_qualityTarget);
        ScheduleTransportEdit();

        if (_runtimeLagEnabled)
        {
            ApplyPlanEvents(plan);
            StartPendingPacketLossOnPacketBoundary();
        }

        _framesUntilPlan = QuantumFrames;
    }

    private void ApplyCommand(ProcessingCommand command)
    {
        switch (command.Type)
        {
            case ProcessingCommandType.ToggleLag:
                _runtimeLagEnabled = !_runtimeLagEnabled;
                if (!_runtimeLagEnabled)
                {
                    ReleaseTimelineEffects();
                    _networkModel.ReturnToGood();
                }

                break;
            case ProcessingCommandType.EnableLag:
                _runtimeLagEnabled = true;
                break;
            case ProcessingCommandType.DisableLag:
                _runtimeLagEnabled = false;
                ReleaseTimelineEffects();
                _networkModel.ReturnToGood();
                break;
            case ProcessingCommandType.TriggerSevereLag:
                _runtimeLagEnabled = true;
                _networkModel.ForceSevere();
                StartFreeze(MillisecondsToFrames(55), MillisecondsToFrames(280));
                SchedulePacketLoss(MillisecondsToFrames(80));
                break;
            case ProcessingCommandType.TriggerConnectionCut:
                _runtimeLagEnabled = true;
                _cut.Start(MillisecondsToFrames(_activeConfig.ConnectionCutMaxMs), EditFadeFrames);
                break;
        }
    }

    private void ApplyPlanEvents(in NetworkFramePlan plan)
    {
        if (plan.StartDropout)
        {
            SchedulePacketLoss(plan.DropoutFrames);
        }

        if (plan.StartCut && !_cut.IsActive)
        {
            _cut.Start(plan.CutFrames, EditFadeFrames);
        }

        if (plan.StartFreeze)
        {
            StartFreeze(plan.FreezeFragmentFrames, plan.FreezeDurationFrames);
        }
        else if (plan.StartStutter && _tapMode == TapMode.None)
        {
            StartStutter(plan.StutterFragmentFrames, plan.StutterRepeatCount);
        }
    }

    private void SchedulePacketLoss(int frames)
    {
        _pendingPacketLossFrames = Math.Max(_pendingPacketLossFrames, frames);
        StartPendingPacketLossOnPacketBoundary();
    }

    private void StartPendingPacketLossOnPacketBoundary()
    {
        if (_pendingPacketLossFrames <= 0)
        {
            return;
        }

        if ((_processedSamples % PacketLossConcealer.PacketFrames) == 0)
        {
            _packetLossConcealer.Start(_pendingPacketLossFrames);
            _pendingPacketLossFrames = 0;
        }
    }

    private float ReadTransportSample()
    {
        var newestPosition = _history.WritePosition - 1;
        if (!_readCursorInitialized)
        {
            _readCursor = Math.Max(
                _history.OldestPosition,
                newestPosition - (long)MathF.Round(_targetDelayFrames));
            _readCursorInitialized = true;
        }

        if (_transportEditCooldown > 0)
        {
            _transportEditCooldown--;
        }

        if (_transportHoldFramesRemaining > 0)
        {
            var held = ReadTransportLoopSample();
            _transportHoldFramesRemaining--;
            if (_transportHoldFramesRemaining == 0)
            {
                _transportHoldExitFramesRemaining = TransportCrossfadeFrames;
                _transportEditCooldown = TransportEditCooldownFrames;
            }

            _lastTransportSample = held;
            return held;
        }

        if (_transportHoldExitFramesRemaining > 0)
        {
            var loopSample = ReadTransportLoopSample();
            var mainSample = ReadMainTransportSample(newestPosition);
            var progress = TransportCrossfadeFrames - _transportHoldExitFramesRemaining + 1;
            var mix = progress / (float)TransportCrossfadeFrames;
            _transportHoldExitFramesRemaining--;
            var blended = (loopSample * (1f - mix)) + (mainSample * mix);
            _lastTransportSample = blended;
            return blended;
        }

        if (_transportSkipFadeFramesRemaining > 0)
        {
            var oldSample = ReadHistoryOrSilence(_transportSkipOldCursor++);
            var newSample = ReadMainTransportSample(newestPosition);
            var progress = TransportCrossfadeFrames - _transportSkipFadeFramesRemaining + 1;
            var mix = progress / (float)TransportCrossfadeFrames;
            _transportSkipFadeFramesRemaining--;
            var blended = (oldSample * (1f - mix)) + (newSample * mix);
            _lastTransportSample = blended;
            return blended;
        }

        var sample = ReadMainTransportSample(newestPosition);
        _lastTransportSample = sample;
        return sample;
    }

    private float ReadMainTransportSample(long newestPosition)
    {
        _readCursor = Math.Clamp(_readCursor, _history.OldestPosition, newestPosition);
        var sample = ReadHistoryOrSilence(_readCursor);
        if (_readCursor < newestPosition)
        {
            // Normal playout always advances by exactly one source sample. Delay is
            // edited only by packet-style holds and skips, never variable-rate audio.
            _readCursor++;
        }

        return sample;
    }

    private float ReadTransportLoopSample()
    {
        if (_transportHoldLength <= 0)
        {
            return _lastTransportSample;
        }

        var position = _transportHoldStart + _transportHoldPhase;
        var sample = ReadHistoryOrSilence(position);
        var crossfadeFrames = _transportHoldOverlapFrames;
        if (crossfadeFrames > 1 && _transportHoldPhase >= _transportHoldLength - crossfadeFrames)
        {
            var startPhase = _transportHoldPhase - (_transportHoldLength - crossfadeFrames);
            if (_history.TryRead(_transportHoldStart + startPhase, out var loopStart))
            {
                var mix = (startPhase + 1f) / crossfadeFrames;
                sample = (sample * (1f - mix)) + (loopStart * mix);
            }
        }

        _transportHoldPhase++;
        if (_transportHoldPhase >= _transportHoldLength)
        {
            _transportHoldPhase = crossfadeFrames;
        }

        return sample;
    }

    private float ReadHistoryOrSilence(long position)
    {
        if (_history.TryRead(position, out var sample))
        {
            return sample;
        }

        _historyUnderruns++;
        return 0f;
    }

    private void ScheduleTransportEdit()
    {
        if (!_readCursorInitialized ||
            _transportHoldFramesRemaining > 0 ||
            _transportHoldExitFramesRemaining > 0 ||
            _transportSkipFadeFramesRemaining > 0 ||
            _transportEditCooldown > 0 ||
            _history.WritePosition <= 0)
        {
            return;
        }

        var newestPosition = _history.WritePosition - 1;
        var currentDelay = Math.Max(0L, newestPosition - _readCursor);
        var desiredDelay = Math.Max(0L, (long)MathF.Round(_targetDelayFrames));
        var correction = desiredDelay - currentDelay;
        if (correction >= MinimumTransportEditFrames)
        {
            StartTransportHold((int)Math.Min(correction, int.MaxValue));
        }
        else if (correction <= -MinimumTransportEditFrames)
        {
            StartTransportSkip((int)Math.Min(-correction, MaximumTransportSkipFrames), newestPosition);
        }
    }

    private void StartTransportHold(int frames)
    {
        var available = (int)Math.Min(_readCursor - _history.OldestPosition + 1, int.MaxValue);
        if (available < 2)
        {
            return;
        }

        var pitchPeriod = FindTransportPitchPeriod(_readCursor);
        _transportHoldOverlapFrames = Math.Min(TransportCrossfadeFrames, pitchPeriod / 3);
        _transportHoldLength = Math.Clamp(pitchPeriod + _transportHoldOverlapFrames, 2, available);
        _transportHoldStart = _readCursor - _transportHoldLength + 1;
        _transportHoldPhase = 0;
        _transportHoldFramesRemaining = Math.Max(1, frames);
        _transportHoldExitFramesRemaining = 0;
    }

    private void StartTransportSkip(int frames, long newestPosition)
    {
        var maximumSkip = Math.Max(0L, newestPosition - _readCursor);
        var requestedSkip = (int)Math.Min(frames, maximumSkip);
        var pitchPeriod = FindTransportPitchPeriod(Math.Min(newestPosition, _readCursor + requestedSkip));
        var skip = Math.Min(requestedSkip, pitchPeriod);
        if (skip < MinimumTransportEditFrames)
        {
            return;
        }

        _transportSkipOldCursor = _readCursor;
        _readCursor += skip;
        _transportSkipFadeFramesRemaining = TransportCrossfadeFrames;
        _transportEditCooldown = TransportEditCooldownFrames;
    }

    private int FindTransportPitchPeriod(long endPosition)
    {
        const int analysisFrames = 480;
        const int minimumPitchFrames = 120;
        const int maximumPitchFrames = 720;
        var available = endPosition - _history.OldestPosition + 1;
        var maximumLag = (int)Math.Min(maximumPitchFrames, available - analysisFrames);
        if (maximumLag < minimumPitchFrames)
        {
            return Math.Min(analysisFrames, Math.Max(2, (int)available));
        }

        var bestLag = analysisFrames;
        var bestCorrelation = double.NegativeInfinity;
        for (var lag = minimumPitchFrames; lag <= maximumLag; lag += 2)
        {
            var dot = 0d;
            var currentEnergy = 0d;
            var delayedEnergy = 0d;
            for (var offset = 0; offset < analysisFrames; offset++)
            {
                if (!_history.TryRead(endPosition - offset, out var current) ||
                    !_history.TryRead(endPosition - offset - lag, out var delayed))
                {
                    continue;
                }

                dot += current * delayed;
                currentEnergy += current * current;
                delayedEnergy += delayed * delayed;
            }

            var correlation = dot / (Math.Sqrt(currentEnergy * delayedEnergy) + 1e-12d);
            if (correlation > bestCorrelation)
            {
                bestCorrelation = correlation;
                bestLag = lag;
            }
        }

        return bestLag;
    }

    private float ReadTapSample(float transportSample)
    {
        if (_tapMode == TapMode.None || _tapLength <= 0 || _tapFramesRemaining <= 0)
        {
            _tapMode = TapMode.None;
            return transportSample;
        }

        if (!_history.TryRead(_tapStart + _tapPhase, out var sample))
        {
            _tapMode = TapMode.None;
            _historyUnderruns++;
            return transportSample;
        }

        var crossfadeFrames = Math.Min(96, _tapLength / 3);
        if (crossfadeFrames > 1 && _tapPhase >= _tapLength - crossfadeFrames)
        {
            var startPhase = _tapPhase - (_tapLength - crossfadeFrames);
            if (_history.TryRead(_tapStart + startPhase, out var loopStart))
            {
                var mix = (startPhase + 1f) / crossfadeFrames;
                sample = (sample * (1f - mix)) + (loopStart * mix);
            }
        }

        _tapPhase++;
        _tapFramesRemaining--;
        if (_tapPhase >= _tapLength)
        {
            _tapPhase = 0;
        }

        if (_tapFramesRemaining <= 0)
        {
            _tapMode = TapMode.None;
        }

        return sample;
    }

    private void StartStutter(int fragmentFrames, int repeats)
    {
        var available = (int)Math.Min(_history.WritePosition - _history.OldestPosition, int.MaxValue);
        var length = Math.Clamp(fragmentFrames, 1, Math.Max(1, available));
        if (available < 2)
        {
            return;
        }

        _tapMode = TapMode.Stutter;
        _tapLength = length;
        _tapStart = _history.WritePosition - length;
        _tapPhase = 0;
        _tapFramesRemaining = checked(length * Math.Clamp(repeats, 1, 32));
    }

    private void StartFreeze(int fragmentFrames, int durationFrames)
    {
        var available = (int)Math.Min(_history.WritePosition - _history.OldestPosition, int.MaxValue);
        if (available < 2)
        {
            return;
        }

        _tapMode = TapMode.Freeze;
        _tapLength = Math.Clamp(fragmentFrames, 1, available);
        _tapStart = _history.WritePosition - _tapLength;
        _tapPhase = 0;
        _tapFramesRemaining = Math.Max(1, durationFrames);
    }

    private float ApplyQuality(float sample)
    {
        if (_qualityTarget <= 0f && _quality <= 0.00001f)
        {
            _quality = 0f;
            _lowPassState = sample;
            return sample;
        }

        _quality += (_qualityTarget - _quality) * 0.0015f;
        _lowPassAlpha += (_lowPassAlphaTarget - _lowPassAlpha) * 0.0015f;
        _lowPassState += _lowPassAlpha * (sample - _lowPassState);

        // Low-rate voice codecs primarily narrow the speech bandwidth. A
        // sample-hold/bit-crusher produces a robotic effect that is not how a
        // congested Opus/WebRTC call behaves.
        return _lowPassState;
    }

    private float ApplyLimiter(float sample)
    {
        var absolute = MathF.Abs(sample);
        if (absolute > 0f && (absolute * _limiterGain) > LimiterCeiling)
        {
            _limiterGain = LimiterCeiling / absolute;
        }
        else
        {
            _limiterGain += (1f - _limiterGain) * 0.0005f;
        }

        return Math.Clamp(sample * _limiterGain, -LimiterCeiling, LimiterCeiling);
    }

    private void UpdateQualityTarget(float quality)
    {
        var cutoff = 20_000f + ((3_200f - 20_000f) * quality);
        _lowPassAlphaTarget = 1f - MathF.Exp(-2f * MathF.PI * cutoff / _format.SampleRate);
    }

    private void ReturnToClean()
    {
        _runtimeLagEnabled = false;
        _networkModel.ReturnToGood();
        ClearActiveImpairments();
        _history.ResetLogical();
        _readCursorInitialized = false;
        _targetDelayFrames = 0f;
        _qualityTarget = 0f;
    }

    private void ReleaseTimelineEffects()
    {
        _tapMode = TapMode.None;
        _tapFramesRemaining = 0;
        _packetLossConcealer.Release(EditFadeFrames);
        _pendingPacketLossFrames = 0;
        _cut.Release(EditFadeFrames);
        _readCursorInitialized = false;
        ResetTransportEdits();
    }

    private void ClearActiveImpairments()
    {
        _tapMode = TapMode.None;
        _tapStart = 0;
        _tapLength = 0;
        _tapPhase = 0;
        _tapFramesRemaining = 0;
        _packetLossConcealer.Clear();
        _pendingPacketLossFrames = 0;
        _cut = default;
        ResetTransportEdits();
    }

    private void ResetTransportEdits()
    {
        _transportHoldStart = 0;
        _transportHoldLength = 0;
        _transportHoldPhase = 0;
        _transportHoldOverlapFrames = 0;
        _transportHoldFramesRemaining = 0;
        _transportHoldExitFramesRemaining = 0;
        _transportSkipOldCursor = 0;
        _transportSkipFadeFramesRemaining = 0;
        _transportEditCooldown = 0;
        _lastTransportSample = 0f;
    }

    private float EffectiveDelayFrames()
    {
        if (!_readCursorInitialized || _history.WritePosition <= 0)
        {
            return 0f;
        }

        return Math.Max(0L, (_history.WritePosition - 1) - _readCursor);
    }

    private int MillisecondsToFrames(int milliseconds) =>
        (int)Math.Clamp(((long)milliseconds * _format.SampleRate) / 1000L, 1L, int.MaxValue);

    private static float MoveTowards(float current, float target, float maximumDelta)
    {
        if (current < target)
        {
            return Math.Min(target, current + maximumDelta);
        }

        return Math.Max(target, current - maximumDelta);
    }

    private void ThrowIfDisposed()
    {
        ObjectDisposedException.ThrowIf(_disposed, this);
    }

    private enum TapMode
    {
        None,
        Stutter,
        Freeze,
    }

    private struct MuteEnvelope
    {
        private int _position;
        private int _totalFrames;
        private int _fadeFrames;
        private float _releaseGain;
        private float _releaseStep;
        private bool _releasing;

        public readonly bool IsActive => _position < _totalFrames || _releasing;

        public void Start(int totalFrames, int requestedFadeFrames)
        {
            _totalFrames = Math.Max(1, totalFrames);
            _fadeFrames = Math.Clamp(requestedFadeFrames, 1, Math.Max(1, _totalFrames / 2));
            _position = 0;
            _releaseGain = 0f;
            _releaseStep = 0f;
            _releasing = false;
        }

        public void Release(int fadeFrames)
        {
            if (!IsActive)
            {
                return;
            }

            _releaseGain = CurrentGain();
            _releaseStep = (1f - _releaseGain) / Math.Max(1, fadeFrames);
            _releasing = true;
            _position = _totalFrames;
        }

        public float NextGain()
        {
            if (_releasing)
            {
                _releaseGain = Math.Min(1f, _releaseGain + _releaseStep);
                if (_releaseGain >= 1f)
                {
                    _releasing = false;
                }

                return _releaseGain;
            }

            var gain = CurrentGain();
            if (_position < _totalFrames)
            {
                _position++;
            }

            return gain;
        }

        private readonly float CurrentGain()
        {
            if (_position >= _totalFrames)
            {
                return 1f;
            }

            if (_position < _fadeFrames)
            {
                return Math.Clamp(1f - ((_position + 1f) / _fadeFrames), 0f, 1f);
            }

            var releaseStart = _totalFrames - _fadeFrames;
            if (_position >= releaseStart)
            {
                return Math.Clamp((_position - releaseStart + 1f) / _fadeFrames, 0f, 1f);
            }

            return 0f;
        }
    }
}
