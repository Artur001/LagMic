namespace LagMic.Audio.Windows.Devices;

public interface IAudioDeviceCatalog : IDisposable
{
    IReadOnlyList<AudioDeviceInfo> GetCaptureDevices();

    IReadOnlyList<AudioDeviceInfo> GetRenderDevices();

    event EventHandler? DevicesChanged;
}
