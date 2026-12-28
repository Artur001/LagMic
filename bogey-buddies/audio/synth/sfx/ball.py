"""
The ball: putts, bounces on every material, landings and the cup.

Every impact contains the same BALL, so it is always heard as one and the same ball hitting different things. What
changes is the object it hits and how long the two touch: hard materials touch briefly and sound bright.
"""

import numpy as np

from ..dsp import (
    SR,
    Body,
    bump,
    cloud,
    count,
    curve,
    damping,
    decay,
    drive,
    eq,
    fade,
    gain,
    layer,
    noise,
    place,
    ring,
    room,
    rough_body,
    scuff,
    sine,
    sparks,
    strike,
    times,
    unit,
)
from ..registry import shot


def body(frequencies, levels_db, base, slope):
    return Body(frequencies, gain(np.array(levels_db, float)), damping(frequencies, base, slope))


BALL = body([3150, 4580, 5730, 7350, 9200], [0, -2, -4, -8, -13], 230, 32)
PUTTER = rough_body("putter", 1120, 12000, 130, [(1100, -5), (2200, 0), (4500, -2), (12000, -17)], 95, 20)
PLANK = rough_body("plank", 270, 9000, 75, [(250, -12), (600, -2), (1000, 0), (2500, -7), (9000, -25)], 92, 32)
STONE = rough_body("stone", 780, 13000, 150, [(700, -12), (2200, 0), (4500, -1), (13000, -14)], 130, 12)
TIN = rough_body("tin", 390, 12000, 62, [(380, -16), (1100, -5), (2400, 0), (5000, -3), (12000, -16)], 20, 5)
RUBBER = rough_body("rubber", 215, 2600, 55, [(200, -6), (380, 0), (700, -3), (2600, -24)], 80, 85)
ICE = rough_body("ice", 1250, 13000, 170, [(1200, -8), (2800, 0), (5200, -2), (13000, -15)], 48, 8)
GROUND = rough_body("ground", 125, 800, 30, [(120, -5), (210, 0), (330, -2), (800, -20)], 62, 60)
CUP_FLOOR = rough_body("cup floor", 310, 9000, 85, [(300, -6), (650, 0), (1500, -2), (3500, -8), (9000, -22)], 78, 26)
CUP_AIR = body([560, 1660, 2720], [0, -8, -13], 62, 30)
CUP_WALL = rough_body("cup wall", 860, 11000, 110, [(850, -4), (1700, 0), (3600, -4), (11000, -18)], 105, 20)


def tick(generator, low=2500, t60=0.007):
    """The very first crackle of an impact. Without it a hit sounds like it happens behind a curtain."""
    return scuff(generator, 0.016, low, 13000, t60)


def crack(generator, centre=2000.0, t60=0.004):
    """
    The very first millisecond of a hard touch. The overtones of an object need a moment to add up; without this the
    loudest point comes 2 or 3 ms late and the hit feels soft.
    """
    n = count(t60 + 0.004)
    return unit(eq(eq(noise(generator, n, -1, 300, 16000), "band", centre, 0.6), "low", 9000) * decay(n, t60))


def impact(generator, target, contact_ms, seconds, ball_db=-10, tick_db=-10, spot_db=4.0, pitch=0.012, crack_hz=2000.0, crack_db=-4.0):
    """The ball hits something: the target rings, the ball clicks, the surfaces crackle."""
    return layer(
        (unit(strike(target.struck_at(generator, spot_db, pitch), seconds, contact_ms)), 0, 0),
        (unit(strike(BALL.struck_at(generator, 2, 0.01), 0.05, contact_ms)), 0, ball_db),
        (tick(generator), 0, tick_db),
        (crack(generator, crack_hz), 0, crack_db),
    )


def thump(generator, size=1.0, contact_ms=2.2):
    """The low push of the ground that is felt more than heard. size above 1 is bigger and lower."""
    return unit(strike(GROUND.struck_at(generator, 3, 0.03).pitched(1 / size), 0.3, contact_ms))


def putt(generator, contact_ms, click_db, thump_db, tick_db, crack_hz, crack_db):
    head = strike(PUTTER.struck_at(generator, 3, 0.012), 0.2, contact_ms)
    click = strike(BALL.struck_at(generator, 2, 0.01), 0.06, contact_ms)
    felt = fade(scuff(generator, 0.12, 500, 3500, 0.09), 0.004)
    return room(
        layer(
            (unit(head), 0, 0),
            (unit(click), 0, click_db),
            (crack(generator, crack_hz), 0, crack_db),
            (thump(generator), 0, thump_db),
            (tick(generator), 0, tick_db),
            (felt, 0, -38),
        ),
        level_db=-24,
        tail=0.12,
    )


@shot("putt_soft", loudness=-27, variations=3, attack=(0, 1), decay=(15, 60), centroid=(1400, 2700), length=(0.07, 0.35))
def putt_soft(generator, take):
    return putt(generator, 0.36 + 0.05 * take, -9, -15, -16, 1800, -5)


@shot("putt_mid", loudness=-21.5, variations=3, attack=(0, 1), decay=(15, 60), centroid=(2000, 3600), length=(0.07, 0.35))
def putt_mid(generator, take):
    return putt(generator, 0.2 + 0.03 * take, -5, -13, -9, 2600, -8)


@shot("putt_hard", loudness=-16, variations=3, attack=(0, 1), decay=(15, 110), centroid=(1200, 3600), length=(0.12, 0.45))
def putt_hard(generator, take):
    swing = putt(generator, 0.11 + 0.02 * take, -4, -60, -6, 2600, 0)
    n = count(0.26)
    air = cloud(generator, n, lambda t, f: bump(f, 1500 - 3500 * t, 0.7) * np.exp(-(((t - 0.07) / 0.05) ** 2)))
    return drive(layer((unit(swing), 0, 0), (thump(generator, 1.2, 1.8), 0.0005, -14), (unit(air), 0.004, -24)), 0.7)


@shot("bounce_wood", loudness=-20, variations=4, attack=(0, 1.3), decay=(20, 110), centroid=(700, 2300), length=(0.08, 0.4))
def bounce_wood(generator, take):
    return room(impact(generator, PLANK, 0.3 + 0.05 * take, 0.35, ball_db=-9, tick_db=-10, crack_hz=1300, crack_db=-4), -22, 0.13)


@shot("bounce_stone", loudness=-21.5, variations=3, attack=(0, 1), decay=(6, 70), centroid=(2400, 5000), length=(0.05, 0.35))
def bounce_stone(generator, take):
    return room(impact(generator, STONE, 0.11 + 0.02 * take, 0.2, ball_db=-6, tick_db=-6, crack_hz=3500, crack_db=-6), -22, 0.13, dark=6500)


@shot("bounce_metal", loudness=-20.5, variations=3, attack=(0, 1.3), decay=(40, 420), centroid=(1300, 3300), length=(0.24, 1.0))
def bounce_metal(generator, take):
    hit = impact(generator, TIN, 0.17 + 0.03 * take, 0.8, ball_db=-10, tick_db=-11, crack_hz=1800, crack_db=-8)
    return room(eq(hit, "highshelf", 7000, db=-3), -23, 0.13)


@shot("bounce_soft", loudness=-21, variations=3, attack=(0, 5), decay=(15, 110), centroid=(300, 900), length=(0.08, 0.4))
def bounce_soft(generator, take):
    hit = unit(strike(RUBBER.pitched(1.3).struck_at(generator, 3, 0.04), 0.3, 1.2 + 0.2 * take))
    felt = fade(cloud(generator, count(0.07), lambda t, f: bump(f, 1000, 0.8) * np.exp(-t / 0.014)), 0.0007)
    knock = strike(BALL, 0.03, 0.9)
    return room(layer((hit, 0, 0), (unit(felt), 0, -7), (unit(knock), 0, -24)), -26, 0.09)


@shot("bounce_ice", loudness=-20.5, variations=3, attack=(0, 1), decay=(25, 160), centroid=(2300, 5000), length=(0.12, 0.5))
def bounce_ice(generator, take):
    hit = impact(generator, ICE, 0.13 + 0.02 * take, 0.4, ball_db=-8, tick_db=-8, crack_hz=3500, crack_db=-6)
    n = count(0.09)
    # High notes run through a sheet of ice faster than low ones: a tiny falling "pew" under the click.
    chirp = sine(curve(n, (0, 7000), (0.012, 3300), (0.09, 1500), log=True), n) * decay(n, 0.07)
    return room(layer((hit, 0, 0), (fade(chirp, 0.0005), 0.001, -12)), -19, 0.2, dark=7000)


@shot("ball_ball", loudness=-22, variations=3, attack=(0, 1), decay=(4, 45), centroid=(2200, 5200), length=(0.04, 0.3))
def ball_ball(generator, take):
    core = body([1480, 2510], [0, -3], 190, 22)
    contact_ms = 0.1 + 0.02 * take
    pair = layer(
        (unit(strike(core.struck_at(generator, 2, 0.02), 0.08, contact_ms)), 0, -3),
        (unit(strike(BALL.struck_at(generator, 2, 0.02), 0.06, contact_ms)), 0, 0),
        (unit(strike(BALL.struck_at(generator, 2, 0.03), 0.06, contact_ms)), 0.0002, -4),
        (thump(generator, 0.45, 0.8), 0, -10),
        (tick(generator, 3500, 0.006), 0, -8),
    )
    return room(pair, -21, 0.09)


@shot("land_turf", loudness=-23, variations=3, attack=(0, 6), decay=(15, 120), centroid=(200, 700), length=(0.08, 0.4))
def land_turf(generator, take):
    n = count(0.12)
    felt = cloud(generator, n, lambda t, f: bump(f, 900 - 3500 * t, 0.9) * np.exp(-t / 0.016))
    low = thump(generator, 0.9 + 0.08 * take, 3)
    knock = strike(body([330, 520, 800], [0, -3, -9], 100, 80).struck_at(generator, 3, 0.05), 0.12, 1.8)
    return room(layer((low, 0, -4), (unit(knock), 0, 0), (unit(felt), 0, -7)), -28, 0.08)


@shot("land_sand", loudness=-21.5, variations=2, attack=(0, 14), decay=(50, 260), centroid=(500, 3500), length=(0.2, 0.6))
def land_sand(generator, take):
    n = count(0.42)
    t = times(n)
    grains = sparks(generator, n, 9000 * np.exp(-t / 0.07) + 1400 * np.exp(-t / 0.16), 0.8)
    colours = body([900, 1500, 2300, 3300, 4700], [0, 0, -2, -5, -9], 1500, 200)
    crunch = ring(colours, grains)[:n] * np.exp(-t / 0.09)
    puff = cloud(generator, n, lambda t, f: bump(f, 700, 0.8) * np.exp(-t / 0.04))
    return layer((unit(crunch), 0, 0), (unit(puff), 0, -5), (thump(generator, 1.15 + 0.1 * take, 4), 0, -5))


def rattle(generator, first, flight, bounce, sideways):
    """
    When a ball falls into a cup, when and how hard does it touch the floor and the wall? A tiny simulation gives a
    rhythm that no hand-written list has. flight is the time in the air after the first hit, bounce the share of
    speed that is left after each hit. Returns (time, speed 0..1, "floor" or "wall").
    """
    hits, at, speed, x, side = [], first, 1.0, 0.0, sideways
    while speed > 0.05:
        hits.append((at, speed, "floor"))
        air, now = flight * speed, 0.0
        while abs(side) > 0.05:
            reach = (1 - x * np.sign(side)) / abs(side) * flight
            if now + reach > air:
                break
            now += reach
            hits.append((at + now, min(0.25 + abs(side) * 0.12, 0.8) * speed**0.5, "wall"))
            x = float(np.sign(side))
            side *= -0.8
        x += side * (air - now) / flight
        at += air
        speed *= bounce * generator.uniform(0.92, 1.08)
    return hits


@shot("cup_drop", loudness=-16.5, variations=3, attack=(0, 8), decay=(150, 520), centroid=(500, 1800), length=(0.5, 1.1))
def cup_drop(generator, take):
    dry = np.zeros(count(0.95))
    place(dry, impact(generator, CUP_WALL, 0.3, 0.12, ball_db=-6, tick_db=-8), 0, -11)
    first = 0.07
    for at, speed, where in rattle(generator, first, 0.15, 0.66 - 0.02 * take, [2.3, -2.9, 3.6][take]):
        target = CUP_FLOOR if where == "floor" else CUP_WALL
        touch = impact(generator, target, 0.42 - 0.2 * speed, 0.2, -9, -11, 3, 0.02, 1500 if where == "floor" else 2400, -2)
        db = 15 * np.log10(speed) - (0 if where == "floor" else 3)
        place(dry, touch, at, db)
        # Every touch also taps the air in the cup. It is a short tube, open at the top: the hollow part of the sound.
        place(dry, unit(strike(CUP_AIR.struck_at(generator, 2, 0.015), 0.25, 0.5)), at, db - (3 if where == "floor" else 9))
    return room(layer((unit(dry), 0, 0), (thump(generator, 1.0, 1.6), first, -9)), -20, 0.16)


@shot("lip_out", loudness=-22, variations=2, attack=(0, 400), centroid=(700, 2600), length=(0.4, 1.0))
def lip_out(generator, take):
    n = count(0.62)
    t = times(n)
    turns = curve(n, (0, 13), (0.45, 7), (0.62, 6))
    angle = np.cumsum(turns) / SR + 0.2 * take
    swing = 0.5 + 0.5 * np.sin(2 * np.pi * angle)
    rim = body([760, 1180, 1870, 2660, 3700], [-2, 0, -3, -7, -12], 95, 30)
    grind = ring(rim, sparks(generator, n, 900, 0.7) * (0.15 + swing**2) * curve(n, (0, 0.5), (0.1, 1), (0.5, 0.45), (0.62, 0)))
    out = np.zeros(count(0.85))
    place(out, unit(grind[:n]), 0, -7)
    place(out, impact(generator, CUP_WALL, 0.4, 0.15), 0, -4)
    for k in np.nonzero(np.diff(np.floor(angle)))[0]:
        place(out, impact(generator, CUP_WALL, 0.55, 0.12, ball_db=-10), t[k], -9 - 10 * t[k])
    place(out, impact(generator, CUP_WALL, 0.42, 0.2), 0.63, -3)
    place(out, thump(generator), 0.64, -12)
    return room(out, -21, 0.12)


@shot("cup_ding", loudness=-20, attack=(0, 20), decay=(150, 900), centroid=(900, 3500), length=(0.8, 2.2))
def cup_ding(generator, take):
    root = 1046.5
    bell = Body(
        root * np.array([1, 1.003, 2.0, 2.76, 4.07, 5.4]), gain(np.array([0, -5, -11, -10, -20, -24])),
        [1.5, 1.3, 0.9, 0.55, 0.3, 0.18],
    )
    knock = scuff(generator, 0.02, 1500, 6000, 0.01)
    return room(layer((unit(strike(bell, 1.7, 0.9)), 0, 0), (knock, 0, -34)), -22, 0.35, 2.0)
