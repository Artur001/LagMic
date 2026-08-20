using System.Text.Json;
using System.Text.Json.Serialization;
using LagMic.Core.Processing;

namespace LagMic.App.Models;

public sealed record PresetDefinition
{
    public int SchemaVersion { get; init; } = 1;

    public required string Name { get; init; }

    public string Description { get; init; } = string.Empty;

    public required ProcessingConfig Config { get; init; }

    [JsonIgnore]
    public bool IsBuiltIn { get; init; }

    [JsonExtensionData]
    public Dictionary<string, JsonElement>? ExtensionData { get; init; }
}

public sealed record AudioDeviceChoice(string Id, string Name)
{
    public override string ToString() => Name;
}
