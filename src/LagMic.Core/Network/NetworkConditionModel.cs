using LagMic.Core.Processing;

namespace LagMic.Core.Network;

internal sealed class NetworkConditionModel
{
    private const int QuantumFrames = 480;
    private readonly int _sampleRate;
    private DeterministicRandom _eventRandom;
    private DeterministicRandom _parameterRandom;
    private int _stateFramesRemaining;
    private float _jitterOffsetFrames;
    private int _latencySpikeFramesRemaining;
    private float _latencySpikeDelayFrames;
    private int _bufferBurstFramesRemaining;
    private float _bufferBurstDelayFrames;
    private bool _forceSevere;

    public NetworkConditionModel(int sampleRate, int seed)
    {
        _sampleRate = sampleRate;
        Reset(seed);
    }

    public NetworkConditionState State { get; private set; }

    public void Reset(int seed)
    {
        _eventRandom = new DeterministicRandom(seed);
        _parameterRandom = new DeterministicRandom(unchecked(seed * 397) ^ 0x51ED_270B);
        State = NetworkConditionState.Good;
        _stateFramesRemaining = SecondsToFrames(1.0f);
        _jitterOffsetFrames = 0f;
        _latencySpikeFramesRemaining = 0;
        _latencySpikeDelayFrames = 0f;
        _bufferBurstFramesRemaining = 0;
        _bufferBurstDelayFrames = 0f;
        _forceSevere = false;
    }

    public void ForceSevere() => _forceSevere = true;

    public void ReturnToGood()
    {
        State = NetworkConditionState.Good;
        _stateFramesRemaining = SecondsToFrames(1f);
        _jitterOffsetFrames = 0f;
        _latencySpikeFramesRemaining = 0;
        _latencySpikeDelayFrames = 0f;
        _bufferBurstFramesRemaining = 0;
        _bufferBurstDelayFrames = 0f;
        _forceSevere = false;
    }

    public NetworkFramePlan Advance(ProcessingConfig config)
    {
        var intensity = config.MasterIntensity;
        _stateFramesRemaining -= QuantumFrames;
        if (_forceSevere)
        {
            _forceSevere = false;
            EnterState(NetworkConditionState.Congested, 0.8f, 1.8f);
        }
        else if (_stateFramesRemaining <= 0)
        {
            Transition(intensity, config.Randomness);
        }

        if (intensity <= 0f)
        {
            State = NetworkConditionState.Good;
            _stateFramesRemaining = SecondsToFrames(1f);
            _jitterOffsetFrames = 0f;
            _latencySpikeFramesRemaining = 0;
            _bufferBurstFramesRemaining = 0;
            return new NetworkFramePlan { State = NetworkConditionState.Good };
        }

        var severity = Severity(State) * intensity;
        var jitterScale = config.LatencyEnabled ? config.JitterMs * _sampleRate / 1000f * intensity : 0f;
        var targetJitter = _parameterRandom.NextSignedFloat() * jitterScale * (0.2f + severity);
        _jitterOffsetFrames += (targetJitter - _jitterOffsetFrames) * (0.08f + (0.1f * config.Randomness));

        var baseDelay = config.LatencyEnabled ? config.BaseLatencyMs * _sampleRate / 1000f * intensity : 0f;
        var maximumDelay = config.MaximumLatencyMs * _sampleRate / 1000f;
        var stateDelay = State switch
        {
            NetworkConditionState.MinorJitter => maximumDelay * 0.08f * intensity,
            NetworkConditionState.Congested => maximumDelay * 0.32f * intensity,
            NetworkConditionState.PacketLoss => maximumDelay * 0.18f * intensity,
            NetworkConditionState.LatencySpike => maximumDelay * (0.55f + (0.35f * intensity)) * intensity,
            NetworkConditionState.ConnectionCut => maximumDelay * 0.65f * intensity,
            NetworkConditionState.Recovery => maximumDelay * 0.14f * intensity,
            _ => 0f,
        };

        var plan = new NetworkFramePlan
        {
            State = State,
            TargetDelayFrames = Math.Clamp(baseDelay + stateDelay + _jitterOffsetFrames, 0f, maximumDelay),
            Quality = config.QualityLossEnabled
                ? Math.Clamp(config.QualityLoss * intensity * (0.15f + severity), 0f, 1f)
                : 0f,
        };

        var lossMultiplier = State is NetworkConditionState.PacketLoss or NetworkConditionState.Congested ? 4f : 0.35f + severity;
        if (config.PacketLossEnabled && Chance(config.PacketLossProbability * intensity * lossMultiplier))
        {
            plan.StartDropout = true;
            plan.DropoutFrames = MillisecondsToFrames(_parameterRandom.NextInclusive(config.DropoutMinMs, config.DropoutMaxMs));
        }

        if (config.StutterEnabled && Chance(config.StutterProbability * intensity * (0.25f + (2.5f * severity))))
        {
            plan.StartStutter = true;
            plan.StutterFragmentFrames = MillisecondsToFrames(
                _parameterRandom.NextInclusive(config.StutterFragmentMinMs, config.StutterFragmentMaxMs));
            plan.StutterRepeatCount = _parameterRandom.NextInclusive(config.StutterRepeatMin, config.StutterRepeatMax);
        }

        if (config.FreezeEnabled && Chance(config.FreezeProbability * intensity * (0.15f + (3f * severity))))
        {
            plan.StartFreeze = true;
            plan.FreezeFragmentFrames = MillisecondsToFrames(
                _parameterRandom.NextInclusive(config.StutterFragmentMinMs, config.StutterFragmentMaxMs));
            plan.FreezeDurationFrames = MillisecondsToFrames(
                _parameterRandom.NextInclusive(config.FreezeMinMs, config.FreezeMaxMs));
        }

        if (config.LatencyEnabled && _latencySpikeFramesRemaining <= 0 &&
            Chance(config.LatencySpikeProbability * intensity * (0.15f + (2f * severity))))
        {
            _latencySpikeFramesRemaining = MillisecondsToFrames(_parameterRandom.NextInclusive(180, 900));
            _latencySpikeDelayFrames = maximumDelay * intensity * (0.35f + (0.6f * _parameterRandom.NextUnitFloat()));
        }

        if (config.LatencyEnabled && _bufferBurstFramesRemaining <= 0 &&
            Chance(config.BufferBurstProbability * intensity * (0.15f + (2.5f * severity))))
        {
            _bufferBurstFramesRemaining = MillisecondsToFrames(_parameterRandom.NextInclusive(300, 1_200));
            _bufferBurstDelayFrames = maximumDelay * intensity * (0.55f + (0.4f * _parameterRandom.NextUnitFloat()));
        }

        if (_latencySpikeFramesRemaining > 0)
        {
            plan.TargetDelayFrames = Math.Max(plan.TargetDelayFrames, _latencySpikeDelayFrames);
            _latencySpikeFramesRemaining -= QuantumFrames;
        }

        if (_bufferBurstFramesRemaining > 0)
        {
            plan.TargetDelayFrames = Math.Max(plan.TargetDelayFrames, _bufferBurstDelayFrames);
            _bufferBurstFramesRemaining -= QuantumFrames;
        }

        if (intensity > 0f && config.ConnectionCutEnabled &&
            (State == NetworkConditionState.ConnectionCut ||
             Chance(config.ConnectionCutProbability * intensity * (0.1f + severity))))
        {
            plan.StartCut = true;
            plan.CutFrames = MillisecondsToFrames(
                _parameterRandom.NextInclusive(config.ConnectionCutMinMs, config.ConnectionCutMaxMs));
        }

        return plan;
    }

    private void Transition(float intensity, float randomness)
    {
        var draw = _eventRandom.NextUnitFloat();
        switch (State)
        {
            case NetworkConditionState.Good:
                if (draw < (0.14f + (0.55f * intensity)))
                {
                    EnterState(NetworkConditionState.MinorJitter, 0.5f, 2.2f);
                }
                else
                {
                    EnterState(NetworkConditionState.Good, 0.8f, 3.5f);
                }

                break;
            case NetworkConditionState.MinorJitter:
                if (draw < 0.22f + (0.45f * intensity))
                {
                    EnterState(NetworkConditionState.Congested, 0.45f, 1.8f);
                }
                else if (draw < 0.7f)
                {
                    EnterState(NetworkConditionState.Recovery, 0.35f, 1.2f);
                }
                else
                {
                    EnterState(NetworkConditionState.Good, 0.8f, 2.8f);
                }

                break;
            case NetworkConditionState.Congested:
                if (draw < 0.08f * intensity * (0.5f + randomness))
                {
                    EnterState(NetworkConditionState.ConnectionCut, 0.25f, 1.0f);
                }
                else if (draw < 0.42f)
                {
                    EnterState(NetworkConditionState.PacketLoss, 0.3f, 1.3f);
                }
                else if (draw < 0.74f)
                {
                    EnterState(NetworkConditionState.LatencySpike, 0.4f, 1.7f);
                }
                else
                {
                    EnterState(NetworkConditionState.Recovery, 0.5f, 1.4f);
                }

                break;
            case NetworkConditionState.PacketLoss:
            case NetworkConditionState.LatencySpike:
            case NetworkConditionState.ConnectionCut:
                EnterState(NetworkConditionState.Recovery, 0.45f, 1.6f);
                break;
            default:
                if (draw < 0.15f * intensity)
                {
                    EnterState(NetworkConditionState.MinorJitter, 0.4f, 1.4f);
                }
                else
                {
                    EnterState(NetworkConditionState.Good, 0.8f, 3.0f);
                }

                break;
        }
    }

    private void EnterState(NetworkConditionState state, float minimumSeconds, float maximumSeconds)
    {
        State = state;
        var duration = minimumSeconds + ((_parameterRandom.NextUnitFloat()) * (maximumSeconds - minimumSeconds));
        _stateFramesRemaining = Math.Max(QuantumFrames, SecondsToFrames(duration));
    }

    private bool Chance(float nominalProbabilityPerSecond)
    {
        var rate = Math.Clamp(nominalProbabilityPerSecond, 0f, 0.999f);
        var quantumSeconds = QuantumFrames / (float)_sampleRate;
        var quantumProbability = 1f - MathF.Pow(1f - rate, quantumSeconds);
        return _eventRandom.NextUnitFloat() < quantumProbability;
    }

    private int MillisecondsToFrames(int milliseconds) =>
        (int)Math.Clamp(((long)milliseconds * _sampleRate) / 1000L, 1L, int.MaxValue);

    private int SecondsToFrames(float seconds) => Math.Max(1, (int)(seconds * _sampleRate));

    private static float Severity(NetworkConditionState state) => state switch
    {
        NetworkConditionState.Good => 0f,
        NetworkConditionState.MinorJitter => 0.2f,
        NetworkConditionState.Congested => 0.65f,
        NetworkConditionState.PacketLoss => 0.82f,
        NetworkConditionState.LatencySpike => 0.78f,
        NetworkConditionState.ConnectionCut => 1f,
        NetworkConditionState.Recovery => 0.35f,
        _ => 0f,
    };
}
