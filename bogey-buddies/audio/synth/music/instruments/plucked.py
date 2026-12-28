"""Plucked strings: ukulele, guitar, harp, pizzicato section and upright bass. All are the same string loop
(tone.karplus_strong) with different fingers, string lengths and wooden boxes. The box is an equaliser (BODY) on the part."""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..tone import SAMPLE_RATE, band, cents, count_of, damp_after, double_rate, fade_in, fade_out, fall, frequency, karplus_strong, noise, soft_pluck
from .base import Struck


@dataclass(frozen=True)
class Plucked(Struck):
    position: float  # where the string is plucked, as a share of its length
    softness: float  # seconds the fingertip needs to let go: small = nail, large = thumb
    ring: float  # seconds until middle C is 60 dB quieter
    ring_bright: float  # the same for its treble
    slope: float  # how much faster high notes die
    finger: float = 0.05  # noise of the finger on the string
    release: float = 0.12
    detune: float = 0.9  # cents between the two directions a string swings in
    slower: int = 1  # low strings have no treble, so they can be computed at a lower rate
    players: int = 1
    spread: float = 0.0
    takes: int = 3

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        if self.players == 1:
            return self._string(pitch, seconds, velocity, rng)
        voices = [self._string(pitch, seconds, velocity, rng) for _ in range(self.players)]
        delays = [0] + [count_of(abs(rng.normal(0, 0.007))) for _ in voices[1:]]
        out = np.zeros((2, max(v.size + d for v, d in zip(voices, delays))), np.float32)
        for index, (voice, delay) in enumerate(zip(voices, delays)):
            side = (index + 0.5) / self.players * 1.1 - 0.55
            for channel, share in enumerate((1 - side, 1 + side)):
                out[channel, delay : delay + voice.size] += voice * np.float32(share / self.players**0.7)
        return out

    def _string(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        rate = SAMPLE_RATE // self.slower
        hertz = frequency(pitch) * cents(rng.normal(0, 1.2 if self.players == 1 else 4.0))
        register = (hertz / 261.6) ** -self.slope
        ring, bright = self.ring * register, self.ring_bright * register**0.5
        count = int(min(seconds + 1.3 * self.release, 1.15 * ring) * rate)
        push = soft_pluck(rate / hertz, self.position * rng.uniform(0.92, 1.08), self.softness * (1.45 - 0.75 * velocity), rate)
        push /= np.abs(push).max()
        push += self.finger * rng.standard_normal(push.size) * np.hanning(push.size)
        string = 0.72 * karplus_strong(push, hertz, ring, bright, count, rate)
        string += 0.42 * karplus_strong(push, hertz * cents(self.detune), 0.55 * ring, 0.7 * bright, count, rate)
        out = double_rate(string, self.slower)
        scratch = min(out.size, count_of(0.02))
        out[:scratch] += self.finger * 1.6 * velocity * band(noise(rng, scratch), 900, 4200) * fall(scratch, 0.012)
        return fade_out(damp_after(fade_in(out, 0.0008), seconds, self.release), 0.004)


UKULELE = Plucked(position=0.22, softness=0.0005, ring=1.4, ring_bright=0.85, slope=0.3, finger=0.14, release=0.15, detune=1.1)
GUITAR = Plucked(position=0.16, softness=0.0004, ring=3.6, ring_bright=0.5, slope=0.65, finger=0.08, release=0.2, detune=0.5)
HARP = Plucked(position=0.4, softness=0.0003, ring=2.5, ring_bright=0.18, slope=0.25, finger=0.04, release=0.25, detune=2.2, spread=0.35)
PIZZICATO = Plucked(position=0.2, softness=0.0003, ring=0.36, ring_bright=0.09, slope=0.4, finger=0.08, release=0.1, players=4)
UPRIGHT_BASS = Plucked(position=0.2, softness=0.0013, ring=1.5, ring_bright=0.2, slope=0.3, finger=0.05, release=0.11, slower=3)

UKULELE_BODY = (
    ("body", ((225, 7, 7), (415, 6, 9), (640, 4, 8), (1050, 4, 4), (2300, 3, 2.5))),
    ("lowcut", 150),
    ("highcut", 6200),
)
GUITAR_BODY = (("body", ((102, 7, 8), (205, 6, 10), (390, 3, 8), (800, 3, 4), (1900, 3, 2.5))), ("lowcut", 75), ("highcut", 5600))
HARP_BODY = (("body", ((160, 4, 5), (330, 4, 5), (700, 3, 3))), ("lowcut", 110), ("highcut", 5200))
PIZZICATO_BODY = (("body", ((275, 7, 7), (460, 7, 8), (720, 4, 6), (1100, 5, 3), (2500, 4, 2))), ("lowcut", 120), ("highcut", 5000))
BASS_BODY = (("body", ((62, 4, 5), (108, 6, 5), (190, 3, 4), (700, 4, 1.5))), ("lowcut", 38), ("highcut", 2600))
