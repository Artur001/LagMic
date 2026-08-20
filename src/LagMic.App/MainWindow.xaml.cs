using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using LagMic.App.ViewModels;
using LagMic.Platform.Windows.Hotkeys;

namespace LagMic.App;

public partial class MainWindow : Window
{
    private readonly MainViewModel _viewModel;
    private readonly GlobalHotkeyService _hotkeys;
    private bool _hotkeysAttached;

    public MainWindow(MainViewModel viewModel, GlobalHotkeyService hotkeys)
    {
        InitializeComponent();
        _viewModel = viewModel;
        _hotkeys = hotkeys;
        DataContext = viewModel;
        SourceInitialized += OnSourceInitialized;
        Loaded += OnLoaded;
        Closed += OnClosed;
    }

    private void OnSourceInitialized(object? sender, EventArgs args)
    {
        SourceInitialized -= OnSourceInitialized;
        AttachHotkeys();
    }

    private async void OnLoaded(object sender, RoutedEventArgs args)
    {
        Loaded -= OnLoaded;
        // Loaded is a defensive fallback for unusual startup failures that prevent
        // SourceInitialized from completing. Initialization registers bindings, so
        // the service must have a live HWND first.
        AttachHotkeys();
        // Let the first frame paint before device/preset discovery begins.
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
        await _viewModel.InitializeAsync().ConfigureAwait(true);
    }

    private void AttachHotkeys()
    {
        if (_hotkeysAttached)
        {
            return;
        }

        var handle = new WindowInteropHelper(this).Handle;
        if (handle == nint.Zero)
        {
            return;
        }

        _hotkeys.Attach(handle);
        _hotkeysAttached = true;
    }

    private async void OnClosed(object? sender, EventArgs args)
    {
        Closed -= OnClosed;
        await _viewModel.DisposeAsync().ConfigureAwait(true);
        Application.Current.Shutdown();
    }
}
