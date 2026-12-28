"""Houses and landmarks of Frosty Hollow: three cottages, the porridge bowl, the snow globe, the ski arch."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK, WOOD
from golfkit.shapes import block, limb, lump, orb, rod, rounded, triangle

from .frost_people import TEAL, carrot
from .frost_scenery import CANDY, CHOCOLATE, NIGHT, SNOW, WINDOW


def window(p, at, size=(1.3, 1.5), turn=0, shutters=None, plain=False):
    """A warm window with a cross, a snowy sill and shutters."""
    w, t = size
    with p.group(at=at, rot=(0, turn, 0)):
        p.box((w, t, 0.16), look="neon", color=WINDOW)
        p.box((w + 0.36, 0.24, 0.3), at=(0, t / 2 + 0.05, 0), color=CREAM, parts=False)
        p.box((0.16, t, 0.26), color=CREAM, parts=False if plain else None)
        p.box((w, 0.16, 0.26), color=CREAM, parts=False)
        p.box((w + 0.5, 0.3, 0.6), at=(0, -t / 2 - 0.08, -0.12), bevel=0.12, **SNOW, parts=False if plain else None)
        if shutters:
            for side in (-1, 1):
                p.box(
                    (0.62, t + 0.2, 0.18),
                    at=(side * (w / 2 + 0.36), 0, 0),
                    color=shutters,
                    material="WoodPlanks",
                    parts=False if plain else None,
                )


def snow_roof(p, wide, deep, y, high, over=0.8, wood=CHOCOLATE):
    """A gable roof whose ridge runs along Z: boards, and on them a fat quilt of snow with a wavy edge."""
    half = wide / 2 + over
    rise = high * half / (wide / 2)
    slope = math.degrees(math.atan2(rise, half))
    long = math.hypot(half, rise)
    top = y + high
    for side in (-1, 1):
        middle = (side * half / 2, top - rise / 2, 0)
        p.box(
            (long + 0.2, 0.3, deep + 2 * over), at=middle, rot=(0, 0, -side * slope), color=wood, material="WoodPlanks"
        )
    puffs, cover = [], []
    n = 3
    for side in (-1, 1):
        for i in range(4):
            share = (i + 0.3) / 3.7
            for k in range(n):
                z = (deep + over) * (k / (n - 1) - 0.5)
                puffs.append(
                    lump(
                        (side * half * share, top - rise * share + 0.42, z),
                        (0.24 * long, 0.72 + 0.1 * math.sin(4 * i + 3 * k), 0.34 * deep),
                        rot=(0, 0, -side * slope),
                    )
                )
        puffs.append(
            limb(
                (side * half * 0.5, top - rise * 0.5 + 0.35, -deep / 2 - over / 2),
                (side * half * 0.5, top - rise * 0.5 + 0.35, deep / 2 + over / 2),
                0.55,
            )
        )
        cover.append(
            block(
                (long + 0.45, 0.75, deep + 2 * over + 0.3),
                (side * half / 2 * 1.0, top - rise / 2 + 0.5, 0),
                (0, 0, -side * slope),
            )
        )
    p.blob(puffs, melt=0.7, triangles=1000, **SNOW, parts=cover)


def chimney(p, at, tall=2.6, smoke=True):
    x, y, z = at
    p.box((1.15, tall, 1.15), foot=at, look="brick", color="B5624B", material="Brick")
    p.box((1.45, 0.42, 1.45), at=(x, y + tall, z), bevel=0.18, **SNOW)
    if smoke:
        p.effect("chimney_smoke", (x, y + tall + 0.4, z))


def door(p, at, color=CANDY, turn=0):
    """A round-topped door with a wreath."""
    with p.group(at=at, rot=(0, turn, 0)):
        shape = [(-0.95, 0), (0.95, 0), (0.95, 1.9), (0.67, 2.57), (0, 2.85), (-0.67, 2.57), (-0.95, 1.9)]
        p.prism([(1.22 * x, 1.09 * y) for x, y in shape], 0.2, at=(0, 0, 0.05), bevel=0.05, color=CREAM, parts=False)
        p.prism(
            shape,
            0.3,
            at=(0, 0, -0.05),
            bevel=0.07,
            color=color,
            material="WoodPlanks",
            parts=[block((1.8, 2.6, 0.3), (0, 1.3, 0))],
        )
        p.torus(
            0.42, 0.17, at=(0, 1.75, -0.26), axis="z", color="37805E", parts=[rod(0.55, 0.16, (0, 0, 0), (90, 0, 0))]
        )
        p.ball(0.12, at=(0.62, 1.2, -0.28), detail=1, color=WINDOW, parts=False)
        p.box((2.4, 0.36, 1.0), at=(0, 0.1, -0.5), bevel=0.14, **SNOW)


def walls(p, wide, deep, tall, high, color, beams=CHOCOLATE):
    """Plaster, gables and corner beams."""
    p.box((wide, tall, deep), foot=(0, 0, 0), bevel=0.1, color=color)
    gable = [(-wide / 2, 0), (wide / 2, 0), (0, high)]
    p.prism(gable, deep - 0.05, at=(0, tall, 0), bevel=0.05, color=color, parts=[*triangle(gable, deep - 0.05)])
    for x in (-1, 1):
        for z in (-1, 1):
            p.box(
                (0.5, tall, 0.5),
                foot=(x * (wide / 2 - 0.1), 0, z * (deep / 2 - 0.1)),
                color=beams,
                material="Wood",
                parts=None if z < 0 else False,
            )
    p.box((wide + 0.2, 0.42, 0.3), at=(0, tall, -deep / 2), color=beams, material="Wood")


@prop("cottage_a", file="frost")
def cottage_a(p):
    """The baker's: broad, cream coloured, red shutters. 9 wide, 9 high."""
    walls(p, 8, 6.4, 4.2, 3.6, "F8E7CF")
    snow_roof(p, 8, 6.4, 4.2, 3.6)
    door(p, (1.7, 0, -3.25))
    window(p, (-1.7, 2.3, -3.25), shutters=CANDY)
    window(p, (0, 5.7, -3.25), (1.1, 1.1), plain=True)
    window(p, (4.05, 2.4, 0), turn=-90, plain=True)
    window(p, (-4.05, 2.4, 0), turn=90, plain=True)
    chimney(p, (-2.4, 5.6, 1.4), 3.0)


@prop("cottage_b", file="frost")
def cottage_b(p):
    """Tall and narrow, sky blue, with a balcony full of snow. 7 wide, 12 high."""
    walls(p, 5.6, 5.4, 6.4, 3.3, "9CC9E4")
    snow_roof(p, 5.6, 5.4, 6.4, 3.3)
    door(p, (0, 0, -2.75), color=WINDOW)
    for x in (-1.35, 1.35):
        window(p, (x, 5.1, -2.75), (1.1, 1.4))
    window(p, (0, 7.8, -2.75), (1.0, 1.0), plain=True)
    window(p, (2.85, 3.2, 0), turn=-90, plain=True, shutters=CANDY)
    window(p, (-2.85, 3.2, 0), turn=90, plain=True, shutters=CANDY)
    p.box((5.2, 0.3, 1.2), at=(0, 3.7, -3.3), color=CHOCOLATE, material="WoodPlanks")
    p.box((5.2, 0.3, 0.24), at=(0, 4.6, -3.8), bevel=0.1, **SNOW)
    for i in p.array(5, (1.15, 0, 0)):
        p.cylinder(0.12, 0.9, at=(0, 4.1, -3.8), color=CREAM, parts=[rod(0.1, 0.9)] if i % 2 == 0 else False)
    chimney(p, (1.7, 7.8, 1.0), 2.8)


@prop("cottage_c", file="frost")
def cottage_c(p):
    """A round hut like a cake: berry walls, a snow cap that is too big, a crooked stove pipe. 7 wide, 9 high."""
    p.lathe(
        [(2.9, 0), (3.0, 0.3), (2.8, 4.0), (0, 4.1)],
        bevel=0.1,
        segments=20,
        color="F0A08C",
        parts=[rod(2.85, 4.0, (0, 2, 0))],
    )
    p.lathe(
        [(3.02, 0), (3.1, 0.7), (2.9, 0.8)],
        bevel=0.1,
        segments=20,
        color=CHOCOLATE,
        material="Wood",
        parts=[rod(3.05, 0.7, (0, 0.35, 0))],
    )
    p.lathe(
        [(3.9, 3.7), (4.0, 4.1), (3.5, 5.0), (2.0, 6.6), (0.6, 7.7), (0, 7.8)],
        bevel=0.2,
        smooth=True,
        segments=22,
        **SNOW,
        parts=[
            rod(3.8, 0.8, (0, 4.1, 0)),
            rod(3.2, 0.9, (0, 4.8, 0)),
            rod(2.4, 1.0, (0, 5.6, 0)),
            orb((1.7, 1.6, 1.7), (0, 6.4, 0)),
        ],
    )
    door(p, (0, 0, -2.95), color=TEAL)
    for turn in (62, -62, 180):
        a = math.radians(turn)
        window(p, (-2.86 * math.sin(a), 2.5, -2.86 * math.cos(a)), (1.1, 1.3), turn=turn, plain=True)
    p.tube(
        [(1.5, 5.4, 0.6), (1.7, 7.2, 0.6), (2.2, 7.8, 0.6), (2.2, 8.9, 0.6)],
        0.34,
        smooth=False,
        look="metal",
        color="7E8EA6",
        material="Metal",
        parts=[rod(0.34, 2.4, (1.65, 6.5, 0.6)), rod(0.34, 1.4, (2.2, 8.2, 0.6))],
    )
    p.cone(0.75, 0.5, foot=(2.2, 8.95, 0.6), **SNOW)
    p.effect("chimney_smoke", (2.2, 9.6, 0.6))


@prop("porridge_bowl", file="frost")
def porridge_bowl(p):
    """A steaming bowl for a giant's breakfast, 15 wide. Its rim lies at y = 0.6 above its middle, the foot 4 below."""
    p.handmade = 0
    p.lathe(
        [(3.6, -4), (3.9, -3.5), (5.6, -2.8), (7.2, -1.0), (7.5, 0.4), (7.45, 0.6), (7.0, 0.6), (6.8, -0.5), (0, -0.7)],
        bevel=0.12,
        segments=30,
        color="3A93A7",
        gradient=("27496D", "4FB0C4"),
        parts=[rod(7.4, 1.5, (0, -0.15, 0)), rod(6.6, 1.4, (0, -1.6, 0)), rod(5.0, 1.6, (0, -3.0, 0))],
    )
    p.torus(7.3, 0.26, at=(0, 0.55, 0), color=CREAM, parts=[rod(7.5, 0.22)])
    for _ in p.repeat_circle(12, radius=7.25):
        p.ball((0.7, 0.42, 0.16), at=(0, -0.45, 0), rot=(12, 0, 0), detail=2, color=CREAM, parts=False)
    p.cylinder(6.95, 0.5, at=(0, 0.02, 0), color="F3DDB0", material="Sand", parts=[rod(6.95, 0.62, (0, 0.36, 0))])
    dollops = [
        lump((4.4 * math.cos(a), 0.2, 4.4 * math.sin(a)), (1.9, 0.42, 1.5), rot=(0, 40 * k, 0))
        for k, a in enumerate(math.tau * n / 7 for n in range(7))
    ]
    p.blob(
        [*dollops, lump((0, 0.2, 0), (2.4, 0.5, 2.2))],
        melt=0.6,
        triangles=700,
        color="FBEBC8",
        parts=[orb((2.2, 0.45, 2), (3.9, 0.4, 2.6)), orb((2, 0.4, 2.2), (-3.4, 0.4, -3.4))],
    )
    p.box((1.9, 0.5, 1.9), at=(2.6, 0.75, -3.4), rot=(3, 24, 0), bevel=0.2, color="FFD766")
    berries = [(-4.4, 2.8), (-3.4, 3.6), (-4.9, 1.6), (4.6, 2.9), (3.6, 4.0), (0.6, -5.1), (-0.7, -4.8), (-4.8, -1.8)]
    for i, (x, z) in enumerate(berries):
        p.ball((0.62, 0.55, 0.62), at=(x, 0.78, z), detail=2, color=CANDY if i % 3 == 0 else "4B5CA8")
    p.effect("steam", (0, 1.2, 0), scale=2.2)


@prop("spoon", file="frost")
def spoon(p):
    """A tin spoon big enough to putt over: 18.6 long along Z, its floor at y = 0. The solids are here too."""
    p.handmade = 0
    # Its rounded ends lie on the felt, a finger's breadth above it, so that nothing shimmers through.
    p.prism(
        rounded(3.7, 18.6, 1.3),
        0.5,
        axis="y",
        at=(0, -0.19, 0),
        bevel=0.05,
        look="metallic",
        color="C9D6E4",
        material="Metal",
        parts=[block((3.7, 18.6, 0.5))],
    )
    p.solid("Box", "Metal", (3.7, 0.5, 18.6), at=(0, -0.25, 0))
    for side in (-1, 1):
        p.cylinder(0.24, 18.6, at=(side * 1.7, 0.3, 0), axis="z", look="metallic", color="E3ECF5", material="Metal")
        for z in (-9.3, 9.3):
            p.ball(0.3, at=(side * 1.7, 0.3, z), detail=2, look="metallic", color="E3ECF5", parts=False)
        p.solid("Box", "Metal", (0.44, 0.9, 18.6), at=(side * 1.72, 0.1, 0))
    p.lathe(
        [(0.5, -1.0), (2.8, -0.62), (3.6, -0.3), (3.45, -0.24), (2.7, -0.5), (0, -0.7)],
        at=(0, 0, 0),
        bevel=0.06,
        segments=28,
        look="metallic",
        color="B7C6D8",
        material="Metal",
        parts=[rod(3.6, 0.3, (0, -0.42, 0))],
    )
    for z in (-7.4, 7.4):
        p.prism(
            [(0, -0.7), (0.75, 0.15), (0.42, 0.6), (0, 0.3), (-0.42, 0.6), (-0.75, 0.15)],
            0.05,
            axis="y",
            at=(0, 0.06, z),
            bevel=0.02,
            color=CANDY,
            parts=False,
        )


@prop("ski_arch", file="frost")
def ski_arch(p):
    """Two giant skis crossed over the in-run, flags on top, a clock that has stopped at breakfast. 13 wide, 13 high."""
    for side in (-1, 1):
        with p.group(at=(side * 5.7, 0, 0), rot=(0, 0, side * 6)):
            p.box(
                (1.3, 11.5, 0.45),
                foot=(0, -1.5, 0),
                bevel=0.16,
                color=CANDY if side < 0 else TEAL,
                material="WoodPlanks",
            )
            p.box((0.34, 9.5, 0.1), foot=(0, -0.6, -0.26), color=CREAM, parts=False)
            p.box(
                (1.3, 1.7, 0.45),
                at=(0, 10.6, 0.36),
                rot=(26, 0, 0),
                bevel=0.2,
                color=CANDY if side < 0 else TEAL,
                material="WoodPlanks",
            )
            p.box((1.5, 0.5, 0.9), at=(0, 4.6, 0), color=INK)
    p.box((11.6, 1.7, 0.5), at=(0, 9.4, 0), look="planks", color=WOOD, material="WoodPlanks")
    p.blob(
        [lump((x, 10.35, 0), (1.5, 0.42, 0.55)) for x in (-4.4, -2.2, 0.1, 2.3, 4.5)],
        melt=0.4,
        triangles=260,
        **SNOW,
        parts=[block((11.8, 0.5, 0.9), (0, 10.35, 0))],
    )
    p.cylinder(1.2, 0.5, at=(0, 9.4, -0.3), axis="z", color=CREAM)
    p.box((0.2, 0.85, 0.12), at=(0.02, 9.72, -0.6), color=INK)
    p.box((0.65, 0.2, 0.12), at=(0.25, 9.4, -0.6), color=INK)
    for x, color in ((-3.4, WINDOW), (3.4, WINDOW)):
        p.prism(
            [(-0.7, 0.6), (0.7, 0.6), (0, -0.8)],
            0.16,
            at=(x, 9.4, -0.36),
            bevel=0.03,
            color=color,
            parts=[block((0.9, 0.9, 0.16), (0, 0, 0), (0, 0, 45))],
        )


@prop("globe_glass", file="frost")
def globe_glass(p):
    """The snow globe without its floor. Its middle is 6 above the origin, the glass has a radius of 17, the wooden foot
    reaches down to -5; the door is at the back (+Z), where the lane comes in."""
    p.handmade = 0
    p.ball(17, at=(0, 6, 0), detail=9, look="clear", color="8CCBEA", parts=[orb(17, color="A9DCF2")])
    # Two bent reflections say "glass" without any milk in front of the town.
    for turn, low, high in ((-22, 28, 62), (-12, 46, 60), (158, 30, 60)):
        arc = [math.radians(low + (high - low) * k / 7) for k in range(8)]
        with p.group(at=(0, 6, 0), rot=(0, turn, 0)):
            p.tube([(17.02 * math.cos(a), 17.02 * math.sin(a), 0) for a in arc], [0.1, 0.24, 0.32, 0.34, 0.34, 0.32, 0.24, 0.1], smooth=False, color="F4FBFF", look="gloss", parts=False)
    p.lathe(
        [(17.6, -5), (17.8, -4.2), (16.9, -3.6), (16.4, -2.2), (16.9, -1.4), (16.6, -1.0), (15.2, -1.0)],
        bevel=0.14,
        segments=56,
        look="timber",
        color="8C5F41",
        material="Wood",
        parts=[rod(17.6, 1.4, (0, -4.3, 0)), rod(16.5, 2.6, (0, -2.4, 0))],
    )
    p.torus(16.65, 0.3, at=(0, -1.35, 0), look="metallic", color="FFCF6B", material="Metal", parts=[rod(16.95, 0.5)])
    p.lathe(
        [(0.2, 22.4), (1.6, 22.5), (1.9, 22.9), (1.0, 23.4), (0.7, 24.2), (0, 24.3)],
        bevel=0.12,
        segments=20,
        look="metallic",
        color="FFCF6B",
        material="Metal",
        parts=[rod(1.8, 0.6, (0, 22.9, 0)), orb(0.9, (0, 23.8, 0))],
    )


@prop("globe_door", file="frost")
def globe_door(p):
    """The doorway of the globe: a wooden arch 10 wide with a snowy hood and two lanterns; the wings stand open."""
    for side in (-1, 1):
        p.box((0.9, 6.4, 1.8), foot=(side * 5.4, -1, 0), color=CHOCOLATE, material="Wood")
        with p.group(at=(side * 5.7, 0, 1.0), rot=(0, side * 62, 0)):
            p.box((3.6, 5.4, 0.3), at=(side * 1.8, 2.9, 0), look="planks", color=CANDY, material="WoodPlanks")
            p.box((1.5, 1.6, 0.36), at=(side * 1.8, 3.9, 0), look="neon", color=WINDOW)
        p.box((0.8, 1.1, 0.8), at=(side * 5.4, 4.2, 1.35), look="neon", color=WINDOW)
        p.box((1.0, 0.25, 1.0), at=(side * 5.4, 4.85, 1.35), color=NIGHT)
    p.prism(
        [(-6.2, 0), (6.2, 0), (6.2, 0.9), (3.4, 2.4), (0, 3.0), (-3.4, 2.4), (-6.2, 0.9)],
        1.9,
        at=(0, 5.3, 0),
        bevel=0.14,
        look="planks",
        color=WOOD,
        material="WoodPlanks",
        parts=[
            block((12.2, 1.0, 1.9), (0, 0.5, 0)),
            block((8.4, 1.3, 1.9), (0, 1.5, 0)),
            block((4.4, 0.8, 1.9), (0, 2.5, 0)),
        ],
    )
    p.blob(
        [
            lump((x, 8.5 - 0.055 * x * x, 0), (1.9, 0.62, 1.35), rot=(0, 0, -5.5 * x))
            for x in (-5.4, -3.4, -1.2, 1.2, 3.4, 5.4)
        ],
        melt=0.5,
        triangles=420,
        **SNOW,
        parts=[
            block((5.0, 0.7, 2.4), (0, 8.4, 0)),
            block((4.2, 0.7, 2.4), (4.4, 7.4, 0), (0, 0, -26)),
            block((4.2, 0.7, 2.4), (-4.4, 7.4, 0), (0, 0, 26)),
        ],
    )


@prop("tiny_house", file="frost")
def tiny_house(p):
    """A toy house with solid walls that stands in the snow globe, 2.6 wide, 5 high. tint: its walls."""
    p.handmade = 0
    p.box((2.6, 2.5, 2.2), foot=(0, 0, 0), bevel=0.12, tint=True, color="F8E7CF")
    p.solid("Box", "Wood", (2.6, 5, 2.2), at=(0, 2.4, 0))
    gable = [(-1.3, 0), (1.3, 0), (0, 1.5)]
    p.prism(gable, 2.1, at=(0, 2.5, 0), bevel=0.05, tint=True, color="F8E7CF", parts=[*triangle(gable, 2.1)])
    for side in (-1, 1):
        p.box((2.35, 0.55, 2.9), at=(side * 0.85, 3.45, 0), rot=(0, 0, -side * 48), bevel=0.24, **SNOW)
    p.box((0.75, 1.3, 0.16), foot=(0.5, 0, -1.12), bevel=0.06, color=CHOCOLATE)
    p.box((0.7, 0.7, 0.16), at=(-0.6, 1.4, -1.12), bevel=0.06, look="neon", color=WINDOW)
    p.cylinder(0.3, 0.16, at=(0, 3.0, -1.08), axis="z", look="neon", color=WINDOW)


@prop("tiny_tower", file="frost")
def tiny_tower(p):
    """The clock tower of the toy village: round, so that balls slide off it. 8 high."""
    p.handmade = 0
    p.cylinder(1.15, 4.6, foot=(0, 0, 0), color="F0A08C")
    p.solid("Cylinder", "Wood", (6, 2.3, 2.3), at=(0, 2.9, 0), rot=(0, 0, 90))
    p.cylinder(1.26, 0.5, foot=(0, 0, 0), color=CHOCOLATE, material="Wood")
    for turn in (0, 180):
        with p.group(rot=(0, turn, 0)):
            p.cylinder(0.62, 0.2, at=(0, 3.6, -1.12), axis="z", color=CREAM)
            p.box((0.12, 0.45, 0.1), at=(0, 3.78, -1.26), color=INK, parts=False)
            p.box((0.36, 0.12, 0.1), at=(0.14, 3.6, -1.26), color=INK, parts=False)
    p.lathe(
        [(1.75, 4.4), (1.7, 4.8), (0.75, 6.4), (0.2, 7.6), (0, 7.6)],
        bevel=0.14,
        segments=16,
        **SNOW,
        parts=[rod(1.7, 0.5, (0, 4.65, 0)), rod(1.2, 0.9, (0, 5.3, 0)), rod(0.65, 1.0, (0, 6.2, 0))],
    )
    p.ball(0.32, at=(0, 7.75, 0), detail=2, look="metallic", color="FFCF6B")


@prop("snow_bank", file="frost")
def snow_bank(p):
    """A cushion of snow and straw behind a green, 17 wide, 5 high, soft for the ball."""
    p.handmade = 0
    p.solid("Box", "Rough", (17, 7, 2), at=(0, 1.5, 0))
    p.blob(
        [lump((x, 1.4 + 0.5 * math.sin(2 * x), 0.2), (2.6, 3.0, 1.6)) for x in (-7, -4.2, -1.4, 1.4, 4.2, 7)],
        melt=0.8,
        triangles=700,
        **SNOW,
        parts=[
            block((17, 4.0, 2.2), (0, 1.8, 0)),
            *(orb((2.7, 1.1, 1.5), (x, 3.7 + 0.3 * math.sin(2 * x), 0)) for x in (-6, -2, 2, 6)),
        ],
    )
    for x in (-6.4, 0.6, 5.6):
        p.box((2.6, 1.8, 0.5), at=(x, 1.2, -1.2), rot=(0, 4 * x, 0), look="hay", color="E9C46A", material="Sand")
    carrot(p, (-3, 2.6, -1.6), (-70, 20, 0), 1.6)


@prop("snow_step", file="frost")
def snow_step(p):
    """Snow trodden flat over a rail where the snowballs cross, 5 wide along Z."""
    p.handmade = 0
    p.blob(
        [lump((0, 0.5, z), (1.5, 0.95, 1.5)) for z in (-1.4, 0, 1.4)],
        melt=0.8,
        triangles=260,
        floor=-0.6,
        **SNOW,
        parts=[block((1.7, 1.7, 4.6), (0, 0.5, 0)), rod(0.85, 4.6, (0, 0.55, 0), (90, 0, 0))],
    )
