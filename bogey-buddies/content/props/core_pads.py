"""Gadgets that push, bounce or throw the ball. golfkit/gadgets.py puts them on a hole together with their zones.

Whatever the ball rolls over is at most 0.03 above the floor, or the edge would make it hop. All of them point to the
front (-Z), and their coloured pieces take the accent colour of the world.
"""

import math

import numpy as np
import shapely

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, RED, SKY, SUN, TIN
from golfkit.shapes import block, chevron, orb, rod, rounded, star

PLATE = "3B4060"  # the dark blue tin that pads and machines are made of


@prop("boost_pad")
def boost_pad(p):
    """4 x 4. Three arrows run forwards one after the other."""
    p.handmade = 0
    p.prism(rounded(4, 4, 0.45), 0.2, at=(0, -0.07, 0), axis="y", bevel=0.05, color=PLATE, parts=[block((4, 4, 0.2))])
    p.solid("Box", "Boost", (4, 0.5, 4), at=(0, -0.22, 0))
    for x in p.mirror("x"):
        p.box((0.4, 0.3, 3.7), at=(1.72, 0.0, 0), bevel=0.09, color=CREAM)
        for z in (-1.45, 1.45):
            p.peg(0.13, at=(1.72, 0.1, z), height=0.1, color=BRASS, parts=False)
    for i in range(3):
        run = p.decor("Slide", (0, 0, 0), (0, 0.03, -0.3), 0.9, phase=1 - i / 3 if i else 0)
        p.prism(
            chevron(2.5, 1.2, 0.52), 0.1, at=(0, 0.02, 1.2 - 1.05 * i), axis="y", bevel=0.03, look="neon", tint=True, color="FFA62B", decor=run,
            parts=[block((1.42, 0.5, 0.1), (x * 0.56, 0.05, 0), (0, 0, -x * 29)) for x in (-1, 1)],
        )  # fmt: skip


SLAT = 0.6  # studs from one slat of a conveyor to the next


def _conveyor(length):
    """The bed of a belt. Its slats are a prop of their own, because their speed differs from hole to hole."""

    @prop("conveyor" if length == 4 else f"conveyor_{length}")
    def bed(p):
        p.handmade = 0
        p.prism(
            rounded(4, length, 0.3),
            0.2,
            at=(0, -0.13, 0),
            axis="y",
            bevel=0.05,
            color=INK,
            parts=[block((4, length, 0.2))],
        )
        p.solid("Box", "Conveyor", (4, 0.5, length), at=(0, -0.22, 0))
        for _ in p.mirror("x"):
            p.box((0.42, 0.34, length - 0.1), at=(1.8, 0.02, 0), bevel=0.1, color=CREAM)
            for i in range(round(length / 1.3)):
                p.peg(0.12, at=(1.8, 0.14, (i + 0.5) * 1.3 - length / 2), height=0.1, color=BRASS, parts=False)
        for _ in p.mirror("z"):
            p.box((3.3, 0.22, 0.62), at=(0, 0.0, length / 2 - 0.33), bevel=0.08, tint=True, color=SUN)

    @prop("conveyor_belt" if length == 4 else f"conveyor_{length}_belt")
    def belt(p):
        """Travels one slat forwards and starts again. Both ends are hidden under the covers of the bed."""
        p.handmade = 0
        first = length / 2 - 0.27
        for i in range(math.ceil((length - 0.8) / SLAT)):
            z = first - SLAT * i
            p.box((3.2, 0.1, SLAT - 0.09), at=(0, -0.01, z), bevel=0.03, color="6C7396")
            p.prism(
                chevron(1.5, 0.44, 0.2, soft=0.02), 0.03, at=(0, 0.045, z), axis="y", bevel=0.01, tint=True, color=SUN,
                parts=[block((0.8, 0.17, 0.03), (x * 0.35, 0, 0), (0, 0, -x * 18)) for x in (-1, 1)] if i % 2 == 0 else False,
            )  # fmt: skip


for _length in (4, 8):
    _conveyor(_length)


@prop("bumper")
def bumper(p):
    """A pinball button, radius 1.3 where the ball hits it, 1.7 high."""
    p.handmade = 0
    p.solid("Cylinder", "Bumper", (1.7, 2.6, 2.6), at=(0, 0.85, 0), rot=(0, 0, 90))
    p.lathe([(0, 0), (1.22, 0), (1.12, 0.34), (0, 0.34)], bevel=0.07, color=INK, parts=[rod(1.18, 0.34, (0, 0.17, 0))])
    rubber = [(1.02, 0.3), (1.2, 0.34), (1.3, 0.55), (1.3, 0.72), (1.2, 0.93), (1.02, 0.98)]
    p.lathe(
        [(0, 0.3), *rubber, (0, 0.98)], bevel=0.08, segments=28, color="FFFDF6", parts=[rod(1.3, 0.58, (0, 0.64, 0))]
    )
    p.lathe(
        [(0, 0.95), (1.1, 0.95), (1.17, 1.08), (1.08, 1.32), (0.82, 1.52), (0.45, 1.63), (0, 1.66)], bevel=0.08, segments=28, tint=True, color=RED,
        parts=[rod(1.17, 0.2, (0, 1.05, 0)), orb((1.16, 0.55, 1.16), (0, 1.11, 0))],
    )  # fmt: skip
    p.prism(
        star(0.62),
        0.24,
        at=(0, 1.62, 0),
        rot=(0, 9, 0),
        axis="y",
        bevel=0.07,
        color="FFF3D0",
        parts=[rod(0.42, 0.2, rot=(90, 0, 0))],
    )


@prop("bumper_wall")
def bumper_wall(p):
    """A padded bar, 4 long, 1.3 high, 0.9 deep."""
    p.handmade = 0
    p.solid("Box", "Bumper", (4, 1.3, 0.9), at=(0, 0.65, 0))
    p.box((3.7, 1.08, 0.9), at=(0, 0.68, 0), bevel=0.3, tint=True, color=RED)
    for _ in p.mirror("x"):
        p.box((0.46, 1.3, 0.84), at=(1.77, 0.65, 0), bevel=0.14, color=CREAM)
        p.peg(0.18, at=(1.77, 1.28, 0), height=0.16, color=BRASS, parts=False)
    for _ in p.mirror("z"):
        p.stitches(
            [(-1.4, 0.69, 0.45), (1.4, 0.69, 0.45)], up=(0, 0, 1), pitch=0.56, length=0.34, width=0.11, color="FFFDF6"
        )
    p.box((2.9, 0.08, 0.16), at=(0, 1.22, 0), color="FFF3D0", mesh=False)


@prop("trampoline")
def trampoline(p):
    """Radius 2.6, the mat 0.36 above the floor. A ball that only rolls bounces off the rim, one that falls is thrown up."""
    p.handmade = 0
    p.solid("Cylinder", "Wall", (0.3, 5.24, 5.24), at=(0, 0.15, 0), rot=(0, 0, 90))
    p.solid("Cylinder", "Trampoline", (0.36, 4.9, 4.9), at=(0, 0.18, 0), rot=(0, 0, 90))
    p.cylinder(2.05, 0.12, at=(0, 0.31, 0), color="44497A", bevel=0.05, segments=48)
    p.cylinder(1.46, 0.1, at=(0, 0.33, 0), bevel=0.02, segments=36, tint=True, color=SKY)
    p.cylinder(1.12, 0.12, at=(0, 0.33, 0), bevel=0.02, segments=32, color="44497A")
    p.prism(
        star(0.78), 0.08, at=(0, 0.36, 0), axis="y", bevel=0.02, color="FFF3D0", parts=[rod(0.55, 0.1, rot=(90, 0, 0))]
    )
    p.torus(
        2.38,
        0.23,
        at=(0, 0.25, 0),
        segments=36,
        tint=True,
        color=SKY,
        parts=[rod(2.62, 0.3, (0, -0.1, 0)), rod(2.24, 0.31, (0, -0.09, 0), color=INK)],
    )
    for i in p.repeat_circle(12, radius=2.08):
        p.box((0.13, 0.11, 0.34), at=(0, 0.31, 0), bevel=0.04, color=TIN, parts=False)
    for i in p.repeat_circle(6, radius=2.42, start=30):
        p.box((0.5, 0.2, 0.5), foot=(0, 0, 0), bevel=0.07, color=CREAM, parts=False)


@prop("launch_spring")
def launch_spring(p):
    """A springboard: the ball rolls up from the back (+Z) and is thrown off along the front. 3 wide, 3.4 long."""
    p.handmade = 0
    p.solid("Wedge", "Wood", (3, 0.92, 3.4), at=(0, 0.46, 0), rot=(0, 180, 0))
    slope = math.degrees(math.atan2(0.92, 3.4))
    p.box((2.5, 0.24, 3.3), at=(0, 0.06, -0.05), color=INK, parts=[block((2.5, 0.12, 3.3), (0, 0.02, 0))])
    with p.group(at=(0, 0.46, 0), rot=(slope, 0, 0)):
        p.box((3, 0.24, 3.52), at=(0, -0.12, 0), bevel=0.08, tint=True, color=SUN)
        p.prism(
            chevron(1.7, 1.0, 0.42), 0.1, at=(0, 0.02, -0.45), axis="y", bevel=0.03, color="FFFDF6",
            parts=[block((1.0, 0.4, 0.08), (x * 0.4, 0.06, 0), (0, 0, -x * 32)) for x in (-1, 1)],
        )  # fmt: skip
        for _ in p.mirror("x"):
            p.box((0.26, 0.2, 3.3), at=(1.32, 0.05, 0), bevel=0.07, color=CREAM)
    for y in (0.2, 0.38, 0.56):
        p.torus(
            0.72, 0.11, at=(0, y, -0.95), rot=(5, 0, 4), segments=20, look="metallic", color=TIN, parts=[rod(0.8, 0.12)]
        )


# Machines ---------------------------------------------------------------------------------------------------------


def wheel(p, radius, width, at, color=CREAM, hub=RED):
    """A chunky toy wheel that stands on its rim, its axle along X."""
    with p.group(at=at):
        p.cylinder(radius, width, axis="x", bevel=0.085, segments=32, color=color, material="Wood")
        p.cylinder(radius * 0.74, width + 0.12, axis="x", bevel=0.05, segments=24, color="8A5B36", material="Wood")
        p.cylinder(radius * 0.34, width + 0.34, axis="x", bevel=0.085, segments=16, color=hub)
        for _ in p.repeat_circle(6, radius=radius * 0.54, axis="x"):
            p.cylinder(
                radius * 0.13, 0.1, at=(width / 2 + 0.06, 0, 0), axis="x", bevel=0, segments=6, color=INK, parts=False
            )


def _cannon(name, angle):
    @prop(name)
    def cannon(p):
        """The ball rolls into the funnel at the back (+Z) and leaves through the barrel. The axle is at y = 2, z = -0.3."""
        p.handmade = 0.003
        lift = math.radians(angle)
        with p.group(at=(0, 2.0, -0.3), rot=(angle - 90, 0, 0)):
            # The barrel is drawn upright, its mouth on top.
            body = [(0, -1.75), (0.55, -1.7), (0.95, -1.25), (1.02, -0.6), (0.98, 0.4), (0.84, 1.75)]
            bore = [(1.06, 1.8), (1.08, 2.35), (0.98, 2.45), (0.7, 2.45), (0.64, 2.3), (0.62, 0.9), (0, 0.9)]
            p.lathe(
                [*body, *bore], bevel=0.04, segments=24, tint=True, color="4A5A8C",
                parts=[orb(1.0, (0, -0.75, 0)), rod(1.0, 1.7, (0, 0.05, 0)), rod(0.9, 1.0, (0, 1.35, 0)), rod(1.08, 0.62, (0, 2.12, 0))],
            )  # fmt: skip
            p.cylinder(0.66, 0.3, at=(0, 1.75, 0), color="1D1A26", bevel=0, parts=[rod(0.7, 0.1, (0, 0.66, 0))])
            for y, r in ((-0.62, 1.07), (0.66, 1.0)):
                p.cylinder(r, 0.26, at=(0, y, 0), bevel=0.07, segments=28, look="metallic", color=BRASS)
            p.ball(0.34, at=(0, -1.95, 0), color=BRASS, look="metallic", detail=3, parts=False)
            p.prism(star(0.44), 0.16, at=(0, 0.02, -1.0), bevel=0.05, color="FFF3D0", rot=(-3, 0, 0), parts=False)
        # Carriage and wheels.
        for _ in p.mirror("x"):
            cheek = [(-1.7, 0.35), (1.35, 0.35), (1.35, 0.95), (0.5, 2.25), (-0.5, 2.25), (-1.7, 1.2)]
            p.prism(
                cheek,
                0.36,
                at=(1.05, 0, -0.3),
                axis="x",
                bevel=0.09,
                color="9C6A3E",
                material="Wood",
                parts=[block((2.8, 0.9, 0.36), (-0.1, 0.8, 0)), block((1.2, 1.0, 0.36), (0, 1.7, 0))],
            )
            wheel(p, 1.3, 0.46, at=(1.62, 1.3, -0.3))
        p.box((1.9, 0.5, 0.5), at=(0, 0.62, -1.55), color="8A5B36", material="Wood")
        p.cylinder(0.2, 3.9, at=(0, 2.0, -0.3), axis="x", segments=14, color=BRASS, parts=False)
        _funnel(p)

        p.solid("Box", "Wood", (2.5, 2.4, 2.9), at=(0, 1.2, -0.35))
        p.solid("Box", "Wood", (3.74, 2.6, 2.2), at=(0, 1.3, -0.3))
        for x in (-1, 1):
            p.solid("Box", "Wood", (0.3, 1.7, 2.3), at=(x * 1.45, 0.85, 2.1), rot=(0, x * 22, 0))
        muzzle = 2.45
        # On top of the barrel, close to its closed end.
        fuse = (0, 2.0 - 1.15 * math.sin(lift) + math.cos(lift), -0.3 + 1.15 * math.cos(lift) + math.sin(lift))
        p.effect("cannon_fuse", at=fuse, scale=0.7)
        p.muzzle = (0, 2.0 + muzzle * math.sin(lift), -0.3 - muzzle * math.cos(lift))

    return cannon


def _funnel(p):
    """A brass horn whose lower lip lies on the floor, 3.9 wide."""

    def flatten(q):
        # The horn is drawn upright: y runs along it, z becomes the height.
        out = np.clip(q[:, 1] / 2.2, 0, 1)
        return np.column_stack([q[:, 0], q[:, 1], q[:, 2] * (1 - 0.42 * out**1.5) + 0.38 * (1 - out) ** 1.5 * -1])

    outer = [(0.72, 0), (0.78, 0.5), (0.98, 1.1), (1.4, 1.75), (1.95, 2.2)]
    inner = [(1.88, 2.32), (1.74, 2.26), (1.24, 1.75), (0.82, 1.15), (0.6, 0.5), (0, 0.45)]
    p.lathe(
        [(0, 0), *outer, *inner], at=(0, 1.13, 1.05), axis="z", bevel=0.03, segments=28, look="metallic", color=BRASS, warp=flatten,
        parts=[
            orb((1.95, 0.35, 1.1), (0, 2.15, 0.02)), orb((1.65, 0.3, 0.86), (0, 2.38, 0.04), color="1D1A26", material="SmoothPlastic"),
            rod(1.2, 0.7, (0, 1.45, 0.1)), rod(0.8, 1.2, (0, 0.6, 0)),
        ],
    )  # fmt: skip
    p.ball((1.2, 0.72, 0.2), at=(0, 1.0, 2.35), color="1D1A26", detail=3, parts=False)


for _name, _angle in (("cannon_low", 22), ("cannon", 38), ("cannon_high", 55)):
    _cannon(_name, _angle)


@prop("portal")
def portal(p):
    """A ring the ball rolls through, radius 2.2. It stands on the floor and has no lower part that could be in the way."""
    p.handmade = 0.004
    middle, radius, tube = 1.55, 1.92, 0.36
    start = math.asin(middle / radius) + 0.02
    turns = np.linspace(-start, math.pi + start, 40)
    arc = np.column_stack([radius * np.cos(turns), middle + radius * np.sin(turns), np.zeros(40)])
    p.tube(arc, tube, smooth=False, flat_ends=True, tint=True, color="8B5CF6")
    for i in range(7):
        turn = math.radians(-20 + 220 * i / 6)
        for _ in p.mirror("z"):
            p.ball(
                0.17,
                at=(radius * math.cos(turn), middle + radius * math.sin(turn), tube * 0.86),
                detail=2,
                color="FFF3D0",
                parts=False,
            )
    for x in p.mirror("x"):
        p.box(
            (0.98, 0.72, 1.15),
            foot=(1.42, 0, 0),
            bevel=0.14,
            color="8F88A8",
            material="Slate",
            solid="Stone",
            wobble=0.012,
        )
        p.solid("Box", "Stone", (0.7, 1.8, 0.7), at=(1.92, 1.6, 0))
    # A glowing veil inside, and a pale spiral that turns in front of it on both sides.
    veil = shapely.Point(0, middle).buffer(radius - 0.1, quad_segs=10).intersection(shapely.box(-3, 0.03, 3, 5))
    p.prism(
        veil,
        0.1,
        bevel=0.02,
        look="neon",
        tint=True,
        color="8B5CF6",
        parts=[rod(1.7, 0.1, (0, middle + 0.12, 0), (90, 0, 0))],
    )
    spin = p.decor("Spin", (0, middle, 0), (0, 0, 1), 3.2)
    arms = []
    for i in range(3):
        way = np.linspace(0, 1, 16)
        turn = 2 * math.pi * i / 3 + way * 3.4
        reach = 0.12 + 1.26 * way
        line = np.column_stack([reach * np.cos(turn), reach * np.sin(turn)])
        arms += [shapely.LineString(line[k : k + 2]).buffer(0.2 - 0.13 * way[k], quad_segs=2) for k in range(15)]
    swirl = shapely.simplify(shapely.unary_union(arms), 0.012)
    stands = [
        block((0.95, 0.3, 0.3), (0.62 * math.cos(t), 0.62 * math.sin(t), 0), (0, 0, math.degrees(t) + 38))
        for t in (0.4, 0.4 + 2 * math.pi / 3, 0.4 + 4 * math.pi / 3)
    ]
    p.prism(swirl, 0.3, at=(0, middle, 0), bevel=0.06, look="neon", color="FFF6E0", decor=spin, parts=stands)
    p.effect("portal", at=(0, middle, 0))
    p.sound("portal_hum", at=(0, middle, 0), range=26)


@prop("fan")
def fan(p):
    """Blows along the front. 3.6 high, on a heavy foot."""
    hub = 2.05
    p.box((2.7, 0.5, 1.9), foot=(0, 0, 0.35), bevel=0.16, color=CREAM, solid="Wood", material="Wood")
    p.box(
        (0.72, 1.1, 0.72),
        foot=(0, 0.3, 0.55),
        color=CREAM,
        taper=0.8,
        material="Wood",
        parts=[block((0.66, 1.1, 0.66))],
    )
    p.solid("Box", "Wood", (2.9, 3.0, 1.3), at=(0, 2.0, 0.2))
    p.box((1.0, 0.95, 1.15), at=(0, hub, 0.72), bevel=0.26, tint=True, color=SKY)
    p.key(0.95, at=(0, hub, 1.28), rot=(0, 180, 0), parts=False)
    p.lathe(
        [(1.36, -0.42), (1.6, -0.36), (1.66, 0.0), (1.6, 0.36), (1.36, 0.42), (1.42, 0), (1.36, -0.42)],
        at=(0, hub, 0),
        axis="z",
        bevel=0.06,
        segments=40,
        tint=True,
        color=SKY,
        parts=False,
    )
    p.torus(1.52, 0.17, at=(0, hub, 0), axis="z", mesh=False, tint=True, color=SKY)
    with p.group(at=(0, hub, -0.36)):
        for _ in p.repeat_circle(6, axis="z"):
            p.box((0.15, 1.32, 0.15), at=(0, 0.75, 0), bevel=0.05, color=CREAM, parts=False)
        p.cylinder(0.36, 0.22, axis="z", segments=20, color=BRASS, look="metallic")
    turn = p.decor("Spin", (0, hub, 0), (0, 0, -1), 0.7)
    blade = shapely.Polygon([(-0.12, 0.1), (0.2, 0.1), (0.62, 0.75), (0.5, 1.2), (0.05, 1.3), (-0.22, 0.8)]).buffer(
        0.08, quad_segs=3
    )
    with p.group(at=(0, hub, 0), decor=turn, color="FFFDF6"):
        p.cylinder(0.3, 0.42, axis="z", segments=16)
        for _ in p.repeat_circle(4, axis="z"):
            p.prism(
                blade, 0.14, rot=(0, 24, 0), bevel=0.05, parts=[block((0.6, 1.05, 0.14), (0.16, 0.72, 0), (0, 0, -8))]
            )
    p.effect("wind", at=(0, hub, -0.8))
    p.sound("fan", at=(0, hub, 0), range=40)


@prop("magnet")
def magnet(p):
    """A horseshoe magnet that pulls towards its two tips, which point to the front."""
    p.box((2.7, 0.55, 2.0), foot=(0, 0, 0.75), bevel=0.15, color=CREAM, material="Wood")
    p.box((1.5, 0.7, 1.1), foot=(0, 0.35, 0.95), bevel=0.15, color="8A5B36", material="Wood")
    p.solid("Box", "Wood", (3.4, 1.9, 2.9), at=(0, 0.95, 0.3))
    height, radius = 1.32, 1.15
    turns = np.linspace(0, math.pi, 15)
    bow = np.column_stack([radius * np.cos(turns), np.full(15, height), 0.45 + radius * np.sin(turns)])
    path = np.concatenate([[(radius, height, -0.62)], bow, [(-radius, height, -0.62)]])
    p.tube(path, 0.48, smooth=False, flat_ends=True, tint=True, color=RED)
    for _ in p.mirror("x"):
        p.cylinder(0.49, 0.62, at=(radius, height, -0.88), axis="z", bevel=0.1, look="metallic", color=TIN)
    # Little arcs that run into the tips.
    for i in range(3):
        run = p.decor("Flow", (0, 0, 0), (0, 0, 0.55), 1.1)
        bend = [(x, height, -1.62 - 0.55 * i - 0.32 * math.cos(x * 1.25)) for x in np.linspace(-0.85, 0.85, 7)]
        p.tube(bend, 0.075 - 0.012 * i, look="neon", color="BFE9FF", decor=run, parts=False)
    p.sound("magnet_hum", at=(0, height, 0), range=26)


@prop("target_mat")
def target_mat(p):
    """A round felt mat, radius 2.4, that shows where a cannon ball lands. The ball rolls over it unhindered."""
    p.handmade = 0
    for i, (r, style) in enumerate(
        ((2.4, {"tint": True, "color": SUN}), (1.75, {"color": "FFFDF6"}), (1.05, {"tint": True, "color": SUN}))
    ):
        p.cylinder(r, 0.1, at=(0, -0.035 + 0.008 * i, 0), bevel=0.02, segments=40, material="Fabric", **style)
    p.prism(
        star(0.55),
        0.1,
        at=(0, -0.005, 0),
        axis="y",
        bevel=0.02,
        color="FFFDF6",
        material="Fabric",
        parts=[rod(0.4, 0.1, rot=(90, 0, 0))],
    )


@prop("gravity_pad")
def gravity_pad(p):
    """A flat tin pad, radius 1.6, from which rings of light float up."""
    p.handmade = 0
    p.cylinder(1.6, 0.14, at=(0, -0.045, 0), bevel=0.02, segments=36, color=PLATE)
    p.cylinder(1.15, 0.14, at=(0, -0.035, 0), bevel=0.02, segments=32, look="neon", tint=True, color=SKY)
    p.cylinder(0.75, 0.14, at=(0, -0.03, 0), bevel=0.02, segments=24, color=PLATE)
    for i in range(3):
        rise = p.decor("Flow", (0, 0, 0), (0, 6.0, 0), 4.2, phase=i / 3)
        p.torus(1.35 - 0.12 * i, 0.09, at=(0, 0.2, 0), segments=28, look="neon", tint=True, color=SKY, decor=rise)
    p.effect("stardust", at=(0, 2.5, 0))
