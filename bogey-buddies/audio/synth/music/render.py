"""Turns a Song into finished stereo sound: performance, instruments, mix, master.

Nobody has to guess fader positions here. Every part says how loud it should be on its own (LUFS), the renderer measures what the
instrument delivers and sets the fader. The finished loop is brought to the same loudness for every track.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from .instruments.base import Canvas, Event, seed_of
from .mixing import compress, equaliser, limit, loudness, room_response, signal_of, spectrum
from .score import Part, Song
from .tone import SAMPLE_RATE, decibels

TARGET_LOUDNESS = -18.0
CEILING = -2.4  # dBTP before encoding, the encoder adds a few tenths
GLUE_THRESHOLD = -21.0
GLUE_RATIO = 1.8
WARMTH = ("high", 7000, -3.0)  # every track: a little less treble, so that the sounds of the game stay on top
MELODIC = ("lead", "counter")


@dataclass
class Recording:
    sound: np.ndarray  # 2 x samples
    faders: dict[str, float]  # dB each part was turned up or down
    glue: float  # strongest gain reduction of the bus compressor in dB
    limited: float  # strongest cut of the limiter in dB
    stems: dict[str, np.ndarray] = field(default_factory=dict)  # only when asked for, already at mix level


def perform(part: Part) -> list[Event]:
    """What a human player makes of the written notes: tiny delays, uneven strength, weight on the beat, phrases that rise and fall."""
    song = part.song
    rng = np.random.default_rng(seed_of(song.name, part.name))
    melodic = part.role in MELODIC
    centre = np.mean([note.pitch for note in part.notes])
    together: dict[int, float] = {}  # notes within a sixteenth of a beat are one stroke and stay together
    events = []
    for note in sorted(part.notes, key=lambda n: (n.start, n.pitch)):
        stroke = round(note.start * 8)
        if stroke not in together:
            together[stroke] = float(np.clip(rng.normal(0, part.timing_ms), -2.2 * part.timing_ms, 2.2 * part.timing_ms))
        start = song.time_of(note.start) + (together[stroke] + part.lag_ms) / 1000
        length = song.time_of(note.end) - song.time_of(note.start)
        weight = 1.0 + rng.normal(0, part.touch)
        if melodic:
            weight *= 1.0 + 0.011 * np.clip(note.pitch - centre, -9, 9)
            inside = note.start % song.bar_beats
            weight *= 1.05 if inside < 1e-6 else 1.0 if inside % 1 < 1e-6 else 0.94
        events.append(Event(start, max(length, 0.03), note.pitch, float(np.clip(note.velocity * weight, 0.05, 1.0)), note.slur))
    return events


def _section_gain(song: Song) -> np.ndarray:
    """Loudness curve of the sections, with short ramps so that nobody hears a step."""
    times, values = [], []
    for index, (bar, change) in enumerate(song.dynamics):
        start = song.time_of(song.beat(bar))
        end = song.time_of(song.beat(song.dynamics[index + 1][0])) if index + 1 < len(song.dynamics) else song.seconds
        times += [start + 0.12, end - 0.12]
        values += [change, change]
    clock = np.arange(song.samples) / SAMPLE_RATE
    return 10 ** (np.interp(clock, times, values, period=song.seconds) / 20)


def render(song: Song, keep_stems: bool = False) -> Recording:
    count = song.samples
    dry = np.zeros((2, count // 2 + 1), np.complex128)
    sent = np.zeros_like(dry)
    faders, raw = {}, {}
    for part in song.parts:
        canvas = Canvas(count)
        part.instrument.play(perform(part), canvas, part.pan, seed_of(song.name, part.name, "sound"))
        values = spectrum(canvas.sound)
        if part.eq:
            values *= equaliser(part.eq, count)
        faders[part.name] = part.level - loudness(values, count)
        values *= decibels(faders[part.name])
        dry += values
        sent += part.room * (0.65 * values + 0.35 * values.mean(axis=0))
        if keep_stems:
            raw[part.name] = signal_of(values, count).astype(np.float32)
    wet = sent * room_response(count)
    mix = signal_of((dry + wet) * equaliser((WARMTH, *song.master), count), count) * _section_gain(song)

    level = decibels(TARGET_LOUDNESS - loudness(spectrum(mix), count))
    mix, glue = compress(mix * level, GLUE_THRESHOLD, GLUE_RATIO)
    limited = 0.0
    for _ in range(2):  # limiting takes a little loudness away, so set the level twice
        mix *= decibels(TARGET_LOUDNESS - loudness(spectrum(mix), count))
        mix, cut = limit(mix, CEILING)
        limited = max(limited, cut)
    if keep_stems:
        raw["room"] = signal_of(wet, count).astype(np.float32)
    return Recording(mix.astype(np.float32), faders, glue, limited, raw)
