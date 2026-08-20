# LagMic DSP and network-simulation design

Status: implementation proposal. Shared public interfaces and project placement remain
subject to the Architecture Agent's stack and ownership decisions.

## Real-time contract

The engine processes fixed or variable sized blocks of interleaved 32-bit float PCM.
One engine instance owns one stream and is configured with sample rate, channel count,
maximum simulated delay, and maximum replay duration before the stream starts.

The audio callback contract is intentionally small:

```text
Process(inputSamples, outputSamples, frameCount)
```

`Process` must not allocate, lock, wait, perform I/O, format log messages, enumerate
devices, or call UI code. It advances a monotonically increasing 64-bit sample clock.
All event durations and deadlines are represented in frames, not callback counts, so
the result is independent of host block size.

Control changes are published as immutable snapshots. At each callback boundary, the
engine reads the latest snapshot once and copies/clamps it into its real-time state.
The control side may allocate; the callback may not. Diagnostics are atomic counters
and compact event records written to a bounded single-producer queue and rendered by a
non-real-time consumer. Queue overflow drops diagnostics, never audio.

## Processing topology

```text
input -> finite/sample validation -> history/delay ring -> transport selector
      -> concealment/event envelope -> codec-like quality loss -> safety limiter
      -> wet/dry transition -> output
```

The history ring is written continuously, including while LagMic is disabled. This
allows lag to engage without waiting for a new history window. Timing effects share
the same buffered material; they do not each allocate or copy their own audio blocks.

One connection model drives all modules. An impairment frame generated for a bad
connection can, for example, increase delay, lower bandwidth, schedule a dropout, and
make a repeat more likely. Modules receive explicit targets/events rather than drawing
unrelated random numbers.

## Bounded history and transport

Use a preallocated interleaved circular buffer sized for:

```text
maximum delay + maximum freeze/replay fragment + maximum callback + crossfade guard
```

Capacity is checked with overflow-safe arithmetic during construction and is capped by
product limits. Absolute 64-bit frame positions disambiguate wrapped slots. A slot is
valid only when its absolute position lies in `[oldestValid, writePosition)`. The ring
never blocks:

* An unavailable read produces concealment/silence through a short ramp and increments
  an underrun counter.
* If retained history would exceed capacity, the oldest history is discarded, active
  taps are invalidated safely, and an overflow counter is incremented.
* Reset fills state explicitly and never exposes stale samples.

Normal output advances an integer read cursor by exactly one source sample per output
sample. The transport never changes voice pitch by playing the cursor slower or faster.
It moves effective delay toward `targetDelayFrames` with packet-style timeline edits:

* Growing latency pauses the main cursor while replaying a detected speech pitch period
  with overlap-add, matching a jitter buffer's preemptive expansion without changing pitch.
* Recovery/catch-up removes a bounded pitch period and crossfades the edit boundary.
* Edit thresholds and cooldowns keep small jitter from producing zipper-like corrections.

Jitter perturbs the delay target with band-limited random motion; it must not choose an
independent delay on every sample. The bounded repeats and drops resemble a jitter buffer
correcting its playout timeline while preserving the source pitch.

Buffer burst is a transport phase, not an attempt to write extra samples to the output
device. It first grows delay by repeating held material, then recovers through spaced,
crossfaded packet drops. This yields late speech followed by brief missing chunks without
time-stretching or pitch-shifting the voice.

## Centralized connection model

Suggested states:

```text
Good -> MinorJitter -> Congested -> LossBurst -> Stall -> Recovery -> Good
                                \-> Cut -> Recovery
```

The transition matrix is preset-controlled but normalized and validated off the audio
thread. A preset also supplies state dwell-time ranges and per-state ranges for target
delay, jitter, loss rate, repeat likelihood, quality, and cut likelihood. Intensity
interpolates toward a neutral profile and does not merely scale every probability.

State dwell and event schedules use the sample clock. Rate-based transitions use
`p = 1 - exp(-rate * elapsedSeconds)` at a fixed simulation quantum (recommended
10 ms), which avoids dependence on callback size. Multiple missed quanta are processed
with a bounded loop; extreme stalls fast-forward state rather than causing unbounded
callback work.

Randomness comes from a small deterministic PRNG with explicit seed and stable integer
mapping. Runtime can seed it cryptographically outside the callback. Tests inject a
fixed seed. Random draws are centralized and ordered; adding a per-sample quality
operation must not silently change connection event timing. Prefer separate derived
PRNG streams for connection transitions, event parameters, and optional quantization
dither.

Each simulation quantum produces one `ConditionFrame` containing continuous targets
plus zero or more events. Event storage is a fixed-capacity array/queue. When full, use
a documented priority policy (`Cut/transport` before cosmetic degradation) and count
drops. Events have absolute start/end frames so a callback can accurately render an
event that begins or ends partway through the block.

## Effect behavior

### Packet loss / dropout

Loss is scheduled in whole 20 ms voice packets. A missing packet is not replaced by an
immediate hard mute: the concealer analyzes recent decoded speech, extrapolates voiced
audio at its detected pitch period, and uses shaped low-level noise for unvoiced audio.
Consecutive missing packets decay toward comfort noise so a long burst loses phonemes
instead of producing a synthetic sustained tone. A 5 ms merge crossfades from generated
audio back to the decoded stream. Several adjacent losses extend the same concealment
period and the transport continues advancing, so lost speech does not reappear later.

### Connection cut

A cut is a longer loss envelope, typically correlated with severe quality loss or a
stall just before it and recovery after it. Input/history writing continues during the
cut. Presets decide whether the recovery resumes delayed buffered speech or abandons it
with a faded cursor correction. This explicit policy prevents accidental post-cut audio
from surprising the user.

### Stutter

Stutter creates a tap over a recent valid fragment and repeats it a finite number of
times. Store absolute fragment start, length, tap phase, and repeats remaining; do not
copy the fragment. Choose a region far enough behind the write head to be stable and
clamp it to valid ring history. Apply short crossfades at wrap points. All channels use
the same timing/tap to preserve phase relationships.

### Freeze

Freeze is a stutter-like tap whose end is controlled by an absolute deadline instead
of repeat count. A frozen fragment loops while new input continues accumulating. On
release, the transport controller either retains the accumulated latency and later
catches up, or performs a faded correction according to the current connection state.

### Latency spike and jitter

Latency spikes modify the shared delay target and have attack, hold, and recovery
phases. They never allocate a second delay line. Jitter is low-frequency, correlated
delay movement around that target. Read-position invariants prevent a negative delay,
reading unwritten input, or retaining more than ring capacity.

### Quality degradation

Quality loss approximates a constrained voice codec without proprietary codecs:

1. Smoothly narrow the passband toward telephone/low-bitrate speech bandwidth.
2. Keep waveform timing and pitch intact; do not use a sample-hold or bit crusher.
3. Let packet erasures drive pitch-matched concealment and gradual comfort noise rather
   than layering broadband static over intelligible speech.

Filter coefficients and targets update at simulation/block boundaries and interpolate
smoothly. Filter state is preallocated per supported channel. Quality processing must
be neutral (or bypassed bit-for-bit where practical) at zero degradation.

## Precedence and interaction rules

Source selection has one owner to prevent modules from fighting over the read cursor:

```text
freeze tap > stutter tap > integer, pitch-preserving transport
```

Packet-loss concealment and cut handling act after source selection. Codec degradation
acts after concealment. The connection model may correlate them, but a connection cut
remains the only event that deliberately forces sustained silence.
The safety stage is always last on the processed path.

Enabling/disabling individual modules changes model capabilities at a simulation
boundary. Disabling an active repeat/freeze/dropout releases it with a ramp; it never
abandons a waveform mid-sample. Disabling all lag uses a brief fade-through-silence or
carefully selected crossfade between delayed wet audio and current dry audio. A direct
wet/dry crossfade can produce comb filtering because the two timelines differ, so a
fade-through-silence is the safer default for large timeline offsets.

## Sample and clipping safety

Input NaN and infinity become zero and increment a counter. Processing uses float with
explicit channel/frame validation. A peak safety limiter tracks a shared gain across
channels: immediate/very-fast attack, slower release, ceiling below full scale, then a
final hard finite clamp. Sharing gain avoids stereo image shifts. The limiter must be
transparent for normal speech and must not be described as mastering or AGC.

Integer conversion, if owned by the audio adapter, clamps before conversion and handles
the asymmetric signed range explicitly. The DSP core should receive and emit float.

## Lifecycle and failure behavior

Construct/configure and allocate before starting the device. `Reset` clears ring data,
positions, filter state, envelopes, limiter, scheduled events, metrics baselines, and
PRNG state without reallocating. A format change creates a replacement engine outside
the callback, then the host swaps it only after the old stream is stopped or via a
well-defined ownership handoff.

Malformed settings are rejected or clamped on the control side. The real-time copy
still clamps defensive invariants. Device loss belongs to the audio adapter; no DSP
method should throw for missing input. Zero input can be processed for drain/fade, and
reset/restart must be repeatable.

## Deterministic and adversarial tests

All tests use fixed seeds and compare frame positions/events rather than wall clock.

* Identity: neutral configuration returns finite input unchanged within documented
  limiter behavior across multiple block partitions.
* Block-size invariance: the same input/seed processed as 1, 7, 64, 127, and mixed frame
  blocks schedules identical events and yields equivalent output within interpolation
  tolerance.
* Ring wrap: tiny legal capacities, repeated wraparound, fragment taps crossing index
  zero, and absolute-position validity near signed/unsigned boundaries.
* Bounds: maximum delays/fragments/callback sizes, invalid settings, zero channels,
  integer overflow attempts, and construction memory caps.
* Packet loss/cut: 20 ms loss alignment, pitch preservation, burst decay, bounded merge
  slopes, no reappearance of dropped material, and clean forced release.
* Stutter/freeze: known ramp input makes repeated source ranges observable; verify repeat
  count, wrap crossfade, release policy, and invalidated history behavior.
* Transport: target delay never reads future/expired data; attack grows latency; catch-up
  reduces it; packet edits never emit non-finite samples or shift a steady tone's pitch.
* Jitter: bounded delay, non-white motion, deterministic sequence, and no callback-size
  dependence.
* Quality: neutral identity, bandwidth reduction by spectral energy checks, smooth
  parameter changes, and persistent filter state across callbacks.
* Interactions: cut during freeze, dropout during stutter, module disabled mid-event,
  preset swap in recovery, enable/disable at maximum delay, and reset mid-schedule.
* Safety: impulses, full-scale alternating samples, DC, silence, denormals, NaN/infinity,
  and multichannel phase/coherent limiter tests.
* Allocation: after warmup, thousands of `Process` calls allocate zero bytes on the
  callback thread using the runtime's allocation counter/profiler.
* Bounded work: instrumentation proves per-callback event/simulation loops have fixed
  maxima even after a long scheduler gap.
* Long run: accelerated hours of random block sizes and settings snapshots; assert all
  samples finite, cursor invariants hold, queues stay bounded, and deterministic digest
  matches the seed.
* Concurrency: a writer publishes settings rapidly while the processing thread runs;
  use a race detector where available and assert snapshots are never torn.

Golden waveform tests should be few and versioned because tuning changes legitimately
alter samples. Structural assertions and event-trace snapshots are more maintainable.
An offline WAV-render utility is useful for human listening, but it must use the exact
production engine rather than a duplicate algorithm.

## Initial tuning guidance

Start conservatively: 48 kHz mono, 10 ms simulation quantum, 2-5 ms edit ramps, maximum
user delay around 1.5-2 seconds, replay fragments roughly 20-180 ms, and connection
state dwell times in hundreds of milliseconds to several seconds. These are tunable
preset values, not hardcoded DSP assumptions. Realism evaluation should use recorded
speech passed through the offline renderer and blind comparisons between presets.
