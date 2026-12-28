"""Accompaniment: turns the chords of a song into strums, broken chords, bass lines and pads.

Tracks write melodies out note by note. The players behind the melody get a rhythm and look up the chords themselves.
"""

from __future__ import annotations

from .harmony import UKULELE_STRINGS, Neighbour, Span, fingerings, voice_lead
from .notation import Note
from .score import Part

MAJOR = (0, 2, 4, 5, 7, 9, 11)


def _at(spans: list[Span], voicings: list[tuple[int, ...]], beat: float) -> tuple[Span, tuple[int, ...]]:
    for span, pitches in zip(spans, voicings):
        if span.start - 1e-6 <= beat < span.end - 1e-6:
            return span, pitches
    raise ValueError(f"no chord at beat {beat}")


def _company(spans: list[Span], others: tuple[Part, ...]) -> list[list[Neighbour]]:
    """What the other players hold during each chord, so that a voicing can keep out of their way."""
    company = []
    for span in spans:
        sounding: dict[tuple[float, bool], float] = {}
        for part in others:
            for note in part.notes:
                together = min(note.end, span.end) - max(note.start, span.start)
                if together >= 0.2:
                    key = (note.pitch, part.role in ("lead", "counter"))
                    sounding[key] = sounding.get(key, 0.0) + together
        company.append([Neighbour(pitch, leads, beats) for (pitch, leads), beats in sorted(sounding.items())])
    return company


def _pattern_steps(pattern: str) -> str:
    return "".join(char for char in pattern if char not in " |")


def strum(part: Part, bar: int, bars: int, pattern: str, strings: tuple[int, ...] = UKULELE_STRINGS, capo: int = 0, step: float = 0.25, velocity: float = 1.0) -> None:
    """One bar (or more) of strokes: D/d = strong/soft down, U/u = strong/soft up, x = muted chuck, . = the hand only moves."""
    song = part.song
    spans = song.spans(bar, bars)
    shapes = fingerings(spans, strings, capo)
    steps = _pattern_steps(pattern)
    gap = {"D": 0.0085, "d": 0.011, "U": 0.008, "u": 0.01, "x": 0.005}
    force = {"D": 0.82, "d": 0.6, "U": 0.62, "u": 0.46, "x": 0.4}
    total = round(bars * song.bar_beats / step)
    strokes = [index for index in range(total) if steps[index % len(steps)] != "."]
    for stroke, index in enumerate(strokes):
        char = steps[index % len(steps)]
        beat = song.beat(bar) + index * step
        following = strokes[stroke + 1] if stroke + 1 < len(strokes) else total
        _, pitches = _at(spans, shapes, beat)
        order = pitches if char in "Ddx" else pitches[::-1][:3]
        for number, pitch in enumerate(order):
            delay = number * gap[char] * song.bpm / 60
            length = 0.06 if char == "x" else max(0.1, (following - index) * step - delay)
            part.add([Note(beat + delay, length, pitch, velocity * force[char] * (1 - 0.05 * number))])


def chords(
    part: Part, bar: int, bars: int, pattern: str, low: int, high: int, voices: int = 4, step: float = 0.5, length: float | None = None,
    velocity: float = 1.0, avoid: tuple[Part, ...] = (),
) -> None:
    """Block chords on a rhythm. length = beats each chord is held, None = until the next one. avoid = players to listen to."""
    song = part.song
    spans = song.spans(bar, bars)
    voicings = voice_lead(spans, low, high, voices, _company(spans, avoid))
    steps = _pattern_steps(pattern)
    total = round(bars * song.bar_beats / step)
    hits = [index for index in range(total) if steps[index % len(steps)] != "."]
    for turn, index in enumerate(hits):
        beat = song.beat(bar) + index * step
        span, pitches = _at(spans, voicings, beat)
        following = hits[turn + 1] if turn + 1 < len(hits) else total
        held = min((following - index) * step, span.end - beat) if length is None else length
        strength = velocity * int(steps[index % len(steps)]) / 9
        part.add(Note(beat, held, pitch, strength * (1.06 if pitch == pitches[-1] else 1.0)) for pitch in pitches)


def broken(
    part: Part, bar: int, bars: int, order: str, low: int, high: int, voices: int = 4, step: float = 0.5, length: float = 1.0,
    velocity: float = 0.6, avoid: tuple[Part, ...] = (),
) -> None:
    """Broken chords: each digit picks a voice of the chord (0 = lowest), . is a rest. An accent falls on every beat."""
    song = part.song
    spans = song.spans(bar, bars)
    voicings = voice_lead(spans, low, high, voices, _company(spans, avoid))
    steps = _pattern_steps(order)
    for index in range(round(bars * song.bar_beats / step)):
        char = steps[index % len(steps)]
        if char != ".":
            beat = song.beat(bar) + index * step
            span, pitches = _at(spans, voicings, beat)
            weight = 1.0 if abs(beat % 1) < 1e-6 else 0.84
            held = min(length, max(step, span.end - beat))  # the hand leaves the strings when the chord changes
            part.add([Note(beat, held, pitches[int(char) % voices], velocity * weight)])


def pad(part: Part, bar: int, bars: int, low: int, high: int, voices: int = 4, velocity: float = 0.6, avoid: tuple[Part, ...] = ()) -> None:
    """Held chords. A voice that stays on its note is not played again, it simply goes on."""
    spans = part.song.spans(bar, bars)
    voicings = voice_lead(spans, low, high, voices, _company(spans, avoid))
    held: dict[int, tuple[float, float]] = {}
    for span, pitches in zip(spans, voicings):
        for pitch in [p for p in held if p not in pitches]:
            start, end = held.pop(pitch)
            part.add([Note(start, end - start, pitch, velocity)])
        for pitch in pitches:
            held[pitch] = (held[pitch][0] if pitch in held else span.start, span.end)
    part.add(Note(start, end - start, pitch, velocity) for pitch, (start, end) in held.items())


def _nearest(pitch_class: int, around: float, low: int, high: int) -> int:
    options = [pitch for pitch in range(low, high + 1) if pitch % 12 == pitch_class]
    return min(options, key=lambda pitch: abs(pitch - around))


def _approach(hand: int, target: int, span: Span, key: int) -> int:
    """The last note before a new chord: a step away from its bass note. Best is a note of the old chord, then one of the key that does not
    rub against the old chord, then any semitone. If the bass note stays the same there is nothing to lead to, so a chord tone fills in."""
    chord = span.chord
    if target % 12 == chord.bass:
        return _nearest(chord.tones[-1] if chord.tones[-1] != chord.bass else chord.tones[0], hand, target - 12, target + 12)

    def cost(pitch: int) -> float:
        rubs = any((pitch + side) % 12 in chord.tones for side in (-1, 1))
        taste = 0.0 if pitch in chord else (1.5 if (pitch - key) % 12 in MAJOR else 3.0) + (2.0 if rubs else 0.0)
        return taste + 0.15 * abs(pitch - hand) + 0.3 * (abs(pitch - target) == 2)

    return min((target - 2, target - 1, target + 1, target + 2), key=cost)


def bass(part: Part, bar: int, bars: int, pattern: str, key: int, low: int = 28, high: int = 48, velocity: float = 0.72) -> None:
    """A bass line from a rhythm like "R:1.5 5:.5 R:1 a:1". R = bass note of the chord, 3 and 5 = chord tones near the hand, 8 = octave,
    a = a step that leads into the next chord, r = rest. key is the pitch class of the major scale the steps are taken from.
    A new chord always starts on its bass note, whatever the pattern says."""
    song = part.song
    spans = song.spans(bar, bars)
    after = song.chord_at(song.beat(bar + bars))
    tokens = [(token.split(":")[0], float(token.split(":")[1])) for token in pattern.split()]
    beat, end, turn = song.beat(bar), song.beat(bar + bars), 0
    hand = part.notes[-1].pitch if part.notes else (low + high) / 2 - 3
    sounded: Span | None = None
    while beat < end - 1e-6:
        name, length = tokens[turn % len(tokens)]
        span = next(s for s in spans if s.start - 1e-6 <= beat < s.end - 1e-6)
        following = next((s for s in spans if s.start > beat + 1e-6), after)
        chord = span.chord
        root = _nearest(chord.bass, hand if name != "8" else hand + 7, low, high)
        if name != "r":
            if span is not sounded or name == "R":
                pitch = root
            elif name == "8":
                pitch = root if root != hand else (root + 12 if root + 12 <= high else root - 12)
            elif name == "a":
                pitch = _approach(int(hand), _nearest(following.chord.bass, hand, low, high), span, key)
            else:
                degree = {"3": (3, 4, 5), "5": (7, 6, 8)}[name]
                tone = next(((chord.root + step) % 12 for step in degree if (chord.root + step) % 12 in chord.tones), chord.root)
                pitch = _nearest(tone, hand, low, high)
            part.add([Note(beat, length * 0.96, pitch, velocity * (1.0 if name == "R" or span is not sounded else 0.86))])
            sounded, hand = span, pitch
        beat += length
        turn += 1
