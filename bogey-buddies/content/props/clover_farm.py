"""Clover Hills: buildings, machines and all the things that lie about on a farm."""

import math

import numpy as np
import shapely

from golfkit.props import prop
from golfkit.shading import BERRY, CREAM, INK, RED, SKY, SUN, TIN, WOOD
from golfkit.shapes import block, lump, orb, rod, rounded, star, wedge

DARK, STRAW = "8A5C35", "F2C75C"
GAMBREL = [(-10, 0), (-10, 8.6), (-7.2, 13.4), (0, 17.2), (7.2, 13.4), (10, 8.6), (10, 0)]


def _roof(p, depth, color="8C4A3A", middle=0.0, sides=(1, -1)):
    """Four slabs of shingles over a gambrel gable, with cream boards along the front."""
    for side in sides:
        for (x0, y0), (x1, y1), over in (((10, 8.6), (7.2, 13.4), 0.9), ((7.2, 13.4), (0, 17.2), 0.15)):
            long = math.hypot(x1 - x0, y1 - y0)
            tilt = math.degrees(math.atan2(y1 - y0, x0 - x1))
            nx, ny = (y1 - y0) / long, (x0 - x1) / long
            mx, my = (
                (x0 + x1) / 2 + nx * 0.3 + over / 2 * (x0 - x1) / long,
                (y0 + y1) / 2 + ny * 0.3 - over / 2 * (y1 - y0) / long,
            )
            p.box(
                (long + over, 0.6, depth),
                at=(side * mx, my, middle),
                rot=(0, 0, -side * tilt),
                bevel=0.15,
                look="shingles",
                color=color,
                material="Slate",
                grain="x",
                parts=[block((long + over, 0.6, depth), color=color)],
            )
            for z in (-1, 1):
                p.box(
                    (long + over, 0.95, 0.5),
                    at=(side * mx, my - 0.05, middle + z * (depth / 2 - 0.1)),
                    rot=(0, 0, -side * tilt),
                    bevel=0.1,
                    color=CREAM,
                    material="Wood",
                    parts=z == -1,
                )


def _plank_wall(p, outline, depth, z, color=RED, **more):
    p.prism(outline, depth, at=(0, 0, z), look="planks", grain="y", bevel=0.1, color=color, material="WoodPlanks", **more)


@prop("barn", file="clover")
def barn(p):
    """The big red barn, 22 wide, 19 high, 15 deep. Its door slides open and shut, and somebody looks out."""
    p.handmade = 0
    door = shapely.box(-3.2, -1, 3.2, 7.2)
    window = shapely.Point(0, 11.8).buffer(1.6, quad_segs=6)
    gable = shapely.Polygon(GAMBREL)
    _plank_wall(p, gable.difference(door).difference(window), 0.8, -6.6, parts=[
        *(block((6.8, 8.6, 0.8), (x * 6.6, 4.3, 0)) for x in (-1, 1)), block((6.4, 1.4, 0.8), (0, 7.9, 0)), *(block((6.0, 4.6, 0.8), (x * 4.6, 10.9, 0)) for x in (-1, 1)),
        *(wedge((0.8, 4.7, 2.8), (x * 8.6, 10.9, 0), (0, -90 * x, 0)) for x in (-1, 1)), *(wedge((0.8, 3.8, 7.2), (x * 3.6, 15.1, 0), (0, -90 * x, 0)) for x in (-1, 1)),
    ])  # fmt: skip
    p.prism(
        gable.buffer(-0.2),
        12.6,
        at=(0, 0, 0.2),
        bevel=0.05,
        color="4A2C2A",
        parts=[block((19.6, 8.6, 13.0), (0, 4.3, 0.4), color="B8432A", material="WoodPlanks")],
    )
    for _ in p.mirror("x"):
        p.box((0.6, 8.6, 13.2), at=(9.8, 4.3, 0.2), look="planks", color=RED, material="WoodPlanks", bevel=0.1, parts=False)
        p.box((0.9, 8.8, 0.5), at=(9.7, 4.3, -7.0), bevel=0.12, color=CREAM, material="Wood")
        p.box((0.6, 7.6, 0.4), at=(3.5, 3.7, -7.05), bevel=0.1, color=CREAM, material="Wood")
    p.box((13.6, 0.5, 0.6), at=(3.0, 7.75, -7.2), bevel=0.12, color=TIN, look="metallic")
    p.box((20.4, 0.55, 0.4), at=(0, 8.9, -7.05), bevel=0.1, color=CREAM, material="Wood")
    _roof(p, 15.6, middle=0.0)
    # The hay window with its round frame and a bale that wants out.
    p.torus(
        1.75,
        0.3,
        at=(0, 11.8, -7.0),
        axis="z",
        segments=24,
        color=CREAM,
        parts=[rod(2.0, 0.3, (0, 0, 0.0), (90, 0, 0)), rod(1.55, 0.34, (0, 0, 0), (90, 0, 0), color="3A2622")],
    )
    p.blob(
        [lump((0, 11.0, -6.7), (1.4, 0.8, 0.8)), lump((0.5, 11.5, -6.9), (0.8, 0.6, 0.6))],
        bumpy=0.2,
        triangles=160,
        look="hay",
        color=STRAW,
        material="Grass",
    )
    p.button(0.7, at=(0, 14.9, -7.05), rot=(-90, 0, 0), color=SUN, parts=[rod(0.7, 0.2)])
    # The sheep behind the door bobs into the gap; the door slides on its rail.
    from .clover_animals import head

    peek = p.decor("Slide", (0, 0, 0), (1.6, 0, 0), 8.0, dwell=0.45, phase=0.0)
    with p.group(at=(-1.6, 0.6, -5.7), scale=1.25, decor=peek):
        p.ball((1.25, 1.2, 1.2), at=(0, 1.6, 0.6), detail=2, color="FBF3E2", material="Fabric")
        head(p, at=(0, 2.4, -0.8), decor=peek)
    slide = p.decor("Slide", (0, 0, 0), (5.4, 0, 0), 8.0, dwell=0.4, phase=0.06)
    with p.group(at=(0.1, 3.65, -7.35), decor=slide):
        p.box((6.6, 7.2, 0.4), look="planks", color="D34E2C", material="WoodPlanks", bevel=0.1)
        for y in (-3.3, 3.3):
            p.box((6.6, 0.6, 0.24), at=(0, y, -0.25), bevel=0.08, color=CREAM, material="Wood")
        for x in (-3.0, 3.0):
            p.box((0.6, 7.2, 0.24), at=(x, 0, -0.25), bevel=0.08, color=CREAM, material="Wood")
        p.box((8.0, 0.6, 0.22), at=(0, 0, -0.25), rot=(0, 0, 45), bevel=0.08, color=CREAM, material="Wood")
    # A weather vane with the key that winds the farm.
    p.cylinder(0.16, 2.6, at=(0, 18.4, -4), color=INK)
    turn = p.decor("Spin", (0, 20.0, -4), (0, 1, 0), 9)
    p.key(3.0, at=(0, 19.4, -4), rot=(90, 0, 0), decor=turn)
    p.box((20.8, 3.0, 14.4), at=(0, -1.5, 0.2), bevel=0.2, look="stone", color="B9A58C", material="Cobblestone")
    p.solid("Box", "Wood", (20, 14, 13.6), at=(0, 7, 0))
    p.solid("Box", "Wood", (9, 9, 1.4), at=(0, 4.0, -7.3))


@prop("silo", file="clover")
def silo(p):
    """A cream silo with a sky-blue dome, 6 wide and 18 high."""
    p.lathe(
        [(0, 0), (3.1, 0), (3.0, 0.8), (2.9, 14), (0, 14)],
        segments=26,
        color=CREAM,
        gradient=("DCCBAA", "FFF9EC"),
        material="WoodPlanks",
        parts=[rod(2.95, 14, (0, 7, 0))],
    )
    p.lathe(
        [(3.15, 13.6), (3.2, 14.2), (2.9, 15.6), (1.9, 17.0), (0, 17.7)],
        smooth=True,
        segments=26,
        color=SKY,
        parts=[orb((3.15, 3.6, 3.15), (0, 14.1, 0))],
    )
    for y in (3.4, 7.0, 10.6):
        p.torus(2.98, 0.16, at=(0, y, 0), axis="y", segments=26, color=RED, parts=[rod(3.06, 0.3)])
    for y in np.arange(1.2, 13.4, 1.2):
        p.box((1.1, 0.2, 0.3), at=(0, y, -3.1), bevel=0.04, color=TIN, parts=False)
    for _ in p.mirror("x"):
        p.box((0.2, 13, 0.3), at=(0.6, 6.8, -3.05), bevel=0.04, color=TIN, material="Metal")
    p.ball(0.45, at=(0, 17.9, 0), color=SUN)


@prop("barn_loft", file="clover")
def barn_loft(p):
    """The barn round the loft, open like a doll's house: a back wall with a round window (6.4 wide), posts and half a roof.
    The loft's floor is at y = 8, the window's sill level with it. The ball comes from +Z and leaves at −Z."""
    p.handmade = 0
    gable = shapely.Polygon([(x, y + 8) if y else (x, 0) for x, y in GAMBREL])
    window = (
        shapely.Point(0, 10.6)
        .buffer(3.5, quad_segs=8)
        .intersection(shapely.box(-5, 7.4, 5, 20))
        .union(shapely.box(-3.4, 6.9, 3.4, 10.6))
    )
    under = shapely.box(-6.4, -1, 6.4, 5.6)
    _plank_wall(p, gable.difference(window).difference(under), 0.7, 0, parts=[
        *(block((3.6, 16.6, 0.7), (x * 8.2, 8.3, 0)) for x in (-1, 1)), block((12.8, 1.4, 0.7), (0, 6.3, 0)), *(block((3.4, 9.6, 0.7), (x * 5.1, 11.8, 0)) for x in (-1, 1)),
        block((6.8, 3.2, 0.7), (0, 15.6, 0)), *(block((1.6, 1.6, 0.69), (x * 3.0, 13.4, 0), (0, 0, 45)) for x in (-1, 1)),
        *(block((7.2, 4.8, 0.7), (x * 3.6, 19.0, 0)) for x in (-1, 1)), *(wedge((0.7, 4.8, 2.8), (x * 8.6, 19.0, 0), (0, -90 * x, 0)) for x in (-1, 1)), *(wedge((0.7, 3.8, 7.2), (x * 3.6, 23.3, 0), (0, -90 * x, 0)) for x in (-1, 1)),
    ])  # fmt: skip
    p.solid("Box", "Wood", (6.0, 9.5, 0.7), at=(-6.6, 12.8, 0))
    p.solid("Box", "Wood", (6.0, 9.5, 0.7), at=(6.6, 12.8, 0))
    ring = [(3.65 * math.sin(math.radians(a)), 10.6 - 3.65 * math.cos(math.radians(a))) for a in range(45, 316, 18)]
    p.tube(
        [(x, y, -0.45) for x, y in ring],
        0.36,
        color=CREAM,
        material="Wood",
        parts=[block((1.35, 0.6, 0.4), (x, y, -0.45), (0, 0, a)) for (x, y), a in list(zip(ring, range(45, 316, 18)))[::1]][::2],
    )
    with p.group(at=(0, 8, 0)):
        with p.group(at=(0, 0, 3.2)):
            _roof(p, 7.6)
    for _ in p.mirror("x"):
        for z in (6.4, 15.4):
            p.box(
                (0.9, 16.6 if z < 7 else 11.5, 0.9),
                foot=(9.4, 0, z),
                bevel=0.14,
                look="timber",
                color="FFFFFF",
                parts=[block((0.9, 16.6 if z < 7 else 11.5, 0.9), color=WOOD, material="Wood")],
            )
        p.box(
            (0.8, 0.8, 10),
            at=(9.4, 11.2, 10.8),
            bevel=0.14,
            look="timber",
            color="FFFFFF",
            parts=[block((0.8, 0.8, 10), color=WOOD, material="Wood")],
        )
        p.box((0.6, 8.4, 0.5), at=(9.7, 12.4, -0.4), bevel=0.1, color=CREAM, material="Wood", parts=False)
    p.button(0.8, at=(0, 21.2, -0.45), rot=(-90, 0, 0), color=SUN, parts=[rod(0.8, 0.24)])
    p.light((0, 15, 5), range=22, brightness=0.8)


@prop("scarecrow", file="clover")
def scarecrow(p):
    """A friendly scarecrow with button eyes, 10 high. His left hand (seen from the front: right) points the way."""
    p.box(
        (0.5, 7.6, 0.5),
        foot=(0, 0, 0.1),
        bevel=0.1,
        look="timber",
        color="FFFFFF",
        parts=[block((0.5, 7.6, 0.5), color=DARK, material="Wood")],
    )
    p.box((2.4, 3.0, 1.5), at=(0, 5.0, 0), bevel=0.35, taper=0.86, color=SKY, material="Fabric")
    p.box((2.5, 1.2, 1.6), at=(0, 3.4, 0), bevel=0.3, color="3F6FB0", material="Fabric")
    for _ in p.mirror("x"):
        p.box((0.42, 2.2, 0.2), at=(0.6, 4.9, -0.78), bevel=0.06, color="3F6FB0", material="Fabric")
        p.cylinder(0.2, 0.2, segments=12, bevel=0.05, at=(0.6, 4.4, -0.92), rot=(-90, 0, 0), color=SUN, parts=False)
        p.capsule(0.52, 2.0, at=(0.62, 1.9, 0), color="3F6FB0", material="Fabric")
        p.cone(0.6, 0.9, at=(0.62, 0.7, 0), rot=(180, 0, 0), segments=8, look="hay", color=STRAW, parts=[rod(0.42, 0.7)])
    # One arm points, the other scratches his hat.
    p.capsule(0.5, 3.0, at=(-2.4, 5.9, 0), axis="x", color=RED, material="Fabric")
    p.box((1.5, 0.75, 0.5), at=(-4.6, 5.9, 0), bevel=0.2, color=CREAM, material="Fabric")
    p.box((1.3, 0.34, 0.4), at=(-5.8, 6.1, 0), bevel=0.14, color=CREAM, material="Fabric")
    p.capsule(0.5, 1.9, at=(1.9, 6.5, 0), rot=(0, 0, 50), axis="x", color=RED, material="Fabric")
    p.capsule(0.46, 1.4, at=(2.2, 7.8, 0), rot=(0, 0, -50), axis="x", color=RED, material="Fabric")
    p.ball(0.46, at=(1.5, 8.5, 0), detail=2, color=CREAM)
    for x, z in ((-1.5, 0.0),):
        p.box((0.4, 0.95, 1.1), at=(-3.9, 5.9, 0), bevel=0.1, look="hay", color=STRAW, material="Grass")
    p.ball((1.3, 1.35, 1.2), at=(0, 7.7, 0), detail=3, color="E8CFA0", gradient=("CDAE78", "F7E6C0"), material="Fabric")
    for x, r, c in ((-0.46, 0.3, INK), (0.48, 0.36, "3F6FB0")):
        p.cylinder(r, 0.2, segments=12, bevel=0.05, at=(x, 7.95, -1.12), rot=(-90, 0, 0), color=c, parts=[rod(r, 0.2)])
    p.cone(0.24, 0.9, at=(0, 7.55, -1.5), rot=(-90, 0, 0), segments=8, color="F58A2C")
    p.stitches(
        [(-0.62, 7.2, -1.1), (-0.2, 7.0, -1.2), (0.25, 7.0, -1.2), (0.66, 7.25, -1.08)],
        up=(0, 0, 1),
        pitch=0.3,
        length=0.2,
        width=0.1,
        color=INK,
    )
    for x in (-1, 1):
        p.cone(0.5, 0.8, at=(x * 1.15, 7.9, 0.1), rot=(0, 0, x * 110), segments=7, look="hay", color=STRAW, parts=False)
    with p.group(at=(0.05, 8.65, 0.1), rot=(-6, 0, -5)):
        p.lathe(
            [(0, 0), (2.3, -0.1), (2.2, 0.16), (1.25, 0.28), (1.0, 1.5), (0.6, 1.9), (0, 1.95)],
            segments=20,
            color="D9A14A",
            material="Fabric",
            parts=[rod(2.2, 0.24, (0, 0.05, 0)), rod(1.1, 1.5, (0, 0.95, 0))],
        )
        p.cylinder(1.24, 0.4, at=(0, 0.48, 0), segments=20, color=RED)


@prop("water_wheel", file="clover")
def water_wheel(p):
    """A wheel 10 across with a small mill house. It turns around X; the water runs along Z. Its axle is at y = 4."""
    p.handmade = 0
    turn = p.decor("Spin", (0, 4, 0), (1, 0, 0), 9)
    with p.group(at=(0, 4, 0), decor=turn):
        for _ in p.mirror("x"):
            p.torus(4.5, 0.28, at=(1.1, 0, 0), axis="x", segments=24, color=WOOD, material="Wood", parts=False)
            for _ in p.repeat_circle(4, axis="x"):
                p.box((0.34, 8.6, 0.42), at=(1.1, 0, 0), bevel=0.08, color=DARK, material="Wood", parts=False)
        for i in p.repeat_circle(10, radius=4.4, axis="x"):
            p.box((2.9, 1.7, 0.3), bevel=0.08, color="D9A766" if i % 2 else WOOD, material="WoodPlanks")
        p.cylinder(0.7, 3.4, axis="x", segments=14, color=RED)
        p.cylinder(3.9, 2.0, axis="x", mesh=False, color=DARK, material="Wood")
        p.button(0.6, at=(-1.75, 0, 0), rot=(0, 0, 90), color=SUN, parts=[rod(0.6, 0.2)])
    p.box((5.2, 6.4, 6.4), at=(5.0, 3.0, 0), bevel=0.2, look="cobble", color="E9E2D2", material="Cobblestone")
    p.box((5.0, 3.4, 6.0), at=(5.0, 7.6, 0), bevel=0.12, look="planks", color=CREAM, material="WoodPlanks")
    for z in (-1, 1):
        p.box(
            (6.2, 0.5, 4.9),
            at=(5.0, 10.6, z * 1.8),
            rot=(z * 42, 0, 0),
            bevel=0.14,
            look="shingles",
            color="3E8FC4",
            material="Slate",
        )
    p.prism([(-2.9, 0), (2.9, 0), (0, 2.8)], 4.9, at=(5.0, 9.2, 0), axis="x", look="planks", color=CREAM, material="WoodPlanks")
    for z in (-3.1, 3.1):
        p.box((1.6, 1.7, 0.3), at=(5.0, 7.6, z), bevel=0.1, look="neon", color="FFD98A")
        p.box((2.1, 0.3, 0.5), at=(5.0, 6.6, z), bevel=0.08, color=RED)
    p.effect("splash_idle", (0, 0.4, 3.6))


@prop("milk_churn", file="clover")
def milk_churn(p):
    """A tin milk churn, 3.2 high. Solid."""
    p.solid("Cylinder", "Metal", (3.0, 2.0, 2.0), at=(0, 1.5, 0), rot=(0, 0, 90))
    p.lathe(
        [(0, 0), (0.95, 0), (1.0, 0.2), (1.0, 1.9), (0.62, 2.35), (0.62, 2.7), (0.78, 2.8), (0.78, 3.05), (0, 3.15)],
        segments=20,
        color=TIN,
        look="metallic",
        parts=[rod(1.0, 1.95, (0, 0.98, 0)), rod(0.72, 1.0, (0, 2.4, 0))],
    )
    for _ in p.mirror("x"):
        p.torus(0.3, 0.09, at=(0.88, 2.25, 0), axis="z", segments=10, color="8E99A8", look="metallic", parts=False)
    p.box((1.0, 0.8, 0.1), at=(0, 1.1, -0.98), bevel=0.04, color=SKY)


@prop("milk_can", file="clover")
def milk_can(p):
    """The great milk can lying on its side: the lane leaves through its neck, 7.4 wide inside and 6 high. Its mouth is at
    −Z, 5 studs from the middle; y = 0 is the floor of the lane."""
    p.handmade = 0
    p.lathe(
        [
            (4.1, -5),
            (4.9, -4.8),
            (4.9, -3.9),
            (4.35, -3.6),
            (4.35, -1.8),
            (6.2, 0.6),
            (6.3, 4.6),
            (5.8, 4.6),
            (5.7, 0.8),
            (3.95, -1.6),
            (3.95, -4.6),
            (4.1, -5),
        ],
        axis="z",
        at=(0, 1.6, 0),
        segments=48,
        bevel=0.1,
        color="DCE4EE",
        gradient=("A9B6C6", "F2F6FB"),
        look="gloss",
        parts=False,
    )
    # Pressed rings, and milk that somebody has spilled while filling her up.
    for z, r in ((1.0, 6.24), (3.9, 6.3)):
        p.torus(r, 0.17, at=(0, 1.6, z), axis="z", segments=48, color="B9C6D6", look="gloss", parts=False)
    for a, wide, long in ((62, 0.8, 1.9), (78, 0.55, 1.1), (100, 0.7, 1.6), (128, 0.6, 1.2), (152, 0.8, 1.9), (30, 0.6, 1.3), (8, 0.7, 1.7)):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        p.ball((wide, 0.16, long), at=(6.24 * c, 1.6 + 6.24 * s, 4.7 - long * 0.7), rot=(0, 0, a - 90), detail=2, color="FFFDF6", look="gloss", parts=False)
    plain = {"mesh": False, "material": "SmoothPlastic"}
    for a in range(-30, 211, 24):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        p.box((2.05, 0.4, 3.6), at=(4.3 * c, 1.6 + 4.3 * s, -3.0), rot=(0, 0, a - 90), color="DCE4EE", **plain)
        p.box(
            (2.75, 0.4, 5.0),
            at=(6.0 * c, 1.6 + 6.0 * s, 1.9),
            rot=(0, 0, a - 90),
            color="C6D0DD" if a % 48 else "D2DBE6",
            **plain,
        )
        p.box((2.2, 0.7, 0.9), at=(4.6 * c, 1.6 + 4.6 * s, -4.5), rot=(0, 0, a - 90), color=SKY, **plain)
    p.torus(4.9, 0.34, at=(0, 1.6, -4.4), axis="z", segments=48, color=SKY, parts=False)
    p.light((0, 4.5, -4), "DFF1FF", range=16, brightness=0.8)


@prop("bee_hive", file="clover")
def bee_hive(p):
    """A straw hive on a stool, 4.4 high, with a bee going round."""
    for i in p.repeat_circle(3, radius=0.85, start=30):
        p.cylinder(0.17, 1.3, foot=(0, 0, 0), segments=8, color=DARK, material="Wood")
    p.cylinder(1.45, 0.3, at=(0, 1.35, 0), segments=20, color=WOOD, material="WoodPlanks")
    for i, r in enumerate((1.2, 1.28, 1.12, 0.8, 0.42)):
        p.torus(
            r - 0.3,
            0.34,
            at=(0, 1.85 + 0.55 * i, 0),
            axis="y",
            segments=18,
            color="F0BE4E",
            gradient=("D99A2E", "FFD879"),
            material="Fabric",
            parts=[rod(r + 0.02, 0.56)],
        )
    p.cylinder(0.34, 0.3, at=(0, 1.95, -1.22), axis="z", segments=12, color=INK)
    fly = p.decor("Spin", (0, 3.6, 0), (0.1, 1, 0), 3.4)
    with p.group(at=(2.0, 3.6, 0), decor=fly):
        p.ball((0.3, 0.3, 0.42), detail=2, color=SUN)
        p.cylinder(0.32, 0.14, axis="z", segments=10, color=INK)
        p.ball((0.4, 0.06, 0.22), at=(0, 0.32, 0), detail=1, color="EAF6FF")


@prop("clothes_line", file="clover")
def clothes_line(p):
    """12 studs of washing: socks, a shirt and long underpants that belong to nobody you know."""
    for x in (-6, 6):
        p.box((0.45, 6.4, 0.45), foot=(x, 0, 0), bevel=0.09, color=CREAM, material="Wood")
        p.ball(0.4, at=(x, 6.5, 0), detail=2, color=RED)
    p.tube(
        [(-6, 6, 0), (-3, 5.65, 0), (0, 5.5, 0), (3, 5.65, 0), (6, 6, 0)],
        0.07,
        color=INK,
        parts=[block((6.05, 0.14, 0.14), (x * 3, 5.73, 0), (0, 0, x * 4.6)) for x in (-1, 1)],
    )
    sway = p.decor("Swing", (0, 5.6, 0), (1, 0, 0), 3.1, 0.16)
    sock = [(-0.45, 0), (0.45, 0), (0.45, -1.35), (1.05, -1.55), (1.05, -2.15), (-0.3, -2.15), (-0.45, -1.8)]
    with p.group(decor=sway, material="Fabric"):
        for x, y, c in ((-5.0, 5.8, RED), (-3.7, 5.65, SUN), (3.4, 5.6, SKY), (4.8, 5.8, BERRY)):
            p.sheet(
                sock,
                0.3,
                at=(x, y, 0),
                color=c,
                parts=[block((0.9, 1.9, 0.3), (0, -0.95, 0)), block((1.4, 0.6, 0.3), (0.35, -1.85, 0))],
            )
            p.box((0.94, 0.4, 0.36), at=(x, y - 0.25, 0), bevel=0.06, color=CREAM, parts=False)
        p.sheet(
            [
                (-0.8, 0),
                (0.8, 0),
                (1.7, -0.5),
                (1.4, -1.2),
                (0.85, -1.0),
                (0.85, -2.5),
                (-0.85, -2.5),
                (-0.85, -1.0),
                (-1.4, -1.2),
                (-1.7, -0.5),
            ],
            0.24,
            at=(-1.2, 5.55, 0),
            color="7CC6F0",
            parts=[block((1.7, 2.5, 0.24), (0, -1.25, 0)), block((3.0, 0.8, 0.24), (0, -0.55, 0))],
        )
        p.sheet(
            [(-0.8, 0), (0.8, 0), (1.0, -2.9), (0.2, -2.9), (0, -1.2), (-0.2, -2.9), (-1.0, -2.9)],
            0.24,
            at=(1.5, 5.55, 0),
            color="FFFDF6",
            parts=[block((1.6, 1.2, 0.24), (0, -0.6, 0)), *(block((0.75, 1.9, 0.24), (x * 0.52, -1.95, 0)) for x in (-1, 1))],
        )
        for x, y in ((1.2, 4.9), (1.8, 4.2), (1.0, 3.5)):
            p.prism(star(0.22), 0.06, at=(x, y, -0.16), bevel=0, color=RED, parts=False)


@prop("paper_sun", file="clover")
def paper_sun(p):
    """A paper sun on a stick, 16 high, that rocks a little and is very pleased with itself."""
    p.cylinder(0.35, 12, foot=(0, 0, 0.1), segments=10, color=CREAM, material="Wood")
    p.cylinder(1.6, 0.5, foot=(0, 0, 0), segments=20, color=RED)
    rock = p.decor("Swing", (0, 12.5, 0), (0, 0, 1), 5, 0.12)
    with p.group(at=(0, 12.5, 0), decor=rock):
        for i in p.repeat_circle(12, radius=3.3, axis="z"):
            p.prism(
                [(-0.75, -0.5), (0.75, -0.5), (0, 1.5 if i % 2 else 1.0)],
                0.22,
                bevel=0.05,
                color="FFB62E" if i % 2 else SUN,
                parts=i % 2 == 0,
            )
        p.cylinder(3.0, 0.5, axis="z", segments=32, bevel=0.14, color=SUN, material="SmoothPlastic")
        for _ in p.mirror("x"):
            p.cylinder(
                0.36, 0.2, segments=12, bevel=0.05, at=(0.95, 0.6, -0.28), rot=(-90, 0, 0), color=INK, parts=[rod(0.36, 0.2)]
            )
            p.cylinder(0.5, 0.1, at=(1.6, -0.45, -0.26), axis="z", segments=14, color="FF9E6B", parts=False)
        smile = [(1.2 * math.cos(math.radians(a)), 0.1 + 1.25 * math.sin(math.radians(a)), -0.3) for a in range(205, 336, 26)]
        p.tube(smile, 0.13, color=INK, parts=[block((0.62, 0.24, 0.2), (x, -0.9, -0.3), (0, 0, x * 60)) for x in (-0.3, 0.3)])


@prop("flour_sacks", file="clover")
def flour_sacks(p):
    """Three flour sacks, one has burst, 3.4 high."""
    for x, y, z, tilt, s in ((-1.1, 0, 0, 3, 1.0), (1.1, 0, 0.2, -5, 0.94), (0.05, 1.9, 0.1, 9, 0.88)):
        with p.group(at=(x, y, z), rot=(0, x * 14, tilt), scale=s):
            p.lathe(
                [(0, 0), (0.9, 0), (1.12, 0.4), (1.1, 1.3), (0.72, 1.85), (0.34, 2.0), (0.62, 2.45), (0, 2.35)],
                bevel=0.12,
                segments=12,
                color="F1E2BF",
                gradient=("CDB68A", "FFF6DE"),
                material="Fabric",
                parts=[orb((1.12, 1.15, 1.0), (0, 1.0, 0)), orb((0.5, 0.36, 0.5), (0, 2.15, 0))],
            )
            p.torus(0.36, 0.1, at=(0, 2.0, 0), axis="y", segments=10, color=RED, parts=False)
            p.cylinder(0.4, 0.14, at=(0, 1.0, -1.08), axis="z", segments=8, bevel=0.03, color=RED)
    p.blob(
        [lump((1.6, 0.1, -1.3), (1.1, 0.4, 0.8)), lump((2.1, 0.1, -0.9), (0.6, 0.3, 0.6))], floor=0, triangles=140, color="FFFFFF"
    )


@prop("paper_boat", file="clover")
def paper_boat(p):
    """A folded paper boat, 3.4 long."""
    p.handmade = 0
    p.facets(
        [
            (-1.7, 0.95, 0),
            (1.7, 0.95, 0),
            (-0.8, 0, -0.45),
            (0.8, 0, -0.45),
            (-0.8, 0, 0.45),
            (0.8, 0, 0.45),
            (0, 0.9, -0.75),
            (0, 0.9, 0.75),
        ],
        color="FFFDF6",
        parts=[
            block((2.2, 0.75, 1.1), (0, 0.42, 0)),
            *(block((1.0, 0.5, 0.8), (x * 1.25, 0.62, 0), (0, 0, x * 32)) for x in (-1, 1)),
        ],
    )
    p.facets(
        [(-0.95, 0.75, 0), (0.95, 0.75, 0), (0, 2.1, 0), (0, 0.75, -0.42), (0, 0.75, 0.42)],
        tint=True,
        color=SKY,
        parts=[wedge((0.3, 1.3, 0.95), (x * 0.47, 1.4, 0), (0, -90 * x, 0)) for x in (-1, 1)],
    )


@prop("signpost_farm", file="clover")
def signpost_farm(p):
    """A flat wooden cut-out of a hill with a flag and a dashed way, 4.6 high: the way to the cup without words."""
    for x in (-1.5, 1.5):
        p.box((0.42, 2.6, 0.42), foot=(x, 0, 0.1), bevel=0.08, color=DARK, material="Wood")
    p.prism(rounded(5.0, 3.2, 0.5), 0.4, at=(0, 3.4, 0), bevel=0.12, color=SKY, material="Wood")
    p.prism(
        [(-2.3, -1.4), (2.3, -1.4), (2.3, -0.5), (1.2, 0.1), (0, -0.2), (-1.2, -0.7), (-2.3, -0.4)],
        0.2,
        at=(0, 3.4, -0.24),
        bevel=0.05,
        color="6DBE4F",
        parts=[block((4.6, 0.75, 0.2), (0, -1.0, 0)), block((2.4, 0.7, 0.19), (1.0, -0.5, 0), (0, 0, 8))],
    )
    p.box((0.16, 1.7, 0.16), at=(1.3, 4.2, -0.32), color=CREAM)
    p.prism(
        [(0, 0), (-1.0, 0.32), (0, 0.66)],
        0.12,
        at=(1.26, 4.3, -0.34),
        bevel=0.02,
        color=RED,
        parts=[block((0.8, 0.5, 0.12), (-0.42, 0.32, 0))],
    )


@prop("picket_8", file="clover")
def picket_8(p):
    """8 studs of picket fence, 2.7 high; pieces join up. A few pales are a little crooked."""
    for y in (0.8, 1.75):
        p.box((8.0, 0.36, 0.26), at=(0, y, 0.14), bevel=0.07, color=CREAM, material="Wood")
    for i in range(6):
        x, high = (i - 2.5) * 1.33, 2.6 - 0.12 * (i % 3)
        shape = [(-0.36, 0), (0.36, 0), (0.36, high - 0.4), (0, high), (-0.36, high - 0.4)]
        p.prism(
            shape,
            0.26,
            at=(x, 0.05, -0.08),
            rot=(0, 0, (1.5, -1.0, 0.5, -2.0, 1.0, 0)[i]),
            bevel=0.06,
            color="FFF8E8",
            material="Wood",
            vary=0.02,
            parts=[block((0.72, high - 0.2, 0.26), (0, (high - 0.2) / 2, 0))],
        )


@prop("field_cabbage", file="clover")
def field_cabbage(p):
    """A patch of ploughed felt, 10 x 8, with nine cabbages in three rows, sewn onto the meadow."""
    p.box((10, 1.2, 8), at=(0, -0.3, 0), bevel=0.25, color="8A5C35", gradient=("6E4527", "A97948"), material="Fabric")
    for z in (-2.5, 0, 2.5):
        p.capsule(0.62, 8.8, at=(0, 0.3, z), axis="x", color="9C6A3E", material="Fabric")
        for i in range(3):
            x = (i - 1) * 3.0 + (0.3 if z else -0.2)
            p.ball((0.85, 0.7, 0.85), at=(x, 1.0, z), detail=2, color="A5DB6B", gradient=("5DAA45", "C9EE93"), material="Fabric")
            for a in (0.4, 2.5, 4.6):
                p.ball(
                    (0.75, 0.16, 0.62),
                    at=(x + 0.7 * math.cos(a), 0.75, z + 0.7 * math.sin(a)),
                    rot=(0, -math.degrees(a), 32),
                    detail=1,
                    color="6DBE4F",
                    parts=False,
                )


@prop("field_wheat", file="clover")
def field_wheat(p):
    """Golden corduroy: a wheat field, 9 x 7, 2 high."""
    p.box((9.4, 1.0, 7.4), at=(0, -0.25, 0), bevel=0.25, color="C08A3A", material="Fabric")
    for i in range(5):
        z = (i - 2) * 1.4
        p.box(
            (8.8, 1.9 + 0.12 * (i % 2), 1.05),
            foot=(0, 0.1, z),
            bevel=0.42,
            look="hay",
            grain="x",
            color=STRAW if i % 2 else "E3B044",
            material="Grass",
            parts=[block((8.8, 1.8 + 0.2 * (i % 2), 1.05), color=STRAW if i % 2 else "E3B044")],
        )


@prop("sunflowers", file="clover")
def sunflowers(p):
    """Three tall sunflowers, 6 high, that look over the lane."""
    for x, z, h, lean in ((-1.7, 0.3, 4.6, 5), (0, -0.2, 5.8, -3), (1.6, 0.4, 4.0, -7)):
        with p.group(at=(x, 0, z), rot=(0, 0, lean)):
            p.cylinder(0.17, h, foot=(0, 0, 0), segments=6, color="4E9A3B")
            for s in (-1, 1):
                p.ball(
                    (0.7, 0.12, 0.34),
                    at=(s * 0.6, h * 0.45 + 0.2 * s, 0),
                    rot=(0, 0, s * 24),
                    detail=1,
                    color="5DAA45",
                    parts=False,
                )
            with p.group(at=(0, h, -0.15), rot=(-78, 0, 0)):
                for _ in p.repeat_circle(9, radius=0.95):
                    p.ball((0.3, 0.12, 0.55), detail=1, color=SUN, parts=False)
                p.cylinder(
                    0.75,
                    0.34,
                    at=(0, 0.05, 0),
                    segments=14,
                    bevel=0.1,
                    color="7A4A28",
                    parts=[rod(1.35, 0.2, color=SUN), rod(0.75, 0.38, (0, 0.05, 0))],
                )
