"""Chords: reading chord names, spreading them over an instrument, and moving smoothly from one to the next.

Voicings are found by search instead of being typed in: every playable spread of a chord gets a cost (gaps, mud,
missing colour notes) and moving between two spreads costs the distance all voices travel. The cheapest path through the
whole progression is what a careful player would do.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from functools import lru_cache
from itertools import combinations, product

from .notation import ACCIDENTALS, PITCH_CLASSES

# Semitones above the root, most important notes first, so that a small voicing keeps the notes that name the chord.
QUALITIES: dict[str, tuple[int, ...]] = {
    "": (4, 0, 7),
    "m": (3, 0, 7),
    "5": (0, 7),
    "6": (4, 9, 0, 7),
    "m6": (3, 9, 0, 7),
    "69": (4, 9, 2, 7, 0),
    "7": (4, 10, 0, 7),
    "m7": (3, 10, 0, 7),
    "maj7": (4, 11, 7, 0),
    "mmaj7": (3, 11, 7, 0),
    "9": (4, 10, 2, 7, 0),
    "m9": (3, 10, 2, 7, 0),
    "maj9": (4, 11, 2, 7, 0),
    "m11": (3, 10, 5, 7, 0),
    "13": (4, 10, 9, 2, 0, 7),
    "add9": (4, 2, 7, 0),
    "madd9": (3, 2, 7, 0),
    "7b9": (4, 10, 1, 7, 0),
    "7b13": (4, 10, 8, 0),
    "7#5": (4, 10, 8, 0),
    "7b5": (4, 10, 6, 0),
    "7#11": (4, 10, 6, 7, 0),
    "maj7#11": (4, 11, 6, 7, 0),
    "sus4": (5, 7, 0),
    "sus2": (2, 7, 0),
    "7sus4": (5, 10, 7, 0),
    "9sus4": (5, 10, 2, 7, 0),
    "dim": (3, 6, 0),
    "dim7": (3, 6, 9, 0),
    "m7b5": (3, 10, 6, 0),
    "aug": (4, 8, 0),
}

_CHORD = re.compile(r"^([A-G])([#b]?)([^/]*)(?:/([A-G])([#b]?))?$")


@dataclass(frozen=True)
class Chord:
    name: str
    root: int
    bass: int
    tones: tuple[int, ...]  # pitch classes, most important first

    def __contains__(self, pitch: float) -> bool:
        return round(pitch) % 12 in self.tones or round(pitch) % 12 == self.bass


@dataclass(frozen=True)
class Span:
    """A chord and the beats it lasts."""

    start: float
    length: float
    chord: Chord

    @property
    def end(self) -> float:
        return self.start + self.length


@lru_cache(maxsize=None)
def parse_chord(name: str) -> Chord:
    match = _CHORD.match(name)
    if not match or match[3] not in QUALITIES:
        raise ValueError(f"unknown chord '{name}'")
    root = (PITCH_CLASSES[match[1].lower()] + ACCIDENTALS[match[2]]) % 12
    bass = (PITCH_CLASSES[match[4].lower()] + ACCIDENTALS[match[5]]) % 12 if match[4] else root
    return Chord(name, root, bass, tuple((root + step) % 12 for step in QUALITIES[match[3]]))


def parse_progression(text: str, bar_beats: float) -> tuple[list[Span], float]:
    spans: list[Span] = []
    position = 0.0
    previous: list[tuple[str, float]] = []
    for bar in text.strip().strip("|").split("|"):
        entries = [entry.split("*") for entry in bar.split()]
        weighted = [(entry[0], float(entry[1]) if len(entry) > 1 else 1.0) for entry in entries]
        if weighted == [("%", 1.0)]:
            weighted = previous
        previous = weighted
        total = sum(weight for _, weight in weighted)
        for name, weight in weighted:
            length = bar_beats * weight / total
            spans.append(Span(position, length, parse_chord(name)))
            position += length
    return spans, position


Rated = tuple[tuple[int, ...], float]  # the pitches of a voicing and what is wrong with it


def _spread_cost(pitches: tuple[int, ...], chord: Chord, low: int, high: int) -> float:
    cost = 0.0
    present = {pitch % 12 for pitch in pitches}
    for importance, tone in enumerate(chord.tones):
        if tone not in present:
            cost += 6.0 / (importance + 1) if importance > 1 else 14.0
    cost += 3.0 * (len(pitches) - len(present))
    for lower, upper in zip(pitches, pitches[1:]):
        gap = upper - lower
        if gap == 1:
            cost += 5.0
        if gap > 7:
            cost += 0.8 * (gap - 7)
        if lower < 52 and gap < 5:
            cost += 0.7 * (52 - lower) / 4 * (5 - gap)
    if pitches[-1] - pitches[-2] == 1:
        cost += 8.0
    if (pitches[-1] - pitches[0]) % 12 == 1 or any((b - a) == 13 for a, b in combinations(pitches, 2)):
        cost += 10.0
    middle = (low + high) / 2
    return cost + 0.12 * abs(sum(pitches) / len(pitches) - middle)


def _travel(before: tuple[int, ...], after: tuple[int, ...]) -> float:
    steps = [abs(a - b) for a, b in zip(before, after)]
    return 0.55 * sum(steps) + 0.9 * max(steps) + (1.5 if len(set(before) & set(after)) == 0 else 0.0)


@lru_cache(maxsize=None)
def _spreads(chord: Chord, low: int, high: int, voices: int) -> tuple[Rated, ...]:
    usable = [pitch for pitch in range(low, high + 1) if pitch % 12 in chord.tones]
    rated = []
    for pitches in combinations(usable, voices):
        if all(b - a <= 12 for a, b in zip(pitches, pitches[1:])):
            rated.append((pitches, _spread_cost(pitches, chord, low, high)))
    if not rated:
        raise ValueError(f"{chord.name} does not fit between {low} and {high} with {voices} voices")
    rated.sort(key=lambda item: item[1])
    return tuple(rated[:150])


def _cheapest_path(options: list[list[Rated]]) -> list[tuple[int, ...]]:
    """Shortest path through the options of each chord. The last chord also has to lead back to the first (the tune loops)."""
    best_total, best_path = float("inf"), []
    for first, first_cost in options[0][:6]:
        costs = {first: (first_cost, [first])}
        for choices in options[1:]:
            costs = {
                pitches: min(
                    ((total + _travel(before, pitches) + own, path + [pitches]) for before, (total, path) in costs.items()),
                    key=lambda item: item[0],
                )
                for pitches, own in choices
            }
        for last, (total, path) in costs.items():
            closed = total + _travel(last, first)
            if closed < best_total:
                best_total, best_path = closed, path
    return best_path


@dataclass(frozen=True)
class Neighbour:
    """A note somebody else holds while a chord sounds."""

    pitch: float
    leads: bool  # part of the melody, chords should stay below it
    beats: float  # how long the two sound together


def _friction(pitches: tuple[int, ...], company: list[Neighbour]) -> float:
    """Trouble with the other players: semitone rubs, and chords that climb over the melody. A long rub costs more than leaving out the
    seventh of the chord, so a major seventh makes room when the tune rests on the root."""
    cost = 0.0
    for other in company:
        weight = min(1.0, 0.35 + 0.65 * other.beats)
        for pitch in pitches:
            if abs(pitch - other.pitch) in (1, 13):
                cost += 22.0 * weight
            if other.leads and pitch > other.pitch - 2:
                cost += 1.2
    return cost


def voice_lead(spans: list[Span], low: int, high: int, voices: int = 4, company: list[list[Neighbour]] | None = None) -> list[tuple[int, ...]]:
    """One set of pitches per span, low to high. company lists what the other players hold during every span."""
    options = []
    for index, span in enumerate(spans):
        others = company[index] if company else []
        rated = [(pitches, cost + _friction(pitches, others)) for pitches, cost in _spreads(span.chord, low, high, voices)]
        options.append(sorted(rated, key=lambda item: item[1])[:22])
    return _cheapest_path(options)


UKULELE_STRINGS = (67, 60, 64, 69)
GUITAR_STRINGS = (50, 55, 59, 64)  # the four upper strings; the bass player has the rest


@lru_cache(maxsize=None)
def _fingerings(chord: Chord, strings: tuple[int, ...], capo: int) -> tuple[Rated, ...]:
    rated = []
    for frets in product(range(0, 8), repeat=len(strings)):
        pitches = tuple(string + capo + fret for string, fret in zip(strings, frets))
        classes = {pitch % 12 for pitch in pitches}
        if not classes <= set(chord.tones):
            continue
        pressed = [fret for fret in frets if fret > 0]
        reach = max(pressed) - min(pressed) if pressed else 0
        if reach > 3:
            continue
        missing = sum(5.0 / (rank + 1) for rank, tone in enumerate(chord.tones) if tone not in classes)
        rated.append((pitches, 2.2 * missing + 0.35 * sum(pressed) + 0.8 * reach))
    if not rated:
        raise ValueError(f"no fingering for {chord.name}")
    rated.sort(key=lambda item: item[1])
    return tuple(rated[:20])


def fingerings(spans: list[Span], strings: tuple[int, ...] = UKULELE_STRINGS, capo: int = 0) -> list[tuple[int, ...]]:
    """Real chord shapes on a fretted instrument: one pitch per string, in string order."""
    return _cheapest_path([list(_fingerings(span.chord, strings, capo)) for span in spans])
