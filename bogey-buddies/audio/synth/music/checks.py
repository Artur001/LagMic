"""Checks that stand in for a second pair of ears.

harmony_problems reads the written notes: melody against chords, semitone clashes, bass and melody in parallel octaves.
measure listens to the finished sound: loudness, peaks, loop seam, stereo width, balance of low and high frequencies.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from .mixing import loudness, loudness_curve, spectrum, true_peak
from .notation import Note, note_name
from .score import Part, Song
from .tone import SAMPLE_RATE

# Third-octave levels in dB that a warm acoustic mix has compared to its 500 Hz to 1 kHz range.
BANDS = np.array([50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000])
REFERENCE = np.array([-6, -3, -1, 0, 0.5, 1, 1, 1, 1, 1, 0.5, 0, -0.5, -1, -2, -3.5, -5, -7, -9, -11.5, -14, -17, -21, -26])


def _strong_beat(song: Song, beat: float) -> bool:
    half = song.bar_beats / 2
    return abs(beat % half) < 1e-6 or abs(beat % half - half) < 1e-6


def _resolves(song: Song, note: Note, notes: list[Note]) -> bool:
    """A note outside the chord is fine when it steps into a chord tone right after."""
    after = [n for n in notes if note.end - 0.2 <= n.start <= note.end + 0.3 and n.start > note.start]
    return any(abs(n.pitch - note.pitch) <= 2 and n.pitch in song.chord_at(n.start).chord for n in after)


def melody_problems(song: Song, part: Part) -> list[str]:
    problems = []
    for note in part.notes:
        if not (_strong_beat(song, note.start) or note.length >= 1.0):
            continue
        chord = song.chord_at(note.start).chord
        if note.pitch not in chord and not _resolves(song, note, part.notes):
            problems.append(f"bar {int(note.start // song.bar_beats) + 1} beat {note.start % song.bar_beats + 1:g}: {part.name} {note_name(note.pitch)} against {chord.name}")
    return problems


def clashes(song: Song, shortest: float = 0.45) -> list[str]:
    """Two held notes of different players a semitone (or a semitone and an octave) apart. A chord tone over the bass is not one of them:
    a flat ninth belongs exactly there."""
    held = [(note, part) for part in song.parts if part.role != "drums" for note in part.notes if note.length >= shortest]
    held.sort(key=lambda item: item[0].start)
    found = []
    for index, (first, first_part) in enumerate(held):
        for second, second_part in held[index + 1 :]:
            if second.start >= first.end - shortest:
                break
            together = min(first.end, second.end) - second.start
            if first_part is not second_part and abs(first.pitch - second.pitch) in (1, 13) and together >= shortest:
                chord = song.chord_at(second.start).chord
                if "bass" in (first_part.role, second_part.role) and first.pitch in chord and second.pitch in chord:
                    continue
                found.append(
                    f"bar {int(second.start // song.bar_beats) + 1} beat {second.start % song.bar_beats + 1:g}: {first_part.name} {note_name(first.pitch)} "
                    f"and {second_part.name} {note_name(second.pitch)} for {together:g} beats in {chord.name}"
                )
    return found


def parallel_octaves(song: Song, longest: int = 3) -> list[str]:
    """Bass and melody moving together in octaves for more than `longest` steps make the music thin."""
    basses = [part for part in song.parts if part.role == "bass"]
    found = []
    for lead in (part for part in song.parts if part.role == "lead"):
        run, previous = 0, None
        for note in sorted(lead.notes, key=lambda n: n.start):
            below = next((n for part in basses for n in part.notes if n.start - 1e-6 <= note.start < n.end), None)
            pair = (note.pitch, below.pitch) if below else None
            moving = pair and previous and (pair[0] - pair[1]) % 12 == 0 and (previous[0] - previous[1]) % 12 == 0 and pair[1] != previous[1]
            run = run + 1 if moving else 0
            if run > longest:
                found.append(f"bar {int(note.start // song.bar_beats) + 1}: {lead.name} and bass move in octaves for {run} steps")
            previous = pair
    return found


def harmony_problems(song: Song) -> list[str]:
    problems = [line for part in song.parts if part.role in ("lead", "counter") for line in melody_problems(song, part)]
    return problems + clashes(song) + parallel_octaves(song)


@dataclass
class Measurement:
    loudness: float  # LUFS, whole loop
    quietest: float  # LUFS, softest three seconds
    loudest: float
    peak: float  # dBTP
    correlation: float  # left against right: 1 = mono, 0 = unrelated
    seam: float  # jump from the last to the first sample, compared to the usual step between samples (99.9 % of them)
    balance: np.ndarray  # dB per third octave above or below REFERENCE


def third_octaves(sound: np.ndarray) -> np.ndarray:
    power = np.sum(np.abs(spectrum(sound)) ** 2, axis=0)
    hertz = np.arange(power.size) * SAMPLE_RATE / sound.shape[1]
    levels = [10 * np.log10(power[(hertz >= centre * 2 ** (-1 / 6)) & (hertz < centre * 2 ** (1 / 6))].sum() + 1e-9) for centre in BANDS]
    return np.array(levels) - np.mean([level for level, centre in zip(levels, BANDS) if 500 <= centre <= 1000])


def measure(sound: np.ndarray) -> Measurement:
    count = sound.shape[1]
    values = spectrum(sound)
    curve = loudness_curve(values, count, window=3.0, hop=0.5)
    mono = sound.mean(axis=0)
    steps = np.abs(np.diff(mono))
    left, right = sound[0] - sound[0].mean(), sound[1] - sound[1].mean()
    return Measurement(
        loudness=loudness(values, count),
        quietest=float(curve.min()),
        loudest=float(curve.max()),
        peak=float(20 * np.log10(true_peak(sound).max())),
        correlation=float(np.sum(left * right) / np.sqrt(np.sum(left**2) * np.sum(right**2))),
        seam=float(abs(mono[0] - mono[-1]) / np.quantile(steps, 0.999)),
        balance=third_octaves(sound) - REFERENCE,
    )


def lead_clearance(song: Song, stems: dict[str, np.ndarray]) -> tuple[float, float]:
    """How far the melody stands out: level of each lead note against everybody else in the range from half an octave below it to one
    octave above. Notes that are written softly are left out. Returns the median and the weakest tenth in dB."""
    total = sum(stems.values())
    results = []
    for part in (p for p in song.parts if p.role == "lead"):
        for note in part.notes:
            start, end = song.time_of(note.start), song.time_of(note.end)
            if end - start < 0.12 or note.velocity < 0.5:
                continue
            window = (np.arange(int(start * SAMPLE_RATE), int(end * SAMPLE_RATE))) % song.samples
            shape = np.hanning(window.size)
            hertz = np.fft.rfftfreq(window.size, 1 / SAMPLE_RATE)
            pitch = 440 * 2 ** ((note.pitch - 69) / 12)
            near = (hertz > pitch * 0.72) & (hertz < pitch * 2.1)
            own = np.abs(np.fft.rfft(stems[part.name][:, window].sum(axis=0) * shape))[near]
            rest = np.abs(np.fft.rfft((total - stems[part.name])[:, window].sum(axis=0) * shape))[near]
            results.append(10 * np.log10(np.sum(own**2) / (np.sum(rest**2) + 1e-12)))
    return (float(np.median(results)), float(np.quantile(results, 0.1))) if results else (0.0, 0.0)
