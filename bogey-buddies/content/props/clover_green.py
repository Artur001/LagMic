"""Clover Hills: everything that grows, sewn from felt, buttons and pipe cleaners."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BERRY, CREAM, LEAF, RED, SKY, SUN
from golfkit.shapes import block, lump, orb, rod

TRUNK, DEEP, FRESH = "9A6B42", "4E9A3B", "86CF57"


def _trunk(p, height, radius):
    p.lathe(
        [(radius * 1.7, 0), (radius * 1.15, height * 0.12), (radius, height * 0.5), (radius * 1.1, height), (0, height)], smooth=True,
        look="bark", color="FFFFFF", segments=12, parts=[rod(radius * 1.12, height, (0, height / 2, 0), color=TRUNK)],
    )  # fmt: skip


def _crown(p, lumps, color, triangles, dark=None):
    p.blob(lumps, melt=0.35, bumpy=0.1, triangles=triangles, color=color, gradient=(dark or DEEP, color), material="Fabric")


def _seam(p, at, radii, tilt):
    """A stitched seam round a felt ball, as on a cushion."""
    ring = []
    for a in np.linspace(0, 2 * math.pi, 15)[:-1]:
        x, y, z = math.cos(a), math.sin(a) * math.sin(tilt), math.sin(a) * math.cos(tilt)
        ring.append((at[0] + x * radii[0] * 1.02, at[1] + y * radii[1] * 1.02, at[2] + z * radii[2] * 1.02))
    p.tube(ring, 0.09, closed=True, color="C9E8A8", parts=False)


@prop("tree_a", file="clover")
def tree_a(p):
    """A round felt tree like a pin cushion, 11 high, with a button on it."""
    _trunk(p, 4.6, 0.62)
    p.ball((3.7, 3.5, 3.7), at=(0, 7.3, 0), detail=3, color=LEAF, gradient=(DEEP, FRESH), material="Fabric")
    _seam(p, (0, 7.3, 0), (3.7, 3.5, 3.7), 1.2)
    p.cylinder(0.62, 0.18, segments=10, bevel=0.05, at=(1.2, 8.2, -3.35), rot=(-74, -20, 0), color=SUN, parts=[rod(0.62, 0.2)])
    p.cylinder(0.5, 0.18, segments=10, bevel=0.05, at=(0, 10.75, 0), color=RED, parts=[rod(0.5, 0.25)])


@prop("tree_b", file="clover")
def tree_b(p):
    """A wide tree of four felt balls, 12 high."""
    _trunk(p, 5.2, 0.75)
    p.tube([(0, 4, 0), (1.5, 5.4, 0.3), (2.4, 6.6, 0.4)], [0.42, 0.36, 0.28], look="bark", color="FFFFFF", parts=False)
    _crown(
        p, [lump((0, 8.7, 0), (3.0, 2.9, 2.9)), lump((-2.6, 7.2, 0.3), (2.2, 2.0, 2.1)), lump((2.7, 7.4, -0.3), (2.3, 2.1, 2.2)), lump((0.3, 7.0, -1.8), (2.1, 1.9, 1.9))],
        "7CC653", 1000,
    )  # fmt: skip


@prop("tree_c", file="clover")
def tree_c(p):
    """A slim tree of three balls on top of each other, 14 high."""
    _trunk(p, 3.2, 0.55)
    for y, r, color in ((5.0, 2.7, "5DAA45"), (8.4, 2.1, LEAF), (11.1, 1.5, FRESH)):
        p.ball((r, r * 0.86, r), at=(0, y, 0), detail=3, color=color, gradient=(DEEP, color), material="Fabric")
        p.torus(r * 0.62, 0.12, at=(0, y + r * 0.7, 0), axis="y", segments=10, color="C9E8A8", parts=False)
    p.ball(0.42, at=(0, 12.6, 0), color=SUN)


@prop("apple_tree", file="clover")
def apple_tree(p):
    """An apple tree, 11 high; one apple has fallen down."""
    _trunk(p, 4.6, 0.8)
    _crown(
        p, [lump((0, 8.1, 0), (3.2, 2.6, 3.0)), lump((-2.7, 6.9, 0.2), (2.0, 1.8, 2.0)), lump((2.6, 6.8, 0), (2.1, 1.8, 2.0)), lump((0, 6.9, -2.0), (1.9, 1.7, 1.6))],
        "6BBB4B", 1000,
    )  # fmt: skip
    for x, y, z in (
        (-2.9, 6.6, -1.8),
        (-0.8, 8.2, -2.75),
        (1.0, 6.4, -3.45),
        (2.9, 7.4, -1.85),
        (0.5, 9.7, -2.0),
        (-1.8, 9.2, 1.8),
        (3.6, 6.2, 1.4),
        (2.6, 0.48, -2.2),
    ):
        p.ball(0.5, at=(x, y, z), detail=2, color=RED, look="gloss")
        p.box((0.12, 0.34, 0.12), at=(x, y + 0.55, z), color=TRUNK, parts=False)


@prop("bush_a", file="clover")
def bush_a(p):
    """A low felt bush, 5 wide."""
    _crown(
        p,
        [lump((0, 1.2, 0), (1.7, 1.5, 1.4)), lump((-1.5, 0.8, 0.1), (1.1, 1.0, 1.1)), lump((1.5, 0.9, -0.1), (1.2, 1.1, 1.1))],
        "6DBE4F",
        520,
    )
    # Sewn together from two halves, with a patch where it wore thin.
    halves = (((0, 1.2), (1.7, 1.5)), ((-1.5, 0.8), (1.1, 1.0)), ((1.5, 0.9), (1.2, 1.1)))
    seam = []
    for x in np.linspace(-2.4, 2.5, 12):
        tops = [y + tall * math.sqrt(1 - ((x - at) / wide) ** 2) for (at, y), (wide, tall) in halves if abs(x - at) < wide]
        seam.append((x, max(tops) + 0.16, 0))
    p.stitches(seam, pitch=0.72, length=0.44, width=0.16, color="D8F0B8", parts=False)
    p.box((1.25, 0.16, 1.1), at=(1.35, 1.5, -1.12), rot=(-52, -14, 10), bevel=0.05, color="A5CF52", material="Fabric", parts=False)
    for x, y, z, c, tilt in ((-1.55, 1.25, -0.98, CREAM, -62), (0.1, 1.62, -1.36, SUN, -58), (1.35, 1.56, -1.2, RED, -52)):
        p.cylinder(0.36, 0.2, segments=12, bevel=0.06, at=(x, y, z), rot=(tilt, 0, 0), color=c, parts=[rod(0.34, 0.24)])


@prop("bush_b", file="clover")
def bush_b(p):
    """A round bush with berries, 3.6 wide."""
    p.ball((1.8, 1.55, 1.8), at=(0, 1.35, 0), detail=3, color="58A844", gradient=("3E8236", "74C259"), material="Fabric")
    for i in range(7):
        a = i * 2.4
        p.ball(
            0.24,
            at=(1.6 * math.cos(a), 1.5 + 0.6 * math.sin(i * 1.7), 1.6 * math.sin(a)),
            detail=2,
            color=BERRY,
            parts=i % 2 == 0,
        )
    for turn in (0, 90):
        arc = [(1.86 * math.cos(a), 1.35 + 1.6 * math.sin(a), 0) for a in np.linspace(0.15, math.pi - 0.15, 7)]
        with p.group(rot=(0, turn + 20, 0)):
            p.stitches(arc, pitch=0.86, length=0.5, width=0.14, color="C9E8A8", parts=False)


@prop("bush_c", file="clover")
def bush_c(p):
    """A long hedge, 7 wide, trimmed like a cushion."""
    p.box(
        (6.8, 2.3, 2.2), foot=(0, 0, 0), bevel=0.6, color="5FAF47", gradient=("3E8236", "7CC653"), material="Fabric", wobble=0.03
    )
    for x in (-2.3, 0, 2.3):
        p.cylinder(0.3, 0.18, segments=10, bevel=0.05, at=(x, 1.3, -1.08), rot=(-90, 0, 0), color=CREAM, parts=[rod(0.3, 0.15)])
    p.stitches([(-3, 2.32, 0), (3, 2.32, 0)], parts=False)


def _flower(p, x, z, height, color, lean=0.0, petals=6):
    middle = SUN if color != SUN else RED
    top = (x + lean, height, z)
    p.tube([(x, 0, z), top], 0.13, color="4E9A3B", parts=[block((0.2, height, 0.2), (x + lean / 2, height / 2, z))])
    with p.group(at=top, rot=(-38, 0, 0)):
        for _ in p.repeat_circle(petals, radius=0.5):
            p.ball((0.38, 0.14, 0.44), detail=1, color=color, parts=False)
        p.cylinder(
            0.36,
            0.22,
            at=(0, 0.1, 0),
            segments=10,
            bevel=0.05,
            color=middle,
            parts=[rod(0.8, 0.14, color=color), rod(0.36, 0.3, (0, 0.08, 0))][: 2 if height > 1.9 else 1],
        )


@prop("flowers_a", file="clover")
def flowers_a(p):
    """Three daisies from buttons and pipe cleaners, 2.4 high."""
    _flower(p, 0, 0, 2.3, "FFFDF6", 0.15)
    _flower(p, 0.95, 0.4, 1.6, "FFFDF6", 0.25)
    _flower(p, -0.85, 0.35, 1.7, "FFFDF6", -0.2)


@prop("flowers_b", file="clover")
def flowers_b(p):
    """Two blue flowers and a pink one."""
    _flower(p, 0, 0, 2.0, SKY, -0.1, 5)
    _flower(p, 0.9, 0.3, 1.4, "F59BB4", 0.2, 5)
    _flower(p, -0.8, 0.5, 1.5, SKY, -0.25, 5)


@prop("tulips", file="clover")
def tulips(p):
    """Four clay tulips, 2.2 high."""
    for x, z, h, color in ((-1.0, 0.2, 1.7, RED), (-0.2, -0.3, 2.2, SUN), (0.6, 0.3, 1.6, "F59BB4"), (1.3, -0.1, 1.95, RED)):
        p.cylinder(0.12, h, foot=(x, 0, z), segments=6, color="4E9A3B")
        p.lathe(
            [(0, 0), (0.34, 0.12), (0.42, 0.45), (0.3, 0.85), (0.16, 0.62), (0, 0.6)],
            at=(x, h - 0.05, z),
            segments=10,
            color=color,
            bevel=0.03,
            parts=[orb((0.4, 0.48, 0.4), (0, 0.38, 0))],
        )
    p.sheet([(-0.25, 0), (0.25, 0), (0, 1.3)], 0.12, at=(-0.6, 0, -0.3), rot=(0, 20, 18), color="5DAA45", parts=False)
    p.sheet([(-0.25, 0), (0.25, 0), (0, 1.2)], 0.12, at=(1.0, 0, -0.2), rot=(0, -20, -18), color="5DAA45", parts=False)


@prop("pumpkin", file="clover")
def pumpkin(p):
    """A sewn pumpkin, 2.6 wide."""
    for i in p.repeat_circle(7, radius=0.62):
        p.ball((0.62, 0.86, 0.72), at=(0, 0.86, 0), detail=2, color="F0892F", gradient=("C9601F", "FFA347"), parts=False)
    p.ball((1.3, 0.85, 1.3), at=(0, 0.86, 0), color="F0892F", mesh=False, material="Fabric")
    p.tube(
        [(0, 1.5, 0), (0.05, 1.95, 0), (0.35, 2.2, 0.1)],
        [0.22, 0.17, 0.14],
        color="4E9A3B",
        parts=[rod(0.2, 0.6, (0.05, 1.85, 0))],
    )


@prop("reeds", file="clover")
def reeds(p):
    """Cat's tails for the waterside, 4 high."""
    for x, z, h, lean in ((0, 0, 4.0, 3), (0.6, 0.3, 3.2, -6), (-0.6, 0.25, 3.4, 9), (0.2, -0.5, 2.7, -3)):
        with p.group(at=(x, 0, z), rot=(0, 0, lean)):
            p.cylinder(0.1, h, foot=(0, 0, 0), segments=6, color="5DAA45")
            p.capsule(0.24, 1.1, at=(0, h - 0.4, 0), color="7A5238", parts=[rod(0.25, 1.3)])


@prop("lucky_clover", file="clover")
def lucky_clover(p):
    """A lucky clover of felt, four leaves, 2.4 high; one stands on every hole for those who look."""
    p.tube([(0, 0, 0), (0.15, 0.8, 0), (0, 1.5, 0)], 0.13, color="3E8236", parts=[block((0.22, 1.5, 0.22), (0.05, 0.75, 0))])
    with p.group(at=(0, 1.55, 0), rot=(-55, 0, 0)):
        for _ in p.repeat_circle(4, radius=0.62, start=45):
            p.ball((0.6, 0.15, 0.6), detail=2, color="86CF57", gradient=("5DAA45", "A5E070"))
        p.cylinder(0.24, 0.18, segments=10, bevel=0.05, at=(0, 0.12, 0), color=SUN, parts=False)
