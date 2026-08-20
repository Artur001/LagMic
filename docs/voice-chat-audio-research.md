# Voice-chat impairment reference

LagMic's realism target is the receiver side of an Opus/WebRTC voice call, not a tape
speed or pitch-shift effect.

The official Opus 1.5 listening demo uses real packet-loss traces through the full
WebRTC stack and notes that ordinary Opus voice packets are typically 20 ms. Its loss
concealment generates plausible continuation instead of leaving a hole; long bursts
still remove phonemes or words. The same demo explains that a jitter buffer can create
a temporary gap while increasing delay and later shrinks the buffer with time scaling.

WebRTC's NetEq documentation describes the production operations LagMic models:

- **Expand:** extrapolate remaining audio when the next packet is late or lost.
- **Merge:** stitch concealed audio back into newly decoded audio.
- **Preemptive expand / accelerate:** add or remove correlated speech material to move
  jitter-buffer delay without resampling the speaker's voice.
- **Comfort noise:** replace prolonged unavailable or inactive speech with low-level
  synthesized background rather than digital zero.

Implementation consequences:

- packet-loss events are quantized to 20 ms packets;
- voiced concealment repeats a detected pitch period with overlap-add;
- unvoiced concealment uses deterministic shaped noise;
- consecutive losses decay and recovery uses a 5 ms merge;
- normal buffering never changes playback rate or voice pitch;
- codec quality loss narrows bandwidth but does not use a bit crusher.

Primary references:

- [Opus 1.5 packet-loss listening demo](https://opus-codec.org/demo/opus-1.5/)
- [WebRTC NetEq design overview](https://webrtc.googlesource.com/src/+/refs/heads/main/modules/audio_coding/neteq/g3doc/index.md)
- [WebRTC NetEq expansion implementation](https://webrtc.googlesource.com/src.git/+/refs/heads/main/modules/audio_coding/neteq/expand.cc)
- [WebRTC NetEq acceleration implementation](https://webrtc.googlesource.com/src.git/+/refs/heads/main/modules/audio_coding/neteq/accelerate.cc)
- [Opus codec specification, RFC 6716](https://www.rfc-editor.org/rfc/rfc6716)
