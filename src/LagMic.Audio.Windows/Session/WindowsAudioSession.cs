using LagMic.Core.Audio;
using LagMic.Core.Processing;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using System.Runtime.InteropServices;

namespace LagMic.Audio.Windows.Session;

/// <summary>Owns a physical WASAPI capture -> LagMic DSP -> selected render endpoint route.</summary>
public sealed class WindowsAudioSession : IAudioSession
{
    private const int QuantumFrames = LagSimulationEngine.QuantumFrames;
    private readonly SemaphoreSlim _lifecycle = new(1, 1);
    private readonly LagSimulationEngine _processor;
    private readonly Action<string>? _diagnosticLog;
    private readonly SpscFloatRingBuffer _captureRing = new(48_000 / 2);
    private readonly SpscFloatRingBuffer _renderRing = new(48_000 / 2);
    private readonly float[] _captureMonoScratch = new float[65_536];
    private readonly float[] _captureCanonicalScratch = new float[131_072];
    private readonly float[] _processInput = new float[QuantumFrames];
    private readonly float[] _processOutput = new float[QuantumFrames];
    private readonly AutoResetEvent _captureAvailable = new(false);
    private readonly ManualResetEventSlim _renderPrefillReady = new(false);
    private readonly ManualResetEventSlim _faultCleanupComplete = new(true);
    private MMDeviceEnumerator? _enumerator;
    private MMDevice? _captureDevice;
    private MMDevice? _renderDevice;
    private WasapiCapture? _capture;
    private WasapiOut? _render;
    private CanonicalRenderWaveProvider? _renderProvider;
    private StreamingLinearResampler? _captureResampler;
    private CancellationTokenSource? _runCancellation;
    private Thread? _processingThread;
    private long _samplePosition;
    private long _captureOverruns;
    private long _captureUnderruns;
    private long _renderOverruns;
    private string? _lastError;
    private int _state = (int)AudioSessionState.Stopped;
    private int _lagEnabled;
    private int _faultCleanupScheduled;
    private int _inputDiscontinuityPending;
    private bool _disposed;

    public WindowsAudioSession(
        LagSimulationEngine? processor = null,
        Action<string>? diagnosticLog = null)
    {
        _processor = processor ?? new LagSimulationEngine();
        _diagnosticLog = diagnosticLog;
    }

    public AudioSessionState State => (AudioSessionState)Volatile.Read(ref _state);

    public AudioSessionMetrics GetMetrics()
    {
        var processing = _processor.GetMetrics();
        return new AudioSessionMetrics(
            State,
            processing.NetworkState,
            processing.EffectiveDelayMs,
            processing.InputPeak,
            processing.OutputPeak,
            Interlocked.Read(ref _captureOverruns),
            Interlocked.Read(ref _captureUnderruns),
            Interlocked.Read(ref _renderOverruns),
            _renderProvider?.Underruns ?? 0,
            Volatile.Read(ref _lastError));
    }

    public void PublishConfig(ProcessingConfig config)
    {
        _processor.PublishConfig(config);
        Volatile.Write(ref _lagEnabled, config.Enabled ? 1 : 0);
        UpdateRunningState();
    }

    public bool TrySendCommand(ProcessingCommand command)
    {
        if (command.Type == ProcessingCommandType.DisableLag)
        {
            _processor.RequestReturnToClean();
            Volatile.Write(ref _lagEnabled, 0);
            UpdateRunningState();
            return true;
        }

        if (!_processor.TryEnqueueCommand(command))
        {
            return false;
        }

        switch (command.Type)
        {
            case ProcessingCommandType.ToggleLag:
                Interlocked.Exchange(ref _lagEnabled, Volatile.Read(ref _lagEnabled) == 0 ? 1 : 0);
                break;
            case ProcessingCommandType.EnableLag:
            case ProcessingCommandType.TriggerSevereLag:
            case ProcessingCommandType.TriggerConnectionCut:
                Volatile.Write(ref _lagEnabled, 1);
                break;
        }

        UpdateRunningState();
        return true;
    }

    public Task StartAsync(AudioRoute route, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(route);
        ObjectDisposedException.ThrowIf(_disposed, this);
        return Task.Run(() => StartCore(route, cancellationToken), cancellationToken);
    }

    private void StartCore(AudioRoute route, CancellationToken cancellationToken)
    {
        // A fault is published immediately for diagnostics, but its device callbacks and
        // COM objects may still be unwinding. Never let a restart race that cleanup.
        EnterLifecycleAfterFaultCleanup(cancellationToken);
        try
        {
            if (State is not AudioSessionState.Stopped and not AudioSessionState.Faulted)
            {
                throw new InvalidOperationException("The audio session is already active.");
            }

            Volatile.Write(ref _state, (int)AudioSessionState.Starting);
            _lastError = null;
            Volatile.Write(ref _faultCleanupScheduled, 0);
            Volatile.Write(ref _inputDiscontinuityPending, 0);
            _captureRing.Clear();
            _renderRing.Clear();
            _renderPrefillReady.Reset();
            _samplePosition = 0;
            Interlocked.Exchange(ref _captureOverruns, 0);
            Interlocked.Exchange(ref _captureUnderruns, 0);
            Interlocked.Exchange(ref _renderOverruns, 0);
            _processor.Reset(AudioFormat.Canonical, Random.Shared.Next());

            _enumerator = new MMDeviceEnumerator();
            _captureDevice = _enumerator.GetDevice(route.CaptureDeviceId);
            _renderDevice = _enumerator.GetDevice(route.RenderDeviceId);
            _capture = new WasapiCapture(_captureDevice, true, 10);
            if (!SampleConversion.IsSupported(_capture.WaveFormat))
            {
                throw new NotSupportedException(
                    $"Capture device '{_captureDevice.FriendlyName}' uses unsupported format '{_capture.WaveFormat}'. " +
                    "LagMic supports 8/16/24/32-bit PCM and 32-bit IEEE float audio.");
            }

            _captureResampler = new StreamingLinearResampler(_capture.WaveFormat.SampleRate, 48_000);

            WaveFormat renderFormat;
            using (var renderAudioClient = _renderDevice.AudioClient)
            {
                renderFormat = renderAudioClient.MixFormat;
            }

            _renderProvider = new CanonicalRenderWaveProvider(_renderRing, renderFormat);
            _render = new WasapiOut(_renderDevice, AudioClientShareMode.Shared, true, 10);
            _render.Init(_renderProvider);
            LogDiagnostic(
                $"Starting audio route: capture '{_captureDevice.FriendlyName}' ({_capture.WaveFormat}); " +
                $"render '{_renderDevice.FriendlyName}' ({renderFormat}).");

            _capture.DataAvailable += OnCaptureData;
            _capture.RecordingStopped += OnCaptureStopped;
            _render.PlaybackStopped += OnRenderStopped;

            _runCancellation = new CancellationTokenSource();
            _processingThread = new Thread(() => ProcessingLoop(_runCancellation.Token))
            {
                IsBackground = true,
                Name = "LagMic audio processor",
                Priority = ThreadPriority.AboveNormal,
            };
            _processingThread.Start();
            _capture.StartRecording();

            var prefillResult = WaitHandle.WaitAny(
                [_renderPrefillReady.WaitHandle, cancellationToken.WaitHandle, _runCancellation.Token.WaitHandle],
                TimeSpan.FromSeconds(3));
            if (prefillResult == WaitHandle.WaitTimeout)
            {
                throw new TimeoutException("The microphone did not provide audio for render startup.");
            }

            cancellationToken.ThrowIfCancellationRequested();
            if (_runCancellation.IsCancellationRequested)
            {
                throw new InvalidOperationException(_lastError ?? "The audio stream stopped during startup.");
            }

            _render.Play();
            Volatile.Write(ref _state, Volatile.Read(ref _lagEnabled) == 0
                ? (int)AudioSessionState.RunningClean
                : (int)AudioSessionState.RunningLagged);
        }
        catch (Exception exception)
        {
            _lastError = exception.Message;
            Volatile.Write(ref _state, (int)AudioSessionState.Faulted);
            _runCancellation?.Cancel();
            _captureAvailable.Set();
            if (_processingThread is { IsAlive: true } thread)
            {
                thread.Join(TimeSpan.FromSeconds(2));
            }

            DisposeAudioObjects();
            throw;
        }
        finally
        {
            _lifecycle.Release();
        }
    }

    public Task StopAsync(CancellationToken cancellationToken = default)
    {
        return Task.Run(() => StopCore(cancellationToken), cancellationToken);
    }

    private void StopCore(CancellationToken cancellationToken)
    {
        EnterLifecycleAfterFaultCleanup(cancellationToken);
        try
        {
            if (State == AudioSessionState.Stopped)
            {
                return;
            }

            Volatile.Write(ref _state, (int)AudioSessionState.Stopping);
            try
            {
                try
                {
                    _capture?.StopRecording();
                }
                catch (Exception exception)
                {
                    _lastError = exception.Message;
                }

                _runCancellation?.Cancel();
                _captureAvailable.Set();
                if (_processingThread is { IsAlive: true } thread && !thread.Join(TimeSpan.FromSeconds(2)))
                {
                    _lastError = "The audio processor did not stop within two seconds.";
                }

                try
                {
                    _render?.Stop();
                }
                catch (Exception exception)
                {
                    _lastError = exception.Message;
                }
            }
            finally
            {
                var transportSummary = FormatTransportSummary();
                DisposeAudioObjects();
                Volatile.Write(ref _state, (int)AudioSessionState.Stopped);
                LogDiagnostic($"Audio route stopped. {transportSummary}");
            }
        }
        finally
        {
            _lifecycle.Release();
        }
    }

    private void OnCaptureData(object? sender, WaveInEventArgs args)
    {
        try
        {
            var format = _capture?.WaveFormat;
            var resampler = _captureResampler;
            if (format is null || resampler is null)
            {
                return;
            }

            var source = args.Buffer.AsSpan(0, args.BytesRecorded);
            var bytesPerFrame = format.BlockAlign;
            while (!source.IsEmpty)
            {
                var maximumFramesForOutput = Math.Max(
                    1,
                    (int)(((long)_captureCanonicalScratch.Length - 2L) * format.SampleRate / 48_000L));
                var frames = Math.Min(source.Length / bytesPerFrame, Math.Min(_captureMonoScratch.Length, maximumFramesForOutput));
                if (frames == 0)
                {
                    break;
                }

                var byteCount = frames * bytesPerFrame;
                var converted = SampleConversion.ToMonoFloat(source[..byteCount], format, _captureMonoScratch);
                var resampled = resampler.Process(_captureMonoScratch.AsSpan(0, converted), _captureCanonicalScratch);
                var dropped = _captureRing.WriteDroppingOldest(_captureCanonicalScratch.AsSpan(0, resampled));
                if (dropped > 0)
                {
                    Interlocked.Add(ref _captureOverruns, dropped);
                    Volatile.Write(ref _inputDiscontinuityPending, 1);
                }

                source = source[byteCount..];
            }

            _captureAvailable.Set();
        }
        catch (Exception exception)
        {
            SignalFault(exception);
        }
    }

    private void ProcessingLoop(CancellationToken cancellationToken)
    {
        var mmcssHandle = TryEnableMmcss();
        try
        {
            WaitHandle[] signals = [_captureAvailable, cancellationToken.WaitHandle];
            var inputFrames = 0;
            while (!cancellationToken.IsCancellationRequested)
            {
                if (WaitHandle.WaitAny(signals) == 1)
                {
                    break;
                }

                while (!cancellationToken.IsCancellationRequested)
                {
                    inputFrames += _captureRing.Read(_processInput.AsSpan(inputFrames));
                    if (inputFrames < QuantumFrames)
                    {
                        // WASAPI packet sizes are not guaranteed to align to the DSP quantum.
                        // Retain an ordinary short read until the capture clock supplies the rest.
                        break;
                    }

                    var discontinuous = Interlocked.Exchange(ref _inputDiscontinuityPending, 0) != 0;
                    var context = new ProcessingContext(_samplePosition, discontinuous);
                    _processor.Process(_processInput, _processOutput, context);
                    _samplePosition += QuantumFrames;
                    inputFrames = 0;

                    var dropped = _renderRing.WriteDroppingOldest(_processOutput);
                    if (dropped > 0)
                    {
                        Interlocked.Add(ref _renderOverruns, dropped);
                    }

                    if (_renderProvider is { } provider && _renderRing.Count >= provider.StartupFillFrames)
                    {
                        _renderPrefillReady.Set();
                    }
                }
            }
        }
        catch (Exception exception)
        {
            SignalFault(exception);
        }
        finally
        {
            if (mmcssHandle != IntPtr.Zero)
            {
                _ = AvRevertMmThreadCharacteristics(mmcssHandle);
            }
        }
    }

    private static IntPtr TryEnableMmcss()
    {
        try
        {
            return AvSetMmThreadCharacteristics("Pro Audio", out _);
        }
        catch (DllNotFoundException)
        {
            return IntPtr.Zero;
        }
        catch (EntryPointNotFoundException)
        {
            return IntPtr.Zero;
        }
    }

    [DllImport("avrt.dll", CharSet = CharSet.Unicode, EntryPoint = "AvSetMmThreadCharacteristicsW")]
    private static extern IntPtr AvSetMmThreadCharacteristics(string taskName, out uint taskIndex);

    [DllImport("avrt.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool AvRevertMmThreadCharacteristics(IntPtr avrtHandle);

    private void OnCaptureStopped(object? sender, StoppedEventArgs args)
    {
        if (args.Exception is not null && State is not AudioSessionState.Stopping)
        {
            SignalFault(args.Exception);
        }
    }

    private void OnRenderStopped(object? sender, StoppedEventArgs args)
    {
        if (args.Exception is not null && State is not AudioSessionState.Stopping)
        {
            SignalFault(args.Exception);
        }
    }

    private void SignalFault(Exception exception)
    {
        if (State is AudioSessionState.Stopping or AudioSessionState.Stopped)
        {
            return;
        }

        if (Interlocked.CompareExchange(ref _faultCleanupScheduled, 1, 0) == 0)
        {
            _faultCleanupComplete.Reset();
            _lastError = exception.Message;
            Volatile.Write(ref _state, (int)AudioSessionState.Faulted);
            _runCancellation?.Cancel();
            _captureAvailable.Set();
            _ = Task.Run(CleanupAfterFault);
        }
    }

    private void CleanupAfterFault()
    {
        _lifecycle.Wait();
        try
        {
            try
            {
                _capture?.StopRecording();
            }
            catch
            {
            }

            _runCancellation?.Cancel();
            _captureAvailable.Set();
            if (_processingThread is { IsAlive: true } thread && thread != Thread.CurrentThread)
            {
                thread.Join(TimeSpan.FromSeconds(2));
            }

            try
            {
                _render?.Stop();
            }
            catch
            {
            }

            var transportSummary = FormatTransportSummary();
            DisposeAudioObjects();
            Volatile.Write(ref _state, (int)AudioSessionState.Faulted);
            LogDiagnostic($"Audio route faulted and cleanup completed: {_lastError}. {transportSummary}");
        }
        finally
        {
            _lifecycle.Release();
            _faultCleanupComplete.Set();
        }
    }

    private void EnterLifecycleAfterFaultCleanup(CancellationToken cancellationToken)
    {
        while (true)
        {
            _faultCleanupComplete.Wait(cancellationToken);
            _lifecycle.Wait(cancellationToken);
            if (_faultCleanupComplete.IsSet)
            {
                return;
            }

            // A fault won the race between the first wait and semaphore acquisition.
            // Let its cleanup take the semaphore before retrying this lifecycle action.
            _lifecycle.Release();
        }
    }

    private void UpdateRunningState()
    {
        var state = State;
        if (state is AudioSessionState.RunningClean or AudioSessionState.RunningLagged)
        {
            Volatile.Write(ref _state, Volatile.Read(ref _lagEnabled) == 0
                ? (int)AudioSessionState.RunningClean
                : (int)AudioSessionState.RunningLagged);
        }
    }

    private void DisposeAudioObjects()
    {
        try
        {
            if (_capture is not null)
            {
                _capture.DataAvailable -= OnCaptureData;
                _capture.RecordingStopped -= OnCaptureStopped;
            }

            if (_render is not null)
            {
                _render.PlaybackStopped -= OnRenderStopped;
            }
        }
        catch
        {
            // Endpoint invalidation may make event removal throw. Remaining resources
            // are still released independently below.
        }

        DisposeSafely(_capture);
        DisposeSafely(_render);
        DisposeSafely(_captureDevice);
        DisposeSafely(_renderDevice);
        DisposeSafely(_enumerator);
        DisposeSafely(_runCancellation);
        _capture = null;
        _render = null;
        _captureDevice = null;
        _renderDevice = null;
        _enumerator = null;
        _runCancellation = null;
        _processingThread = null;
        _renderProvider = null;
        _captureResampler = null;
    }

    private static void DisposeSafely(IDisposable? resource)
    {
        try
        {
            resource?.Dispose();
        }
        catch
        {
            // Stop/device-loss cleanup is best effort and must remain idempotent.
        }
    }

    private string FormatTransportSummary() =>
        $"Transport counters: capture overruns={Interlocked.Read(ref _captureOverruns)}, " +
        $"capture underruns={Interlocked.Read(ref _captureUnderruns)}, " +
        $"render overruns={Interlocked.Read(ref _renderOverruns)}, " +
        $"render underruns={_renderProvider?.Underruns ?? 0}.";

    private void LogDiagnostic(string message)
    {
        try
        {
            _diagnosticLog?.Invoke(message);
        }
        catch
        {
            // Diagnostics must never affect device lifecycle or the real-time path.
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_disposed)
        {
            return;
        }

        await StopAsync().ConfigureAwait(false);
        _disposed = true;
        _processor.Dispose();
        _captureAvailable.Dispose();
        _renderPrefillReady.Dispose();
        _faultCleanupComplete.Dispose();
        _lifecycle.Dispose();
    }
}
