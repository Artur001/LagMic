using LagMic.Core.Network;

namespace LagMic.Core.Processing;

public readonly record struct ProcessingMetrics(
    long ProcessedSamples,
    NetworkConditionState NetworkState,
    float EffectiveDelayMs,
    float InputPeak,
    float OutputPeak,
    long HistoryUnderruns,
    long InvalidInputSamples,
    long CommandsRejected);
