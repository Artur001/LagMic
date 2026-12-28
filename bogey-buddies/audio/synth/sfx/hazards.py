"""Water, lava, sand and everything else that costs a stroke. Funny, never punishing."""

import numpy as np

from ..dsp import (
    bubble,
    bump,
    cloud,
    count,
    curve,
    decay,
    eq,
    fade,
    layer,
    noise,
    place,
    room,
    sparks,
    times,
    unit,
)
from ..registry import shot
from .ball import thump
from .instruments import kalimba, note, pop, whistle


def grains(push, centre=3000, wrap=False):
    """Turns every push into one grain of sand: a click of about a millisecond."""
    return eq(eq(push, "band", centre, 0.8, wrap=wrap), "low", 3 * centre, wrap=wrap)


def drops(generator, seconds, start, amount, small, large, spread):
    """Many bubbles after one another: the plinks of spray falling back. small and large are radii in mm."""
    out = np.zeros(count(seconds))
    for _ in range(amount):
        at = start + generator.gamma(1.6, spread)
        radius = np.exp(generator.uniform(np.log(small), np.log(large)))
        place(out, bubble(radius, 0.16, generator.uniform(0.05, 0.25)), at, 9 * np.log2(radius / large) - 18 * at)
    return out


@shot("splash", loudness=-17, variations=3, attack=(0, 90), centroid=(500, 3500), length=(0.5, 1.4))
def splash(generator, take):
    n = count(1.3)
    slap = noise(generator, count(0.2), -3, 250, 10000) * decay(count(0.2), 0.08)
    body = cloud(
        generator,
        n,
        lambda t, f: bump(f, 1900 * np.exp(-t / 0.6), 1.2) * np.exp(-t / (0.19 + 0.03 * take)),
        speckle=0.8,
        fine=True,
    )
    crown_at = 0.17 + 0.03 * take  # the ring of water that was thrown up comes down again
    crown = cloud(generator, n, lambda t, f: bump(f, 2700, 1.0) * np.exp(-(((t - crown_at) / 0.07) ** 2)), speckle=0.9, fine=True)
    return layer(
        (unit(slap), 0, -3),
        (unit(body), 0, 0),
        (unit(crown), 0, -5),
        (bubble(9.5 - take, 0.4, 0.22), 0.05 + 0.01 * take, -6),
        (bubble(5.6 - 0.5 * take, 0.25, 0.3), 0.15 + 0.02 * take, -12),
        (unit(drops(generator, 1.2, 0.1, 90, 0.6, 3.2, 0.12)), 0, -10),
        (thump(generator, 1.1, 4), 0, -8),
    )


@shot("bubbles", loudness=-23, attack=(0, 900), centroid=(250, 1400), length=(0.8, 1.8))
def bubbles(generator, take):
    out = np.zeros(count(1.6))
    for k, at in enumerate((0.0, 0.17, 0.3, 0.52, 0.63, 0.86, 1.02)):  # each gulp is a big bubble and its small family
        for _ in range(7):
            radius = np.exp(generator.uniform(np.log(1.8), np.log(6.8 - 0.4 * k)))
            when = at + abs(generator.normal(0, 0.03))
            place(out, bubble(radius, 0.3, generator.uniform(0.1, 0.4)), when, 5 * np.log2(radius / 6.8) - 1.2 * k)
    murmur = cloud(generator, len(out), lambda t, f: bump(f, 520, 0.9) * np.exp(-t / 0.6), speckle=0.8)
    return room(eq(layer((unit(out), 0, 0), (unit(murmur), 0, -13)), "low", 2300), -16, 0.2, dark=1800)


@shot("sizzle", loudness=-20, attack=(0, 160), centroid=(1200, 8000), length=(0.8, 1.6))
def sizzle(generator, take):
    n = count(1.4)
    t = times(n)
    steam = cloud(
        generator,
        n,
        lambda t, f: (bump(f, 6000 - 1800 * t, 0.7) + 0.4 * bump(f, 2600, 0.8)) * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.36),
        speckle=0.5,
        fine=True,
    )
    crackle = grains(sparks(generator, n, 420 * np.exp(-t / 0.4), 0.9), 3600)
    blub = layer((bubble(9.5, 0.35, 0.2), 0, 0), (bubble(6.5, 0.3, 0.35), 0.13, -5), (bubble(8, 0.3, 0.3), 0.38, -8))
    return layer((unit(steam), 0.01, 0), (unit(crackle), 0.02, -5), (eq(blub, "low", 1100), 0, -5), (thump(generator, 1.2, 5), 0, -8))


@shot("fall_out", loudness=-21, attack=(0, 200), centroid=(500, 1700), length=(0.6, 1.0))
def fall_out(generator, take):
    seconds = 0.66  # a new ball appears 0.7 s after the old one is lost
    n = count(seconds)
    t = times(n)
    f = 1650 * 2 ** (-2.1 * (t / seconds) ** 1.7)
    tone = whistle(generator, f, n, breath_db=-19, vibrato=0.016)
    tone *= curve(n, (0, 0.3), (0.05, 1), (0.45, 0.8), (seconds, 0.25))
    puff = noise(generator, count(0.14), -4, 200, 3000) * decay(count(0.14), 0.12)
    return room(
        layer((fade(tone, 0.006, 0.03), 0, 0), (fade(unit(puff), 0.004), 0.67, -10), (thump(generator, 0.8, 3), 0.67, -9)),
        -20,
        0.25,
    )


@shot("respawn", loudness=-20, attack=(0, 20), centroid=(500, 1700), length=(0.25, 0.9))
def respawn(generator, take):
    return room(
        layer(
            (pop(generator, 380, 1150, 0.1), 0, 0),
            (kalimba(generator, note("G5"), 0.35), 0.045, -8),
            (kalimba(generator, note("C6"), 0.5), 0.11, -9),
        ),
        -20,
        0.2,
    )


@shot("sand_slide", loudness=-23, attack=(0, 200), centroid=(900, 5000), length=(0.6, 1.2))
def sand_slide(generator, take):
    n = count(0.95)
    t = times(n)
    push = np.clip(t / 0.05, 0, 1) * np.exp(-((t / 0.42) ** 1.6))
    sand = grains(sparks(generator, n, 7000 * push + 30, 0.7), 2600)
    hiss = cloud(
        generator, n, lambda t, f: bump(f, 3000 - 1800 * t, 0.9) * np.clip(t / 0.05, 0, 1) * np.exp(-((t / 0.4) ** 1.6)), speckle=0.4
    )
    return layer((unit(sand * push), 0, 0), (unit(hiss), 0, -4))
