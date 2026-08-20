# LagMic

**Make your microphone sound like a realistically bad voice-chat connection.**

[![.NET 8](https://img.shields.io/badge/.NET-8.0-512BD4?logo=dotnet)](https://dotnet.microsoft.com/)
[![Windows 10/11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?logo=windows11)](https://www.microsoft.com/windows/)
[![License: MIT](https://img.shields.io/badge/License-MIT-22c55e.svg)](LICENSE)

LagMic is a local-only Windows desktop app that sends live microphone audio through realistic packet loss, jitter, delay spikes, stutters, frozen fragments, connection cuts, and temporary codec-quality loss.

> [!IMPORTANT]
> LagMic is an early MVP. It currently needs a virtual audio cable to appear as a microphone in Discord, OBS, games, or meeting apps.

## Highlights

- Real-time processing with a clean bypass path
- Six built-in presets, from subtle instability to a completely unusable call
- Detailed controls for loss, jitter, latency, stutter, freezes, quality, and connection cuts
- Configurable global hotkeys that work while another app is focused
- Live input/output meters, network state, and effective-delay monitoring
- Custom presets and automatic settings persistence
- Fully local operation: no account, cloud service, telemetry, or audio recording
- Bounded audio buffers and a DSP engine designed to avoid blocking the real-time path

## Requirements

- Windows 10 22H2 or Windows 11, x64
- A physical microphone
- A virtual audio cable with render and capture endpoints, such as [VB-CABLE](https://vb-audio.com/Cable/)
- The [.NET 8 Desktop Runtime x64](https://dotnet.microsoft.com/en-us/download/dotnet/8.0) when using a framework-dependent build

The self-contained build does not require a separate .NET installation. Virtual-cable software is installed separately and is covered by its own license.

## Quick start

1. Install and enable a virtual audio cable. Restart Windows if its installer asks you to.
2. Launch LagMic.
3. Select your physical microphone under **Input microphone**.
4. Select the cable's render/input endpoint under **Output to virtual cable**. With VB-CABLE this is normally `CABLE Input`.
5. Select the cable's capture/output endpoint as the microphone in Discord, OBS, your game, or your meeting app. With VB-CABLE this is normally `CABLE Output`.
6. Click **Start routing**, speak, and confirm that both level meters move.
7. Choose a preset and click **Enable lag**.

Use headphones while testing. Do not route LagMic to your speakers, because that can create feedback.

```text
Physical microphone
        │
        ▼
     LagMic ──► virtual cable input/render endpoint
                         │
                         ▼
               virtual cable output/capture endpoint
                         │
                         ▼
               Discord / OBS / game / meeting app
```

## Presets

| Preset | Character |
| --- | --- |
| Slight Lag | Occasional jitter and clipped syllables while speech stays understandable |
| Packet Loss | Short missing pieces and occasional repeats with little baseline delay |
| Bad Wi-Fi | Correlated delay, breakup, repeats, and gradual recovery |
| 2009 Skype | Narrow, blocky voice quality with small freezes and old-call instability |
| McDonald's Wi-Fi | Congested public Wi-Fi with long buffering waves and uneven catch-up |
| Completely Unusable | Severe cuts, frozen fragments, seconds of delay, and aggressive quality loss |

Enable **Show detailed effect controls** to tune individual effects, then use **Save custom** to store the result under `%LOCALAPPDATA%\LagMic\Presets`.

## Default hotkeys

| Action | Hotkey |
| --- | --- |
| Toggle lag | `Ctrl+Alt+L` |
| Hold to lag | `Ctrl+Alt+H` |
| Trigger severe lag | `Ctrl+Alt+S` |
| Trigger a connection cut | `Ctrl+Alt+C` |
| Return to clean audio | `Ctrl+Alt+R` |

Hotkeys can be changed in the app. LagMic registers only the configured combinations and does not store arbitrary keystrokes.

## Build from source

Install the [.NET 8 SDK](https://dotnet.microsoft.com/en-us/download/dotnet/8.0), clone the repository, and run:

```powershell
dotnet restore LagMic.sln
dotnet build LagMic.sln -c Release --no-restore
dotnet test LagMic.sln -c Release --no-build
dotnet run --project src/LagMic.App/LagMic.App.csproj -c Release
```

To perform a WPF startup smoke test in a Windows desktop session:

```powershell
pwsh -NoProfile -File scripts/Smoke-Test-App.ps1
```

The test suite covers the deterministic lag model, packet-loss concealment, bounded buffers, format conversion, streaming resampling, and atomic settings storage.

## Create release packages

Build framework-dependent and self-contained Windows x64 ZIP files with:

```powershell
pwsh -NoProfile -File installer/publish.ps1
```

Packages are written to `artifacts/release`. To create the optional Windows installer, install [Inno Setup 6](https://jrsoftware.org/isinfo.php) and compile `installer/LagMic.iss` after the publish script finishes.

## How it works

LagMic captures the selected WASAPI microphone endpoint, converts it to 48 kHz mono floating-point audio, processes fixed 10 ms quanta, and renders the result to the selected virtual-cable endpoint.

```text
WASAPI capture
  → format conversion
  → bounded capture ring
  → 10 ms processing engine
  → bounded render ring
  → WASAPI render
```

The simulation uses a correlated network-state model instead of firing unrelated effects at random. A congested state can jointly increase latency, jitter, and loss; recovery then eases the stream back toward clean audio. Short missing regions use speech-oriented concealment, longer bursts decay toward comfort noise, and delay changes preserve voice pitch.

Capture, processing, rendering, logging, and the WPF UI run independently. Real-time callbacks use bounded storage and do not perform file I/O or UI dispatch.

## Repository layout

```text
src/
  LagMic.App/               WPF interface and application services
  LagMic.Audio.Windows/     WASAPI capture/render and format conversion
  LagMic.Core/              DSP and network-condition simulation
  LagMic.Infrastructure/    Settings storage and bounded logging
  LagMic.Platform.Windows/  Windows paths and global hotkeys
tests/                      Unit tests for audio, DSP, and persistence
presets/                    Built-in JSON presets
docs/                       Architecture, privacy, and audio research
installer/                  Release packaging and Inno Setup definition
scripts/                    Test and smoke-test helpers
```

For implementation details, see [Architecture](docs/architecture.md), [DSP engine design](docs/dsp-engine-design.md), and [voice-chat audio research](docs/voice-chat-audio-research.md).

## Privacy

LagMic processes audio in memory on your PC. It has no network client, account system, advertising, analytics, telemetry SDK, or crash uploader. It never writes microphone samples, encoded audio, or transcripts to disk.

Settings, custom presets, and bounded diagnostic logs are stored under `%LOCALAPPDATA%\LagMic`. Logs contain route lifecycle information, endpoint names, negotiated formats, and transport counters—not audio or general keyboard input. See the full [privacy notes](docs/privacy.md).

## Troubleshooting

<details>
<summary><strong>A device is missing</strong></summary>

- Click **Refresh devices**.
- In Windows **Settings → Privacy & security → Microphone**, allow desktop apps to use the microphone.
- Confirm that the endpoint is enabled in Windows sound settings.
- Restart Windows if the virtual cable was just installed.

</details>

<details>
<summary><strong>The destination app receives silence</strong></summary>

- Confirm that LagMic's input and output meters move.
- Make sure LagMic outputs to the cable's input/render endpoint.
- Make sure the destination app captures the cable's output/recording endpoint.
- Disable exclusive mode for the cable if another app has taken exclusive control.

</details>

<details>
<summary><strong>There is echo or feedback</strong></summary>

Use headphones, disable **Listen to this device** for the cable, and confirm that LagMic is not capturing its own cable output. LagMic does not automatically monitor processed audio through speakers.

</details>

<details>
<summary><strong>Audio crackles or transport corrections keep increasing</strong></summary>

Close apps using exclusive audio mode, prefer endpoints configured for 48 kHz, update the audio driver, and avoid Bluetooth hands-free profiles. A few corrections at startup can be normal; a continuously increasing count usually indicates a device or format problem.

</details>

## Current limitations

- A third-party virtual audio cable is required; LagMic does not install a virtual microphone driver.
- Initial builds target x64 Windows 10/11 only.
- Reconnect or replace a disconnected device, refresh the list, and restart routing; automatic reconnection is not included in this MVP.
- A 48 kHz endpoint format gives the best results with the current streaming linear resampler.
- Automated tests do not replace a physical microphone and virtual-cable soak test on each Windows/audio-driver combination.
- Some locked-down environments may block the narrowly scoped keyboard hook used for hold-to-lag key-up tracking.

## License

LagMic is available under the [MIT License](LICENSE). Third-party notices are listed in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
