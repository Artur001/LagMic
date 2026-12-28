"""Keyboards: FM electric piano, small pipe organ and accordion."""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..tone import band, cents, count_of, damp_after, fade_in, fade_out, fall, frequency, hold_envelope, noise, sine, times
from .base import Struck


class ElectricPiano(Struck):
    """Two FM pairs: one for the round body of the note, one for the bright 'ting' of the metal tine."""

    spread = 0.3
    middle = 62
    release = 0.22

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        hertz = frequency(pitch) * cents(rng.normal(0, 0.8))
        ring = 7.0 * (hertz / 261.6) ** -0.6
        count = count_of(min(seconds + 1.2 * self.release, ring))
        cycles = hertz * times(count)
        ratio = 14 if hertz * 14 < 8000 else 7
        body_drive = (0.5 + 1.25 * velocity) * fall(count, 0.7 * ring) + 0.18
        tine_drive = (0.24 + 0.75 * velocity) * fall(count, 0.66)
        body = fall(count, ring) * sine(cycles + body_drive * sine(cycles) / (2 * np.pi))
        tine = 0.34 * fall(count, 0.6 * ring) * sine(1.0009 * cycles + 0.2 + tine_drive * sine(ratio * cycles) / (2 * np.pi))
        out = fade_in(body + tine, 0.0018)
        return fade_out(damp_after(out, seconds, self.release), 0.004)


@dataclass(frozen=True)
class Organ(Struck):
    """A small pipe organ: a few flute-like pipes per key, each with a little puff of air when it starts to speak."""

    stops: tuple[tuple[float, float], ...] = ((0.5, 0.16), (1, 1.0), (2, 0.5), (3, 0.2), (4, 0.2), (6, 0.06), (8, 0.05))
    attack: float = 0.03
    release: float = 0.1
    chiff: float = 0.1
    spread: float = 0.5

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        hertz = frequency(pitch)
        envelope = hold_envelope(seconds, self.attack, self.release)
        clock = times(envelope.size)
        out = np.zeros(envelope.size, np.float32)
        for ratio, level in self.stops:
            place = hertz * ratio * cents(rng.normal(0, 1.5))
            softened = level / (1 + (place / 3600) ** 2)
            out += np.float32(softened) * (sine(place * clock + rng.random()) + np.float32(0.12) * sine(3 * place * clock + rng.random()))
        puff = min(out.size, count_of(0.07))
        out *= envelope
        out[:puff] += self.chiff * velocity * fade_in(band(noise(rng, puff), 1.6 * hertz, min(5.5 * hertz, 7000), 1), 0.006) * fall(puff, 0.06)
        return out


@dataclass(frozen=True)
class Accordion(Struck):
    """Steel reeds that chop the air. Three of them are tuned apart, which gives the shimmer, one sounds an octave lower.
    The upper harmonics of a reed speak later than the lower ones, without that it turns into a synthesizer."""

    reeds: tuple[tuple[float, float, float], ...] = ((1, 1.0, 0.6), (1, 15.0, 0.5), (1, -13.0, 0.5), (0.5, 2.0, 0.33))  # (octave, cents, level)
    attack: float = 0.045
    release: float = 0.055
    spread: float = 0.4
    middle: int = 69

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        envelope = hold_envelope(seconds, min(self.attack * (1.3 - 0.5 * velocity), 0.6 * seconds), self.release)
        clock = times(envelope.size)
        speaking = np.clip(clock / (1.8 * self.attack), 0, 1).astype(np.float32)
        out = np.zeros(envelope.size, np.float32)
        for octave, detune, level in self.reeds:
            hertz = frequency(pitch) * octave * cents(detune + rng.normal(0, 0.6))
            cycles = hertz * (clock + 0.0002 * np.exp(-clock / 0.03)) + rng.random()
            for number in range(1, min(30, int(8500 / hertz)) + 1):
                place = number * hertz
                strength = level * number**-0.2 / (1 + (place / (2100 + 1300 * velocity)) ** 2.6) * (0.65 if number == 1 else 1.0)
                late = speaking ** min(3.0, 0.25 * (number - 1))
                out += np.float32(strength) * late * sine(number * cycles + 0.31 * number * number)
        return 0.5 * out * envelope


ELECTRIC_PIANO = ElectricPiano()
PIPE_ORGAN = Organ()
ACCORDION = Accordion()
