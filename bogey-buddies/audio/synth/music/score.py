"""A song: its tempo, its chords and its parts. Tracks fill it with notes, render.py turns it into sound.

Bars are counted from 1, like on paper. Times in notes are beats from the start of the song.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Callable, Iterable

from .harmony import Span, parse_progression
from .notation import Note, parse_melody, parse_rhythm

SAMPLE_RATE = 48000


@dataclass
class Part:
    """One player: an instrument, its place in the mix and everything it plays.

    level is the loudness of the part on its own in LUFS (the renderer measures and sets it), pan goes from -1 to 1, room is
    the share that goes to the shared reverb, role tells the checks what to look for (lead, counter, chords, bass, pad, drums).
    """

    name: str
    instrument: Any
    role: str
    level: float
    pan: float
    room: float
    eq: tuple[tuple, ...]
    timing_ms: float
    lag_ms: float
    touch: float
    song: "Song"
    notes: list[Note] = field(default_factory=list)

    def add(self, notes: Iterable[Note]) -> "Part":
        self.notes.extend(notes)
        return self

    def line(self, bar: int, text: str, velocity: float = 0.7, transpose: int = 0, unit: float = 1.0) -> "Part":
        """Writes out music from the given bar on."""
        notes, _ = parse_melody(text, self.song.bar_beats, velocity, unit)
        offset = self.song.beat(bar)
        return self.add(Note(n.start + offset, n.length, n.pitch + transpose, n.velocity, n.slur) for n in notes)

    def hits(self, bar: int, pattern: str, bars: int | None = None, step: float = 0.25, velocity: float = 1.0) -> "Part":
        """Repeats a rhythm until `bars` bars are full. Used for drums, where pitch means nothing."""
        strokes, length = parse_rhythm(pattern, step)
        total = length if bars is None else bars * self.song.bar_beats
        if total % length > 1e-6:
            raise ValueError(f"{self.name}: a rhythm of {length} beats does not fill {bars} bars")
        for turn in range(round(total / length)):
            offset = self.song.beat(bar) + turn * length
            self.add(Note(offset + position, step, 60, strength * velocity) for position, strength in strokes)
        return self


class Song:
    def __init__(self, name: str, bpm: float, bars: int, bar_beats: float = 4, swing: float = 0.5, swing_unit: float = 1.0):
        """swing is the share of a beat (swing_unit) the first of two notes gets: 0.5 is straight, 0.66 is full swing."""
        self.name = name
        self.bpm = bpm
        self.bars = bars
        self.bar_beats = bar_beats
        self.swing = swing
        self.swing_unit = swing_unit
        self.parts: list[Part] = []
        self.chords: list[Span] = []
        self.dynamics: list[tuple[int, float]] = [(1, 0.0)]
        self.master: tuple[tuple, ...] = ()
        samples = self.beats * 60 / bpm * SAMPLE_RATE
        self.samples = round(samples)
        if abs(samples - self.samples) > 1e-6:
            raise ValueError(f"{name}: {bars} bars at {bpm} bpm are {samples} samples, choose a tempo that gives a whole number")

    @property
    def beats(self) -> float:
        return self.bars * self.bar_beats

    @property
    def seconds(self) -> float:
        return self.samples / SAMPLE_RATE

    def beat(self, bar: int) -> float:
        return (bar - 1) * self.bar_beats

    def time_of(self, beat: float) -> float:
        """Seconds from the start, with swing."""
        whole, inside = divmod(beat / self.swing_unit, 1.0)
        if inside <= 0.5:
            inside *= 2 * self.swing
        else:
            inside = self.swing + (inside - 0.5) * 2 * (1 - self.swing)
        return (whole + inside) * self.swing_unit * 60 / self.bpm

    def harmony(self, bar: int, text: str) -> None:
        spans, _ = parse_progression(text, self.bar_beats)
        offset = self.beat(bar)
        self.chords.extend(Span(span.start + offset, span.length, span.chord) for span in spans)
        self.chords.sort(key=lambda span: span.start)

    def spans(self, first_bar: int, bars: int) -> list[Span]:
        """The chords of these bars."""
        start, end = self.beat(first_bar), self.beat(first_bar + bars)
        return [span for span in self.chords if start - 1e-6 <= span.start < end - 1e-6]

    def chord_at(self, beat: float) -> Span:
        beat = beat % self.beats
        return next(span for span in self.chords if span.start - 1e-6 <= beat < span.end - 1e-6)

    def loudness_shape(self, *steps: tuple[int, float]) -> None:
        """Section dynamics for the whole band: (bar, change in dB)."""
        self.dynamics = sorted(steps)

    def part(
        self,
        name: str,
        instrument: Callable | Any,
        role: str,
        level: float,
        pan: float = 0.0,
        room: float = 0.2,
        eq: tuple[tuple, ...] = (),
        timing_ms: float = 6.0,
        lag_ms: float = 0.0,
        touch: float = 0.06,
    ) -> Part:
        """timing_ms and touch are how much a human player wavers in time and strength, lag_ms plays behind the beat."""
        part = Part(name, instrument, role, level, pan, room, eq, timing_ms, lag_ms, touch, self)
        self.parts.append(part)
        return part
