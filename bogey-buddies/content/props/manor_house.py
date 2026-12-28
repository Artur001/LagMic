"""Midnight Manor: the big things. The crooked paper house, the house with the slide, the standing pages behind a hole,
the giant open book and the pumpkin as big as a hall."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import INK
from golfkit.shapes import block, orb, rod, softened, star, triangle

from .manor_scenery import BERRY, BONE, FLAME, LILAC, MIDNIGHT, MINT, MOSS, PAGE, PLUM, PUMPKIN, VELVET

WALL, ROOF, WARM = "B0587F", "4A3D94", "FFB94D"


def window(p, at, wide=1.5, high=2.2, lean=0.0, frame=PAGE, cross=False):
    """A lit window with a cross and a pointed top, on a wall whose front is -Z."""
    with p.group(at=at, rot=(0, 0, lean)):
        half = wide / 2
        glass = [(-half, -high / 2), (half, -high / 2), (half, high * 0.28), (0, high * 0.62), (-half, high * 0.28)]
        p.prism([(x * 1.3, y * 1.17) for x, y in glass], 0.3, bevel=0.07, color=frame, parts=[block((wide * 1.3, high * 1.12, 0.3))])
        p.prism(glass, 0.42, bevel=0.03, look="neon", color=WARM, parts=[block((wide, high * 0.92, 0.42))])
        p.box((0.16, high * 1.1, 0.5), at=(0, 0.05, 0), bevel=0.03, color=frame, parts=cross)
        p.box((wide, 0.16, 0.5), at=(0, -0.1, 0), bevel=0.03, color=frame, parts=False)


def gable(p, wide, high, deep, at, lean=0.0, color=ROOF, over=0.7):
    """A pointed roof across X whose ridge runs along Z, with paper shingles and a pale edge."""
    with p.group(at=at, rot=(0, 0, lean)):
        face = [(-wide / 2, 0), (wide / 2, 0), (0, high)]
        p.prism(face, deep - 0.5, at=(0, 0, 0), bevel=0.05, color=WALL, parts=triangle(face, deep - 0.5))
        slope = math.degrees(math.atan2(high, wide / 2))
        length = math.hypot(wide / 2, high) + over
        for side in p.mirror("x"):
            middle = (wide / 4 + 0.32 * math.sin(math.radians(slope)) + over * 0.3, high / 2 - over * 0.35, 0)
            p.box((length, 0.5, deep + over), at=middle, rot=(0, 0, -slope), bevel=0.1, color=color, look="shingles", grain="x", material="Slate")
            p.box((length, 0.34, 0.3), at=(middle[0], middle[1], -(deep + over) / 2 - 0.1), rot=(0, 0, -slope), bevel=0.07, color=PAGE, parts=False)
        p.box((0.7, 0.6, deep + over + 0.3), at=(0, high + 0.35, 0), bevel=0.16, color=BERRY)


def turret(p, at, wide, high, roof, lean=0.0):
    """A slim tower that gets wider towards its top, with a witch-hat roof."""
    with p.group(at=at, rot=(0, 0, lean)):
        p.box((wide, high, wide), foot=(0, 0, 0), taper=1.22, bevel=0.14, color=PLUM, parts=[block((wide * 1.02, high * 0.55, wide * 1.02), (0, -high * 0.22, 0)), block((wide * 1.2, high * 0.5, wide * 1.2), (0, high * 0.25, 0))])
        top = wide * 0.86
        p.lathe([(top, 0), (top * 1.05, 0.3), (top * 0.55, roof * 0.42), (top * 0.24, roof * 0.75), (0.1, roof)], at=(0, high, 0), segments=9, bevel=0.03, color=ROOF,
                parts=[rod(top * 1.05, roof * 0.16, (0, roof * 0.07, 0)), rod(top * 0.62, roof * 0.36, (0, roof * 0.3, 0)), rod(top * 0.24, roof * 0.56, (0, roof * 0.68, 0))])  # fmt: skip
        p.ball(0.36, at=(0, high + roof, 0), look="neon", color=MINT, detail=2)


def tabs(p, count, wide, z):
    """White glue tabs at the foot of a wall: the house is made of paper and does not hide it."""
    for i in range(count):
        p.prism([(-0.9, -0.5), (0.9, -0.5), (0.6, 0.6), (-0.6, 0.6)], 0.14, at=(-wide / 2 + wide * (i + 0.5) / count, 0.09, z), axis="y", bevel=0.03, color=PAGE, parts=False)


@prop("haunt_house", file="manor")
def house(p):
    """The crooked paper house, 18 studs wide and 24 high. Two storeys that lean apart, a tower, a crooked chimney."""
    p.box((11.5, 8.6, 8), foot=(0, 0, 0), taper=(1.12, 1), rot=(0, 0, 1.5), bevel=0.12, color="3F8F8C", parts=[block((12.0, 8.6, 8))])
    p.box((13.6, 0.7, 9), at=(-0.1, 8.7, 0), rot=(0, 0, -1), bevel=0.14, color=PAGE)
    p.box((12.8, 5.4, 8.2), foot=(-0.2, 8.9, 0), taper=(1.08, 1), rot=(0, 0, -2.5), bevel=0.12, color="5BAAA0", parts=[block((13.2, 5.4, 8.2))])
    gable(p, 14.6, 7.4, 8.6, (0.1, 14.2, 0), -4)
    gable(p, 5.4, 4.2, 3.4, (-2.6, 14.4, -3.6), 4, BERRY, 0.5)
    turret(p, (8.4, 0, 1.2), 4.4, 14.5, 9.5, -3)
    p.box((1.5, 5.4, 1.5), at=(-4.6, 20.2, 1.4), rot=(0, 0, 9), bevel=0.14, color=BERRY, look="brick", tile=1)
    p.box((2.0, 0.6, 2.0), at=(-5.05, 23.0, 1.4), rot=(0, 0, 9), bevel=0.12, color=PAGE)
    p.effect("chimney_smoke", (-5.1, 23.6, 1.4))
    for x, y, lean in ((-3.9, 11.7, -3), (0.1, 11.6, 2), (4.0, 11.5, -4)):
        window(p, (x, y, -4.2), lean=lean)
    window(p, (-3.9, 4.6, -4.15), 1.8, 2.6, 3)
    window(p, (3.9, 4.6, -4.15), 1.8, 2.6, -2)
    window(p, (-2.6, 15.9, -5.35), 1.1, 1.5, 4)
    window(p, (7.8, 11.6, -1.6), 1.2, 1.9, -3)
    # The door is a mouth that is about to laugh.
    arch = [(-1.5, 0), (1.5, 0), (1.5, 2.8)] + [(1.5 * math.cos(a), 2.8 + 1.4 * math.sin(a)) for a in np.linspace(0.3, math.pi - 0.3, 6)] + [(-1.5, 2.8)]
    p.prism([(x * 1.28, y * 1.1) for x, y in arch], 0.5, at=(0, 0.6, -4.1), bevel=0.1, color=PAGE, parts=[block((3.7, 4.5, 0.5), (0, 2.2, 0))])
    p.prism(arch, 0.7, at=(0, 0.6, -4.1), bevel=0.08, color=BERRY, parts=[block((2.9, 3.9, 0.7), (0, 1.95, 0))])
    p.ball(0.2, at=(0.95, 2.5, -4.55), color=FLAME, look="gloss", detail=2)
    for i in range(2):
        p.box((4.6 - 0.6 * i, 0.5, 2.6 - 1.1 * i), foot=(0, 0.45 * i - 0.1, -5.0 + 0.5 * i), bevel=0.12, color=BONE)
    tabs(p, 5, 11, -4.6)
    p.light((0, 6.5, -7), color="FFC878", range=20, brightness=1.1)


SLIDE_FLOOR, SLIDE_TOP = 11.0, 18.6


@prop("haunt_mansion", file="manor")
def mansion(p):
    """The house of the last page, 32 studs wide and 36 high, with its front at z = 0. Its door (4.4 wide) is a mirror; the
    storey from 11 to 18.6 is open behind an arcade of windows, so that everybody sees the ball slide past inside."""
    p.handmade = 0
    # The cellar: the house stands on it where the land lies lower than the lane.
    p.box((30.6, 5, 10.6), foot=(0, -5, 5.2), bevel=0.2, color=MIDNIGHT)
    for side in p.mirror("x"):
        p.box((12.2, SLIDE_FLOOR - 0.8, 10), foot=(8.9, 0, 5), bevel=0.14, color=WALL)
        p.box((0.9, 7.0, 1.4), foot=(2.8, 0, 0), bevel=0.18, color=PAGE, solid="Stone")
        window(p, (6.4, 5.4, -0.1), 2.0, 3.4, 2)
        window(p, (11.6, 5.4, -0.1), 2.0, 3.4, -2)
        for x in (5.0, 12.6):
            p.box((0.8, SLIDE_TOP - SLIDE_FLOOR, 0.9), at=(x, (SLIDE_FLOOR + SLIDE_TOP) / 2, 0.4), bevel=0.16, color=PAGE)
        p.box((3.4, 4.2, 0.3), at=(12.2, 14.6, 8.5), color="7A55B5", bevel=0.05, parts=False)
        turret(p, (15.6, 0, 6.5), 4.6, 23 if side > 0 else 19, 10, -2)
        p.solid("Box", "Wood", (12.6, 9, 1.2), (9.2, 4.5, 0.6))
    glass = [(-2.3, 0.02), (2.3, 0.02), (2.3, 4.6)] + [(2.3 * math.cos(a), 4.6 + 1.9 * math.sin(a)) for a in np.linspace(0.15, math.pi - 0.15, 9)] + [(-2.3, 4.6)]
    p.prism(glass, 0.3, at=(0, 0, 0.5), bevel=0.02, look="neon", color=MINT, parts=[block((4.7, 4.7, 0.3), (0, 2.35, 0)), rod(2.3, 0.3, (0, 4.5, 0), (90, 0, 0))])
    p.solid("Box", "Wood", (5, 7, 0.8), (0, 3.5, 1.2))
    arch = [(-3.3, 0)] + [(3.3 * math.cos(a), 3.0 * math.sin(a)) for a in np.linspace(math.pi, 0, 11)] + [(3.3, 0)] + [(2.3 * math.cos(a), 2.0 * math.sin(a)) for a in np.linspace(0, math.pi, 9)]
    p.prism(arch, 1.2, at=(0, 5.0, 0), bevel=0.12, color=PAGE, parts=[block((5.6, 0.8, 1.2), (0, 2.6, 0)), block((1.1, 2.2, 1.2), (2.7, 1.2, 0), (0, 0, 24)), block((1.1, 2.2, 1.2), (-2.7, 1.2, 0), (0, 0, -24))])
    p.prism(star(0.9), 1.5, at=(0, 9.1, 0), look="neon", color=FLAME, parts=[orb((0.7, 0.7, 0.8))])
    p.box((6.2, 3.4, 9), at=(0, 8.6, 5.4), bevel=0.1, color=WALL)
    p.box((31.5, 0.9, 11.4), at=(0, SLIDE_FLOOR - 0.45, 4.9), bevel=0.2, color=PAGE)
    p.box((30, SLIDE_TOP - SLIDE_FLOOR, 0.7), at=(0, (SLIDE_FLOOR + SLIDE_TOP) / 2, 9.4), bevel=0.06, color=BERRY)
    p.box((31.5, 0.9, 11.4), at=(0, SLIDE_TOP + 0.45, 4.9), bevel=0.2, color=PAGE)
    gable(p, 27, 12, 10, (0, SLIDE_TOP + 0.9, 5), 0)
    gable(p, 9, 7, 3.4, (0, SLIDE_TOP + 1.0, 0.4), 3, BERRY, 0.6)
    window(p, (0, SLIDE_TOP + 3.6, -1.6), 1.9, 3.0, 3)
    for x in (-7.5, 7.5):
        with p.mesh_only():
            window(p, (x, SLIDE_TOP + 3.0, -0.2), 1.4, 2.0, x)
        p.box((1.5, 2.2, 0.4), at=(x, SLIDE_TOP + 3.0, -0.2), rot=(0, 0, x), look="neon", color=WARM, mesh=False)
    p.box((1.8, 6, 1.8), at=(7.4, 29.6, 6), rot=(0, 0, -8), bevel=0.14, color=BERRY)
    p.light((0, 14.8, 4), color="FFC878", range=24, brightness=1.3)


def _paper_hill(p, wide, high, z, color, phase, parts):
    points = [(-wide, 0)]
    for i in range(23):
        x = -wide + 2 * wide * i / 22
        points.append((x, high * (0.55 + 0.3 * math.sin(i * 0.62 + phase) + 0.14 * math.sin(i * 1.7 + phase * 2))))
    points.append((wide, 0))
    p.prism(points, 0.6, at=(0, 0, z), bevel=0.12, color=color, parts=parts)


def _pages(name, picture):
    @prop(name, file="manor")
    def build(p):
        """Two pages of the pop-up book that stand upright behind a hole, 50 studs wide and 31 high, with a picture cut
        out of layers of paper in front of them. The land seems to unfold from their foot."""
        for side in p.mirror("x"):
            with p.group(at=(0, 0, 0), rot=(0, -11, 0)):
                p.box((25.5, 31, 0.9), foot=(12.9, -2.2, 0.9), bevel=0.2, color=BERRY)
                p.box((24.4, 29.2, 0.8), foot=(12.3, -1.6, 0.1), bevel=0.12, color="6457BE", gradient=("8E78DA", "4A3FA0"))
                p.box((24.6, 29.4, 0.3), foot=(12.5, -1.7, 0.45), bevel=0.06, color=PAGE, parts=False)
                p.box((1.1, 31.4, 1.2), foot=(25.3, -2.3, 0.7), bevel=0.2, color=FLAME, look="gloss", parts=False)
        p.cylinder(0.9, 30.8, foot=(0, -2.1, 1.0), color="8C2F50", segments=14)
        picture(p)

    return build


def _night(p):
    p.cylinder(5.6, 0.5, at=(9.5, 19.5, -2.6), axis="z", bevel=0.14, segments=40, color="FFF3C8", look="neon")
    for x, y, r in ((7.6, 21, 1.1), (11.4, 17.6, 1.5), (10.6, 22.4, 0.7)):
        p.cylinder(r, 0.6, at=(x, y, -2.65), axis="z", bevel=0.06, segments=18, color="F1DDA0", **({} if r > 1 else {"parts": False}))
    for x, y, r in ((-16, 23, 1.1), (-9, 26, 0.8), (-12, 17.5, 0.65), (-3.5, 22.5, 0.75), (18, 26, 0.8)):
        p.prism(star(r), 0.4, bevel=0, at=(x, y, -1.4 - 0.19 * abs(x)), rot=(0, 0, x * 3), color=FLAME, look="neon", parts=[orb((r * 0.7, r * 0.7, 0.3))])
    _paper_hill(p, 24, 12, -4.6, "8069D0", 0.4, [block((22, 7.5, 0.6), (-12, 3.7, 0)), block((24, 5.5, 0.6), (11, 2.7, 0)), orb((8, 4, 0.31), (-12, 7.5, 0)), orb((9, 4, 0.31), (9, 5.5, 0))])
    _paper_hill(p, 22, 8, -5.8, "5A48A8", 2.1, [block((42, 3.6, 0.6), (0, 1.8, 0)), orb((8, 3, 0.31), (-2, 3.6, 0)), orb((7, 3.4, 0.31), (15, 3.4, 0))])


def _hall(p):
    """Wallpaper, a tall window and shelves full of books."""
    for x in (-12.5, 12.5):
        window(p, (x, 15, -2.9), 7, 13)
    for x in (-21, -4.2, 4.2, 21):
        p.box((0.9, 28, 0.6), at=(x, 13, -1.3 - 0.19 * abs(x)), bevel=0.12, color="8D73D6")
    for y in (2.8, 6.4):
        p.box((46, 0.6, 2.4), at=(0, y, -4.4), bevel=0.12, color="8A5B36")
    random = p.random
    x = -21.5
    while x < 21:
        wide = float(random.uniform(1.7, 2.9))
        for row, y in enumerate((-0.4, 3.1)):
            high = float(random.uniform(2.1, 3.0))
            tone = (BERRY, "2F7F78", PUMPKIN, LILAC, "3C4A9E")[int(random.integers(5))]
            half = wide * 0.47  # no soft edges: these books are far away, and many
            p.prism([(-half, 0), (half, 0), (half, high), (-half, high)], 1.7, at=(x + wide / 2, y, -4.4), bevel=0, color=tone, **({} if row == 1 and int(x) % 2 else {"parts": False}))
        x += wide
    p.box((44, 2.4, 1.6), at=(0, 1.0, -4.5), color="2F7F78", mesh=False)


_pages("haunt_pages_night", _night)
_pages("haunt_pages_hall", _hall)


# The giant book ---------------------------------------------------------------------------------------------------

BOOK_LENGTH, BOOK_WIDTH = 58.0, 38.0


@prop("haunt_giant_book", file="manor")
def giant_book(p):
    """An open book as big as a garden, 38 wide and 58 long; its spine lies across the way (X). The pages are 3.6 high."""
    p.handmade = 0
    p.box((BOOK_WIDTH + 2.4, 0.8, BOOK_LENGTH + 2.6), at=(0, -0.2, 0), bevel=0.25, color=BERRY)
    half = BOOK_LENGTH / 2
    for side in p.mirror("z"):
        curve = [(0.15, 0.2), (0.15, 1.9)] + [(half * s, 1.9 + 1.7 * math.sin(math.pi * min(1, s * 1.25 + 0.05) ** 0.75) + 0.6 * (1 - s)) for s in np.linspace(0.05, 1, 12)] + [(half + 0.4, 0.2)]
        p.prism(curve, BOOK_WIDTH, axis="x", bevel=0.12, color=PAGE, parts=False)
        p.box((BOOK_WIDTH, 3.4, half - 7), at=(0, 1.75, half / 2 + 1.0), color=PAGE, mesh=False)
        p.box((BOOK_WIDTH, 2.6, half), at=(0, 1.3, half / 2 + 0.2), color=PAGE, mesh=False)
        for y in (0.7, 1.15, 1.6):
            p.box((BOOK_WIDTH + 0.12, 0.09, half - 1), at=(0, y, half / 2 + 0.3), color="CFC2A8", parts=False)
        for x in p.mirror("x"):
            for i in range(7):
                long = 7.5 if i % 4 != 3 else 4.2
                p.box((long, 0.12, 0.42), at=(12.0 - (7.5 - long) / 2, 3.62 - 0.012 * i * i, 7.4 + 2.0 * i), bevel=0.03, color="B8A6D6", **({} if i % 2 else {"parts": False}))
    p.box((1.6, 0.16, 20), at=(15.4, 3.75, 12), color=PUMPKIN, bevel=0.04, material="Fabric")
    p.cylinder(0.5, BOOK_WIDTH + 0.6, at=(0, 1.8, 0), axis="x", color="D9CDB4", segments=12, parts=False)


# The pumpkin as big as a hall -------------------------------------------------------------------------------------

SHELL, HIGH, MIDDLE = 22.5, 17.5, 7.0


def _shell_point(turn, up, grow=0.0, ribs=16):
    """A point of the shell; `turn` in degrees from the back (-Z in the hole, +Z in the prop), `up` from the equator."""
    rib = abs(math.sin(math.radians(turn) * ribs / 2))
    radius = (SHELL + grow) * (0.93 + 0.09 * math.sqrt(rib))
    a, b = math.radians(turn), math.radians(up)
    return radius * math.cos(b) * math.sin(a), MIDDLE + (HIGH + grow) * math.sin(b), radius * math.cos(b) * math.cos(a)


def _shell(p, first, last, low, high, steps, rows, color):
    turns, ups = np.linspace(first, last, steps + 1), np.linspace(low, high, rows + 1)
    points, faces, wide = [], [], steps + 1
    for grow in (0.0, 1.1):
        points += [_shell_point(t, u, grow) for u in ups for t in turns]
    layer = wide * (rows + 1)
    for r in range(rows):
        for c in range(steps):
            a, b, d, e = r * wide + c, r * wide + c + 1, (r + 1) * wide + c, (r + 1) * wide + c + 1
            faces += [(a, b, e), (a, e, d)]
            faces += [(layer + a, layer + e, layer + b), (layer + a, layer + d, layer + e)]
    for c in range(steps):  # the cut edge at the top
        a, b = rows * wide + c, rows * wide + c + 1
        faces += [(a, b, layer + b), (a, layer + b, layer + a)]
    for r in range(rows):  # and at both sides
        for c, turn in ((0, 1), (steps, -1)):
            a, d = r * wide + c, (r + 1) * wide + c
            faces += [(a, d, layer + d), (a, layer + d, layer + a)][:: turn] if turn > 0 else [(a, layer + d, d), (a, layer + a, layer + d)]
    p.facets(points, faces, color=color, parts=[])


def _slab(p, turn, low, high, wide, color):
    """One block of the shell in the part version."""
    a, b = np.array(_shell_point(turn, low, 0.5, 0)), np.array(_shell_point(turn, high, 0.5, 0))
    a[[0, 2]] *= 1.09
    b[[0, 2]] *= 1.09
    middle, up = (a + b) / 2, b - a
    flat = math.hypot(up[0], up[2]) * (-1 if up[0] * middle[0] + up[2] * middle[2] < 0 else 1)
    p.box((wide, float(np.linalg.norm(up)) + 1.2, 1.2), at=tuple(middle), rot=(math.degrees(math.atan2(flat, up[1])), turn, 0), color=color, mesh=False)


@prop("haunt_pumpkin_hall", file="manor")
def pumpkin_hall(p):
    """The back half of a hollow paper pumpkin around a floor of radius 18, 27 studs high. A carved face lets the
    moon in: the players stand inside and look at its grin from behind. The front is cut down to a low rim."""
    p.handmade = 0
    p.cave = ((0, MIDDLE, 0), (0.93 * SHELL, HIGH, 0.93 * SHELL))
    _shell(p, -100, 100, -27, 62, 45, 8, PUMPKIN)
    _shell(p, 100, 158, -27, -17, 14, 1, PUMPKIN)
    _shell(p, -158, -100, -27, -17, 14, 1, PUMPKIN)
    for i in range(9):
        turn = -90 + 22.5 * i
        tone = PUMPKIN if i % 2 else "F57C2C"
        _slab(p, turn, -27, 5, 9.2, tone)
        _slab(p, turn, 5, 35, 8.8, tone)
        _slab(p, turn, 35, 62, 6.4, tone)
    for turn in (112, 134, -112, -134):
        _slab(p, turn, -27, -17, 9.6, "F57C2C")
    for side in p.mirror("x"):
        with p.group(at=(8.6, 14.8, 17.4), rot=(-14, 25, 0)):
            eye = [(-3.0, -2.0), (3.0, -2.0), (0.4, 2.9)]
            p.prism(eye, 1.0, bevel=0.15, look="neon", color="FFE08A", parts=triangle(eye, 1.0))
            p.prism([(x * 1.22, y * 1.22) for x, y in eye], 0.6, at=(0, 0, 0.5), bevel=0.15, color="C95A1C", parts=False)
    grin = [(-8.2, 1.6), (-5.4, 0.2), (-4.6, 1.3), (-3.4, -0.5), (0, -1.0), (3.4, -0.5), (4.6, 1.3), (5.4, 0.2), (8.2, 1.6), (6.0, -2.4), (3.0, -4.0), (0, -4.4), (-3.0, -4.0), (-6.0, -2.4)]

    def round_wall(q):
        q = q.copy()
        q[:, 2] -= 0.026 * q[:, 0] ** 2
        return q

    p.prism(grin, 1.0, at=(0, 8.2, 20.4), bevel=0.15, look="neon", color="FFE08A", warp=round_wall,
            parts=[block((6.4, 3.0, 1.0), (0, -2.6, 0)), block((4.4, 2.6, 1.0), (4.9, -1.2, -0.7), (0, 14, 28)), block((4.4, 2.6, 1.0), (-4.9, -1.2, -0.7), (0, -14, -28))])  # fmt: skip
    p.light((0, 11, 8), color="FFC060", range=34, brightness=1.4)


@prop("haunt_pumpkin_lid", file="manor")
def pumpkin_lid(p):
    """The lid of the pumpkin with its curly stem; it dangles from three strings, 18 studs wide."""
    sway = p.decor("Swing", (0, 18, 0), (1, 0, 0.4), period=8, amount=math.radians(3))
    with p.group(decor=sway):
        def wavy(q):
            around = np.arctan2(q[:, 2], q[:, 0])
            q = q.copy()
            q[:, [0, 2]] *= (1 + 0.05 * np.cos(10 * around))[:, None]
            return q

        p.lathe([(8.6, 0), (8.9, 0.9), (7.4, 2.9), (4.4, 4.3), (0, 4.6)], smooth=True, segments=40, color="F57C2C", warp=wavy,
                parts=[rod(8.8, 1.2, (0, 0.7, 0)), rod(7.4, 1.4, (0, 1.9, 0)), rod(5.0, 1.4, (0, 3.2, 0))])  # fmt: skip
        p.tube([(0, 4, 0), (0.2, 6.8, 0), (1.8, 8.8, 0), (4.0, 8.4, 0)], [1.7, 1.3, 1.1, 0.8], color=MOSS, parts=[block((2.6, 3.8, 2.6), (0.1, 5.6, 0)), block((2.0, 3.2, 2.0), (1.1, 8.0, 0), (0, 0, -40)), block((2.4, 1.6, 1.6), (3.0, 8.7, 0))])
        for x, z in ((-7, 0), (4, 6), (4, -6)):
            p.cylinder(0.08, 18, foot=(x, 1.5, z), segments=5, bevel=0, color=BONE)
