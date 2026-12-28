"""
Little people without a single recording: a buzzing tone (the vocal cords) shaped by the resonances of a mouth
(formants). One voice alone sounds like a toy, which is fine for a toy world; many together sound like a crowd.
"""

import numpy as np

from ..dsp import SR, cloud, count, fade, pan, phase, place, times, unit, wobble

# The first four resonances of the mouth in Hz for each vowel sound.
VOWELS = {
    "i": (310, 2250, 2950, 3650),
    "e": (560, 1900, 2600, 3600),
    "a": (800, 1280, 2600, 3600),
    "aw": (610, 940, 2600, 3500),
    "o": (460, 820, 2500, 3400),
    "u": (340, 860, 2350, 3300),
    "uh": (560, 1300, 2500, 3500),
    "m": (260, 1050, 2200, 3200),
}
BANDWIDTHS = (90, 110, 170, 250)


def _mouth(f, formants):
    """How strongly a mouth with these resonances lets the frequencies f through."""
    out = 1.0
    for centre, width in zip(formants, BANDWIDTHS):
        out = out * centre**2 / np.sqrt((centre**2 - f**2) ** 2 + (width * 1.3 * f) ** 2)
    return out


def voice(generator, seconds, pitch, vowels, size=1.0, effort=0.6, breath=0.15):
    """
    One person. pitch is a curve of (seconds, Hz), vowels a curve of (seconds, vowel name). size above 1 is a
    smaller head (a child), effort 0..1 goes from a murmur to a shout, breath is how airy the voice is.
    """
    n = count(seconds)
    t = times(n)
    at, f0 = zip(*pitch)
    f0 = np.exp(np.interp(t, at, np.log(f0)))
    f0 = f0 * (1 + 0.012 * np.sin(2 * np.pi * generator.uniform(4.8, 6.2) * t + generator.uniform(0, 6)))
    f0 = f0 * (1 + 0.02 * wobble(generator, n, 7) + (0.005 + 0.02 * effort) * wobble(generator, n, 45))
    # The mouth moves slowly, so its shape is worked out every 10 ms and drawn as lines in between.
    grid = np.arange(0, n + 480, 480)
    when, names = zip(*vowels)
    formants = [np.interp(grid / SR, when, [VOWELS[name][k] * size for name in names]) for k in range(4)]
    coarse = np.interp(grid / SR, t, f0)
    base = phase(f0, n)
    twice, before, now = 2 * np.cos(base), np.zeros(n), np.sin(base)
    out = np.zeros(n)
    for k in range(1, int(7000 / f0.min()) + 1):
        f = k * coarse
        # Shouting presses the vocal cords together harder, which mostly shows as more sound above 2 kHz.
        amount = _mouth(f, formants) * k ** (-1.9 + 1.4 * effort) * (1 + (f / 2200) ** 2) ** 0.7 * np.clip((8000 - f) / 2000, 0, 1)
        out += np.interp(np.arange(n), grid, amount) * now
        before, now = now, twice * now - before  # sine of the next overtone, without calling sin again
    rough = 1 + effort * wobble(generator, n, 80)

    def airy(moment, f):
        shape = [np.interp(moment, grid / SR, track) for track in formants]
        return _mouth(f, shape) * np.clip(f / 1500, 0, 1)

    return unit(out) * rough + breath * unit(cloud(generator, n, airy))


def crowd(generator, seconds, people, make, late=0.12, width=0.9):
    """
    Many people at once, in stereo. make(k) returns the samples of person k; late is how much their timing differs.
    Whoever stands further away is quieter.
    """
    out = np.zeros((count(seconds), 2))
    for k in range(people):
        sound = fade(make(k), 0.02, 0.08)
        start = abs(generator.normal(0, late))
        place(out, pan(sound, generator.uniform(-width, width)), start, generator.uniform(-12, 0))
    return out
