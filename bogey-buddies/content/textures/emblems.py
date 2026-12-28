"""One round, stitched felt badge for every course."""

import numpy as np
from shapely import affinity

from .ink import (
    arc, around, box, curve, disc, ellipse, line, move, polygon, scale, shrink_picture, smooth, soften, star, turn,
)  # fmt: skip
from .relief import Relief

PIXELS = 512
_FINE = 2
INSIDE = disc(0, 0, 42)  # the picture; the border lies on its rim
SEWN = disc(0, 0, 38.5)  # stitches end before the border

EMBLEMS = {}


def emblem(border):
    """Decorator: a function that lays the pieces of one badge onto a round cloth."""

    def register(function):
        EMBLEMS[function.__name__] = (function, border)
        return function

    return register


def mirrored(side, corner=0):
    """A shape that is the same left and right, from the soft curve of its left side (top to bottom)."""
    points = smooth(side)
    return polygon(*points, *(points[::-1] * (-1, 1)), corner=corner)


def hill(r, x, y, width, height, color, level, thread):
    ground = ellipse(x, y, width, height) & INSIDE
    r.felt(ground, color, level)
    r.hem(ellipse(x, y, width, height), inside=SEWN, color=thread)


@emblem("E4572E")
def clover(r):
    r.felt(disc(0, 0, 45), "7CCBF7", 0)
    rays = around(polygon((-3.2, 11), (3.2, 11), (0, 20), corner=0.8), 10)
    r.felt(move(rays, 22, 21) & INSIDE, "FF9F2E", 0.6, thick=0.9)
    r.button(22, 21, 11, "FFCA3A", 1.2)
    hill(r, -24, -34, 40, 25, "4E9A3B", 0.8, "BFE59F")
    hill(r, 20, -43, 46, 28, "74C259", 1.9, "E6F7CF")
    r.felt(curve((-3, 0), (1, -16), (9, -31), width=(4.4, 6)), "2F7A3A", 3.0)
    leaf = mirrored([(0, 0.5), (-5, 7), (-12.5, 17), (-10.5, 25.5), (-4, 26), (0, 21.5)], corner=1)
    for i in range(4):
        petal = move(turn(leaf, 45 + 90 * i + 6), -4, 3)
        r.felt(petal, "43A047" if i % 2 else "4DB151", 3.2 + 0.25 * i, thick=1.8, edge=2.2, puff=1.4)
        r.hem(petal, inset=2.5, length=2.8, gap=2.0, width=1.25, color="D9F5C4")
    r.button(-4, 3, 4.6, "FFF3DC", 6.2)


def pine(r, x, y, size, color, level, thread):
    r.felt(move(box(0, 2, 7 * size, 12 * size, 1), x, y), "9A6238", level)
    for i, (bottom, half, high) in enumerate(((7, 19, 22), (19, 15.5, 19), (30, 12, 18))):
        tier = [(0, bottom + high), (-half * 0.45, bottom + high * 0.45), (-half, bottom + 1.5), (0, bottom - 2.5)]
        shape = move(scale(mirrored(tier, corner=2), size), x, y)
        lift = level + 0.9 + 1.1 * i
        r.felt(shape, color, lift, thick=1.6, edge=1.6, puff=0.6)
        if thread:
            low = line((-half * size * 0.62 + x, y + (bottom + 2.6) * size), (x, y + (bottom + 0.4) * size),
                       (half * size * 0.62 + x, y + (bottom + 2.6) * size), width=0.1).centroid  # fmt: skip
            del low
            side = [(-half * 0.66, bottom + 4.4), (0, bottom + 1.6), (half * 0.66, bottom + 4.4)]
            r.seam(affinity.translate(affinity.scale(LINE(smooth(side)), size, size, origin=(0, 0)), x, y),
                   length=2.8, gap=2.0, width=1.25, color=thread)  # fmt: skip


@emblem("E8465A")
def frost(r):
    pass


def draw(name):
    """(alpha, colour) of a badge at its final size."""
    function, border = EMBLEMS[name]
    relief = Relief(PIXELS * _FINE, PIXELS * _FINE, seed=11)
    function(relief)
    relief.rope(45, 8, border, 2.4)
    relief.alpha = np.where(np.hypot(relief.x, relief.y) > 45, np.minimum(relief.alpha, relief.alpha), relief.alpha)
    return shrink_picture(*relief.lit(), _FINE)
