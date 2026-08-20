using LagMic.Infrastructure.Storage;

namespace LagMic.Infrastructure.Tests;

public sealed class AtomicJsonFileStoreTests
{
    [Fact]
    public async Task LoadAsync_MalformedPrimaryUsesLastKnownGoodBackup()
    {
        var directory = CreateTestDirectory();
        try
        {
            var path = Path.Combine(directory, "settings.json");
            await File.WriteAllTextAsync(path, "{ not valid json");
            await File.WriteAllTextAsync(path + ".bak", "{\"value\":\"backup\"}");

            var store = new AtomicJsonFileStore<TestSettings>(path);

            var result = await store.LoadAsync();

            Assert.Equal("backup", result?.Value);
        }
        finally
        {
            Directory.Delete(directory, recursive: true);
        }
    }

    [Fact]
    public async Task LoadAsync_MalformedPrimaryAndBackupReturnsNull()
    {
        var directory = CreateTestDirectory();
        try
        {
            var path = Path.Combine(directory, "settings.json");
            await File.WriteAllTextAsync(path, "[");
            await File.WriteAllTextAsync(path + ".bak", "{");

            var store = new AtomicJsonFileStore<TestSettings>(path);

            Assert.Null(await store.LoadAsync());
        }
        finally
        {
            Directory.Delete(directory, recursive: true);
        }
    }

    [Fact]
    public async Task SaveAsync_ReplacesAtomicallyAndKeepsPreviousValue()
    {
        var directory = CreateTestDirectory();
        try
        {
            var path = Path.Combine(directory, "settings.json");
            var store = new AtomicJsonFileStore<TestSettings>(path);

            await store.SaveAsync(new TestSettings("first"));
            await store.SaveAsync(new TestSettings("second"));

            Assert.Equal("second", (await store.LoadAsync())?.Value);
            Assert.Contains("first", await File.ReadAllTextAsync(path + ".bak"));
            Assert.False(File.Exists(path + ".tmp"));
        }
        finally
        {
            Directory.Delete(directory, recursive: true);
        }
    }

    private static string CreateTestDirectory()
    {
        var path = Path.Combine(Path.GetTempPath(), "LagMic.Tests", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(path);
        return path;
    }

    public sealed record TestSettings(string Value);
}
