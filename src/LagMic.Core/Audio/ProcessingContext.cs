namespace LagMic.Core.Audio;

/// <summary>Timing and discontinuity information for one processing call.</summary>
public readonly record struct ProcessingContext(
    long SamplePosition,
    bool IsInputDiscontinuous = false);
