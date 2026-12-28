"""Party mode: things you pick up and what they do to a ball."""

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
    harmonics,
    layer,
    noise,
    phase,
    place,
    ring,
    room,
    sparks,
    strike,
    sweep,
    times,
    unit,
)
from ..registry import shot
from .ball import ICE, PLANK, RUBBER, TIN, impact, thump, tick
from .gadgets import rush, spring
from .instruments import glockenspiel, kalimba, marimba, note, pop, shimmer, toy_piano


def squish(generator, seconds, points, wet=0.6):
    """Clay or slime being pressed: a mouth-like filter that slides over soft noise and a low tone."""
    n = count(seconds)
    f = curve(n, *points, log=True)
    source = noise(generator, n, -4, 80, 6000) * 0.6 + harmonics(f * 0.33, n, [1, 0.8, 0.6, 0.5, 0.4, 0.3, 0.2]) * 0.5
    source *= 0.6 + 0.4 * np.abs(noise(generator, n, 0, 15, 45))
    throat = sweep(source, "band", f, 4.5) + 0.5 * sweep(source, "band", f * 2.7, 6)
    drops = np.zeros(n)
    for _ in range(int(14 * seconds / 0.4)):
        radius = generator.uniform(2.2, 6)
        place(drops, bubble(radius, 0.1, 0.3), generator.uniform(0, seconds * 0.8), -6)
    shape = np.minimum(times(n) / 0.015, 1) * np.exp(-((times(n) / (seconds * 0.7)) ** 3))
    return unit(unit(throat) + wet * 0.6 * unit(drops)) * shape


@shot("item_spawn", loudness=-21.5, attack=(0, 120), centroid=(600, 3000), length=(0.35, 1.2))
def item_spawn(generator, take):
    return room(
        layer((pop(generator, 330, 880, 0.09, 0.3), 0, 0), (shimmer(generator, ["E6", "A6", "D7"], 0.6, 0.055, 2.0), 0.03, -9)), -18, 0.3
    )


@shot("item_pick", loudness=-18.5, attack=(0, 200), centroid=(500, 2600), length=(0.35, 1.2))
def item_pick(generator, take):
    return room(
        layer(
            (tick(generator, 1800), 0, -18),
            (kalimba(generator, note("C5"), 0.25, 0.7), 0, -4),
            (kalimba(generator, note("E5"), 0.25, 0.7), 0.055, -2),
            (kalimba(generator, note("G5"), 0.3, 0.8), 0.11, -1),
            (kalimba(generator, note("C6"), 0.7, 0.9), 0.165, 0),
            (glockenspiel(generator, note("C7"), 0.6), 0.165, -15),
        ),
        -20,
        0.25,
    )


@shot("goo", loudness=-19, attack=(0, 250), centroid=(250, 1500), length=(0.35, 0.9))
def goo(generator, take):
    return room(
        layer(
            (squish(generator, 0.36, [(0, 420), (0.1, 900), (0.22, 380), (0.36, 260)]), 0, 0),
            (squish(generator, 0.2, [(0, 350), (0.2, 720)]), 0.31, -7),
            (thump(generator, 1.0, 5), 0, -5),
        ),
        -22,
        0.12,
    )


@shot("spring", loudness=-18, attack=(0, 150), centroid=(300, 1500), length=(0.3, 0.9))
def spring_up(generator, take):
    n = count(0.3)
    f = curve(n, (0, 220), (0.09, 330), (0.3, 880), log=True)
    leap = harmonics(f, n, [1, 0.3, 0.15, 0.07]) * curve(n, (0, 0), (0.01, 1), (0.16, 0.7), (0.3, 0))
    return room(layer((unit(leap), 0.01, 0), (spring(0.45, 392, 0.8, 15, 0.38, 0.15), 0.0, -4), (impact(generator, TIN.pitched(1.2), 0.3, 0.2), 0, -12)), -22, 0.15)


def ice_cracks(generator, seconds, rate):
    """Frost growing: many tiny snaps."""
    n = count(seconds)
    return unit(ring(ICE.pitched(1.25), sparks(generator, n, rate(times(n)), 0.9))[: n + count(0.05)])


@shot("freeze", loudness=-18.5, attack=(0, 500), centroid=(1400, 5000), length=(0.6, 1.5))
def freeze(generator, take):
    cracks = ice_cracks(generator, 0.42, lambda t: 40 + 900 * (t / 0.42) ** 2)
    breath = cloud(generator, count(0.6), lambda t, f: bump(f, 2500 + 4500 * t, 0.7) * np.clip(t / 0.2, 0, 1) * np.exp(-((t / 0.42) ** 4)))
    glass = shimmer(generator, ["E6", "B6", "D7", "F#7"], 0.8, 0.04, 1.5, 0.6)
    lock = impact(generator, ICE.pitched(0.8), 0.25, 0.3, tick_db=-8)
    return room(layer((cracks, 0, -4), (unit(breath), 0, -13), (lock, 0.42, 0), (glass, 0.42, -9)), -18, 0.4, dark=8000)


@shot("unfreeze", loudness=-18.5, attack=(0, 30), centroid=(1500, 5000), length=(0.4, 1.2))
def unfreeze(generator, take):
    shards = np.zeros(count(0.6))
    for _ in range(26):
        at = generator.gamma(1.3, 0.055)
        size = generator.uniform(0.9, 2.1)
        place(shards, impact(generator, ICE.pitched(size), 0.12, 0.16, ball_db=-40, tick_db=-10), at, generator.uniform(-14, -5) - 18 * at)
    crack = impact(generator, ICE.pitched(0.7), 0.15, 0.2, ball_db=-30, tick_db=-3)
    drips = layer((bubble(3.2, 0.12, 0.3), 0.0, 0), (bubble(2.6, 0.12, 0.35), 0.11, -3), (bubble(3.6, 0.12, 0.3), 0.19, -5))
    return room(layer((crack, 0, 0), (unit(shards), 0.008, -3), (drips, 0.3, -13)), -20, 0.25, dark=8000)


@shot("shape_swap", loudness=-19, attack=(0, 200), centroid=(250, 1500), length=(0.3, 0.9))
def shape_swap(generator, take):
    n = count(0.34)
    f = curve(n, (0, 392), (0.08, 196), (0.17, 262), (0.27, 587), (0.34, 523), log=True)
    blob = harmonics(f, n, [1, 0.5, 0.33, 0.22, 0.15, 0.1])
    blob = sweep(blob, "low", f * 2.6, 2.0) * curve(n, (0, 0), (0.008, 1), (0.2, 0.9), (0.34, 0))
    return room(
        layer((unit(blob), 0, 0), (squish(generator, 0.3, [(0, 900), (0.12, 400), (0.3, 1300)], 0.4), 0, -8), (pop(generator, 380, 900, 0.08), 0.29, -4)),
        -20,
        0.18,
    )


@shot("magnet", loudness=-19.5, attack=(0, 600), centroid=(150, 1500), length=(0.5, 1.1))
def magnet(generator, take):
    seconds = 0.52
    n = count(seconds)
    t = times(n)
    f = curve(n, (0, 82), (seconds, 131), log=True)
    hum = harmonics(f, n, [1, 0.9, 0.8, 0.55, 0.5, 0.3, 0.3, 0.2, 0.15, 0.1])
    throb = 0.55 + 0.45 * np.sin(phase(curve(n, (0, 9), (seconds, 21)), n))
    hum = eq(hum * throb, "low", 1300) * curve(n, (0, 0), (0.05, 0.6), (seconds - 0.03, 1), (seconds, 0))
    clank = layer((impact(generator, TIN.pitched(0.8), 0.22, 0.4, tick_db=-7), 0, 0), (thump(generator, 0.9, 1.5), 0, -7))
    return room(layer((unit(hum), 0, -3), (clank, seconds - 0.02, 0), (sine_zip(n, t), 0, -17)), -21, 0.18)


def sine_zip(n, t):
    """Thin rising thread of sound for things that get pulled in."""
    return np.sin(phase(400 + 1100 * (t / t[-1]) ** 2, n)) * (t / t[-1]) ** 1.5 * np.clip((t[-1] - t) / 0.02, 0, 1)


@shot("gust", loudness=-19.5, attack=(0, 700), centroid=(300, 2200), length=(0.8, 1.6))
def gust(generator, take):
    seconds = 1.15
    wind = rush(generator, seconds, [(0, 320), (0.35, 950), (seconds, 380)], 0.75, 0.34, 1.4, 0.35, 0.8)
    whistle = sweep(noise(generator, count(seconds)), "band", curve(count(seconds), (0, 520), (0.4, 1240), (seconds, 640), log=True), 14)
    leaves = rush(generator, seconds, [(0, 2500), (0.4, 5200), (seconds, 3000)], 0.6, 0.4, 2.0, 1.0)
    body = np.sin(np.pi * np.linspace(0, 1, count(seconds)) ** 0.7) ** 2
    return layer((wind, 0, 0), (unit(whistle) * body, 0, -12), (leaves, 0, -15))


@shot("bubble_on", loudness=-20, attack=(0, 350), centroid=(250, 1500), length=(0.3, 0.9))
def bubble_on(generator, take):
    seconds = 0.36
    n = count(seconds)
    f = curve(n, (0, 210), (0.2, 470), (seconds, 698), log=True)
    skin = harmonics(f * (1 + 0.03 * np.sin(phase(24.0, n))), n, [1, 0.4, 0.2, 0.08])
    skin *= curve(n, (0, 0), (0.04, 0.8), (0.28, 1), (seconds, 0))
    film = sweep(noise(generator, n), "band", f * 4, 5) * curve(n, (0, 0), (0.1, 0.6), (0.28, 1), (seconds, 0))
    return room(layer((unit(skin), 0, 0), (unit(film), 0, -13), (kalimba(generator, note("E6"), 0.4, 0.2), 0.33, -10)), -18, 0.3)


@shot("bubble_pop", loudness=-19.5, attack=(0, 8), centroid=(700, 3500), length=(0.06, 0.4))
def bubble_pop(generator, take):
    spray = noise(generator, count(0.05), 0, 2500, 9000) * decay(count(0.05), 0.04)
    return room(layer((pop(generator, 620, 1900, 0.055, 1.0), 0, 0), (unit(spray), 0.001, -12)), -20, 0.15)


@shot("item_denied", loudness=-21.5, attack=(0, 160), centroid=(150, 900), length=(0.2, 0.7))
def item_denied(generator, take):
    def knock(pitch):
        return layer((marimba(generator, note(pitch), 0.25, 0.3), 0, 0), (unit(strike(RUBBER, 0.1, 1.6)), 0, -9))

    return room(layer((knock("Bb4"), 0, 0), (knock("A4"), 0.115, 0)), -22, 0.12)
