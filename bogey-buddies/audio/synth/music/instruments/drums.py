"""Drums and hand percussion. Each drum is a function (pitch, seconds, velocity, rng) -> sound.

Skins and wood are a few dying partials with a short pitch drop, rattles and brushes are shaped noise, jingles are clusters of
metal partials. Four takes of every hit keep repeated strokes from sounding like a machine. The treble is kept soft on purpose.
"""

from __future__ import annotations

from typing import Callable

import numpy as np

from ..tone import band, bent_clock, count_of, damped, fade_in, fade_out, fall, frequency, noise, sine, times
from .base import Struck

Hit = Callable[[float, float, float, np.random.Generator], np.ndarray]


class Drum(Struck):
    takes = 4

    def __init__(self, hit: Hit):
        self.hit = hit

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        return self.hit(pitch, seconds, velocity, rng)


def _burst(rng: np.random.Generator, count: int, low: float, high: float, seconds: float, order: int = 1) -> np.ndarray:
    return band(noise(rng, count), low, high, order) * fall(count, seconds)


def _jingles(rng: np.random.Generator, count: int, low: float, high: float, pieces: int, seconds: tuple[float, float]) -> np.ndarray:
    """Small metal discs: many high partials, each with its own ring time."""
    partials = [
        (rng.uniform(low, high), rng.uniform(0.4, 1.0) / np.sqrt(pieces), rng.uniform(*seconds), rng.random()) for _ in range(pieces)
    ]
    return damped(partials, count)


def soft_kick(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.34)
    clock = times(count)
    hertz = 50 + 78 * np.exp(-clock / 0.02) + 16 * np.exp(-clock / 0.09)
    body = sine(np.cumsum(hertz) / 48000) * fall(count, 0.36)
    felt = 0.16 * velocity * _burst(rng, count, 300, 2600, 0.018)
    return fade_out(fade_in(body + felt, 0.0015), 0.02)


def stomp(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """A boot on wooden planks: a low thump, the plank answering, and a little rattle."""
    count = count_of(0.4)
    clock = bent_clock(count, 500, 0.02)
    plank = damped([(74, 1.0, 0.3, 0.0), (131, 0.5, 0.22, 0.1), (247, 0.3, 0.13, 0.3), (418, 0.2, 0.09, 0.6), (655, 0.1, 0.06, 0.2)], count, clock)
    dust = 0.2 * velocity * _burst(rng, count, 250, 1800, 0.06)
    return fade_out(fade_in(plank + dust, 0.002), 0.02)


def brush_tap(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.3)
    wires = _burst(rng, count, 1100, 6200, 0.15) + 0.35 * _burst(rng, count, 500, 1500, 0.09)
    skin = damped([(186 * rng.uniform(0.98, 1.02), 0.5, 0.13, 0), (331, 0.28, 0.1, 0.2)], count)
    return fade_out(fade_in(0.55 * wires + skin, 0.004), 0.02)


def brush_swirl(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """Wires stirred over the skin: swells and fades within the written length."""
    count = count_of(seconds * 1.15)
    bow = np.sin(np.pi * np.linspace(0, 1, count) ** 0.8) ** 1.5
    return band(noise(rng, count), 1300, 5200, 1) * bow.astype(np.float32)


def rim(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.12)
    shift = rng.uniform(0.985, 1.015)
    wood = damped([(415 * shift, 0.7, 0.05, 0), (1130 * shift, 0.8, 0.045, 0.1), (1780 * shift, 0.6, 0.035, 0.3), (2950 * shift, 0.25, 0.02, 0.5)], count)
    return fade_out(fade_in(wood + 0.15 * _burst(rng, count, 1000, 4000, 0.01), 0.0006), 0.01)


def toy_snare(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.26)
    clock = bent_clock(count, 120, 0.012)
    skin = damped([(214 * rng.uniform(0.99, 1.01), 0.8, 0.12, 0), (342, 0.5, 0.09, 0.2), (498, 0.25, 0.07, 0.4)], count, clock)
    wires = _burst(rng, count, 1500, 6800, 0.13 + 0.06 * velocity)
    return fade_out(fade_in(skin + (0.35 + 0.3 * velocity) * wires, 0.001), 0.02)


def hat(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.12)
    metal = _jingles(rng, count, 4200, 9000, 16, (0.03, 0.08))
    return fade_out(fade_in(0.5 * _burst(rng, count, 4800, 9500, 0.05) + metal, 0.001), 0.01)


def open_hat(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.45)
    metal = _jingles(rng, count, 3800, 8800, 24, (0.15, 0.4))
    return fade_out(fade_in(0.4 * _burst(rng, count, 4500, 9000, 0.3) + metal, 0.002), 0.05)


def shaker(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """A handful of seeds: they slide first and hit the wall a moment later. Single grains, not a smooth hiss."""
    count = count_of(0.17)
    slide = count_of(0.05 - 0.018 * velocity)
    shape = np.concatenate([np.linspace(0, 1, slide) ** 2, fall(count - slide, 0.13)])
    grains = noise(rng, count) * (rng.random(count) < 0.03)
    return fade_out((band(grains, 4300, 8600, 2) * shape).astype(np.float32) * 6, 0.02)


def _shaken(rng: np.random.Generator, count: int, hits: int, reach: float, low: float, high: float, pieces: int, ring: tuple[float, float]) -> np.ndarray:
    """One shake of many small metal parts. They hit one after another within `reach` seconds, which is what makes it jingle."""
    out = np.zeros(count, np.float32)
    for index in range(hits):
        delay = 0 if index == 0 else int(rng.uniform(0.002, reach) * 48000)
        out[delay:] += _jingles(rng, count - delay, low, high, pieces, ring) * np.float32(rng.uniform(0.35, 1.0))
    return out


def sleigh_bells(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.5)
    return fade_out(_shaken(rng, count, 24, 0.09, 3400, 8200, 3, (0.12, 0.45)), 0.03)


def tambourine(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(0.32)
    skin = 0.35 * velocity * damped([(260, 1, 0.07, 0), (430, 0.5, 0.05, 0.2)], count)
    return fade_out(_shaken(rng, count, 11, 0.035, 4600, 9600, 12, (0.08, 0.3)) + skin, 0.02)


def hand_drum(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """Bongo, conga or djembe, tuned to the written pitch: the partials of a round skin with a palm slap on top."""
    hertz = frequency(pitch) * rng.uniform(0.99, 1.01)
    ring = 0.34 * (hertz / 200) ** -0.4
    count = count_of(ring * 1.1)
    skin = [(1.0, 1.0, 1.0), (1.594, 0.55, 0.6), (2.136, 0.35, 0.45), (2.296, 0.22, 0.4), (2.653, 0.2, 0.35), (3.5, 0.1, 0.2)]
    partials = [(hertz * ratio, level * (0.6 + 0.4 * velocity if ratio > 1 else 1), ring * share, 0.0) for ratio, level, share in skin]
    palm = 0.28 * velocity * _burst(rng, count, 700, 3800, 0.022)
    return fade_out(fade_in(damped(partials, count, bent_clock(count, 90 * velocity, 0.018)) + palm, 0.0012), 0.02)


def frame_drum(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """A big flat skin played with a soft stick: deep, with a papery edge."""
    count = count_of(0.55)
    partials = [(88, 1.0, 0.5, 0), (141, 0.5, 0.32, 0.1), (189, 0.35, 0.25, 0.2), (236, 0.2, 0.2, 0.4), (330, 0.12, 0.12, 0.5)]
    skin = damped(partials, count, bent_clock(count, 160 * velocity, 0.025))
    return fade_out(fade_in(skin + 0.12 * velocity * _burst(rng, count, 500, 3000, 0.03), 0.0025), 0.03)


def woodblock(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    hertz = frequency(pitch) * rng.uniform(0.995, 1.005)
    count = count_of(0.14)
    box = damped([(hertz, 1.0, 0.075, 0), (hertz * 1.51, 0.5, 0.05, 0.2), (hertz * 2.62, 0.3, 0.03, 0.4)], count)
    return fade_out(fade_in(box + 0.12 * _burst(rng, count, 1200, 4500, 0.008), 0.0007), 0.01)


def finger_snap(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """First the finger slides off the thumb, 10 ms later it hits the palm. The hollow hand rings around 1.9 kHz."""
    count = count_of(0.2)
    palm = count_of(0.01)
    hollow = 1900 * rng.uniform(0.95, 1.05)
    out = 0.5 * _burst(rng, count, 1500, 6000, 0.006)
    out[palm:] += 3 * _burst(rng, count - palm, hollow - 250, hollow + 250, 0.085, 2) + 0.4 * _burst(rng, count - palm, 900, 5000, 0.018)
    return fade_out(out, 0.02)


def hand_clap(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """Four people, never quite together. A clap itself lasts only a few milliseconds, the room does the rest."""
    count = count_of(0.16)
    out = np.zeros((2, count), np.float32)
    for index in range(4):
        delay = 0 if index == 0 else count_of(min(0.05, abs(rng.normal(0, 0.02))))
        hollow = np.exp(rng.uniform(np.log(750), np.log(3400)))
        palms = _burst(rng, count - delay, hollow / 1.6, hollow * 1.6, 0.0065 * rng.uniform(0.7, 1.6), 2)
        palms += 0.28 * _burst(rng, count - delay, 3000, 9000, 0.012)
        side = rng.uniform(-0.6, 0.6)
        out[0, delay:] += (1 - side) * palms
        out[1, delay:] += (1 + side) * palms
    return fade_out(out, 0.02)


def triangle(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(1.3)
    partials = [(1620, 0.25, 0.9, 0), (2980, 0.6, 1.2, 0.1), (4390, 0.7, 1.0, 0.3), (5870, 0.45, 0.8, 0.5), (7410, 0.2, 0.5, 0.7)]
    return fade_out(fade_in(damped(partials, count), 0.0012), 0.05)


def cymbal_swell(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """Soft mallets rolling on a cymbal: grows over the written length, then rings out."""
    grow, ring = count_of(seconds), count_of(1.1)
    metal = band(noise(rng, grow + ring), 2200, 7600, 1) + 0.4 * band(noise(rng, grow + ring), 700, 2200, 1)
    flutter = 1 + 0.15 * np.sin(2 * np.pi * 13 * times(grow + ring))
    shape = np.concatenate([np.linspace(0, 1, grow) ** 2.6, np.exp(-5.0 * times(ring))]) * flutter
    return fade_out(metal * shape.astype(np.float32), 0.1)


def soft_crash(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    count = count_of(1.9)
    wash = band(noise(rng, count), 2300, 7800, 1) * (0.7 * fall(count, 1.7) + 0.5 * fall(count, 0.35))
    metal = _jingles(rng, count, 600, 6000, 40, (0.6, 1.8))
    return fade_out(fade_in(0.6 * wash + 0.8 * metal, 0.004), 0.2)


def timpani(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    hertz = frequency(pitch)
    count = count_of(1.3)
    partials = [(hertz, 1.0, 1.2, 0), (hertz * 1.5, 0.6, 0.9, 0.1), (hertz * 1.99, 0.35, 0.6, 0.2), (hertz * 2.44, 0.2, 0.4, 0.4), (hertz * 0.85, 0.3, 0.15, 0)]
    skin = damped(partials, count, bent_clock(count, 60 * velocity, 0.03))
    return fade_out(fade_in(skin + 0.1 * velocity * _burst(rng, count, 200, 1200, 0.04), 0.003), 0.1)


def clock_tick(pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
    """The gear of an old clock. Written pitch 60 is 'tick', 57 the lower 'tock'."""
    count = count_of(0.09)
    shift = 2 ** ((pitch - 60) / 12) * rng.uniform(0.99, 1.01)
    gear = damped([(1240 * shift, 0.8, 0.035, 0), (2130 * shift, 0.6, 0.025, 0.2), (3420 * shift, 0.35, 0.014, 0.4)], count)
    return fade_out(fade_in(gear + 0.1 * _burst(rng, count, 1500, 5500, 0.006), 0.0005), 0.01)
