namespace LagMic.Core.Processing;

/// <summary>
/// Immutable, validated parameters consumed by the processing thread. Probabilities
/// are nominal per-second likelihoods; the engine converts them to quantum rates.
/// </summary>
public sealed record ProcessingConfig
{
    public static ProcessingConfig Default { get; } = new();

    public bool Enabled { get; init; }

    public float MasterIntensity { get; init; } = 0.55f;

    public float PacketLossProbability { get; init; } = 0.08f;

    public int DropoutMinMs { get; init; } = 20;

    public int DropoutMaxMs { get; init; } = 110;

    public float StutterProbability { get; init; } = 0.05f;

    public int StutterFragmentMinMs { get; init; } = 30;

    public int StutterFragmentMaxMs { get; init; } = 100;

    public int StutterRepeatMin { get; init; } = 2;

    public int StutterRepeatMax { get; init; } = 4;

    public float FreezeProbability { get; init; } = 0.025f;

    public int FreezeMinMs { get; init; } = 100;

    public int FreezeMaxMs { get; init; } = 450;

    public float LatencySpikeProbability { get; init; } = 0.08f;

    public int BaseLatencyMs { get; init; } = 25;

    public int MaximumLatencyMs { get; init; } = 1_200;

    public int JitterMs { get; init; } = 55;

    public float BufferBurstProbability { get; init; } = 0.035f;

    public float QualityLoss { get; init; } = 0.3f;

    public float ConnectionCutProbability { get; init; } = 0.015f;

    public int ConnectionCutMinMs { get; init; } = 250;

    public int ConnectionCutMaxMs { get; init; } = 1_100;

    public float Randomness { get; init; } = 0.65f;

    public bool PacketLossEnabled { get; init; } = true;

    public bool StutterEnabled { get; init; } = true;

    public bool FreezeEnabled { get; init; } = true;

    public bool LatencyEnabled { get; init; } = true;

    public bool QualityLossEnabled { get; init; } = true;

    public bool ConnectionCutEnabled { get; init; } = true;

    /// <summary>Returns a safe snapshot; call only outside the real-time path.</summary>
    public ProcessingConfig Normalize(int maximumSupportedLatencyMs = 2_000)
    {
        var maxLatency = Math.Clamp(MaximumLatencyMs, 0, maximumSupportedLatencyMs);
        var dropoutMin = Math.Clamp(DropoutMinMs, 1, 2_000);
        var freezeMin = Math.Clamp(FreezeMinMs, 10, 5_000);
        var cutMin = Math.Clamp(ConnectionCutMinMs, 10, 10_000);
        var stutterMin = Math.Clamp(StutterFragmentMinMs, 5, 1_000);

        return this with
        {
            MasterIntensity = Unit(MasterIntensity),
            PacketLossProbability = Unit(PacketLossProbability),
            DropoutMinMs = dropoutMin,
            DropoutMaxMs = Math.Clamp(DropoutMaxMs, dropoutMin, 2_000),
            StutterProbability = Unit(StutterProbability),
            StutterFragmentMinMs = stutterMin,
            StutterFragmentMaxMs = Math.Clamp(StutterFragmentMaxMs, stutterMin, 1_000),
            StutterRepeatMin = Math.Clamp(StutterRepeatMin, 1, 32),
            StutterRepeatMax = Math.Clamp(StutterRepeatMax, Math.Clamp(StutterRepeatMin, 1, 32), 32),
            FreezeProbability = Unit(FreezeProbability),
            FreezeMinMs = freezeMin,
            FreezeMaxMs = Math.Clamp(FreezeMaxMs, freezeMin, 5_000),
            LatencySpikeProbability = Unit(LatencySpikeProbability),
            BaseLatencyMs = Math.Clamp(BaseLatencyMs, 0, maxLatency),
            MaximumLatencyMs = maxLatency,
            JitterMs = Math.Clamp(JitterMs, 0, maxLatency),
            BufferBurstProbability = Unit(BufferBurstProbability),
            QualityLoss = Unit(QualityLoss),
            ConnectionCutProbability = Unit(ConnectionCutProbability),
            ConnectionCutMinMs = cutMin,
            ConnectionCutMaxMs = Math.Clamp(ConnectionCutMaxMs, cutMin, 10_000),
            Randomness = Unit(Randomness),
        };
    }

    private static float Unit(float value) =>
        float.IsFinite(value) ? Math.Clamp(value, 0f, 1f) : 0f;
}
