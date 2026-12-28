"""The clubhouse: toys to bump into, some of them not finished yet. They wobble and squeak when somebody touches them."""

import math

from golfkit.props import prop
from golfkit.shading import BERRY, CREAM, INK, LEAF, TEAL
from golfkit.shapes import block, heart, limb, lump, orb, rod, star

from .club_kit import cone, APRICOT, GOLD, HONEY, LAMP, PINE, PLUM, SKYBLUE, WALNUT, eyes, wind_key


@prop("club_trampoline", file="club")
def club_trampoline(p):
    """A toy drum lying on the terrace, 7 across; its skin throws people into the air."""
    p.handmade = 0
    p.cylinder(3.35, 1.1, foot=(0, 0, 0), bevel=0, segments=28, color=BERRY, gradient=("9A3154", "D65C82"))
    for y, r in ((0.12, 3.5), (1.12, 3.5)):
        p.lathe(
            [(3.2, y - 0.16), (r, y - 0.16), (r + 0.06, y), (r, y + 0.16), (3.2, y + 0.16)],
            bevel=0,
            segments=28,
            color=GOLD,
            parts=[rod(r, 0.32, (0, y, 0))],
        )
    for i in p.repeat_circle(8, radius=3.42):
        for side in (-1, 1):
            p.box(
                (0.13, 1.05, 0.13),
                at=(side * 0.42, 0.62, 0),
                rot=(0, 0, side * 38),
                bevel=0.02,
                color=CREAM,
                parts=False,
            )
    p.cylinder(3.1, 0.16, at=(0, 1.24, 0), bevel=0.05, segments=28, color=CREAM, material="Fabric")
    p.cylinder(2.1, 0.1, at=(0, 1.32, 0), bevel=0.04, segments=26, color=SKYBLUE, material="Fabric")
    p.prism(
        star(1.7, 0.5), 0.1, at=(0, 1.37, 0), axis="y", bevel=0.04, color=GOLD, parts=[rod(1.0, 0.1, rot=(90, 0, 0))]
    )


@prop("club_rings", file="club")
def club_rings(p):
    """Stacking rings on a peg, the smallest one on top a little crooked. 4.4 high."""
    p.cylinder(1.75, 0.4, foot=(0, 0, 0), bevel=0.08, segments=22, color=HONEY, material="Wood")
    p.cylinder(0.32, 4.2, foot=(0, 0.2, 0), segments=10, color=CREAM)
    for i, (r, color) in enumerate(((1.6, TEAL), (1.38, GOLD), (1.15, BERRY), (0.92, SKYBLUE))):
        lean = (3, 0, -2) if i < 3 else (9, 0, 7)
        p.lathe(
            [(0.35, -0.38), (r - 0.24, -0.38), (r, 0), (r - 0.24, 0.38), (0.35, 0.38)],
            at=(0.03 * i, 0.82 + 0.8 * i, 0),
            rot=lean,
            bevel=0.1,
            segments=16,
            color=color,
            parts=[rod(r, 0.78)],
        )
    p.ball(0.5, at=(0, 4.5, 0), detail=2, color=BERRY)


@prop("club_horse", file="club")
def club_horse(p):
    """A rocking horse with a mane of wool, 5.4 long and 5 high."""
    for side in (-1, 1):
        line = [
            (side * 0.95, 0.95, -2.7),
            (side * 0.95, 0.32, -1.6),
            (side * 0.95, 0.12, 0),
            (side * 0.95, 0.32, 1.6),
            (side * 0.95, 0.95, 2.7),
        ]
        p.tube(
            line,
            0.22,
            color=TEAL,
            parts=[
                rod(0.2, 1.4, (side * 0.95, 0.6, -2.1), (62, 0, 0)),
                rod(0.2, 2.8, (side * 0.95, 0.2, 0), (90, 0, 0)),
                rod(0.2, 1.4, (side * 0.95, 0.6, 2.1), (-62, 0, 0)),
            ],
        )
        for z in (-1.15, 1.15):
            p.cylinder(
                0.28,
                1.9,
                at=(side * 0.8, 1.15, z * 1.05),
                rot=(-6 if z < 0 else 6, 0, side * 6),
                segments=10,
                bevel=0.06,
                color=CREAM,
            )
    p.blob(
        [
            lump((0, 2.55, 0.1), (0.95, 0.92, 1.75)),
            limb((0, 2.8, -1.1), (0, 4.0, -1.75), 0.72, 0.52),
            lump((0, 4.15, -2.2), (0.5, 0.5, 0.95), (20, 0, 0)),
        ],
        melt=0.35,
        triangles=440,
        color=CREAM,
        parts=[
            orb((0.95, 0.92, 1.8), (0, 2.55, 0.1)),
            orb((0.6, 1.1, 0.65), (0, 3.4, -1.4), (-25, 0, 0)),
            orb((0.5, 0.52, 0.98), (0, 4.15, -2.2), (20, 0, 0)),
        ],
    )
    p.ball((0.42, 0.36, 0.32), at=(0, 3.93, -2.95), detail=2, color="F2B9A6", parts=False)
    for side in (-1, 1):
        p.ball((0.1, 0.14, 0.12), at=(side * 0.46, 4.35, -2.35), detail=1, color=INK, parts=False)
        cone(p, 0.18, 0.55, foot=(side * 0.28, 4.5, -1.75), rot=(0, 0, -side * 12), color=CREAM, parts=False)
    mane = [lump((0, 4.72 - 0.34 * i, -1.55 + 0.26 * i), (0.27, 0.36, 0.36)) for i in range(6)]
    p.blob(
        [*mane, lump((0, 2.8, 2.0), (0.28, 0.7, 0.34), (-28, 0, 0))][:6],
        melt=0.12,
        triangles=260,
        color=BERRY,
        material="Fabric",
        parts=[orb((0.26, 1.1, 0.42), (0, 3.9, -0.95), (-38, 0, 0))],
    )
    p.ball((0.28, 0.85, 0.34), at=(0, 2.5, 2.0), rot=(-24, 0, 0), detail=2, color=BERRY, material="Fabric")
    p.box(
        (1.6, 0.34, 1.35),
        at=(0, 3.42, 0.25),
        bevel=0.14,
        bend=(-50, "x", "y"),
        color=PLUM,
        material="Fabric",
        parts=[block((1.5, 0.35, 1.3), (0, 0, 0))],
    )
    p.cylinder(0.13, 1.8, at=(0, 3.75, -1.7), axis="x", segments=8, color=GOLD)


@prop("club_mouse", file="club")
def club_mouse(p):
    """A wind-up mouse, 5 long, with a key that turns and ears of felt."""
    p.blob(
        [lump((0, 1.25, 0.4), (1.3, 1.15, 1.7)), lump((0, 1.05, -1.2), (0.85, 0.78, 1.0))],
        melt=0.5,
        triangles=360,
        floor=0.12,
        color="8FA7C4",
        parts=[orb((1.3, 1.15, 1.75), (0, 1.25, 0.4)), orb((0.85, 0.78, 1.0), (0, 1.05, -1.2))],
    )
    p.ball(0.24, at=(0, 1.1, -2.25), detail=2, color=BERRY)
    eyes(p, (0, 1.42, -1.98), 0.15, 0.38)
    for side in (-1, 1):
        p.cylinder(
            0.72,
            0.2,
            at=(side * 0.92, 2.35, -0.72),
            axis="z",
            rot=(0, side * -18, 0),
            segments=16,
            color="F2A9B4",
            material="Fabric",
        )
        p.cylinder(0.5, 0.36, at=(side * 1.1, 0.5, 0.9), axis="x", segments=14, color=GOLD, parts=False)
    p.tube([(0, 0.7, 2.0), (0.3, 0.5, 2.8), (-0.3, 0.6, 3.5), (0.2, 1.0, 4.0)], 0.13, color=BERRY)
    turn = p.decor("Spin", (0, 2.2, 0.6), (0, 1, 0), 5)
    wind_key(p, 2.2, at=(0, 2.2, 0.6), rot=(-90, 0, 0), decor=turn, segments=10)


@prop("club_top", file="club")
def club_top(p):
    """A humming top that has just fallen asleep on its side. 4 across."""
    with p.group(at=(0, 1.62, 0), rot=(0, 0, 38)):
        p.lathe(
            [(0.08, -2.0), (0.35, -1.75), (1.4, -0.75), (2.0, 0)],
            bevel=0,
            smooth=True,
            segments=24,
            color=TEAL,
            gradient=("1F5F73", "3E9CB0"),
            parts=[rod(0.6, 0.6, (0, -1.4, 0)), rod(1.4, 0.7, (0, -0.75, 0))],
        )
        p.cylinder(2.02, 0.3, at=(0, 0.12, 0), bevel=0.08, segments=24, color=GOLD)
        p.lathe(
            [(2.0, 0.24), (1.75, 0.7), (1.0, 1.15), (0.3, 1.35), (0, 1.36)],
            bevel=0,
            smooth=True,
            segments=24,
            color=BERRY,
            parts=[rod(1.75, 0.5, (0, 0.5, 0)), rod(1.05, 0.5, (0, 0.95, 0))],
        )
        for i in p.repeat_circle(8, radius=1.45):
            p.ball((0.24, 0.12, 0.24), at=(0, 0.86, 0), rot=(-24, 0, 0), detail=1, color=CREAM, parts=False)
        p.cylinder(0.2, 1.4, foot=(0, 1.2, 0), segments=10, color=HONEY, material="Wood")
        p.ball(0.4, at=(0, 2.7, 0), detail=2, color=GOLD)


@prop("club_yarn", file="club")
def club_yarn(p):
    """A ball of wool as high as a child, with two needles and a loose thread."""
    p.ball(1.75, at=(0, 1.7, 0), detail=3, color=APRICOT, gradient=("C9603B", "FFB07C"), material="Fabric")
    for i, (tilt, turn) in enumerate(((10, 0), (62, 25), (-55, 70), (85, 110), (30, 150))):
        for push in (0.2,):
            r = math.sqrt(1.75**2 - push**2)
            with p.group(at=(0, 1.7, 0), rot=(tilt, turn, 0)):
                p.torus(r, 0.15, at=(0, push, 0), segments=12, color="F3A06C" if i % 2 else "E8804E", parts=False)
    for side in (-1, 1):
        with p.group(at=(side * 0.3, 2.4, 0.2), rot=(16 * side, 0, side * 34)):
            p.cylinder(0.13, 4.2, at=(0, 0.6, 0), segments=8, bevel=0, color=TEAL)
            p.ball(0.34, at=(0, 2.7, 0), detail=2, color=GOLD)
    p.tube(
        [(1.2, 0.5, -1.2), (2.0, 0.16, -1.6), (2.7, 0.15, -0.7), (3.7, 0.15, -1.1)],
        0.14,
        color=APRICOT,
        material="Fabric",
    )


@prop("club_bell", file="club")
def club_bell(p):
    """A brass bell on a wooden frame, 5 high. It swings a little by itself."""
    for side in (-1, 1):
        p.box(
            (0.42, 4.6, 0.42), at=(side * 1.75, 2.3, 0), rot=(0, 0, side * 4), bevel=0.08, look="timber", color="D9B48F"
        )
        p.box((0.5, 0.4, 2.2), at=(side * 1.9, 0.2, 0), bevel=0.08, look="timber", grain="z", color="B98A68")
    p.box((4.3, 0.5, 0.6), at=(0, 4.7, 0), bevel=0.08, look="timber", grain="x", color="B98A68")
    swing = p.decor("Swing", (0, 4.5, 0), (0, 0, 1), 2.8, 0.14)
    with p.group(decor=swing):
        p.lathe(
            [(1.25, 1.75), (1.32, 1.9), (0.95, 2.35), (0.8, 3.2), (0.55, 3.75), (0, 3.95)],
            bevel=0.08,
            segments=22,
            look="metallic",
            color=GOLD,
            material="Metal",
            parts=[rod(1.28, 0.5, (0, 2.0, 0)), rod(0.88, 0.9, (0, 2.7, 0)), rod(0.6, 0.6, (0, 3.45, 0))],
        )
        p.ball(0.34, at=(0, 1.7, 0), detail=2, color=WALNUT)
        p.cylinder(0.12, 0.8, at=(0, 4.2, 0), segments=8, color=BERRY)
        p.torus(1.0, 0.07, at=(0, 2.36, 0), segments=20, color=BERRY, parts=False)


@prop("club_robot", file="club")
def club_robot(p):
    """A tin robot that still waits for its second arm; the spare part leans against its foot. 5.6 high."""
    for side in (-1, 1):
        p.box((0.95, 0.5, 1.4), foot=(side * 0.75, 0, -0.15), bevel=0.12, color=TEAL)
        p.cylinder(
            0.32, 1.0, foot=(side * 0.75, 0.4, 0), segments=10, color="A9B8C6", look="metallic", material="Metal"
        )
    p.box((2.7, 2.2, 1.7), at=(0, 2.4, 0), bevel=0.25, color=CREAM, gradient=("D9C6A2", "FFF4DE"))
    p.box((2.0, 1.1, 0.16), at=(0, 2.5, -0.86), bevel=0.05, color=TEAL)
    for x, color in ((-0.6, GOLD), (0, BERRY), (0.6, LAMP)):
        p.ball((0.21, 0.21, 0.14), at=(x, 2.75, -0.95), detail=2, look="neon" if x > 0 else "painted", color=color)
    p.box((1.5, 0.16, 0.1), at=(0, 2.25, -0.95), bevel=0.03, color=CREAM, parts=False)
    p.box((2.0, 1.45, 1.5), at=(0, 4.35, 0), bevel=0.3, color=SKYBLUE)
    for side in (-1, 1):
        p.cylinder(0.33, 0.2, at=(side * 0.45, 4.5, -0.78), axis="z", segments=14, look="neon", color="FFE2A0")
        p.cylinder(0.2, 0.3, at=(side * 1.1, 4.4, 0), axis="x", segments=10, color=GOLD, parts=False)
    p.box((0.95, 0.16, 0.12), at=(0, 3.95, -0.76), bevel=0.03, color=INK, parts=False)
    wave = p.decor("Swing", (1.4, 3.1, 0), (0, 0, 1), 1.9, 0.35)
    p.tube([(1.35, 3.1, 0), (2.1, 3.3, -0.1), (2.4, 4.2, -0.2)], 0.24, color=BERRY, decor=wave)
    p.ball(0.4, at=(2.45, 4.5, -0.2), detail=2, color=GOLD, decor=wave)
    p.cylinder(0.3, 0.3, at=(-1.42, 3.0, 0), axis="x", segments=10, color=INK, parts=False)
    p.tube([(-1.9, 0.4, -0.9), (-1.7, 1.3, -0.7), (-1.5, 2.0, -0.55)], 0.24, color=PINE, material="Wood")
    p.cylinder(0.08, 0.7, foot=(0, 5.05, 0), segments=6, color=INK, parts=False)
    p.ball(0.24, at=(0, 5.8, 0), detail=2, look="neon", color="FFB35C")


@prop("club_caterpillar", file="club")
def club_caterpillar(p):
    """A caterpillar on wheels to pull along, 7.5 long; one of its balls is still bare wood."""
    colours = (LEAF, GOLD, PINE, SKYBLUE)
    for i, color in enumerate(colours):
        z, y = 1.75 * i - 1.4, 1.55 + 0.18 * math.sin(i * 2.1)
        p.ball(1.0, at=(0, y, z), detail=2, color=color, material="Wood" if color == PINE else None)
        p.cylinder(0.16, 2.3, at=(0, 0.52, z), axis="x", segments=6, bevel=0, color=WALNUT, parts=False)
        for side in (-1, 1):
            p.cylinder(0.52, 0.3, at=(side * 1.05, 0.52, z), axis="x", segments=12, bevel=0, color=BERRY)
    p.ball(1.2, at=(0, 2.05, -3.15), detail=3, color=BERRY)
    eyes(p, (0, 2.4, -4.15), 0.2, 0.42)
    p.ball((0.24, 0.2, 0.2), at=(0, 2.02, -4.32), detail=2, color=GOLD, parts=False)
    for side in (-1, 1):
        p.tube(
            [(side * 0.4, 3.1, -3.1), (side * 0.55, 3.7, -3.3), (side * 0.9, 4.1, -3.5)], 0.09, color=INK, parts=False
        )
        p.ball(0.26, at=(side * 0.95, 4.2, -3.52), detail=2, color=GOLD)
    p.tube([(0, 0.6, -4.2), (0.5, 0.15, -5.0), (-0.3, 0.12, -5.8)], 0.09, color=CREAM, parts=False)


@prop("club_jack", file="club")
def club_jack(p):
    """A box out of which a golf ball in a party hat jumps on its spring. 6.5 high."""
    p.box((2.9, 2.6, 2.9), foot=(0, 0, 0), bevel=0.2, color=PLUM, gradient=("4B2A55", "8A5790"))
    for turn in range(4):
        with p.group(rot=(0, 90 * turn, 0)):
            p.prism(
                heart(0.72) if turn % 2 else star(0.95),
                0.16,
                at=(0, 1.3, -1.46),
                bevel=0,
                color=GOLD,
                parts=[rod(0.6, 0.16, rot=(90, 0, 0))] if turn == 0 else False,
            )
    p.box((3.1, 0.3, 3.1), at=(0, 3.5, 1.85), rot=(72, 0, 0), bevel=0.09, color=GOLD)
    hop = p.decor("Slide", (0, 0, 0), (0, 0.8, 0), 2.2)
    coil = [(0.62 * math.cos(a * 1.57), 2.5 + 0.2 * a, 0.62 * math.sin(a * 1.57)) for a in range(9)]
    p.tube(coil, 0.1, color="A9B8C6", look="metallic", parts=[rod(0.6, 1.6, (0, 3.3, 0), color="A9B8C6")], decor=hop)
    with p.group(decor=hop):
        p.ball(1.15, at=(0, 5.0, 0), detail=3, color="FFFDF6")
        eyes(p, (0, 5.25, -1.05), 0.17, 0.4)
        p.ball((0.34, 0.12, 0.12), at=(0, 4.78, -1.12), detail=1, color=BERRY, parts=False)
        cone(p, 0.7, 1.5, foot=(0, 5.85, 0), rot=(0, 0, 8), color=TEAL)
        p.ball(0.24, at=(-0.2, 7.35, 0), detail=2, color=GOLD, parts=False)


@prop("club_blocks", file="club")
def club_blocks(p):
    """Three building blocks, one on two. 4 high."""
    for (x, y, z), turn, color, sign in (
        ((-1.15, 1.0, 0.1), 8, TEAL, star(0.6)),
        ((1.1, 1.0, -0.1), -12, BERRY, heart(0.5)),
        ((0.05, 2.98, 0), 22, GOLD, None),
    ):
        with p.group(at=(x, y, z), rot=(0, turn, 0)):
            p.box((1.96, 1.96, 1.96), bevel=0.2, color=color)
            for side in range(4):
                with p.group(rot=(0, 90 * side, 0)):
                    p.box((1.35, 1.35, 0.12), at=(0, 0, -0.98), bevel=0.05, color=CREAM, parts=side == 0)
                    if side == 0 and sign is not None:
                        p.prism(
                            sign, 0.12, at=(0, 0, -1.08), bevel=0, color=color, parts=[rod(0.42, 0.12, rot=(90, 0, 0))]
                        )
                    elif side == 0:
                        p.ball((0.45, 0.45, 0.12), at=(0, 0, -1.08), detail=2, color=TEAL)
