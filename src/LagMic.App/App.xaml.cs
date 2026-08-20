using System.Windows;
using LagMic.App.Services;
using LagMic.App.ViewModels;
using LagMic.Audio.Windows.Devices;
using LagMic.Audio.Windows.Session;
using LagMic.Infrastructure.Logging;
using LagMic.Platform.Windows;
using LagMic.Platform.Windows.Hotkeys;

namespace LagMic.App;

public partial class App : Application
{
    private AsyncFileLogger? _logger;

    protected override void OnStartup(StartupEventArgs args)
    {
        base.OnStartup(args);
        _logger = new AsyncFileLogger(AppPaths.LogsDirectory);
        DispatcherUnhandledException += (_, eventArgs) =>
        {
            _logger.Error("UI", eventArgs.Exception, "Unhandled UI exception");
            MessageBox.Show(
                "LagMic encountered an unexpected error and stopped the current operation. See the local log for details.",
                "LagMic",
                MessageBoxButton.OK,
                MessageBoxImage.Error);
            eventArgs.Handled = true;
        };

        try
        {
            var logger = _logger;
            var session = new WindowsAudioSession(
                diagnosticLog: message => logger.Information("Audio", message));
            var runtime = new WindowsLagMicRuntime(new WindowsAudioDeviceCatalog(), session);
            var hotkeys = new GlobalHotkeyService();
            var viewModel = new MainViewModel(runtime, new PresetCatalog(), hotkeys);
            var window = new MainWindow(viewModel, hotkeys);
            MainWindow = window;
            window.Show();
            _logger.Information("Application", "LagMic started");
        }
        catch (Exception exception) when (exception is InvalidOperationException or System.Runtime.InteropServices.COMException)
        {
            _logger.Error("Startup", exception, "Application startup failed");
            MessageBox.Show(
                $"LagMic could not initialize Windows audio.\n\n{exception.Message}",
                "LagMic",
                MessageBoxButton.OK,
                MessageBoxImage.Error);
            Shutdown(1);
        }
    }

    protected override void OnExit(ExitEventArgs args)
    {
        if (_logger is not null)
        {
            _logger.Information("Application", "LagMic stopped");
            _logger.DisposeAsync().AsTask().GetAwaiter().GetResult();
        }

        base.OnExit(args);
    }
}
