namespace LagMic.Audio.Windows.Devices;

public enum AudioDeviceDirection
{
    Capture,
    Render,
}

public sealed record AudioDeviceInfo(
    string Id,
    string Name,
    AudioDeviceDirection Direction,
    bool IsDefault);
