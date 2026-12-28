"""Midnight Manor: who lives there. The small bedsheet ghost in all his moods, the huge friendly one, and the bookworm."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import INK
from golfkit.shapes import block, lump, limb, orb, rod, rounded

SHEET, BLUSH = "F6F4FF", "F7A9C4"
BERRY, PUMPKIN, MINT, VELVET, PAGE, FLAME = "C8446C", "FF8B3D", "9FFFD0", "5B3A8C", "FBF4E2", "FFC45A"


def ghost_face(p, size, mood):
    """Eyes, cheeks and a mouth on a flat place that looks to -Z."""
    for side in p.mirror("x"):
        if mood == "sneeze":
            p.tube([(size * 0.2, size * 0.22, -0.05), (size * 0.42, size * 0.08, -0.08), (size * 0.2, -size * 0.05, -0.05)], size * 0.06, color=INK, smooth=False,
                   parts=[block((size * 0.32, size * 0.1, 0.12), (size * 0.32, size * 0.14, -0.05), (0, 0, -25)), block((size * 0.32, size * 0.1, 0.12), (size * 0.32, 0, -0.05), (0, 0, 25))])  # fmt: skip
        elif mood == "happy":
            p.tube([(size * 0.18, 0, -0.05), (size * 0.36, size * 0.2, -0.08), (size * 0.54, 0, -0.05)], size * 0.07, color=INK,
                   parts=[block((size * 0.24, size * 0.11, 0.12), (size * (0.36 + s * 0.08), size * 0.08, -0.05), (0, 0, -s * 42)) for s in (-1, 1)])  # fmt: skip
        else:
            wide = 0.2 if mood == "scared" else 0.16
            p.ball((size * wide, size * wide * 1.45, 0.14), at=(size * 0.33, size * 0.1, -0.02), color=INK, detail=3)
            p.ball((size * 0.06, size * 0.08, 0.08), at=(size * 0.28, size * 0.22, -0.13), color="FFFFFF", detail=1, parts=[orb((size * 0.08, size * 0.09, 0.09))])
        p.ball((size * 0.13, size * 0.08, 0.07), at=(size * 0.62, -size * 0.18, 0.0), color=BLUSH, detail=2)
    if mood in ("scared", "boo", "sneeze"):
        p.ball((size * 0.17, size * (0.26 if mood == "boo" else 0.18), 0.12), at=(0, -size * 0.38, 0), color="4A2A4F", detail=3)
    else:
        p.tube([(-size * 0.2, -size * 0.22, -0.04), (0, -size * 0.36, -0.06), (size * 0.2, -size * 0.22, -0.04)], size * 0.06, color=INK, parts=[block((size * 0.36, size * 0.1, 0.12), (0, -size * 0.3, -0.03))])


ARMS = {
    # shoulder to hand of the arm on the +X side; the other one is mirrored unless given
    "boo": [((0.75, 2.5, -0.2), (1.75, 3.5, -0.7))] * 2,
    "short": [((0.8, 2.2, -0.2), (1.35, 1.5, -0.7))] * 2,
    "stuck": [((0.8, 2.4, -0.1), (1.8, 2.7, -0.3))] * 2,
    "sneeze": [((0.75, 2.2, -0.3), (0.5, 1.95, -1.15))] * 2,
    "tickets": [((0.75, 2.1, -0.2), (1.5, 1.35, -1.1)), ((0.75, 2.4, -0.2), (1.5, 3.3, -0.6))],
    "peek": [((0.7, 2.3, -0.3), (0.75, 2.9, -0.95))] * 2,
}
MOODS = {"boo": "boo", "short": "shy", "stuck": "scared", "sneeze": "sneeze", "tickets": "happy", "peek": "shy"}


def sheet_ghost(p, pose="boo", legs=True, lean=0.0):
    """The small ghost, 4 studs high: a sheet that is too short, striped socks and slippers underneath."""
    bottom = {"short": 1.45, "stuck": 0.9}.get(pose, 0.8)

    def ripples(q):
        around = np.arctan2(q[:, 2], q[:, 0])
        low = np.clip((2.3 - q[:, 1]) / (2.3 - bottom), 0, 1)
        q = q.copy()
        q[:, [0, 2]] *= (1 + 0.11 * low * np.cos(8 * around))[:, None]
        q[:, 1] += 0.12 * low * np.sin(8 * around + 0.8)
        return q

    if legs:
        for side in p.mirror("x"):
            for i in range(4 if pose == "short" else 2):
                p.cylinder(0.24, 0.36, foot=(0.42, 0.25 + 0.34 * i, 0), segments=10, bevel=0.03, color=PUMPKIN if i % 2 else VELVET)
            p.ball((0.36, 0.26, 0.55), at=(0.44, 0.24, -0.16), color=BERRY, detail=3)
            p.ball(0.15, at=(0.44, 0.46, -0.56), color=PAGE, detail=2, parts=False)
    with p.group(at=(0, bottom, 0), rot=(lean, 0, 0)):
        with p.group(at=(0, -bottom, 0)):
            p.lathe([(0.95, bottom), (1.24, bottom + 0.05), (1.06, 1.9), (0.98, 2.7), (0.93, 3.1), (0.72, 3.65), (0.36, 3.95), (0, 4.02)], smooth=True, segments=32, color=SHEET, warp=ripples, material="Fabric",
                    parts=[orb((0.97, 1.0, 0.97), (0, 3.02, 0)), rod(0.99, 3.0 - bottom - 0.2, (0, (3.0 + bottom + 0.2) / 2, 0)),
                           *(orb((0.42, 0.42, 0.42), (0.78 * math.cos(a), bottom + 0.35, 0.78 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 7)[:-1])])  # fmt: skip
            for sign, (shoulder, hand) in zip((1, -1), ARMS[pose]):
                a, b = ((sign * v[0], v[1], v[2]) for v in (shoulder, hand))
                middle = tuple((u + v) / 2 for u, v in zip(a, b))
                p.blob([limb(a, b, 0.42, 0.3), lump(b, 0.36)], triangles=200, color=SHEET, material="Fabric", parts=[orb(0.42, middle), orb(0.4, b)])
            with p.group(at=(0, 2.95, -0.94)):
                ghost_face(p, 0.95, MOODS[pose])
            p.box((0.6, 0.55, 0.1), at=(-0.5, 1.75, -1.0), rot=(-6, 18, 8), bevel=0.04, color=MINT if pose != "tickets" else FLAME, material="Fabric")


def _small(pose, extra=None, **how):
    @prop(f"haunt_ghost_{pose}", file="manor")
    def build(p):
        """The small ghost, 4 studs high."""
        sheet_ghost(p, pose, **how)
        if extra:
            extra(p)

    return build


def _hanky(p):
    p.sheet([(-0.7, -0.6), (0.7, -0.6), (0.7, 0.6), (-0.7, 0.6)], 0.1, at=(0, 1.9, -1.55), rot=(20, 0, 12), wave=0.12, color=PUMPKIN, parts=[block((1.2, 1.1, 0.14))])
    for i, (x, y, z) in enumerate(((0.7, 2.6, -2.2), (-0.5, 2.9, -2.5), (0.2, 3.3, -2.9))):
        p.ball(0.16 + 0.05 * i, at=(x, y, z), color="CFF7FF", detail=1)


def _barrel(p):
    """He got stuck in a picture frame that he wanted to float through."""
    for side in p.mirror("x"):
        p.box((0.55, 3.9, 0.6), at=(1.55, 2.2, 0.0), rot=(0, 0, 4), bevel=0.14, color="E0AE4A", look="metallic")
    for y in (0.45, 3.95):
        p.box((3.6, 0.55, 0.6), at=(0, y, 0.55 if y > 2 else 0), bevel=0.14, color="E0AE4A", look="metallic")


_small("boo")
_small("short")
_small("stuck", _barrel)
_small("sneeze", _hanky, lean=-14)
_small("peek", legs=False)


@prop("haunt_giant_ghost", file="manor")
def giant(p):
    """The huge friendly ghost, 26 studs high. He bends over a round green in front of him: his hands reach out to
    z = -13 at a height of 7, under the rim of a tray 9 studs in radius whose middle lies 14 studs before him."""
    hover = 0

    def folds(q):
        around = np.arctan2(q[:, 2], q[:, 0])
        low = np.clip((13 - q[:, 1]) / 13, 0, 1)
        q = q.copy()
        q[:, [0, 2]] *= (1 + 0.1 * low * np.cos(9 * around))[:, None]
        q[:, 1] += 0.8 * low**2 * np.sin(9 * around + 0.8)
        return q

    p.lathe([(6.5, 0), (8.4, 0.3), (7.3, 5), (6.6, 11), (6.5, 16), (5.9, 20.5), (4.2, 24), (2, 25.6), (0, 26)], smooth=True, segments=60, color=SHEET, warp=folds, material="Fabric",
            parts=[orb((6.6, 6.8, 6.6), (0, 19.2, 0)), rod(6.6, 14.5, (0, 11.5, 0)), rod(7.3, 5.5, (0, 3.6, 0)),
                   *(orb(2.6, (6.0 * math.cos(a), 1.6, 6.0 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 9)[:-1])])  # fmt: skip
    for side in p.mirror("x"):
        points = [((5.6, 13.5, -1), 2.6), ((8.8, 10.2, -5.0), 2.3), ((9.6, 7.4, -9.5), 2.0), ((9.2, 6.3, -13.5), 1.9)]
        p.blob([limb(a, b, r, s) for (a, r), (b, s) in zip(points, points[1:])] + [lump(points[-1][0], 2.1), lump((8.0, 6.6, -14.6), 0.85), lump((8.0, 6.4, -12.6), 0.85)],
               melt=0.6, triangles=1100, color=SHEET, material="Fabric",
               parts=[orb(r, at) for at, r in points[:3]] + [orb(2.2, ((points[i][0][0] + points[i + 1][0][0]) / 2, (points[i][0][1] + points[i + 1][0][1]) / 2, (points[i][0][2] + points[i + 1][0][2]) / 2)) for i in range(3)] + [orb(2.1, points[-1][0])])  # fmt: skip
    with p.group(at=(0, 19.4, -6.35), rot=(-6, 0, 0)):
        for side in p.mirror("x"):
            p.ball((0.95, 1.4, 0.5), at=(2.3, 0.8, 0.35), color=INK, detail=4)
            p.ball((0.34, 0.44, 0.3), at=(2.0, 1.4, -0.1), color="FFFFFF", detail=2)
            p.ball((1.0, 0.6, 0.35), at=(4.1, -1.0, 1.3), rot=(0, -35, 0), color=BLUSH, detail=3)
        p.tube([(-1.6, -0.8, 0.0), (-0.8, -1.7, -0.15), (0, -2.0, -0.2), (0.8, -1.7, -0.15), (1.6, -0.8, 0.0)], 0.32, color=INK, parts=[block((1.8, 0.5, 0.4), (0, -1.85, 0)), block((0.5, 1.2, 0.4), (-1.25, -1.3, 0), (0, 0, 38)), block((0.5, 1.2, 0.4), (1.25, -1.3, 0), (0, 0, -38))])
    # Patches from many washdays, and a nightcap with a bell.
    for x, y, turn, tone in ((-3.4, 9.0, 26, MINT), (3.0, 6.2, -24, PUMPKIN), (-1.0, 4.4, 8, BERRY)):
        z = -math.sqrt(7.2**2 - x**2) - 0.05
        p.box((2.4, 2.2, 0.3), at=(x, y, z), rot=(0, turn, 6), bevel=0.1, color=tone, material="Fabric")
    p.lathe([(4.6, 0), (4.9, 0.6), (4.4, 1.3)], at=(0.5, 23.2, 0.2), rot=(0, 0, -8), segments=30, color=PAGE, parts=[rod(4.7, 1.2, (0, 0.6, 0))])
    p.tube([(0.6, 23.8, 0.2), (1.4, 27.0, 0.3), (4.4, 29.0, 0.2), (7.6, 27.0, 0), (8.2, 24.6, -0.2)], [4.1, 3.1, 2.0, 1.2, 0.6], color=BERRY, material="Fabric",
           parts=[orb((4.2, 3.4, 4.2), (0.9, 24.8, 0.2)), orb((3.0, 2.6, 3.0), (2.4, 27.0, 0.2)), block((4.2, 2.6, 2.6), (5.3, 28.0, 0.1), (0, 0, -20)), block((1.6, 3.2, 1.6), (7.8, 25.9, -0.1), (0, 0, 10))])  # fmt: skip
    p.ball(1.2, at=(8.3, 23.6, -0.2), detail=3, color=FLAME, look="metallic")


@prop("haunt_bookworm", file="manor")
def bookworm(p):
    """The bookworm looks out of a page of his favourite book with round glasses, 9 studs high."""
    for side in p.mirror("x"):
        p.box((5.2, 0.5, 7.2), at=(2.55, 0.62, 0), rot=(0, 0, 7), bevel=0.14, color=VELVET)
        p.box((4.8, 0.95, 6.6), at=(2.4, 1.3, 0), rot=(0, 0, 7), bevel=0.16, color=PAGE)
        for i in range(5):
            p.box((3.2, 0.06, 0.24), at=(2.6, 1.84, -2.4 + 1.0 * i), rot=(0, 0, 7), color="CDBFE0", parts=False)
    # A torn page curls around him like a collar.
    p.lathe([(1.5, 0), (2.3, 0.7), (2.1, 0.8), (1.35, 0.15)], at=(0, 1.5, 0.3), segments=18, color=PAGE, parts=[rod(1.9, 0.5, (0, 0.3, 0))])
    spine = [((0, 2.2, 0.3), 1.2), ((0.35, 3.7, 0.5), 1.15), ((0.1, 5.1, 0.3), 1.1)]
    for i, (at, size) in enumerate(spine):
        p.ball((size, size * 0.85, size), at=at, detail=4, color="9BD46A" if i % 2 else "7DBE55")
    p.ball((1.5, 1.4, 1.35), at=(0, 6.9, -0.1), detail=5, color="A9DE78")
    for side in p.mirror("x"):
        p.ball((0.55, 0.62, 0.4), at=(0.62, 7.1, -1.12), detail=3, color="FFFFFF")
        p.ball((0.22, 0.27, 0.16), at=(0.5, 7.0, -1.5), detail=2, color=INK)
        p.torus(0.72, 0.13, at=(0.72, 7.1, -1.42), axis="z", segments=22, color=BERRY, parts=[block((1.3, 0.2, 0.16), (0, 0.66, 0)), block((1.3, 0.2, 0.16), (0, -0.66, 0)), block((0.2, 1.3, 0.16), (0.66, 0, 0))])
        p.tube([(0.5, 8.1, 0), (0.7, 8.9, 0), (1.05, 9.2, -0.1)], 0.12, color="7DBE55", parts=[block((0.22, 1.2, 0.22), (0.75, 8.7, 0), (0, 0, -18))])
        p.ball(0.27, at=(1.08, 9.25, -0.1), detail=2, color=PUMPKIN)
    p.tube([(-0.5, 6.25, -1.2), (0, 6.05, -1.32), (0.5, 6.25, -1.2)], 0.1, color=INK, parts=[block((0.8, 0.14, 0.14), (0, 6.13, -1.28))])
    p.prism([(-0.1, 0), (-0.8, 0.45), (-0.8, -0.45), (0, -0.05), (0.8, -0.45), (0.8, 0.45), (0.1, 0)], 0.4, at=(0, 5.45, -1.25), color=BERRY, parts=[block((1.6, 0.6, 0.35))])


@prop("haunt_mouse", file="manor")
def mouse(p):
    """A tiny clock mouse in a waistcoat with a flag in its paw, 2.6 studs high."""
    p.ball((0.75, 0.95, 0.7), at=(0, 0.95, 0), color="B9B2D6", detail=4)
    p.ball((0.78, 0.8, 0.7), at=(0, 0.85, -0.06), color=BERRY, detail=3, material="Fabric")
    p.ball((0.62, 0.55, 0.62), at=(0, 2.0, -0.15), color="C9C3E2", detail=4)
    p.ball(0.15, at=(0, 1.92, -0.8), color=BLUSH, detail=2)
    for side in p.mirror("x"):
        p.cylinder(0.42, 0.16, at=(0.5, 2.55, 0.05), axis="z", color=BLUSH, segments=14)
        p.ball(0.1, at=(0.24, 2.15, -0.68), color=INK, detail=2)
    p.cylinder(0.07, 2.2, foot=(1.0, 0.7, -0.4), segments=6, color=PAGE)
    p.prism([(0, 0.4), (0.9, 0), (0, -0.4)], 0.14, at=(1.05, 2.5, -0.4), color=PUMPKIN)
    p.tube([(0, 0.4, 0.6), (0.5, 0.25, 1.2), (1.2, 0.4, 1.3), (1.5, 0.9, 1.1)], 0.09, color=BLUSH, parts=[block((1.3, 0.16, 0.16), (0.8, 0.35, 1.2), (0, 0, 14))])
