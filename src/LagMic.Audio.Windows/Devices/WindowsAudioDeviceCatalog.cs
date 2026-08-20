using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;

namespace LagMic.Audio.Windows.Devices;

/// <summary>Enumerates active Core Audio endpoints and reports endpoint topology changes.</summary>
public sealed class WindowsAudioDeviceCatalog : IAudioDeviceCatalog, IMMNotificationClient
{
    private readonly MMDeviceEnumerator _enumerator = new();
    private bool _disposed;

    public WindowsAudioDeviceCatalog() => _enumerator.RegisterEndpointNotificationCallback(this);

    public event EventHandler? DevicesChanged;

    public IReadOnlyList<AudioDeviceInfo> GetCaptureDevices() => GetDevices(DataFlow.Capture);

    public IReadOnlyList<AudioDeviceInfo> GetRenderDevices() => GetDevices(DataFlow.Render);

    private IReadOnlyList<AudioDeviceInfo> GetDevices(DataFlow flow)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);
        string? defaultId = null;
        try
        {
            using var defaultDevice = _enumerator.GetDefaultAudioEndpoint(flow, Role.Communications);
            defaultId = defaultDevice.ID;
        }
        catch (COMException)
        {
            // A machine with no endpoint simply has no default device.
        }

        var devices = _enumerator.EnumerateAudioEndPoints(flow, DeviceState.Active);
        var result = new List<AudioDeviceInfo>(devices.Count);
        foreach (var device in devices)
        {
            using (device)
            {
                result.Add(new AudioDeviceInfo(
                    device.ID,
                    device.FriendlyName,
                    flow == DataFlow.Capture ? AudioDeviceDirection.Capture : AudioDeviceDirection.Render,
                    StringComparer.Ordinal.Equals(device.ID, defaultId)));
            }
        }

        return result
            .OrderByDescending(device => device.IsDefault)
            .ThenBy(device => device.Name, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();
    }

    public void OnDeviceStateChanged(string deviceId, DeviceState newState) => RaiseChanged();

    public void OnDeviceAdded(string pwstrDeviceId) => RaiseChanged();

    public void OnDeviceRemoved(string deviceId) => RaiseChanged();

    public void OnDefaultDeviceChanged(DataFlow flow, Role role, string defaultDeviceId) => RaiseChanged();

    public void OnPropertyValueChanged(string pwstrDeviceId, PropertyKey key) => RaiseChanged();

    private void RaiseChanged() => DevicesChanged?.Invoke(this, EventArgs.Empty);

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        _enumerator.UnregisterEndpointNotificationCallback(this);
        _enumerator.Dispose();
    }
}
