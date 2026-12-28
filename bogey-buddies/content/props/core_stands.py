"""The stand for the spectators, one for each world: `gallery_<course>`. hole.py picks it, `gallery` is the plain one.

The game knows the platform and puts up to twelve avatars on it, so all stands share its measures: a floor of 16 x 8 at
y = 0 with the front (-Z) towards the hole, a railing 2.6 high, two lamp posts at the front corners, three steps at the
back. Only what they are made of differs.
"""

import math

import numpy as np
import shapely
import shapely.affinity

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, LEAF, RED, SKY, SUN
from golfkit.shapes import block, limb, lump, orb, rod, rounded, softened, star, wedge

WIDTH, DEPTH = 16.0, 8.0
FRONT, SIDE, BACK = -DEPTH / 2 + 0.3, WIDTH / 2 - 0.3, DEPTH / 2 - 0.4
RAIL = 2.61  # height of the railing
TOP = 8.6  # height of the lamp posts


# What all of them have ------------------------------------------------------------------------------------------------


def _floor(p, blocks=1, **style):
    """The boards the avatars stand on, and two beams below them."""
    with p.group(grain="x", **style):
        p.planks((WIDTH, 0.5, DEPTH), 7, at=(0, -0.25, 0), uneven=0.35, gap=0.05, blocks=blocks)
        for z in (-1, 1):
            p.box((WIDTH - 0.8, 0.55, 0.5), at=(0, -0.72, z * (DEPTH / 2 - 0.6)), parts=False)


def _corners():
    """Where the four legs stand."""
    return [(x * (WIDTH / 2 - 0.9), z * (DEPTH / 2 - 0.9)) for x in (-1, 1) for z in (-1, 1)]


def _steps(p, string, **style):
    """Three steps down at the back, between two boards."""
    for i in range(3):
        with p.group(grain="x", **style):
            p.box(
                (4.4 - 0.1 * i, 0.4, 1.15),
                at=(0, -0.75 - 0.72 * i, DEPTH / 2 + 0.52 + 1.0 * i),
                rot=(0, 0.6 * (i - 1), 0),
            )
    for x in p.mirror("x"):
        p.box(
            (0.36, 0.8, 4.3),
            at=(1.95, -1.75, DEPTH / 2 + 1.35),
            rot=(35.5, 0, 0),
            color=string,
            material="Wood",
            parts=x > 0,
        )


def _rope(share, sag=1.7, top=TOP - 0.5):
    """A point of the line between the lamp posts, from 0 at one end to 1 at the other, and its slope in degrees."""
    reach = SIDE - 0.3
    x = (share - 0.5) * 2 * reach
    slope = math.degrees(math.atan2(2 * sag * x / reach**2, 1))
    return (x, top - sag * (1 - (x / reach) ** 2), FRONT), slope


def _line(p, color, thick=0.09, plain=True, **style):
    """The line itself, with fewer corners in the part version."""
    p.tube([_rope(i / 8)[0] for i in range(9)], thick, color=color, smooth=False, parts=False, **style)
    if plain:
        p.tube([_rope(i / 4)[0] for i in range(5)], thick, color=color, smooth=False, mesh=False, **style)


def _hanging(p, count):
    """Places for `count` things on the line; use it like p.array()."""
    for i in range(count):
        at, slope = _rope((i + 0.5) / count)
        with p.group(at=at, rot=(p.random.uniform(-6, 6), 0, slope)):
            yield i


# Clover Hills, the clubhouse and the test holes: cream wood from the farm ---------------------------------------------


def _farm(p):
    _floor(p, 3, look="timber", material="WoodPlanks")
    for x, z in _corners():
        p.box((0.8, 3.4, 0.8), at=(x, -2.0, z), color="8A5B36", material="Wood", wobble=0.01)
        p.box((1.3, 0.4, 1.3), at=(x, -3.5, z), color="9A958C", material="Slate", parts=False)
    _steps(p, "8A5B36", look="timber")
    with p.group(color=CREAM, wobble=0.006):
        p.box((WIDTH - 1.4, 0.34, 0.62), at=(0, 2.44, FRONT), bevel=0.14, material="Wood")
        p.box((WIDTH - 1.4, 0.3, 0.34), at=(0, 0.62, FRONT), material="Wood")
        for i in p.array(9, (1.62, 0, 0)):
            p.box((0.36, 1.7, 0.3), at=(0, 1.5, FRONT), vary=0.02, parts=i % 4 == 0)
        for _ in p.mirror("x"):
            p.box((0.5, 0.34, DEPTH - 1.6), at=(SIDE, 2.44, 0.1), bevel=0.14, material="Wood")
            p.box((0.3, 0.3, DEPTH - 1.6), at=(SIDE, 0.62, 0.1), parts=False)
            for _ in p.array(4, (0, 0, 1.62)):
                p.box((0.3, 1.7, 0.36), at=(SIDE, 1.5, 0.1), vary=0.02, parts=False)
    for x in p.mirror("x"):
        p.box((0.8, 3.0, 0.8), at=(SIDE, 1.4, BACK), color=CREAM, material="Wood")
        p.ball(0.5, at=(SIDE, 3.2, BACK), detail=3, color=RED)
        p.button(0.42, at=(SIDE, 2.0, FRONT - 0.42), rot=(-90, 0, 12 * x), color=SUN, parts=False)

    for _ in p.mirror("x"):
        p.box(
            (0.8, TOP, 0.8),
            at=(SIDE, TOP / 2 - 0.1, FRONT),
            color=CREAM,
            material="Wood",
            taper=0.82,
            wobble=0.004,
            parts=[block((0.74, TOP, 0.74))],
        )
        p.box((1.15, 0.5, 1.15), at=(SIDE, 0.22, FRONT), color=RED)
        with p.group(at=(SIDE, TOP, FRONT)):
            p.cylinder(0.62, 0.22, at=(0, 0.04, 0), bevel=0.05, segments=20, color=INK)
            p.frustum(0.44, 0.56, 1.0, at=(0, 0.62, 0), bevel=0.05, segments=20, color="FFD98A", look="neon")
            p.frustum(0.86, 0.16, 0.66, at=(0, 1.42, 0), segments=20, color=RED)
            p.ball(0.2, at=(0, 1.86, 0), detail=2, color=BRASS, parts=False)
    _lights(p, "FFC66B")
    _line(p, CREAM, plain=False)
    for i in _hanging(p, 11):
        flag = [(-0.52, 0.05), (0.52, 0.05), (0, -1.15)]
        halves = [wedge((0.14, 1.15, 0.52), (s * 0.26, -0.55, 0), (180, s * 90, 0)) for s in (-1, 1)]
        p.sheet(flag, 0.13, color=(RED, SUN, SKY, LEAF, CREAM)[i % 5], curl=p.random.uniform(-14, 14), cell=0.7, parts=halves if i % 2 == 0 else False)  # fmt: skip


def _lights(p, color):
    for x in (-1, 1):
        p.light((x * SIDE, TOP + 0.6, FRONT), color, range=18, brightness=1.1)


@prop("gallery")
def gallery(p):
    """A 16 x 8 platform for twelve avatars. The floor is at y = 0, the front looks at the hole."""
    _farm(p)


@prop("gallery_clover", file="clover")
def gallery_clover(p):
    """The stand of the farm: cream railing, red knobs, five colours of bunting."""
    _farm(p)


# Frosty Hollow: logs, skis and candy poles ----------------------------------------------------------------------------

SNOW = {"color": "F4F8FF", "gradient": ("CFE1F6", "FBFDFF"), "material": "Snow"}
CANDY, PINE, ICE, WINDOW = "E8465A", "3A93A7", "A9DDF5", "FFC66B"


@prop("gallery_frost", file="frost")
def gallery_frost(p):
    """The stand of the village: logs under snow, a railing of old skis, and mittens that dry on the line."""
    _floor(p, 1, look="timber", material="WoodPlanks", color="E9C9A4")
    for x, z in _corners():
        p.cylinder(0.52, 3.4, at=(x, -2.0, z), color="8C5F41", material="Wood", wobble=0.01, segments=10)
    _steps(p, "7A5238", look="timber", color="E9C9A4")
    p.box((4.0, 0.2, 0.5), at=(0, -0.5, DEPTH / 2 + 0.95), bevel=0.09, parts=False, **SNOW)

    # Snow lies on the edge of the floor and on the railing, thicker here and thinner there.
    _snow(p, WIDTH - 0.3, 0.36, 0.6, (0, 0, -DEPTH / 2 - 0.02), 6)
    wood = dict(color="B27C48", material="Wood", segments=10)
    p.cylinder(0.24, WIDTH - 1.2, at=(0, 2.22, FRONT), axis="x", **wood)
    p.cylinder(0.17, WIDTH - 1.2, at=(0, 0.6, FRONT), axis="x", **{**wood, "segments": 8})
    _snow(p, WIDTH - 1.4, 0.3, 0.68, (0, 2.46, FRONT), 5)
    for x in p.mirror("x"):
        p.cylinder(0.24, DEPTH - 1.4, at=(SIDE, 2.22, 0.1), axis="z", **wood)
        with p.group(at=(SIDE, 2.46, 0.1), rot=(0, 90, 0)):
            _snow(p, DEPTH - 1.6, 0.28, 0.6, (0, 0, 0), 2, False)
        p.cylinder(0.17, DEPTH - 1.4, at=(SIDE, 0.6, 0.1), axis="z", parts=False, **{**wood, "segments": 8})
        for i in p.array(3, (0, 0, 2.0)):
            p.box((0.26, 1.7, 0.42), at=(SIDE, 1.4, 0.1), color=(PINE, CREAM, CANDY)[i], parts=False)

    # Old skis instead of pales; two of them cross in the middle.
    ski = shapely.Polygon(
        [(-0.27, -1.0), (0.27, -1.0), (0.27, 0.72), (0.16, 1.0), (0, 1.1), (-0.16, 1.0), (-0.27, 0.72)]
    )
    for i, x in enumerate((-6.2, -4.7, -3.2, 3.2, 4.7, 6.2)):
        with p.group(at=(x, 1.2, FRONT - 0.2), rot=(0, 0, p.random.uniform(-3, 3))):
            p.prism(ski, 0.18, bevel=0.05, color=(CANDY, CREAM, PINE)[i % 3], parts=[block((0.54, 2.0, 0.2))])
            p.box((0.6, 0.3, 0.14), at=(0, -0.1, -0.14), color=(CREAM, CANDY, SUN)[i % 3], parts=False)
    for i, lean in enumerate((38, -38)):
        with p.group(at=(0, 1.35, FRONT - 0.22 - 0.2 * i), rot=(0, 0, lean)):
            p.prism(
                shapely.affinity.scale(ski, 1, 1.22, origin=(0, 0)),
                0.18,
                bevel=0.06,
                color=(SUN, CANDY)[i],
                parts=[block((0.54, 2.5, 0.2))],
            )
    p.cylinder(0.32, 0.24, at=(0, 1.35, FRONT - 0.56), axis="z", segments=12, color=CREAM, parts=False)

    for _ in p.mirror("x"):
        p.cylinder(0.42, 3.0, at=(SIDE, 1.4, BACK), segments=10, color="8C5F41", material="Wood")
        p.ball((0.66, 0.42, 0.66), at=(SIDE, 3.0, BACK), detail=2, **SNOW)
        with p.group(at=(SIDE, 0, FRONT)):
            _candy_pole(p)
    _lights(p, WINDOW)
    _line(p, "8C5F41")
    for i in _hanging(p, 7):
        _mitten(p, (CANDY, CREAM, PINE, SUN)[i % 4], i % 2 * 2 - 1, i % 2 == 0)


def _snow(p, width, height, depth, at, count, shown=True):
    """A row of snow cushions, no two of them alike; one bar in the part version."""
    step = width / count
    for i in range(count):
        tall = height * p.random.uniform(0.8, 1.35)
        wide = step * p.random.uniform(1.12, 1.35) if 0 < i < count - 1 else step * 1.05
        x = at[0] - width / 2 + step * (i + 0.5)
        p.box((wide, tall, depth * p.random.uniform(0.9, 1.15)), at=(x, at[1] + (tall - height) / 2, at[2]), rot=(0, p.random.uniform(-2, 2), 0),
              bevel=min(tall, depth) * 0.42, parts=[block((width, height, depth), (at[0] - x, 0, 0))] if shown and i == 0 else False, **SNOW)  # fmt: skip


def _candy_pole(p):
    """A lamp post like a stick of candy; its lamp wears a bobble hat."""
    p.cylinder(0.4, TOP, at=(0, TOP / 2 - 0.1, 0), segments=14, color=CREAM)
    for i in range(6):
        band = [rod(0.44, 0.8)] if i % 2 == 0 else False
        p.cylinder(
            0.43,
            0.62,
            at=(0, 1.0 + 1.3 * i, 0),
            rot=(0, 35, 0),
            segments=14,
            bevel=0,
            color=CANDY,
            parts=band,
            warp=_slant,
        )
    p.blob([lump((0, 0.1, 0), (0.95, 0.42, 0.9))], triangles=90, parts=False, **SNOW)
    p.cylinder(0.6, 0.2, at=(0, TOP, 0), segments=18, color="8C5F41", parts=False)
    p.ball(0.72, at=(0, TOP + 0.66, 0), detail=3, color="FFD98A", look="neon")
    p.torus(0.66, 0.2, at=(0, TOP + 1.0, 0), segments=14, color=CREAM, parts=[rod(0.8, 0.34)])
    p.lathe(
        [(0.7, 0), (0.62, 0.45), (0.36, 0.78), (0, 0.9)],
        at=(0, TOP + 1.05, 0),
        segments=14,
        color=CANDY,
        parts=[orb((0.7, 0.85, 0.7))],
    )
    p.ball(0.28, at=(0, TOP + 2.05, 0), detail=2, color=CREAM)


def _slant(q):
    """Turns a band into the stripe of a candy stick."""
    q = q.copy()
    q[:, 1] += q[:, 0] * 0.9
    return q


def _mitten(p, color, side, shown):
    """A mitten that hangs on the line by its cuff."""
    p.prism(rounded(0.7, 0.34, 0), 0.3, at=(0, -0.2, 0), bevel=0, color=CREAM if color != CREAM else CANDY, parts=False)
    hand = [
        (-0.36, -0.2),
        (0.36, -0.2),
        (0.4, -0.5),
        (0.68, -0.3),
        (0.84, -0.46),
        (0.42, -0.98),
        (0.2, -1.24),
        (-0.2, -1.24),
        (-0.4, -0.95),
    ]
    p.prism([(side * x, y) for x, y in hand], 0.32, bevel=0.06, color=color, material="Fabric",
            parts=[block((0.74, 1.15, 0.26), (0, -0.6, 0))] if shown else False)  # fmt: skip


# Cannonball Cove: planks, oars, rope and a life ring ------------------------------------------------------------------

CORAL, NAVY, GOLD, SAND = "FF6B5A", "1E3A5F", "FFC83D", "F2D49B"


@prop("gallery_cove", file="cove")
def gallery_cove(p):
    """The stand of the pirates: a pier with oars for a railing, a net, a life ring and flags that mean "well done"."""
    _floor(p, 1, look="timber", material="WoodPlanks", color="F0CFA0")
    for x, z in _corners():
        p.cylinder(0.55, 3.6, at=(x, -2.0, z), color="8A5C35", material="Wood", wobble=0.012, segments=10)
        p.cylinder(0.66, 0.5, at=(x, -1.2, z), rot=(4, 0, 3), segments=10, bevel=0, color=SAND, parts=False)
        p.cylinder(0.7, 0.4, at=(x, -3.0, z), segments=10, bevel=0, color=LEAF, parts=False)  # weed
    _steps(p, "8A5C35", look="timber", color="F0CFA0")

    # Two oars lie on the posts, blade to blade.
    for x in p.mirror("x"):
        p.cylinder(0.2, 5.4, at=(4.7, 2.4, FRONT), axis="x", segments=12, color="C08A52", material="Wood")
        blade = rounded(2.4, 0.72, 0.33)
        p.prism(
            blade,
            0.34,
            at=(1.45, 2.24, FRONT),
            rot=(0, 0, 0),
            color=CORAL if x > 0 else CREAM,
            material="Wood",
            parts=[block((2.6, 0.72, 0.34))],
        )
        p.cylinder(0.2, DEPTH - 1.4, at=(SIDE, 2.4, 0.1), axis="z", segments=12, color="C08A52", material="Wood")
        for y in (0.7, 1.5):
            for z in (-1, 1):
                p.box((0.22, 0.22, 3.5), at=(SIDE, y, z * 1.7), rot=(z * -7, 0, 0), bevel=0.06, color=SAND, parts=False)
    # A fishing net below them, with floats.
    for i in range(6):
        for lean in (-1, 1):
            for side in (-1, 1):
                x = side * (2.2 + i * 0.92)
                p.prism(
                    rounded(0.1, 2.15, 0),
                    0.1,
                    at=(x, 1.3, FRONT),
                    rot=(0, 0, lean * -28),
                    bevel=0,
                    color=SAND,
                    parts=False,
                )
    p.tube(
        [(-SIDE, 0.4, FRONT), (0, 0.22, FRONT), (SIDE, 0.4, FRONT)],
        0.17,
        color="D9B87C",
        material="Fabric",
        parts=[block((WIDTH - 1, 0.3, 0.3), (0, 0.3, FRONT))],
    )
    for x, color in ((-6.0, GOLD), (-3.9, CORAL), (3.7, CREAM), (5.8, CORAL)):
        p.ball(0.3, at=(x, 0.42, FRONT - 0.12), detail=2, color=color, parts=False)
    # The life ring in the middle.
    with p.group(at=(0, 1.35, FRONT - 0.32)):
        p.torus(0.78, 0.3, axis="z", segments=16, color=CREAM, parts=[rod(1.08, 0.42), rod(0.5, 0.48, color=NAVY)])
        for i in p.repeat_circle(4, radius=0.78, axis="z", start=45):
            p.box((0.5, 0.68, 0.68), bevel=0.16, color=CORAL, parts=False)
        for turn in (45, -45):
            p.box((2.22, 0.46, 0.44), rot=(0, 0, turn), color=CORAL, mesh=False)

    for x in p.mirror("x"):
        p.cylinder(0.46, 3.0, at=(SIDE, 1.4, BACK), segments=14, color="8A5C35", material="Wood")
        p.ball(0.56, at=(SIDE, 3.15, BACK), detail=3, color=CORAL)
        with p.group(at=(SIDE, 0, FRONT), rot=(0, 0, -1.5)):
            p.cylinder(0.46, TOP, at=(0, TOP / 2 - 0.1, 0), segments=16, color="A8703F", material="Wood", wobble=0.008)
            for y in (0.8, 7.8):
                p.torus(0.48, 0.17, at=(0, y, 0), segments=11, color=SAND, parts=False)
            p.cylinder(0.56, 0.8, at=(0, 0.8, 0), color=SAND, mesh=False, material="Fabric")
            _ship_lamp(p)
    # Coral has moved in at one post, a starfish at the other.
    p.blob([lump((0, 0, 0), (0.45, 0.4, 0.4)), *(_branch(a, h) for a, h in ((-38, 1.5), (6, 2.1), (40, 1.3)))],
           at=(-SIDE + 0.5, 0.15, FRONT - 0.5), melt=0.16, triangles=200, color=CORAL, gradient=("D9495A", "FF9A86"),
           parts=[rod(0.2, 1.7, (0.2, 0.8, 0), (0, 0, -16))])  # fmt: skip
    p.prism(star(0.62, 0.42), 0.26, at=(SIDE, 1.95, FRONT - 0.52), rot=(0, 0, 14), color=GOLD, parts=False)
    _lights(p, "FFD98A")
    _line(p, SAND, 0.11)
    for i in _hanging(p, 7):
        _signal_flag(p, i)


def _branch(lean, height):
    a = math.radians(lean)
    return limb((0, 0, 0), (height * math.sin(a), height * math.cos(a), 0), 0.24, 0.16)


def _ship_lamp(p):
    """A brass lantern with a cage, as on a ship's stern."""
    with p.group(at=(0, TOP, 0)):
        p.cylinder(0.68, 0.24, at=(0, 0.04, 0), segments=18, color=BRASS, look="metallic")
        p.cylinder(0.48, 1.05, at=(0, 0.66, 0), bevel=0.1, segments=14, color="FFD98A", look="neon")
        for _ in p.repeat_circle(4, radius=0.56, start=45):
            p.cylinder(0.07, 1.1, at=(0, 0.66, 0), segments=6, color=BRASS, parts=False)
        p.lathe(
            [(0.72, 0), (0.6, 0.3), (0.24, 0.52), (0.2, 0.72), (0, 0.76)],
            at=(0, 1.2, 0),
            segments=12,
            color=NAVY,
            parts=[rod(0.68, 0.3, (0, 0.14, 0)), rod(0.3, 0.4, (0, 0.45, 0))],
        )


def _signal_flag(p, i):
    """Square flags with patterns of our own: a wave, a ball, a cross of spoons."""
    field, mark = ((CORAL, CREAM), (NAVY, GOLD), (CREAM, CORAL), (GOLD, NAVY))[i % 4]
    p.sheet([(-0.68, 0.02), (0.68, 0.02), (0.68, -1.2), (-0.68, -1.2)], 0.13, color=field, curl=p.random.uniform(-10, 10), cell=1.3,
            parts=[block((1.34, 1.2, 0.13), (0, -0.6, 0))])  # fmt: skip
    if i % 2:
        p.cylinder(0.34, 0.24, at=(0, -0.6, 0), axis="z", segments=16, bevel=0.03, color=mark, parts=i != 5)
    else:
        p.box((1.3, 0.34, 0.24), at=(0, -0.6, 0), bevel=0.04, color=mark, parts=i in (0, 6))


# Midnight Manor: a box in a very old theatre --------------------------------------------------------------------------

BONE, VELVET, PLUM, BERRY = "E9E2CF", "5B3A8C", "7A4FB0", "A83A6E"
PUMPKIN, MIDNIGHT, MINT, FLAME = "FF8B3D", "2B2350", "9FFFD0", "FFC45A"


@prop("gallery_manor", file="manor")
def gallery_manor(p):
    """The stand of the haunted house: a theatre box with velvet over the bone railing. No two posts agree on where up is."""
    _floor(p, 1, look="planks", material="WoodPlanks", color="6E5596")
    for i, (x, z) in enumerate(_corners()):
        p.lathe([(0.66, -3.7), (0.34, -3.0), (0.52, -1.9), (0.62, -0.5)], bevel=0,
                at=(x, 0, z), rot=((-2, 1.5, 2, -1)[i], 0, (1.5, -2, -1, 2)[i]), segments=12, color=BONE, gradient=("B5AAC0", "EFE8D6"),
                parts=[rod(0.5, 3.2, (0, -2.1, 0))])  # fmt: skip
    _steps(p, "4A3A72", look="planks", color="6E5596", material="WoodPlanks")

    with p.group(color=BONE, wobble=0.012, material="Marble"):
        p.box((WIDTH - 1.3, 0.34, 0.66), at=(0, 2.44, FRONT), rot=(0, 0, 0.5), bevel=0.15)
        p.box((WIDTH - 1.3, 0.3, 0.44), at=(0, 0.5, FRONT), rot=(0, 0, -0.4))
        for x in p.mirror("x"):
            p.box((0.56, 0.34, DEPTH - 1.6), at=(SIDE, 2.44, 0.1), rot=(0.7, 0, 0), bevel=0.15)
            p.box((0.4, 0.3, DEPTH - 1.6), at=(SIDE, 0.5, 0.1), parts=False)
            for i in p.array(3, (0, 0, 2.0)):
                _baluster(p, (SIDE, 0.6, 0.1), (3, -2, -3)[i], False)
        for i, x in enumerate((-6.0, -4.5, -3.2, 3.2, 4.5, 6.0)):
            _baluster(p, (x, 0.6, FRONT), (-3, 2, -1, 4, -2, 3)[i], i in (0, 1, 4, 5))
    # Velvet over the middle, with a hem of gold and a moth that has been at it.
    folds = [
        (x, 0.62 + 0.42 * abs(math.sin(math.pi * (x + 2.7) / 1.8)) ** 0.6) for x in [i * 0.15 - 2.7 for i in range(37)]
    ]
    cloth = [*folds, (2.7, 2.36), (-2.7, 2.36)]

    def fall(q):
        q = q.copy()
        q[:, 2] += 0.1 * np.sin(q[:, 0] * 3.4) * (2.5 - q[:, 1]).clip(0, 1.6) / 1.6
        return q

    p.sheet(cloth, 0.2, at=(0, 0, FRONT - 0.42), warp=fall, cell=0.5, color=BERRY, gradient=("7C2555", "C24C82"), material="Fabric",
            parts=[block((5.4, 1.6, 0.22), (0, 1.55, 0))])  # fmt: skip
    p.box((5.7, 0.4, 0.86), at=(0, 2.5, FRONT - 0.08), bevel=0.16, color=BERRY, material="Fabric")
    for x in (-2.7, -0.9, 0.9, 2.7):
        p.ball(0.17, at=(x, 0.72, FRONT - 0.46), detail=1, color=BRASS, look="metallic", parts=False)
        p.lathe(
            [(0.22, 0), (0, 0.42)],
            bevel=0,
            segments=8,
            at=(x, 0.22, FRONT - 0.46),
            color=FLAME,
            parts=[orb(0.24, (0, 0.2, 0))] if abs(x) > 1 else False,
        )
    moth = star(0.5, 0.42, 4)
    p.prism(moth, 0.14, at=(1.1, 1.75, FRONT - 0.6), rot=(0, 0, 20), color=PLUM, parts=False)  # a patch where it ate
    p.stitches([(0.72, 1.95, FRONT - 0.7), (1.5, 1.6, FRONT - 0.7)], up=(0, 0, -1), color=BONE, parts=False)

    for x in p.mirror("x"):
        p.box((0.8, 3.0, 0.8), at=(SIDE, 1.4, BACK), rot=(2, 0, -2), color=BONE, material="Marble")
        p.ball((0.52, 0.46, 0.52), at=(SIDE + 0.05, 3.15, BACK), detail=2, color=PLUM)
        with p.group(at=(SIDE, 0, FRONT), rot=(1, 0, -2.5 if x > 0 else 1.5)):
            shaft = [
                (0.62, -0.1),
                (0.62, 0.4),
                (0.42, 0.62),
                (0.36, 4.0),
                (0.48, 4.2),
                (0.34, 4.5),
                (0.32, 7.7),
                (0.62, 8.2),
                (0.66, 8.5),
            ]
            p.lathe(
                shaft,
                segments=12,
                bevel=0,
                color=BONE,
                gradient=("B5AAC0", "F3ECDA"),
                parts=[rod(0.42, 8.5, (0, 4.2, 0))],
                material="Marble",
            )
            _pumpkin_lamp(p)
    _lights(p, FLAME)
    _line(p, "8E7FC0", 0.08)
    for i in _hanging(p, 7):
        _night_paper(p, i)


def _baluster(p, foot, lean, shown):
    """A turned pale that leans a little."""
    p.lathe([(0.17, 0), (0.3, 0.7), (0.15, 1.25), (0.24, 1.75)], at=foot, rot=(0, 0, lean), segments=8, bevel=0,
            parts=[rod(0.23, 1.75, (0, 0.87, 0))] if shown else False)  # fmt: skip


def _pumpkin_lamp(p):
    """A pumpkin with a candle inside looks out over the hole. It has seen better players, but says nothing."""
    with p.group(at=(0, TOP + 0.55, 0)):
        for _ in p.repeat_circle(6, radius=0.42):
            p.ball((0.46, 0.68, 0.5), detail=2, color=PUMPKIN, gradient=("D9622A", "FFA552"), parts=False)
        p.ball((0.92, 0.72, 0.92), color=PUMPKIN, mesh=False)
        for x in (-0.32, 0.32):
            p.prism(
                [(-0.17, -0.13), (0.17, -0.13), (0, 0.2)],
                0.2,
                at=(x, 0.14, -0.86),
                color="FFE27A",
                look="neon",
                parts=[block((0.24, 0.24, 0.2), rot=(0, 0, 45))],
            )
        p.prism(
            softened([(-0.42, 0.02), (0.42, 0.02), (0.24, -0.24), (-0.24, -0.24)], 0.06),
            0.2,
            at=(0, -0.16, -0.88),
            color="FFE27A",
            look="neon",
            parts=[block((0.7, 0.2, 0.2))],
        )
        p.cylinder(0.14, 0.6, at=(0.05, 0.85, 0), rot=(0, 0, -14), segments=8, color="4F7D5C", parts=[rod(0.14, 0.5)])


def _night_paper(p, i):
    """Bats, moons and stars cut from paper."""
    if i % 2 == 0:
        wing = [
            (0, -0.35),
            (0.3, -0.62),
            (0.52, -0.42),
            (0.82, -0.66),
            (1.05, -0.12),
            (0.5, 0.06),
            (0.22, -0.02),
            (0.16, 0.2),
            (0, 0.06),
        ]
        bat = wing + [(-x, y) for x, y in reversed(wing[1:-1])]
        p.prism(bat, 0.18, at=(0, -0.42, 0), color=(PLUM, BERRY)[i // 2 % 2], bevel=0,
                parts=[block((1.9, 0.44, 0.18), (0, -0.24, 0)), block((0.4, 0.62, 0.24), (0, -0.2, 0))])  # fmt: skip
        for x in (-0.1, 0.1):
            p.ball(0.08, at=(x, -0.5, -0.1), detail=1, color=FLAME, parts=False)
    else:
        p.prism(
            star(0.55, 0.52, soft=0),
            0.18,
            at=(0, -0.6, 0),
            color=(MINT, FLAME)[i // 2 % 2],
            bevel=0,
            parts=[block((0.68, 0.68, 0.18), rot=(0, 0, 45))],
        )


# Neon Nebula: a tin toy with a key in its side ------------------------------------------------------------------------

CYAN, PINK, LIME, HULL, INDIGO, ORANGE = "22E3FF", "FF4FD8", "B6FF4A", "C9D2F0", "2C3168", "FF9A3D"


@prop("gallery_nebula", file="nebula")
def gallery_nebula(p):
    """The stand of the toy shelf: a tin saucer deck on rocket feet, edged with neon. Somebody has left the key in."""
    with p.group(look="panels", material="DiamondPlate", color="8792D6"):
        p.box((WIDTH, 0.5, DEPTH), at=(0, -0.25, 0), bevel=0.14)
    p.box((WIDTH - 1.0, 0.7, DEPTH - 1.0), at=(0, -0.75, 0), bevel=0.2, color=INDIGO, parts=False)
    p.box((WIDTH + 0.12, 0.18, 0.18), at=(0, -0.25, -DEPTH / 2 - 0.02), bevel=0.07, color=CYAN, look="neon")
    for x in p.mirror("x"):
        p.box((0.18, 0.18, DEPTH), at=(WIDTH / 2 + 0.02, -0.25, 0), bevel=0.07, color=CYAN, look="neon", parts=False)
    for x, z in _corners():
        p.lathe([(0.98, -3.7), (0.9, -3.4), (0.38, -2.4), (0.62, -0.9)], at=(x, 0, z), segments=12, color=ORANGE,
                gradient=("C9602E", "FFB05C"), look="gloss", parts=[rod(0.55, 2.8, (0, -2.1, 0))])  # fmt: skip
    _steps(p, INDIGO, color=HULL, material="Metal")

    # A tube of tin with a line of neon in it, on springs.
    tin = dict(color=HULL, look="metallic")
    p.cylinder(0.26, WIDTH - 1.2, at=(0, 2.35, FRONT), axis="x", segments=16, **tin)
    p.cylinder(0.12, WIDTH - 1.4, at=(0, 2.35, FRONT - 0.2), axis="x", segments=8, color=CYAN, look="neon")
    p.cylinder(0.16, WIDTH - 1.2, at=(0, 0.45, FRONT), axis="x", segments=12, **tin)
    for x in p.mirror("x"):
        p.cylinder(0.26, DEPTH - 1.4, at=(SIDE, 2.35, 0.1), axis="z", segments=16, **tin)
        p.cylinder(
            0.12, DEPTH - 1.5, at=(SIDE + 0.2, 2.35, 0.1), axis="z", segments=8, color=CYAN, look="neon", parts=False
        )
        for _ in p.array(2, (0, 0, 2.6)):
            _spring(p, (SIDE, 0.35, 0.1), False)
    for x in (-6.0, -4.4, -2.8, 2.8, 4.4, 6.0):
        _spring(p, (x, 0.35, FRONT), True)
    # The badge of the toy maker: a ball with a ring round it.
    with p.group(at=(0, 1.4, FRONT - 0.1)):
        p.cylinder(1.0, 0.3, axis="z", segments=28, color=INDIGO, material="Metal")
        p.torus(1.0, 0.13, axis="z", at=(0, 0, -0.06), segments=28, color=PINK, look="neon", parts=False)
        p.ball((0.5, 0.5, 0.22), at=(0, 0, -0.14), detail=3, color=CREAM)
        p.torus(0.78, 0.09, axis="z", at=(0, 0, -0.26), rot=(62, 0, 24), segments=22, color=ORANGE, parts=False)
        p.box((1.7, 0.16, 0.1), at=(0, 0, -0.34), rot=(0, 0, 24), color=ORANGE, mesh=False)

    for x in p.mirror("x"):
        p.cylinder(0.4, 3.0, at=(SIDE, 1.4, BACK), segments=16, color=PINK, look="gloss")
        p.ball(0.5, at=(SIDE, 3.1, BACK), detail=3, **tin)
        with p.group(at=(SIDE, 0, FRONT)):
            shaft = [
                (0.7, -0.1),
                (0.66, 0.45),
                (0.36, 0.8),
                (0.3, 4.2),
                (0.42, 4.35),
                (0.42, 4.65),
                (0.28, 4.8),
                (0.26, 7.9),
                (0.5, 8.5),
            ]
            p.lathe(shaft, segments=12, bevel=0, parts=[rod(0.34, 8.5, (0, 4.2, 0))], **tin)
            p.torus(0.42, 0.11, at=(0, 4.5, 0), segments=12, color=PINK, look="neon", parts=[rod(0.46, 0.26)])
            _star_lamp(p)
    p.key(1.5, at=(-WIDTH / 2, -0.75, 1.0), rot=(0, 90, 0), parts=False)
    _lights(p, CYAN)
    _line(p, INDIGO, 0.09)
    for i in _hanging(p, 9):
        _tin_charm(p, i)


def _spring(p, foot, shown):
    """A tin spring: a saw-tooth outline that is turned, which looks like one from two studs away."""
    turns = 4
    saw = [
        (radius, 0.1 + 1.85 * (i + shift) / turns) for i in range(turns) for radius, shift in ((0.14, 0), (0.27, 0.5))
    ]
    p.lathe(
        [*saw, (0.14, 1.95)],
        at=foot,
        segments=8,
        bevel=0,
        color=HULL,
        look="metallic",
        parts=[rod(0.2, 1.9, (0, 0.98, 0))] if shown else False,
    )


def _star_lamp(p):
    """A star that glows, on a dish."""
    p.lathe(
        [(0.3, 0), (0.95, 0.35), (0.9, 0.48), (0.2, 0.25), (0, 0.25)],
        at=(0, TOP - 0.1, 0),
        segments=14,
        bevel=0.04,
        color=PINK,
        look="gloss",
        parts=[rod(0.85, 0.24, (0, 0.3, 0))],
    )
    p.prism(
        star(0.95, 0.56),
        0.5,
        at=(0, TOP + 1.2, 0),
        bevel=0.1,
        color="FFE27A",
        look="neon",
        parts=[block((1.05, 1.05, 0.44)), block((1.05, 1.05, 0.4), rot=(0, 0, 45))],
    )


def _tin_charm(p, i):
    """Pennants with a planet or a star between them, all glow."""
    if i % 2 == 0:
        color = (CYAN, PINK, LIME, ORANGE)[i // 2 % 4]
        p.prism(
            [(-0.5, 0.02), (0.5, 0.02), (0, -1.1)],
            0.13,
            bevel=0.04,
            color=color,
            look="gloss",
            parts=[block((0.6, 0.6, 0.14), (0, -0.4, 0), (0, 0, 45))] if i % 4 == 0 else False,
        )
    else:
        p.ball(0.36, at=(0, -0.62, 0), detail=2, color=(ORANGE, CREAM)[i // 2 % 2], look="gloss")
        p.torus(0.54, 0.07, at=(0, -0.62, 0), rot=(24, 0, 18), segments=9, color=CYAN, look="neon", parts=False)
