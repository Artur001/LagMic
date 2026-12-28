"""The gallery and the party: clapping, cheering, horns, confetti and fireworks. Most of these are stereo."""

import numpy as np

from ..dsp import (
    bump,
    cloud,
    count,
    curve,
    decay,
    drive,
    eq,
    fade,
    harmonics,
    layer,
    noise,
    pan,
    phase,
    place,
    ring,
    room,
    rough_body,
    sparks,
    times,
    unit,
    wobble,
)
from ..registry import shot
from .ball import thump
from .instruments import pop, whistle
from .voices import crowd, voice

SPARK = rough_body("spark", 1800, 13000, 520, [(1800, -6), (3500, 0), (6500, -2), (13000, -12)], 700, 40)


def clap(generator, hollow, hard, t60):
    """Two hands: a dry crack and the small pocket of air between the palms. hollow is its pitch in Hz."""
    n = count(t60 + 0.03)
    out = np.zeros(n)
    for _ in range(3):  # palms never meet all at once
        place(out, noise(generator, count(t60), 0, 300, 11000) * decay(count(t60), t60), generator.uniform(0, 0.0025))
    pocket = eq(out, "band", hollow, 1.6)
    return unit(unit(pocket) + 0.35 * hard * unit(eq(out, "band", 3200, 0.8)))


def applause(generator, seconds, people, fall, t60=0.014):
    """
    Everybody claps at their own speed with their own hands; from second fall on one after the other stops. A few
    people need longer claps (t60) than a big crowd, which turns into plain noise otherwise.
    """
    out = np.zeros((count(seconds + 0.2), 2))
    for _ in range(people):
        pace, hollow, hard = generator.uniform(3.7, 5.4), np.exp(generator.uniform(np.log(750), np.log(1900))), generator.uniform(0.4, 1)
        side, far = generator.uniform(-0.9, 0.9), generator.uniform(-14, 0)
        at, stop = generator.uniform(0, 0.28), generator.uniform(fall, seconds)
        while at < stop:
            place(out, pan(clap(generator, hollow, hard, t60), side), at, far + generator.normal(0, 1.5))
            at += generator.normal(1, 0.06) / pace
    return out


@shot("clap_small", loudness=-21, attack=(0, 1300), centroid=(900, 3500), length=(1.0, 2.0))
def clap_small(generator, take):
    return room(applause(generator, 1.35, 6, 0.8, 0.04), -21, 0.3, 1.5, stereo=True)


@shot("clap_big", loudness=-17.5, attack=(0, 2500), centroid=(900, 3500), length=(2.0, 3.4))
def clap_big(generator, take):
    out = applause(generator, 2.6, 48, 1.3)
    return room(out * curve(len(out), (0, 0.5), (0.35, 1), (1.5, 1), (2.8, 0.55))[:, None], -19, 0.5, 2.5, stereo=True)


def person(generator):
    """Pitch and head size of somebody in the gallery: men, women and children."""
    kind = generator.choice(3, p=[0.35, 0.4, 0.25])
    low, high, size = ((165, 230, 1.0), (240, 330, 1.12), (320, 430, 1.25))[kind]
    return generator.uniform(low, high), size * generator.uniform(0.96, 1.05)


def yeah(generator):
    f, size = person(generator)
    long = generator.uniform(0.7, 1.25)
    pitch = [(0, f * 1.05), (0.12, f * 1.45), (long * 0.55, f * 1.38), (long, f * 0.95)]
    return voice(generator, long, pitch, [(0, "i"), (0.1, "e"), (0.24, "a"), (long, "a")], size, 0.75, 0.45)


def woo(generator):
    f, size = person(generator)
    long = generator.uniform(0.6, 1.3)
    pitch = [(0, f * 1.2), (0.16, f * 1.95), (long * 0.6, f * 2.1), (long, f * 1.5)]
    return voice(generator, long, pitch, [(0, "o"), (0.1, "u"), (long, "u")], size, 0.7, 0.5)


def hey(generator):
    f, size = person(generator)
    long = generator.uniform(0.3, 0.45)
    return voice(generator, long, [(0, f * 1.3), (0.08, f * 1.6), (long, f * 1.1)], [(0, "e"), (long, "i")], size, 0.8, 0.5)


@shot("cheer", loudness=-16.5, variations=2, attack=(0, 1200), centroid=(650, 2600), length=(1.4, 2.8))
def cheer(generator, take):
    words = [yeah, yeah, hey, yeah, woo] if take == 0 else [yeah, woo, yeah, hey]
    voices = crowd(generator, 2.0, 36, lambda k: words[k % len(words)](generator), 0.24)
    n = count(1.9)
    # Further back nobody can be told apart any more: just a mouth-coloured rush.
    far = [
        cloud(generator, n, lambda t, f: bump(f, 950, 0.55) + 0.5 * bump(f, 2700, 0.4)) * curve(n, (0, 0), (0.25, 1), (1.0, 0.8), (1.9, 0))
        for _ in range(2)
    ]
    n = count(0.55)
    fingers = whistle(generator, curve(n, (0, 1500), (0.12, 2500), (0.3, 2100), (0.42, 2700), (0.55, 1700), log=True), n, -24, 0.01)
    fingers *= curve(n, (0, 0), (0.04, 1), (0.45, 0.9), (0.55, 0))
    mix = layer(
        (unit(voices), 0, 0),
        (unit(applause(generator, 1.8, 24, 1.1)), 0.05, -3),
        (unit(np.stack(far, 1)), 0, -11),
        (pan(fingers, 0.5 - take), 0.35, -19),
    )
    return room(mix, -16, 0.5, 2.2, stereo=True)


@shot("aww", loudness=-19.5, variations=2, attack=(0, 900), centroid=(300, 1300), length=(1.0, 2.2))
def aww(generator, take):
    fall = [0.74, 0.8][take]

    def disappointed(k):
        _, size = person(generator)
        # Everybody lands near a note of the same soft C major chord. Random pitches would sound eerie.
        f = 261.6 * 2 ** (generator.choice([-5, 0, 4, 7, 12]) / 12) * generator.normal(1, 0.012)
        long = generator.uniform(0.85, 1.2)
        pitch = [(0, f * 1.02), (0.2, f * 1.12), (0.45, f), (long, f * fall)]
        sound = voice(generator, long, pitch, [(0, "aw"), (0.5, "aw"), (long, "o")], size, 0.45, 0.4)
        return sound * curve(len(sound), (0, 0.2), (0.16, 1), (0.6, 0.8), (long, 0.1))

    return room(crowd(generator, 1.5, 16, disappointed, 0.05), -12, 0.5, 2.0, stereo=True)


def blower(generator, seconds, f):
    """The rolled paper horn: a cheap reed that squeaks up to its note and gives in at the end."""
    n = count(seconds)
    t = times(n)
    push = curve(n, (0, 0), (0.03, 0.8), (0.12, 1), (seconds - 0.06, 0.85), (seconds, 0))
    pitch = f * curve(n, (0, 0.62), (0.05, 0.96), (0.12, 1), (seconds - 0.12, 1.02), (seconds, 0.72), log=True)
    pitch = pitch * (1 + 0.012 * wobble(generator, n, 11) + 0.02 * np.sin(phase(23.0, n)) * np.exp(-t / 0.2))
    reed = harmonics(pitch, n, [0.6, 1, 0.8, 0.9, 0.6, 0.5, 0.35, 0.28, 0.2, 0.15, 0.1, 0.08])
    reed = eq(eq(reed, "peak", 1500, 1.4, 6), "low", 4200) * push * (1 + 0.12 * wobble(generator, n, 70))
    paper = cloud(generator, n, lambda t, f: bump(f, 3800, 0.8) * (0.3 + np.exp(-t / 0.07)), speckle=1.0, fine=True)
    return layer((unit(reed), 0, 0), (unit(paper) * push, 0, -19))


@shot("horn", loudness=-18, variations=2, attack=(0, 700), centroid=(700, 2600), length=(0.4, 1.3))
def horn(generator, take):
    if take == 0:
        toot = blower(generator, 0.62, 415)
    else:
        toot = layer((blower(generator, 0.17, 349), 0, -2), (blower(generator, 0.6, 370), 0.23, 0))
    return room(toot, -17, 0.35, 1.5, stereo=True)


@shot("confetti", loudness=-18, variations=2, attack=(0, 40), centroid=(600, 5500), length=(0.7, 1.8))
def confetti(generator, take):
    bang = layer(
        (pop(generator, 300 + 60 * take, 900 + 150 * take, 0.09, 1.0), 0, 0),
        (noise(generator, count(0.12), -2, 400, 9000) * decay(count(0.12), 0.06), 0, -13),
        (thump(generator, 0.8, 1.5), 0, -7),
    )
    sides = []
    for _ in range(2):  # the paper rains down on both sides separately
        n = count(1.2)
        rain = cloud(
            generator,
            n,
            lambda t, f: bump(f, 4600 - 900 * t, 0.7) * np.clip((t - 0.03) / 0.08, 0, 1) * np.exp(-t / 0.36),
            speckle=1.1,
            fine=True,
        )
        flakes = ring(SPARK.pitched(0.8), sparks(generator, n, 300 * np.exp(-times(n) / 0.4), 0.8))[:n]
        sides.append(unit(rain) + 0.5 * unit(flakes))
    return room(layer((bang, 0, 0), (np.stack(sides, 1), 0.03, -7)), -20, 0.3, 1.5, stereo=True)


@shot("firework_up", loudness=-22, attack=(0, 900), centroid=(900, 3500), length=(0.7, 1.7))
def firework_up(generator, take):
    seconds = 0.95
    n = count(seconds)
    f = curve(n, (0, 900), (0.25, 1500), (seconds, 2100), log=True)
    tone = whistle(generator, f, n, -12, 0.02) * curve(n, (0, 0), (0.05, 0.9), (0.6, 0.7), (seconds, 0))
    fizz = cloud(generator, n, lambda t, f: bump(f, 3200 + 1500 * t, 0.9) * np.exp(-t / 0.6), speckle=0.8, fine=True)
    puff = noise(generator, count(0.15), -5, 90, 1500) * decay(count(0.15), 0.12)
    return room(layer((tone, 0, -4), (unit(fizz), 0, 0), (unit(puff), 0, -3)), -14, 0.7, 4.0, stereo=True)


def crackle(generator, seconds, rate):
    """Sparks popping all over the sky, different on both sides."""
    n = count(seconds)
    sides = [ring(SPARK, sparks(generator, n, rate(times(n)), 0.9))[:n] for _ in range(2)]
    shared = ring(SPARK, sparks(generator, n, 0.5 * rate(times(n)), 0.9))[:n]
    return unit(np.stack(sides, 1) + 0.6 * shared[:, None])


@shot("firework_burst", loudness=-13.5, variations=3, attack=(0, 60), centroid=(120, 1800), length=(1.2, 2.8))
def firework_burst(generator, take):
    n = count(1.4)
    t = times(n)
    size = [1.0, 1.3, 0.8][take]
    boom = noise(generator, n, -6, 45 / size, 900) * np.exp(-t / (0.11 * size)) * np.minimum(t / 0.002, 1)
    push = np.sin(phase(curve(n, (0, 120 / size), (0.25, 48 / size), log=True), n)) * np.exp(-t / (0.12 * size))
    slam = noise(generator, n, -4, 180, 5000) * np.exp(-t / (0.06 * size)) * np.minimum(t / 0.001, 1)
    crack = noise(generator, count(0.08), -1, 500, 9000) * decay(count(0.08), 0.035)
    late = [0.1, 0.22, 0.05][take]
    sparkle = crackle(generator, 1.4, lambda t: [260, 420, 150][take] * np.clip((t - late) / 0.1, 0, 1) * np.exp(-t / 0.42))
    glitter = cloud(generator, n, lambda t, f: bump(f, 4200 - 1400 * t, 0.8) * np.clip(t / 0.06, 0, 1) * np.exp(-t / 0.3), speckle=0.9)
    mix = layer((drive(unit(boom), 1.5), 0, -5), (push, 0, -8), (unit(slam), 0, 0), (unit(crack), 0, -2), (sparkle, 0, -5), (unit(glitter), 0.02, -7))
    return room(mix, -12, 1.0, 6.0, dark=4000, stereo=True)


@shot("firework_crackle", loudness=-20.5, attack=(0, 900), centroid=(2500, 8000), length=(1.2, 2.4))
def firework_crackle(generator, take):
    shower = crackle(generator, 1.7, lambda t: 110 * np.clip(t / 0.15, 0, 1) * np.exp(-((t / 1.05) ** 2.2)))
    return room(shower, -15, 0.8, 5.0, stereo=True)
