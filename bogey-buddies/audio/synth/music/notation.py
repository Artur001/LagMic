"""The short text notation that all tracks are written in.

Melody:   "g4:.5 a4 b4 c5:1.5~ d5:.5 | r:1 g4+b4+d5:3>"
  name + octave, then an optional length in beats, then marks. Octave and length stay the same until they change.
  r = rest, + stacks notes. Marks: ' = short (staccato), > = accent, ? = very soft, ~ = slur into the next note.
  | must fall exactly on a bar line, so a wrong length is reported instead of shifting the whole tune.
Chords:   "Cmaj7 | Am7 D7 | % | G*3 D/F#"
  a bar is shared evenly by its chords, *3 gives one of them more room, % repeats the bar before.
Rhythm:   "9..5 ..7. 9.5. ..7."
  one character per step, 1 to 9 = how hard, . = nothing. Spaces and | are only there to be readable.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, replace
from fractions import Fraction

PITCH_CLASSES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
ACCIDENTALS = {"": 0, "#": 1, "b": -1}
NOTE_NAMES = ("C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B")

STACCATO_SHARE = 0.45
ACCENT_GAIN = 1.25
GHOST_GAIN = 0.55

_TOKEN = re.compile(r"^(?P<pitches>r|[a-g][#b]?\d?(?:\+[a-g][#b]?\d?)*)(?::(?P<length>[\d./]+))?(?P<marks>['>?~]*)$")
_PITCH = re.compile(r"([a-g])([#b]?)(\d?)")


@dataclass(frozen=True)
class Note:
    """One played note. Times are in beats, pitch is a MIDI number (60 = middle C), velocity is 0 to 1."""

    start: float
    length: float
    pitch: float
    velocity: float
    slur: bool = False

    @property
    def end(self) -> float:
        return self.start + self.length

    def moved(self, beats: float) -> "Note":
        return replace(self, start=self.start + beats)


def note_name(pitch: float) -> str:
    whole = round(pitch)
    return f"{NOTE_NAMES[whole % 12]}{whole // 12 - 1}"


def parse_melody(text: str, bar_beats: float, velocity: float = 0.7, unit: float = 1.0) -> tuple[list[Note], float]:
    """Returns the notes and the total length in beats. `unit` is how many beats a written length of 1 lasts."""
    notes: list[Note] = []
    position = Fraction(0)
    bar = Fraction(bar_beats).limit_denominator(1000)
    scale = Fraction(unit).limit_denominator(1000)
    octave, length = 4, Fraction(1)
    for token in text.split():
        if token == "|":
            if position % bar != 0:
                raise ValueError(f"bar {position // bar + 1} is {float(position % bar)} beats long: {text.strip()[:70]}")
            continue
        match = _TOKEN.match(token)
        if not match:
            raise ValueError(f"cannot read note '{token}' in: {text.strip()[:70]}")
        if match["length"]:
            length = Fraction(match["length"]) * scale
        if match["pitches"] != "r":
            marks = match["marks"]
            strength = velocity * (ACCENT_GAIN if ">" in marks else 1) * (GHOST_GAIN if "?" in marks else 1)
            sounding = length * Fraction(STACCATO_SHARE) if "'" in marks else length
            for name, accidental, digit in _PITCH.findall(match["pitches"]):
                octave = int(digit) if digit else octave
                pitch = 12 * (octave + 1) + PITCH_CLASSES[name] + ACCIDENTALS[accidental]
                notes.append(Note(float(position), float(sounding), pitch, min(strength, 1.0), "~" in marks))
        position += length
    if position % bar != 0:
        raise ValueError(f"the last bar is {float(position % bar)} beats long: {text.strip()[:70]}")
    return notes, float(position)


def parse_rhythm(pattern: str, step: float) -> tuple[list[tuple[float, float]], float]:
    """Returns (position in beats, strength 0 to 1) for each hit, and the total length in beats."""
    steps = re.sub(r"[\s|]", "", pattern)
    unknown = set(steps) - set("123456789.")
    if unknown:
        raise ValueError(f"unknown rhythm characters {sorted(unknown)} in: {pattern}")
    hits = [(index * step, int(char) / 9) for index, char in enumerate(steps) if char != "."]
    return hits, len(steps) * step
