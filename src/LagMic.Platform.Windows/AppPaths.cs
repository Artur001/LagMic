namespace LagMic.Platform.Windows;

public static class AppPaths
{
    public static string LocalDataDirectory { get; } = System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "LagMic");

    public static string SettingsFile => System.IO.Path.Combine(LocalDataDirectory, "settings.json");

    public static string UserPresetsDirectory => System.IO.Path.Combine(LocalDataDirectory, "Presets");

    public static string LogsDirectory => System.IO.Path.Combine(LocalDataDirectory, "Logs");
}
