"""The four outdoor places: meadow, snow, bay and the haunted manor at night."""

import numpy as np

from ..dsp import bubble, bump, cloud, count, curve, decay, eq, fade, harmonics, phase, place, ring, room, times, unit, wobble
from ..registry import ambience
from ..sfx.gadgets import stick_slip
from ..sfx.instruments import glockenspiel, note, whistle
from ..sfx.loops import ROPE, water
from .scene import air, blended, empty, howling, mix, put, rumble, scattered, swell


def chirp(generator, points, seconds, trill=0.0, rate=0.0):
    """One bird syllable: a whistled glide through points (share of the length, Hz), if wanted with a fast trill."""
    n = count(seconds)
    at, value = zip(*points)
    f = np.exp(np.interp(np.arange(n) / n, at, np.log(value)))
    f = f * (1 + trill * np.sin(phase(np.full(n, rate), n))) if trill else f
    tone = harmonics(f, n, [1, 0.12, 0.05]) * np.sin(np.pi * np.arange(n) / n) ** 0.7
    return tone * (1 + 0.12 * wobble(generator, n, 90))


def _tit(generator):
    """Two notes, again and again: 'tee-cher tee-cher'."""
    high, low = generator.uniform(4300, 4900), generator.uniform(3300, 3700)
    out = np.zeros(count(2.4))
    step = generator.uniform(0.34, 0.4)
    for k in range(generator.integers(3, 6)):
        place(out, chirp(generator, [(0, high * 0.96), (0.3, high), (1, high * 0.97)], 0.11), k * step)
        place(out, chirp(generator, [(0, low * 1.1), (0.4, low), (1, low * 0.98)], 0.14), k * step + 0.15, -2)
    return out


def _warbler(generator):
    """A run of quick, falling syllables."""
    out = np.zeros(count(2.6))
    at, f = 0.0, generator.uniform(5000, 5800)
    for k in range(generator.integers(9, 15)):
        long = generator.uniform(0.05, 0.1)
        turn = generator.uniform(0.75, 1.2)
        place(out, chirp(generator, [(0, f), (0.5, f * turn), (1, f * 0.85)], long), at, generator.uniform(-5, 0))
        at += long + generator.uniform(0.02, 0.05)
        f *= generator.uniform(0.92, 1.0)
    return out


def _sparrow(generator):
    """A few plain chips."""
    out = np.zeros(count(1.6))
    at = 0.0
    for _ in range(generator.integers(2, 6)):
        f = generator.uniform(3000, 3900)
        place(out, chirp(generator, [(0, f), (0.35, f * 1.35), (1, f * 0.9)], 0.07), at, generator.uniform(-4, 0))
        at += generator.uniform(0.16, 0.34)
    return out


def _finch(generator):
    """A buzzy trill with a flourish."""
    f = generator.uniform(4000, 4600)
    out = np.zeros(count(1.4))
    place(out, chirp(generator, [(0, f), (1, f * 0.93)], 0.5, 0.05, 34.0), 0.0)
    place(out, chirp(generator, [(0, f * 0.8), (0.5, f * 1.3), (1, f)], 0.16), 0.55, 1)
    return out


def _bell(generator, frequency, seconds=5.0):
    """A small tower bell heard from far away: the hum note, the strike and a few partials in between."""
    n = count(seconds)
    ratios, levels, lengths = (0.5, 1, 1.19, 1.5, 2, 2.66, 3), (0.5, 0.8, 0.5, 0.3, 0.7, 0.2, 0.15), (5, 4, 3, 2.4, 2, 1.2, 1)
    out = np.zeros(n)
    for ratio, amount, long in zip(ratios, levels, lengths):
        out += amount * decay(n, long) * np.sin(2 * np.pi * frequency * ratio * times(n) + generator.uniform(0, 6))
    return fade(unit(out), 0.02, 0.5)


@ambience("meadow", loudness=-30, centroid=(500, 4500), length=(40, 60))
def meadow(generator, take):
    birds = empty()
    n = len(birds)
    singers = [(_tit, 5, -0.6, -4), (_warbler, 5, 0.55, -6), (_sparrow, 8, 0.1, -9), (_finch, 4, -0.25, -10), (_sparrow, 6, 0.85, -14), (_tit, 4, 0.7, -15)]
    for song, times_heard, side, db in singers:
        for at in scattered(generator, times_heard, 3.5):
            put(birds, song(generator), at, side + generator.normal(0, 0.05), db + generator.uniform(-3, 1))
    birds = room(birds, -13, 1.1, 8.0, dark=5000, stereo=True, wrap=True)
    bells = empty()
    for at, name in ((9.0, "E4"), (11.6, "C4"), (33.5, "G4")):
        put(bells, _bell(generator, note(name)), at, 0.35, -4 if name == "G4" else 0)
    bells = eq(room(bells, -4, 2.2, 9.0, dark=2500, stereo=True, wrap=True), "low", 1800, wrap=True)
    gusts = swell(generator, n, 0.3)
    breeze = air(generator, n, 420, 1.5, gusts, 0.35, 1.8)
    grass = air(generator, n, 3200, 0.9, gusts, 0.3, 3.0, 0.6)
    return mix((breeze, 0), (grass, -9), (rumble(generator, n, 60, 200), -9), (birds, -5), (bells, -17))


@ambience("snow", loudness=-30, centroid=(250, 2500), length=(40, 60))
def snow(generator, take):
    chimes = empty()
    n = len(chimes)
    scale = ["G6", "A6", "C7", "D7", "E7", "G7", "A7"]
    for at in scattered(generator, 9, 2.2):  # small groups, like icicles that touch in the wind
        side = generator.uniform(-0.8, 0.8)
        for k in range(generator.integers(1, 5)):
            tone = glockenspiel(generator, note(generator.choice(scale)) * generator.normal(1, 0.004), 1.6, 0.1)
            put(chimes, tone, at + 0.11 * k + generator.uniform(0, 0.12), side + generator.normal(0, 0.1), generator.uniform(-14, 0))
    chimes = room(chimes, -5, 2.0, 5.0, dark=7000, stereo=True, wrap=True)
    gusts = swell(generator, n, 0.4)
    wind = air(generator, n, 300, 1.4, gusts, 0.5, 2.6)
    whistling = howling(generator, n, 540, gusts)
    flakes = air(generator, n, 5200, 0.7, gusts, 0.1, 2.0, 1.0)
    return mix((wind, 0), (whistling, -7), (rumble(generator, n, 45, 160), -9), (flakes, -21), (chimes, -10))


def _wave(generator, long):
    """A wave that rolls in, breaks and pulls back over the pebbles. Dark and wide; bright waves sound like static."""
    n = count(long)
    top = long * generator.uniform(0.34, 0.42)

    def shape(t, f):
        force = np.where(t < top, np.clip(t / top, 0, 1) ** 2.2, np.exp(-np.maximum(t - top, 0) / (0.32 * (long - top))))
        centre = 210 + 420 * force + 320 * np.clip((t - top) / (long - top), 0, 1)
        return (bump(f, centre, 1.5) + 0.12 * force * bump(f, 3200, 1.0)) * force * np.clip((long - t) / 0.6, 0, 1)

    return blended(cloud(generator, n, shape, speckle=0.35), cloud(generator, n, shape, speckle=0.35))


def _gull(generator):
    """'Kyow kyow kyow': a hoarse, falling call in a row."""
    out = np.zeros(count(3.6))
    at, f = 0.0, generator.uniform(880, 1080)
    for k in range(generator.integers(2, 6)):
        long = generator.uniform(0.26, 0.42) * (1.35 if k == 0 else 1)
        n = count(long)
        glide = f * curve(n, (0, 0.8), (0.2 * long, 1.28), (0.55 * long, 1.12), (long, 0.7), log=True)
        cry = harmonics(glide * (1 + 0.012 * wobble(generator, n, 60)), n, [0.5, 1, 0.8, 0.45, 0.35, 0.2, 0.1])
        cry *= np.sin(np.pi * (np.arange(n) / n) ** 0.7) * (1 + 0.35 * wobble(generator, n, 70))
        place(out, cry, at, -1.2 * k)
        at += long + generator.uniform(0.05, 0.14)
    return out


@ambience("bay", loudness=-30, centroid=(350, 2600), length=(40, 60))
def bay(generator, take):
    waves = empty()
    n = len(waves)
    at = 0.5
    for long, gap in ((8.6, 5.6), (7.4, 4.9), (9.4, 6.3), (7.0, 4.7), (8.4, 5.8), (9.6, 6.2), (7.8, 5.2), (8.8, 5.9), (7.2, 4.4)):
        put(waves, _wave(generator, long), at, db=generator.uniform(-2.5, 0))
        at += gap
    lapping = blended(water(generator, n, 0.75, 9.0), water(generator, n, 0.75, 9.0)) * (1 + 0.25 * swell(generator, n, 0.3))[:, None]
    gulls = empty()
    for at, side, db in zip(scattered(generator, 6, 4.0), (-0.7, 0.5, 0.1, -0.3, 0.8, -0.9), (-3, -8, -13, -6, -11, -15)):
        put(gulls, _gull(generator), at, side, db)
    gulls = eq(room(gulls, -10, 1.4, 9.0, dark=4000, stereo=True, wrap=True), "low", 3800, wrap=True)
    ropes = empty()
    for at in scattered(generator, 7, 3.0):
        m = count(generator.uniform(0.6, 1.3))
        jerks = stick_slip(generator, m, np.linspace(generator.uniform(9, 16), generator.uniform(16, 30), m))
        put(ropes, unit(ring(ROPE, jerks * np.sin(np.pi * np.arange(m) / m))), at, -0.45, generator.uniform(-8, 0))
    ropes = room(ropes, -14, 0.5, 2.0, stereo=True, wrap=True)
    gusts = swell(generator, n, 0.12)
    return mix((waves, 0), (lapping, -11), (air(generator, n, 380, 1.5, gusts, 0.4, 1.5), -4), (rumble(generator, n, 45, 170), -9), (gulls, -14), (ropes, -18))


def _cricket(generator, pitch, rate, pulses):
    """One cricket for the whole circle: groups of short pulses, with a rest now and then."""
    out = np.zeros(count(48.0))
    n = count(0.017)
    grain = np.sin(2 * np.pi * pitch * times(n)) * np.hanning(n)
    chirps = int(48.0 * rate)
    resting = np.repeat(generator.random(chirps // 12 + 1) < 0.25, 12)
    for k in range(chirps):
        if resting[k]:
            continue
        start = (k + generator.normal(0, 0.03)) / rate
        for p in range(pulses):
            place(out, grain, (start + p * 0.031) % 48.0, -5 + 2.5 * min(p, 2) + generator.normal(0, 0.7), wrap=True)
    return out


def _owl(generator):
    """'Hoo ... hu-hoo hooo', soft and round."""
    out = np.zeros(count(3.4))
    for at, long, f, db in ((0, 0.42, 392, -1), (0.95, 0.16, 370, -5), (1.2, 0.2, 392, -3), (1.5, 0.95, 385, 0)):
        n = count(long)
        glide = f * curve(n, (0, 0.93), (0.25 * long, 1.02), (0.7 * long, 1.0), (long, 0.93), log=True)
        hoot = whistle(generator, glide, n, -20, 0.006 if long < 0.5 else 0.012)
        place(out, hoot * np.sin(np.pi * (np.arange(n) / n) ** 0.8) ** 0.8, at, db)
    return out


@ambience("manor", loudness=-30, centroid=(250, 3200), length=(40, 60))
def manor(generator, take):
    out = empty()
    n = len(out)
    t = times(n)
    crickets = empty()
    for pitch, rate, pulses, side, db in ((4350, 2.1, 3, -0.7, 0), (4680, 1.7, 4, 0.6, -5), (4180, 2.6, 3, 0.15, -10), (4900, 1.3, 3, 0.95, -13)):
        put(crickets, _cricket(generator, pitch, rate, pulses), 0.0, side, db)
    crickets = room(crickets, -14, 0.6, 5.0, stereo=True, wrap=True)
    owls = empty()
    for at, side, db in ((8.5, 0.55, 0), (14.6, -0.8, -9), (36.2, 0.5, -3)):
        put(owls, _owl(generator), at, side, db)
    owls = room(owls, -7, 2.0, 8.0, dark=2500, stereo=True, wrap=True)
    gusts = swell(generator, n, 0.35)
    pipes = np.zeros((n, 2))
    for k, (f, db) in enumerate(((65.5, 0), (98.0, -2), (131.0, -4), (196.0, -9), (262.0, -14))):  # open fifths, no mood of their own
        f = round(f * 48.0) / 48.0
        slow = 0.55 + 0.45 * np.sin(2 * np.pi * (k + 2) * t / 48.0 + k)
        for ear in range(2):
            wide = np.sin(2 * np.pi * (f + ear / 48.0 * (3 + k)) * t) + 0.35 * np.sin(4 * np.pi * f * t + ear) + 0.12 * np.sin(6 * np.pi * f * t)
            pipes[:, ear] += wide * slow * 10 ** (db / 20)
    pipes = room(pipes, -6, 2.5, 10.0, dark=1500, stereo=True, wrap=True)
    return mix(
        (air(generator, n, 300, 1.4, gusts, 0.5, 2.2), 0),
        (howling(generator, n, 470, gusts), -8),
        (rumble(generator, n, 45, 150), -9),
        (crickets, -7),
        (owls, -11),
        (pipes, -8),
    )
