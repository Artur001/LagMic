"""Clover Hills: things the ball plays with. Toadstools that throw it back, walls of hay, a tunnel through the hay stack,
a hollow log and the trampoline under the barn window."""

import math

import numpy as np
import shapely


from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, RED, SUN
from golfkit.shapes import block, orb, rod, star

STRAW = "F2C75C"


def _toadstool(p, radius, height, spots, power, color=RED):
    """A cushion on a fat stem. Its brim hangs so low that a ball always meets the brim and never the stem."""
    p.handmade = 0
    low, brim = 0.42, 0.42 + height * 0.3
    p.solid("Cylinder", "Bumper", (height, radius * 2, radius * 2), at=(0, height / 2, 0), rot=(0, 0, 90), power=power)
    p.lathe(
        [(0, 0), (radius * 0.72, 0), (radius * 0.6, height * 0.2), (radius * 0.52, height * 0.5), (0, height * 0.5)], smooth=True,
        color=CREAM, gradient=("DCC9A2", "FFF6E2"), segments=22, parts=[rod(radius * 0.66, height * 0.5, (0, height * 0.25, 0))],
    )  # fmt: skip
    dome = [(radius * math.cos(a), brim + (height - brim) * math.sin(a)) for a in np.linspace(0, math.pi / 2, 8)]
    p.lathe(
        [(radius * 0.5, low + 0.16), (radius * 0.86, low), (radius * 0.99, brim * 0.8), *dome[:-1], (0, height)], smooth=True, segments=22,
        tint=True, color=color,
        parts=[rod(radius, (brim - low) * 0.9, (0, (brim + low) / 2, 0)), orb((radius * 0.995, height - brim, radius * 0.995), (0, brim, 0))],
    )  # fmt: skip
    # The frill under the brim, and the spots: buttons sewn onto the felt.
    p.torus(radius * 0.86, 0.13, at=(0, low + 0.04, 0), axis="y", segments=18, color="FFF3D0", parts=False)
    for turn, lean, size in spots:
        a, b = math.radians(turn), math.radians(lean)
        out = np.array([math.sin(b) * math.cos(a), math.cos(b), math.sin(b) * math.sin(a)])
        at = out * [radius * 0.985, height - brim, radius * 0.985] + [0, brim, 0]
        normal = out / [radius, height - brim, radius]
        normal /= np.linalg.norm(normal)
        with p.group(
            at=tuple(at),
            rot=(math.degrees(math.asin(np.clip(normal[2], -1, 1))), 0, math.degrees(math.atan2(-normal[0], normal[1]))),
        ):
            p.cylinder(size, 0.22, bevel=0.07, segments=14, color="FFF8E6")


@prop("toadstool_big", file="clover")
def toadstool_big(p):
    """Radius 3, 3.5 high: the queen of the clearing."""
    _toadstool(p, 3.0, 3.5, [(20, 0, 0.62), (0, 48, 0.55), (75, 52, 0.42), (140, 46, 0.6), (210, 54, 0.44), (285, 47, 0.58)], 1.0)


@prop("toadstool_mid", file="clover")
def toadstool_mid(p):
    """Radius 2.1, 2.7 high."""
    _toadstool(p, 2.1, 2.7, [(10, 14, 0.42), (60, 54, 0.36), (170, 50, 0.44), (290, 52, 0.38)], 0.85, "F08A3C")


@prop("toadstool_small", file="clover")
def toadstool_small(p):
    """Radius 1.5, 2.1 high."""
    _toadstool(p, 1.5, 2.1, [(200, 12, 0.32), (80, 56, 0.28), (320, 52, 0.32)], 0.75, SUN)


def bale(p, size, at=(0, 0, 0), rot=(0, 0, 0), strings=2):
    """One bale of straw with two strings, `size` wide, high and deep, standing on `at`."""
    x, y, z = size
    with p.group(at=at, rot=rot):
        p.box(
            size,
            foot=(0, 0, 0),
            bevel=0.24,
            look="hay",
            grain="x",
            material="Grass",
            wobble=0.02,
            parts=[block(size, color=STRAW)],
        )
        for side in (-0.27, 0.27):
            p.box(
                (0.16, y + 0.1, z + 0.1),
                at=(side * x, y / 2, 0),
                bevel=0.05,
                color=RED,
                material="Fabric",
                parts=side < 0 or strings == 2,
            )


@prop("hay_wall", file="clover")
def hay_wall(p):
    """A row of three bales, 9.6 long, 2.2 high, 2 deep; the ball bounces off its front as off a rail."""
    p.solid("Box", "Wall", (9.6, 2.2, 2.0), at=(0, 1.1, 0))
    for i in range(3):
        bale(p, (3.16, 2.2 + (0.1, -0.08, 0.05)[i], 2.0), at=((i - 1) * 3.2, 0, 0))
    bale(p, (3.0, 1.5, 1.8), at=(-1.4, 2.1, 0.25), rot=(0, 5, 0))


@prop("hay_bale", file="clover")
def hay_bale(p):
    """One bale, 3.2 x 2 x 2."""
    p.solid("Box", "Wall", (3.2, 2.0, 2.0), at=(0, 1.0, 0))
    bale(p, (3.2, 2.0, 2.0))


@prop("hay_backstop", file="clover")
def hay_backstop(p):
    """A wall of bales 12.6 long and 6 high that catches balls which fly too far. Solid."""
    p.solid("Box", "Wall", (12.6, 6.0, 2.2), at=(0, 3.0, 0))
    for row, count in ((0, 4), (1, 3), (2, 2)):
        for i in range(count):
            wide = 3.12 if row < 2 else 3.6
            bale(
                p,
                (wide, 2.0, 2.1 - 0.1 * row),
                at=((i - (count - 1) / 2) * (wide + 0.06), row * 1.98, 0.02 * row),
                rot=(0, (-3, 2, 4, -2)[(i + row) % 4], 0),
                strings=1,
            )


@prop("hay_stack", file="clover")
def hay_stack(p):
    """The great hay stack, 14 wide and 11 high. A mouse has dug a tunnel through it (3.4 wide, 2.9 high, along Z)."""
    p.handmade = 0
    ring = shapely.Point(0, 0).buffer(5.4, quad_segs=8)
    hole = shapely.box(-1.75, -1, 1.75, 1.5).union(
        shapely.affinity.scale(shapely.Point(0, 1.5).buffer(1, quad_segs=6), 1.75, 1.45)
    )
    front = shapely.affinity.scale(ring, 1.0, 0.92).intersection(shapely.box(-9, -0.6, 9, 9)).difference(hole)
    p.prism(
        front, 7.6, look="hay", bevel=0.4, material="Grass",
        parts=[
            *(block((3.5, 3.4, 7.6), (x * 3.5, 1.2, 0), color=STRAW) for x in (-1, 1)), block((7.4, 1.9, 7.6), (0, 3.7, 0), color=STRAW),
        ],
    )  # fmt: skip
    for x in (-1, 1):
        p.solid("Box", "Wall", (2.8, 4.0, 7.6), at=(x * 3.1, 1.4, 0))
    # Shaggy layers above, each one smaller, like a cake.
    for y, radius, high in ((4.0, 5.9, 2.0), (5.8, 4.7, 1.9), (7.5, 3.3, 1.7), (9.0, 1.9, 1.5)):
        p.lathe(
            [(0, y), (radius * 0.86, y), (radius, y + high * 0.2), (radius * 0.8, y + high), (0, y + high)], bevel=0.25, segments=22, look="hay",
            material="Grass", warp=_shaggy, parts=[rod(radius * 0.93, high, (0, y + high / 2, 0), color=STRAW)],
        )  # fmt: skip
        p.torus(radius * 0.93, 0.16, at=(0, y + high * 0.42, 0), axis="y", segments=16, color="D99A3A", parts=False)
    p.solid("Cylinder", "Rough", (6, 9.6, 9.6), at=(0, 7.2, 0), rot=(0, 0, 90))
    p.cylinder(0.2, 2.6, at=(0, 11.2, 0), color="B27C48", material="Wood")
    p.sheet(
        [(0, 0), (2.4, 0.25), (1.7, 0.75), (2.4, 1.3), (0, 1.3)],
        0.14,
        at=(0.1, 11.1, 0),
        wave=(0.12, 1.2),
        color=RED,
        parts=[block((2.1, 1.2, 0.16), (1.1, 0.65, 0))],
    )
    # The mouse at home: ears and a button nose above the entrance.
    for z, turn in ((-3.85, 0), (3.85, 180)):
        with p.group(at=(0, 3.75, z), rot=(0, turn, 0)):
            for _ in p.mirror("x"):
                p.ball((0.62, 0.7, 0.24), at=(0.95, 0.75, 0), color="A9A3AE")
                p.ball((0.36, 0.42, 0.2), at=(0.95, 0.72, -0.12), color="F5B4B0")
                p.button(0.2, at=(0.42, 0.3, -0.2), rot=(-90, 0, 0), color=INK, parts=[orb(0.2)])
            p.ball((0.27, 0.22, 0.27), at=(0, 0.0, -0.3), color="F28C8C")


def _shaggy(q):
    """Lets the lower edge of a layer hang in tufts."""
    turn = np.arctan2(q[:, 2], q[:, 0])
    out = np.hypot(q[:, 0], q[:, 2])[:, None]
    ripple = (np.sin(turn * 9) * 0.03 + np.sin(turn * 5 + 1.3) * 0.03)[:, None]
    return q * (1 + ripple * [1, 0, 1]) + np.minimum(out, 1) * [0, 1, 0] * ripple * 4


@prop("log_tunnel", file="clover")
def log_tunnel(p):
    """Half a hollow log over a narrow lane: 3.6 wide inside, 2.7 high, 9 long along Z. Open at both ends."""
    p.handmade = 0
    outer = shapely.affinity.scale(shapely.Point(0, 0).buffer(1, quad_segs=10), 2.7, 3.3).intersection(
        shapely.box(-4, -0.8, 4, 4)
    )
    inner = shapely.affinity.scale(shapely.Point(0, 0).buffer(1, quad_segs=10), 1.95, 2.7).union(shapely.box(-1.9, -1, 1.9, 0.3))
    slabs = []
    for i in range(7):
        a = math.pi * (i + 0.5) / 7
        slabs.append(
            block((1.3, 0.62, 9.0), (2.32 * math.cos(a), 2.95 * math.sin(a), 0), (0, 0, math.degrees(a) + 90), color="8A5C35")
        )
    p.prism(outer.difference(inner), 9.0, look="bark", grain="z", bevel=0.18, material="Wood", parts=slabs)
    for x in (-1, 1):
        p.solid("Box", "Wood", (0.7, 2.4, 9.0), at=(x * 2.3, 0.6, 0))
    p.solid("Box", "Wood", (4.4, 0.6, 9.0), at=(0, 3.0, 0))
    for z in (-1, 1):
        ring = outer.buffer(-0.12).difference(inner.buffer(0.1))
        p.prism(ring, 0.2, at=(0, 0, z * 4.46), bevel=0.04, color="E3BC86", parts=False)
    for x, z, size in ((-1.9, 1.5, 0.62), (-2.3, 0.4, 0.46), (1.6, -2.4, 0.55)):
        y = 3.3 * math.sqrt(max(0.05, 1 - (x / 2.7) ** 2))
        p.cylinder(0.16, 0.6, foot=(x, y - 0.1, z), color=CREAM, parts=False)
        p.lathe(
            [(0, 0), (size, 0), (size * 0.8, size * 0.45), (0, size * 0.75)],
            smooth=True,
            at=(x, y + 0.4, z),
            segments=14,
            color=RED,
            parts=[orb((size, size * 0.6, size), (0, 0.05, 0))],
        )
    p.sheet([(-0.9, 0), (0.9, 0), (0.5, 1.4), (-0.5, 1.4)], 0.2, at=(0.4, 3.3, 3), rot=(80, 0, 0), color="6DBE4F", parts=False)


@prop("big_trampoline", file="clover")
def big_trampoline(p):
    """Radius 4, nearly level with the floor (0.3), with a rim that stops rolling balls. Falling balls fly high."""
    p.handmade = 0
    p.solid("Cylinder", "Wall", (0.6, 8.0, 8.0), at=(0, 0.0, 0), rot=(0, 0, 90))
    p.solid("Cylinder", "Trampoline", (0.72, 7.6, 7.6), at=(0, 0.0, 0), rot=(0, 0, 90))
    p.cylinder(3.3, 0.2, at=(0, 0.22, 0), color="44497A", bevel=0.05, segments=40)
    for radius, color in ((2.5, SUN), (1.9, "44497A")):
        p.cylinder(radius, 0.12, at=(0, 0.27 + (2.5 - radius) * 0.03, 0), bevel=0.02, segments=36, color=color)
    p.prism(star(1.25), 0.08, at=(0, 0.35, 0), axis="y", bevel=0.02, color="FFF3D0", parts=[rod(0.85, 0.08, rot=(90, 0, 0))])
    p.torus(
        3.62,
        0.36,
        at=(0, 0.14, 0),
        axis="y",
        segments=28,
        tint=True,
        color=RED,
        parts=[rod(3.98, 0.42, (0, 0.02, 0)), rod(3.36, 0.43, (0, 0.03, 0), color=INK)],
    )
    for i in p.repeat_circle(12, radius=3.62):
        p.box((0.62, 0.3, 0.86), at=(0, 0.33, 0), bevel=0.1, color=CREAM if i % 2 else BRASS, parts=False)


@prop("hay_elevator", file="clover")
def hay_elevator(p):
    """The bed of the hay elevator, 5 wide and 8 long, with arrows that climb towards the front. The planks that travel are
    `hay_elevator_slats`; the lane below it belongs to the hole."""
    p.handmade = 0
    p.box((4.0, 0.16, 7.98), at=(0, -0.05, 0), bevel=0.04, color="5B4636", material="Fabric")
    for _ in p.mirror("x"):
        p.box((0.5, 0.42, 7.96), at=(2.22, 0.02, 0), bevel=0.12, color=RED, material="Wood")
        for z in (-2, 2):
            p.peg(0.13, at=(2.22, 0.22, z), height=0.1, color=BRASS, parts=False)


@prop("hay_elevator_slats", file="clover")
def hay_elevator_slats(p):
    """Five planks with a yellow tip in the middle, 1.6 studs apart."""
    p.handmade = 0
    for i in range(5):
        z = 3.2 - 1.6 * i
        p.box((3.8, 0.14, 0.42), at=(0, 0.04, z), bevel=0.05, color="D9A766", material="Wood")
        shape = [(-0.9, -0.3), (0, 0.35), (0.9, -0.3), (0.9, 0.05), (0, 0.7), (-0.9, 0.05)]
        p.prism(
            shape,
            0.05,
            at=(0, 0.1, z - 0.5),
            axis="y",
            bevel=0.01,
            color=SUN,
            parts=[block((1.05, 0.4, 0.05), (x * 0.42, 0.2, 0), (0, 0, -x * 35)) for x in (-1, 1)] if i == 2 else False,
        )
