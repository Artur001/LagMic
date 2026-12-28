"""The space station and the clubhouse."""

import numpy as np

from ..dsp import count, curve, eq, harmonics, layer, noise, phase, place, room, rough_body, strike, times, unit, wobble
from ..registry import ambience
from ..sfx.ball import tick
from ..sfx.voices import voice
from .scene import SECONDS, air, empty, mix, put, rumble, scattered, swell

CUP = rough_body("tea cup", 1500, 11000, 420, [(1500, -6), (2700, 0), (5000, -5), (11000, -18)], 34, 7)


def _whole(frequency):
    """Nearest frequency that fits a whole number of times into the circle."""
    return round(frequency * SECONDS) / SECONDS


def _signal(generator):
    """A faint radio call: a few soft tones through a tiny speaker with a breath of static."""
    seconds = generator.uniform(0.5, 1.1)
    n = count(seconds)
    steps = generator.choice([784.0, 880.0, 1046.5, 1174.7, 1318.5, 1568.0], generator.integers(4, 9))
    f = np.repeat(steps, n // len(steps) + 1)[:n]
    f = np.convolve(f, np.ones(400) / 400, "same")  # slides instead of jumps: softer
    tone = np.sin(phase(np.maximum(f, 200), n)) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 14 * times(n))))
    tone = np.convolve(tone, np.hanning(240) / 120, "same")
    static = noise(generator, n, 0, 700, 3500) * 0.12
    return eq((tone + static) * np.sin(np.pi * np.arange(n) / n) ** 0.4, "band", 1300, 0.8)


@ambience("nebula", loudness=-30, centroid=(100, 1800), length=(40, 60))
def nebula(generator, take):
    calls = empty()
    n = len(calls)
    t = times(n)
    for at in scattered(generator, 6, 4.0):
        put(calls, _signal(generator), at, generator.uniform(-0.9, 0.9), generator.uniform(-9, 0))
    calls = room(calls, -5, 2.0, 6.0, dark=3500, stereo=True, wrap=True)
    hum = np.zeros((n, 2))
    for k, (f, db) in enumerate(((65.4, -3), (98.0, -3), (130.8, 0), (196.0, -1), (261.6, -3), (293.7, -8), (392.0, -7), (523.2, -13))):
        for ear in range(2):  # the two ears are a tiny bit out of tune with each other, so the sound floats
            slow = 0.6 + 0.4 * np.sin(2 * np.pi * (1 + k % 3) * t / SECONDS + 1.7 * k + 0.8 * ear)
            tone = harmonics(_whole(f) + (ear * (2 + k % 4) + 1) / SECONDS, n, [1, 0.28, 0.1, 0.04])
            hum[:, ear] += tone * slow * 10 ** (db / 20)
    glass = np.zeros((n, 2))
    for k, f in enumerate((1046.5, 1174.7, 1318.5, 1568.0, 1760.0, 2093.0, 2349.3)):
        breath = np.clip(swell(generator, n, 0.14), 0, None) ** 1.5
        side = np.sin(2 * np.pi * (1 + k % 2) * t / SECONDS + k)
        tone = np.sin(2 * np.pi * _whole(f) * t) * (1 + 0.3 * wobble(generator, n, 5)) * breath / (1 + 0.35 * k)
        glass += np.stack([tone * np.sqrt(0.5 - 0.45 * side), tone * np.sqrt(0.5 + 0.45 * side)], 1)
    glass = room(glass, -4, 2.5, 8.0, stereo=True, wrap=True)
    drift = swell(generator, n, 0.09)
    return mix((hum, 0), (rumble(generator, n, 40, 220), -10), (air(generator, n, 700, 1.3, drift, 0.7, 2.0), -20), (glass, -12), (calls, -17))


def _talk(generator):
    """Somebody says something at another table: the melody of speech without words."""
    man = generator.random() < 0.5
    base = generator.uniform(105, 145) if man else generator.uniform(185, 240)
    syllables = generator.integers(3, 11)
    pace = generator.uniform(0.15, 0.22)
    seconds = syllables * pace + 0.15
    n = count(seconds)
    pitch = [(k * pace, base * 2 ** (0.35 - 0.5 * k / syllables + generator.normal(0, 0.13))) for k in range(syllables + 1)]
    mouth = [(k * pace, str(generator.choice(["a", "e", "i", "o", "u", "uh", "aw", "m"]))) for k in range(syllables + 1)]
    sound = voice(generator, seconds, pitch, mouth, 1.0 if man else 1.13, 0.35, 0.25)
    beats = np.ones(n) * 0.12
    for k in range(syllables):
        m = count(pace * generator.uniform(0.75, 1.1))
        place(beats, np.sin(np.pi * np.arange(m) / m) ** 0.7 * generator.uniform(0.5, 1.0), k * pace + 0.02)
    return sound * beats * curve(n, (0, 0), (0.03, 1), (seconds - 0.08, 1), (seconds, 0))


@ambience("clubhouse", loudness=-30, centroid=(200, 1600), length=(40, 60))
def clubhouse(generator, take):
    talk = empty()
    n = len(talk)
    t = times(n)
    tables = [(-0.75, -3), (-0.4, -7), (0.0, -10), (0.35, -5), (0.8, -8), (0.6, -13), (-0.95, -12)]
    for side, db in tables:
        for at in scattered(generator, 15, 1.2):
            put(talk, _talk(generator), at, side + generator.normal(0, 0.06), db + generator.uniform(-5, 0))
    talk = eq(room(talk, -5, 0.7, 4.0, dark=2500, stereo=True, wrap=True), "low", 1900, wrap=True)
    cups = empty()
    for at in scattered(generator, 12, 1.4):
        body = CUP.pitched(generator.uniform(0.8, 1.25))
        for k in range(generator.integers(1, 4)):
            clink = layer((unit(strike(body.struck_at(generator, 4, 0.01), 0.25, 0.15)), 0, 0), (tick(generator), 0, -10))
            put(cups, clink, at + 0.13 * k + generator.uniform(0, 0.05), generator.uniform(-0.9, 0.9), generator.uniform(-12, 0) - 3 * k)
    cups = eq(room(cups, -8, 0.8, 4.0, stereo=True, wrap=True), "low", 5000, wrap=True)
    lights = harmonics(100.0, n, [0.6, 1, 0.3, 0.6, 0.2, 0.35, 0.1, 0.2, 0.05, 0.1]) * (1 + 0.1 * np.sin(2 * np.pi * 7 * t / SECONDS))
    lights = np.stack([lights, np.roll(lights, 130)], 1)
    evening = air(generator, n, 380, 1.5, swell(generator, n, 0.1), 0.3, 1.5)
    return mix((talk, 0), (evening, -5), (rumble(generator, n, 50, 180), -8), (cups, -17), (lights, -18))
