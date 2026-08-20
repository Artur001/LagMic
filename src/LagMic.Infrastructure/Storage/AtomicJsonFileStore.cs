using System.Text.Json;

namespace LagMic.Infrastructure.Storage;

/// <summary>Persists JSON through a same-volume temporary file and keeps one last-known-good copy.</summary>
public sealed class AtomicJsonFileStore<T>(string path, JsonSerializerOptions? options = null)
    where T : class
{
    private readonly JsonSerializerOptions _options = options ?? new JsonSerializerOptions
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        PropertyNameCaseInsensitive = true,
        WriteIndented = true
    };

    public string Path { get; } = System.IO.Path.GetFullPath(path);

    public async Task<T?> LoadAsync(CancellationToken cancellationToken = default)
    {
        try
        {
            return await DeserializeAsync(Path, cancellationToken).ConfigureAwait(false);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or JsonException)
        {
            try
            {
                return await DeserializeAsync(Path + ".bak", cancellationToken).ConfigureAwait(false);
            }
            catch (Exception backupException) when (backupException is IOException or UnauthorizedAccessException or JsonException)
            {
                return null;
            }
        }
    }

    public async Task SaveAsync(T value, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(value);

        var directory = System.IO.Path.GetDirectoryName(Path)
            ?? throw new InvalidOperationException("The JSON store must have a parent directory.");
        Directory.CreateDirectory(directory);

        var temporaryPath = Path + ".tmp";
        var backupPath = Path + ".bak";
        try
        {
            await using (var stream = new FileStream(
                temporaryPath,
                FileMode.Create,
                FileAccess.Write,
                FileShare.None,
                16 * 1024,
                FileOptions.Asynchronous | FileOptions.WriteThrough))
            {
                await JsonSerializer.SerializeAsync(stream, value, _options, cancellationToken).ConfigureAwait(false);
                await stream.FlushAsync(cancellationToken).ConfigureAwait(false);
            }

            if (File.Exists(Path))
            {
                File.Replace(temporaryPath, Path, backupPath, ignoreMetadataErrors: true);
            }
            else
            {
                File.Move(temporaryPath, Path);
            }
        }
        finally
        {
            if (File.Exists(temporaryPath))
            {
                File.Delete(temporaryPath);
            }
        }
    }

    private async Task<T?> DeserializeAsync(string sourcePath, CancellationToken cancellationToken)
    {
        await using var stream = new FileStream(
            sourcePath,
            FileMode.Open,
            FileAccess.Read,
            FileShare.Read,
            16 * 1024,
            FileOptions.Asynchronous | FileOptions.SequentialScan);
        return await JsonSerializer.DeserializeAsync<T>(stream, _options, cancellationToken).ConfigureAwait(false);
    }
}
