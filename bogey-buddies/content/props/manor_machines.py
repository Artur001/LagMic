"""Midnight Manor: what the ball plays with. Mirrors, the grandfather clock, gates with a timid ghost, turning pages,
the duster and the chandelier. Sizes that matter for play are written next to the solids."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BRASS, INK
from golfkit.shapes import block, gear, orb, rod, rounded, softened, star, triangle

from .manor_friends import ghost_face, sheet_ghost
from .manor_scenery import BERRY, BONE, CANDLE, FLAME, LILAC, MIDNIGHT, MINT, PAGE, PLUM, PUMPKIN, VELVET, book, candle

GOLD = {"look": "gloss", "color": "F0B94F"}


# Mirrors ----------------------------------------------------------------------------------------------------------


def _swirl(p, middle, radius, front, period=7.0, axis="z", arms=3):
    """A slow spiral of light in front of a glowing glass."""
    x, y, z = middle
    turn = p.decor("Spin", middle, (0, 0, 1) if axis == "z" else (0, 1, 0), period=period)
    for arm in range(arms):
        points = []
        for s in np.linspace(0.12, 1, 8):
            a = math.radians(arm * 360 / arms + 250 * s)
            u, v = radius * s * math.cos(a), radius * s * math.sin(a)
            points.append((x + u, y + v, z + front) if axis == "z" else (x + u, y + front, z + v))
        middles = [points[1], points[3], points[5], points[7]]
        p.tube(points, [0.07, 0.12, 0.17, 0.2, 0.2, 0.17, 0.12, 0.07], color="FFFFFF", look="neon", decor=turn,
               parts=[orb(0.3, middles[2])])  # fmt: skip


@prop("haunt_mirror", file="manor")
def mirror(p):
    """A tall mirror for a lane 8 wide, 9.6 high. The glass (tint) looks to the front, 4.4 wide, books fill the sides."""
    p.handmade = 0
    glass = [(-2.2, 0.02), (2.2, 0.02), (2.2, 4.6)] + [(2.2 * math.cos(a), 4.6 + 2.0 * math.sin(a)) for a in np.linspace(0.15, math.pi - 0.15, 11)] + [(-2.2, 4.6)]
    p.prism(glass, 0.3, at=(0, 0, 0.35), bevel=0.02, look="neon", tint=True, color=MINT,
            parts=[block((4.4, 4.7, 0.3), (0, 2.35, 0)), rod(2.18, 0.3, (0, 4.45, 0), (90, 0, 0))])  # fmt: skip
    _swirl(p, (0, 3.2, 0.35), 1.9, -0.3)
    p.box((5.2, 7.0, 0.35), at=(0, 3.5, 0.75), bevel=0.1, color=VELVET)
    for side in p.mirror("x"):
        p.box((0.85, 5.2, 0.95), foot=(2.62, 0, 0.35), bevel=0.2, **GOLD)
        p.box((1.15, 0.9, 1.4), foot=(2.7, 0, 0.35), bevel=0.2, **GOLD)
        p.ball(0.6, at=(2.68, 5.3, 0.3), detail=2, parts=False, **GOLD)
        # Carved curls run up to a moon at the top.
        p.tube([(2.62, 5.2, 0.3), (2.45, 6.1, 0.3), (1.75, 6.95, 0.3), (0.75, 7.35, 0.3), (0, 7.45, 0.3)], 0.42, look="gloss", color="F0B94F",
               parts=[block((0.75, 1.5, 0.75), (2.3, 5.95, 0.3), (0, 0, 28)), block((0.75, 2.4, 0.75), (1.05, 7.0, 0.3), (0, 0, 66))])  # fmt: skip
        p.torus(0.5, 0.17, at=(2.95, 6.4, 0.3), axis="z", segments=14, look="gloss", color="F0B94F", parts=False)
        p.ball(0.24, at=(2.62, 2.6, -0.2), color=BERRY, detail=2, parts=False)
        # Two books beside each post close the lane.
        with p.mesh_only():
            book(p, (1.35, 0.8, 1.5), (3.72, 0, 0.35), 4, BERRY, band=None)
            book(p, (1.25, 0.7, 1.35), (3.68, 0.8, 0.35), -7, "2F7F78", band=None)
        p.box((1.35, 0.8, 1.5), foot=(3.72, 0, 0.35), rot=(0, 4, 0), color=BERRY, mesh=False)
        p.box((1.25, 0.7, 1.35), foot=(3.68, 0.8, 0.35), rot=(0, -7, 0), color="2F7F78", mesh=False)
        p.solid("Box", "Wood", (1.2, 5.4, 1.2), (2.75, 2.7, 0.35))
        p.solid("Box", "Wood", (1.2, 1.6, 1.4), (3.75, 0.8, 0.35))
    p.cylinder(0.95, 0.7, at=(0, 7.9, 0.3), axis="z", bevel=0.14, segments=22, **GOLD)
    crescent = [(0.62 * math.cos(a), 0.62 * math.sin(a)) for a in np.radians(np.linspace(60, 300, 14))]
    crescent += [(0.2 + 0.5 * math.cos(a), 0.5 * math.sin(a)) for a in np.radians(np.linspace(285, 75, 10))]
    p.prism(crescent, 0.8, at=(0.05, 7.9, 0.24), bevel=0.05, look="neon", color="FFF3C4", parts=[orb((0.35, 0.55, 0.42), (-0.3, 0, 0))])
    p.solid("Box", "Wood", (4.6, 6.6, 0.5), (0, 3.3, 0.9))
    p.light((0, 3.4, -1.2), color="BFFFE2", range=12, brightness=0.8)


@prop("haunt_floor_mirror", file="manor")
def floor_mirror(p):
    """A mirror that lies on the floor, 11 x 11 studs, for balls that fall from above."""
    p.handmade = 0
    p.box((11, 0.2, 11), at=(0, 0.12, 0), bevel=0.04, color=VELVET)
    p.cylinder(4.7, 0.22, at=(0, 0.2, 0), look="neon", tint=True, color=MINT, segments=36, bevel=0.03)
    ring = [block((3.1, 0.6, 0.7), (4.9 * math.cos(a), 0, 4.9 * math.sin(a)), (0, -math.degrees(a) + 90, 0)) for a in np.linspace(0, 2 * math.pi, 10)[:-1]]
    p.torus(4.95, 0.42, at=(0, 0.25, 0), segments=40, look="gloss", color="F0B94F", parts=ring)
    _swirl(p, (0, 0.2, 0), 4.2, 0.25, period=5, axis="y")


def _plaque(name, draw):
    @prop(name, file="manor")
    def build(p):
        """A round picture above a mirror that shows where it leads."""
        p.handmade = 0
        p.cylinder(1.75, 0.45, at=(0, 1.6, 0), axis="z", bevel=0.14, segments=28, color=PAGE)
        p.torus(1.75, 0.28, at=(0, 1.6, 0), axis="z", segments=28, look="gloss", color="F0B94F", parts=False)
        p.cylinder(1.98, 0.36, at=(0, 1.6, 0.12), axis="z", look="gloss", color="F0B94F", mesh=False)
        draw(p)

    return build


def _flag_picture(p):
    p.box((0.2, 2.2, 0.3), at=(-0.45, 1.65, -0.25), color=INK, bevel=0.05)
    p.prism([(0, 0.6), (1.25, 0), (0, -0.6)], 0.3, at=(-0.3, 2.15, -0.25), color=PUMPKIN, bevel=0.05, parts=triangle([(0, 0.6), (1.25, 0), (0, -0.6)], 0.3))
    p.ball((0.75, 0.2, 0.2), at=(-0.1, 0.62, -0.2), color="4E9A6B", detail=2)


def _snail_picture(p):
    p.capsule(0.24, 2.0, at=(0, 1.0, -0.25), axis="x", color=LILAC)
    p.cylinder(0.72, 0.36, at=(0.15, 1.65, -0.25), axis="z", bevel=0.12, color=PUMPKIN, segments=18)
    p.tube([(0.15, 1.65, -0.5), (0.45, 1.75, -0.5), (0.2, 2.05, -0.5), (-0.2, 1.75, -0.5), (0.05, 1.3, -0.5)], 0.08, color=PAGE, parts=False)
    p.capsule(0.22, 1.1, at=(-0.85, 1.4, -0.25), color=LILAC)
    p.ball(0.13, at=(-0.95, 1.85, -0.48), color=INK, detail=2)


_plaque("haunt_sign_flag", _flag_picture)
_plaque("haunt_sign_snail", _snail_picture)


# Grandfather clock ------------------------------------------------------------------------------------------------


@prop("haunt_clock", file="manor")
def clock(p):
    """A grandfather clock over a lane 8 wide: 8.4 between its sides, 10.4 high inside, 25 studs tall. A dial with a
    sleepy moustache, hands that turn, cog wheels on both sides."""
    p.handmade = 0
    wood, light = "7B4A8F", "9A66AE"
    for side in p.mirror("x"):
        p.box((2.0, 11.4, 4.6), foot=(5.25, -0.6, 0), bevel=0.25, color=wood, solid="Wood")
        p.box((2.7, 1.8, 5.4), foot=(5.35, -0.6, 0), bevel=0.25, color=VELVET, solid="Wood")
        p.box((1.1, 7.0, 0.3), at=(5.3, 5.9, 2.35), bevel=0.12, color=light)
        p.box((1.1, 7.0, 0.3), at=(5.3, 5.9, -2.35), bevel=0.12, color=light, parts=False)
        turn = p.decor("Spin", (7.0, 6.6, 0), (1, 0, 0), period=9)
        with p.group(at=(6.75, 6.6, 0), rot=(0, 90, 0)):
            p.prism(gear(2.1, 9), 0.5, bevel=0.1, look="gloss", color=BRASS, decor=turn, parts=[block((0.8, 3.7, 0.5), rot=(0, 0, a)) for a in (0, 60, 120)])
        p.box((1.0, 3.2, 1.0), foot=(6.0, 20.2, 1.4), bevel=0.2, color=light)
        p.ball(0.8, at=(6.0, 23.8, 1.4), detail=3, **GOLD)
    p.box((13.4, 1.5, 5.8), at=(0, 11.4, 0), bevel=0.3, color=VELVET)
    p.box((12.4, 8.6, 4.8), at=(0, 16.2, 0), bevel=0.35, color=wood)
    p.box((13.6, 1.0, 5.8), at=(0, 20.6, 0), bevel=0.28, color=VELVET)
    peak = [(-6.2, 0), (6.2, 0), (4.6, 1.5), (2.4, 2.1), (1.2, 4.0), (0, 4.6), (-1.2, 4.0), (-2.4, 2.1), (-4.6, 1.5)]
    p.prism(peak, 3.6, at=(0, 21.0, 0), bevel=0.25, color=wood, parts=[block((11.4, 1.5, 3.6), (0, 0.75, 0)), block((4.4, 2.0, 3.5), (0, 1.8, 0)), block((2.2, 3.2, 3.5), (0, 2.9, 0))])
    p.prism(star(0.95), 0.6, at=(0, 23.2, 1.8), look="neon", color=FLAME)
    for z, face in ((2.45, 180),):
        with p.group(at=(0, 16.2, z), rot=(0, face, 0)):
            p.cylinder(4.0, 0.6, axis="z", bevel=0.18, segments=36, **GOLD)
            p.cylinder(3.5, 0.7, at=(0, 0, -0.05), axis="z", bevel=0.08, segments=36, color="FFF3D0", look="neon")
            for i in range(12):
                a = math.radians(30 * i)
                p.box((0.3, 0.75 if i % 3 == 0 else 0.42, 0.2), at=(2.95 * math.sin(a), 2.95 * math.cos(a), -0.42), rot=(0, 0, -30 * i), color=INK, bevel=0.05, **({} if i % 3 == 0 else {"parts": False}))
            for x in (-1.15, 1.15):
                p.ball((0.36, 0.5, 0.16), at=(x, 0.75, -0.44), color=INK, detail=3)
                p.ball((0.13, 0.17, 0.1), at=(x + 0.1, 0.95, -0.6), color="FFFFFF", detail=1, parts=False)
            for m in p.mirror("x"):
                p.tube([(0.05, -0.75, -0.5), (0.7, -1.05, -0.55), (1.5, -0.95, -0.5), (1.85, -0.5, -0.45)], [0.32, 0.36, 0.24, 0.1], color=wood, parts=[block((1.7, 0.5, 0.25), (0.85, -0.95, -0.45), (0, 0, 6))])
            for length, wide, period in ((2.5, 0.26, -24), (1.7, 0.36, -96)):
                hand = p.decor("Spin", (0, 0, 0), (0, 0, 1), period=period)
                p.box((wide, length, 0.16), at=(0, length / 2 - 0.2, -0.7), color=BERRY, bevel=0.05, decor=hand)
            p.ball(0.34, at=(0, 0, -0.75), detail=2, **GOLD)
    p.light((0, 9.0, 3.2), color="FFD08A", range=18, brightness=1)


@prop("haunt_pendulum", file="manor")
def pendulum(p):
    """The pendulum of the clock: a brass sun, 2.8 wide, on a rod whose axle is 10.2 above the floor."""
    p.handmade = 0
    p.cylinder(0.24, 8.6, foot=(0, 2.0, 0), segments=12, **GOLD)
    p.cylinder(1.38, 0.9, at=(0, 1.5, 0), axis="z", bevel=0.24, segments=28, **GOLD)
    p.cylinder(1.0, 1.1, at=(0, 1.5, 0), axis="z", bevel=0.1, segments=24, color="FFE9A8", look="neon")
    for z in p.mirror("z"):
        for x in (-0.36, 0.36):
            p.ball((0.12, 0.19, 0.08), at=(x, 1.68, -0.56), color=INK, detail=2)
        p.tube([(-0.4, 1.25, -0.57), (0, 1.05, -0.6), (0.4, 1.25, -0.57)], 0.08, color=INK, parts=[block((0.7, 0.14, 0.1), (0, 1.12, -0.56))])
    p.solid("Box", "Wood", (1.0, 1.92, 1.5), at=(0, 1.2, 0))
    for x in (-0.55, 0.55):
        p.solid("Cylinder", "Wood", (1.92, 1.5, 1.5), at=(x, 1.2, 0), rot=(0, 0, 90))


# Duster and chandelier: both hang in the same doorway -------------------------------------------------------------


@prop("haunt_doorway", file="manor")
def doorway(p):
    """A doorway with velvet curtains over a lane 8 wide; 8.3 between its posts, 10.5 high."""
    p.handmade = 0
    for side in p.mirror("x"):
        p.box((1.0, 11.6, 1.5), foot=(4.68, -0.4, 0), bevel=0.2, color="B7AED2", solid="Stone")
        p.box((1.45, 1.6, 2.0), foot=(4.75, -0.4, 0), bevel=0.2, color=LILAC)
        with p.group(material="Fabric"):
            p.prism([(0, 0), (1.05, 0), (1.3, 3.4), (0.55, 4.4), (1.2, 6.2), (2.3, 9.2), (-0.1, 9.2)], 0.7, at=(4.15, 1.6, 0.1), rot=(0, 180, 0), bevel=0.2, color=BERRY,
                    parts=[block((0.75, 5, 0.7), (0.4, 2.5, 0)), block((1.1, 4.4, 0.68), (0.75, 7.0, 0), (0, 0, -12))])  # fmt: skip
        p.ball((0.62, 0.34, 0.6), at=(3.75, 5.9, 0.1), color=FLAME, detail=2)
    p.box((11.4, 1.3, 1.9), at=(0, 11.6, 0), bevel=0.25, color="B7AED2")
    p.box((9.0, 1.1, 1.3), at=(0, 10.7, 0.1), bevel=0.3, color=BERRY, material="Fabric")
    for x in (-3, 0, 3):
        p.ball((0.4, 0.55, 0.4), at=(x, 9.95, 0.1), color=FLAME, detail=2, parts=False)
    candle(p, (-4.7, 12.2, 0), 1.2, 0.32)
    candle(p, (4.7, 12.2, 0), 1.0, 0.32)


@prop("haunt_duster", file="manor")
def duster(p):
    """A feather duster that hangs from an axle 10.2 above the floor. The feathers are 2.8 wide."""
    p.handmade = 0
    p.cylinder(0.26, 7.6, foot=(0, 2.9, 0), segments=12, color="D9902F", material="Wood")
    p.ball((0.52, 0.42, 0.52), at=(0, 3.0, 0), detail=3, **GOLD)
    for ring, (radius, y, size, count) in enumerate(((0.62, 1.25, (0.62, 1.15, 0.6), 7), (0.35, 1.95, (0.62, 0.95, 0.6), 5))):
        for i in range(count):
            a = math.radians(360 / count * i + 20 * ring)
            tone = ("F7A9C4", "FBD3E0", "EE82A8")[(i + ring) % 3]
            p.ball(size, at=(radius * math.cos(a), y, radius * math.sin(a)), rot=(16 * math.sin(a), 0, -16 * math.cos(a)), detail=2, color=tone,
                   **({} if ring or i % 2 == 0 else {"parts": False}))  # fmt: skip
    p.solid("Box", "Wood", (1.0, 1.92, 1.5), at=(0, 1.2, 0))
    for x in (-0.55, 0.55):
        p.solid("Cylinder", "Wood", (1.92, 1.5, 1.5), at=(x, 1.2, 0), rot=(0, 0, 90))


@prop("haunt_chandelier", file="manor")
def chandelier(p):
    """A brass chandelier whose lowest knob sweeps the floor; axle 10.2 above it."""
    p.handmade = 0
    p.cylinder(0.14, 6.2, foot=(0, 4.3, 0), segments=8, **GOLD)
    p.lathe([(0, 0.18), (0.95, 0.45), (1.38, 1.25), (0.95, 2.0), (0.4, 2.5), (0.3, 3.9), (0.55, 4.3), (0, 4.6)], smooth=True, segments=22, look="gloss", color="F0B94F",
            parts=[orb((1.38, 1.0, 1.2), (0, 1.25, 0)), rod(0.36, 2.4, (0, 3.2, 0)), orb(0.55, (0, 4.3, 0))])  # fmt: skip
    p.torus(1.75, 0.18, at=(0, 3.4, 0), segments=24, look="gloss", color="F0B94F", parts=[block((3.4, 0.26, 0.26)), block((0.26, 0.26, 3.4))])
    for i in range(6):
        a = math.radians(60 * i)
        candle(p, (1.75 * math.cos(a), 3.5, 1.75 * math.sin(a)), 0.7, 0.2) if i % 3 else None
        p.ball((0.16, 0.3, 0.16), at=(1.3 * math.cos(a), 2.75, 1.3 * math.sin(a)), detail=1, color=MINT, look="neon", parts=False)
    p.solid("Box", "Metal", (1.0, 1.9, 1.5), at=(0, 1.2, 0))
    for x in (-0.55, 0.55):
        p.solid("Cylinder", "Metal", (1.9, 1.5, 1.5), at=(x, 1.2, 0), rot=(0, 0, 90))


# Ghost gate -------------------------------------------------------------------------------------------------------


@prop("haunt_gate", file="manor")
def gate(p):
    """Two pumpkin-topped posts with a curtain rail, for a lane 8 wide."""
    p.handmade = 0
    for side in p.mirror("x"):
        p.box((1.1, 6.6, 1.5), foot=(4.72, -0.3, 0), bevel=0.2, color="B7AED2", solid="Stone")
        p.box((1.5, 0.6, 1.9), foot=(4.72, 6.2, 0), bevel=0.18, color=LILAC)
        p.box((1.5, 1.4, 1.9), foot=(4.72, -0.3, 0), bevel=0.18, color=LILAC)
        p.ball((0.75, 0.62, 0.75), at=(4.72, 7.35, 0), detail=3, color=PUMPKIN)
        p.box((0.22, 0.4, 0.22), at=(4.72, 8.0, 0), color="4F7D5C")
        for x in (-0.24, 0.24):
            p.ball((0.13, 0.16, 0.1), at=(4.72 + x, 7.45, 0.7), detail=1, color=FLAME, look="neon", parts=False)
    p.cylinder(0.26, 8.6, at=(0, 6.5, 0.45), axis="x", segments=12, **GOLD)


@prop("haunt_gate_ghost", file="manor")
def gate_ghost(p):
    """The bedsheet ghost who blocks the lane, 7.7 wide and 3.1 high, with his arms spread. He looks at the players."""
    p.handmade = 0

    def folds(q):
        q = q.copy()
        q[:, 2] += 0.16 * np.sin(q[:, 0] * 2.6) * np.clip((2.8 - q[:, 1]) / 2.4, 0, 1)
        return q

    cloth = [(-3.8, 0.3), (-3.8, 2.2), (-3.2, 2.75), (-1.7, 2.7), (-1.15, 3.5), (0, 3.85), (1.15, 3.5), (1.7, 2.7), (3.2, 2.75), (3.8, 2.2), (3.8, 0.3)]
    hem = [(3.8 - 7.6 * i / 16, 0.12 + 0.2 * (i % 2)) for i in range(17)]
    p.prism([*cloth, *hem], 0.75, bevel=0.24, color="F6F4FF", warp=folds, material="Fabric",
            parts=[block((7.6, 2.35, 0.7), (0, 1.35, 0)), rod(1.2, 0.72, (0, 2.6, 0), (90, 0, 0)), *(orb((0.6, 0.35, 0.38), (x, 0.32, 0)) for x in (-3.0, -1.5, 0, 1.5, 3.0))])  # fmt: skip
    with p.group(at=(0, 2.45, 0.42), rot=(0, 180, 0)):
        ghost_face(p, 0.95, "scared")
    for side in p.mirror("x"):
        p.ball((0.45, 0.4, 0.5), at=(3.35, 2.6, 0.25), detail=3, color="FFFFFF")
    p.box((0.95, 0.85, 0.12), at=(-2.2, 1.2, 0.42), rot=(0, 0, 8), bevel=0.05, color=BERRY, material="Fabric")
    p.solid("Box", "Wood", (7.8, 2.5, 0.7), at=(0, 1.75, 0))
    p.solid("Cylinder", "Wood", (7.8, 0.8, 0.8), at=(0, 0.5, 0))


# Turning pages ----------------------------------------------------------------------------------------------------


@prop("haunt_page_turn", file="manor")
def page_turn(p):
    """A page of the giant book, 6 wide and 8 long, from its hinge at the origin towards the front."""
    p.handmade = 0
    p.box((6.4, 0.42, 8), at=(0, -0.21, -4), bevel=0.06, color=PAGE, parts=[block((6.4, 0.42, 8))])
    p.solid("Box", "Wood", (6, 0.6, 8), at=(0, -0.3, -4))
    for i in range(6):
        p.box((4.6 if i % 3 != 2 else 2.8, 0.06, 0.28), at=(0 if i % 3 != 2 else 0.9, 0.02, -1.4 - i * 1.05), color="D9CDE8", bevel=0.02, parts=False)
    for side in p.mirror("x"):
        p.box((0.5, 0.95, 8), at=(2.95, 0.12, -4), bevel=0.16, color=BERRY, solid="Wood")
        p.ball(0.36, at=(2.95, 0.62, -7.6), detail=2, **GOLD)
    p.box((1.0, 0.1, 2.4), at=(1.6, -0.45, -8.4), bevel=0.04, color=PUMPKIN, parts=False)


@prop("haunt_page_rings", file="manor")
def page_rings(p):
    """Two candle posts beside the hinge of a turning page."""
    p.handmade = 0
    for side in p.mirror("x"):
        p.box((1.1, 3.4, 1.3), foot=(4.4, -1.6, 0), bevel=0.18, color=VELVET, solid="Wood")
        p.box((1.4, 0.35, 1.6), foot=(4.4, 1.8, 0), bevel=0.12, color=LILAC)
        candle(p, (4.4, 2.1, 0), 1.3, 0.4)
        turn = p.decor("Swing", (3.75, -0.1, 0), (1, 0, 0), period=6, amount=0.5)
        with p.group(at=(3.72, -0.1, 0), rot=(0, 90, 0), decor=turn):
            p.prism(gear(0.95, 10), 0.35, bevel=0.07, look="gloss", color=BRASS, parts=[rod(0.85, 0.35, rot=(90, 0, 0))])


# Other ways -------------------------------------------------------------------------------------------------------


@prop("haunt_wormhole", file="manor")
def wormhole(p):
    """A giant book that lies over a lane 3.6 wide: the worm has eaten a tunnel through it, 4.2 wide, 8 long."""
    p.handmade = 0
    for side in p.mirror("x"):
        p.box((2.2, 3.6, 7.4), foot=(3.35, 0.3, 0), bevel=0.08, color=PAGE)
        p.box((2.4, 0.7, 8), foot=(3.4, -0.4, 0), bevel=0.12, color=PLUM)
        for z in p.mirror("z"):
            bite = [(-0.1, 0), (0.55, 0), (0.55, 3.6), (0.1, 3.6), (-0.35, 2.6), (0.12, 2.1), (-0.3, 1.2), (0.1, 0.8)]
            p.prism(bite, 0.4, at=(2.3, 0.3, -3.62), bevel=0.08, color="E6D9BD", parts=False)
    p.box((9.4, 0.9, 8.2), foot=(0, 3.9, 0), bevel=0.2, color=PLUM)
    p.box((4.6, 0.35, 7.4), foot=(0, 3.6, 0), bevel=0.08, color="E6D9BD")
    p.prism(star(1.3), 0.4, at=(0, 4.85, 0), axis="y", bevel=0.08, look="neon", color=FLAME)
    for x in (-3.4, 3.4):
        p.box((0.7, 1.02, 8.3), foot=(x, 3.84, 0), bevel=0.1, **GOLD)


@prop("haunt_pit_wall", file="manor")
def pit_wall(p):
    """Wallpapered wall behind the drop of the staircase, 13 wide and 11.4 high, with the origin at its foot."""
    p.handmade = 0
    p.box((13, 11.4, 1.2), foot=(0, 0, 0), bevel=0.1, color=PLUM)
    for i in range(6):
        p.box((1.0, 10.2, 1.3), foot=(-5.4 + 2.16 * i, 1.0, 0), bevel=0.05, color=LILAC if i % 2 else "8D62C4")
    p.box((13.3, 1.1, 1.6), foot=(0, 0, 0), bevel=0.14, color=BONE)
    p.box((13.4, 0.7, 1.9), foot=(0, 11.2, 0), bevel=0.14, color=BONE)


@prop("haunt_stairs", file="manor")
def stairs(p):
    """A staircase that stops in the middle, 8 wide: seven steps, 10 high, the last ones crumbled into paper."""
    p.handmade = 0
    for i in range(6):
        wide = 8 - (0.5 if i == 5 else 0)
        p.box((wide, 1.5 * (i + 1), 2.0), foot=(0, 0, 5 - 2 * i), bevel=0.12, color=PLUM if i % 2 else VELVET)
        p.box((wide + 0.4, 0.35, 2.3), foot=(0, 1.5 * (i + 1) - 0.1, 5.05 - 2 * i), bevel=0.1, color=BONE)
        p.box((4, 0.2, 2.34), foot=(0, 1.5 * (i + 1) + 0.18, 5.05 - 2 * i), bevel=0.05, color=BERRY, material="Fabric")
    for side in p.mirror("x"):
        for i in (0, 2, 4):
            p.lathe([(0.32, 0), (0.18, 0.4), (0.3, 1.1), (0.16, 2.0), (0.26, 2.3)], at=(3.9, 1.5 * (i + 1) + 0.25, 5 - 2 * i), smooth=True, segments=10, color=BONE, parts=[rod(0.22, 2.3, (0, 1.15, 0))])
        p.box((0.6, 0.5, 11.5), at=(3.9, 7.1, 1), rot=(-36.9, 0, 0), bevel=0.16, color=BRASS)
        p.ball(0.62, at=(3.9, 4.6, 5.6), detail=3, **GOLD)
    p.prism(triangle_edge(), 0.5, at=(1.5, 9.4, -6.6), rot=(20, 10, 40), bevel=0.08, color=PAGE, parts=False)


def triangle_edge():
    return [(-1.1, -0.7), (1.0, -0.5), (0.6, 0.6), (-0.4, 0.9)]


@prop("haunt_carpet_rolls", file="manor")
def carpet_rolls(p):
    """The rolled-up ends and tassels of a rolling carpet, 6 wide and 8 long; they lie beside the belt."""
    p.handmade = 0
    for side in p.mirror("x"):
        p.box((0.8, 0.14, 8.4), at=(2.45, 0.05, 0), bevel=0.04, color=FLAME, material="Fabric")
        for z in p.mirror("z"):
            p.ball((0.22, 0.12, 0.45), at=(2.45, 0.1, 4.4), color=CANDLE, detail=2)


@prop("haunt_ticket_booth", file="manor")
def ticket_booth(p):
    """The little ghost has given up scaring and sells tickets: a booth 5 wide and 8 high."""
    p.box((4.6, 2.6, 2.6), foot=(0, 0, 0), bevel=0.15, color=BERRY)
    p.box((5.0, 0.4, 3.2), foot=(0, 2.6, 0), bevel=0.12, color=PAGE)
    for i in range(4):
        p.box((0.6, 2.3, 0.2), at=(-1.65 + 1.1 * i, 1.35, -1.32), bevel=0.05, color=PAGE)
    for side in p.mirror("x"):
        p.box((0.35, 3.6, 0.35), foot=(2.1, 2.9, 1.0), color=BONE)
    for i in range(6):
        p.box((0.9, 0.3, 3.8), at=(-2.25 + 0.9 * i, 6.7, -0.3), rot=(14, 0, 0), bevel=0.1, color=PUMPKIN if i % 2 else PAGE)
    with p.group(at=(0, 2.4, 0.4), scale=0.85):
        sheet_ghost(p, pose="tickets")
    p.box((0.8, 0.08, 1.2), at=(1.4, 3.05, -1.0), rot=(0, 20, 0), color=FLAME)
    p.box((0.8, 0.08, 1.2), at=(1.5, 3.15, -1.1), rot=(0, -10, 0), color=MINT, parts=False)


@prop("haunt_garden_gate", file="manor")
def garden_gate(p):
    """The open garden gate of the first page: pumpkins on two posts, a paper arch with a star; 11 wide inside."""
    for side in p.mirror("x"):
        p.box((1.5, 7.2, 1.5), foot=(6.4, 0, 0), bevel=0.2, color="B7AED2")
        p.box((2.0, 0.7, 2.0), foot=(6.4, 7.2, 0), bevel=0.18, color=LILAC)
        p.box((2.0, 1.4, 2.0), foot=(6.4, 0, 0), bevel=0.18, color=LILAC)
        p.ball((1.05, 0.85, 1.05), at=(6.4, 8.7, 0), detail=4, color=PUMPKIN)
        p.box((0.3, 0.6, 0.3), at=(6.4, 9.65, 0), color="4F7D5C")
        for x in (-0.36, 0.36):
            p.ball((0.18, 0.24, 0.12), at=(6.4 + x, 8.85, 0.98), detail=2, color=FLAME, look="neon")
        # The wings stand wide open, politely.
        with p.group(at=(5.9, 0, 1.0), rot=(0, 78, 0)):
            for y in (1.0, 3.6):
                p.box((4.4, 0.3, 0.3), at=(-2.3, y, 0), bevel=0.06, color="4A3F86")
            for i in range(4):
                p.box((0.3, 4.4 - 0.45 * abs(i - 1.5), 0.3), foot=(-0.5 - 1.2 * i, 0.4, 0), bevel=0.06, color="4A3F86")
    p.tube([(-6.2, 7.9, 0), (-4.0, 10.3, 0), (0, 11.4, 0), (4.0, 10.3, 0), (6.2, 7.9, 0)], 0.26, color="4A3F86",
           parts=[block((3.4, 0.45, 0.45), (-5.0, 9.2, 0), (0, 0, 46)), block((4.4, 0.45, 0.45), (-2.0, 10.9, 0), (0, 0, 14)), block((4.4, 0.45, 0.45), (2.0, 10.9, 0), (0, 0, -14)), block((3.4, 0.45, 0.45), (5.0, 9.2, 0), (0, 0, -46))])  # fmt: skip
    p.prism(star(1.1), 0.5, at=(0, 12.2, 0), look="neon", color=FLAME, parts=[orb((0.8, 0.8, 0.35))])


@prop("haunt_atlas", file="manor")
def atlas(p):
    """A giant atlas that leans open against its stand and shows a treasure map; 15 wide, 11 high."""
    p.handmade = 0
    with p.group(at=(0, 0.2, 0), rot=(-24, 0, 0)):
        for side in p.mirror("x"):
            with p.group(rot=(0, -6, 0)):
                p.box((7.8, 10.8, 0.5), foot=(3.8, 0, 0.75), bevel=0.14, color="2F7F78")
                p.box((7.1, 10.0, 0.7), foot=(3.6, 0.4, 0.2), bevel=0.14, color="A9DDF5")
                p.box((7.3, 10.2, 0.2), foot=(3.7, 0.3, 0.5), bevel=0.05, color=PAGE, parts=False)
        for x, y, u, v, tone in ((-4.4, 7.6, 1.7, 1.2, "8CC47A"), (-3.0, 3.6, 1.4, 1.7, "F0C86A"), (3.2, 7.8, 1.9, 1.1, "F2A266"), (4.6, 3.6, 1.2, 1.5, "8CC47A")):
            p.ball((u, v, 0.22), at=(x, y, -0.2 - 0.09 * abs(x) + 0.12), detail=3, color=tone, warp=lambda q: q * (1 + 0.16 * np.sin(4 * np.arctan2(q[:, 1], q[:, 0])))[:, None])
        for i, (x, y) in enumerate(((-2.2, 5.2), (-1.0, 6.1), (0.4, 6.0), (1.8, 5.2), (3.0, 4.6))):
            p.box((0.7, 0.24, 0.16), at=(x, y, -0.32), rot=(0, 0, (30, 10, -20, -30, -10)[i]), bevel=0.04, color=BERRY)
    p.box((13, 0.7, 1.6), foot=(0, -0.2, -0.5), bevel=0.16, color="8A5B36")


@prop("haunt_moon_carpet", file="manor")
def moon_carpet(p):
    """A thin strip of moonlight on the floor, 3.4 x 9: three crescents that wander towards the front."""
    p.handmade = 0
    p.box((3.4, 0.05, 9), at=(0, 0.02, 0), bevel=0.01, color="8FD9B8", material="Fabric")
    for x in (-1.75, 1.75):
        p.box((0.22, 0.06, 9), at=(x, 0.03, 0), bevel=0.01, color="E8FFF5", look="neon")
    for z in (2.7, 0, -2.7):
        bow = [(-1.15, 0.45), (0, -0.75), (1.15, 0.45), (0.95, 0.75), (0, -0.1), (-0.95, 0.75)]
        p.prism([(x, -v) for x, v in bow], 0.07, at=(0, 0.04, z), axis="y", bevel=0.01, look="neon", color="E8FFF5",
                parts=[block((1.6, 0.07, 0.42), (-0.55, 0, 0), (0, 44, 0)), block((1.6, 0.07, 0.42), (0.55, 0, 0), (0, -44, 0))])  # fmt: skip


def _wall(name, lit):
    @prop(name, file="manor")
    def build(p):
        """A piece of papered wall, 14 long and 10 high, for the side of a lane."""
        p.handmade = 0
        p.box((14, 9.6, 0.8), foot=(0, 0, 0), bevel=0.08, color=PLUM)
        for i in range(4):
            p.box((1.5, 7, 0.9), foot=(-5.25 + 3.5 * i, 2.4, 0), bevel=0.04, color="8D62C4", parts=False)
        p.box((14.2, 2.6, 1.3), foot=(0, 0, 0), bevel=0.14, color=BONE)
        p.box((14.4, 0.6, 1.6), foot=(0, 2.4, 0), bevel=0.12, color=LILAC)
        p.box((14.6, 0.8, 1.7), foot=(0, 9.5, 0), bevel=0.16, color=BONE)
        if lit:
            for x in (-3.6, 3.6):
                p.box((3.2, 4.8, 1.0), at=(x, 6.1, 0), bevel=0.1, color=PAGE)
                p.box((2.6, 4.2, 1.1), at=(x, 6.1, 0), bevel=0.04, look="neon", color="BFE8FF")
                p.box((0.2, 4.3, 1.2), at=(x, 6.1, 0), bevel=0.04, color=PAGE)
                p.box((2.7, 0.2, 1.2), at=(x, 6.3, 0), bevel=0.04, color=PAGE, parts=False)

    return build


_wall("haunt_wall_plain", False)
_wall("haunt_wall_window", True)


@prop("haunt_tray", file="manor")
def tray(p):
    """The silver tray under the last green, 11 studs in radius; its rim ends a little below the lane."""
    p.handmade = 0
    p.lathe([(8.5, -2.6), (10.4, -2.1), (11.6, -0.9), (11.8, -1.0), (10.6, -2.5), (8.5, -3.1), (0, -3.1), (0, -2.6)], segments=48, look="gloss", color="C9D2F0",
            parts=[rod(9.6, 0.6, (0, -2.7, 0)), rod(11.6, 0.6, (0, -1.9, 0))])  # fmt: skip


@prop("haunt_vine", file="manor")
def vine(p):
    """A pumpkin vine that crawls over the land, 7 long, with leaves and a tiny pumpkin."""
    p.tube([(-3.4, 0.25, 0.4), (-1.8, 0.7, -0.6), (0, 0.3, 0.3), (1.6, 0.8, -0.3), (3.2, 0.25, 0.5)], 0.2, color="4F7D5C", parts=[block((3.6, 0.35, 0.35), (-1.7, 0.4, 0), (0, 14, 0)), block((3.4, 0.35, 0.35), (1.6, 0.4, 0), (0, -10, 0))])
    for x, z, turn in ((-2.6, -0.8, 20), (-0.6, 1.0, -30), (1.0, -1.1, 60), (2.6, 1.0, 110)):
        p.sheet([(0, -0.9), (0.9, -0.3), (0.7, 0.7), (0, 0.4), (-0.7, 0.7), (-0.9, -0.3)], 0.14, at=(x, 0.7, z), rot=(-78, turn, 0), curl=30, color="7DB58A", parts=[block((1.4, 1.3, 0.16))])
    p.ball((0.7, 0.55, 0.7), at=(3.5, 0.55, 0.2), detail=3, color=PUMPKIN)
