"""Mixing desk: equalisers, the shared room, bus compression, limiting and loudness measurement.

The whole song is one circle. Filters and reverb are applied to the spectrum of the complete loop, so whatever rings on after the
last bar comes out at the first bar, exactly as if the loop had been playing forever. The compressor and limiter, which
cannot work on a spectrum, run over the loop twice or look around the corner for the same reason.
"""

from __future__ import annotations

from functools import lru_cache

import numpy as np
from scipy import fft
from scipy.ndimage import minimum_filter1d, uniform_filter1d
from scipy.signal import resample_poly

from .tone import SAMPLE_RATE, band, decibels, fade_in, fall, noise

THREADS = 1


def spectrum(signal: np.ndarray) -> np.ndarray:
    return fft.rfft(signal.astype(np.float64), axis=-1, workers=THREADS)


def signal_of(spectrum_values: np.ndarray, count: int) -> np.ndarray:
    return fft.irfft(spectrum_values, n=count, axis=-1, workers=THREADS)


def _section(kind: tuple, hertz: np.ndarray) -> np.ndarray:
    name, *values = kind
    if name == "body":  # resonances of a wooden box or a room: (hertz, gain in dB, sharpness), ...
        total = np.ones(hertz.size, np.complex128)
        for centre, gain, sharpness in values[0]:
            s = 1j * hertz / centre
            total += (decibels(gain) - 1) * (s / sharpness) / (s * s + s / sharpness + 1)
        return total
    s = 1j * hertz / values[0]
    if name == "lowcut":
        return s * s / (s * s + np.sqrt(2) * s + 1)
    if name == "highcut":
        return 1 / (s * s + np.sqrt(2) * s + 1)
    if name == "soften":  # 6 dB per octave
        return 1 / (s + 1)
    amount = 10 ** (values[1] / 40)
    if name == "peak":
        sharpness = values[2]
        return (s * s + s * amount / sharpness + 1) / (s * s + s / (amount * sharpness) + 1)
    root = np.sqrt(2 * amount)
    if name == "low":
        return amount * (s * s + root * s + amount) / (amount * s * s + root * s + 1)
    if name == "high":
        return amount * (amount * s * s + root * s + 1) / (s * s + root * s + amount)
    raise ValueError(f"unknown equaliser '{name}'")


def equaliser(sections: tuple[tuple, ...], count: int) -> np.ndarray:
    """Frequency response of a chain of filters for a loop of `count` samples."""
    hertz = np.arange(count // 2 + 1) * SAMPLE_RATE / count
    total = np.ones(hertz.size, np.complex128)
    for section in sections:
        total *= _section(section, hertz)
    return total


def _early_echoes(rng: np.random.Generator, count: int) -> np.ndarray:
    """First reflections in a small wooden room, found by mirroring the source at the walls."""
    size = np.array([6.3, 4.7, 2.9])
    source, listener = np.array([2.1, 2.9, 1.2]), np.array([3.9, 1.5, 1.4])
    out = np.zeros((2, count), np.float32)
    direct = np.linalg.norm(source - listener)
    for mirror in np.ndindex(5, 5, 5):
        order = np.array(mirror) - 2
        bounces = np.abs(order).sum()
        if not 1 <= bounces <= 4:
            continue
        image = np.where(order % 2 == 0, order * size + source, (order + 1) * size - source)
        path = image - listener
        distance = np.linalg.norm(path)
        delay = (distance - direct) / 343 + 0.006
        level = direct / distance * 0.74**bounces * rng.choice([-1, 1])
        side = path[1] / distance * 0.7
        at = int(delay * SAMPLE_RATE)
        length = 24 + 10 * bounces  # every bounce blurs the echo a little more
        blur = np.hanning(length + 2)[1:-1]
        blur /= blur.sum()
        for channel, share in enumerate((np.sqrt((1 - side) / 2), np.sqrt((1 + side) / 2))):
            if at + length < count:
                out[channel, at : at + length] += (level * share * blur).astype(np.float32)
    return out


@lru_cache(maxsize=1)
def room_impulse() -> np.ndarray:
    """The one room all tracks are played in: small, wooden, warm. About 1.1 s long in the middle, shorter in the treble."""
    rng = np.random.default_rng(2024)
    count = int(1.9 * SAMPLE_RATE)
    bands = (  # low edge, high edge, seconds to -60 dB, level
        (90, 180, 0.8, 0.5),
        (180, 355, 0.95, 0.75),
        (355, 710, 1.1, 1.0),
        (710, 1400, 1.1, 1.0),
        (1400, 2800, 0.95, 0.9),
        (2800, 5600, 0.68, 0.7),
        (5600, 9500, 0.42, 0.45),
    )
    tail = np.zeros((2, count), np.float32)
    for low, high, seconds, level in bands:
        for channel in range(2):
            tail[channel] += level * band(noise(rng, count), low, high) * fall(count, seconds)
    late_start = int(0.022 * SAMPLE_RATE)
    tail = np.concatenate([np.zeros((2, late_start), np.float32), fade_in(tail, 0.02)], axis=1)[:, :count]
    echoes = _early_echoes(rng, count)
    impulse = echoes / _musical_gain(echoes) + 1.15 * tail / _musical_gain(tail)
    return impulse / _musical_gain(impulse)


def _musical_gain(impulse: np.ndarray) -> float:
    """How much louder (as a factor) a melody or chord comes back out of this echo pattern."""
    hertz = np.fft.rfftfreq(impulse.shape[1], 1 / SAMPLE_RATE)
    inside = (hertz > 250) & (hertz < 2500)
    return float(np.sqrt(np.mean(np.abs(np.fft.rfft(impulse, axis=1)[:, inside]) ** 2)))


def room_response(count: int) -> np.ndarray:
    padded = np.zeros((2, count))
    impulse = room_impulse()
    padded[:, : impulse.shape[1]] = impulse
    return spectrum(padded) * equaliser((("lowcut", 190.0), ("highcut", 7500.0)), count)


@lru_cache(maxsize=2)
def k_weighting(count: int) -> np.ndarray:
    """How strongly the ear hears each frequency, as defined for loudness meters (ITU-R BS.1770)."""
    back = np.exp(-2j * np.pi * np.arange(count // 2 + 1) / count)
    shelf = (1.53512485958697 - 2.69169618940638 * back + 1.19839281085285 * back**2) / (
        1 - 1.69065929318241 * back + 0.73248077421585 * back**2
    )
    return shelf * (1 - back) ** 2 / (1 - 1.99004745483398 * back + 0.99007225036621 * back**2)


def loudness_curve(values: np.ndarray, count: int, window: float = 0.4, hop: float = 0.1) -> np.ndarray:
    """Loudness (LUFS) of overlapping windows, from the spectrum of a stereo loop."""
    heard = signal_of(values * k_weighting(count), count)
    power = np.concatenate([[0.0], np.cumsum(np.sum(heard**2, axis=0))])
    size, step = int(window * SAMPLE_RATE), int(hop * SAMPLE_RATE)
    starts = np.arange(0, count - size + 1, step)
    return -0.691 + 10 * np.log10((power[starts + size] - power[starts]) / size + 1e-12)


def loudness(values: np.ndarray, count: int) -> float:
    """Integrated loudness in LUFS. Silence and very quiet moments are left out, as the standard says."""
    curve = loudness_curve(values, count)
    curve = curve[curve > -70]
    if curve.size == 0:
        return -120.0
    gate = 10 * np.log10(np.mean(10 ** (curve / 10))) - 10
    return float(10 * np.log10(np.mean(10 ** (curve[curve > gate] / 10))))


def compress(mix: np.ndarray, threshold: float, ratio: float, attack: float = 0.025, release: float = 0.22) -> tuple[np.ndarray, float]:
    """Gentle glue for the whole band. Returns the result and the strongest gain reduction in dB."""
    hop = 64
    count = mix.shape[1]
    blocks = count // hop
    listened = mix[:, : blocks * hop].reshape(2, blocks, hop)
    level = 10 * np.log10(np.mean(listened**2, axis=(0, 2)) + 1e-10)
    knee = 8.0
    over = level - threshold
    soft = np.where(np.abs(over) < knee / 2, (over + knee / 2) ** 2 / (2 * knee), np.maximum(over, 0.0))
    wanted = (soft * (1 - 1 / ratio)).tolist()
    rise, sink = np.exp(-hop / SAMPLE_RATE / attack), np.exp(-hop / SAMPLE_RATE / release)
    state, reduction = 0.0, [0.0] * blocks
    for _ in range(2):  # the second round starts in the state the loop ends in
        for index, target in enumerate(wanted):
            state = target + (state - target) * (rise if target > state else sink)
            reduction[index] = state
    centres = (np.arange(blocks) + 0.5) * hop
    curve = np.interp(np.arange(count), centres, reduction, period=count)
    return mix * 10 ** (-curve / 20), float(max(reduction))


def true_peak(mix: np.ndarray) -> np.ndarray:
    """Highest value the converter will reach around every sample (4 times oversampled), left and right together."""
    margin = 64
    wrapped = np.concatenate([mix[:, -margin:], mix, mix[:, :margin]], axis=1)
    fine = np.abs(resample_poly(wrapped, 4, 1, axis=1)).max(axis=0)
    return fine.reshape(-1, 4).max(axis=1)[margin:-margin]


def limit(mix: np.ndarray, ceiling_db: float, look: float = 0.004) -> tuple[np.ndarray, float]:
    """Turns the volume down just before a peak would pass the ceiling. Returns the result and the strongest cut in dB."""
    needed = np.minimum(1.0, decibels(ceiling_db) / np.maximum(true_peak(mix), 1e-9))
    size = int(look * SAMPLE_RATE) | 1
    gain = minimum_filter1d(needed, 2 * size + 1, mode="wrap")
    gain = uniform_filter1d(uniform_filter1d(gain, size, mode="wrap"), size, mode="wrap")
    return mix * gain, float(-20 * np.log10(gain.min()))
