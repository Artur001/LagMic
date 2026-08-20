# First-party virtual microphone research

## MVP decision

The MVP targets an installed virtual audio cable. LagMic renders processed audio to the cable's playback endpoint, while voice applications capture the paired recording endpoint. This keeps the application entirely user-mode and lets the audio engine, UI, persistence, and failure recovery mature before taking on driver distribution.

## Why a first-party endpoint is separate work

A microphone that appears globally in classic Win32 applications requires a Windows audio endpoint backed by a driver. A normal user-mode application cannot register an arbitrary, system-wide WASAPI capture endpoint. A production implementation normally uses the Windows Driver Kit audio class model, commonly a WaveRT/AVStream virtual audio device based on Microsoft's SysVAD sample, with a user-mode control/data path where appropriate.

Windows 10/11 x64 distribution adds driver package INF authoring, Plug and Play lifecycle, security review, hardware compatibility testing, and signing. Development test-signing is free on test systems, but general public installation requires a Microsoft-supported signing/submission path and an organization code-signing identity, which creates recurring operational and potentially monetary cost. Driver update and uninstall behavior must also be tested independently from the desktop app.

## Recommended future architecture

Keep the existing processed-output seam. Add a separately versioned `LagMic.VirtualMicrophone` driver package plus a user-mode transport service or shared-memory client. The desktop application should select either:

1. the current WASAPI render sink targeting an external cable, or
2. a future LagMic virtual-endpoint sink implementing the same processed-audio contract.

Do not expose WDK structures or driver handles to the DSP or view model. Authenticate and bound any user/kernel or interprocess transport, define backpressure and silence-on-disconnect behavior, and make service/driver version compatibility explicit.

## Go/no-go gate

Only start implementation after the MVP has stable device recovery and audio soak results, the product has a durable signing owner/budget, and a driver threat model and servicing plan have been reviewed. Until then, the external cable is the safer and more maintainable route.
