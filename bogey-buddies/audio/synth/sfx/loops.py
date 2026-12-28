"""
Sounds that go on for as long as something happens. Every loop is made in a circle: noise that repeats exactly, tones
that fit a whole number of times, hits whose ringing runs over the end back into the start. So there is no seam to
hide. Rolling sounds are recorded at one medium speed; the game changes their volume and pitch with the ball speed.
"""

import numpy as np

from ..dsp import bubble, bump, cloud, count, eq, harmonics, layer, level, noise, phase, place, ring, room, rough_body, sparks, sweep, times, unit, wobble
from ..registry import loop
from .ball import CUP_FLOOR, GROUND, ICE, PLANK, STONE, TIN, impact, tick
from .gadgets import BARREL, DOOR, LATCH, stick_slip
from .hazards import grains

ROPE = rough_body("rope", 160, 2200, 40, [(160, -6), (420, 0), (900, -4), (2200, -22)], 45, 40)


def around(n, turns, start=0.0):
    """0..1..0 with a whole number of turns per loop."""
    return 0.5 - 0.5 * np.cos(2 * np.pi * (turns * np.arange(n) / n + start))


def mix(*parts):
    """Adds loops of the same length, each at its level in dB (measured on its average loudness)."""
    return sum(sound / level(sound) * 10 ** (db / 20) for sound, db in parts)


def rolling(generator, seconds, surface, hits, spread, turns, wear=0.35, rumble=-9.0, hiss=None):
    """
    A hard ball on a surface: hundreds of tiny contacts a second make the surface ring. They come in waves, because
    the ball is never perfectly round (turns per loop, wear is how much). rumble is the level of the low roll in dB,
    hiss an optional (Hz, octaves, dB) band of friction.
    """
    n = count(seconds)
    lopsided = 1 - wear + wear * around(n, turns) + 0.35 * wear * around(n, 2 * turns + 1, 0.3)
    uneven = 1 + 0.18 * wobble(generator, n, 5)
    push = sparks(generator, n, hits * lopsided * uneven, spread) * lopsided
    contact = ring(surface, push, wrap=True)
    low = noise(generator, n, -5, 70, 420) * lopsided * (1 + 0.3 * wobble(generator, n, 14))
    parts = [(contact, 0), (low, rumble)]
    if hiss:
        centre, octaves, db = hiss
        parts.append((cloud(generator, n, lambda t, f: bump(f, centre, octaves), wrap=True, speckle=0.5) * lopsided * uneven, db))
    return mix(*parts)


@loop("roll_turf", loudness=-25, centroid=(300, 2200), crest=(8, 20))
def roll_turf(generator, take):
    n = count(2.4)
    lopsided = 0.75 + 0.25 * around(n, 9)
    blades = cloud(generator, n, lambda t, f: bump(f, 1500, 1.1), wrap=True, speckle=0.7, fine=True) * lopsided
    felt = noise(generator, n, -4, 120, 900) * lopsided * (1 + 0.3 * wobble(generator, n, 12))
    bumps = ring(GROUND.pitched(1.8), sparks(generator, n, 140.0, 0.5), wrap=True)
    return mix((blades, 0), (felt, -3), (bumps, -6))


@loop("roll_wood", loudness=-24.5, centroid=(300, 1800), crest=(9, 22))
def roll_wood(generator, take):
    return rolling(generator, 2.2, PLANK.pitched(0.85), 420.0, 0.45, 9, 0.4, -7, (1300, 0.9, -13))


@loop("roll_stone", loudness=-24.5, centroid=(900, 4000), crest=(9, 22))
def roll_stone(generator, take):
    return rolling(generator, 2.2, STONE.pitched(0.8), 900.0, 0.5, 9, 0.4, -6, (2300, 0.8, -8))


@loop("roll_ice", loudness=-25, centroid=(900, 4200), crest=(8, 22))
def roll_ice(generator, take):
    return rolling(generator, 2.6, ICE.pitched(0.8), 500.0, 0.5, 11, 0.25, -9, (3000, 0.6, -5))


@loop("roll_metal", loudness=-24.5, centroid=(600, 3500), crest=(8, 22))
def roll_metal(generator, take):
    return rolling(generator, 2.2, TIN.pitched(0.9), 420.0, 0.45, 9, 0.45, -9)


@loop("roll_sand", loudness=-25, centroid=(1200, 5500), crest=(8, 22))
def roll_sand(generator, take):
    n = count(2.4)
    lopsided = 0.7 + 0.3 * around(n, 7)
    sand = grains(sparks(generator, n, 6000 * lopsided, 0.6), 2600, wrap=True)
    crunch = cloud(generator, n, lambda t, f: bump(f, 1300, 0.8), wrap=True, speckle=0.9, fine=True) * lopsided
    return mix((sand, 0), (crunch, -2), (noise(generator, n, -5, 80, 350), -11))


@loop("fan", loudness=-27, centroid=(150, 1500), crest=(5, 18))
def fan(generator, take):
    n = count(2.0)
    blades = 66  # passes per loop: 33 a second
    sweep_past = around(n, blades)
    air = noise(generator, n, -4, 150, 6000) * (0.75 + 0.25 * sweep_past) * (1 + 0.1 * wobble(generator, n, 4))
    chop = cloud(generator, n, lambda t, f: bump(f, 480, 0.6), wrap=True) * (0.3 + 0.7 * sweep_past)
    motor = harmonics(99.0, n, [1, 0.7, 0.8, 0.3, 0.4, 0.2, 0.2, 0.1])
    return mix((air, 0), (chop, -5), (motor, -8))


def _pulses(n, amount, generator, jitter=0.0, uneven=0.3):
    """Evenly spaced hits, a whole number per loop, not all equally strong."""
    out = np.zeros(n)
    for k in range(amount):
        at = int((k + generator.normal(0, jitter)) * n / amount) % n
        out[at] += generator.uniform(1 - uneven, 1)
    return out


@loop("magnet_hum", loudness=-28, centroid=(100, 900), crest=(5, 16))
def magnet_hum(generator, take):
    n = count(2.0)
    throb = 0.7 + 0.3 * around(n, 12)
    hum = harmonics(110.0, n, [1, 0.8, 0.9, 0.45, 0.6, 0.25, 0.35, 0.15, 0.2, 0.1, 0.1])
    apart = harmonics(110.5, n, [0.5, 0.6, 0.4, 0.5, 0.3, 0.3, 0.2])  # half a beat per second against the first
    buzz = eq(hum + apart, "low", 1500, wrap=True) * throb
    crackle = ring(LATCH.pitched(0.8), sparks(generator, n, 26.0, 1.0), wrap=True)
    return mix((buzz, 0), (crackle, -25))


@loop("portal_hum", loudness=-28, centroid=(150, 1300), crest=(6, 18))
def portal_hum(generator, take):
    n = count(4.0)
    out = np.zeros(n)
    for k, f in enumerate((130.75, 196.0, 261.5, 329.75, 392.25, 523.25)):
        drift = f + 0.004 * f * np.sin(2 * np.pi * ((k + 1) * np.arange(n) / n + k / 6))
        out += np.sin(phase(drift, n) + k) * (0.35 + 0.65 * around(n, 2 + k % 3, k / 6)) / (1 + 0.28 * k)
    turning = 500 * 2 ** (0.9 * np.sin(2 * np.pi * 2 * np.arange(n) / n))
    air = sweep(np.tile(noise(generator, n, -2, 120, 6000), 2), "band", np.tile(turning, 2), 2.0)[n:]
    return mix((out, 0), (air, -9))


@loop("conveyor", loudness=-27, centroid=(200, 1600), crest=(8, 24))
def conveyor(generator, take):
    n = count(2.0)
    rollers = ring(PLANK.pitched(0.75), _pulses(n, 14, generator, 0.05), wrap=True)
    slats = ring(BARREL, sparks(generator, n, 420 * (0.5 + 0.5 * around(n, 14)), 0.4), wrap=True)
    belt = cloud(generator, n, lambda t, f: bump(f, 700, 0.9), wrap=True, speckle=0.3) * (0.8 + 0.2 * around(n, 14, 0.2))
    motor = harmonics(98.0, n, [1, 0.9, 0.7, 0.6, 0.45, 0.35, 0.25, 0.2, 0.15]) * (0.85 + 0.15 * around(n, 28))
    return mix((belt, 0), (motor, -3), (slats, -4), (rollers, -8))


def water(generator, n, brightness=1.0, bubbles=26.0, speckle=0.8):
    """Running water: a shimmering rush plus many small air bubbles."""
    rush = cloud(
        generator,
        n,
        lambda t, f: bump(f, 900 * brightness, 1.1) + 0.45 * bump(f, 3000 * brightness, 0.8),
        wrap=True,
        speckle=speckle,
    )
    out = np.zeros(n)
    for _ in range(int(bubbles * n / 48000)):
        radius = np.exp(generator.uniform(np.log(1.3), np.log(6.5)))
        place(out, bubble(radius, 0.12, generator.uniform(0.05, 0.3)), generator.uniform(0, n / 48000), 6 * np.log2(radius / 6), wrap=True)
    return mix((rush, 0), (out, -7))


@loop("water_flow", loudness=-27, centroid=(500, 2800), crest=(8, 22))
def water_flow(generator, take):
    return water(generator, count(4.0))


@loop("windmill", loudness=-28, centroid=(150, 1500), crest=(10, 28))
def windmill(generator, take):
    seconds = 6.0
    n = count(seconds)
    creak = np.zeros(n)
    for at, long, low, high, db in ((0.4, 0.9, 10, 26, 0), (2.1, 0.7, 22, 11, -4), (3.5, 1.0, 9, 24, -1), (5.1, 0.6, 20, 13, -6)):
        m = count(long)
        jerks = stick_slip(generator, m, np.linspace(low, high, m) + 2 * wobble(generator, m, 6))
        place(creak, ring(DOOR.pitched(0.62), jerks * np.sin(np.pi * np.arange(m) / m) ** 0.6), at, db, wrap=True)
    sails = np.zeros(n)
    for k in range(4):  # one turn of the wheel: four sails go past
        m = count(1.1)
        flap = cloud(generator, m, lambda t, f: bump(f, 420 + 500 * np.exp(-(((t - 0.45) / 0.2) ** 2)), 0.9) * np.sin(np.pi * np.clip(t / 1.1, 0, 1)) ** 2, speckle=0.4)
        place(sails, flap * (1 + 0.5 * wobble(generator, m, 17)), k * seconds / 4 + 0.2, -2 * (k % 2), wrap=True)
    air = noise(generator, n, -5, 120, 1800) * (1 + 0.3 * wobble(generator, n, 1.5))
    return room(mix((sails, 0), (creak, -4), (air, -8)), -19, 0.3, 1.5, wrap=True)


@loop("clockwork", loudness=-27, centroid=(700, 4500), crest=(12, 32))
def clockwork(generator, take):
    n = count(3.0)
    out = np.zeros(n)
    for k in range(12):
        body, db = (LATCH.pitched(0.95), 0) if k % 2 == 0 else (LATCH.pitched(0.78), -2)
        place(out, impact(generator, body, 0.2, 0.12, -30, -6), k * 0.25, db, wrap=True)
        place(out, impact(generator, PLANK.pitched(1.5), 0.3, 0.1, -30, -16), k * 0.25 + 0.012, db - 8, wrap=True)
    gears = np.zeros(n)
    for k in range(66):
        place(gears, tick(generator, 2000, 0.005), k * 3.0 / 66, -3 * (k % 3), wrap=True)
    whir = eq(noise(generator, n, 0, 1500, 5000), "peak", 2600, 2.0, 6, wrap=True) * (0.6 + 0.4 * around(n, 66))
    return room(mix((out, 0), (gears, -19), (whir, -26)), -21, 0.15, wrap=True)


@loop("charge", loudness=-25.5, centroid=(200, 1500), crest=(6, 20))
def charge(generator, take):
    n = count(2.0)
    flutter = 0.55 + 0.45 * around(n, 28)
    rubber = harmonics(147.0, n, [1, 0.6, 0.5, 0.35, 0.3, 0.2, 0.15, 0.1]) + harmonics(147.5, n, [0.6, 0.5, 0.3, 0.3, 0.2])
    stretch = cloud(generator, n, lambda t, f: bump(f, 700, 0.6), wrap=True, speckle=0.3) * flutter
    creak = ring(ROPE.pitched(1.5), _pulses(n, 56, generator, 0.1, 0.6), wrap=True)
    return mix((eq(rubber, "low", 1400, wrap=True) * flutter, 0), (stretch, -9), (creak, -5))
