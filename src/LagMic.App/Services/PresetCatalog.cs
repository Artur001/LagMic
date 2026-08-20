using System.Text.Json;
using System.IO;
using LagMic.App.Models;
using LagMic.Infrastructure.Storage;
using LagMic.Platform.Windows;

namespace LagMic.App.Services;

public sealed class PresetCatalog
{
    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true,
        WriteIndented = true
    };

    public async Task<IReadOnlyList<PresetDefinition>> LoadAsync(CancellationToken cancellationToken = default)
    {
        var presets = new Dictionary<string, PresetDefinition>(StringComparer.OrdinalIgnoreCase);
        var builtInDirectory = Path.Combine(AppContext.BaseDirectory, "Presets");
        await LoadDirectoryAsync(builtInDirectory, isBuiltIn: true, presets, cancellationToken).ConfigureAwait(false);
        await LoadDirectoryAsync(AppPaths.UserPresetsDirectory, isBuiltIn: false, presets, cancellationToken).ConfigureAwait(false);
        return presets.Values.OrderBy(preset => preset.IsBuiltIn ? 0 : 1).ThenBy(preset => preset.Name).ToArray();
    }

    public async Task SaveUserPresetAsync(PresetDefinition preset, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(preset.Name);
        Directory.CreateDirectory(AppPaths.UserPresetsDirectory);
        var safeName = string.Concat(preset.Name.Select(character =>
            Path.GetInvalidFileNameChars().Contains(character) ? '_' : character));
        var path = Path.Combine(AppPaths.UserPresetsDirectory, safeName + ".json");
        var store = new AtomicJsonFileStore<PresetDefinition>(path, Options);
        await store.SaveAsync(preset with { IsBuiltIn = false }, cancellationToken).ConfigureAwait(false);
    }

    private static async Task LoadDirectoryAsync(
        string directory,
        bool isBuiltIn,
        IDictionary<string, PresetDefinition> target,
        CancellationToken cancellationToken)
    {
        if (!Directory.Exists(directory))
        {
            return;
        }

        foreach (var file in Directory.EnumerateFiles(directory, "*.json").OrderBy(path => path))
        {
            try
            {
                await using var stream = File.OpenRead(file);
                var preset = await JsonSerializer.DeserializeAsync<PresetDefinition>(stream, Options, cancellationToken)
                    .ConfigureAwait(false);
                if (preset is not null && preset.Config is not null && preset.SchemaVersion <= 1 && !string.IsNullOrWhiteSpace(preset.Name))
                {
                    target[preset.Name] = preset with { IsBuiltIn = isBuiltIn, Config = preset.Config.Normalize() };
                }
            }
            catch (JsonException)
            {
                // One malformed custom preset must not hide the remaining library.
            }
            catch (IOException)
            {
            }
        }
    }
}
