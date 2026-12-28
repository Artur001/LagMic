"""One round, stitched felt badge for every course."""

import numpy as np
from shapely.geometry import LineString

from .ink import (
    INK, arc, around, box, curve, disc, ellipse, move, polygon, scale, shrink_picture, smooth, star, turn,
)  # fmt: skip
from .relief import Relief

PIXELS = 512
_FINE = 2
INSIDE = disc(0, 0, 42)  # the picture; the border lies on its rim
SEWN = disc(0, 0, 38.5)  # stitches end before the border

EMBLEMS = {}


def emblem(border, stripe=None):
    """Decorator: a function that lays the pieces of one badge onto a round cloth. `border` colours the thread rim."""

    def register(function):
        EMBLEMS[function.__name__] = (function, border, stripe)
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


def twinkle(r, x, y, size, color="FFF3DC"):
    """A star sewn with three crossed stitches."""
    for angle in (0, 60, 120):
        step = size * np.array([np.cos(np.radians(angle + 30)), np.sin(np.radians(angle + 30))])
        r.stitch((x, y) - step, (x, y) + step, 0.42 * size, color)


def pine(r, x, y, size, color, thread, level):
    r.felt(move(box(0, 2, 7 * size, 14 * size, 1), x, y), "9A6238", level)
    for i, (bottom, half, high) in enumerate(((7, 19, 22), (19, 15.5, 19), (30, 12, 18))):
        side = [(0, bottom + high), (-half * 0.45, bottom + high * 0.45), (-half, bottom + 1.5), (0, bottom - 2.5)]
        r.felt(move(scale(mirrored(side, corner=2), size), x, y), color, level + 0.9 + 1.1 * i, edge=1.6, puff=0.6)
        rim = smooth([(-half * 0.7, bottom + 5.2), (0, bottom + 1.8), (half * 0.7, bottom + 5.2)])
        r.seam(LineString(rim * size + (x, y)), length=2.8, gap=2.0, width=1.3, color=thread)


@emblem("E8465A", stripe="FFF6EA")
def frost(r):
    r.felt(disc(0, 0, 45), "2F639B", 0)
    for x, y, size in ((-9, 35, 2.6), (24, 32, 3.0), (-32, 14, 2.4), (34, 13, 2.2)):
        twinkle(r, x, y, size, "DDF3FF")
    pine(r, -27, -27, 0.86, "3A8A66", "D8F2E4", 0.8)
    pine(r, 29, -25, 0.7, "2F7558", "D8F2E4", 0.8)
    hill(r, 0, -52, 60, 27, "D5E8FA", 3.2, "8FBBE0")
    snow = "FBFDFF"
    r.felt(disc(1, -21, 18.5), snow, 4.6, thick=2.2, edge=3.5, puff=4.0)
    r.felt(disc(0, 6, 16.5), snow, 6.2, thick=2.2, edge=3.5, puff=4.0)
    # Scarf: one end hangs down over the belly.
    r.felt(curve((6, -8), (9, -16), (8, -25), width=(7, 8.5)), "D93A50", 11.0, puff=0.6)
    r.felt(curve((-14, -5), (-7, -9.5), (1, -10.5), (8, -9.5), (14.5, -5), width=7), "E8465A", 11.6, puff=0.8)
    r.seam(LineString(smooth([(-13, -5), (-7, -9.5), (1, -10.5), (8, -9.5), (13, -5.6)])), width=1.4, gap=2)
    r.button(-4, -20, 2.7, "35566F", 10.6)
    r.button(-3, -29, 2.7, "35566F", 10.2)
    # Woolly hat
    dome = polygon(*smooth([(-14.5, 13), (-13.5, 23), (-6, 31), (5, 32), (13, 25), (15, 14)]), corner=1)
    r.felt(dome, "E8465A", 11.2, thick=1.8, edge=2.5, puff=2.2)
    for x in (-7.5, 0.5, 8.5):
        r.seam(LineString([(x * 1.05, 18.5), (x * 0.62 + 0.2, 28.8)]), length=3, gap=1.7, width=1.6)
    r.felt(turn(box(0.3, 14.5, 33, 7.5, 3.6), 2), "FFF3DC", 13.4, puff=1.2, edge=2)
    r.felt(disc(1.5, 33.5, 5.4), "FFF3DC", 12.6, puff=2.6, edge=2.5, fuzz=2.2)
    # Face
    for side in (-1, 1):
        r.blush(9.2 * side, 2.0, 3.6, "FF9AA5")
        r.paint(ellipse(5.4 * side, 6.6, 1.9, 2.6), INK, 0.8)
        r.paint(disc(5.4 * side - 0.6, 7.7, 0.75), "FFFFFF")
    r.paint(arc(0, 1.4, 6.0, 1.5, 215, 325), INK)
    r.felt(polygon((-1.2, 6), (0.6, 1.9), (13, 1.2), corner=0.8), "FF8B3D", 12.4, thick=1.4, puff=0.6)


@emblem("F2B134")
def cove(r):
    r.felt(disc(0, 0, 45), "FF9478", 0)
    r.felt(disc(-17, 5, 19), "FFD25E", 0.8, puff=0.8)
    r.hem(disc(-17, 5, 19), inset=2.4, color="FFF3DC")
    r.felt(move(CLOUD, 26, 25), "FFF3DC", 0.9, puff=0.8)
    hill(r, 0, -38, 62, 26, "1B8C8A", 1.6, "7FDCCB")
    # Ship
    r.felt(box(2, 9, 3.6, 58, 1.4), "8A5630", 3.0, puff=0.5)
    r.felt(polygon((3, 38), (3, 29), (18, 33), corner=1), "1E3A5F", 3.6)
    sail = polygon(*smooth([(-14, 27), (-17.5, 15), (-15, 1)]), *smooth([(-15, 1), (2, -3), (21, 0)]),
                   *smooth([(21, 0), (23.5, 13), (17, 27)]), corner=1.2)  # fmt: skip
    r.felt(sail, "FFF6E4", 4.8, thick=1.8, edge=2.5, puff=2.6)
    for low, high in ((19.5, 25.5), (5, 11.5)):
        r.paint(sail & polygon((-30, low), (3, low - 3), (32, low), (32, high), (3, high - 3), (-30, high)), "E8485A")
    r.hem(sail, inset=2.0, length=2.8, gap=2.0, width=1.25, color="F2B134")
    hull = polygon(*smooth([(-31, -4), (-26, -17), (-15, -26)]), *smooth([(20, -26), (29, -17), (34, -1)]),
                   *smooth([(34, -1), (18, -9), (-10, -10), (-31, -4)]), corner=1.6)  # fmt: skip
    r.felt(hull, "B06F36", 7.4, thick=1.8, edge=2, puff=1.6)
    r.hem(hull, inset=2.4, length=3, gap=2.2, width=1.35)
    for x in (-13, 2, 17):
        r.button(x, -17, 3.6, "F2B134", 10.4)
    # Waves in front, scalloped like lace
    for y, color, thread, level, shift in ((-25, "2FB5AB", "C8F7EC", 11.0, 0), (-32, "14737C", "8FE6D6", 12.4, 7)):
        crests = [disc(x + shift, y - 1.5, 7.6) for x in range(-56, 57, 14)]
        wave = box(0, y - 20, 110, 38)
        for crest in crests:
            wave |= crest
        r.felt(wave & INSIDE, color, level, edge=1.5, puff=0.6)
        r.hem(wave, inside=SEWN, color=thread, length=2.8, gap=2.0)


CLOUD = ellipse(0, 0, 11, 4) | disc(-4, 3, 4.6) | disc(3.5, 3.6, 5.6)


def bat(r, x, y, size, level):
    wing = [(0, 5), (1.6, 7.5), (2.4, 4), (9, 8), (17, 5), (13.5, 2.5), (12.5, -2), (8, 0), (5, -3.5), (0, -5.5)]
    shape = polygon(*wing, *[(-a, b) for a, b in wing[::-1]], corner=0.5)
    r.felt(move(turn(scale(shape, size), 10), x, y), "1F1840", level)


@emblem("8F5FD6")
def manor(r):
    r.felt(disc(0, 0, 45), "4D3E94", 0)
    r.felt(disc(17, 18, 19), "FFE7A3", 0.8, puff=0.8)
    r.hem(disc(17, 18, 19), inset=2.4, color="F0B95C")
    for x, y, size in ((-10, 36, 2.4), (-35, 6, 2.0)):
        twinkle(r, x, y, size)
    bat(r, 17, 27, 0.66, 2.8)
    # The old house on its hill
    house = box(-25, 0, 17, 32) | box(-15, -6, 12, 22) | polygon((-36, 15), (-25, 31), (-14, 15), corner=0.8)
    house |= polygon((-23, 4), (-14.5, 14), (-6, 4), corner=0.8)
    r.felt(house, "261C55", 1.6)
    for x, y in ((-25, 9), (-29, -3)):
        r.felt(box(x, y, 4.6, 6.4, 1.6), "FFB84D", 2.2, thick=0.8)
    hill(r, -10, -46, 58, 30, "4F8A66", 2.8, "B9E8C6")
    # The ghost
    body = polygon(*smooth([(-16, -31), (-17.5, -12), (-15, 6), (-8, 16), (1, 19), (10, 16), (17, 6), (19, -12),
                            (18, -30)]), *smooth([(18, -30), (13.5, -34), (9, -29), (5, -34), (1, -29), (-3.5, -34),
                            (-8, -29), (-12, -34), (-16, -31)]), corner=1)  # fmt: skip
    ghost = turn(body, 6)
    r.felt(curve((14, -5), (24, -4), (27, 6), width=(9, 7.5)), "E4FBF0", 4.2, puff=1.5)
    r.felt(ghost, "F1FFF8", 5.0, thick=2.2, edge=3, puff=3.4)
    r.hem(ghost, inset=2.2, length=2.8, gap=2.0, width=1.25, color="7ADBB2")
    r.felt(curve((-13, -8), (-21, -13), (-25, -9), width=(8, 7)), "F1FFF8", 7.0, puff=1.5)
    r.face(0.5, -1, 19, 0.1)
    # A pumpkin at its feet
    for dx, color in ((-5.5, "F07A2B"), (5.5, "F07A2B"), (0, "FF9445")):
        r.felt(ellipse(22 + dx, -24, 6.3, 8.4), color, 10.5 + (dx == 0), puff=2.0, edge=2)
    r.felt(curve((22, -16.5), (22.4, -12.8), (25.5, -11), width=(3.8, 2.8)), "3F7D52", 13.5)
    for dx in (-4, 4):
        r.paint(move(polygon((-2.1, -1.6), (2.1, -1.6), (0, 2.2), corner=0.3), 22 + dx, -21.8), INK)
    r.paint(polygon(*smooth([(15.5, -25.6), (22, -27.8), (28.5, -25.6)]),
                    *smooth([(28.5, -25.6), (22, -31), (15.5, -25.6)])), INK)  # fmt: skip


@emblem("27C4EA")
def nebula(r):
    r.felt(disc(0, 0, 45), "272A6B", 0)
    for x, y, size in ((-8, 35, 2.4), (-36, -8, 2.2), (14, -34, 2.2), (36, 2, 2.6), (-14, -22, 1.8)):
        twinkle(r, x, y, size)
    # Planet: the ring passes behind it and in front of it
    ring_ = move(turn(ellipse(0, 0, 21, 6.5) - ellipse(0, 0, 15.5, 3.4), 20), -19, 15)
    r.felt(ring_, "FFE08A", 0.8)
    r.felt(disc(-19, 15, 12.5), "FF9A3D", 1.8, thick=2, edge=3, puff=2.5)
    r.paint(disc(-19, 15, 12.5) & move(turn(box(0, 6, 40, 3.6) | box(0, -7, 40, 3), 20), -19, 15), "FF7A4D")
    front = ring_ & move(turn(box(0, -10, 60, 20), 20), -19, 15)
    r.felt(front, "FFE08A", 5.8)
    ground = ellipse(-6, -52, 56, 25)
    r.felt(ground & INSIDE, "7B4FC9", 1.0, puff=0.6)
    r.hem(ground, inside=SEWN, color="D9C2FF")
    for x, y, half in ((-20, -34, 5.5), (-3, -38, 3.6)):
        r.felt(ellipse(x, y, half, half * 0.6), "5F38A8", 1.7, thick=0.7)
    for x, y, size, angle in ((25, -25, 7.5, 12), (-31, -21, 4.6, -10)):
        r.felt(star(x, y, size, size * 0.52, turn=angle, corner=0.7), "FFD84A", 2.4, puff=1.0)

    def ship(shape):
        return move(turn(scale(shape, 0.98), -38), 9, -1)

    flame = mirrored([(0, -19), (-6.5, -22), (-7.5, -30), (0, -44)])
    r.felt(ship(flame), "FF8B3D", 3.4, puff=1.0)
    r.felt(ship(scale(flame, 0.55, 0.6, about=(0, -20))), "FFE36B", 5.4, thick=0.9)
    fin = polygon(*smooth([(-9, 3), (-20, -9), (-20.5, -25)]), (-9, -17), corner=1.4)
    r.felt(ship(fin | scale(fin, -1, 1)), "FF4FB8", 4.6, edge=1.6, puff=1.2)
    r.hem(ship(fin), inset=2.0, length=2.6, gap=1.9, width=1.2)
    r.hem(ship(scale(fin, -1, 1)), inset=2.0, length=2.6, gap=1.9, width=1.2)
    r.felt(ship(box(0, -19, 14, 6, 1.5)), "8792C9", 5.4)
    body = mirrored([(0, 38), (-8, 27), (-12.5, 10), (-11.5, -8), (-7.5, -18), (0, -18.6)], corner=1)
    r.felt(ship(body), "EDF1FF", 6.4, thick=2.2, edge=3, puff=3.0)
    r.felt(ship(body & polygon((-30, 20), (0, 16.5), (30, 20), (30, 60), (-30, 60))), "FF4FB8", 9.0, edge=2.5, puff=1.4)
    r.seam(LineString([ship(disc(x, y, 0.1)).centroid for x, y in smooth([(-10, 17), (0, 14), (10, 17)])]),
           length=2.6, gap=1.9, width=1.2, color="27A7D0")  # fmt: skip
    r.felt(ship(disc(0, 3, 8.6)), "27C4EA", 11.4, thick=1.5, puff=0.4)
    x, y = ship(disc(0, 3, 1)).centroid.coords[0]
    r.golf_ball(x, y, 6.4, 12.0, tilt=-0.35, flat=0.3)
    r.seam(LineString([ship(disc(a, -11.5, 0.1)).centroid for a in (-8, 0, 8)]), length=2.6, gap=1.9, width=1.2,
           color="27A7D0")  # fmt: skip


@emblem("2E8296")
def clubhouse(r):
    r.felt(disc(0, 0, 45), "5B3F7E", 0)
    for points in ([(-44, 26), (-22, 19), (0, 27)], [(0, 27), (22, 19), (44, 26)]):
        path = smooth(points)
        r.seam(LineString(path), length=3.6, gap=0.2, width=1.1, color="F4EBD9")
        for x, y in path[3::7]:
            r.felt(disc(x, y - 3.2, 2.7), "FFD572", 1.5, puff=1.2, edge=1.6)
    floor = ellipse(0, -48, 58, 28)
    r.felt(floor & INSIDE, "63B24B", 1.4, puff=0.6)
    r.hem(floor, inside=SEWN, color="D9F5C4")
    r.golf_ball(0, -8, 23, 3.0, flat=0.5)
    # Party hat
    hat = turn(polygon((-11, 0), (11, 0), (0, 27), corner=1.4), -14)
    r.felt(move(hat, 7, 10), "E8465A", 13.5, thick=1.8, edge=3, puff=2.2)
    for y in (6.5, 15):
        r.paint(move(hat & turn(box(0, y, 40, 3.6), -14), 7, 10), "FFCA3A")
    r.felt(disc(13.6, 35.6, 4), "FFF3DC", 15.5, puff=2.2, edge=2, fuzz=2.2)
    for x, y, size, angle, color in ((-31, -23, 6.5, 12, "FFCA3A"), (30, -25, 5.4, -14, "FF9A3D")):
        r.felt(star(x, y, size, size * 0.52, turn=angle, corner=0.7), color, 3.4, puff=1.0)


def draw(name):
    """(alpha, colour) of a badge at its final size."""
    function, border, stripe = EMBLEMS[name]
    relief = Relief(PIXELS * _FINE, PIXELS * _FINE, seed=11)
    function(relief)
    relief.rope(45, 8, border, 2.4, stripe=stripe)
    return shrink_picture(*relief.lit(), _FINE)
