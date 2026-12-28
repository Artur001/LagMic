"""The clubhouse: places to go to. A music box with a dancing golf ball, a puppet stage for pictures, a case of giant balls,
and the stands for the little worlds."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BERRY, BRASS, CREAM, INK, LEAF, TEAL
from golfkit.shapes import block, limb, lump, orb, rod, star, triangle

from .club_kit import GOLD, HONEY, LAMP, PLUM, SKYBLUE, spool, wind_key


def arch(radius, height, steps=12):
    arc = [(radius * math.cos(a), height - radius + radius * math.sin(a)) for a in np.linspace(0, math.pi, steps + 1)]
    return [(-radius, 0), (radius, 0), *arc]


@prop("club_music_box", file="club")
def club_music_box(p):
    """The jukebox: a wind-up music box, 8 wide and 14 high. Pins turn past a comb behind the arch, a ball dances on top."""
    p.handmade = 0
    p.box((8.0, 0.8, 4.4), foot=(0, 0, 0), bevel=0.2, look="timber", grain="x", color="B98A68")
    p.box((7.6, 2.6, 4.0), foot=(0, 0.7, 0), bevel=0.2, color=BERRY, gradient=("8F2C50", "D65C82"))
    p.prism(
        arch(3.6, 8.0),
        3.5,
        at=(0, 3.0, 0.1),
        bevel=0.2,
        color=TEAL,
        gradient=("1F5F73", "3E9CB0"),
        parts=[block((7.2, 4.4, 3.5), (0, 2.2, 0)), rod(3.6, 3.5, (0, 4.4, 0), (90, 0, 0))],
    )
    with p.group(at=(0, 3.6, -1.7)):
        p.prism(
            arch(2.75, 6.3),
            0.2,
            at=(0, 0, 0),
            bevel=0.05,
            look="neon",
            color="FFB65C",
            parts=[block((5.5, 3.6, 0.2), (0, 1.8, 0)), rod(2.75, 0.2, (0, 3.55, 0), (90, 0, 0))],
        )
        # Two glowing tubes follow the arch.
        for r, high, color in ((3.15, 6.75, "FF7FA5"), (3.5, 7.15, "FFE08A")):
            line = [(x, y, -0.12) for x, y in arch(r, high, 8)[1:]]
            line = [(r, 0, -0.12), *line, (-r, 0, -0.12)]
            p.tube(
                line,
                0.16,
                look="neon",
                color=color,
                parts=[rod(0.16, high - r, (s * r, (high - r) / 2, -0.12)) for s in (-1, 1)]
                + [
                    rod(
                        0.16,
                        2 * r * math.tan(math.pi / 12),
                        (r * 0.98 * math.sin(a), high - r + r * 0.98 * math.cos(a), -0.12),
                        (0, 0, 90 - math.degrees(a)),
                    )
                    for a in np.radians((-75, -45, -15, 15, 45, 75))
                ],
            )
        # The drum with its pins, and the comb it plucks.
        turn = p.decor("Spin", (0, 2.9, -0.7), (1, 0, 0), 8)
        with p.group(decor=turn):
            p.cylinder(
                0.95,
                4.4,
                at=(0, 2.9, -0.7),
                axis="x",
                bevel=0.08,
                segments=20,
                look="metallic",
                color=GOLD,
                material="Metal",
            )
            for i in range(16):
                a, x = i * 2.399, -1.9 + 3.8 * ((i * 7) % 16) / 15
                p.cylinder(
                    0.1,
                    0.28,
                    at=(x, 2.9 + 1.02 * math.cos(a), -0.7 + 1.02 * math.sin(a)),
                    rot=(math.degrees(a), 0, 0),
                    segments=5,
                    bevel=0,
                    color=BERRY,
                    parts=False,
                )
        for i in p.array(9, (0.5, 0, 0)):
            p.box(
                (0.36, 0.14, 1.0 + 0.06 * i),
                at=(0, 1.75, -0.75),
                rot=(-18, 0, 0),
                bevel=0.04,
                color=CREAM,
                parts=i % 2 == 0,
            )
        p.prism(star(0.55), 0.16, at=(0, 5.0, -0.2), bevel=0.05, color=CREAM, parts=False)
    # Three buttons nobody needs to press.
    for i, color in enumerate((GOLD, SKYBLUE, LEAF)):
        p.cylinder(0.5, 0.3, at=(1.5 * (i - 1), 2.0, -2.0), axis="z", segments=14, color=color)
    # The dancer.
    spin = p.decor("Spin", (0, 11, 0), (0, 1, 0), 4)
    p.cylinder(1.7, 0.5, at=(0, 11.1, 0), bevel=0.08, segments=22, color=GOLD)
    with p.group(at=(0, 11.3, 0), decor=spin):
        p.lathe(
            [(0.12, 0), (0.12, 0.7), (1.5, 0.95), (1.55, 1.1), (0.2, 1.35)],
            bevel=0,
            segments=18,
            color="F7A8BC",
            material="Fabric",
            parts=[rod(0.12, 0.9, (0, 0.45, 0)), rod(1.5, 0.2, (0, 1.05, 0))],
        )
        p.ball(0.85, at=(0, 1.95, 0), detail=3, color="FFFDF6")
        for side in (-1, 1):
            p.ball(0.12, at=(side * 0.28, 2.12, -0.79), detail=1, color=INK, parts=False)
        p.tube([(0.7, 2.1, 0), (1.3, 2.7, 0), (0.75, 3.3, 0), (0.15, 3.35, 0)], 0.1, color="FFFDF6", parts=False)
        p.tube([(-0.7, 2.1, 0), (-1.3, 2.7, 0), (-0.75, 3.3, 0), (-0.15, 3.35, 0)], 0.1, color="FFFDF6", parts=False)
    wind = p.decor("Spin", (-4.0, 5.2, 0.2), (1, 0, 0), 7)
    wind_key(p, 3.4, at=(-3.5, 5.2, 0.2), rot=(0, -90, 0), decor=wind, segments=14)
    p.effect("magic_dust", (0, 12.6, 0))
    p.sound("clockwork", at=(0, 6, -1.5), range=22)
    p.light((0, 6.5, -4.0), "FFB46A", 15, 1.0)


@prop("club_stage", file="club")
def club_stage(p):
    """A puppet stage as high as a house. Whoever stands in it is the puppet. The floor is one high, 9 wide, 4 deep."""
    p.handmade = 0
    p.box((13.0, 1.0, 5.4), foot=(0, 0, 0), bevel=0.15, color=BERRY, gradient=("8F2C50", "C9557A"))
    p.planks((12.4, 0.2, 5.0), 8, run="x", across="z", at=(0, 0.96, 0), look="planks", color="E0AE78", blocks=1)
    p.box((11.4, 8.6, 0.3), at=(0, 5.2, 2.3), bevel=0.08, color="2B3B66", gradient=("7C5C9A", "22305C"))
    # The painted scene: hills, a moon, stars.
    for x, y, r, color in ((-3.4, 0.6, 3.4, "2F6E74"), (3.0, 0.2, 3.8, "3E8A84"), (0.2, -0.6, 3.2, "57A184")):
        arc = [(r * 1.25 * math.cos(a), r * 0.75 * math.sin(a)) for a in np.linspace(0, math.pi, 9)]
        p.prism(
            arc,
            0.2,
            at=(x, 1.0 + y * 0.4, 2.02 - 0.12 * (y < 0.5) - 0.1 * (y < 0)),
            bevel=0.05,
            color=color,
            parts=[orb((r * 1.2, r * 0.72, 0.12))],
        )
    p.cylinder(1.05, 0.2, at=(-2.6, 7.4, 2.1), axis="z", segments=20, look="neon", color="FFE7A8")
    for x, y in ((0.6, 8.2), (2.4, 6.6), (3.9, 8.0), (-0.6, 6.3)):
        p.prism(
            star(0.42),
            0.14,
            at=(x, y, 2.1),
            bevel=0,
            look="neon",
            color="FFE7A8",
            parts=[rod(0.24, 0.14, rot=(90, 0, 0))],
        )
    # Posts, curtains, the front with its scallops.
    for side in p.mirror("x"):
        p.box((0.9, 9.6, 0.9), foot=(5.95, 1.0, -2.0), bevel=0.14, color=CREAM, gradient=("DCC8A4", "FFF4DE"))
        p.ball(0.62, at=(5.95, 11.1, -2.0), detail=2, color=GOLD)
        folds = [(4.0 + 0.42 * i, 8.9 - 0.02 * i, -1.7 + (0.24 if i % 2 else -0.12)) for i in range(5)]
        p.blob(
            [limb((x, y, z), (x * 0.96 + 0.2, 1.3, z), 0.3, 0.36) for x, y, z in folds],
            melt=0.16,
            triangles=300,
            color=PLUM,
            material="Fabric",
            gradient=("4B2A55", "9A639F"),
            parts=[block((1.9, 7.8, 0.6), (4.85, 5.0, -1.6))],
        )
        p.torus(0.75, 0.13, at=(4.9, 4.2, -1.65), segments=14, color=GOLD, parts=False)
    p.box((13.2, 1.5, 1.0), at=(0, 10.1, -2.0), bevel=0.2, color=TEAL, gradient=("256E81", "4AA7B9"))
    for i in p.array(9, (1.3, 0, 0)):
        p.cylinder(
            0.64,
            0.5,
            at=(0, 9.4, -2.1),
            axis="z",
            segments=12,
            bevel=0,
            color=GOLD if i % 2 else CREAM,
            parts=i % 2 == 0,
        )
    crown = [(-3.6, 0), (3.6, 0), (2.6, 1.3), (1.2, 1.7), (0, 2.6), (-1.2, 1.7), (-2.6, 1.3)]
    p.prism(
        crown, 0.7, at=(0, 10.8, -2.0), bevel=0.14, color=BERRY, parts=[*triangle([(-3.6, 0), (3.6, 0), (0, 2.6)], 0.7)]
    )
    p.prism(star(0.85), 0.25, at=(0, 11.75, -2.42), bevel=0.07, color=GOLD, parts=[rod(0.6, 0.25, rot=(90, 0, 0))])
    for i in p.array(7, (1.6, 0, 0)):
        p.ball((0.36, 0.3, 0.3), at=(0, 1.1, -2.45), detail=1, look="neon", color=LAMP, parts=i % 2 == 0)
    p.light((0, 4.5, -2.6), "FFD9A0", 15, 1.1)


@prop("club_camera", file="club")
def club_camera(p):
    """A bellows camera on three legs that looks at the stage. 6 high."""
    for turn in (0, 120, 240):
        a = math.radians(turn + 180)
        foot = (1.35 * math.sin(a), 0.1, 1.35 * math.cos(a))
        p.tube([foot, (0, 3.7, 0)], 0.15, smooth=False, color=HONEY, material="Wood")
    p.cylinder(0.5, 0.3, at=(0, 3.75, 0), segments=14, color=BRASS)
    p.box((2.0, 1.8, 1.3), at=(0, 4.85, 0.5), bevel=0.14, look="timber", grain="x", color="C99A72")
    for i in range(4):
        p.box(
            (1.5 - 0.1 * i, 1.35 - 0.1 * i, 0.2),
            at=(0, 4.85, -0.3 - 0.27 * i),
            bevel=0.06,
            color=BERRY if i % 2 else PLUM,
            parts=[block((1.3, 1.2, 1.1), (0, 0, -0.4))] if i == 0 else False,
        )
    p.lathe(
        [(0.5, 0), (0.58, 0.4), (0.45, 0.45), (0.3, 0.3), (0, 0.28)],
        at=(0, 4.85, -1.3),
        rot=(-90, 0, 0),
        bevel=0.04,
        segments=16,
        color=BRASS,
        parts=[rod(0.55, 0.45, (0, 0.2, 0))],
    )
    p.cylinder(0.12, 0.8, foot=(0.75, 5.7, 0.5), segments=8, color=INK, parts=False)
    p.cylinder(0.62, 0.22, at=(0.75, 6.5, 0.3), axis="z", segments=16, look="neon", color="FFF1C4")
    p.box((2.1, 0.12, 1.9), at=(0, 5.8, 1.1), rot=(14, 0, 0), bevel=0.05, color=INK, material="Fabric", parts=False)
    p.box((2.1, 1.7, 0.12), at=(0, 4.8, 1.95), rot=(-6, 0, 0), bevel=0.05, color=INK, material="Fabric")


@prop("club_case", file="club")
def club_case(p):
    """A cabinet for four giant golf balls, 14 wide; the balls are props of their own. Its board is 2 high."""
    p.handmade = 0
    p.box((14.0, 1.6, 3.6), foot=(0, 0, 0), bevel=0.18, color=TEAL, gradient=("1F5F73", "3E9CB0"))
    p.box((14.4, 0.4, 4.0), foot=(0, 1.6, 0), bevel=0.12, look="timber", grain="x", color="D9B48F")
    p.box((13.6, 6.0, 0.3), at=(0, 4.9, 1.55), bevel=0.06, color=PLUM, gradient=("4B2A55", "8A5790"), material="Fabric")
    for x in (-6.8, 0, 6.8):
        p.box((0.5, 6.4, 0.5), foot=(x, 1.9, 1.2), bevel=0.09, look="timber", color="B98A68")
    p.box((14.8, 0.6, 4.2), at=(0, 8.3, -0.1), bevel=0.16, look="timber", grain="x", color="D9B48F")
    for i in p.array(12, (1.2, 0, 0)):
        p.cylinder(
            0.6, 0.3, at=(0, 7.9, -2.1), axis="z", segments=9, bevel=0, color=BERRY if i % 2 else CREAM, parts=False
        )
    with p.parts_only():
        p.box((14.4, 0.7, 0.24), at=(0, 8.2, -2.1), color=CREAM)
    for i in p.array(4, (3.4, 0, 0)):
        p.lathe(
            [(1.15, 0), (1.25, 0.2), (0.95, 0.35), (0.7, 0.2)],
            at=(0, 2.0, -0.6),
            bevel=0,
            segments=16,
            color=GOLD,
            parts=[rod(1.15, 0.3, (0, 0.15, 0))],
        )
        p.prism(star(0.42), 0.16, at=(0, 0.85, -1.82), bevel=0, color=GOLD, parts=False)
    p.light((0, 6.8, -2.8), "FFDCA8", 13, 0.9)


@prop("club_reel", file="club")
def club_reel(p):
    """A reel of thread as a stand for a little world. 2.6 high."""
    p.handmade = 0
    spool(p, 1.7, 2.5, SKYBLUE, sides=14, fine=False)


@prop("club_cloud", file="club")
def club_cloud(p):
    """A cloud of cotton wool, 15 wide, flat below."""
    p.blob(
        [
            lump((-4.6, 1.1, 0.2), (2.8, 1.7, 2.0)),
            lump((-0.6, 2.2, 0), (3.6, 3.0, 2.6)),
            lump((3.6, 1.5, -0.3), (3.0, 2.2, 2.2)),
            lump((6.4, 0.7, 0.2), (1.8, 1.1, 1.4)),
        ],
        melt=0.9,
        triangles=360,
        color="FFF1EC",
        gradient=("D9B4C8", "FFF6EE"),
        parts=[
            orb((2.8, 1.6, 2.0), (-4.6, 0.9, 0.2)),
            orb((3.6, 2.8, 2.6), (-0.6, 1.8, 0)),
            orb((3.0, 2.0, 2.2), (3.6, 1.2, -0.3)),
            orb((1.9, 1.0, 1.4), (6.2, 0.6, 0.2)),
        ],
    )
