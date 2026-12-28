"""Melody voices that sing in one long breath: flute, whistle, ocarina, clarinet, theremin, brass, a soft synth lead."""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..tone import decibels
from .base import Line


@dataclass(frozen=True)
class Wind(Line):
    """Tone colour from two lists of harmonic levels in dB, one for soft and one for strong playing."""

    soft: tuple[float, ...] = (0,)
    strong: tuple[float, ...] = (0,)
    ceiling: float = 5000.0  # hertz: harmonics fade out above this

    def colour(self, hertz: np.ndarray, force: np.ndarray) -> list[tuple[int, np.ndarray]]:
        levels = []
        for index, (quiet, loud) in enumerate(zip(self.soft, self.strong)):
            number = index + 1
            fading = 1 / (1 + (number * hertz / self.ceiling) ** 4)
            levels.append((number, 10 ** ((quiet + (loud - quiet) * force) / 20) * fading))
        return levels


@dataclass(frozen=True)
class Brass(Line):
    """The harder brass is blown, the brighter it gets: the edge of the spectrum moves up with the force."""

    edge: tuple[float, float] = (650.0, 2900.0)  # hertz at very soft and very strong playing
    bell: float = 1250.0  # hertz that the bell favours

    def colour(self, hertz: np.ndarray, force: np.ndarray) -> list[tuple[int, np.ndarray]]:
        edge = self.edge[0] + (self.edge[1] - self.edge[0]) * force
        levels = []
        for number in range(1, min(30, int(8500 / hertz.min())) + 1):
            place = number * hertz
            ringing = 1 + 0.9 * np.exp(-(((place - self.bell) / 700) ** 2))
            levels.append((number, number**-0.45 / (1 + (place / edge) ** 3.2) * ringing))
        total = np.sqrt(sum(level**2 for _, level in levels))
        return [(number, level / total) for number, level in levels]


FLUTE = Wind(
    attack=0.06, release=0.1, glide=0.055, tongue=0.45, scoop=-120, vibrato_rate=5.2, vibrato_depth=15, vibrato_delay=0.18, vibrato_swell=0.12,
    breath=0.06, hiss=0.03, chiff=0.03, soft=(0, -16, -19, -34, -40), strong=(0, -8, -9, -25, -31, -36), ceiling=5000,
)
WHISTLE = Wind(
    attack=0.05, release=0.09, glide=0.058, tongue=0.4, scoop=-85, vibrato_rate=5.8, vibrato_depth=20, vibrato_delay=0.24, vibrato_swell=0.06,
    breath=0.085, hiss=0.007, chiff=0.03, unsteady=8, soft=(0, -48), strong=(0, -40, -47), ceiling=5200,
)
OCARINA = Wind(
    attack=0.045, release=0.08, glide=0.04, tongue=0.4, scoop=-70, vibrato_rate=5.0, vibrato_depth=14, vibrato_delay=0.22, vibrato_swell=0.08,
    breath=0.06, hiss=0.012, chiff=0.06, soft=(0, -27, -25, -38), strong=(0, -19, -17, -30, -32), ceiling=4200,
)
CLARINET = Wind(
    attack=0.04, release=0.08, glide=0.022, tongue=0.35, scoop=-12, vibrato_rate=4.9, vibrato_depth=6, vibrato_delay=0.35, vibrato_swell=0.05,
    breath=0.018, hiss=0.004, chiff=0.02, soft=(0, -40, -14, -42, -26, -44, -36), strong=(0, -30, -5, -30, -11, -30, -18, -32, -25), ceiling=3600,
)
THEREMIN = Wind(
    attack=0.05, release=0.16, glide=0.2, tongue=0.6, scoop=-160, vibrato_rate=5.9, vibrato_depth=42, vibrato_delay=0.13, vibrato_swell=0.07,
    breath=0.03, unsteady=7, soft=(0, -19, -34, -44), strong=(0, -11, -24, -33, -40), ceiling=3800,
)
SOFT_LEAD = Wind(
    attack=0.02, release=0.14, glide=0.05, tongue=0.5, scoop=-8, vibrato_rate=5.0, vibrato_depth=9, vibrato_delay=0.3, unsteady=2, players=2, width=0.35,
    soft=(0, -22, -11, -30, -19, -36, -27), strong=(0, -15, -8, -22, -13, -27, -18, -32, -23), ceiling=2800,
)
BRASS = Brass(
    attack=0.04, release=0.09, glide=0.02, tongue=0.22, scoop=-22, vibrato_rate=5.1, vibrato_depth=8, vibrato_delay=0.35, vibrato_swell=0.05,
    hiss=0.003, chiff=0.012, unsteady=4, players=3, width=0.4,
)
LOW_BRASS = Brass(
    attack=0.045, release=0.1, glide=0.02, tongue=0.25, scoop=-20, vibrato_depth=5, vibrato_delay=0.4, unsteady=4, players=2, width=0.3,
    edge=(420.0, 1500.0), bell=600.0,
)


def level_of(harmonics: tuple[float, ...]) -> float:
    """Sum of the harmonics' power, handy when two voices should be equally strong."""
    return float(np.sqrt(sum(decibels(level) ** 2 for level in harmonics)))
