"""Small pictures for particles, beams and backgrounds: white, so that the game can give them any colour."""

import numpy as np
from scipy import ndimage

from .fields import smoothstep
from .ink import (
    BOARD, Picture, arc, around, box, curve, disc, ellipse, line, mask, move, paint_white, polygon, scale, shrink_picture,
    smooth, soften, star, turn,
)  # fmt: skip

SPRITES = {}
_FINE = 4  # painted this many times larger


def sprite(name, pixels=128):
    """Decorator for a function that gets the size to paint in and returns (alpha, value)."""

    def register(function):
        SPRITES[name] = (function, pixels)
        return function

    return register


def cutout(name, pixels=128):
    """Decorator for a function that fills a Picture, as for the icons."""

    def register(function):
        def paint(n):
            picture = Picture()
            function(picture)
            return paint_white(picture, n)

        SPRITES[name] = (paint, pixels)
        return function

    return register


def board(n):
    """Coordinates of all pixels on the board, y upwards."""
    line_ = ((np.arange(n) + 0.5) / n - 0.5) * BOARD
    return np.meshgrid(line_.astype(np.float32), -line_.astype(np.float32))


def plain(alpha):
    return alpha, np.ones_like(alpha)


# Particles --------------------------------------------------------------------------------------------------------


@sprite("sprite_dot")
def dot(n):
    x, y = board(n)
    return plain(np.clip(1 - np.hypot(x, y) / 47, 0, 1) ** 1.7)


@cutout("sprite_star")
def star_(p):
    p.add(star(0, -2, 47, 24, corner=6), "")


@sprite("sprite_spark")
def spark(n):
    """A four-pointed glint with a glow in the middle."""
    x, y = board(n)
    long = (np.abs(x) ** 0.55 + np.abs(y) ** 0.55) / 47**0.55
    a, b = (x + y) / np.sqrt(2), (x - y) / np.sqrt(2)
    short = (np.abs(a) ** 0.55 + np.abs(b) ** 0.55) / 25**0.55
    glow = np.exp(-((np.hypot(x, y) / 13) ** 2))
    return plain(np.clip(smoothstep(1, 0.72, long) + smoothstep(1, 0.7, short) + 0.8 * glow, 0, 1))


@sprite("sprite_ring")
def ring_(n):
    """A soft shock wave: sharp outside, fading inwards."""
    x, y = board(n)
    away = np.hypot(x, y)
    return plain(np.where(away > 41, smoothstep(47, 41, away), np.exp(-(((41 - away) / 7.5) ** 2))))


@sprite("sprite_puff")
def puff(n):
    """A cloud of cotton wool, shaded softly from below."""
    x, y = board(n)
    lobes = (
        (0, -3, 27),
        (-22, -8, 19),
        (22, -9, 18),
        (-13, 15, 20),
        (13, 16, 18),
        (-3, -20, 18),
        (26, 7, 13),
        (-28, 7, 12),
    )
    bulge = [np.sqrt(np.clip(r * r - (x - cx) ** 2 - (y - cy) ** 2, 0, None)) for cx, cy, r in lobes]
    height = ndimage.gaussian_filter(np.max(bulge, axis=0), n * 0.034)
    slope = np.gradient(height, axis=0) * (n / BOARD)
    alpha = ndimage.gaussian_filter((np.max(bulge, axis=0) > 0).astype(np.float32), n * 0.012)
    return smoothstep(0.1, 0.9, alpha), np.clip(0.95 + 0.13 * slope - 0.0016 * (30 - height), 0.72, 1)


@cutout("sprite_confetti")
def confetti(p):
    """A strip of paper with a twist: the middle shows its back."""
    left, right = smooth([(-14, 44), (-20, 18), (-8, -8), (-16, -44)]), smooth([(12, 44), (8, 18), (18, -8), (12, -44)])
    strip = polygon(*left, *right[::-1], corner=1.5)
    p.add(strip, "")
    p.mark(strip & polygon((-60, 17), (60, 25), (60, -3), (-60, -11)), "", 0.74)


@cutout("sprite_flake")
def flake(p):
    arm = (
        line((0, 0), (0, 42), width=5.5)
        | line((-13, 36), (0, 23), (13, 36), width=5)
        | line((-9, 21), (0, 12), (9, 21), width=4.5)
    )
    p.add(around(arm, 6) | disc(0, 0, 8), "")


@cutout("sprite_leaf")
def leaf(p):
    side = smooth([(0, 46), (-15, 30), (-24, 6), (-17, -16), (0, -30)])
    whole = polygon(*side, *(side[::-1] * (-1, 1)), corner=2) | curve((0, -26), (1, -38), (6, -47), width=(6, 4.5))
    veins = curve((0, 30), (0, 0), (0, -30), width=(1.5, 4))
    for y in (14, 0, -13):
        veins |= line((0, y - 7), (-12, y + 3), width=2.4) | line((0, y - 7), (12, y + 3), width=2.4)
    p.add(turn(whole, -32), "")
    p.mark(turn(veins, -32), "", 0.66)


@sprite("sprite_petal")
def petal(n):
    """A blossom petal: a small notch at the tip, darker towards its root."""
    side = smooth([(0, -45), (-19, -20), (-29, 12), (-22, 36), (-9, 41), (0, 30)])
    alpha = mask(turn(polygon(*side, *(side[::-1] * (-1, 1)), corner=2), -20), n)
    x, y = board(n)
    a = np.radians(-20)
    along, across = -x * np.sin(a) + y * np.cos(a), x * np.cos(a) + y * np.sin(a)
    fold = np.exp(-((across / 3.5) ** 2)) * smoothstep(-45, -10, along) * smoothstep(34, 0, along)
    return alpha, 0.78 + 0.22 * smoothstep(-46, 6, along) - 0.1 * fold


@cutout("sprite_droplet")
def droplet(p):
    side = smooth([(0, 47), (-10, 24), (-25, 2), (-29, -18), (-18, -38), (0, -45)])
    p.add(polygon(*side, *(side[::-1] * (-1, 1)), corner=2), "", 0.86)
    p.mark(arc(0, -16, 19, 6, 185, 245), "", 1.0)


@cutout("sprite_heart")
def heart(p):
    side = smooth([(0, 24), (-12, 37), (-31, 36), (-42, 18), (-34, -7), (0, -42)])
    p.add(polygon(*side, *(side[::-1] * (-1, 1)), corner=4), "")


@cutout("sprite_note")
def note(p):
    flag = polygon(
        *smooth([(8, 45), (14, 31), (30, 20), (30, -2)]), *smooth([(30, -2), (24, 11), (12, 14), (8, 14)])[1:], corner=2
    )
    p.add(soften(ellipse(-9, -30, 20, 15, 20) | line((8, 41), (8, -27), width=9) | flag, 1.5), "")


@cutout("sprite_flame")
def flame(p):
    """Two tones: the tint colours the outside, the heart stays brighter."""
    outside = [
        (6, 48),
        (17, 27),
        (31, 9),
        (30, -19),
        (14, -42),
        (-10, -44),
        (-29, -26),
        (-29, -1),
        (-17, 13),
        (-12, 29),
        (-1, 24),
    ]
    inside = [(2, 14), (13, -4), (15, -22), (5, -36), (-9, -35), (-16, -20), (-9, -6)]
    p.add(soften(polygon(*smooth(outside + outside[:1])), 2), "", 0.76)
    p.mark(soften(polygon(*smooth(inside + inside[:1])), 2), "", 1.0)


@cutout("sprite_swirl")
def swirl(p):
    angle = np.linspace(0, 3.6 * np.pi, 26)
    reach = 4 + 36 * (angle / angle[-1]) ** 0.85
    p.add(curve(*zip(reach * np.cos(angle), reach * np.sin(angle)), width=(11, 3)), "")


@sprite("sprite_bubble")
def bubble(n):
    """Clear in the middle, bright at the rim, with two reflections."""
    x, y = board(n)
    away = np.hypot(x, y) / 45
    edge = smoothstep(1.0, 0.96, away)
    film = 0.1 + 0.75 * np.clip(away, 0, 1) ** 7
    shine = ndimage.gaussian_filter(mask(arc(0, 0, 32, 8, 112, 158) | disc(26, -24, 4), n), n * 0.006)
    return plain(np.maximum(film, 0.95 * shine) * edge)


@cutout("sprite_feather")
def feather(p):
    left, right = (
        smooth([(6, 47), (-14, 32), (-21, 6), (-14, -18), (-3, -30)]),
        smooth([(6, 47), (18, 28), (16, 0), (8, -20), (-3, -30)]),
    )
    vane = polygon(*left, *right[::-1], corner=1)
    for x, y, dx, dy in ((-24, 4, 17, 9), (-19, -14, 14, 10), (23, 10, -15, 9), (18, -10, -14, 10)):
        vane -= polygon((x, y + 3.2), (x + dx, y + dy), (x, y - 3.2))
    p.add(soften(vane, 0.8) | curve((-3, -26), (-7, -37), (-15, -47), width=(5, 4)), "")
    p.mark(curve((7, 38), (2, 10), (-3, -28), width=(1.5, 4)), "", 0.64)


@cutout("sprite_lightning")
def lightning(p):
    p.add(polygon((10, 48), (-23, -5), (-3, -5), (-13, -48), (25, 11), (5, 11), (24, 48), corner=2.5), "")


@cutout("sprite_goo")
def goo(p):
    blob = disc(0, 0, 25)
    for angle, reach, size in ((15, 30, 13), (80, 31, 11), (140, 30, 14), (205, 31, 10), (262, 32, 13), (320, 29, 11)):
        x, y = reach * np.cos(np.radians(angle)), reach * np.sin(np.radians(angle))
        blob |= line((0, 0), (x, y), width=size * 1.5) | disc(x, y, size)
    p.add(soften(blob, 6), "", 0.84)
    p.mark(arc(0, 1, 22, 7.5, 108, 160), "", 1.0)


# Beams: the picture repeats upwards, the arrow points up ----------------------------------------------------------


@sprite("beam_arrow")
def beam_arrow(n):
    chevron = polygon((-43, -30), (0, 8), (43, -30), (43, -4), (0, 34), (-43, -4), corner=5)
    shape = move(chevron, 0, -2)
    glow = ndimage.gaussian_filter(np.tile(mask(shape, n), (3, 1)), n * 0.035)[n : 2 * n]
    return plain(np.maximum(mask(shape, n), 0.45 * glow))


@sprite("beam_dash")
def beam_dash(n):
    return plain(mask(line((0, -18), (0, 18), width=26), n))


# Patterns: repeat in both directions ------------------------------------------------------------------------------


def repeated(*shapes):
    """The shapes and their copies in the neighbouring tiles."""
    copies = [move(s, dx * BOARD, dy * BOARD) for s in shapes for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
    whole = copies[0]
    for copy in copies[1:]:
        whole |= copy
    return whole & box(0, 0, BOARD + 2, BOARD + 2)


@sprite("pattern_stars", 256)
def pattern_stars(n):
    big, small = star(0, 0, 14, 7, corner=1.8), star(0, 0, 8, 4, corner=1)
    places = ((-25, 25, 12, big), (25, -25, -9, big), (27, 28, 20, small), (-26, -23, -14, small))
    dots = [disc(x, y, 2.2) for x, y in ((0, 6), (2, -44), (-48, 0))]
    return plain(mask(repeated(*(move(turn(s, a), x, y) for x, y, a, s in places), *dots), n))


def clover(size):
    side = smooth([(0, 0), (-6, 9), (-13, 20), (-9, 28), (-2, 25), (0, 22)])
    leaf_ = polygon(*side, *(side[::-1] * (-1, 1)), corner=0.8)
    shape = around(leaf_, 4, 45) | curve((0, 0), (3, -16), (11, -31), width=(4, 5))
    return scale(shape, size / 30)


@sprite("pattern_clover", 256)
def pattern_clover(n):
    places = ((-25, 25, 14, 17), (25, -25, -20, 17), (26, 26, 40, 9), (-25, -25, -35, 9))
    return plain(mask(repeated(*(move(turn(clover(size), a), x, y) for x, y, a, size in places)), n))


@sprite("pattern_dots", 256)
def pattern_dots(n):
    places = ((-25, -25), (25, 25), (-25, 25), (25, -25), (0, 0), (50, 50), (0, 50), (50, 0))
    return plain(mask(repeated(*(disc(x, y, 7.5) for x, y in places)), n))


def paint_sprite(name):
    """(alpha, colour) of one sprite at its final size."""
    function, pixels = SPRITES[name]
    alpha, value = function(pixels * _FINE)
    return shrink_picture(np.clip(alpha, 0, 1), value, _FINE)
