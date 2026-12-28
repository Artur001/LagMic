"""
What you hear after a hole. All six are built from the game's signature, the five notes C E D G E in a skipping rhythm
that also run through the music (see music/README.md). The better the score, the more of the toy band joins in. Over
par the leap to G goes down instead of up, like a shrug, and a failed hole plays the notes backwards.
"""

import numpy as np

from ..dsp import count, curve, eq, fade, layer, place, room, times, unit
from ..registry import shot
from .ball import TIN, impact, thump
from .crowd import clap
from .gadgets import spring
from .instruments import glockenspiel, kalimba, marimba, note, shimmer, strum, toy_piano, toy_trumpet, whistle

MOTIF = ("C5", "E5", "D5", "G5", "E5")
SKIP = (0, 0.75, 1, 1.75, 2)  # when the notes start, in beats
ACCENTS = (-1, -4, -2, -1, 0)  # how loud they are, in dB


def phrase(play, names, beat, starts=SKIP, accents=ACCENTS, hold=0.4):
    """Plays a tune. play(frequency, seconds) makes one note, beat is in seconds, hold is the length of the last note."""
    ends = [start * beat for start in starts[1:]] + [starts[-1] * beat + hold]
    return layer(*[(play(note(name), end - start * beat), start * beat, db) for name, start, end, db in zip(names, starts, ends, accents)])


def octaves(names, by):
    return tuple(name[:-1] + str(int(name[-1]) + by) for name in names)


def horn(generator, hard):
    """A tin trumpet player for phrase(): long notes swell away at the end, short ones are just a dab."""

    def play(frequency, seconds):
        n = count(seconds)
        return toy_trumpet(generator, frequency, seconds, hard) * curve(n, (0, 1), (0.6 * seconds, 0.9), (seconds, 0.25))

    return play


def claps(generator, moments):
    return unit(layer(*[(clap(generator, 1150 * generator.uniform(0.9, 1.1), 0.8, 0.035), at, 0) for at in moments]))


def drum_roll(generator, seconds):
    """Two sticks on a tin drum, getting louder."""
    out = np.zeros(count(seconds + 0.2))
    for k, at in enumerate(np.arange(0, seconds, 0.043)):
        hit = impact(generator, TIN.pitched(0.75), 0.4, 0.12, ball_db=-30, tick_db=-6)
        place(out, hit, at + abs(generator.normal(0, 0.002)), -16 * (1 - at / seconds) - 2 * (k % 2))
    return unit(eq(out, "low", 6500))


@shot("hole_ace", loudness=-14, attack=(0, 2000), centroid=(500, 2400), length=(2.2, 3.4))
def hole_ace(generator, take):
    beat = 0.23
    start = 0.3
    again = start + 3 * beat
    end = again + 2 * beat
    return room(
        layer(
            (drum_roll(generator, start), 0, -9),
            (phrase(horn(generator, 0.6), MOTIF, beat, hold=0.2), start, -2),
            (phrase(lambda f, _: glockenspiel(generator, f, 0.9), octaves(MOTIF, 2), beat), start, -12),
            (phrase(horn(generator, 0.75), octaves(MOTIF, 1)[:4] + ("G6",), beat, hold=0.8), again, 0),
            (phrase(horn(generator, 0.5), ("A5", "C6", "B5", "D6", "E6"), beat, hold=0.8), again, -7),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.7), start, -6),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.5), start + 2 * beat, -8),
            (strum(generator, ["C4", "A4", "C5", "F5"], 0.5), again, -6),
            (strum(generator, ["B3", "G4", "D5", "F5"], 0.5), again + beat, -6),
            (strum(generator, ["C4", "G4", "E5", "C6"], 1.3, 0.022, 0.8), end, -3),
            (shimmer(generator, ["C6", "E6", "G6", "C7", "E7", "G7", "C8"], 1.1, 0.06, 1.0), end + 0.05, -9),
            (claps(generator, (start + 2 * beat, again + beat, end, end + 1.5 * beat, end + 2 * beat)), 0, -8),
            (thump(generator, 1.2, 4), start, -7),
            (thump(generator, 1.2, 4), again, -8),
            (thump(generator, 1.4, 5), end, -4),
        ),
        -17,
        0.45,
        2.0,
    )


@shot("hole_eagle", loudness=-15, attack=(0, 1500), centroid=(500, 2400), length=(1.3, 2.4))
def hole_eagle(generator, take):
    beat = 0.23
    end = 3 * beat
    tune, starts, accents = (*MOTIF, "G5", "C6"), (*SKIP, 2.75, 3), (*ACCENTS, -3, 0)
    return room(
        layer(
            (phrase(horn(generator, 0.55), tune, beat, starts, accents, 0.6), 0, 0),
            (phrase(lambda f, _: glockenspiel(generator, f, 0.9), octaves(tune, 1), beat, starts, accents), 0, -11),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.6), 0, -6),
            (strum(generator, ["B3", "G4", "D5", "F5"], 0.5), 2 * beat, -7),
            (strum(generator, ["C4", "G4", "E5", "C6"], 1.1, 0.02, 0.7), end, -3),
            (shimmer(generator, ["E6", "G6", "C7"], 0.9, 0.06, 1.5), end + 0.06, -12),
            (claps(generator, (2 * beat, end)), 0, -9),
            (thump(generator, 1.2, 4), 0, -8),
            (thump(generator, 1.2, 4), end, -6),
        ),
        -18,
        0.35,
        1.5,
    )


@shot("hole_birdie", loudness=-16, attack=(0, 1000), centroid=(500, 2400), length=(1.0, 2.0))
def hole_birdie(generator, take):
    beat = 0.25
    end = 2 * beat
    return room(
        layer(
            (phrase(lambda f, _: kalimba(generator, f, 0.7, 0.8), MOTIF, beat), 0, 0),
            (phrase(lambda f, _: toy_piano(generator, f, 0.6, 0.5), MOTIF, beat), 0, -7),
            (phrase(lambda f, _: glockenspiel(generator, f, 0.9), octaves(MOTIF, 1), beat), 0, -11),
            (kalimba(generator, note("C6"), 0.9, 0.8), end, -4),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.5), 0, -9),
            (strum(generator, ["C4", "G4", "C5", "G5"], 1.0, 0.02, 0.7), end, -5),
            (claps(generator, (end,)), 0, -12),
            (marimba(generator, note("C4"), 0.5), 0, -8),
            (marimba(generator, note("C4"), 0.7), end, -6),
        ),
        -18,
        0.3,
    )


@shot("hole_par", loudness=-17.5, attack=(0, 800), centroid=(400, 2000), length=(0.8, 1.6))
def hole_par(generator, take):
    beat = 0.26
    return room(
        layer(
            (phrase(lambda f, _: kalimba(generator, f, 0.7, 0.6), MOTIF, beat), 0, 0),
            (marimba(generator, note("C4"), 0.5), 0, -7),
            (marimba(generator, note("G4"), 0.5), beat, -9),
            (marimba(generator, note("C4"), 0.7), 2 * beat, -6),
            (marimba(generator, note("G4"), 0.7), 2 * beat, -9),
        ),
        -19,
        0.25,
    )


@shot("hole_over", loudness=-18.5, attack=(0, 900), centroid=(300, 1500), length=(0.8, 1.7))
def hole_over(generator, take):
    beat = 0.28
    starts, accents = (0, 0.75, 1, 1.85, 2.35), (0, -2, 0, -1, -4)
    shrug = ("C5", "E5", "D5", "G4", "E4")
    return room(
        layer(
            (phrase(lambda f, _: marimba(generator, f, 0.6, 0.7), shrug, beat, starts, accents), 0, 0),
            (phrase(lambda f, _: kalimba(generator, f, 0.5, 0.5), shrug, beat, starts, accents), 0, -4),
            (spring(0.4, note("E5"), 0.5, 8, 0.35, 0.2), 2.35 * beat, -11),
        ),
        -19,
        0.25,
    )


@shot("hole_fail", loudness=-18, attack=(0, 1200), centroid=(250, 1500), length=(0.9, 1.9))
def hole_fail(generator, take):
    beat = 0.3
    backwards, starts, accents = ("E5", "G5", "D5", "E5", "C5"), (0, 0.25, 1, 1.25, 2.1), (0, -1, 0, -2, 0)
    n = count(0.45)
    sigh = whistle(generator, note("C6") * 2 ** (-1.0 * (times(n) / 0.45) ** 1.5), n, -14)
    sigh = fade(sigh * curve(n, (0, 0.2), (0.08, 1), (0.45, 0.2)), 0.03, 0.05)
    return room(
        layer(
            (phrase(lambda f, _: marimba(generator, f, 0.7, 0.7), backwards, beat, starts, accents), 0, 0),
            (phrase(lambda f, _: toy_piano(generator, f, 0.5, 0.2), backwards, beat, starts, accents), 0, -9),
            (phrase(lambda f, _: marimba(generator, f, 0.6, 0.4), octaves(backwards, -1), beat, starts, accents), 0, -6),
            (sigh, 2.1 * beat, -15),
            (thump(generator, 1.2, 5), 2.1 * beat, -8),
        ),
        -19,
        0.3,
    )
