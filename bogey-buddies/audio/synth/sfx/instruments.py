"""
Small toy instruments for jingles and menu sounds. Everything pitched is made with these, so that menus, results and
rewards sound like they come from the same toy box. Frequencies are written as note names: note("C5").
"""

import numpy as np

from ..dsp import (
    Body,
    count,
    curve,
    decay,
    eq,
    fade,
    gain,
    harmonics,
    layer,
    level,
    noise,
    phase,
    pluck,
    scuff,
    sine,
    strike,
    sweep,
    times,
    unit,
)

_STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def note(name):
    """'A4' is 440 Hz, 'F#5' and 'Bb3' work too."""
    step = _STEPS[name[0]] + name.count("#") - name[1:].count("b")
    return 440.0 * 2 ** ((step - 9) / 12 + int(name[-1]) - 4)


def _bar(frequency, ratios, levels_db, t60, seconds, contact_ms):
    tone = Body(frequency * np.array(ratios), gain(np.array(levels_db, float)), t60)
    return fade(unit(strike(tone, seconds, contact_ms)), 0, seconds * 0.35)


def kalimba(generator, frequency, seconds=1.0, hard=0.5):
    """Thumb piano on a wooden box: round, warm, a little knock. The voice of the menus."""
    ring = 1.0 * (523 / frequency) ** 0.5
    tines = _bar(
        frequency, [1, 1.0022, 2.0, 5.42, 9.1], [0, -7, -27 + 6 * hard, -20 + 8 * hard, -32 + 10 * hard],
        [ring, ring * 0.8, ring * 0.3, 0.11, 0.05], seconds, 1.0 - 0.6 * hard,
    )
    box = strike(Body([205, 330, 515], [1, 0.7, 0.4], [0.07, 0.05, 0.04]), 0.1, 1.8)
    return layer((tines, 0, 0), (unit(box), 0, -15), (scuff(generator, 0.02, 900, 5000, 0.012), 0, -32 + 6 * hard))


def marimba(generator, frequency, seconds=0.9, hard=0.4):
    """Rosewood bars and a felt mallet: soft, hollow, short."""
    ring = 0.6 * (262 / frequency) ** 0.6
    bar = _bar(frequency, [1, 3.93, 9.3], [0, -17 + 8 * hard, -30 + 10 * hard], [ring, ring * 0.25, 0.04], seconds, 1.4 - hard)
    return layer((bar, 0, 0), (scuff(generator, 0.03, 300, 2500, 0.018), 0, -30))


def glockenspiel(generator, frequency, seconds=1.6, hard=0.4):
    """Small steel bars, the sparkle on top."""
    ring = 1.5 * (1046 / frequency) ** 0.5
    bar = _bar(
        frequency, [1, 1.0015, 2.71, 5.15], [0, -9, -16 + 8 * hard, -28 + 12 * hard],
        [ring, ring * 0.8, ring * 0.35, 0.12], seconds, 0.7 - 0.4 * hard,
    )
    return layer((bar, 0, 0), (scuff(generator, 0.012, 2500, 9000, 0.006), 0, -32))


def toy_piano(generator, frequency, seconds=0.9, hard=0.5):
    """Hammers on metal rods in a wooden box: a bit out of tune with itself on purpose."""
    ring = 0.75 * (523 / frequency) ** 0.4
    rods = _bar(
        frequency, [1, 1.004, 2.02, 3.05, 4.21, 6.27], [0, -6, -9, -15, -19, -17 + 6 * hard],
        [ring, ring * 0.8, ring * 0.6, ring * 0.4, ring * 0.25, 0.12], seconds, 0.8 - 0.4 * hard,
    )
    clack = strike(Body([410, 760, 1240, 1900], [0.7, 1, 0.8, 0.5], [0.04, 0.035, 0.03, 0.02]), 0.06, 0.6)
    return layer((rods, 0, 0), (unit(clack), 0, -13))


def ukulele(generator, frequency, seconds=1.1, hard=0.5):
    """Nylon string on a small wooden body."""
    string = pluck(frequency, seconds, 0.9 * (330 / frequency) ** 0.4, 0.35 + 0.3 * hard, generator, 0.18)
    for centre, db in (270, 5), (460, 4), (1100, 3):
        string = eq(string, "peak", centre, 2.0, db)
    return fade(unit(eq(string, "low", 5200)), 0.0008, 0.05)


def strum(generator, notes, seconds=1.2, spread=0.016, hard=0.5):
    strings = [(ukulele(generator, note(n), seconds, hard), i * spread, -2 * (i % 2)) for i, n in enumerate(notes)]
    return unit(layer(*strings))


def toy_trumpet(generator, frequency, seconds, hard=0.5, bend=0.0):
    """
    A small tin horn. It gets brighter while it gets louder, like real brass. frequency may be an array for slides;
    bend is how far below the note (in semitones) it starts.
    """
    n = count(seconds)
    t = times(n)
    scoop = 2 ** (-(0.35 + bend) / 12 * np.exp(-t / 0.035))
    vibrato = 1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.18) / 0.2, 0, 1)
    blow = np.minimum(t / 0.022, 1) * (0.78 + 0.22 * np.exp(-t / 0.09))
    tilt = [(k**-0.55) * np.exp(-((k - 1) / (4 + 7 * hard) / np.maximum(blow, 0.2)) ** 1.3) for k in range(1, 22)]
    tone = harmonics(np.broadcast_to(frequency, n) * scoop * vibrato, n, tilt)
    tone = eq(eq(tone, "peak", 1250, 1.2, 5), "low", 5200) * blow
    breath = noise(generator, n, -3, 800, 6000) * np.exp(-t / 0.03)
    return fade(layer((unit(tone), 0, 0), (breath, 0, -34)), 0.003, 0.05)


def whistle(generator, frequency, n, breath_db=-22, vibrato=0.012):
    """Slide whistle: almost a pure tone, but carried by breath. frequency is an array of n samples."""
    t = times(n)
    f = frequency * (1 + vibrato * np.sin(2 * np.pi * 6.3 * t + 0.6))
    tone = harmonics(f, n, [1, 0.05, 0.1, 0.015, 0.03])
    air = sweep(noise(generator, n), "band", f, 5.0)
    return tone * (1 + 0.05 * noise(generator, n, 0, 5, 60)) + air / level(air) * gain(breath_db) * 1.4


def pop(generator, low=420, high=1250, seconds=0.09, sharp=0.5):
    """A cork or a lip pop: a small cavity that opens, so its pitch jumps up."""
    n = count(seconds)
    f = curve(n, (0, low), (0.012, low * 1.5), (0.035, high), log=True)
    body = np.sin(phase(f, n)) * decay(n, seconds * 0.75) * np.minimum(times(n) / 0.001, 1)
    return layer((body, 0, 0), (scuff(generator, 0.012, 1500, 8000, 0.006), 0, -26 + 14 * sharp))


def shimmer(generator, names, seconds, spacing=0.05, fall_db=2.0, hard=0.3):
    """Glockenspiel notes one after the other, each a little softer."""
    notes = [(glockenspiel(generator, note(n), seconds, hard), i * spacing, -fall_db * i) for i, n in enumerate(names)]
    return unit(layer(*notes))


def tremble(n, rate, depth):
    """Volume that goes up and down, 1 at most."""
    return 1 - depth * (0.5 + 0.5 * sine(rate, n))
