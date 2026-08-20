using LagMic.App.Models;
using LagMic.Audio.Windows.Devices;
using LagMic.Audio.Windows.Session;
using LagMic.Core.Network;
using LagMic.Core.Processing;

namespace LagMic.App.Services;

public sealed class WindowsLagMicRuntime : ILagMicRuntime
{
    private readonly IAudioDeviceCatalog _catalog;
    private readonly IAudioSession _session;

    public WindowsLagMicRuntime(IAudioDeviceCatalog catalog, IAudioSession session)
    {
        _catalog = catalog;
        _session = session;
        _catalog.DevicesChanged += OnDevicesChanged;
    }

    public event EventHandler? DevicesChanged;

    public IReadOnlyList<AudioDeviceChoice> GetInputDevices() =>
        _catalog.GetCaptureDevices().Select(device => new AudioDeviceChoice(device.Id, DisplayName(device))).ToArray();

    public IReadOnlyList<AudioDeviceChoice> GetOutputDevices() =>
        _catalog.GetRenderDevices().Select(device => new AudioDeviceChoice(device.Id, DisplayName(device))).ToArray();

    public RuntimeSnapshot GetSnapshot()
    {
        var metrics = _session.GetMetrics();
        return new RuntimeSnapshot(
            MapState(metrics.State),
            metrics.NetworkState,
            metrics.InputPeak,
            metrics.OutputPeak,
            metrics.EffectiveDelayMs,
            metrics.CaptureUnderruns + metrics.RenderUnderruns,
            metrics.CaptureOverruns + metrics.RenderOverruns,
            metrics.LastError);
    }

    public void PublishConfig(ProcessingConfig config) => _session.PublishConfig(config);

    public bool TryCommand(ProcessingCommand command) => _session.TrySendCommand(command);

    public Task StartAsync(string inputDeviceId, string outputDeviceId, CancellationToken cancellationToken) =>
        _session.StartAsync(new AudioRoute(inputDeviceId, outputDeviceId), cancellationToken);

    public Task StopAsync(CancellationToken cancellationToken) => _session.StopAsync(cancellationToken);

    public async ValueTask DisposeAsync()
    {
        _catalog.DevicesChanged -= OnDevicesChanged;
        _catalog.Dispose();
        await _session.DisposeAsync().ConfigureAwait(false);
    }

    private static RuntimeState MapState(AudioSessionState state) => state switch
    {
        AudioSessionState.Starting or AudioSessionState.Stopping => RuntimeState.Starting,
        AudioSessionState.RunningClean => RuntimeState.RunningClean,
        AudioSessionState.RunningLagged => RuntimeState.RunningLagged,
        AudioSessionState.Recovering => RuntimeState.Recovering,
        AudioSessionState.Faulted => RuntimeState.Faulted,
        _ => RuntimeState.Stopped
    };

    private static string DisplayName(AudioDeviceInfo device) => device.IsDefault ? $"{device.Name} — Default" : device.Name;

    private void OnDevicesChanged(object? sender, EventArgs args) => DevicesChanged?.Invoke(this, EventArgs.Empty);
}
