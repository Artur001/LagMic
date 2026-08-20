using LagMic.Core.Network;

namespace LagMic.Audio.Windows.Session;

public sealed record AudioRoute(string CaptureDeviceId, string RenderDeviceId);

public enum AudioSessionState
{
    Stopped,
    Starting,
    RunningClean,
    RunningLagged,
    Recovering,
    Faulted,
    Stopping,
}

public readonly record struct AudioSessionMetrics(
    AudioSessionState State,
    NetworkConditionState NetworkState,
    float EffectiveDelayMs,
    float InputPeak,
    float OutputPeak,
    long CaptureOverruns,
    long CaptureUnderruns,
    long RenderOverruns,
    long RenderUnderruns,
    string? LastError);
