"""Frosty Hollow: small groups in the snow beside the tee. Somebody was here a minute ago, and most of it was birds."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK, WOOD
from golfkit.shapes import block, lump, orb, rod, rounded

from .frost_people import carrot
from .frost_scenery import CANDY, CHOCOLATE, NIGHT, SNOW, WINDOW

TEAL, TIN, BREAD, HOLLOW = "3A93A7", "C9D6E4", "E8B36B", "BDD0EA"


def bird(p, at, turn=0, size=1.0, color="5B7FB8", belly="F7C9A8", hat=None, asleep=False, tilt=0):
    """A round winter bird, 1.3 high. It is mostly feathers."""
    with p.group(at=at, rot=(tilt, turn, 0), scale=size):
        p.ball((0.62, 0.6, 0.66), at=(0, 0.58, 0), detail=3, color=color)
        p.ball((0.46, 0.44, 0.3), at=(0, 0.46, -0.42), detail=2, color=belly, parts=[orb((0.46, 0.44, 0.3))])
        p.cone(
            0.13,
            0.3,
            at=(0, 0.72, -0.72),
            rot=(-90, 0, 0),
            segments=6,
            color=WINDOW,
            bevel=0,
            parts=[block((0.18, 0.16, 0.34))] if hat else False,
        )
        p.box((0.34, 0.12, 0.6), at=(0, 0.72, 0.72), rot=(28, 0, 0), bevel=0.04, color=color, parts=False)
        for side in (-1, 1):
            if asleep:
                p.box((0.22, 0.06, 0.08), at=(side * 0.25, 0.86, -0.54), bevel=0.02, color=INK, parts=False)
            else:
                p.ball((0.08, 0.1, 0.06), at=(side * 0.25, 0.86, -0.54), detail=1, color=INK, look="gloss", parts=False)
        if hat:
            p.cylinder(0.47, 0.26, at=(0, 1.08, 0.02), segments=12, color=CREAM, material="Fabric", parts=False)
            p.lathe(
                [(0.42, 0), (0.36, 0.34), (0, 0.55)],
                at=(0, 1.16, 0.02),
                segments=12,
                bevel=0,
                color=hat,
                material="Fabric",
                parts=[rod(0.42, 0.5, (0, 0.1, 0))],
            )
            p.ball(0.18, at=(0, 1.78, 0.02), detail=1, color=CREAM, parts=False)


@prop("corner_breakfast", file="frost")
def corner_breakfast(p):
    """A stump laid for breakfast, 5 wide: hot tea, toast with a bite taken out, sugar. The bird says it was like that."""
    p.lathe(
        [(1.95, 0), (1.6, 0.6), (1.5, 1.5), (0, 1.5)],
        segments=14,
        bevel=0.06,
        color="8A5F41",
        material="Wood",
        parts=[rod(1.6, 1.5, (0, 0.75, 0))],
    )
    p.cylinder(1.62, 0.16, at=(0, 1.52, 0), segments=18, color="E3BE8C", material="Wood")
    # The cup.
    with p.group(at=(0.5, 1.6, -0.25)):
        p.cylinder(0.86, 0.14, at=(0, 0.07, 0), segments=18, color=CREAM)
        p.lathe(
            [(0.38, 0.12), (0.62, 0.45), (0.7, 1.05), (0.58, 1.05), (0.5, 0.86), (0, 0.84)],
            segments=18,
            bevel=0.03,
            color=CANDY,
            look="gloss",
            parts=[rod(0.66, 0.95, (0, 0.6, 0))],
        )
        p.cylinder(
            0.55, 0.06, at=(0, 0.9, 0), segments=14, color="B9713C", look="gloss", parts=[rod(0.55, 0.1, (0, 0.16, 0))]
        )
        p.torus(
            0.27,
            0.1,
            at=(0.78, 0.62, 0),
            axis="z",
            segments=12,
            color=CANDY,
            look="gloss",
            parts=[block((0.4, 0.6, 0.2))],
        )
    p.effect("steam", (0.5, 2.7, -0.25), scale=0.5)
    slice_ = [
        (-0.5, -0.45),
        (0.1, -0.45),
        (0.2, -0.22),
        (0.38, -0.16),
        (0.42, 0.06),
        (0.55, 0.12),
        (0.56, 0.42),
        (0.34, 0.56),
        (-0.34, 0.56),
        (-0.56, 0.42),
    ]
    p.prism(
        slice_,
        0.22,
        axis="y",
        at=(-0.85, 1.72, -0.35),
        rot=(0, 24, 0),
        bevel=0.05,
        color=BREAD,
        parts=[block((1.05, 0.95, 0.22))],
    )
    p.prism(
        [(x * 0.76, y * 0.76) for x, y in slice_],
        0.08,
        axis="y",
        at=(-0.85, 1.85, -0.35),
        rot=(0, 24, 0),
        bevel=0.02,
        color=CANDY,
        look="gloss",
        parts=False,
    )
    bird(p, (-0.55, 1.58, 0.75), -160, 0.92, hat=TEAL)
    for x, y, z, turn in ((2.35, 0.3, -0.9, 20), (2.75, 0.3, 0.15, 50), (2.5, 0.9, -0.4, 5)):
        p.box((0.66, 0.66, 0.66), at=(x, y, z), rot=(0, turn, 0), bevel=0.08, color="FFFFFF")
    p.blob(
        [lump((-0.4, 0, 0.2), (2.0, 0.6, 1.9)), lump((2.2, 0, -0.4), (1.3, 0.4, 1.2))],
        melt=0.25,
        triangles=240,
        floor=0,
        parts=False,
        **SNOW,
    )


@prop("corner_skis", file="frost")
def corner_skis(p):
    """Skis and poles stuck in the snow, 6 high, and the boots still stand in front. Whoever wore them went for cocoa in his
    socks."""
    for x, lean, color, band in ((-0.62, 7, CANDY, CREAM), (0.62, -6, CANDY, CREAM)):
        with p.group(at=(x, -0.3, 0), rot=(-5, 0, lean)):
            p.prism(
                [(-0.36, 0), (0.36, 0), (0.36, 5.2), (0.2, 5.75), (0, 5.9), (-0.2, 5.75), (-0.36, 5.2)],
                0.25,
                bevel=0.05,
                color=color,
                look="gloss",
                parts=[block((0.72, 5.8, 0.25), (0, 2.9, 0))],
            )
            p.box((0.74, 0.5, 0.29), at=(0, 4.6, 0), bevel=0.02, color=band, parts=x < 0)
            p.box((0.74, 0.3, 0.29), at=(0, 3.9, 0), bevel=0.02, color=TEAL, parts=False)
            p.box((0.5, 0.7, 0.44), at=(0, 2.5, -0.1), bevel=0.06, color=NIGHT, parts=False)
    for x, lean in ((-1.7, 12), (1.75, -14)):
        with p.group(at=(x, -0.2, 0.3), rot=(4, 0, lean)):
            p.cylinder(0.13, 4.4, at=(0, 2.2, 0), segments=8, color=TIN)
            p.cylinder(0.19, 0.8, at=(0, 4.3, 0), segments=8, color=NIGHT, parts=False)
            p.torus(0.36, 0.08, at=(0, 0.75, 0), segments=10, color=NIGHT, parts=False)
    # The bobble hat has been hung up, tidily.
    with p.group(at=(1.02, 5.15, 0.45), rot=(-6, 0, -6)):
        p.lathe(
            [(0.66, 0), (0.7, 0.3), (0.6, 0.85), (0.3, 1.2), (0, 1.28)],
            segments=14,
            bevel=0,
            smooth=True,
            color=TEAL,
            material="Fabric",
            parts=[orb((0.68, 0.95, 0.68), (0, 0.4, 0))],
        )
        p.torus(0.66, 0.17, at=(0, 0.1, 0), segments=14, color=CREAM, parts=[rod(0.76, 0.34)])
        p.ball(0.32, at=(0, 1.45, 0), detail=2, color=CREAM)
    for x, turn in ((-0.75, 12), (0.6, -16)):
        with p.group(at=(x, 0, -1.7), rot=(0, turn, 0)):
            p.lathe(
                [(0.42, 0.1), (0.42, 0.9), (0.5, 1.35), (0.38, 1.35), (0.34, 0.9), (0, 0.8)],
                segments=12,
                bevel=0.03,
                color=WINDOW,
                parts=[rod(0.45, 1.25, (0, 0.72, 0))],
            )
            p.box((0.78, 0.55, 1.25), at=(0, 0.3, -0.36), bevel=0.18, color=WINDOW)
            p.box((0.86, 0.18, 1.36), at=(0, 0.08, -0.36), bevel=0.05, color=NIGHT, parts=False)
    p.blob(
        [
            lump((-0.7, 0, 0), (1.3, 0.5, 0.9)),
            lump((0.8, 0, 0.1), (1.4, 0.6, 0.9)),
            lump((2.1, 0, 0.3), (0.7, 0.34, 0.6)),
        ],
        melt=0.3,
        triangles=220,
        floor=0,
        parts=[orb((1.7, 0.5, 0.9))],
        **SNOW,
    )


@prop("corner_mitten", file="frost")
def corner_mitten(p):
    """A lost mitten, 4 long, with its wool still running away over the snow. A bird has moved in and is asleep."""
    with p.group(at=(0, 0.62, 0), rot=(0, 30, 0)):
        hand = [
            (-0.95, -1.0),
            (0.95, -1.0),
            (1.15, 0.4),
            (1.05, 1.5),
            (0.55, 2.15),
            (-0.3, 2.2),
            (-0.95, 1.6),
            (-1.1, 0.6),
        ]
        p.prism(
            hand,
            1.1,
            axis="y",
            bevel=0.42,
            color=CANDY,
            material="Fabric",
            parts=[block((2.1, 2.7, 1.05), (0, 0.4, 0)), rod(1.0, 1.05, (0, 1.2, 0), (90, 0, 0))],
        )
        p.capsule(0.44, 1.9, at=(-1.5, 0, 0.1), rot=(0, 32, 0), axis="z", color=CANDY, material="Fabric")
        p.box((2.5, 1.36, 0.7), at=(0, 0.04, 1.25), bevel=0.3, color=CREAM, material="Fabric")
        p.box((1.7, 0.7, 0.3), at=(0, 0.06, 1.6), bevel=0.25, color="8E2334", parts=False)
        for x, y in ((-0.45, -0.3), (0, -0.62), (0.45, -0.3), (0, 0.1)):
            p.prism(
                [(-0.2, 0), (0, -0.3), (0.2, 0), (0, 0.3)],
                0.08,
                axis="y",
                at=(x, 0.57, y),
                bevel=0.02,
                color=CREAM,
                parts=y == 0.1 and [block((0.5, 0.5, 0.1), (0, 0.3, 0), (0, 0, 45))],
            )
        bird(p, (0.05, -0.32, 1.5), 180, 0.86, asleep=True, hat=TEAL)
    wool = [(-1.4, 0.12, 0.8), (-2.6, 0.12, 1.2), (-3.0, 0.12, 0.2), (-3.9, 0.12, 0.3), (-4.2, 0.12, 1.3)]
    p.tube(wool, 0.11, smooth=False, color=CANDY, material="Fabric", parts=False)
    p.blob(
        [lump((-0.6, 0, -1.6), (1.3, 0.75, 0.9)), lump((0.5, 0, -1.9), (0.9, 0.5, 0.7))],
        melt=0.25,
        triangles=200,
        floor=0,
        parts=False,
        **SNOW,
    )


@prop("corner_angel", file="frost")
def corner_angel(p):
    """A snow angel made by a snowman: three round hollows and two swept arms, 7 long. He has left his nose behind."""
    p.handmade = 0
    for z, r in ((1.5, 1.7), (-1.0, 1.25), (-2.9, 0.95)):
        p.lathe(
            [(r * 1.24, -0.4), (r * 1.14, 0.02), (r * 1.02, 0.17), (r * 0.9, 0.06), (0, 0.05)],
            at=(0, 0.02, z),
            segments=20,
            bevel=0,
            smooth=True,
            color=HOLLOW,
            gradient=("A9C0E2", "F4F8FF"),
            parts=[rod(r, 0.5, (0, -0.16, 0), color=HOLLOW)],
        )
    for side in (-1, 1):
        fan = [
            (0, 0),
            *((2.5 * math.cos(a), 2.5 * math.sin(a)) for a in (math.radians(d) for d in (-28, -8, 12, 32, 50))),
        ]
        p.prism(
            [(side * x, y) for x, y in fan],
            0.4,
            axis="y",
            at=(side * 0.95, -0.1, -1.1),
            bevel=0.02,
            color="C9DAF0",
            parts=[block((2.2, 1.6, 0.4), (side * 1.4, 0.3, 0))],
        )
        with p.group(at=(side * 1.9, 0.2, -1.5), rot=(0, side * 24, 0)):
            p.cylinder(0.13, 2.2, axis="x", segments=6, color=CHOCOLATE, material="Wood")
            p.cylinder(
                0.09,
                0.8,
                at=(side * 0.8, 0, -0.25),
                rot=(0, 40 * side, 0),
                axis="x",
                segments=6,
                color=CHOCOLATE,
                parts=False,
            )
    for z in (0.7, -0.4, -1.4):
        p.ball(0.2, at=(0, 0.16, z), detail=1, color=INK, parts=z > 0)
    for x in (-0.32, 0.32):
        p.ball(0.15, at=(x, 0.14, -3.15), detail=1, color=INK)
    carrot(p, (0.2, 0.26, -2.5), (0, 35, 84), 1.2)
    bird(p, (2.6, 0, 1.4), 60, 0.9, color="E8465A", belly=CREAM)


@prop("corner_igloo", file="frost")
def corner_igloo(p):
    """An igloo of sugar cubes, 5 wide, nearly finished. The builder is small, works with a teaspoon and eats the bricks."""
    p.handmade = 0
    cube, r = 0.86, 1.75
    p.lathe(
        [(1.7, 0), (1.6, 1.2), (1.1, 2.2), (0, 2.6)], segments=12, smooth=True, bevel=0, color="C7DAF0", parts=False
    )
    for row, (count, y, ring) in enumerate(((11, 0.42, r), (11, 1.25, r - 0.1), (8, 2.02, r - 0.5), (3, 2.6, 0.62))):
        for k in range(count):
            a = math.tau * (k + 0.5 * (row % 2)) / (11 if row < 2 else 8 if row == 2 else 4)
            if row < 2 and math.cos(a + math.pi) > 0.86:
                continue  # the door, at the front
            if row == 2 and k in (5, 6):
                continue  # still to do
            at = (ring * math.sin(a), y, ring * math.cos(a))
            half = row in (0, 2) and k % 2 == 0
            p.box(
                (cube, cube * 0.96, cube),
                at=at,
                rot=(-12 * row, math.degrees(a), 0),
                bevel=0.07,
                color="FFFFFF" if (k + row) % 3 else "EAF2FC",
                parts=[block((1.5, 1.6, 0.9))] if half and row == 0 else False,
            )
    p.box(
        (1.0, 0.95, 0.5),
        at=(0, 0.48, -1.6),
        bevel=0.05,
        color=NIGHT,
        parts=[block((1.0, 1.0, 0.9)), orb((1.75, 1.25, 1.75), (0, 1.0, 1.6), color="F4F8FF")],
    )
    for x, y, z, turn in ((2.6, 0.42, -1.3, 20), (3.2, 0.42, -0.3, 48), (2.8, 1.26, -0.8, 5)):
        p.box((cube, cube, cube), at=(x, y, z), rot=(0, turn, 0), bevel=0.08, color="FFFFFF")
    # The spoon, stuck in a heap.
    with p.group(at=(-2.6, 0.1, -0.6), rot=(-14, 20, 16)):
        p.cylinder(0.13, 2.7, at=(0, 1.9, 0), segments=8, color=TIN, look="metallic")
        p.ball((0.36, 0.2, 0.18), at=(0, 3.25, 0), detail=2, color=TIN, look="metallic", parts=False)
        p.ball((0.55, 0.8, 0.16), at=(0, 0.35, 0), detail=2, color=TIN, look="metallic")
    p.blob(
        [lump((-2.6, 0, -0.5), (1.0, 0.55, 0.9)), lump((-1.9, 0, 0.7), (0.9, 0.35, 0.8))],
        melt=0.2,
        triangles=200,
        floor=0,
        parts=[orb((1.0, 0.55, 0.9))],
        **SNOW,
    )
    bird(p, (-1.5, 0, -2.1), -40, 0.95, hat=WINDOW)


@prop("corner_tray", file="frost")
def corner_tray(p):
    """Three birds on a tea tray, 4.5 long, on their way down. The one in front steers; the last one has just changed its mind."""
    with p.group(rot=(-7, 0, 0)):
        p.prism(
            rounded(2.5, 4.4, 0.7),
            0.16,
            axis="y",
            at=(0, 0.3, 0),
            bevel=0.05,
            color=CANDY,
            look="gloss",
            parts=[block((2.5, 4.2, 0.16))],
        )
        for x, z, w, d in ((-1.16, 0, 0.22, 3.0), (1.16, 0, 0.22, 3.0), (0, -2.1, 1.3, 0.22), (0, 2.1, 1.3, 0.22)):
            p.box((w, 0.36, d), at=(x, 0.5, z), bevel=0.07, color=CREAM)
        for x, z in ((-0.95, -1.9), (0.95, -1.9), (-0.95, 1.9), (0.95, 1.9)):
            p.cylinder(0.27, 0.36, at=(x, 0.5, z), segments=10, color=CREAM, parts=False)
        bird(p, (0, 0.36, -1.15), 0, 1.0, color="3A93A7", hat=CANDY)
        bird(p, (0.08, 0.36, 0.2), -8, 0.92, color="F2B544", belly=CREAM)
        bird(p, (-0.05, 0.36, 1.45), 150, 0.9, color="8E6BB0", belly="F7D9E6")
        p.box((0.3, 0.14, 1.7), at=(0.62, 1.25, -0.55), rot=(12, -14, 0), bevel=0.05, color=WINDOW, material="Fabric")
    p.blob(
        [lump((-0.9, 0, -2.4), (1.0, 0.7, 0.7)), lump((0.9, 0, -2.5), (1.0, 0.6, 0.8))],
        melt=0.3,
        triangles=200,
        floor=0,
        parts=[orb((1.7, 0.6, 0.7))],
        **SNOW,
    )
