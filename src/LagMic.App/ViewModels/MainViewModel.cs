using System.Collections.ObjectModel;
using System.IO;
using System.Windows.Threading;
using LagMic.App.Models;
using LagMic.App.Services;
using LagMic.Core.Processing;
using LagMic.Infrastructure.Storage;
using LagMic.Platform.Windows;
using LagMic.Platform.Windows.Hotkeys;

namespace LagMic.App.ViewModels;

public sealed class MainViewModel : ObservableObject, IAsyncDisposable
{
    private readonly ILagMicRuntime _runtime;
    private readonly PresetCatalog _presetCatalog;
    private readonly GlobalHotkeyService _hotkeys;
    private readonly AtomicJsonFileStore<AppSettings> _settingsStore;
    private readonly DispatcherTimer _metricsTimer;
    private readonly Dispatcher _dispatcher;
    private readonly SemaphoreSlim _settingsGate = new(1, 1);
    private ProcessingConfig _config = ProcessingConfig.Default;
    private AudioDeviceChoice? _selectedInput;
    private AudioDeviceChoice? _selectedOutput;
    private PresetDefinition? _selectedPreset;
    private bool _isBusy;
    private bool _isLagEnabled;
    private bool _showAdvancedControls;
    private string _statusText = "Stopped";
    private string _statusDetail = "Select a microphone and a virtual cable output.";
    private string _networkState = "Good";
    private double _inputLevel;
    private double _outputLevel;
    private double _effectiveDelay;
    private string _transportButtonText = "Start routing";
    private string _toggleLagHotkey = "Ctrl+Alt+L";
    private string _holdToLagHotkey = "Ctrl+Alt+H";
    private string _severeLagHotkey = "Ctrl+Alt+S";
    private string _connectionCutHotkey = "Ctrl+Alt+C";
    private string _returnToCleanHotkey = "Ctrl+Alt+R";
    private string _hotkeyStatus = "Hotkeys not registered yet.";
    private bool _holdWasLagEnabled;

    public MainViewModel(ILagMicRuntime runtime, PresetCatalog presetCatalog, GlobalHotkeyService hotkeys)
    {
        _runtime = runtime;
        _presetCatalog = presetCatalog;
        _hotkeys = hotkeys;
        _dispatcher = Dispatcher.CurrentDispatcher;
        _settingsStore = new AtomicJsonFileStore<AppSettings>(AppPaths.SettingsFile);
        _runtime.DevicesChanged += RuntimeDevicesChanged;
        _hotkeys.Triggered += HotkeysTriggered;
        _metricsTimer = new DispatcherTimer(TimeSpan.FromMilliseconds(40), DispatcherPriority.Background, UpdateMetrics, Dispatcher.CurrentDispatcher);
        ToggleRoutingCommand = new AsyncRelayCommand(ToggleRoutingAsync, CanStartOrStop);
        ToggleLagCommand = new RelayCommand(ToggleLag, () => RuntimeState is RuntimeState.RunningClean or RuntimeState.RunningLagged);
        ReturnToCleanCommand = new RelayCommand(ReturnToClean, () => RuntimeState is RuntimeState.RunningClean or RuntimeState.RunningLagged);
        SavePresetCommand = new AsyncRelayCommand(SavePresetAsync);
        RefreshDevicesCommand = new AsyncRelayCommand(RefreshDevicesAsync, () => !IsBusy);
        ApplyHotkeysCommand = new RelayCommand(ApplyHotkeys);
    }

    public ObservableCollection<AudioDeviceChoice> InputDevices { get; } = [];

    public ObservableCollection<AudioDeviceChoice> OutputDevices { get; } = [];

    public ObservableCollection<PresetDefinition> Presets { get; } = [];

    public AsyncRelayCommand ToggleRoutingCommand { get; }

    public RelayCommand ToggleLagCommand { get; }

    public RelayCommand ReturnToCleanCommand { get; }

    public AsyncRelayCommand SavePresetCommand { get; }

    public AsyncRelayCommand RefreshDevicesCommand { get; }

    public RelayCommand ApplyHotkeysCommand { get; }

    public RuntimeState RuntimeState { get; private set; }

    public AudioDeviceChoice? SelectedInput
    {
        get => _selectedInput;
        set
        {
            if (SetProperty(ref _selectedInput, value))
            {
                CommandsChanged();
                _ = SaveSettingsAsync();
            }
        }
    }

    public AudioDeviceChoice? SelectedOutput
    {
        get => _selectedOutput;
        set
        {
            if (SetProperty(ref _selectedOutput, value))
            {
                CommandsChanged();
                _ = SaveSettingsAsync();
            }
        }
    }

    public PresetDefinition? SelectedPreset
    {
        get => _selectedPreset;
        set
        {
            if (!SetProperty(ref _selectedPreset, value) || value is null)
            {
                return;
            }

            ApplyConfig(value.Config with { Enabled = IsLagEnabled });
            OnPropertyChanged(nameof(PresetDescription));
            NotifyEffectProperties();
            _ = SaveSettingsAsync();
        }
    }

    public string PresetDescription => SelectedPreset?.Description ?? string.Empty;

    public bool IsBusy
    {
        get => _isBusy;
        private set
        {
            if (SetProperty(ref _isBusy, value))
            {
                OnPropertyChanged(nameof(RouteControlsEnabled));
                CommandsChanged();
            }
        }
    }

    public bool RouteControlsEnabled => !IsBusy && RuntimeState is RuntimeState.Stopped or RuntimeState.Faulted;

    public bool IsLagEnabled
    {
        get => _isLagEnabled;
        private set
        {
            if (SetProperty(ref _isLagEnabled, value))
            {
                OnPropertyChanged(nameof(LagButtonText));
                OnPropertyChanged(nameof(LagButtonSubtitle));
            }
        }
    }

    public string LagButtonText => IsLagEnabled ? "Lag enabled" : "Enable lag";

    public string LagButtonSubtitle => IsLagEnabled ? "Your voice is being impaired" : "Clean voice is passing through";

    public bool ShowAdvancedControls
    {
        get => _showAdvancedControls;
        set
        {
            if (SetProperty(ref _showAdvancedControls, value))
            {
                _ = SaveSettingsAsync();
            }
        }
    }

    public string StatusText { get => _statusText; private set => SetProperty(ref _statusText, value); }

    public string StatusDetail { get => _statusDetail; private set => SetProperty(ref _statusDetail, value); }

    public string NetworkState { get => _networkState; private set => SetProperty(ref _networkState, value); }

    public double InputLevel { get => _inputLevel; private set => SetProperty(ref _inputLevel, value); }

    public double OutputLevel { get => _outputLevel; private set => SetProperty(ref _outputLevel, value); }

    public double EffectiveDelay { get => _effectiveDelay; private set => SetProperty(ref _effectiveDelay, value); }

    public string TransportButtonText { get => _transportButtonText; private set => SetProperty(ref _transportButtonText, value); }

    public string ToggleLagHotkey { get => _toggleLagHotkey; set => SetProperty(ref _toggleLagHotkey, value); }

    public string HoldToLagHotkey { get => _holdToLagHotkey; set => SetProperty(ref _holdToLagHotkey, value); }

    public string SevereLagHotkey { get => _severeLagHotkey; set => SetProperty(ref _severeLagHotkey, value); }

    public string ConnectionCutHotkey { get => _connectionCutHotkey; set => SetProperty(ref _connectionCutHotkey, value); }

    public string ReturnToCleanHotkey { get => _returnToCleanHotkey; set => SetProperty(ref _returnToCleanHotkey, value); }

    public string HotkeyStatus { get => _hotkeyStatus; private set => SetProperty(ref _hotkeyStatus, value); }

    public double MasterIntensity
    {
        get => _config.MasterIntensity * 100;
        set => UpdateConfig(_config with { MasterIntensity = (float)(value / 100) }, nameof(MasterIntensity));
    }

    public double PacketLoss
    {
        get => _config.PacketLossProbability * 100;
        set => UpdateConfig(_config with { PacketLossProbability = (float)(value / 100) }, nameof(PacketLoss));
    }

    public double DropoutLength
    {
        get => _config.DropoutMaxMs;
        set => UpdateConfig(_config with { DropoutMaxMs = (int)value }, nameof(DropoutLength));
    }

    public double StutterChance
    {
        get => _config.StutterProbability * 100;
        set => UpdateConfig(_config with { StutterProbability = (float)(value / 100) }, nameof(StutterChance));
    }

    public double StutterStrength
    {
        get => _config.StutterRepeatMax;
        set => UpdateConfig(_config with { StutterRepeatMax = Math.Max(_config.StutterRepeatMin, (int)value) }, nameof(StutterStrength));
    }

    public double FreezeChance
    {
        get => _config.FreezeProbability * 100;
        set => UpdateConfig(_config with { FreezeProbability = (float)(value / 100) }, nameof(FreezeChance));
    }

    public double LatencySpikeChance
    {
        get => _config.LatencySpikeProbability * 100;
        set => UpdateConfig(_config with { LatencySpikeProbability = (float)(value / 100) }, nameof(LatencySpikeChance));
    }

    public double MaximumLatency
    {
        get => _config.MaximumLatencyMs;
        set => UpdateConfig(_config with { MaximumLatencyMs = (int)value }, nameof(MaximumLatency));
    }

    public double Jitter
    {
        get => _config.JitterMs;
        set => UpdateConfig(_config with { JitterMs = (int)value }, nameof(Jitter));
    }

    public double QualityLoss
    {
        get => _config.QualityLoss * 100;
        set => UpdateConfig(_config with { QualityLoss = (float)(value / 100) }, nameof(QualityLoss));
    }

    public double ConnectionCutChance
    {
        get => _config.ConnectionCutProbability * 100;
        set => UpdateConfig(_config with { ConnectionCutProbability = (float)(value / 100) }, nameof(ConnectionCutChance));
    }

    public double Randomness
    {
        get => _config.Randomness * 100;
        set => UpdateConfig(_config with { Randomness = (float)(value / 100) }, nameof(Randomness));
    }

    public async Task InitializeAsync(CancellationToken cancellationToken = default)
    {
        var settings = await _settingsStore.LoadAsync(cancellationToken).ConfigureAwait(true) ?? new AppSettings();
        foreach (var preset in await _presetCatalog.LoadAsync(cancellationToken).ConfigureAwait(true))
        {
            Presets.Add(preset);
        }

        await RefreshDevicesAsync().ConfigureAwait(true);
        SelectedInput = InputDevices.FirstOrDefault(device => device.Id == settings.InputDeviceId) ?? InputDevices.FirstOrDefault();
        SelectedOutput = OutputDevices.FirstOrDefault(device => device.Id == settings.OutputDeviceId) ?? OutputDevices.FirstOrDefault();
        ShowAdvancedControls = settings.ShowAdvancedControls;
        ToggleLagHotkey = settings.ToggleLagHotkey;
        HoldToLagHotkey = settings.HoldToLagHotkey;
        SevereLagHotkey = settings.SevereLagHotkey;
        ConnectionCutHotkey = settings.ConnectionCutHotkey;
        ReturnToCleanHotkey = settings.ReturnToCleanHotkey;
        SelectedPreset = Presets.FirstOrDefault(preset => preset.Name.Equals(settings.SelectedPreset, StringComparison.OrdinalIgnoreCase))
            ?? Presets.FirstOrDefault();
        if (SelectedPreset is not null)
        {
            var restoredConfig = settings.ProcessingConfig ??
                (SelectedPreset.Config with { MasterIntensity = (float)(settings.MasterIntensity / 100) });
            ApplyConfig(restoredConfig with { Enabled = false });
            NotifyEffectProperties();
        }

        ApplyHotkeys();
        _metricsTimer.Start();
    }

    public async ValueTask DisposeAsync()
    {
        _metricsTimer.Stop();
        _runtime.DevicesChanged -= RuntimeDevicesChanged;
        _hotkeys.Triggered -= HotkeysTriggered;
        _hotkeys.Dispose();
        await SaveSettingsAsync(previousShutdownWasClean: true).ConfigureAwait(true);
        await _runtime.DisposeAsync().ConfigureAwait(true);
        _settingsGate.Dispose();
    }

    private bool CanStartOrStop() =>
        !IsBusy && (RuntimeState is not RuntimeState.Stopped && RuntimeState is not RuntimeState.Faulted ||
                    SelectedInput is not null && SelectedOutput is not null);

    private async Task ToggleRoutingAsync()
    {
        IsBusy = true;
        try
        {
            if (RuntimeState is RuntimeState.Stopped or RuntimeState.Faulted)
            {
                if (SelectedInput is null || SelectedOutput is null)
                {
                    return;
                }

                StatusText = "Starting";
                StatusDetail = "Opening audio devices…";
                await _runtime.StartAsync(SelectedInput.Id, SelectedOutput.Id, CancellationToken.None).ConfigureAwait(true);
            }
            else
            {
                StatusText = "Stopping";
                await _runtime.StopAsync(CancellationToken.None).ConfigureAwait(true);
            }
        }
        catch (Exception exception) when (exception is
            InvalidOperationException or
            IOException or
            UnauthorizedAccessException or
            NotSupportedException or
            TimeoutException or
            System.Runtime.InteropServices.COMException)
        {
            StatusText = "Couldn’t start routing";
            StatusDetail = exception.Message;
        }
        finally
        {
            IsBusy = false;
            UpdateMetrics(null, EventArgs.Empty);
        }
    }

    private void ToggleLag()
    {
        SetLagEnabled(!IsLagEnabled);
    }

    private void ReturnToClean()
    {
        if (_runtime.TryCommand(new ProcessingCommand(ProcessingCommandType.DisableLag)))
        {
            IsLagEnabled = false;
            ApplyConfig(_config with { Enabled = false });
        }
    }

    private void ApplyHotkeys()
    {
        var values = new[]
        {
            (ToggleLagHotkey, HotkeyAction.ToggleLag),
            (HoldToLagHotkey, HotkeyAction.HoldToLag),
            (SevereLagHotkey, HotkeyAction.TriggerSevereLag),
            (ConnectionCutHotkey, HotkeyAction.TriggerConnectionCut),
            (ReturnToCleanHotkey, HotkeyAction.ReturnToClean)
        };
        var bindings = new List<HotkeyBinding>(values.Length);
        foreach (var (gesture, action) in values)
        {
            if (!HotkeyGesture.TryParse(gesture, action, out var binding))
            {
                _hotkeys.ReplaceBindings([]);
                HotkeyStatus = $"“{gesture}” is not valid. Use a combination such as Ctrl+Alt+L.";
                return;
            }

            bindings.Add(binding);
        }

        var failures = _hotkeys.ReplaceBindings(bindings);
        HotkeyStatus = failures.Count == 0
            ? "All five global hotkeys are active."
            : string.Join("  ", failures.Select(failure => $"{HotkeyGesture.Format(failure.Binding)}: {failure.Reason}"));
        _ = SaveSettingsAsync();
    }

    private void HotkeysTriggered(object? sender, HotkeyTrigger trigger)
    {
        if (!_dispatcher.CheckAccess())
        {
            _dispatcher.BeginInvoke(() => HotkeysTriggered(sender, trigger));
            return;
        }

        if (RuntimeState is not RuntimeState.RunningClean and not RuntimeState.RunningLagged)
        {
            return;
        }

        switch (trigger.Action)
        {
            case HotkeyAction.ToggleLag when trigger.IsPressed:
                SetLagEnabled(!IsLagEnabled);
                break;
            case HotkeyAction.HoldToLag:
                if (trigger.IsPressed)
                {
                    _holdWasLagEnabled = IsLagEnabled;
                    SetLagEnabled(true);
                }
                else
                {
                    SetLagEnabled(_holdWasLagEnabled);
                }

                break;
            case HotkeyAction.TriggerSevereLag when trigger.IsPressed:
                if (_runtime.TryCommand(new ProcessingCommand(ProcessingCommandType.TriggerSevereLag)))
                {
                    IsLagEnabled = true;
                    ApplyConfig(_config with { Enabled = true });
                }

                break;
            case HotkeyAction.TriggerConnectionCut when trigger.IsPressed:
                if (_runtime.TryCommand(new ProcessingCommand(ProcessingCommandType.TriggerConnectionCut)))
                {
                    IsLagEnabled = true;
                    ApplyConfig(_config with { Enabled = true });
                }

                break;
            case HotkeyAction.ReturnToClean when trigger.IsPressed:
                ReturnToClean();
                break;
        }
    }

    private void SetLagEnabled(bool enabled)
    {
        if (RuntimeState is not RuntimeState.RunningClean and not RuntimeState.RunningLagged)
        {
            return;
        }

        if (_runtime.TryCommand(new ProcessingCommand(enabled ? ProcessingCommandType.EnableLag : ProcessingCommandType.DisableLag)))
        {
            IsLagEnabled = enabled;
            ApplyConfig(_config with { Enabled = enabled });
        }
    }

    private async Task SavePresetAsync()
    {
        var custom = new PresetDefinition
        {
            Name = $"Custom {DateTime.Now:yyyy-MM-dd HH-mm-ss-fff}",
            Description = "Your saved LagMic settings.",
            Config = _config with { Enabled = false }
        };
        await _presetCatalog.SaveUserPresetAsync(custom).ConfigureAwait(true);
        Presets.Add(custom);
        SelectedPreset = custom;
    }

    private async Task RefreshDevicesAsync()
    {
        var inputId = SelectedInput?.Id;
        var outputId = SelectedOutput?.Id;
        IReadOnlyList<AudioDeviceChoice> inputs;
        IReadOnlyList<AudioDeviceChoice> outputs;
        try
        {
            (inputs, outputs) = await Task.Run(() =>
                (_runtime.GetInputDevices(), _runtime.GetOutputDevices())).ConfigureAwait(true);
        }
        catch (Exception exception) when (exception is
            InvalidOperationException or
            UnauthorizedAccessException or
            System.Runtime.InteropServices.COMException)
        {
            StatusDetail = $"Windows audio devices could not be enumerated: {exception.Message}";
            return;
        }

        Replace(InputDevices, inputs);
        Replace(OutputDevices, outputs);
        SelectedInput = InputDevices.FirstOrDefault(device => device.Id == inputId) ?? InputDevices.FirstOrDefault();
        SelectedOutput = OutputDevices.FirstOrDefault(device => device.Id == outputId) ?? OutputDevices.FirstOrDefault();
        if (InputDevices.Count == 0 || OutputDevices.Count == 0)
        {
            StatusDetail = "No compatible audio devices were found. Check Windows privacy and sound settings.";
        }
    }

    private void RuntimeDevicesChanged(object? sender, EventArgs args) =>
        _dispatcher.BeginInvoke(() => _ = RefreshDevicesAsync());

    private void UpdateMetrics(object? sender, EventArgs args)
    {
        var snapshot = _runtime.GetSnapshot();
        if (RuntimeState != snapshot.State)
        {
            RuntimeState = snapshot.State;
            OnPropertyChanged(nameof(RuntimeState));
            OnPropertyChanged(nameof(RouteControlsEnabled));
            CommandsChanged();
        }

        if (snapshot.State == RuntimeState.RunningLagged)
        {
            IsLagEnabled = true;
        }
        else if (snapshot.State == RuntimeState.RunningClean)
        {
            IsLagEnabled = false;
        }

        StatusText = snapshot.State switch
        {
            RuntimeState.RunningClean => "Routing clean voice",
            RuntimeState.RunningLagged => "Simulating bad connection",
            RuntimeState.Recovering => "Reconnecting device",
            RuntimeState.Starting => "Starting",
            RuntimeState.Faulted => "Audio route stopped",
            _ => "Stopped"
        };
        StatusDetail = snapshot.StatusDetail ?? (snapshot.State == RuntimeState.Stopped
            ? "Select a microphone and a virtual cable output."
            : $"{snapshot.Underruns + snapshot.Overruns:N0} transport corrections this session");
        TransportButtonText = snapshot.State is RuntimeState.Stopped or RuntimeState.Faulted ? "Start routing" : "Stop routing";
        NetworkState = snapshot.NetworkState.ToString();
        InputLevel = Math.Clamp(snapshot.InputLevel * 100, 0, 100);
        OutputLevel = Math.Clamp(snapshot.OutputLevel * 100, 0, 100);
        EffectiveDelay = Math.Max(0, snapshot.EffectiveDelayMs);
    }

    private void UpdateConfig(ProcessingConfig config, string propertyName)
    {
        ApplyConfig(config.Normalize());
        OnPropertyChanged(propertyName);
    }

    private void ApplyConfig(ProcessingConfig config)
    {
        _config = config.Normalize();
        _runtime.PublishConfig(_config);
    }

    private void NotifyEffectProperties()
    {
        foreach (var property in new[]
        {
            nameof(MasterIntensity), nameof(PacketLoss), nameof(DropoutLength), nameof(StutterChance),
            nameof(StutterStrength), nameof(FreezeChance), nameof(LatencySpikeChance), nameof(MaximumLatency),
            nameof(Jitter), nameof(QualityLoss), nameof(ConnectionCutChance), nameof(Randomness)
        })
        {
            OnPropertyChanged(property);
        }
    }

    private async Task SaveSettingsAsync(bool previousShutdownWasClean = false)
    {
        var settings = new AppSettings
        {
            InputDeviceId = SelectedInput?.Id,
            OutputDeviceId = SelectedOutput?.Id,
            SelectedPreset = SelectedPreset?.Name ?? "Bad Wi-Fi",
            MasterIntensity = MasterIntensity,
            ProcessingConfig = _config with { Enabled = false },
            ShowAdvancedControls = ShowAdvancedControls,
            PreviousShutdownWasClean = previousShutdownWasClean,
            ToggleLagHotkey = ToggleLagHotkey,
            HoldToLagHotkey = HoldToLagHotkey,
            SevereLagHotkey = SevereLagHotkey,
            ConnectionCutHotkey = ConnectionCutHotkey,
            ReturnToCleanHotkey = ReturnToCleanHotkey
        };
        await _settingsGate.WaitAsync().ConfigureAwait(false);
        try
        {
            await _settingsStore.SaveAsync(settings).ConfigureAwait(false);
        }
        catch (IOException)
        {
        }
        catch (UnauthorizedAccessException)
        {
        }
        finally
        {
            _settingsGate.Release();
        }
    }

    private void CommandsChanged()
    {
        ToggleRoutingCommand.NotifyCanExecuteChanged();
        ToggleLagCommand.NotifyCanExecuteChanged();
        ReturnToCleanCommand.NotifyCanExecuteChanged();
        RefreshDevicesCommand.NotifyCanExecuteChanged();
    }

    private static void Replace<T>(ObservableCollection<T> target, IEnumerable<T> values)
    {
        target.Clear();
        foreach (var value in values)
        {
            target.Add(value);
        }
    }
}
