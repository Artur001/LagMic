"""The clubhouse: the five worlds of the game as models on the railing, each a slice of land five studs across.

The same models float far away in the sky around the terrace, several times as big.
"""

import math

from golfkit.props import prop
from golfkit.shading import BERRY, CREAM, INK, LEAF, RED, SUN
from golfkit.shapes import block, lump, rod, star, triangle

from .club_kit import cone, GOLD, LAMP, WALNUT

TOP = 1.5


def slice_of_land(p, cover, line, soil="B98A5E", lane=None, thread=CREAM):
    """A round of cork with a thin line and a cover that hangs over its edge; a scrap of lane with a flag on it."""
    p.handmade = 0
    p.lathe(
        [(0.7, 0), (1.35, 0.15), (2.1, 0.75), (2.45, 1.1), (0, 1.1)],
        bevel=0,
        segments=20,
        color=soil,
        gradient=("7A5537", soil),
        material="Cardboard",
        parts=[rod(1.4, 0.6, (0, 0.3, 0)), rod(2.2, 0.55, (0, 0.8, 0))],
    )
    p.cylinder(2.55, 0.16, at=(0, 1.14, 0), segments=22, bevel=0, color=line, parts=False)
    p.lathe(
        [(2.62, 1.2), (2.66, 1.34), (2.5, TOP), (0, TOP)],
        bevel=0.05,
        segments=22,
        color=cover,
        parts=[rod(2.6, 0.36, (0, TOP - 0.18, 0))],
    )
    if lane:
        p.box((0.85, 0.12, 2.5), at=(1.15, TOP + 0.03, -0.75), rot=(0, 24, 0), bevel=0.04, color=lane)
        x, z = 0.72, -1.72
        p.cylinder(0.05, 1.0, foot=(x, TOP, z), segments=6, bevel=0, color=CREAM, parts=False)
        p.prism([(0, 0), (0, 0.42), (0.6, 0.21)], 0.08, at=(x, TOP + 0.56, z), bevel=0.02, color=BERRY, parts=False)


@prop("club_world_clover", file="club")
def club_world_clover(p):
    """Clover Hills: the mill, a sheep, a tree."""
    slice_of_land(p, "5FAE4C", CREAM, lane="9AD977")
    p.lathe(
        [(0.95, TOP), (0.9, TOP + 0.2), (0.6, TOP + 2.2), (0, TOP + 2.25)],
        at=(-0.6, 0, 0.7),
        bevel=0.05,
        segments=12,
        color=CREAM,
        parts=[rod(0.78, 2.2, (0, TOP + 1.1, 0))],
    )
    cone(
        p,
        0.92,
        1.0,
        foot=(-0.6, TOP + 2.15, 0.7),
        color=RED,
        parts=[rod(0.8, 0.4, (0, -0.3, 0)), rod(0.42, 0.45, (0, 0.12, 0))],
    )
    p.box((0.42, 0.7, 0.16), foot=(-0.6, TOP, -0.2), bevel=0.05, color=WALNUT, parts=False)
    turn = p.decor("Spin", (-0.6, TOP + 2.2, -0.15), (0, 0, 1), 7)
    with p.group(at=(-0.6, TOP + 2.2, -0.15), decor=turn):
        p.ball(0.2, detail=2, color=SUN, parts=False)
        for i in range(4):
            with p.group(rot=(0, 0, 90 * i + 20)):
                p.box(
                    (0.42, 1.55, 0.1),
                    at=(0.08, 1.0, 0),
                    bevel=0.03,
                    color="FFF6E4" if i % 2 else RED,
                    material="Fabric",
                )
    p.blob([lump((-1.3, TOP + 0.62, -1.3), (0.42, 0.36, 0.55))], triangles=120, color=CREAM)
    p.ball((0.2, 0.22, 0.26), at=(-1.3, TOP + 0.75, -1.9), detail=1, color=INK, parts=False)
    p.cylinder(0.13, 0.7, foot=(1.4, TOP, 1.2), segments=8, bevel=0, color=WALNUT, parts=False)
    p.ball((0.68, 0.72, 0.68), at=(1.4, TOP + 1.2, 1.2), detail=2, color="3F9148")


@prop("club_world_frost", file="club")
def club_world_frost(p):
    """Frosty Hollow: a village in a snow globe."""
    slice_of_land(p, "F4F8FF", "A9DDF5", soil="8C96BC")
    p.ball((2.2, 2.2, 2.2), at=(0, TOP + 1.35, 0), detail=3, look="glass", color="CFEFFF")
    p.torus(2.0, 0.2, at=(0, TOP + 0.35, 0), segments=22, color="E8465A", parts=[rod(2.15, 0.3)])
    p.box((1.15, 0.95, 0.95), foot=(-0.35, TOP + 0.3, 0.25), bevel=0.08, color="F0A08C")
    for side in (-1, 1):
        p.box(
            (1.0, 0.24, 1.25),
            at=(-0.35 + side * 0.36, TOP + 1.5, 0.25),
            rot=(0, 0, -side * 42),
            bevel=0.09,
            color="FFFFFF",
            material="Snow",
        )
    p.box((0.34, 0.36, 0.1), at=(-0.35, TOP + 0.85, -0.26), bevel=0.02, look="neon", color=LAMP)
    for y, r in ((0.55, 0.6), (1.0, 0.46), (1.4, 0.3)):
        cone(
            p,
            r,
            0.7,
            foot=(1.0, TOP + y - 0.2, 0.35),
            color="2F6B4F",
            parts=[rod(r * 0.7, 0.45, (0, -0.1, 0))] if y != 1.0 else False,
        )
    p.ball(0.36, at=(0.55, TOP + 0.62, -0.95), detail=2, color="FFFFFF")
    p.ball(0.25, at=(0.55, TOP + 1.15, -0.95), detail=2, color="FFFFFF")
    cone(p, 0.07, 0.3, at=(0.55, TOP + 1.15, -1.25), rot=(-90, 0, 0), color="FF8B3D", parts=False)


@prop("club_world_cove", file="club")
def club_world_cove(p):
    """Cannonball Cove: a ship on its way around the palm."""
    slice_of_land(p, "25AFA8", "FFF3D6", soil="C9995F")
    p.ball((1.35, 0.42, 1.0), at=(0.95, TOP, 1.0), detail=2, color="F2D49B", material="Sand")
    p.tube(
        [(1.1, TOP + 0.2, 1.1), (1.25, TOP + 1.2, 1.15), (1.65, TOP + 2.1, 1.1)],
        0.13,
        color=WALNUT,
        parts=[rod(0.13, 2.0, (1.35, TOP + 1.15, 1.1), (0, 0, -14))],
    )
    for i in range(5):
        a = math.radians(72 * i + 10)
        p.ball(
            (0.75, 0.1, 0.24),
            at=(1.65 + 0.55 * math.cos(a), TOP + 2.08, 1.1 + 0.55 * math.sin(a)),
            rot=(0, -math.degrees(a), -22),
            detail=1,
            color=LEAF,
            parts=i % 2 == 0,
        )
    with p.group(at=(-0.55, TOP, -0.55), rot=(0, 24, 0)):
        rock = p.decor("Swing", (0, 0, 0), (0, 0, 1), 3.4, 0.09)
        with p.group(decor=rock):
            hull = [(-1.25, 0.95), (1.4, 1.1), (1.05, 0.2), (0.7, 0.0), (-0.8, 0.0), (-1.15, 0.3)]
            p.prism(
                hull,
                0.95,
                axis="x",
                bevel=0.085,
                color="A56A3A",
                gradient=("6E4326", "C98A52"),
                material="Wood",
                parts=[block((2.3, 0.85, 0.95), (0.05, 0.5, 0))],
            )
            p.box((1.05, 0.14, 2.75), at=(0, 1.02, 0.05), bevel=0.05, color=GOLD, parts=False)
            p.cylinder(0.08, 2.4, foot=(0, 0.9, 0), segments=8, bevel=0, color=WALNUT)
            p.box(
                (1.5, 1.15, 0.12),
                at=(0, 2.35, -0.12),
                bend=(38, "x", "z"),
                bevel=0.03,
                color=CREAM,
                material="Fabric",
                parts=[block((1.4, 1.15, 0.12))],
            )
            p.prism(star(0.32), 0.1, at=(0, 2.35, -0.38), bevel=0.03, color="FF6B5A", parts=False)
            p.prism([(0, 0), (0, 0.4), (0.62, 0.2)], 0.08, at=(0, 3.0, 0), bevel=0.02, color="FF6B5A", parts=False)
    for x, z in ((-1.7, 0.9), (1.5, -1.2), (0.1, -1.9)):
        p.box((0.7, 0.1, 0.14), at=(x, TOP + 0.03, z), bend=(50, "x", "y"), bevel=0.03, color="CFF6EE", parts=False)


@prop("club_world_manor", file="club")
def club_world_manor(p):
    """Midnight Manor: the crooked house, a moon on a wire, a pumpkin."""
    slice_of_land(p, "4F7D5C", "3A2F6B", soil="D5CBB4", lane="7FB893")
    with p.group(at=(-0.6, TOP, 0.55), rot=(0, 0, 4)):
        p.box(
            (1.7, 1.7, 1.2),
            foot=(0, 0, 0),
            bevel=0.08,
            taper=1.12,
            color="5B3A8C",
            parts=[block((1.8, 1.7, 1.25), (0, 0, 0))],
        )
        p.prism(
            [(-1.2, 0), (1.2, 0), (0.1, 1.25)],
            1.5,
            at=(0, 1.68, 0),
            bevel=0.06,
            color="2B2350",
            parts=[*triangle([(-1.2, 0), (1.2, 0), (0.1, 1.25)], 1.5)],
        )
        p.box((0.75, 2.9, 0.8), foot=(0.85, 0, -0.25), bevel=0.07, color="6A4A9C")
        cone(
            p,
            0.72,
            1.35,
            foot=(0.85, 2.85, -0.25),
            color="2B2350",
            parts=[rod(0.55, 0.5, (0, -0.35, 0)), rod(0.28, 0.6, (0, 0.15, 0))],
        )
        for x, y, z in ((-0.45, 1.0, -0.66), (0.25, 1.0, -0.66), (0.85, 2.2, -0.68)):
            p.box((0.32, 0.46, 0.1), at=(x, y, z), bevel=0.03, look="neon", color="FFB347")
    p.tube([(1.6, TOP, 1.4), (1.9, TOP + 1.8, 1.4), (1.3, TOP + 3.0, 1.2)], 0.05, color=INK, parts=False)
    p.ball((0.5, 0.5, 0.2), at=(1.25, TOP + 3.2, 1.2), detail=2, look="neon", color="FFF0B8")
    p.ball((0.42, 0.34, 0.42), at=(-1.55, TOP + 0.3, -1.05), detail=2, color="FF8B3D")
    p.cylinder(0.07, 0.24, at=(-1.55, TOP + 0.7, -1.05), segments=6, color=LEAF, parts=False)


@prop("club_world_nebula", file="club")
def club_world_nebula(p):
    """Neon Nebula: a planet with a ring and a rocket that is about to leave."""
    slice_of_land(p, "8F86D6", "FF4FD8", soil="463C80", lane="22E3FF")
    p.torus(0.62, 0.14, at=(-1.35, TOP + 0.04, -0.95), segments=14, color="6E64BC", parts=False)
    with p.group(at=(0.95, TOP + 1.75, 1.0), rot=(18, 0, 24)):
        p.ball(0.85, detail=3, color="FF9A3D", gradient=("C95A6E", "FFC07A"))
        p.torus(1.32, 0.12, segments=24, look="neon", color="22E3FF", parts=[rod(1.35, 0.1)])
    p.cylinder(0.09, 1.2, foot=(0.95, TOP, 1.0), segments=8, bevel=0, color="C9D2F0", parts=False)
    lift = p.decor("Slide", (0, 0, 0), (0, 0.45, 0), 3.2)
    with p.group(at=(-0.85, TOP + 0.35, 0.35), decor=lift):
        p.lathe(
            [(0.34, 0), (0.55, 0.6), (0.5, 1.4), (0.22, 2.2), (0, 2.5)],
            bevel=0,
            smooth=True,
            segments=14,
            look="metallic",
            color="E6ECFF",
            material="SmoothPlastic",
            parts=[rod(0.5, 1.5, (0, 0.85, 0)), rod(0.28, 0.7, (0, 1.9, 0))],
        )
        cone(p, 0.3, 0.6, foot=(0, 1.98, 0), color="FF4FD8", parts=False)
        p.cylinder(0.24, 0.12, at=(0, 1.25, -0.5), axis="z", segments=14, look="neon", color="22E3FF")
        for i in p.repeat_circle(3, radius=0.55):
            p.prism(
                [(-0.02, 0.7), (0.5, -0.25), (-0.02, 0.05)],
                0.12,
                axis="x",
                at=(0, 0.25, 0),
                rot=(0, 0, 0),
                bevel=0.04,
                color="FF4FD8",
                parts=False,
            )
        cone(p, 0.26, 0.6, foot=(0, 0, 0), rot=(180, 0, 0), look="neon", color="FFB347")
    for x, y, z in ((-1.9, 2.4, 1.0), (1.9, 3.4, -0.4)):
        p.prism(star(0.26), 0.1, at=(x, TOP + y - 1, z), bevel=0.03, look="neon", color="B6FF4A", parts=False)


@prop("club_islet", file="club")
def club_islet(p):
    """A far island in the sky with a tree, a hole with its flag and a house. Seen from a hundred studs away; 5 across."""
    p.handmade = 0
    p.lathe(
        [(0, -1.9), (0.7, -1.5), (1.7, -0.5), (2.4, 0.2)],
        bevel=0,
        smooth=True,
        segments=14,
        look="dirt",
        color="D9A87E",
        material="Cardboard",
        parts=[rod(1.9, 0.9, (0, -0.3, 0))],
    )
    p.lathe(
        [(2.4, 0.16), (2.55, 0.35), (2.3, 0.6), (0, 0.66)],
        bevel=0,
        segments=14,
        look="turf",
        color="6DBB76",
        parts=[rod(2.5, 0.5, (0, 0.38, 0))],
    )
    p.cylinder(0.14, 1.0, foot=(-1.1, 0.5, 0.2), segments=6, bevel=0, color=WALNUT, parts=False)
    p.ball((0.85, 0.95, 0.85), at=(-1.1, 1.9, 0.2), detail=1, color="3F9148")
    p.box((1.0, 0.95, 0.9), foot=(0.7, 0.55, 0.5), bevel=0.04, color=CREAM)
    cone(
        p,
        0.95,
        0.9,
        foot=(0.7, 1.5, 0.5),
        color=BERRY,
        parts=[*triangle([(-0.75, -0.45), (0.75, -0.45), (0, 0.45)], 1.0)],
    )
    p.box((0.34, 0.4, 0.1), at=(0.7, 1.1, 0.02), bevel=0.02, look="neon", color=LAMP, parts=False)
    p.cylinder(0.06, 1.7, foot=(0.35, 0.55, -1.2), segments=5, bevel=0, color=CREAM, parts=False)
    p.prism([(0, 0), (0, 0.7), (1.0, 0.35)], 0.1, at=(0.35, 1.55, -1.2), bevel=0, color=GOLD, parts=False)
