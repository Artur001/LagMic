"""
Building blocks for synthesized sound: noise, filters, struck objects, plucked strings, small rooms.

Audio is float64 at 48 kHz, full scale is 1.0. Mono has shape (n,), stereo has shape (n, 2).
Nothing uses global randomness: ask rng("some name") for a generator, so every rebuild gives the same samples.

Loops are made "in a circle" instead of being cross-faded: noise() already ends where it starts, and place(),
eq(), ring() and room() take wrap=True, which carries everything that runs over the end back to the start.
"""

import zlib

import numpy as np
from scipy import ndimage, signal

SR = 48000


def rng(*names):
    """A random generator that depends only on the given names."""
    return np.random.default_rng(zlib.crc32("/".join(str(name) for name in names).encode()))


def count(seconds):
    return int(round(seconds * SR))


def times(n):
    return np.arange(n) / SR


def gain(db):
    return 10.0 ** (db / 20.0)


# Putting sounds together.


def place(canvas, sound, at, db=0.0, wrap=False):
    """Adds a sound to a longer one at a time in seconds. What does not fit is cut, or wrapped to the start."""
    start = count(at)
    sound = sound * gain(db)
    if wrap:
        start %= len(canvas)
        while len(sound) > 0:
            part = sound[: len(canvas) - start]
            canvas[start : start + len(part)] += part
            sound, start = sound[len(part) :], 0
        return canvas
    end = min(start + len(sound), len(canvas))
    if end > max(start, 0):
        canvas[max(start, 0) : end] += sound[max(-start, 0) : end - start]
    return canvas


def layer(*parts):
    """Mixes (sound, start in seconds, level in dB) triples; the result is as long as it has to be."""
    length = max(count(at) + len(sound) for sound, at, _ in parts)
    stereo = any(sound.ndim == 2 for sound, _, _ in parts)
    canvas = np.zeros((length, 2) if stereo else length)
    for sound, at, db in parts:
        if stereo and sound.ndim == 1:
            sound = pan(sound, 0.0)
        place(canvas, sound, at, db)
    return canvas


def pan(sound, position):
    """Mono to stereo, position from -1 (left) to 1 (right). The middle keeps the level of the mono sound."""
    angle = (position + 1) * np.pi / 4
    return sound[:, None] * np.sqrt(2) * np.array([np.cos(angle), np.sin(angle)])


def level(sound):
    """Root mean square."""
    return float(np.sqrt(np.mean(np.square(sound)))) + 1e-12


def unit(sound):
    """Scales the highest peak to 1."""
    return sound / (np.max(np.abs(sound)) + 1e-12)


# Envelopes.


def curve(n, *points, log=False):
    """A line through (seconds, value) points, n samples long. log=True suits frequencies and loudness."""
    at, value = zip(*points)
    if log:
        return np.exp(np.interp(times(n), at, np.log(value)))
    return np.interp(times(n), at, value)


def decay(n, t60):
    """Falls by 60 dB in t60 seconds."""
    return np.exp(-6.908 * times(n) / t60)


def fade(sound, start=0.0, end=0.0):
    """Smooth fade in and out, lengths in seconds."""
    sound = np.array(sound)
    shape = (-1,) + (1,) * (sound.ndim - 1)
    if start > 0:
        n = min(count(start), len(sound))
        sound[:n] *= (0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)).reshape(shape)
    if end > 0:
        n = min(count(end), len(sound))
        sound[len(sound) - n :] *= (0.5 + 0.5 * np.cos(np.pi * np.arange(1, n + 1) / n)).reshape(shape)
    return sound


def wobble(generator, n, rate, smooth=2):
    """Slow random movement around 0 (about -1..1) at a rate in Hz. It loops."""
    steps = max(int(round(n / SR * rate)), 2)
    values = generator.uniform(-1, 1, steps)
    x = np.linspace(0, steps, n, endpoint=False)
    low = np.floor(x).astype(int)
    mix = x - low
    for _ in range(smooth - 1):
        mix = mix * mix * (3 - 2 * mix)
    return values[low] * (1 - mix) + values[(low + 1) % steps] * mix


# Tones.


def phase(frequency, n):
    """Running phase of an oscillator whose frequency may change over time."""
    if np.ndim(frequency) == 0:
        return 2 * np.pi * frequency * times(n)
    return 2 * np.pi * np.concatenate([[0.0], np.cumsum(frequency[: n - 1])]) / SR


def sine(frequency, n, start=0.0):
    return np.sin(phase(frequency, n) + start)


def harmonics(frequency, n, levels, generator=None):
    """
    A tone built from overtones; levels[k] belongs to overtone k + 1 and may itself be an array over time.
    Overtones above 18 kHz fade away instead of folding back. A generator gives them random phases.
    """
    base = phase(frequency, n)
    out = np.zeros(n)
    for k, amount in enumerate(levels, 1):
        audible = np.clip((18000 - k * np.asarray(frequency)) / 1500, 0, 1)
        if np.max(audible) > 0:
            start = 0.0 if generator is None else generator.uniform(0, 2 * np.pi)
            out += amount * audible * np.sin(k * base + start)
    return out


# Noise.


def noise(generator, n, slope=0.0, low=20.0, high=20000.0):
    """Steady noise with RMS 1. slope is in dB per octave (0 white, -3 pink, -6 brown). It loops."""
    f = np.fft.rfftfreq(n, 1 / SR)
    spectrum = generator.normal(size=len(f)) + 1j * generator.normal(size=len(f))
    safe = np.maximum(f, 1.0)
    spectrum *= (safe / 1000) ** (slope / 6.02)
    spectrum /= np.sqrt((1 + (low / safe) ** 6) * (1 + (safe / high) ** 6))
    spectrum[0] = 0
    out = np.fft.irfft(spectrum, n)
    return out / level(out)


def cloud(generator, n, shape, wrap=False, speckle=0.0, fine=False):
    """
    Noise whose colour changes over time. shape(t, f) gets a column of times and a row of frequencies and returns
    the amplitude for each pair. speckle (0..2) makes small patches flicker at random, which turns smooth hiss into
    something that sounds like many tiny events: water, leaves, paper, fire. fine=True follows faster changes.
    """
    size, hop = (256, 64) if fine else (1024, 256)
    window = np.hanning(size + 1)[:size]
    f = np.fft.rfftfreq(size, 1 / SR)
    frames = int(np.ceil(n / hop)) + (0 if wrap else 4)
    starts = np.round(np.arange(frames) * n / frames).astype(int) if wrap else (np.arange(frames) - 3) * hop
    amount = shape(np.maximum(starts[:, None] + size / 2, 0) / SR, f[None, :])
    if speckle > 0:
        bands = np.clip(np.log2(np.maximum(f, 60) / 60) * 5, 0, 44)
        cells = generator.normal(size=(frames, 46))
        low = bands.astype(int)
        patches = cells[:, low] * (1 - (bands - low)) + cells[:, low + 1] * (bands - low)
        amount = amount * np.exp(speckle * patches - speckle**2)
    out = np.zeros(n)
    grains = generator.normal(size=(frames, len(f))) + 1j * generator.normal(size=(frames, len(f)))
    grains = np.fft.irfft(grains * amount, size, axis=1) * window
    for start, grain in zip(starts, grains):
        place(out, grain, start / SR, wrap=wrap)
    return out * np.sqrt(size / 3)


def bump(f, centre, octaves):
    """A smooth hill over the frequency axis, for use inside cloud()."""
    return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / centre) / octaves) ** 2)


def sparks(generator, n, rate, spread=1.0):
    """
    Single-sample impulses at random moments, for crackle, grit and droplets. rate is hits per second and may
    change over time; spread controls how much their strength differs (0 = all alike).
    """
    out = np.zeros(n)
    hits = generator.random(n) < np.broadcast_to(np.asarray(rate) / SR, n)
    total = int(hits.sum())
    out[hits] = generator.choice([-1.0, 1.0], total) * np.exp(spread * generator.normal(size=total))
    return out


# Filters.


def biquad(kind, frequency, q=0.707, db=0.0):
    """Coefficients of a standard second-order filter: low, high, band, notch, peak, lowshelf, highshelf."""
    w = 2 * np.pi * min(max(frequency, 5.0), SR * 0.49) / SR
    cos, alpha = np.cos(w), np.sin(w) / (2 * q)
    amp = 10 ** (db / 40)
    if kind == "low":
        b, a = [(1 - cos) / 2, 1 - cos, (1 - cos) / 2], [1 + alpha, -2 * cos, 1 - alpha]
    elif kind == "high":
        b, a = [(1 + cos) / 2, -1 - cos, (1 + cos) / 2], [1 + alpha, -2 * cos, 1 - alpha]
    elif kind == "band":
        b, a = [alpha, 0, -alpha], [1 + alpha, -2 * cos, 1 - alpha]
    elif kind == "notch":
        b, a = [1, -2 * cos, 1], [1 + alpha, -2 * cos, 1 - alpha]
    elif kind == "peak":
        b, a = [1 + alpha * amp, -2 * cos, 1 - alpha * amp], [1 + alpha / amp, -2 * cos, 1 - alpha / amp]
    else:
        sign = {"lowshelf": 1, "highshelf": -1}[kind]
        root = 2 * np.sqrt(amp) * alpha
        up, down = amp + 1, (amp - 1) * sign
        b = [amp * (up - down * cos + root), 2 * amp * (down - up * cos), amp * (up - down * cos - root)]
        a = [up + down * cos + root, -2 * (down + up * cos), up + down * cos - root]
    return np.array(b) / a[0], np.array(a) / a[0]


def eq(sound, kind, frequency, q=0.707, db=0.0, wrap=False):
    """One filter over the whole sound."""
    b, a = biquad(kind, frequency, q, db)
    if wrap:
        n = len(sound)
        _, response = signal.freqz(b, a, worN=np.fft.rfftfreq(n, 1 / SR), fs=SR)
        response = response.reshape((-1,) + (1,) * (sound.ndim - 1))
        return np.fft.irfft(np.fft.rfft(sound, axis=0) * response, n, axis=0)
    return signal.lfilter(b, a, sound, axis=0)


def sweep(sound, kind, frequency, q=0.707, db=0.0):
    """A filter that moves: frequency is an array as long as the sound."""
    block = 32
    out = np.empty_like(sound)
    state = np.zeros(2)
    for start in range(0, len(sound), block):
        b, a = biquad(kind, frequency[start], q, db)
        out[start : start + block], state = signal.lfilter(b, a, sound[start : start + block], zi=state)
    return out


def convolve(sound, response, wrap=False):
    """Runs a mono sound through an impulse response. With wrap the tail lands on the start of the loop."""
    full = signal.fftconvolve(sound, response)
    if not wrap:
        return full
    n = len(sound)
    out = np.zeros(n)
    for start in range(0, len(full), n):
        part = full[start : start + n]
        out[: len(part)] += part
    return out


# Struck objects.


class Body:
    """
    Something that rings when it is hit: a set of frequencies, the level of each and how long each one lasts (T60).
    """

    def __init__(self, frequencies, levels, t60):
        self.frequencies = np.asarray(frequencies, float)
        self.levels = np.broadcast_to(np.asarray(levels, float), self.frequencies.shape).copy()
        self.t60 = np.broadcast_to(np.asarray(t60, float), self.frequencies.shape).copy()

    def struck_at(self, generator, spread_db=4.0, detune=0.004):
        """The same object hit in another spot: its overtones come out differently strong, the pitch barely moves."""
        shift = 1 + generator.normal() * detune
        return Body(
            self.frequencies * shift * (1 + generator.normal(size=len(self.frequencies)) * detune * 0.25),
            self.levels * gain(generator.normal(size=len(self.levels)) * spread_db),
            self.t60,
        )

    def pitched(self, factor):
        """A bigger (below 1) or smaller (above 1) copy of the same object."""
        return Body(self.frequencies * factor, self.levels, self.t60 / factor)

    def response(self, seconds):
        """
        What the object does after an infinitely short tap. Seen from where you listen, some overtones start out
        pushing and some pulling; most push, which gives the hit its first bite. Signs that simply alternate would
        make the sound swell in late. Overtones closer together than 3 % are a beating pair and share a sign.
        """
        n = count(seconds)
        t = times(n)
        out = np.zeros(n)
        pushes = rng("push or pull").random(len(self.frequencies)) < 0.7
        sign, last = 1.0, 0.0
        for frequency, level, t60, push in zip(self.frequencies, self.levels, self.t60, pushes):
            if abs(frequency / max(last, 1.0) - 1) > 0.03:
                sign = 1.0 if push else -1.0
            last = frequency
            if frequency < 0.45 * SR:
                out += sign * level * np.sin(2 * np.pi * frequency * t) * np.exp(-6.908 * t / t60)
        return out


def damping(frequencies, base, slope):
    """
    T60 for each frequency from two numbers per material: base losses and extra losses per kHz, both in 1/s.
    Wood swallows high notes quickly (large slope), metal and glass do not.
    """
    return 6.908 / (base + slope * np.asarray(frequencies, float) / 1000)


def rough_body(name, low, high, spacing, shape, base, slope):
    """
    An object with many irregular overtones, about one every `spacing` Hz, like real boards, tins and cups. Few and
    pure overtones sound like an instrument; this many sound like a thing. shape is a curve of (Hz, dB) points,
    base and slope are the losses described in damping().
    """
    generator = rng("body", name)
    steps = spacing * generator.uniform(0.5, 1.5, int((high - low) / spacing))
    frequencies = low + np.concatenate([[0.0], np.cumsum(steps)])
    frequencies = frequencies[frequencies < high]
    at, db = zip(*shape)
    levels = np.interp(np.log(frequencies), np.log(at), db) + generator.normal(size=len(frequencies)) * 5
    t60 = damping(frequencies, base, slope) * generator.uniform(0.75, 1.3, len(frequencies))
    return Body(frequencies, gain(levels), t60)


def contact(ms):
    """The push between two bodies that touch for ms milliseconds. Hard things touch briefly and sound bright."""
    n = max(int(round(ms * SR / 1000)), 2)
    x = (np.arange(n) + 0.5) / n
    push = x * (1 - x) ** 1.5
    return push / push.sum()


def strike(body, seconds, contact_ms):
    return np.convolve(contact(contact_ms), body.response(seconds))


def ring(body, force, wrap=False):
    """Drives a body with any force signal, for rolling, scraping and rattling."""
    return convolve(force, body.response(float(np.max(body.t60)) * 1.3), wrap)


def scuff(generator, seconds, low, high, t60):
    """Short burst of surface noise that goes with most impacts."""
    n = count(seconds)
    return noise(generator, n, 0, low, high) * decay(n, t60)


def bubble(radius_mm, seconds, rise=0.1):
    """
    One air bubble in water. Its pitch comes from its size (3 kHz for 1 mm); rise makes the pitch climb while it
    fades, which is what makes water sound like water.
    """
    t = times(count(seconds))
    f = 3000 / radius_mm
    loss = 130 / radius_mm + 0.0072 * (1000 / radius_mm) ** 1.5
    return np.sin(2 * np.pi * f * (t + 0.5 * rise * loss * t * t)) * np.exp(-loss * t) * np.minimum(t * f, 1)


def pluck(frequency, seconds, t60, brightness, generator, position=0.2):
    """
    Plucked string (Karplus-Strong). brightness 0..1 is how sharp the pick is and how long the overtones last,
    position is where the string is plucked (0.5 = middle = hollow).
    """
    n = count(seconds)
    soft = 0.5 * (1 - brightness)
    period = SR / frequency - 1
    whole = int(period)
    part = period - whole
    loop = np.convolve([soft / 2, 1 - soft, soft / 2], [1 - part, part])
    w = 2 * np.pi * frequency / SR
    loss = 10 ** (-3 / (frequency * t60)) / abs(np.sum(loop * np.exp(-1j * w * np.arange(4))))
    burst = np.zeros(n)
    length = whole + 1
    pick = noise(generator, length * 4, -3 - 6 * (1 - brightness))[:length]
    burst[:length] = pick - pick.mean()
    gap = max(int(position * length), 1)
    burst[gap:] -= burst[:-gap].copy()
    feedback = np.zeros(whole + 4)
    feedback[0] = 1
    feedback[whole : whole + 4] = -min(loss, 0.9999) * loop
    return unit(signal.lfilter([1.0], feedback, burst))


# Space and loudness.


def room(sound, level_db=-20.0, tail=0.15, size=1.0, dark=5000.0, stereo=False, wrap=False, name="workbench"):
    """
    Adds the surroundings: a few early echoes and a soft tail. The default is a workbench in a small room; tail
    (T60 in seconds) and size turn it into a hall or a valley. stereo=True gives a wide result from a mono sound.
    """
    generator = rng("room", name)
    n = count(tail * 1.1 + 0.03 * size)
    wet = []
    for side in range(2 if stereo else 1):
        response = noise(generator, n, -2, 150, dark) * decay(n, tail) * 0.25
        response *= np.minimum(times(n) / (0.006 * size), 1) ** 2
        for _ in range(9):
            at = generator.uniform(0.0015, 0.022) * size
            response[count(at)] += generator.choice([-1, 1]) * 0.0025 * size / at
        source = sound if sound.ndim == 1 else sound[:, side]
        wet.append(convolve(source, eq(response, "low", dark), wrap) * gain(level_db))
    wet = np.stack(wet, 1) if stereo else wet[0]
    out = wet.copy()
    out[: len(sound)] += sound if sound.ndim == wet.ndim else pan(sound, 0.0)
    return out


def drive(sound, amount):
    """Gentle saturation: rounds off peaks and adds warmth. amount 0.5 is subtle, 3 is thick."""
    return np.tanh(sound * amount) / np.tanh(amount)


def limit(sound, ceiling=0.85):
    """Keeps every peak below the ceiling by turning the level down smoothly for a moment around it."""
    peak = np.abs(sound) if sound.ndim == 1 else np.max(np.abs(sound), axis=1)
    if peak.max() <= ceiling:
        return sound
    reach = count(0.0015)
    need = np.minimum(1, ceiling / np.maximum(peak, 1e-9))
    lowest = ndimage.minimum_filter1d(np.pad(need, 2 * reach, constant_values=1.0), 2 * reach + 1)
    window = np.hanning(2 * reach + 3)[1:-1]
    smooth = np.convolve(lowest, window / window.sum(), mode="same")[2 * reach : -2 * reach]
    return sound * (smooth if sound.ndim == 1 else smooth[:, None])
