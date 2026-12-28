"""Clover Hills: bigger landmarks of single holes, and the ducks and the little mill the ball has to get past."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, RED, SKY, SUN, WOOD
from golfkit.shapes import block, orb, rod

from .clover_animals import _duck, head


@prop("balloon_sheep", file="clover")
def balloon_sheep(p):
    """A hot-air balloon, 9 wide and 15 high. The sheep has taken off in it. The origin is under the basket."""
    p.handmade = 0
    middle, radius = 10.4, 4.4

    def slice_(low, high, color, **more):
        """A band of the envelope between two heights, given as angles from its equator."""
        around = [(radius * math.cos(a), middle + radius * 1.06 * math.sin(a)) for a in np.linspace(low, high, 6)]
        p.lathe(
            [(0, around[0][1]), *around, (0, around[-1][1])], bevel=0.02, segments=26, color=color, material="Fabric", **more
        )

    slice_(-1.0, -0.3, RED, parts=[orb((radius, radius * 1.06, radius), (0, middle, 0), color=RED)])
    slice_(-0.3, 0.3, CREAM, parts=[rod(radius * 1.01, 2.0, (0, middle, 0))])
    slice_(0.3, 1.1, SKY, parts=[orb((radius * 0.93, 2.9, radius * 0.93), (0, middle + 2.0, 0))])
    slice_(1.1, math.pi / 2, SUN, parts=[rod(1.9, 0.5, (0, middle + 4.6, 0))])
    p.lathe(
        [(1.3, 5.2), (2.4, 6.75), (2.2, 6.75), (1.1, 5.2)],
        segments=20,
        color=SUN,
        material="Fabric",
        parts=[rod(2.0, 1.5, (0, 6.2, 0))],
    )
    for turn in p.repeat_circle(6, radius=radius * 0.985):
        p.cylinder(0.8, 0.3, at=(0, middle, 0), axis="z", segments=14, color=SUN if turn % 2 else RED)
    for x in (-1, 1):
        for z in (-1, 1):
            p.tube([(x * 1.2, 2.0, z * 1.2), (x * 0.95, 5.4, z * 0.95)], 0.09, smooth=False, color=INK)
    p.box((2.9, 1.9, 2.9), at=(0, 1.0, 0), taper=1.0, look="planks", color="C98B4E", material="WoodPlanks", bevel=0.2)
    p.box((3.2, 0.4, 3.2), at=(0, 2.0, 0), bevel=0.15, color=RED, material="Fabric")
    p.ball((1.0, 0.95, 0.95), at=(0, 2.6, 0.35), detail=2, color="FBF3E2", material="Fabric")
    head(p, at=(0, 3.35, -0.75))


@prop("toadstool_house", file="clover")
def toadstool_house(p):
    """Somebody lives in this toadstool: 13 wide, 12 high, with a door, two windows and a crooked chimney."""
    p.handmade = 0
    p.lathe(
        [(0, 0), (4.0, 0), (3.7, 1.2), (3.0, 3.4), (2.9, 5.6), (0, 5.8)], smooth=True, segments=24, color=CREAM, gradient=("DCC9A2", "FFF6E2"),
        parts=[rod(3.7, 2.2, (0, 1.1, 0)), rod(3.05, 4.6, (0, 3.5, 0))],
    )  # fmt: skip
    dome = [(6.2 * math.cos(a), 5.4 + 5.0 * math.sin(a)) for a in np.linspace(0, math.pi / 2, 9)]
    p.lathe(
        [(2.6, 5.3), (5.2, 4.5), (6.1, 4.8), *dome[:-1], (0, 10.4)], smooth=True, segments=24, color=RED, gradient=("C93A22", "F0653F"),
        parts=[rod(6.15, 0.9, (0, 5.0, 0)), orb((6.17, 2.3, 6.17), (0, 6.0, 0)), orb((5.5, 3.4, 5.5), (0, 7.05, 0))],
    )  # fmt: skip
    p.torus(5.2, 0.2, at=(0, 4.55, 0), axis="y", segments=24, color="FFF3D0", parts=[rod(5.4, 0.3)])
    spots = ((-90, 40, 1.1), (-140, 62, 0.8), (-38, 64, 0.95), (20, 38, 0.9), (95, 45, 1.0), (165, 48, 1.1), (60, 70, 0.8))
    for turn, lean, size in spots:
        a, b = math.radians(turn), math.radians(lean)
        out = np.array([math.sin(b) * math.cos(a), math.cos(b), math.sin(b) * math.sin(a)])
        normal = out / [6.2, 5.0, 6.2]
        normal /= np.linalg.norm(normal)
        lie = (math.degrees(math.asin(normal[2])), 0, math.degrees(math.atan2(-normal[0], normal[1])))
        with p.group(at=tuple(out * [6.1, 4.95, 6.1] + [0, 5.4, 0]), rot=lie):
            p.cylinder(size, 0.34, bevel=0.1, segments=12, color="FFF8E6")
    # The front door, round at the top, with a button for a knob, and a doormat.
    p.box((2.3, 2.9, 0.5), at=(0, 1.65, -3.75), bevel=0.1, look="planks", color="4E9A8E", material="WoodPlanks")
    p.cylinder(1.15, 0.5, at=(0, 3.1, -3.55), axis="z", segments=20, color="4E9A8E", material="WoodPlanks")
    p.torus(1.3, 0.2, at=(0, 3.1, -3.6), axis="z", segments=18, color=WOOD, parts=[rod(1.42, 0.3, (0, 0, 0.1), (90, 0, 0))])
    p.button(0.2, at=(0.75, 1.7, -4.05), rot=(-90, 0, 0), color=BRASS, parts=[orb(0.22)])
    p.box((3.0, 0.4, 1.6), at=(0, 0.2, -4.6), bevel=0.12, color="C9BBA2", material="Slate")
    for side in p.mirror("x"):
        with p.group(at=(2.35, 3.2, -2.15), rot=(0, -47, 0)):
            p.cylinder(0.75, 0.3, axis="z", segments=18, color="FFE08A", look="neon", material="Neon")
            p.torus(0.8, 0.16, axis="z", segments=16, at=(0, 0, -0.1), color=WOOD, parts=False)
            p.box((1.5, 0.18, 0.2), at=(0, 0, -0.18), color=WOOD, bevel=0.04)
    with p.group(at=(2.6, 9.3, 1.0), rot=(0, 0, -9)):
        p.cylinder(0.7, 2.8, segments=14, look="stone", color="B9A58C", material="Cobblestone")
        p.cylinder(0.95, 0.45, at=(0, 1.5, 0), segments=14, color=RED)
    p.effect("chimney_smoke", (2.9, 11.2, 1.0))


@prop("mill_little", file="clover")
def mill_little(p):
    """The smallest mill of the hill stands astride a plank, 4.4 wide between its legs. It takes the sails of the big mills:
    hub 8.1 high, 3.4 in front of the middle, on the side the ball comes from. Its legs reach 6 studs below the plank."""
    p.handmade = 0
    for _ in p.mirror("x"):
        p.box((1.0, 12.0, 3.2), at=(2.85, -0.4, 0.4), bevel=0.15, look="timber", color=WOOD, material="Wood")
        p.box((1.7, 1.6, 4.2), at=(2.95, -5.2, 0.4), bevel=0.25, look="stone", color="B9A58C", material="Cobblestone")
    p.box((7.6, 0.6, 5.0), at=(0, 5.7, 0.4), bevel=0.15, look="planks", color="C98B4E", material="WoodPlanks")
    p.frustum(
        3.0,
        2.3,
        4.2,
        at=(0, 8.0, 0.4),
        segments=8,
        color=CREAM,
        gradient=("E2D2B0", "FFF6E2"),
        parts=[rod(2.9, 2.2, (0, -1.0, 0)), rod(2.5, 2.2, (0, 1.0, 0))],
    )
    p.cone(
        3.1,
        2.8,
        at=(0, 11.4, 0.4),
        segments=12,
        color=SUN,
        parts=[rod(2.9, 0.7, (0, -1.0, 0)), rod(2.1, 0.8, (0, -0.3, 0)), rod(1.2, 1.2, (0, 0.6, 0))],
    )
    p.ball(0.45, at=(0, 13.0, 0.4), color=RED)
    p.cylinder(0.35, 1.6, at=(0, 8.1, 2.9), axis="z", color=WOOD, material="Wood")
    p.cylinder(0.65, 0.3, at=(0, 9.0, -2.1), axis="z", segments=14, color="FFE08A", material="Neon", look="neon")


@prop("duck_swimmer", file="clover")
def duck_swimmer(p):
    """A duck in a swimming ring, 3 across: the ball bounces softly off the ring."""
    p.handmade = 0
    p.solid("Cylinder", "Bumper", (1.9, 2.9, 2.9), at=(0, 1.0, 0), rot=(0, 0, 90), power=0.45)
    for turn in p.repeat_circle(8, radius=1.05):
        p.ball((0.52, 0.42, 0.42), at=(0, 0.6, 0), detail=2, color=RED if turn % 2 else CREAM, parts=False)
    p.cylinder(1.45, 0.62, at=(0, 0.6, 0), color=RED, mesh=False)
    p.cylinder(1.2, 0.72, at=(0, 0.6, 0), color=CREAM, mesh=False)
    with p.group(at=(0, 0.5, -0.1), scale=0.8):
        _duck(p)


@prop("brook_bed", file="clover")
def brook_bed(p):
    """Eight studs of brook across a lane, 5 wide: water in a bed of pebbles. The waves that travel are `brook_waves`."""
    p.handmade = 0
    p.box((4.7, 0.16, 7.98), at=(0, -0.04, 0), bevel=0.03, color="3AA9DC", look="gloss", material="SmoothPlastic")
    for side in (-1, 1):
        for i in range(6):
            size = 0.3 + 0.12 * ((i * 5 + side) % 3)
            at = (side * (2.42 + 0.06 * (i % 2)), 0.02, -3.4 + 1.33 * i)
            p.ball(
                (0.26, 0.17, size + 0.16), at=at, detail=2, color=("E6DCC8", "C9BBA2", "F4EBDA")[(i + side) % 3], parts=False
            )
        p.box((0.45, 0.3, 7.96), at=(side * 2.45, 0.0, 0), color="E6DCC8", material="Slate", mesh=False)


@prop("brook_waves", file="clover")
def brook_waves(p):
    """Crests of paper-white foam, 1.6 studs apart, that point the way the water runs."""
    p.handmade = 0
    crest = [
        (-1.5, -0.35),
        (-0.75, 0.1),
        (0, 0.35),
        (0.75, 0.1),
        (1.5, -0.35),
        (1.5, -0.05),
        (0.75, 0.42),
        (0, 0.68),
        (-0.75, 0.42),
        (-1.5, -0.05),
    ]
    for i in range(5):
        p.prism(
            crest, 0.07, at=(0.35 * (-1) ** i, 0.07, 3.0 - 1.6 * i), axis="y", bevel=0.02, color="E9F8FF" if i % 2 else "9ADCF5",
            parts=[block((1.6, 0.3, 0.07), (x * 0.74, 0.12, 0), (0, 0, -x * 23)) for x in (-1, 1)],
        )  # fmt: skip


@prop("daisies", file="clover")
def daisies(p):
    """Four small daisies, like buttons on the lawn."""
    p.handmade = 0
    for x, z, size in ((-1.3, 0.4, 0.5), (0.2, -0.9, 0.62), (1.4, 0.5, 0.46), (0.0, 1.2, 0.4)):
        petals = [(size * r * math.cos(a), size * r * math.sin(a)) for r, a in zip([1, 0.55] * 7, np.arange(14) * math.pi / 7)]
        p.prism(petals, 0.14, at=(x, 0.16, z), axis="y", bevel=0, color="FFFDF6", parts=[rod(size * 0.9, 0.14, rot=(90, 0, 0))] if size > 0.4 else False)
        p.ball((size * 0.36, 0.14, size * 0.36), at=(x, 0.24, z), detail=1, color=SUN, parts=size > 0.48)
