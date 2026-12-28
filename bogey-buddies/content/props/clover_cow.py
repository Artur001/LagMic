"""The clockwork cow of hole 9, as big as a house. She sits side-on to the player and turns her head to him. Her belly is a
glass milk bottle with a spiral lane inside; the hole draws the lane, these props are only looks.

All pieces share one origin: the middle of the spiral, at the height of its lower end. The player comes from +Z; the lane
enters 8 studs to the +X side through the mouth and leaves on the same side at the back."""

import math

import numpy as np
import shapely

from golfkit.props import prop
from golfkit.shading import BRASS, INK, RED, SUN
from golfkit.shapes import block, lump, orb, rod, softened

HIDE, PATCH, PINK, HORN = "FFF6E6", "5A4038", "F5A6A8", "E9D3A0"
SIDE = 8.0  # how far the lane lies beside the middle of the belly


@prop("cow_belly", file="clover")
def cow_belly(p):
    """The bottle: glass between two tin rings, 26 wide, with the felt back, the key in her side, legs and tail."""
    p.handmade = 0
    # Glass. In the plain version flat panes, left out where the lane goes in and out.
    glass = [(12.7, -0.2), (13.0, 1.5), (13.0, 9.2), (12.2, 11.4)]
    p.lathe(
        [*glass, (11.95, 11.3), (12.75, 9.1), (12.75, 1.5), (12.45, -0.2), (12.7, -0.2)],
        segments=40,
        bevel=0.05,
        look="glass",
        color="CFEFFF",
        parts=False,
    )
    for i in range(12):
        a = math.radians(i * 30 + 15)
        x, z = 12.75 * math.cos(a), 12.75 * math.sin(a)
        if x > 4.5 and abs(z) > 6:
            continue
        p.box((6.7, 9.6, 0.2), at=(x, 4.8, z), rot=(0, 90 - math.degrees(a), 0), look="glass", color="CFEFFF", mesh=False)
    # Tin rings, the lower one is what she sits on; it is open where the lane leaves.
    p.torus(12.75, 0.45, at=(0, 11.3, 0), axis="y", segments=40, color=BRASS, look="metallic", parts=False)
    p.lathe(
        [(10.6, -1.7), (13.0, -1.7), (13.2, -1.2), (12.9, -0.3), (12.3, -0.2), (10.6, -1.4), (10.6, -1.7)],
        segments=36,
        bevel=0.1,
        color=HIDE,
        material="Fabric",
        parts=[rod(13.0, 0.4, (0, -1.6, 0))],
    )
    p.cylinder(12.95, 0.9, at=(0, 11.3, 0), color=BRASS, mesh=False, material="Metal")
    # Her back: a felt dome with brown patches and a stitched seam.
    dome = [(12.6 * math.cos(a), 11.4 + 6.4 * math.sin(a)) for a in np.linspace(0, math.pi / 2, 9)]
    p.lathe(
        [(0, 11.3), *dome[:-1], (0, 17.8)],
        smooth=False,
        bevel=0.1,
        segments=40,
        color=HIDE,
        gradient=("E9D8BC", "FFFBF2"),
        material="Fabric",
        parts=[orb((12.6, 6.4, 12.6), (0, 11.4, 0))],
    )
    for x, z, rx, rz in (
        (-5.5, 6.6, 3.6, 2.4),
        (3.6, 7.4, 2.4, 1.9),
        (-8.6, -1.2, 2.4, 3.2),
        (1.0, -5.5, 4.0, 2.8),
        (0.5, 1.2, 2.2, 1.8),
    ):
        y = 11.4 + 6.4 * math.sqrt(max(0.02, 1 - (x * x + z * z) / 12.6**2))
        n = np.array([x / 12.6**2, (y - 11.4) / 6.4**2, z / 12.6**2])
        n /= np.linalg.norm(n)
        p.ball(
            (rx, 0.55, rz),
            at=(x, y - 0.12, z),
            rot=(math.degrees(math.asin(n[2])), 0, math.degrees(math.atan2(-n[0], n[1]))),
            detail=3,
            color=PATCH,
            material="Fabric",
        )
    # The key in her side turns, and small wheels show that she is wound up.
    turn = p.decor("Spin", (-3.2, 13.0, 11.0), (0, 0.18, 1), 6)
    p.cylinder(1.5, 0.8, at=(-3.2, 13.0, 11.3), rot=(-10, 0, 0), axis="z", segments=22, color=RED)
    p.key(8.0, at=(-3.2, 13.0, 11.4), rot=(10, 180, 0), decor=turn, material="Metal")
    # Hooves in front, as she sits, and the udder that nobody expected to be a button.
    for x, z, a in ((-9.0, 11.2, 24), (-1.6, 14.0, 2)):
        with p.group(at=(x, 0.2, z), rot=(0, -a, 0)):
            p.capsule(1.9, 6.5, at=(0, 0, 0), axis="z", color=HIDE, material="Fabric")
            p.cylinder(1.95, 1.7, at=(0, 0, 3.0), axis="z", bevel=0.4, segments=18, color=PATCH)
            p.cylinder(0.8, 0.2, segments=14, at=(0, 0, 3.86), rot=(90, 0, 0), color=PINK, parts=[rod(0.8, 0.2)])
    # The tail with a bow.
    lift = p.decor("Swing", (-9, 9, -9), (0.4, 0, 1), 3.2, 0.24)
    with p.group(at=(2.5, 0, -5), decor=lift):
        p.tube(
            [(-11.2, 8.5, -4), (-14.2, 9.6, -4.2), (-15.6, 12.4, -4.4), (-15.0, 15.4, -4.6)],
            [0.75, 0.62, 0.52, 0.45],
            color=HIDE,
            material="Fabric",
        )
        p.blob(
            [lump((-15.0, 16.4, -4.6), (1.2, 1.5, 1.2)), lump((-15.5, 17.6, -4.6), (0.7, 1.0, 0.7))],
            triangles=240,
            color=PATCH,
            material="Fabric",
        )
        for s in (-1, 1):
            p.ball(
                (1.25, 0.75, 0.42), at=(-15.2 + s * 1.15, 14.6, -4.0), rot=(0, 0, s * 18), detail=2, color=RED, material="Fabric"
            )
        p.ball(0.5, at=(-15.2, 14.6, -3.8), detail=2, color=SUN)


@prop("cow_head", file="clover")
def cow_head(p):
    """Her head, 15 wide: the lane runs in through the mouth, 8.4 wide. The middle of the mouth's floor is the origin; it
    looks at −Z, so turn it by 180 degrees towards the player."""
    p.handmade = 0
    mouth = shapely.Polygon(softened([(-4.2, -2.6), (4.2, -2.6), (4.2, 3.6), (2.6, 5.2), (-2.6, 5.2), (-4.2, 3.6)], 1.2))
    skull = shapely.Polygon(
        softened([(-6.6, -2.4), (6.6, -2.4), (7.0, 3.0), (6.0, 9.6), (4.4, 12.6), (-4.4, 12.6), (-6.0, 9.6), (-7.0, 3.0)], 2.2)
    )
    p.prism(skull.difference(mouth), 7.0, at=(0, 0, 1.0), bevel=1.1, color=HIDE, gradient=("F0DFC2", "FFFBF2"), material="Fabric", parts=[
        *(block((2.5, 7.0, 7.0), (x * 5.5, 1.1, 0)) for x in (-1, 1)), block((13.0, 3.8, 7.0), (0, 7.0, 0)), block((10.4, 3.4, 7.0), (0, 10.8, 0)), *(block((2.4, 2.4, 6.9), (x * 5.1, 9.4, 0), (0, 0, x * 24)) for x in (-1, 1)),
        rod(1.2, 6.9, (6.0, 4.6, 0), (90, 0, 0)), rod(1.2, 6.9, (-6.0, 4.6, 0), (90, 0, 0)),
    ])  # fmt: skip
    # The muzzle: a pink cushion round the mouth, with two nostrils and a happy upper lip.
    lips = shapely.Polygon(
        softened([(-6.0, -2.2), (6.0, -2.2), (6.7, 1.6), (6.0, 5.6), (3.6, 7.6), (-3.6, 7.6), (-6.0, 5.6), (-6.7, 1.6)], 2.0)
    )
    p.prism(lips.difference(mouth), 2.6, piece="lips", at=(0, 0, -3.0), bevel=0.7, color=PINK, gradient=("E98A90", "FFC0BE"), material="Fabric", parts=[
        *(block((2.1, 6.2, 2.6), (x * 5.25, 1.2, 0)) for x in (-1, 1)), block((9.6, 2.5, 2.6), (0, 6.3, 0)), *(rod(1.7, 2.58, (x * 4.6, 5.3, 0), (90, 0, 0)) for x in (-1, 1)),
    ])  # fmt: skip
    for _ in p.mirror("x"):
        p.ball((0.75, 0.5, 0.3), at=(2.3, 6.5, -4.3), rot=(0, 0, -14), detail=2, color="B4475A")
        # Eyes: big buttons, half shut and very content.
        p.cylinder(1.5, 0.5, at=(3.0, 9.6, -2.7), axis="z", segments=26, bevel=0.15, color="FFFFFF")
        p.cylinder(0.95, 0.36, at=(2.8, 9.4, -2.95), axis="z", segments=18, bevel=0.1, color=INK)
        p.ball(0.26, at=(2.45, 9.85, -3.25), detail=1, color="FFFFFF")
        p.box((3.4, 0.9, 0.9), at=(3.0, 10.8, -2.75), rot=(0, 0, 8), bevel=0.35, color=HIDE, material="Fabric")
        p.ball((1.1, 0.75, 0.2), at=(5.9, 5.6, -2.75), detail=2, color="FFB0A0", parts=False)
        # Ears and horns.
        flap = p.decor("Swing", (6.0, 9.6, 1.0), (0, 0, 1), 2.8, 0.13)
        p.ball((2.6, 1.15, 0.6), at=(8.2, 9.2, 1.0), rot=(0, 0, -16), detail=2, color=PATCH, material="Fabric", decor=flap)
        p.ball((1.8, 0.7, 0.5), at=(8.2, 9.15, 0.65), rot=(0, 0, -16), detail=2, color=PINK, material="Fabric", decor=flap)
        p.tube([(3.4, 12.0, 1.0), (4.6, 13.6, 1.0), (4.4, 15.4, 0.8)], [0.95, 0.7, 0.3], color=HORN)
    p.ball((2.4, 0.5, 2.0), at=(-3.3, 11.9, -1.4), rot=(-38, 0, 14), detail=3, color=PATCH, material="Fabric", parts=False)
    # A daisy behind the ear and a tuft of hay.
    with p.group(at=(2.6, 12.9, -1.8), rot=(-50, 0, -10)):
        for _ in p.repeat_circle(7, radius=0.85):
            p.ball((0.52, 0.18, 0.6), detail=1, color="FFFFFF", parts=False)
        p.cylinder(
            0.6, 0.36, at=(0, 0.1, 0), segments=14, color=SUN, parts=[rod(1.25, 0.2, color="FFFFFF"), rod(0.6, 0.44, (0, 0.1, 0))]
        )
    p.blob(
        [lump((0, 12.8, 0), (1.7, 1.0, 1.4)), lump((-0.9, 13.5, -0.3), (0.9, 0.9, 0.8)), lump((0.6, 13.6, 0.2), (0.8, 0.9, 0.8))],
        bumpy=0.2,
        triangles=260,
        color="F0BE4E",
        material="Grass",
    )


@prop("cow_bell", file="clover")
def cow_bell(p):
    """A brass bell, 3 high, on a red strap; hangs from its origin."""
    p.lathe(
        [(0, -0.4), (0.8, -0.5), (1.0, -1.2), (1.5, -2.6), (1.35, -2.75), (0, -2.4)],
        segments=20,
        color=BRASS,
        look="metallic",
        parts=[rod(0.95, 1.1, (0, -0.95, 0)), rod(1.4, 1.1, (0, -2.1, 0))],
    )
    p.ball(0.4, at=(0, -2.9, 0), detail=2, color=INK)
    p.box((1.0, 0.5, 2.2), at=(0, -0.25, 0), bevel=0.12, color=RED)
