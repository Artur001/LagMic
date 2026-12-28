"""Clover Hills: small groups for the lawn beside the tee, where everybody looks first. Somebody has just been here."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BERRY, BRASS, CREAM, INK, LEAF, RED, SKY, SUN, WOOD
from golfkit.shapes import block, limb, lump, orb, rod, rounded, softened

EARTH, STEM, PINK, SACK = "9A6B42", "4E9A3B", "F59BB4", "E8D2A6"


@prop("tree_wool", file="clover")
def tree_wool(p):
    """A ball of wool on a wooden bobbin, 11 high, with two knitting needles in it: somebody is not finished yet."""
    p.lathe([(1.5, 0), (1.5, 0.45), (0.7, 0.75), (0.62, 3.6), (1.5, 3.95), (1.5, 4.35), (0.4, 4.4)], bevel=0.08, segments=18, color=WOOD,
            material="Wood", parts=[rod(1.5, 0.5, (0, 0.25, 0)), rod(0.7, 3.4, (0, 2.2, 0)), rod(1.5, 0.45, (0, 4.15, 0))])  # fmt: skip
    p.cylinder(0.92, 1.5, at=(0, 2.0, 0), segments=14, color="C9E8A8", material="Fabric")
    p.ball(3.35, at=(0, 7.3, 0), detail=3, color="8ACB52", gradient=("5DAA45", "A5E070"), material="Fabric")
    for tilt, turn, color in ((18, 0, "C9E8A8"), (44, 25, "6DBE4F"), (74, 40, "C9E8A8"), (100, 70, "6DBE4F")):
        for apart in (-0.4, 0.4):
            far = math.sqrt(3.38**2 - apart**2)
            with p.group(at=(0, 7.3, 0), rot=(0, turn, tilt)):
                p.torus(far, 0.14, at=(0, apart, 0), segments=14, color=color, parts=False)
    for lean, turn, color in ((34, 20, RED), (-30, -12, SUN)):
        with p.group(at=(0, 7.6, 0), rot=(0, turn, lean)):
            p.cylinder(0.16, 6.6, at=(0, 1.9, 0), segments=8, color=CREAM, material="Wood")
            p.ball(0.42, at=(0, 5.2, 0), detail=2, color=color)


@prop("corner_picnic", file="clover")
def corner_picnic(p):
    """A checked cloth, 7 x 6, with a basket, a loaf and a cup. Three ants have started already."""
    p.handmade = 0
    p.sheet([(-3.4, -2.8), (3.4, -2.8), (3.4, 2.8), (-3.4, 2.8)], 0.14, at=(0, 0.2, 0), rot=(-90, 0, 0), color=CREAM, cell=1.4, warp=_ripple,
            parts=[block((6.8, 5.6, 0.4), (0, 0, -0.08))], material="Fabric")  # fmt: skip
    for i in range(5):
        for k in range(4):
            if (i + k) % 2 == 0:
                x, z = -2.72 + 1.36 * i, -2.1 + 1.4 * k
                p.box(
                    (1.34, 0.12, 1.38),
                    at=(x, 0.26, z),
                    bevel=0.04,
                    color=RED,
                    material="Fabric",
                    parts=i in (0, 2, 4) and k in (0, 2),
                )
    # The basket with its lid half open, and what is in it.
    with p.group(at=(1.5, 0.3, 0.9), rot=(0, 24, 0)):
        p.box(
            (2.6, 1.3, 1.8),
            foot=(0, 0, 0),
            taper=1.12,
            bevel=0.2,
            look="hay",
            color="E0B878",
            material="WoodPlanks",
            grain="x",
        )
        p.box((1.36, 0.22, 1.9), at=(-0.98, 1.62, 0), rot=(0, 0, 38), color="B27C48", material="Wood")
        p.tube(
            [(0, 1.2, -0.95), (0, 2.1, -0.6), (0, 2.3, 0), (0, 2.1, 0.6), (0, 1.2, 0.95)],
            0.14,
            color="B27C48",
            parts=False,
        )
        p.capsule(0.42, 2.0, at=(0.62, 1.5, 0.15), rot=(20, 0, 0), axis="z", color="D9964A")
        p.ball(0.4, at=(0.2, 1.42, -0.62), detail=2, color=LEAF, look="gloss", parts=False)
    p.lathe(
        [(0.34, 0), (0.46, 0.7), (0.38, 0.7), (0.3, 0.12), (0, 0.12)],
        at=(-0.7, 0.3, 0.9),
        bevel=0.03,
        segments=14,
        color=SKY,
        parts=[rod(0.44, 0.7, (0, 0.35, 0))],
    )
    p.cylinder(1.0, 0.14, at=(-1.7, 0.38, -0.7), segments=18, color="FFFDF6")
    p.prism(
        [(-0.62, -0.45), (0.7, -0.45), (-0.62, 0.7)],
        0.5,
        at=(-1.7, 0.7, -0.7),
        rot=(0, 30, 0),
        axis="y",
        bevel=0.08,
        color="F3D9A4",
        parts=[block((0.9, 0.7, 0.5))],
    )
    p.prism(
        [(-0.66, -0.5), (0.78, -0.5), (-0.66, 0.78)],
        0.14,
        at=(-1.7, 0.7, -0.7),
        rot=(0, 30, 0),
        axis="y",
        bevel=0.04,
        color=LEAF,
        parts=False,
    )
    # One behind the other, with a crumb.
    for i, (x, z) in enumerate(((0.3, -1.5), (1.1, -1.8), (1.9, -2.0))):
        with p.group(at=(x, 0.42, z), rot=(0, 18, 0)):
            for dx, r in ((-0.24, 0.17), (0.02, 0.13), (0.24, 0.17)):
                p.ball(r, at=(dx, 0, 0), detail=1, color=INK, parts=False)
            if i == 1:
                p.box((0.5, 0.34, 0.4), at=(0, 0.3, 0), rot=(0, 20, 8), color="D9964A")


def _ripple(q):
    """A cloth on grass is never flat."""
    return q + 0.06 * np.stack([0 * q[:, 0], 0 * q[:, 0], np.sin(q[:, 0] * 1.7) + np.sin(q[:, 1] * 2.1 + 1)], 1)


@prop("corner_garden", file="clover")
def corner_garden(p):
    """A watering can, a rake and two bags of seed beside a bed with three brave seedlings, 7 wide."""
    p.prism(
        softened([(-3.3, -1.5), (1.4, -1.7), (1.7, 0.9), (-3.0, 1.2)], 0.5),
        0.36,
        axis="y",
        at=(-0.2, 0.12, 0.6),
        color=EARTH,
        gradient=("6E4A2C", "A97948"),
        material="Ground",
        parts=[block((4.8, 2.7, 0.36), (-0.8, -0.3, 0))],
    )
    for x in (-2.3, -0.9, 0.5):
        with p.group(at=(x, 0.25, 0.7), rot=(0, 25 * x, 0)):
            p.cylinder(0.1, 0.9, foot=(0, 0, 0), segments=6, color=STEM, parts=False)
            for side in (-1, 1):
                p.ball(
                    (0.46, 0.12, 0.26),
                    at=(side * 0.38, 0.95, 0),
                    rot=(0, 0, side * 24),
                    detail=1,
                    color="86CF57",
                    parts=[block((0.8, 0.16, 0.42))],
                )
    # The watering can.
    with p.group(at=(2.2, 0, -1.2), rot=(0, 32, 0), color=SKY, look="gloss"):
        p.frustum(1.0, 0.84, 1.7, foot=(0, 0.02, 0), segments=18)
        p.torus(0.88, 0.1, at=(0, 1.7, 0), segments=16, color=CREAM, parts=False)
        p.cylinder(0.7, 0.1, at=(0, 1.72, 0), segments=14, color="2F7FB8", parts=False)
        p.tube(
            [(-0.7, 0.45, 0), (-1.5, 0.9, 0), (-2.0, 1.95, 0)],
            [0.28, 0.22, 0.18],
            parts=[rod(0.2, 1.9, (-1.4, 1.2, 0), (0, 0, 40))],
        )
        p.frustum(0.24, 0.52, 0.36, at=(-2.15, 2.12, 0), rot=(0, 0, 32), segments=14, color=SUN)
        p.tube(
            [(0.8, 0.5, 0), (1.55, 0.95, 0), (1.3, 1.95, 0), (0.5, 2.3, 0), (-0.45, 1.75, 0)],
            0.14,
            parts=[rod(0.13, 1.5, (1.25, 1.2, 0))],
        )
    # The rake lies across the bed, teeth up: do not step on it.
    with p.group(at=(-0.6, 0.55, -1.5), rot=(0, 12, 4)):
        p.cylinder(0.14, 5.6, axis="x", segments=8, color=WOOD, material="Wood")
        p.box((0.3, 0.26, 1.7), at=(-2.8, 0.04, 0), color=RED)
        for z in (-0.66, -0.22, 0.22, 0.66):
            p.prism(rounded(0.16, 0.6, 0), 0.16, at=(-2.8, 0.42, z), bevel=0, color=RED, parts=False)
    for x, z, turn, color in ((2.9, 1.2, 14, "F0892F"), (1.6, 2.0, -16, BERRY)):
        with p.group(at=(x, 0, z), rot=(4, turn, -3)):
            p.box((1.35, 1.75, 0.85), foot=(0, 0, 0), bevel=0.2, color=SACK, material="Fabric")
            p.box((1.2, 0.3, 0.6), at=(0, 1.8, 0), bevel=0.1, color=color, parts=False)
            p.prism(
                [(-0.34, 0.3), (0.34, 0.3), (0, -0.5)],
                0.14,
                at=(0, 0.85, -0.45),
                color=color,
                parts=[block((0.44, 0.44, 0.14), (0, 0.08, 0), (0, 0, 45))],
            )
            p.ball((0.2, 0.2, 0.08), at=(0, 1.25, -0.46), detail=1, color=LEAF, parts=False)


@prop("corner_mole", file="clover")
def corner_mole(p):
    """Two molehills. The mole looks out of one of them, and through a periscope at the ball out of the other. 6 wide."""
    earth = dict(color=EARTH, gradient=("6E4A2C", "B98A58"), material="Ground")
    p.blob(
        [
            lump((0, 0, 0), (1.7, 1.25, 1.6)),
            lump((-1.0, -0.1, 0.5), (0.9, 0.7, 0.9)),
            lump((0.9, -0.1, -0.7), (0.8, 0.6, 0.8)),
        ],
        at=(-1.5, 0, 0),
        floor=0,
        melt=0.4,
        bumpy=0.12,
        triangles=300,
        parts=[orb((1.8, 1.3, 1.7))],
        **earth,
    )
    p.blob(
        [lump((0, 0, 0), (1.15, 0.8, 1.1)), lump((0.7, -0.1, 0.4), (0.7, 0.45, 0.7))],
        at=(1.9, 0, 0.7),
        floor=0,
        melt=0.4,
        bumpy=0.12,
        triangles=180,
        parts=[orb((1.25, 0.85, 1.2))],
        **earth,
    )
    with p.group(at=(-1.5, 1.15, -0.25)):
        p.ball((0.78, 0.86, 0.74), at=(0, 0.3, 0), detail=3, color="4B4556", gradient=("37323F", "5D566B"))
        p.capsule(0.3, 0.9, at=(0, 0.22, -0.66), axis="z", color="5D566B", parts=False)
        p.ball(0.3, at=(0, 0.26, -1.1), detail=2, color=PINK, look="gloss")
        for _ in p.mirror("x"):
            p.ball((0.36, 0.2, 0.42), at=(0.86, -0.16, -0.5), rot=(-20, 20, 0), detail=2, color=PINK)
            p.torus(
                0.24,
                0.07,
                at=(0.27, 0.6, -0.66),
                axis="z",
                segments=12,
                color=BRASS,
                parts=[rod(0.26, 0.12, color=INK)],
            )
            p.ball((0.1, 0.12, 0.08), at=(0.27, 0.6, -0.68), detail=1, color="FFFFFF", parts=False)
        p.lathe(
            [(0.8, 0), (0.78, 0.14), (0.5, 0.22), (0.42, 0.62), (0, 0.7)],
            at=(0, 0.92, 0.05),
            rot=(-6, 0, 8),
            segments=14,
            bevel=0.04,
            color=SUN,
            parts=[rod(0.8, 0.16, (0, 0.08, 0)), rod(0.48, 0.5, (0, 0.38, 0))],
        )
    with p.group(at=(1.9, 0.5, 0.7)):
        p.cylinder(0.24, 1.9, foot=(0, 0, 0), segments=12, color="B9C3CF", look="metallic")
        p.cylinder(0.3, 0.95, at=(0, 1.95, -0.25), axis="z", segments=12, color="B9C3CF", look="metallic")
        p.cylinder(0.24, 0.1, at=(0, 1.95, -0.75), axis="z", segments=12, color=SKY, look="gloss")
    for x, z, r in ((0.35, -1.0, 0.24), (0.7, 1.6, 0.3), (-3.3, -0.9, 0.22), (3.2, -0.3, 0.2)):
        p.ball(r, at=(x, 0.1, z), detail=1, color=EARTH, parts=False)


@prop("corner_letter", file="clover")
def corner_letter(p):
    """A letter box on a post, a gate as small as a cat that leads nowhere, and a doormat, 6.5 wide."""
    paint = dict(color=CREAM, material="Wood")
    for x in (-3.0, -0.9, 1.1):
        p.box((0.42, 2.0, 0.42), foot=(x, -0.1, 0), wobble=0.01, **paint)
        p.ball(0.28, at=(x, 2.02, 0), detail=2, color=RED, parts=False)
    for y in (0.65, 1.35):
        p.box((2.1, 0.24, 0.2), at=(-1.95, y, 0), parts=y < 1, **paint)
    for x in (-2.45, -1.95, -1.45):
        p.prism(
            [(-0.17, 0), (0.17, 0), (0.17, 1.5), (0, 1.72), (-0.17, 1.5)],
            0.18,
            at=(x, 0.1, -0.12),
            parts=[block((0.34, 1.6, 0.18), (0, 0.8, 0))],
            **paint,
        )
    with p.group(at=(-0.7, 0, 0), rot=(0, 52, 0)):  # the gate stands open
        for y in (0.55, 1.25):
            p.box((1.6, 0.22, 0.2), at=(0.85, y, 0), color=SUN, material="Wood", parts=False)
        for x in (0.25, 0.85, 1.45):
            p.box(
                (0.32, 1.3, 0.18),
                at=(x, 0.9, -0.1),
                color=SUN,
                material="Wood",
                parts=x == 0.85 and [block((1.6, 1.1, 0.2))],
            )
    p.box((1.5, 0.14, 1.0), at=(0.1, 0.12, -1.1), rot=(0, 6, 0), color="B98A58", material="Fabric")
    p.prism(
        [(0.3 * math.cos(a), 0.3 * math.sin(a)) for a in (k * math.tau / 10 for k in range(10))],
        0.1,
        axis="y",
        at=(0.1, 0.2, -1.1),
        color=RED,
        parts=False,
    )
    with p.group(at=(2.7, 0, 0.2), rot=(0, 20, 0)):
        p.box((0.42, 2.7, 0.42), foot=(0, -0.1, 0), color=WOOD, material="Wood")
        shape = [
            (-0.72, 0),
            (0.72, 0),
            (0.72, 0.7),
            *((0.72 * math.cos(a), 0.7 + 0.72 * math.sin(a)) for a in (math.radians(d) for d in range(20, 180, 20))),
            (-0.72, 0.7),
        ]
        p.prism(
            shape,
            2.0,
            at=(0, 2.6, 0),
            color=RED,
            look="gloss",
            bevel=0.12,
            parts=[block((1.44, 0.75, 2.0), (0, 0.37, 0)), rod(0.72, 2.0, (0, 0.72, 0), (90, 0, 0))],
        )
        p.prism([(x * 0.86, 0.08 + y * 0.88) for x, y in shape], 0.12, at=(0, 2.6, -1.02), color="B93E22", parts=False)
        p.box((1.0, 0.66, 0.12), at=(0.12, 3.2, -1.2), rot=(12, 0, 10), color="FFFDF6")
        p.prism(
            [(-0.14, 0), (0.14, 0), (0.14, 0.9), (0.72, 0.9), (0.72, 1.4), (-0.14, 1.4)],
            0.14,
            at=(-0.8, 3.0, 0),
            rot=(0, 90, 0),
            color=SUN,
            parts=[block((0.6, 0.5, 0.14), (0.3, 1.15, 0)), block((0.24, 1.2, 0.14), (0, 0.6, 0))],
        )


@prop("corner_barrow", file="clover")
def corner_barrow(p):
    """A wheelbarrow full of tulips and a pair of boots that somebody has stepped out of, 6 long."""
    with p.group(at=(-0.5, 0, 0)):
        p.torus(0.72, 0.2, at=(-2.2, 0.88, 0), axis="z", segments=18, color=INK, parts=[rod(0.9, 0.36)])
        p.cylinder(0.3, 0.44, at=(-2.2, 0.88, 0), axis="z", segments=10, color=SUN)
        p.prism(
            [(-1.5, 0.95), (1.1, 0.95), (1.7, 2.3), (-2.3, 2.3)],
            2.5,
            color=RED,
            bevel=0.14,
            look="gloss",
            parts=[block((3.2, 1.35, 2.5), (-0.2, 1.62, 0))],
        )
        p.box((3.5, 0.3, 2.1), at=(-0.3, 2.28, 0), bevel=0.1, color=EARTH, material="Ground")
        for _ in p.mirror("z"):
            p.tube(
                [(-2.2, 0.88, 0.6), (0.6, 1.0, 0.95), (3.1, 1.75, 1.1)],
                0.15,
                smooth=False,
                color=WOOD,
                material="Wood",
                parts=[rod(0.15, 3.4, (1.5, 1.3, 1.0), (0, 0, -75))],
            )
            p.box((0.26, 1.1, 0.26), at=(0.9, 0.5, 0.95), rot=(0, 0, 10), color=WOOD, material="Wood", parts=False)
        for i, (x, z, tall, color) in enumerate(
            ((-1.6, 0.5, 1.5, SUN), (-0.9, -0.5, 1.9, PINK), (-0.1, 0.45, 1.7, "FFFDF6"), (0.6, -0.4, 1.4, BERRY))
        ):
            p.cylinder(0.12, tall, foot=(x, 2.35, z), segments=6, color=STEM, parts=i < 3)
            p.lathe(
                [(0, 0), (0.4, 0.2), (0.44, 0.55), (0.28, 1.0), (0, 0.7)],
                at=(x, 2.25 + tall, z),
                segments=9,
                bevel=0,
                color=color,
                parts=[orb((0.42, 0.52, 0.42), (0, 0.45, 0))] if i < 3 else False,
            )
            p.ball((0.16, 0.5, 0.3), at=(x + 0.25, 2.8, z), rot=(0, 40 * i, -24), detail=1, color="5DAA45", parts=False)
    for x, turn in ((2.5, 24), (3.4, -8)):
        with p.group(at=(x, 0, -1.7), rot=(0, turn, 0)):
            p.lathe(
                [(0.36, 0.1), (0.36, 1.0), (0.46, 1.6), (0.36, 1.6), (0.3, 1.0), (0, 0.9)],
                segments=12,
                bevel=0.03,
                color=SKY,
                look="gloss",
                parts=[rod(0.4, 1.5, (0, 0.85, 0))],
            )
            p.ball((0.38, 0.34, 0.66), at=(0, 0.3, -0.34), detail=2, color=SKY, look="gloss")


@prop("button_snail", file="clover")
def button_snail(p):
    """A snail with a coat button for a house, 2.4 long. It has set out for the cup; today it will make it."""
    p.blob([limb((-1.1, 0.22, 0), (0.75, 0.28, 0), 0.2, 0.36), limb((0.75, 0.28, 0), (1.05, 1.05, 0), 0.34, 0.3), lump((1.12, 1.2, 0), (0.38, 0.36, 0.36))],
           melt=0.12, triangles=260, floor=0, color="F2C98C", gradient=("D9A566", "FBE3B8"), parts=[block((1.9, 0.44, 0.6), (-0.1, 0.22, 0)), orb((0.42, 0.5, 0.42), (1.08, 0.95, 0))])  # fmt: skip
    p.button(0.95, at=(-0.25, 1.1, 0), rot=(-90, 0, 0), thickness=0.5, tint=True, color=RED, thread=CREAM)
    for z in (-0.2, 0.2):
        p.cylinder(0.05, 0.5, at=(1.2, 1.65, z), rot=(z * 60, 0, -10), segments=6, color="F2C98C", parts=False)
        p.ball(0.12, at=(1.25, 1.95, z * 1.6), detail=1, color=INK, parts=[orb(0.13, (-0.05, -0.42, -z * 0.3))])
