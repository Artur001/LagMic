using System.Collections.Concurrent;
using System.Globalization;

namespace LagMic.Infrastructure.Logging;

public sealed class AsyncFileLogger : IAsyncDisposable
{
    private const int MaxQueuedEntries = 2_048;
    private const long MaxFileBytes = 2 * 1024 * 1024;
    private const int RetainedFiles = 4;
    private readonly BlockingCollection<string> _entries = new(MaxQueuedEntries);
    private readonly CancellationTokenSource _shutdown = new();
    private readonly Task _writer;
    private readonly string _directory;

    public AsyncFileLogger(string directory)
    {
        _directory = System.IO.Path.GetFullPath(directory);
        _writer = Task.Run(WriteLoopAsync);
    }

    public void Information(string component, string message) => Write("INF", component, message);

    public void Warning(string component, string message) => Write("WRN", component, message);

    public void Error(string component, Exception exception, string message) =>
        Write("ERR", component, $"{message} | {exception.GetType().Name}: {exception.Message}");

    public async ValueTask DisposeAsync()
    {
        _entries.CompleteAdding();
        await _writer.ConfigureAwait(false);
        _shutdown.Dispose();
        _entries.Dispose();
    }

    private void Write(string level, string component, string message)
    {
        var cleanMessage = message.Replace('\r', ' ').Replace('\n', ' ');
        var line = string.Create(
            CultureInfo.InvariantCulture,
            $"{DateTimeOffset.UtcNow:O} [{level}] [{component}] {cleanMessage}");
        _entries.TryAdd(line);
    }

    private async Task WriteLoopAsync()
    {
        Directory.CreateDirectory(_directory);
        RemoveExpiredLogs();
        StreamWriter? writer = null;
        try
        {
            while (!_entries.IsCompleted)
            {
                string entry;
                try
                {
                    entry = _entries.Take(_shutdown.Token);
                }
                catch (InvalidOperationException)
                {
                    break;
                }

                if (writer is null || writer.BaseStream.Length >= MaxFileBytes)
                {
                    if (writer is not null)
                    {
                        await writer.DisposeAsync().ConfigureAwait(false);
                    }

                    var file = System.IO.Path.Combine(
                        _directory,
                        $"lagmic-{DateTime.UtcNow:yyyyMMdd-HHmmss-fff}.log");
                    writer = new StreamWriter(new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.Read));
                    RemoveExpiredLogs();
                }

                await writer.WriteLineAsync(entry).ConfigureAwait(false);
                await writer.FlushAsync().ConfigureAwait(false);
            }
        }
        catch (OperationCanceledException) when (_shutdown.IsCancellationRequested)
        {
        }
        finally
        {
            if (writer is not null)
            {
                await writer.DisposeAsync().ConfigureAwait(false);
            }
        }
    }

    private void RemoveExpiredLogs()
    {
        var files = new DirectoryInfo(_directory)
            .EnumerateFiles("lagmic-*.log")
            .OrderByDescending(file => file.CreationTimeUtc)
            .Skip(RetainedFiles)
            .ToArray();
        foreach (var file in files)
        {
            try
            {
                file.Delete();
            }
            catch (IOException)
            {
            }
            catch (UnauthorizedAccessException)
            {
            }
        }
    }
}
