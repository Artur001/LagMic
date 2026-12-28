"""Electronic sounds: round synth bass, short plucks for arpeggios, FM bells."""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..tone import cents, count_of, damp_after, fade_in, fade_out, fall, frequency, sine, times
from .base import Struck


@dataclass(frozen=True)
class Filtered(Struck):
    """A saw or square wave whose treble closes after the attack, like the low-pass filter of an old synthesizer."""

    even: float  # level of the even harmonics: 1 = saw, 0 = square
    closed: float  # hertz the filter ends at
    opened: float  # extra hertz at the start of a hard note
    closing: float  # seconds until the filter is nearly closed
    ring: float  # seconds to -60 dB while the key is down
    release: float
    voices: tuple[tuple[float, float], ...] = ((0.0, 1.0),)  # (cents, level)
    sub: float = 0.0  # a sine one octave lower
    spread: float = 0.0
    middle: int = 72

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        hertz = frequency(pitch)
        count = count_of(min(seconds + 1.2 * self.release, self.ring))
        clock = times(count)
        edge = self.closed + self.opened * velocity * fall(count, 3 * self.closing)
        out = np.zeros(count, np.float32)
        for detune, share in self.voices:
            cycles = hertz * cents(detune) * clock + (0.0 if len(self.voices) == 1 else rng.random())
            for number in range(1, min(24, int(9000 / hertz)) + 1):
                level = share / number * (1.0 if number % 2 else self.even)
                if level > 0:
                    out += np.float32(level) / (1 + (number * hertz / edge) ** 4) * sine(number * cycles)
        if self.sub:
            out += np.float32(self.sub) * sine(0.5 * hertz * clock)
        out *= fall(count, self.ring)
        return fade_out(damp_after(fade_in(out, 0.003), seconds, self.release), 0.004)


@dataclass(frozen=True)
class FmBell(Struck):
    """A clear bell: the inharmonic overtones of the FM pair vanish quickly and leave a pure, slowly beating tone."""

    ratio: float = 3.5
    drive: float = 1.5
    ring: float = 3.2
    slope: float = 0.45
    spread: float = 0.5
    middle: int = 78

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        hertz = frequency(pitch)
        ring = self.ring * (hertz / 523.0) ** -self.slope
        count = count_of(ring)
        cycles = hertz * times(count)
        drive = self.drive * (0.35 + 0.8 * velocity) * fall(count, 0.45 * ring) / (2 * np.pi)
        first = fall(count, ring) * sine(cycles + drive * sine(self.ratio * cycles))
        second = 0.5 * fall(count, 0.8 * ring) * sine(cycles * cents(4.0) + 0.3 + 0.6 * drive * sine(1.0 * cycles))
        return fade_out(fade_in(first + second, 0.0015), 0.01)


SYNTH_BASS = Filtered(even=0.55, closed=260, opened=900, closing=0.09, ring=2.4, release=0.07, sub=0.0)
ARP_PLUCK = Filtered(even=0.5, closed=520, opened=2300, closing=0.07, ring=0.75, release=0.12, voices=((-5.0, 0.6), (5.0, 0.6)), spread=0.6)
FM_BELL = FmBell()
