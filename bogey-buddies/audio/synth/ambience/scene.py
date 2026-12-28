"""What all places share: air that moves, and small events scattered over a circle of time so that nothing repeats audibly."""

import numpy as np

from ..dsp import SR, bump, cloud, count, level, noise, pan, place, sweep, wobble

SECONDS = 48.0


def mix(*parts):
    """Adds layers, each at a level in dB measured on its average loudness. Stereo in, stereo out."""
    return sum(sound / level(sound) * 10 ** (db / 20) for sound, db in parts)


def swell(generator, n, rate):
    """A slow random curve between about -2 and 2 that ends where it began. rate is in changes per second."""
    return wobble(generator, n, rate, smooth=3)


def blended(left, right, shared=0.3):
    """Two independent sides with something in common, as everywhere outside a laboratory."""
    return np.stack([left + shared * right, right + shared * left], 1)


def air(generator, n, centre, octaves, gusts, stretch=0.5, depth=2.5, speckle=0.0):
    """
    Wind in stereo. gusts is a curve from swell(): stronger wind is louder (depth in dB) and brighter (stretch in
    octaves). Both ears hear their own noise, and the gust arrives a moment later on the right. Keep it more than
    an octave wide: narrow noise sounds like an organ pipe, not like wind.
    """
    seconds = np.arange(n) / SR

    def side(late):
        force = np.interp((seconds - late) % seconds[-1], seconds, gusts)

        def shape(t, f):
            now = np.interp(t, seconds, force)
            return bump(f, centre * 2 ** (stretch * now), octaves) * 10 ** (depth * now / 20)

        return cloud(generator, n, shape, wrap=True, speckle=speckle)

    return blended(side(0.0), side(0.35))


def howling(generator, n, pitch, gusts, narrow=20.0, bend=0.45):
    """The wind finds a gap and hums a wavering note around pitch (Hz); stronger gusts push it up."""

    def side(late):
        force = np.roll(gusts, count(late))
        tone = sweep(np.tile(noise(generator, n), 2), "band", np.tile(pitch * 2 ** (bend * force), 2), narrow)[n:]
        return tone * 10 ** (0.35 * force)

    return blended(side(0.0), side(0.5), 0.5)


def rumble(generator, n, low, high, slope=-6):
    """A dark bed that is mostly the same in both ears."""
    middle = noise(generator, n, slope, low, high)
    return np.stack([middle + 0.5 * noise(generator, n, slope, low, high) for _ in range(2)], 1)


def scattered(generator, amount, closest, seconds=SECONDS):
    """Random moments on the circle that keep at least `closest` seconds between each other."""
    gaps = generator.exponential(1.0, amount)
    gaps = closest + gaps / gaps.sum() * (seconds - amount * closest)
    return (generator.uniform(0, seconds) + np.cumsum(gaps)) % seconds


def put(canvas, sound, at, side=0.0, db=0.0):
    """Adds one event to a stereo canvas; side runs from -1 (left) to 1 (right). Its end may wrap into the start."""
    place(canvas, pan(sound, side) if sound.ndim == 1 else sound, at % SECONDS, db, wrap=True)


def empty():
    return np.zeros((count(SECONDS), 2))
