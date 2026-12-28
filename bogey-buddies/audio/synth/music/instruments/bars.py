"""Struck bars, tines and bells: marimba, xylophone, vibraphone, celesta, glockenspiel, music box, toy piano.

A bar has a few partials that are not harmonics. Their ratios say what the bar is and how it is held:
1 : 4 : 10 is a wooden bar hollowed out by the maker, 1 : 2.76 : 5.4 a plain metal bar, 1 : 6.27 : 17.5 a tine held at one end.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..tone import band, cents, count_of, damp_after, damped, decibels, fade_in, fade_out, fall, frequency, noise
from .base import Struck


@dataclass(frozen=True)
class Bar(Struck):
    modes: tuple[tuple[float, float, float], ...]  # (ratio to the fundamental, level in dB, share of the ring time)
    ring: float  # seconds until A4 is 60 dB quieter
    slope: float  # how much faster high notes die
    mallet: float  # hertz: partials above this are softened, a hard mallet has a high value
    knock: float  # level of the contact noise
    knock_band: tuple[float, float] = (900, 3500)
    knock_time: float = 0.012
    speak: float = 0.0012  # seconds of contact
    release: float | None = None  # damper time, None = rings freely
    beat: float = 0.0  # hertz between the two almost equal tones of a slightly uneven bar
    spread: float = 0.45
    middle: int = 76
    takes: int = 3

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        hertz = frequency(pitch) * cents(rng.normal(0, 0.8))
        ring = self.ring * (hertz / 440.0) ** -self.slope
        length = min(1.1 * ring, 6.0)
        if self.release is not None:
            length = min(length, seconds + 1.2 * self.release)
        count = count_of(length)
        reach = self.mallet * (0.55 + 0.75 * velocity)
        partials = []
        for ratio, level, share in self.modes:
            softened = decibels(level) * np.exp(-((hertz * (ratio - 1) / reach) ** 1.3)) * rng.uniform(0.9, 1.1)
            partials.append((hertz * ratio, softened, ring * share, 0.0))
            if self.beat:
                partials.append((hertz * ratio + self.beat * ratio**0.5, 0.45 * softened, ring * share, 0.02))
        out = fade_in(damped(partials, count), self.speak)
        contact = min(count, count_of(3 * self.knock_time))
        out[:contact] += self.knock * (0.5 + 0.7 * velocity) * band(noise(rng, contact), *self.knock_band) * fall(contact, 2.2 * self.knock_time)
        if self.release is not None:
            damp_after(out, seconds, self.release)
        return fade_out(out, 0.004)


MARIMBA = Bar(modes=((1, 0, 1), (3.98, -14, 0.2), (9.6, -23, 0.14)), ring=1.5, slope=0.75, mallet=4200, knock=0.3, knock_band=(350, 1900), speak=0.0007)
XYLOPHONE = Bar(modes=((1, 0, 1), (3.0, -9, 0.45), (6.1, -17, 0.25)), ring=0.42, slope=0.7, mallet=6000, knock=0.22, knock_band=(900, 3800), speak=0.0009)
VIBRAPHONE = Bar(modes=((1, 0, 1), (4.0, -19, 0.31), (9.9, -16, 0.07)), ring=5.2, slope=0.7, mallet=2900, knock=0.34, knock_band=(500, 2200), knock_time=0.027, speak=0.0025, release=0.32)
CELESTA = Bar(modes=((1, 0, 1), (2.0, -27, 0.6), (2.77, -23, 0.2), (5.4, -31, 0.1)), ring=2.0, slope=0.55, mallet=5200, knock=0.05, knock_band=(500, 2400), speak=0.0014, release=0.5, beat=0.9)
GLOCKENSPIEL = Bar(modes=((1, 0, 1), (2.756, -15, 0.35), (5.404, -25, 0.15)), ring=4.0, slope=0.55, mallet=7000, knock=0.04, knock_band=(2500, 6500), speak=0.0006, beat=1.3)
MUSIC_BOX = Bar(modes=((1, 0, 1), (2.0, -21, 0.5), (6.27, -21, 0.16), (17.5, -34, 0.05)), ring=2.8, slope=0.6, mallet=9000, knock=0.07, knock_band=(1800, 5200), knock_time=0.006, speak=0.0005, beat=1.7, spread=0.3)
TOY_PIANO = Bar(modes=((1, 0, 1), (2.02, -9, 0.6), (3.06, -17, 0.4), (5.9, -20, 0.2)), ring=1.5, slope=0.6, mallet=6500, knock=0.16, knock_band=(700, 2600), speak=0.0007, release=0.18, beat=1.1)
