"""The two ways of playing that all instruments build on.

Struck: every note is a sound of its own that may ring into the next one (strings, bars, keys, drums).
Line: one voice sings a whole phrase, with glides, vibrato and breath that carry on from note to note (winds, theremin, brass).
"""

from __future__ import annotations

import zlib
from collections import defaultdict
from dataclasses import dataclass

import numpy as np

from ..tone import SAMPLE_RATE, band, cents, count_of, frequency, noise, sine, times

LOUDNESS_POWER = 1.6  # velocity 0.5 is about 10 dB quieter than velocity 1


@dataclass(frozen=True)
class Event:
    """A note as the player performs it. Times are in seconds."""

    start: float
    length: float
    pitch: float
    velocity: float
    slur: bool


def seed_of(*values: object) -> int:
    """A fixed seed from readable values, so that every build sounds the same."""
    return zlib.crc32(repr(values).encode())


class Canvas:
    """A stereo recording of the whole loop. What runs over the end continues at the beginning."""

    def __init__(self, count: int):
        self.sound = np.zeros((2, count), np.float32)

    def add(self, sound: np.ndarray, start: float, pan: float = 0.0, gain: float = 1.0) -> None:
        """Mono sounds are panned with constant power, stereo sounds are only leaned to one side."""
        if sound.ndim == 1:
            angle = (pan + 1) * np.pi / 4
            sides = ((np.cos(angle) * np.sqrt(2), sound), (np.sin(angle) * np.sqrt(2), sound))
        else:
            sides = ((min(1.0, 1.0 - pan), sound[0]), (min(1.0, 1.0 + pan), sound[1]))
        count = self.sound.shape[1]
        at = int(round(start * SAMPLE_RATE)) % count
        for channel, (share, samples) in enumerate(sides):
            position, done = at, 0
            while done < samples.size:
                size = min(count - position, samples.size - done)
                self.sound[channel, position : position + size] += np.float32(share * gain) * samples[done : done + size]
                done += size
                position = 0


class Struck:
    takes = 2  # a repeated note alternates between this many slightly different recordings
    spread = 0.0  # how far low notes sit left and high notes right
    middle = 67  # the pitch that sits in the centre when spread

    def sound(self, pitch: float, seconds: float, velocity: float, rng: np.random.Generator) -> np.ndarray:
        """One note, about as loud as every other note of the instrument. Velocity only changes its colour here."""
        raise NotImplementedError

    def play(self, events: list[Event], canvas: Canvas, pan: float, seed: int) -> None:
        recordings: dict[tuple, np.ndarray] = {}
        played: dict[tuple, int] = defaultdict(int)
        for event in events:
            strength = max(0.1, round(event.velocity * 8) / 8)
            seconds = max(0.05, round(event.length * 25) / 25)
            note = (event.pitch, seconds, strength)
            key = (*note, played[note] % self.takes)
            played[note] += 1
            if key not in recordings:
                recordings[key] = self.sound(event.pitch, seconds, strength, np.random.default_rng([seed, seed_of(key)]))
            place = np.clip(pan + self.spread * (event.pitch - self.middle) / 24, -1, 1)
            canvas.add(recordings[key], event.start, place, event.velocity**LOUDNESS_POWER)


CONTROL_STEP = 48  # movements such as vibrato and swells are drawn at 1000 points per second
CONTROL_RATE = SAMPLE_RATE // CONTROL_STEP


def _smooth(curve: np.ndarray, seconds: float) -> np.ndarray:
    size = max(3, int(seconds * CONTROL_RATE) | 1)
    window = np.hanning(size + 2)[1:-1]
    padded = np.pad(curve, size // 2, mode="edge")
    return np.convolve(padded, window / window.sum(), mode="valid")


def _wander(rng: np.random.Generator, size: int, speed: float) -> np.ndarray:
    """Slow random movement around 0 with a spread of about 1. speed is in changes per second."""
    knots = rng.standard_normal(int(size / CONTROL_RATE * speed) + 4)
    return _smooth(np.interp(np.arange(size) * speed / CONTROL_RATE, np.arange(knots.size), knots), 0.6 / speed)


@dataclass(frozen=True)
class Line:
    """A single melodic voice."""

    attack: float = 0.03  # seconds to speak
    release: float = 0.09
    glide: float = 0.03  # seconds to move between slurred notes
    tongue: float = 0.35  # how much sound is left between two separate notes
    scoop: float = -25.0  # cents: the first note of a phrase starts off by this much
    vibrato_rate: float = 5.2
    vibrato_depth: float = 14.0  # cents
    vibrato_delay: float = 0.22
    vibrato_swell: float = 0.0  # how much the vibrato also moves the volume
    breath: float = 0.0  # air that follows the pitch
    hiss: float = 0.0  # air that does not
    chiff: float = 0.0  # extra air when a note starts
    unsteady: float = 3.0  # cents of slow drift
    players: int = 1  # several players in unison, spread over the stereo field
    width: float = 0.0

    def colour(self, hertz: np.ndarray, force: np.ndarray) -> list[tuple[int, np.ndarray]]:
        """The level of each harmonic (number, level over time) for the current pitch and playing force (0 to 1)."""
        raise NotImplementedError

    def play(self, events: list[Event], canvas: Canvas, pan: float, seed: int) -> None:
        for index, phrase in enumerate(_phrases(events)):
            for player in range(self.players):
                rng = np.random.default_rng([seed, index, player])
                side = 0.0 if self.players == 1 else self.width * (2 * player / (self.players - 1) - 1)
                late = 0.0 if player == 0 else rng.uniform(0.0, 0.014)
                canvas.add(self._sing(phrase, rng), phrase[0].start + late - 0.02, np.clip(pan + side, -1, 1), 1 / self.players**0.6)

    def _sing(self, phrase: list[Event], rng: np.random.Generator) -> np.ndarray:
        """Draws pitch and volume curves for the phrase, then lets the harmonics follow them."""
        origin = phrase[0].start - 0.02
        size = int((phrase[-1].start + phrase[-1].length - origin + self.release + 0.12) * CONTROL_RATE) + 2
        clock = np.arange(size) / CONTROL_RATE + origin
        pitch = self._pitch_curve(phrase, clock, rng)
        volume, onsets = self._volume_curve(phrase, clock)
        shake = self._vibrato_curve(phrase, clock, rng)
        hertz = 440.0 * 2 ** ((pitch - 69) / 12 + shake * self.vibrato_depth / 1200 + _wander(rng, size, 2.5) * self.unsteady / 1200)
        volume = volume * (1 + self.vibrato_swell * shake)

        count = size * CONTROL_STEP
        fine = np.arange(count) / CONTROL_STEP
        grid = np.arange(size)
        cycles = np.cumsum(np.interp(fine, grid, hertz)) / SAMPLE_RATE + rng.random()
        out = np.zeros(count, np.float32)
        for number, level in self.colour(hertz, np.clip(volume, 0, 1)):
            out += np.interp(fine, grid, level * volume).astype(np.float32) * sine(number * cycles)
        if self.breath or self.hiss or self.chiff:
            air = np.interp(fine, grid, volume**0.7 * self.breath + onsets * self.chiff).astype(np.float32)
            out += air * band(noise(rng, count), 0, 110, 2) * 14 * sine(cycles)
            wash = np.interp(fine, grid, volume**0.7 * self.hiss + onsets * self.chiff * 0.35).astype(np.float32)
            out += wash * band(noise(rng, count), 1800, 6200, 1)
        return out

    def _pitch_curve(self, phrase: list[Event], clock: np.ndarray, rng: np.random.Generator) -> np.ndarray:
        curve = np.full(clock.size, phrase[0].pitch, np.float64)
        for before, after in zip(phrase, phrase[1:]):
            room = 0.8 * min(before.length, after.length)
            glide = min(self.glide if before.slur else self.glide * 0.45, room)
            progress = np.clip((clock - (after.start - 0.35 * glide)) / glide, 0, 1)
            curve += (after.pitch - before.pitch) * progress * progress * (3 - 2 * progress)
        since = clock - phrase[0].start
        return curve + self.scoop / 100 * np.exp(-np.maximum(since, 0) / 0.035) * rng.uniform(0.7, 1.2)

    def _vibrato_curve(self, phrase: list[Event], clock: np.ndarray, rng: np.random.Generator) -> np.ndarray:
        depth = np.zeros(clock.size)
        for note in phrase:
            if note.length > self.vibrato_delay * 1.3:
                since = clock - note.start - self.vibrato_delay
                inside = clock < note.start + note.length + 0.05
                depth = np.where(inside & (since > 0), np.maximum(depth, np.clip(since / 0.28, 0, 1)), depth)
        speed = self.vibrato_rate * (1 + 0.05 * _wander(rng, clock.size, 1.5))
        return _smooth(depth, 0.12) * np.sin(2 * np.pi * (np.cumsum(speed) / CONTROL_RATE + rng.random()))

    def _volume_curve(self, phrase: list[Event], clock: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        volume, onsets = np.zeros(clock.size), np.zeros(clock.size)
        for index, note in enumerate(phrase):
            force = note.velocity**LOUDNESS_POWER
            since = clock - note.start
            left = note.start + note.length - clock
            joined = index > 0 and phrase[index - 1].slur
            following = phrase[index + 1] if index + 1 < len(phrase) else None
            connected = following is not None and following.start - (note.start + note.length) < 0.03
            body = 0.88 + 0.12 * np.exp(-np.maximum(since, 0) / 0.12)
            if note.length > 0.7:  # long notes breathe
                body += 0.1 * np.sin(np.pi * np.clip(since / note.length, 0, 1)) ** 2
            rise = np.clip(since / (0.02 if joined else self.attack), 0, 1)
            rise = rise * rise * (3 - 2 * rise)
            if connected:
                floor = 0.9 if note.slur else self.tongue
                drop = np.clip((left + 0.012) / 0.03, 0, 1)
                shape = np.maximum(rise if index == 0 or not joined else np.maximum(rise, 0.9), 0) * (floor + (1 - floor) * drop)
                end = clock < following.start
            else:
                drop = np.clip(1 + left / self.release, 0, 1)
                shape = rise * drop**1.5
                end = np.ones(clock.size, bool)
            mask = (since >= -0.001) & end
            volume = np.where(mask, np.maximum(volume * 0, force * body * shape), volume)
            if not joined:
                onsets += np.where(since >= 0, np.exp(-np.maximum(since, 0) / 0.02), 0) * force
        return _smooth(volume, 0.012), _smooth(onsets, 0.006)


def _phrases(events: list[Event]) -> list[list[Event]]:
    """Splits a melody at its rests. Two notes at the same time go to separate phrases, so a line can also play in thirds."""
    phrases: list[list[Event]] = []
    for event in sorted(events, key=lambda e: (e.start, -e.pitch)):
        for phrase in reversed(phrases[-4:]):
            last = phrase[-1]
            gap = event.start - (last.start + last.length)
            if event.start > last.start + 0.03 and -0.03 < gap < 0.25 and abs(event.pitch - last.pitch) <= 14:
                phrase.append(event)
                break
        else:
            phrases.append([event])
    return phrases
