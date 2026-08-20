using System.Text.Json;
using System.Text.Json.Serialization;
using LagMic.Core.Processing;

namespace LagMic.App.Models;

public sealed record AppSettings
{
    public int SchemaVersion { get; init; } = 1;

    public string? InputDeviceId { get; init; }

    public string? OutputDeviceId { get; init; }

    public string SelectedPreset { get; init; } = "Bad Wi-Fi";

    public double MasterIntensity { get; init; } = 55;

    public ProcessingConfig? ProcessingConfig { get; init; }

    public bool ShowAdvancedControls { get; init; }

    public bool PreviousShutdownWasClean { get; init; } = true;

    public string ToggleLagHotkey { get; init; } = "Ctrl+Alt+L";

    public string HoldToLagHotkey { get; init; } = "Ctrl+Alt+H";

    public string SevereLagHotkey { get; init; } = "Ctrl+Alt+S";

    public string ConnectionCutHotkey { get; init; } = "Ctrl+Alt+C";

    public string ReturnToCleanHotkey { get; init; } = "Ctrl+Alt+R";

    [JsonExtensionData]
    public Dictionary<string, JsonElement>? ExtensionData { get; init; }
}
