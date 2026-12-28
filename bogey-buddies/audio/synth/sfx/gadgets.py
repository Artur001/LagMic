"""Course machinery: bumpers, boosters, portals, the cannon, gates, tubes. Wood, rubber, springs and air."""

import numpy as np

from ..dsp import (
    SR,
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
    phase,
    place,
    ring,
    room,
    rough_body,
    sparks,
    strike,
    sweep,
    times,
    unit,
    wobble,
)
from ..registry import shot
from .ball import CUP_FLOOR, PLANK, RUBBER, TIN, impact, thump, tick
from .instruments import kalimba, note, pop, shimmer

BARREL = rough_body("barrel", 180, 6000, 45, [(180, -4), (420, 0), (900, -4), (6000, -24)], 48, 36)
DOOR = rough_body("door", 240, 7000, 60, [(240, -8), (700, 0), (1600, -2), (7000, -20)], 60, 24)
LATCH = rough_body("latch", 900, 11000, 170, [(900, -6), (2400, 0), (5000, -4), (11000, -16)], 120, 16)


def spring(seconds, base, octaves, rate, ring_out, calm=0.22, faster=1.2):
    """
    The boing: a fairly pure tone whose pitch swings up and down, wide at first and calmer with every swing. base is
    the pitch in Hz it settles on, octaves the width of the first swing, rate the swings per second. (A buzzy tone
    with a small wobble does not sound like a spring at all, but like a rude noise.)
    """
    n = count(seconds)
    t = times(n)
    turn = phase(curve(n, (0, rate), (seconds, rate * faster)), n)
    swing = -np.cos(turn) * np.exp(-t / calm)
    f = base * 2 ** (octaves / 2 * swing)
    tone = harmonics(f, n, [1, 0.55, 0.36, 0.24, 0.16, 0.1, 0.06])
    pulse = 1 - 0.35 * (0.5 - 0.5 * swing)
    return unit(tone * pulse * decay(n, ring_out) * np.minimum(t / 0.003, 1))


def rush(generator, seconds, points, width=0.8, peak_at=0.4, sharp=2.0, speckle=0.3, slope=1.0):
    """Moving air. points is a curve of (seconds, Hz); the loudest moment is at peak_at (share of the length)."""
    n = count(seconds)
    at, value = zip(*points)
    top = seconds * peak_at

    def shape(t, f):
        centre = np.exp(np.interp(t, at, np.log(value)))
        after = np.maximum(t - top, 0) / (seconds - top)
        loud = np.where(t < top, (t / top) ** sharp, np.exp(-slope * (2.2 * after) ** 1.5))
        return bump(f, centre, width) * loud

    return unit(cloud(generator, n, shape, speckle=speckle))


@shot("boing", loudness=-17.5, variations=3, attack=(0, 90), centroid=(250, 1200), length=(0.3, 0.8))
def boing(generator, take):
    body = spring(0.58, [294, 330, 262][take], 1.5, 11 + take, 0.55)
    rubber = unit(strike(RUBBER.struck_at(generator, 3, 0.03).pitched(1.3), 0.2, 1.1))
    return room(layer((body, 0.006, 0), (rubber, 0, -5), (tick(generator), 0, -20)), -22, 0.14)


@shot("trampoline", loudness=-17, variations=2, attack=(0, 90), centroid=(150, 900), length=(0.4, 1.0))
def trampoline(generator, take):
    n = count(0.75)
    t = times(n)
    sag = 2 ** (0.5 * np.exp(-t / 0.03) - 0.4 * np.exp(-(((t - 0.08) / 0.05) ** 2)))
    base = (150 - 10 * take) * sag
    skin = sum(
        a * np.sin(phase(base * r, n)) * decay(n, 0.42 / r**0.5)
        for r, a in ((1, 0.8), (1.59, 1), (2.14, 0.8), (2.65, 0.5), (3.6, 0.3), (4.9, 0.15))
    )
    slap = noise(generator, count(0.06), -3, 300, 5000) * decay(count(0.06), 0.035)
    coils = ring(TIN.pitched(1.25), sparks(generator, count(0.4), 300 * np.exp(-times(count(0.4)) / 0.13), 0.7))
    return room(
        layer(
            (unit(skin), 0, 0),
            (unit(slap), 0, -6),
            (unit(coils), 0.02, -17),
            (spring(0.62, 233 - 15 * take, 1.7, 8, 0.6, 0.3), 0.03, -3),
        ),
        -22,
        0.15,
    )


@shot("boost", loudness=-18, attack=(0, 250), centroid=(500, 3000), length=(0.5, 1.2))
def boost(generator, take):
    n = count(0.4)
    air = rush(generator, 0.75, [(0, 420), (0.24, 2300), (0.75, 1200)], 0.9, 0.22, 1.2)
    f = curve(n, (0, 196), (0.17, 587), (0.4, 784), log=True)
    zip_up = eq(harmonics(f, n, [1, 0.5, 0.35, 0.2, 0.14, 0.1]), "low", 2600) * curve(n, (0, 0), (0.03, 1), (0.2, 0.7), (0.4, 0))
    sparkle = shimmer(generator, ["G5", "C6", "E6"], 0.5, 0.05, 1.0)
    return room(layer((air, 0, 0), (unit(zip_up), 0, -6), (sparkle, 0.13, -13), (thump(generator, 1.0, 5), 0, -8)), -20, 0.25)


def whirl(generator, seconds, points, spin, voices=(1.0, 1.26, 1.498)):
    """Three gliding tones that spin around each other; used for portals and gravity."""
    n = count(seconds)
    f = curve(n, *points, log=True)
    turn = phase(curve(n, (0, spin[0]), (seconds, spin[1]), log=True), n)
    out = np.zeros(n)
    for k, ratio in enumerate(voices):
        part = np.sin(turn + k * 2 * np.pi / len(voices))
        out += harmonics(f * ratio * (1 + 0.012 * part), n, [1, 0.3, 0.16, 0.08, 0.05]) * (0.55 + 0.45 * part)
    air = sweep(noise(generator, n, -2), "band", np.clip(f * 3.2 * (1 + 0.35 * np.sin(turn)), 100, 9000), 1.8)
    return unit(out), unit(air)


@shot("portal_in", loudness=-19, attack=(0, 450), centroid=(300, 1700), length=(0.4, 0.9))
def portal_in(generator, take):
    seconds = 0.5
    tone, air = whirl(generator, seconds, [(0, 880), (0.35, 330), (seconds, 130)], (9, 30))
    shape = curve(count(seconds), (0, 0.25), (0.3, 0.85), (0.42, 1), (0.47, 0.6), (seconds, 0))
    gulp = pop(generator, 300, 170, 0.12, 0.1)
    return room(layer((fade(tone * shape, 0.01), 0, 0), (air * shape, 0, -9), (gulp, 0.45, -3)), -18, 0.3)


@shot("portal_out", loudness=-18.5, attack=(0, 200), centroid=(400, 2200), length=(0.5, 1.2))
def portal_out(generator, take):
    seconds = 0.42
    tone, air = whirl(generator, seconds, [(0, 150), (0.12, 520), (seconds, 1046)], (30, 8))
    shape = curve(count(seconds), (0, 0.7), (0.05, 1), (0.2, 0.55), (seconds, 0))
    sparkle = shimmer(generator, ["C6", "G6", "E6", "C7"], 0.7, 0.045, 2.0)
    return room(
        layer((fade(tone * shape, 0.003), 0.01, 0), (air * shape, 0.01, -9), (pop(generator, 260, 900, 0.1), 0, -2), (sparkle, 0.09, -11)),
        -18,
        0.35,
    )


@shot("cannon_load", loudness=-20, attack=(0, 400), centroid=(250, 1500), length=(0.3, 0.7))
def cannon_load(generator, take):
    n = count(0.24)
    roll = ring(BARREL, sparks(generator, n, curve(n, (0, 900), (0.24, 500)), 0.7) * curve(n, (0, 0.3), (0.05, 1), (0.24, 0.6)))
    return room(
        layer(
            (impact(generator, BARREL, 0.6, 0.3, ball_db=-10, tick_db=-14), 0, -5),
            (unit(roll), 0.03, -9),
            (impact(generator, BARREL, 0.9, 0.35, ball_db=-14, tick_db=-16), 0.25, 0),
            (impact(generator, LATCH, 0.25, 0.1, ball_db=-20, tick_db=-9), 0.32, -8),
        ),
        -21,
        0.15,
    )


@shot("cannon_fuse", loudness=-23, attack=(0, 640), centroid=(2500, 8000), length=(0.55, 0.68))
def cannon_fuse(generator, take):
    seconds = 0.63  # the cannon holds the ball for 0.65 s
    n = count(seconds)
    t = times(n)
    grow = 0.35 + 0.65 * (t / seconds) ** 1.5
    hiss = cloud(generator, n, lambda t, f: bump(f, 4200 + 3200 * t, 0.75) + 0.3 * bump(f, 1900, 0.6), speckle=0.7, fine=True)
    sputter = ring(LATCH.pitched(1.3), sparks(generator, n, 260 + 500 * t, 1.1))[:n]
    return fade(layer((unit(hiss) * grow, 0, 0), (unit(sputter) * grow, 0, -3)), 0.02, 0.015)


@shot("cannon_fire", loudness=-11.5, attack=(0, 40), centroid=(80, 900), length=(0.7, 1.6))
def cannon_fire(generator, take):
    n = count(1.2)
    t = times(n)
    blast = noise(generator, n, -3.5, 160, 5000) * np.exp(-t / 0.05)
    boom = np.sin(phase(curve(n, (0, 150), (0.05, 88), (0.3, 52), log=True), n)) * np.exp(-t / 0.13) * np.minimum(t / 0.0015, 1)
    smoke = cloud(generator, n, lambda t, f: bump(f, 1100 * np.exp(-t / 0.35) + 200, 1.0) * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.24), speckle=0.4)
    shell = unit(strike(BARREL.struck_at(generator), 0.5, 0.8))
    cork = pop(generator, 340, 980, 0.08, 1.0)
    mix = layer((unit(blast), 0, 1), (boom, 0, -3), (unit(smoke), 0, -7), (shell, 0, -3), (cork, 0, -3), (tick(generator, 1500), 0, -9))
    return room(drive(mix, 1.8), -16, 0.45, 2.5, dark=3000)


@shot("gate", loudness=-20, attack=(0, 700), centroid=(400, 2200), length=(0.5, 1.1))
def gate(generator, take):
    n = count(0.46)
    t = times(n)
    creak = ring(DOOR, stick_slip(generator, n, curve(n, (0, 16), (0.16, 52), (0.34, 30), (0.46, 64))))[:n]
    creak *= curve(n, (0, 0), (0.05, 0.8), (0.18, 1), (0.36, 0.7), (0.46, 0)) * (0.8 + 0.2 * np.sin(2 * np.pi * 9 * t))
    return room(
        layer(
            (unit(creak), 0, -6),
            (impact(generator, DOOR, 0.7, 0.3, ball_db=-18, tick_db=-10), 0.47, 0),
            (impact(generator, DOOR.pitched(1.25), 0.5, 0.2, ball_db=-16, tick_db=-10), 0.56, -9),
            (thump(generator, 1.0, 3), 0.47, -7),
        ),
        -20,
        0.18,
    )


def stick_slip(generator, n, rate):
    """
    Wood or rope that sticks and slips under load: a row of little jerks. rate (jerks per second) goes up when the
    load moves faster. It has to be slow and uneven; fast and even jerks sound like a fly.
    """
    out = np.zeros(n)
    at = 0.0
    while at < n:
        out[int(at)] = generator.uniform(0.35, 1.0)
        at += SR / rate[int(at)] * max(generator.normal(1, 0.25), 0.3)
    return out


@shot("swoosh_heavy", loudness=-19.5, variations=2, attack=(0, 600), centroid=(100, 900), length=(0.5, 1.1))
def swoosh_heavy(generator, take):
    seconds = 0.8 + 0.1 * take
    middle = seconds * 0.45
    low = rush(generator, seconds, [(0, 130), (middle, 430 - 50 * take), (seconds, 150)], 0.75, 0.45, 2.2)
    edge = rush(generator, seconds, [(0, 600), (middle, 1900 - 200 * take), (seconds, 600)], 0.6, 0.45, 3.0)
    n = len(low)
    beam = eq(harmonics(curve(n, (0, 92), (middle, 116), (seconds, 84), log=True), n, [1, 0.7, 0.5, 0.3, 0.2]), "low", 500)
    return layer((low, 0, 0), (edge, 0, -13), (unit(beam) * np.abs(low / 1.0) ** 0.2 * envelope_of(low), 0, -9))


def envelope_of(sound, smooth=0.02):
    """Slow volume curve of a sound, 0..1."""
    n = count(smooth)
    window = np.hanning(2 * n + 1)
    return unit(np.sqrt(np.convolve(sound**2, window / window.sum(), "same")))


def pulses(seconds, first, last):
    """Volume that beats from `first` to `last` times a second. Without it a long glide sounds like a siren."""
    n = count(seconds)
    beat = 0.5 - 0.5 * np.cos(phase(curve(n, (0, first), (seconds, last), log=True), n))
    return 0.12 + 0.88 * beat**1.5


@shot("gravity_down", loudness=-19.5, attack=(0, 500), centroid=(150, 1100), length=(0.6, 1.3))
def gravity_down(generator, take):
    seconds = 0.85
    tone, air = whirl(generator, seconds, [(0, 620), (0.3, 360), (seconds, 131)], (11, 4), (1.0, 1.006, 2.0))
    shape = curve(count(seconds), (0, 0.2), (0.03, 1), (0.6, 0.9), (seconds, 0)) * pulses(seconds, 19, 5)
    return room(layer((eq(tone, "low", 2400) * shape, 0, 0), (air * shape, 0, -9), (thump(generator, 1.2, 5), 0.66, -9)), -18, 0.35)


@shot("gravity_up", loudness=-19.5, attack=(0, 900), centroid=(250, 1600), length=(0.6, 1.3))
def gravity_up(generator, take):
    seconds = 0.75
    tone, air = whirl(generator, seconds, [(0, 131), (0.35, 330), (seconds, 740)], (4, 12), (1.0, 1.006, 2.0))
    shape = curve(count(seconds), (0, 0.3), (0.05, 0.8), (0.6, 1), (seconds, 0)) * pulses(seconds, 5, 21)
    sparkle = shimmer(generator, ["G5", "C6", "G6"], 0.5, 0.05, 1.0)
    return room(layer((eq(tone, "low", 2600) * shape, 0, 0), (air * shape, 0, -8), (sparkle, 0.6, -10)), -18, 0.35)


@shot("launch", loudness=-16.5, attack=(0, 200), centroid=(300, 1900), length=(0.5, 1.1))
def launch(generator, take):
    arm = unit(strike(PLANK.pitched(0.62).struck_at(generator), 0.3, 0.8))
    twang = spring(0.5, 220, 1.0, 19, 0.38, 0.12)
    air = rush(generator, 0.6, [(0, 500), (0.12, 1900), (0.6, 700)], 0.9, 0.2, 1.0)
    return room(
        layer((impact(generator, LATCH, 0.2, 0.1, tick_db=-6), 0, -7), (arm, 0.035, 0), (twang, 0.037, -3), (air, 0.05, -4), (thump(generator, 1.1, 3), 0.035, -3)),
        -21,
        0.18,
    )


@shot("tube", loudness=-20, attack=(0, 900), centroid=(300, 2000), length=(0.7, 1.2))
def tube(generator, take):
    seconds = 0.8
    n = count(seconds)
    t = times(n)
    fast = curve(n, (0, 0.35), (0.25, 1), (0.62, 1), (seconds, 0.4))
    grind = ring(CUP_FLOOR, sparks(generator, n, 1500 * fast, 0.6))[:n]
    source = unit(grind) + 0.4 * unit(noise(generator, n, -3, 200, 7000))
    # The air column behind the ball gets longer, so the resonances of the pipe slide down.
    length = curve(n, (0, 1.0), (seconds, 0.55))
    pipe = sum(a * sweep(source, "band", 310 * k * length, 9.0) for k, a in ((1, 1.0), (2, 0.8), (3, 0.6), (4, 0.45), (6, 0.3)))
    pipe = unit(pipe + 0.08 * source) * fast * (0.85 + 0.15 * wobble(generator, n, 26))
    suck = pop(generator, 210, 520, 0.12, 0.2)
    out = impact(generator, CUP_FLOOR, 0.6, 0.2)
    return room(layer((suck, 0, -2), (fade(pipe, 0.03, 0.06), 0.02, 0), (out, 0.8, -4), (thump(generator, 0.9, 2), 0.8, -10)), -20, 0.2)


@shot("switch", loudness=-21, attack=(0, 80), centroid=(700, 3500), length=(0.08, 0.35))
def switch(generator, take):
    return room(
        layer(
            (impact(generator, LATCH, 0.25, 0.1, ball_db=-30, tick_db=-8), 0, -6),
            (impact(generator, PLANK.pitched(1.15), 0.35, 0.15, ball_db=-20, tick_db=-9), 0.048, 0),
            (impact(generator, LATCH.pitched(0.7), 0.3, 0.1, ball_db=-30, tick_db=-12), 0.05, -7),
        ),
        -22,
        0.12,
    )
