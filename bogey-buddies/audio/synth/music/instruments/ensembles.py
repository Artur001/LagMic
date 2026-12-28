"""Groups of players and soft carpets of sound: string section, choir, synth pads.

Strings are single players, each with a vibrato and an intonation of their own. Pads and choir come from tone.ensemble_table,
which is smoother and cheaper but does not have that life."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Callable

import numpy as np

from ..tone import ENSEMBLE_SAMPLES, SAMPLE_RATE, band, cents, count_of, ensemble_table, frequency, hold_envelope, noise, read_loop, sine, times, widen
from .base import Struck


def _bump(place: np.ndarray, centre: float, width: float) -> np.ndarray:
    return np.exp(-(((place - centre) / width) ** 2))


def violin_wood(place: np.ndarray) -> np.ndarray:
    """What the body of a violin or viola does to the sound of its strings."""
    air_and_plates = 0.9 * _bump(place, 285, 45) + 1.1 * _bump(place, 480, 70) + 0.4 * _bump(place, 700, 120)
    return 1 + air_and_plates + 0.8 * _bump(place, 1050, 250) + 1.3 * _bump(place, 2450, 650) - 0.35 * _bump(place, 1550, 250)


def mellow(place: np.ndarray, fundamental: float) -> np.ndarray:
    return (place / fundamental) ** -1.25 / (1 + (place / 1150) ** 3)


def glassy(place: np.ndarray, fundamental: float) -> np.ndarray:
    number = np.round(place / fundamental)
    odd = np.where(number % 2 == 1, 1.0, 0.45)
    return odd * number**-1.1 / (1 + (place / 2100) ** 2.4)


def singing_oh(place: np.ndarray, fundamental: float) -> np.ndarray:
    vowel = 0.05 + _bump(place, 430, 130) + 0.55 * _bump(place, 820, 170) + 0.1 * _bump(place, 2600, 350)
    return (place / fundamental) ** -0.5 * vowel


def singing_ah(place: np.ndarray, fundamental: float) -> np.ndarray:
    vowel = 0.06 + _bump(place, 720, 190) + 0.65 * _bump(place, 1150, 220) + 0.16 * _bump(place, 2700, 400)
    return (place / fundamental) ** -0.5 * vowel


@dataclass(frozen=True)
class Ensemble(Struck):
    shape: Callable[[np.ndarray, float], np.ndarray]
    width: float  # cents: how far the players are apart
    attack: float
    release: float
    likeness: float = 0.4  # correlation between left and right
    takes: int = 2

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        envelope = hold_envelope(seconds, min(self.attack * (1.3 - 0.5 * velocity), 0.8 * seconds), self.release)
        table = ensemble_table(pitch, self.shape, self.width, 11)
        return widen(read_loop(table, int(rng.integers(ENSEMBLE_SAMPLES)), envelope.size), self.likeness) * envelope


@dataclass(frozen=True)
class Section(Struck):
    """A few string players on the same note."""

    players: int
    attack: float
    release: float
    edge: float = 3300.0  # hertz: the treble falls off above this
    vibrato: float = 19.0  # cents
    bow: float = 0.045  # noise of hair on string
    likeness: float = 0.55

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        attack = min(self.attack * (1.3 - 0.5 * velocity), 0.7 * seconds)
        envelope = hold_envelope(seconds, attack, self.release)
        clock = times(envelope.size)
        numbers = np.arange(1, min(26, int(8000 / frequency(pitch))) + 1)
        place = numbers * frequency(pitch)
        levels = violin_wood(place) / numbers / (1 + (place / self.edge) ** 3)
        onset = min(envelope.size, count_of(1.6 * attack))
        speaking = np.linspace(0, 1, onset, dtype=np.float32)
        audible = [(number, level, speaking ** min(2.5, 0.1 * (number - 1))) for number, level in zip(numbers, levels) if level > 0.003]
        settled = np.clip((clock - 0.12) / 0.35, 0, 1)
        out = np.zeros((2, envelope.size), np.float32)
        for player in range(self.players):
            shake = np.sin(2 * np.pi * (rng.uniform(4.9, 6.3) * clock + rng.random()))
            bend = rng.normal(0, 5.0) + settled * self.vibrato * rng.uniform(0.6, 1.3) * shake
            cycles = np.cumsum(frequency(pitch) * cents(bend)) / SAMPLE_RATE + rng.random()
            voice = self.bow * band(noise(rng, envelope.size), 900, 6500, 1)
            for number, level, rise in audible:
                harmonic = np.float32(level) * sine(number * cycles + 0.17 * number)
                harmonic[:onset] *= rise
                voice += harmonic
            side = ((player + 0.5) / self.players * 2 - 1) * np.sqrt(1 - self.likeness)
            out[0] += voice * np.float32(1 - side)
            out[1] += voice * np.float32(1 + side)
        return out * envelope / np.float32(self.players**0.6)


SOFT_STRINGS = Section(players=6, attack=0.2, release=0.35)
SHORT_STRINGS = Section(players=6, attack=0.05, release=0.16)
WARM_PAD = Ensemble(mellow, width=34, attack=0.55, release=0.9, likeness=0.3)
GLASS_PAD = Ensemble(glassy, width=30, attack=0.4, release=0.8, likeness=0.3)
CHOIR_OH = Ensemble(singing_oh, width=38, attack=0.09, release=0.22)
CHOIR_AH = Ensemble(singing_ah, width=38, attack=0.14, release=0.3)
