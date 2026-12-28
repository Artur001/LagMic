"""
Numbers that describe a sound, used to set levels and to check results without ears.

Loudness follows ITU-R BS.1770 (the scale behind LUFS). A mono sound counts as if it came from both speakers.
"""

import numpy as np
from scipy import signal

from .dsp import SR, count

_K_WEIGHTING = (
    ([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]),
    ([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621]),
)


def _weighted_power(sound):
    if sound.ndim == 1:
        sound = np.stack([sound, sound], 1)
    for b, a in _K_WEIGHTING:
        sound = signal.lfilter(b, a, sound, axis=0)
    return np.sum(sound**2, axis=1)


def loudness(sound):
    """Average loudness in LUFS (no gating; meant for loops and ambiences)."""
    twice = np.concatenate([sound, sound])
    return -0.691 + 10 * np.log10(np.mean(_weighted_power(twice)[len(sound) :]) + 1e-20)


def hit_loudness(sound, window=0.1):
    """Loudness of the loudest 100 ms. Fits short sounds better than LUFS, which averages over 400 ms."""
    n = count(window)
    power = np.concatenate([np.zeros(n), _weighted_power(sound), np.zeros(n)])
    total = np.concatenate([[0.0], np.cumsum(power)])
    return -0.691 + 10 * np.log10(np.max(total[n:] - total[:-n]) / n + 1e-20)


def phone_loss(sound):
    """How many dB of loudness a small speaker without bass (nothing below 350 Hz) takes away."""
    high = signal.butter(4, 350, "high", fs=SR, output="sos")
    return hit_loudness(sound) - hit_loudness(signal.sosfilt(high, sound, axis=0))


def true_peak(sound):
    """Highest level between the samples as well, in dB full scale."""
    return 20 * np.log10(np.max(np.abs(signal.resample_poly(sound, 4, 1, axis=0))) + 1e-12)


def _mono(sound):
    return sound if sound.ndim == 1 else sound.mean(axis=1)


def envelope(sound, window=0.0005):
    """Peak level over time in steps of half a millisecond (or another window)."""
    mono = np.abs(_mono(sound))
    n = max(count(window), 1)
    padded = np.pad(mono, (0, -len(mono) % n))
    return padded.reshape(-1, n).max(axis=1)


def attack_ms(sound):
    """Time from 10 % to 90 % of the highest peak."""
    step = 0.00025
    level = envelope(sound, step)
    top = level.max()
    end = int(np.argmax(level >= 0.9 * top))
    quiet = np.nonzero(level[: end + 1] < 0.1 * top)[0]
    return (end - (quiet[-1] + 1 if len(quiet) else 0)) * step * 1000


def decay_ms(sound):
    """Time from the highest peak until the sound stays 20 dB below it."""
    step = 0.001
    level = envelope(sound, step)
    top = int(np.argmax(level))
    loud = np.nonzero(level > 0.1 * level[top])[0]
    return (loud[-1] + 1 - top) * step * 1000


def spectrum(sound):
    mono = _mono(sound)
    return np.fft.rfftfreq(len(mono), 1 / SR), np.abs(np.fft.rfft(mono)) ** 2


def centroid(sound):
    """Centre of gravity of the spectrum in Hz: how bright the sound is."""
    f, power = spectrum(sound)
    return float(np.sum(f * power) / (np.sum(power) + 1e-20))


def share(sound, low, high):
    """Part of the energy (0..1) between two frequencies."""
    f, power = spectrum(sound)
    return float(power[(f >= low) & (f < high)].sum() / (power.sum() + 1e-20))


def crest(sound):
    """Peak level above average level in dB: high for clicks, low for steady sounds."""
    return float(20 * np.log10(np.max(np.abs(sound)) / np.sqrt(np.mean(sound**2)) + 1e-12))


def offset(sound):
    """Constant offset relative to the peak."""
    return float(np.max(np.abs(np.mean(np.atleast_2d(sound.T), axis=-1))) / (np.max(np.abs(sound)) + 1e-12))


def seam(loop):
    """
    How much the jump from the last to the first sample of a loop stands out: the curvature there compared with the
    largest curvature found anywhere else. Below 1 the seam cannot be told from the rest.
    """
    loop = loop.reshape(len(loop), -1)
    bend = np.abs(np.roll(loop, -1, 0) - 2 * loop + np.roll(loop, 1, 0))
    return float(max(bend[0].max(), bend[-1].max()) / (bend[1:-1].max() + 1e-12))


def picture(sound, bands=40, step=0.01, floor=-55.0):
    """Coarse picture of a sound: level in dB per frequency band and time step, loudest cell at 0."""
    n = 1024
    mono = np.concatenate([np.zeros(n // 2), _mono(sound), np.zeros(n)])
    _, _, cells = signal.stft(mono, SR, nperseg=n, noverlap=n - count(step), boundary=None, padded=False)
    power = np.abs(cells) ** 2
    f = np.fft.rfftfreq(n, 1 / SR)
    edges = 700 * (10 ** (np.linspace(np.log10(1 + 80 / 700), np.log10(1 + 16000 / 700), bands + 1)) - 1)
    which = np.digitize(f, edges) - 1
    banded = np.stack([power[which == b].sum(axis=0) if np.any(which == b) else power[0] * 0 for b in range(bands)])
    return np.maximum(10 * np.log10(banded / banded.max() + 1e-12), floor)


def difference(first, second):
    """How different two sounds are, in dB averaged over the parts where at least one of them is audible."""
    a, b = picture(first), picture(second)
    length = max(a.shape[1], b.shape[1])
    a, b = (np.pad(p, ((0, 0), (0, length - p.shape[1])), constant_values=-55.0) for p in (a, b))
    audible = np.maximum(a, b) > -45
    return float(np.abs(a - b)[audible].mean())
