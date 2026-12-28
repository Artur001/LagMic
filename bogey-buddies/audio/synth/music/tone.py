"""Building blocks of sound that the instruments share: sines, dying partials, strings, ensembles, noise, envelopes.

Everything returns float32 at 48 kHz. Phases are kept in cycles as float64 and wrapped before they become float32,
because a float32 phase gets audibly rough after a few seconds.
"""

from __future__ import annotations

from functools import lru_cache
from typing import Callable, Iterable

import numpy as np
from scipy.signal import butter, lfilter, sosfilt

SAMPLE_RATE = 48000
SIXTY_DB = 6.9078  # ln(1000): an exponential with this exponent has fallen by 60 dB
TOP_FREQUENCY = 13000.0  # partials above this are left out, the music is meant to be soft up there


def frequency(pitch: float) -> float:
    return 440.0 * 2.0 ** ((pitch - 69.0) / 12.0)


def cents(amount: float) -> float:
    return 2.0 ** (amount / 1200.0)


def decibels(amount: float) -> float:
    return 10.0 ** (amount / 20.0)


def count_of(seconds: float) -> int:
    return max(1, int(round(seconds * SAMPLE_RATE)))


def times(count: int) -> np.ndarray:
    return np.arange(count) / SAMPLE_RATE


def sine(cycles: np.ndarray) -> np.ndarray:
    return np.sin(((cycles - np.floor(cycles)) * (2 * np.pi)).astype(np.float32))


def damped(partials: Iterable[tuple[float, float, float, float]], count: int, clock: np.ndarray | None = None) -> np.ndarray:
    """Sum of sines that each die away: (frequency, level, seconds until 60 dB quieter, start phase in cycles).
    `clock` replaces plain time, which bends the pitch of all partials together."""
    out = np.zeros(count, np.float32)
    plain = times(count)
    clock = plain if clock is None else clock
    for hertz, level, fall, phase in partials:
        if hertz >= TOP_FREQUENCY or level == 0:
            continue
        size = min(count, int(1.3 * fall * SAMPLE_RATE) + 1)
        fading = np.exp((-SIXTY_DB / fall * plain[:size]).astype(np.float32))
        out[:size] += np.float32(level) * fading * sine(hertz * clock[:size] + phase)
    return out


def bent_clock(count: int, start_cents: float, settle: float) -> np.ndarray:
    """Time that runs a little too fast (or slow) at first: the pitch starts off by start_cents and settles."""
    t = times(count)
    return t + (cents(start_cents) - 1.0) * settle * (1.0 - np.exp(-t / settle))


def noise(rng: np.random.Generator, count: int) -> np.ndarray:
    return rng.standard_normal(count, dtype=np.float32)


@lru_cache(maxsize=None)
def _band_filter(low: float, high: float, order: int) -> np.ndarray:
    if low <= 0:
        return butter(order, high, "lowpass", fs=SAMPLE_RATE, output="sos")
    if high <= 0:
        return butter(order, low, "highpass", fs=SAMPLE_RATE, output="sos")
    return butter(order, (low, high), "bandpass", fs=SAMPLE_RATE, output="sos")


def band(signal: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    """Keeps what lies between low and high (0 = no limit on that side)."""
    return sosfilt(_band_filter(low, high, order), signal).astype(np.float32)


def fall(count: int, seconds: float) -> np.ndarray:
    """Exponential decay: 60 dB quieter after `seconds`."""
    return np.exp((-SIXTY_DB / seconds * times(count)).astype(np.float32))


def fade_in(signal: np.ndarray, seconds: float) -> np.ndarray:
    size = min(signal.shape[-1], count_of(seconds))
    signal[..., :size] *= (0.5 - 0.5 * np.cos(np.pi * (np.arange(size) + 0.5) / size)).astype(np.float32)
    return signal


def fade_out(signal: np.ndarray, seconds: float) -> np.ndarray:
    size = min(signal.shape[-1], count_of(seconds))
    signal[..., -size:] *= (0.5 + 0.5 * np.cos(np.pi * (np.arange(size) + 0.5) / size)).astype(np.float32)
    return signal


def damp_after(signal: np.ndarray, seconds: float, release: float) -> np.ndarray:
    """A finger or damper stops the note after `seconds`; it then dies within `release`."""
    start = count_of(seconds)
    rest = signal.shape[-1] - start
    if rest > 0:
        signal[..., start:] *= fall(rest, release)
    return signal


def hold_envelope(seconds: float, attack: float, release: float) -> np.ndarray:
    """Swells up, holds, fades: for bowed, blown and electronic notes. The release follows the written length."""
    rise = 0.5 - 0.5 * np.cos(np.pi * np.linspace(0, 1, count_of(attack), endpoint=False))
    held = np.ones(max(0, count_of(seconds) - rise.size))
    drop = (0.5 + 0.5 * np.cos(np.pi * np.linspace(0, 1, count_of(release)))) ** 1.5
    if held.size == 0:
        rise = rise[: count_of(seconds)]
        drop = drop * rise[-1]
    return np.concatenate([rise, held, drop]).astype(np.float32)


def soft_pluck(period: float, position: float, softness: float, rate: int) -> np.ndarray:
    """The push a finger gives a string: a pulse as wide as the plucked share of the string, rounded by the fingertip.
    Its spectrum has the typical gaps of a string plucked at that spot."""
    size = max(8, int(np.ceil(period)))
    width = max(1.5, position * period)
    ramp = np.arange(size + 1, dtype=np.float64)
    pulse = np.diff(np.clip(ramp, 0, width))
    pulse -= pulse.mean()
    rounding = np.hanning(max(3, int(softness * rate)) + 2)[1:-1]
    return np.convolve(pulse, rounding / rounding.sum())


def karplus_strong(push: np.ndarray, hertz: float, ring: float, ring_bright: float, count: int, rate: int) -> np.ndarray:
    """A plucked string: the push runs round a delay line that loses a little treble on every trip.
    ring and ring_bright are the seconds until the fundamental and the 3 kHz range are 60 dB quieter."""
    period = rate / hertz
    bright = min(max(3000.0, 2.5 * hertz), 0.4 * rate)
    keep = 10 ** (-3 * period / rate / ring)
    keep_bright = 10 ** (-3 * period / rate / ring_bright)
    low_loss, high_loss = 1 - np.cos(2 * np.pi * hertz / rate), 1 - np.cos(2 * np.pi * bright / rate)
    ratio = keep_bright / keep
    smooth = float(np.clip((1 - ratio) / (high_loss - ratio * low_loss), 0.0, 0.5))
    gain = min(keep / (1 - smooth * low_loss), 0.99995)
    damping = gain * np.array([smooth / 2, 1 - smooth, smooth / 2])
    remaining = period - 1
    whole = int(np.floor(remaining)) - 1
    offset = remaining - whole
    taps = np.arange(4)
    tuning = np.array([np.prod([(offset - j) / (i - j) for j in taps if j != i]) for i in taps])
    loop = np.convolve(damping, tuning)
    feedback = np.zeros(whole + loop.size)
    feedback[0] = 1.0
    feedback[whole:] -= loop
    padded = np.zeros(count)
    size = min(count, push.size)
    padded[:size] = push[:size]
    return lfilter([1.0], feedback, padded).astype(np.float32)


def double_rate(signal: np.ndarray, factor: int) -> np.ndarray:
    """Brings a sound made at a lower rate up to 48 kHz."""
    from scipy.signal import resample_poly

    return resample_poly(signal, factor, 1).astype(np.float32) if factor > 1 else signal


ENSEMBLE_SAMPLES = 1 << 18


@lru_cache(maxsize=512)
def ensemble_table(pitch: float, shape: Callable[[np.ndarray, float], np.ndarray], width: float, seed: int) -> np.ndarray:
    """Many players on one note: every harmonic is smeared over `width` cents with random phases, then turned into
    5.5 seconds of sound that repeat without a seam. `shape(frequencies, fundamental)` gives the level of each harmonic.
    Returns two unrelated takes, which the caller mixes into left and right."""
    hertz = frequency(pitch)
    numbers = np.arange(1, int(min(TOP_FREQUENCY, 9000.0) / hertz) + 1)
    levels = shape(numbers * hertz, hertz)
    bins = np.zeros(ENSEMBLE_SAMPLES // 2 + 1)
    bin_width = SAMPLE_RATE / ENSEMBLE_SAMPLES
    for number, level in zip(numbers, levels):
        centre = number * hertz / bin_width
        spread = max(1.2, (cents(width) - 1) * hertz * number**0.85 / bin_width / 2)
        first, last = int(centre - 4 * spread), int(centre + 4 * spread) + 1
        index = np.arange(max(first, 1), min(last, bins.size))
        bins[index] += level / np.sqrt(spread) * np.exp(-0.5 * ((index - centre) / spread) ** 2)
    rng = np.random.default_rng([seed, int(pitch * 100)])
    takes = np.fft.irfft(bins * np.exp(2j * np.pi * rng.random((2, bins.size))), n=ENSEMBLE_SAMPLES)
    return (takes / np.sqrt(np.mean(takes**2)) * 0.2).astype(np.float32)


def read_loop(table: np.ndarray, start: int, count: int) -> np.ndarray:
    index = (start + np.arange(count)) % table.shape[-1]
    return table[..., index]


def widen(takes: np.ndarray, likeness: float) -> np.ndarray:
    """Two unrelated takes become left and right with the given correlation."""
    middle, side = np.sqrt((1 + likeness) / 2), np.sqrt((1 - likeness) / 2)
    return np.stack([middle * takes[0] + side * takes[1], middle * takes[0] - side * takes[1]]).astype(np.float32)
