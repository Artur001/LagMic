using LagMic.App.Models;
using LagMic.Core.Network;
using LagMic.Core.Processing;

namespace LagMic.App.Services;

public enum RuntimeState
{
    Stopped,
    Starting,
    RunningClean,
    RunningLagged,
    Recovering,
    Faulted
}

public sealed record RuntimeSnapshot(
    RuntimeState State,
    NetworkConditionState NetworkState,
    float InputLevel,
    float OutputLevel,
    float EffectiveDelayMs,
    long Underruns,
    long Overruns,
    string? StatusDetail = null);

public interface ILagMicRuntime : IAsyncDisposable
{
    event EventHandler? DevicesChanged;

    IReadOnlyList<AudioDeviceChoice> GetInputDevices();

    IReadOnlyList<AudioDeviceChoice> GetOutputDevices();

    RuntimeSnapshot GetSnapshot();

    void PublishConfig(ProcessingConfig config);

    bool TryCommand(ProcessingCommand command);

    Task StartAsync(string inputDeviceId, string outputDeviceId, CancellationToken cancellationToken);

    Task StopAsync(CancellationToken cancellationToken);
}
