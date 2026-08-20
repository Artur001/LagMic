# LagMic architecture plan

Status: approved implementation baseline for the MVP  
Platform: Windows 10/11 x64  
Runtime: .NET 8 LTS, C# 12

## Decision summary

LagMic will be a WPF desktop application with a platform-neutral audio-processing core and a Windows-specific WASAPI adapter. The MVP sends processed samples to the render side of an installed virtual audio cable; voice applications select that cable's corresponding capture endpoint. A small output-routing interface keeps this replaceable by a future LagMic virtual microphone without changing DSP or UI code.

This stack is the best balance for the product:

- WPF is included with the Windows .NET desktop runtime, is mature on Windows 10/11, and has no paid runtime or designer dependency.
- C# makes the UI, device lifecycle, settings, diagnostics, and tests substantially easier to maintain than a native C++ application.
- NAudio provides thin, MIT-licensed access to Windows Core Audio/WASAPI. It avoids writing fragile COM interop while still allowing event-driven WASAPI and explicit control of buffers and formats.
- A preallocated, single-owner DSP loop avoids garbage collection and locking in the real-time path. C# is suitable here provided these constraints are enforced and measured.
- Rust was rejected for the MVP because it is not installed in the current environment, Windows desktop UI choices add integration cost, and it would not remove the need to solve WASAPI/driver distribution. C++ was rejected because it adds significantly more memory-safety and UI/packaging complexity without a required latency advantage for 10 ms voice frames. WinUI 3 was rejected because it adds Windows App SDK deployment and lifecycle complexity that LagMic does not need.

## Repository and projects

```text
LagMic/
  LagMic.sln
  Directory.Build.props
  src/
    LagMic.App/                  WPF views, view models, composition root
    LagMic.Core/                 DSP, network model, presets and shared contracts
    LagMic.Audio.Windows/        WASAPI capture/render, devices, conversions
    LagMic.Platform.Windows/     hotkeys, app paths, power/session integration
    LagMic.Infrastructure/       JSON settings and asynchronous file logging
  presets/                       built-in human-readable JSON presets
  tests/
    LagMic.Core.Tests/           deterministic DSP and model tests
    LagMic.Audio.Windows.Tests/  adapter/format/ring-buffer tests
    LagMic.App.Tests/            view-model/settings tests
  docs/
  installer/
```

Dependencies must be pinned centrally. The intended dependency set is deliberately small: NAudio, Microsoft.Extensions.DependencyInjection (or a similarly small composition mechanism), and xUnit test packages. WPF, System.Text.Json, channels, tracing, and most infrastructure come from .NET. No cloud service, account, telemetry SDK, codec patent dependency, or paid package is permitted.

## Runtime data flow

```text
Physical capture endpoint (WASAPI)
  -> native-to-float conversion / channel downmix / clock-domain resample to 48 kHz mono
  -> bounded capture SPSC ring
  -> 10 ms processing loop (480 samples)
       -> immutable config snapshot
       -> connection-state model
       -> modular lag DSP + limiter/fades
       -> meter snapshot
  -> bounded render SPSC ring
  -> resample / channel map / float-to-native conversion
  -> selected render endpoint (virtual cable input)
  -> cable capture endpoint (virtual cable output)
  -> Discord, OBS, game, Teams, etc.
```

The UI never touches audio buffers. Capture, processing, and rendering each have a clear owner. The processing thread is the sole owner of all mutable simulation/DSP state.

## Canonical audio contract

- Internal format: 48,000 Hz, mono, IEEE float32, normalized to `[-1, 1]`.
- Processing quantum: 480 samples / 10 ms.
- Endpoint buffers are interleaved when an endpoint has multiple channels. Conversion at the Windows boundary downmixes capture to mono and duplicates/maps mono for render.
- Endpoint sample rate, channel count, bit depth, and sample encoding are negotiated rather than assumed. The boundary adapter converts between the negotiated native format and the canonical format.
- Resampling state is persistent across packets; packet boundaries must not reset it.
- DSP modules receive non-escaping spans over preallocated memory. They must not allocate, block, acquire contended locks, perform I/O, log, enumerate devices, or call the UI.
- A monotonic sample clock, not wall time, drives DSP events. One optional deterministic seed makes tests and bug reproduction exact.

Conceptual core contracts (names may be refined once during scaffolding, semantics may not drift independently):

```csharp
public interface IAudioProcessor : IDisposable
{
    void Reset(AudioFormat format, int seed);
    void Process(ReadOnlySpan<float> input, Span<float> output,
                 in ProcessingContext context);
}

public interface IAudioSession : IAsyncDisposable
{
    AudioSessionState State { get; }
    AudioSessionMetrics GetMetrics();
    Task StartAsync(AudioRoute route, CancellationToken cancellationToken);
    Task StopAsync(CancellationToken cancellationToken);
}

public interface IAudioDeviceCatalog
{
    IReadOnlyList<AudioDeviceInfo> GetCaptureDevices();
    IReadOnlyList<AudioDeviceInfo> GetRenderDevices();
    event EventHandler<AudioDevicesChangedEventArgs> DevicesChanged;
}

public interface IProcessedAudioSink : IAsyncDisposable
{
    Task StartAsync(AudioSinkRequest request, CancellationToken cancellationToken);
    void Stop();
}
```

`IProcessedAudioSink` is the replacement seam between the virtual-cable MVP and a future first-party endpoint. Core and UI models use stable endpoint IDs, not NAudio objects or Windows COM interfaces.

## Windows audio implementation

Enumerate active capture/render endpoints with Windows Core Audio and persist the opaque endpoint ID returned by Windows, never a friendly name. Device-notification callbacks only enqueue a control-plane event; they do not open, close, or mutate streams. Treat microphone privacy denial (`E_ACCESSDENIED`) as a distinct actionable UI state.

Use shared-mode, event-driven WASAPI. Prefer `IAudioClient3` and the legal shared engine period nearest 5 ms (rounded to the fundamental period and clamped to the endpoint range); fall back to 10 ms/default if measurements show excessive CPU/glitches or another client has locked the period, and finally to ordinary `IAudioClient` shared event mode. NAudio supplies most Core Audio interop; a narrow internal COM wrapper may be used for APIs it does not expose. Do not use exclusive mode by default.

Open endpoints in their mix formats and convert explicitly. Capture uses the communications stream category. Render-to-cable uses Media/Other to avoid unnecessary communications-session ducking. Raw capture is an advanced opt-in only when the endpoint reports raw-processing support; forcing it would unexpectedly remove useful OEM microphone processing.

Capture drains every available packet on each event and respects WASAPI silent, data-discontinuity, and timestamp-error flags. Render derives writable frames from buffer size minus current padding; missing frames are explicitly released as silence. Stream-owning threads initialize COM MTA. Real-time audio threads register with MMCSS and revert registration on exit; do not use time-critical process/thread priority.

## Threading, buffering, and shutdown

The session owns three real-time participants:

1. The event-driven WASAPI capture callback copies/converts an available packet into the preallocated capture ring and returns promptly.
2. One dedicated processing thread reads exact 10 ms quanta, runs the engine, and writes the render ring. It should use Multimedia Class Scheduler Service characteristics suitable for audio when supported and revert them on exit.
3. The event-driven WASAPI render callback drains exactly the requested frame count into the endpoint buffer and returns promptly.

Rings are bounded, power-of-two, single-producer/single-consumer structures with monotonic indices. Start with 100-250 ms transport capacity on each side and a normal target fill of only 2-3 endpoint quanta; effect delay storage is separate and sized from the validated maximum-latency setting, with a hard cap such as five seconds. Capacity is not normal latency.

The physical microphone and virtual cable have independent hardware clocks even when both report 48 kHz. A persistent streaming clock-domain adapter is therefore mandatory; without it, a clean long-running session will eventually underflow or overflow. Slowly adjust resampling ratio from output-ring occupancy with a stable PI controller, initially clamped around +/-1000 ppm, and reserve frame drops/insertion for discontinuity recovery beyond that range. SpeexDSP is a viable BSD-3-Clause resampler candidate if its wrapper can prove no steady-state allocation. Instrument occupancy and ratio, never sample contents.

Policies are explicit:

- Capture overflow: drop the oldest complete quantum, increment a counter, and apply a short edge fade. Never let old voice create unbounded latency.
- Processing input underflow: synthesize silence, preserve the sample clock, and increment a counter.
- Render underflow: fill the missing frames with silence using a short de-click ramp and increment a counter.
- Render overflow/backlog: discard oldest complete frames to return toward the target fill level; report a discontinuity.
- Device invalidation: transition once to `Recovering`, stop callbacks, dispose clients off the callback, refresh devices, and attempt bounded reconnection only when the same stable endpoint returns. Otherwise remain safely stopped and notify the UI.
- Shutdown: stop accepting UI commands, signal capture, stop/join processing, stop render, then release COM/device objects. Every stop/dispose path is idempotent.

Audio glitches produce counters and state changes, not callback log writes. A non-real-time diagnostics pump periodically snapshots counters and logs rate-limited warnings. Instrument the negotiated period, buffer size, `IAudioClient::GetStreamLatency`, clock correction, discontinuities, and high-water marks; do not promise end-to-end latency until it has been measured through the selected cable.

## MVP cable and future virtual microphone

The default documented routing is VB-CABLE because it is mature and supports Windows 10/11 x64:

```text
LagMic render -> CABLE Input (VB-Audio Virtual Cable)
receiving app <- CABLE Output (VB-Audio Virtual Cable)
```

VB-CABLE is donationware/proprietary, not an open-source library. It is user-installed and must not be silently bundled or described as OSS without a distribution-license review. For troubleshooting, recommend matching both cable endpoint Advanced formats to 48 kHz and disabling exclusive ownership. Detect endpoints by stored ID and capability, never by the English names above. A strict-OSS experimental route may use VirtualDrivers/Virtual-Audio-Driver (MIT), but it remains substantially less proven and must pass security, device-loss, and soak gates before becoming a default.

A general desktop user-mode API or Audio Processing Object cannot create a microphone endpoint visible to every Windows application. A first-party LagMic endpoint requires an audio driver. Preserve the render-endpoint/router contract so the application continues to write to a render side and requires no DSP/backend redesign.

The post-MVP driver recommendation is a separately shipped minimal ACX 1.1/KMDF x64 package for supported Windows 10 2004+ and Windows 11, informed by Microsoft's SysVAD sample. It exposes `LagMic Cable Input` as WaveRT render and bridges a bounded nonpaged ring to `LagMic Virtual Microphone` as WaveRT capture. Start with 48 kHz mono PCM, topology volume/mute, accurate positions/notifications, silence when no writer exists, and correct PnP/power/uninstall. All lag DSP stays in user mode. Do not ship the broad SysVAD sample or unnecessary offload, sideband, keyword, APO, custom IOCTL, or shared-memory features.

Free test-signing is suitable only for development because it requires Windows test mode and can conflict with Secure Boot policy. Retail distribution on modern Windows requires Microsoft portal signing; current Microsoft guidance requires an EV code-signing certificate for hardware registration, and a production-quality release should pass HLK/dashboard signing rather than rely on testing-only attestation. EV certificate, HLK lab time, HVCI/Secure Boot validation, Driver Verifier, install/upgrade/rollback/uninstall, sleep/hibernate, app-crash, writer-loss, and soak testing make a production first-party driver non-zero-cost. It therefore remains a separate post-MVP product/release stream.

## Processing and connection model

`LagSimulationEngine` owns a preallocated rolling history/delay store and an ordered module chain. It first advances a centralized `NetworkConditionModel`, then derives a per-quantum `NetworkFramePlan`. DSP modules consume that correlated plan rather than firing unrelated timers.

```text
Good -> MinorJitter -> Congested -> PacketLoss/LatencySpike -> Recovery -> Good
                         \-> ConnectionCut -> Recovery
```

State transition likelihoods, dwell-time ranges, and severity ranges come from the preset. A bad state can jointly increase delay/jitter/loss, reduce bandwidth and resolution, and schedule a repeat/freeze. Recovery gradually restores quality and may release queued speech according to the preset. Modules remain independently switchable but share the plan and sample clock.

Recommended module order:

1. state/event plan
2. delay/jitter/buffering timeline
3. dropout/connection-cut envelope
4. stutter/freeze/repeat selection from history
5. temporary quality degradation (band-limit, sample-rate reduction, quantization/frame concealment)
6. transition smoothing and hard safety limiter

Bypass still traverses capture/render conversion but skips simulated delay. Enabling or disabling lag crossfades clean and processed signals over a short fixed interval. `Return to clean` clears queued impaired audio so delayed speech cannot unexpectedly emerge later.

## Configuration, presets, and commands

There are three distinct models:

- `LagPreset`: versioned, human-readable effect/network parameters, stored as JSON.
- `AppSettings`: selected stable endpoint IDs, UI preferences, hotkey bindings, current/custom preset and schema version.
- `ProcessingConfig`: immutable, validated, normalized runtime snapshot derived from preset + master intensity + overrides.

UI edits are validated off the audio thread and published using atomic reference exchange. The processing loop reads the reference only at a quantum boundary. It never deserializes or locks around settings. One-shot hotkey/UI actions use a bounded SPSC command queue with enum commands and small value payloads. Safety commands (`ReturnToClean`, `Stop`) have reserved capacity or a separate atomic flag so they cannot be lost to a full queue.

Built-in presets ship as read-only application content. User presets and settings are atomically written under `%LOCALAPPDATA%\LagMic`; write a temporary file in that same directory, flush, then replace the previous file. Preserve a last-known-good backup. Invalid or future fields yield a visible diagnostic and safe defaults rather than a startup crash. Use `JsonExtensionData` or an explicit migration layer so compatible unknown fields survive edits.

## UI contract

WPF uses MVVM. The view model depends only on application services and immutable snapshots:

- `IAudioDeviceCatalog` for choices and device-change notifications.
- `IAudioSessionController` for start/stop/route changes and state.
- `IProcessingControl` for config snapshots and one-shot commands.
- `ISettingsStore` and `IPresetStore` for persistence.
- `IHotkeyService` for registering validated bindings.

Audio metrics are published as a small immutable snapshot (input peak/RMS, output peak, underrun/overflow counts, current network state, effective delay). The UI samples the latest snapshot at about 20-30 Hz. Audio threads never dispatch to WPF.

Switching devices is a controlled session restart, not an in-place COM mutation. Disable conflicting route controls while the transition is active, keep the window responsive, and expose `Starting`, `RunningClean`, `RunningLagged`, `Recovering`, `Stopped`, and `Faulted` states.

## Global hotkeys

`LagMic.Platform.Windows` wraps Win32 `RegisterHotKey`/`UnregisterHotKey` on the WPF window message source. It registers:

- toggle lag
- hold-to-lag
- trigger severe lag
- trigger connection cut
- return to clean

`RegisterHotKey` is reliable for press/toggle actions but does not supply key-up semantics. Hold-to-lag therefore uses a narrowly scoped low-level keyboard hook only while that binding is enabled; its callback only updates an atomic key-state/queues a command and immediately returns. Never process audio, save settings, or log from the hook. Reject reserved/conflicting combinations and show registration failures. Unhook and unregister during deterministic shutdown.

## Logging, privacy, and observability

Logging is asynchronous and bounded. Human-readable rolling text logs go under `%LOCALAPPDATA%\LagMic\Logs`, with a small retention and size limit. Include UTC timestamp, level, component, session correlation ID, and structured properties.

Log session/device IDs and friendly names, negotiated formats, start/stop/recovery, settings validation failures, exception details, and rate-limited buffer/discontinuity counters. Do not log samples, encoded audio, transcripts, raw buffer dumps, keystrokes, account identifiers, or telemetry. LagMic has no network client. A support bundle, if later added, must be an explicit local user action and exclude microphone data.

## Error and lifecycle boundaries

- The composition root catches unhandled UI/task exceptions, writes a final diagnostic when safe, and offers restart; it must not pretend a corrupted audio session is still active.
- COM/WASAPI HRESULTs are translated into typed session failures with endpoint context.
- Device enumeration failure leaves an empty selector with actionable status, not a crash.
- Audio callbacks catch at the outermost adapter boundary, zero the affected buffer when required, increment a fault signal, and ask the controller to stop/recover outside the callback.
- App startup never auto-enables capture after a crash unless the user explicitly opted in and the previous shutdown was clean.

## Performance targets and proof

Initial measurable targets on a typical x64 desktop:

- canonical clean processing quantum: 10 ms
- no managed allocation in steady-state capture, process, or render paths
- no blocking/contended locks in those paths
- bounded memory independent of session duration
- clean-route application buffering normally below 40 ms, excluding the physical device and virtual cable
- UI metric refresh at 20-30 Hz without audio-thread dispatch
- stable eight-hour synthetic run with no increasing working set or unbounded queue depth

Tests and benchmarks must cover deterministic seeded event sequences, circular-buffer wrap/overflow/underflow, no NaN/Inf, output bounds, transitions, format/channel conversion, malformed JSON, rapid toggling, cancellation/idempotent disposal, simulated device invalidation, and long-running allocation/queue stability. Real endpoint tests are explicitly labeled integration tests because CI machines may have no usable audio device.

## Delivery sequence

1. Scaffold projects and freeze shared contracts.
2. Prove physical capture -> selected render endpoint with meters and clean routing.
3. Add bounded transport, deterministic DSP modules, and invariant tests.
4. Add the correlated network-state model and tune presets using recorded synthetic speech only in tests; the application itself never records.
5. Add WPF controls, device recovery, settings, presets, and hotkeys.
6. Exercise real virtual-cable routing, soak/device-loss tests, packaging, license inventory, and user documentation.

The first-party virtual microphone remains a separately versioned future component. It must not delay or leak driver-specific types into the MVP.

## Windows audio research references

- [Microsoft: Low Latency Audio](https://learn.microsoft.com/en-us/windows-hardware/drivers/audio/low-latency-audio)
- [Microsoft: IAudioClient3 shared engine periods](https://learn.microsoft.com/en-us/windows/win32/api/audioclient/nf-audioclient-iaudioclient3-getsharedmodeengineperiod)
- [Microsoft: Device events](https://learn.microsoft.com/en-us/windows/win32/coreaudio/device-events)
- [Microsoft: Recovering from an invalid-device error](https://learn.microsoft.com/en-us/windows/win32/coreaudio/recovering-from-an-invalid-device-error)
- [Microsoft: ACX overview](https://learn.microsoft.com/en-us/windows-hardware/drivers/audio/acx-audio-class-extensions-overview)
- [Microsoft: ACX version overview](https://learn.microsoft.com/en-us/windows-hardware/drivers/audio/acx-version-overview)
- [Microsoft Windows driver samples: SysVAD](https://github.com/microsoft/Windows-driver-samples/tree/main/audio/sysvad)
- [Microsoft: Driver-signing offerings](https://learn.microsoft.com/en-us/windows-hardware/drivers/dashboard/driver-signing-offerings)
- [VB-Audio: VB-CABLE](https://vb-audio.com/Cable/)
- [VB-Audio licensing](https://vb-audio.com/Services/licensing.htm)
