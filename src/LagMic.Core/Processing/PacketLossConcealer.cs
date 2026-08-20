namespace LagMic.Core.Processing;

/// <summary>
/// Small, deterministic packet-loss concealer for canonical mono speech. It
/// extrapolates voiced audio at the detected pitch period, synthesizes shaped
/// noise for unvoiced audio, fades across consecutive lost 20 ms packets, and
/// merges decoded audio back in after the outage.
/// </summary>
internal sealed class PacketLossConcealer
{
    public const int PacketFrames = 960;

    private const int HistoryFrames = PacketFrames * 3;
    private const int AnalysisFrames = 480;
    private const int MinimumPitchFrames = 120;
    private const int MaximumPitchFrames = 720;
    private const int DefaultPitchFrames = 240;
    private const int DefaultRecoveryFrames = 240;
    private const int PitchOverlapFrames = 96;
    private const float FirstPacketDecayPerFrame = 0.999_913_2f;
    private const float BurstDecayPerFrame = 0.999_714_6f;
    private readonly float[] _history = new float[HistoryFrames];
    private int _historyWrite;
    private int _historyCount;
    private int _framesRemaining;
    private int _lossPosition;
    private int _recoveryFramesRemaining;
    private int _recoveryFramesTotal;
    private int _pitchPeriod = DefaultPitchFrames;
    private int _pitchOverlapFrames;
    private int _pitchPhase;
    private bool _voiced;
    private float _recentRms;
    private float _packetGain = 1f;
    private float _noiseState;
    private float _lastConcealed;
    private uint _randomState;

    public bool IsActive => _framesRemaining > 0 || _recoveryFramesRemaining > 0;

    public bool IsConcealing => _framesRemaining > 0;

    public void Reset(int seed)
    {
        Array.Clear(_history);
        _historyWrite = 0;
        _historyCount = 0;
        _framesRemaining = 0;
        _lossPosition = 0;
        _recoveryFramesRemaining = 0;
        _recoveryFramesTotal = 0;
        _pitchPeriod = DefaultPitchFrames;
        _pitchOverlapFrames = 0;
        _pitchPhase = 0;
        _voiced = false;
        _recentRms = 0f;
        _packetGain = 1f;
        _noiseState = 0f;
        _lastConcealed = 0f;
        _randomState = unchecked((uint)seed * 747_796_405u) + 2_891_336_453u;
    }

    public void Start(int requestedFrames)
    {
        var packetCount = Math.Max(1, (requestedFrames + PacketFrames - 1) / PacketFrames);
        var packetAlignedFrames = checked(packetCount * PacketFrames);
        if (_framesRemaining > 0)
        {
            _framesRemaining = Math.Max(_framesRemaining, packetAlignedFrames);
            return;
        }

        AnalyzeRecentSignal();
        _framesRemaining = packetAlignedFrames;
        _lossPosition = 0;
        _recoveryFramesRemaining = 0;
        _recoveryFramesTotal = 0;
        _pitchPhase = 0;
        _packetGain = 1f;
    }

    public void Release(int recoveryFrames = DefaultRecoveryFrames)
    {
        if (!IsActive)
        {
            return;
        }

        _framesRemaining = 0;
        _recoveryFramesTotal = Math.Max(1, recoveryFrames);
        _recoveryFramesRemaining = _recoveryFramesTotal;
    }

    public void Clear()
    {
        _historyWrite = 0;
        _historyCount = 0;
        _framesRemaining = 0;
        _recoveryFramesRemaining = 0;
        _recoveryFramesTotal = 0;
        _lossPosition = 0;
        _packetGain = 1f;
        _noiseState = 0f;
        _lastConcealed = 0f;
    }

    public float Process(float decodedSample)
    {
        if (_framesRemaining > 0)
        {
            var concealed = GenerateConcealedSample();
            _framesRemaining--;
            if (_framesRemaining == 0)
            {
                _recoveryFramesTotal = DefaultRecoveryFrames;
                _recoveryFramesRemaining = _recoveryFramesTotal;
            }

            _lastConcealed = concealed;
            return concealed;
        }

        if (_recoveryFramesRemaining > 0)
        {
            var concealed = GenerateConcealedSample(advancePacketDecay: false);
            var progress = (_recoveryFramesTotal - _recoveryFramesRemaining + 1f) /
                _recoveryFramesTotal;
            _recoveryFramesRemaining--;
            var merged = (concealed * (1f - progress)) + (decodedSample * progress);
            _lastConcealed = merged;
            return merged;
        }

        Observe(decodedSample);
        return decodedSample;
    }

    private void Observe(float sample)
    {
        _history[_historyWrite] = sample;
        _historyWrite++;
        if (_historyWrite == _history.Length)
        {
            _historyWrite = 0;
        }

        _historyCount = Math.Min(_historyCount + 1, _history.Length);
    }

    private void AnalyzeRecentSignal()
    {
        var rmsFrames = Math.Min(PacketFrames, _historyCount);
        var energy = 0d;
        for (var ago = 1; ago <= rmsFrames; ago++)
        {
            var sample = ReadAgo(ago);
            energy += sample * sample;
        }

        _recentRms = rmsFrames > 0 ? (float)Math.Sqrt(energy / rmsFrames) : 0f;
        _pitchPeriod = DefaultPitchFrames;
        _pitchOverlapFrames = 0;
        _voiced = false;
        if (_historyCount < AnalysisFrames + MinimumPitchFrames || _recentRms < 0.0001f)
        {
            return;
        }

        var maximumLag = Math.Min(MaximumPitchFrames, _historyCount - AnalysisFrames);
        var bestCorrelation = float.NegativeInfinity;
        var bestLag = DefaultPitchFrames;
        for (var lag = MinimumPitchFrames; lag <= maximumLag; lag += 2)
        {
            var dot = 0d;
            var currentEnergy = 0d;
            var delayedEnergy = 0d;
            for (var offset = 0; offset < AnalysisFrames; offset++)
            {
                var current = ReadAgo(AnalysisFrames - offset);
                var delayed = ReadAgo(AnalysisFrames - offset + lag);
                dot += current * delayed;
                currentEnergy += current * current;
                delayedEnergy += delayed * delayed;
            }

            var denominator = Math.Sqrt(currentEnergy * delayedEnergy) + 1e-12d;
            var correlation = (float)(dot / denominator);
            if (correlation > bestCorrelation)
            {
                bestCorrelation = correlation;
                bestLag = lag;
            }
        }

        _voiced = bestCorrelation >= 0.42f;
        if (_voiced)
        {
            _pitchOverlapFrames = Math.Min(PitchOverlapFrames, bestLag / 3);
            _pitchPeriod = Math.Min(_historyCount, bestLag + _pitchOverlapFrames);
        }
    }

    private float GenerateConcealedSample(bool advancePacketDecay = true)
    {
        if (advancePacketDecay)
        {
            _packetGain *= _lossPosition < PacketFrames
                ? FirstPacketDecayPerFrame
                : BurstDecayPerFrame;
        }

        var voiceGain = _packetGain;
        var whiteNoise = NextSignedRandom();
        _noiseState += 0.18f * (whiteNoise - _noiseState);

        float concealed;
        if (_voiced && _historyCount >= _pitchPeriod)
        {
            var pitched = ReadAgo(_pitchPeriod - _pitchPhase);
            var overlapFrames = _pitchOverlapFrames;
            if (overlapFrames > 1 && _pitchPhase >= _pitchPeriod - overlapFrames)
            {
                var overlapPhase = _pitchPhase - (_pitchPeriod - overlapFrames);
                var loopStart = ReadAgo(_pitchPeriod - overlapPhase);
                var mix = (overlapPhase + 1f) / overlapFrames;
                pitched = (pitched * (1f - mix)) + (loopStart * mix);
            }

            concealed = pitched * voiceGain;
            concealed += _noiseState * _recentRms * (0.018f + (0.08f * (1f - voiceGain)));
            _pitchPhase++;
            if (_pitchPhase >= _pitchPeriod)
            {
                // The overlap already emitted the beginning of the next pitch
                // period; continue after that region instead of replaying it.
                _pitchPhase = overlapFrames;
            }
        }
        else
        {
            var noiseGain = (0.72f * voiceGain) + 0.08f;
            concealed = _noiseState * _recentRms * noiseGain;
        }

        _lossPosition++;
        return float.IsFinite(concealed) ? Math.Clamp(concealed, -1f, 1f) : 0f;
    }

    private float ReadAgo(int framesAgo)
    {
        if (framesAgo <= 0 || framesAgo > _historyCount)
        {
            return 0f;
        }

        var index = _historyWrite - framesAgo;
        if (index < 0)
        {
            index += _history.Length;
        }

        return _history[index];
    }

    private float NextSignedRandom()
    {
        _randomState = (_randomState * 1_664_525u) + 1_013_904_223u;
        return (((_randomState >> 8) & 0x00FF_FFFFu) / 8_388_607.5f) - 1f;
    }
}
