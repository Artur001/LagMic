"""The edge of the world of Cannonball Cove: the sea is a bath tub that ran over. Its white rim goes all the way round, and the
things that live on the edge of every bath tub stand there as tall as mountains."""

import math

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK
from golfkit.shapes import block, orb, rod

PORCELAIN, CORAL, TEAL, GOLD, PINK = "FFFFFF", "FF6B5A", "3FB7B0", "FFC83D", "FF9DB0"
RADIUS, THICK, PIECES = 200.0, 13.0, 16


@prop("bay_rim", file="cove")
def rim(p):
    """The rim of the tub, 200 studs away in every direction. Origin on the water in its middle."""
    p.handmade = 0
    long = 2 * (RADIUS + THICK) * math.tan(math.pi / PIECES)
    ring = []
    for i in range(PIECES):
        a = 360 * i / PIECES
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        ring.append(rod(THICK, long, (RADIUS * s, 0, RADIUS * c), (0, a, 90)))
    round_top = [(RADIUS - THICK * math.cos(math.radians(a)), THICK * math.sin(math.radians(a))) for a in range(-30, 211, 30)]
    p.lathe(round_top[::-1], at=(0, 3, 0), segments=48, bevel=0, smooth=True, look="gloss", material="SmoothPlastic", color=PORCELAIN, parts=ring)


@prop("bay_shampoo", file="cove")
def shampoo(p):
    """A bottle of shampoo with a pump, 100 high. The label shows a happy bubble."""
    p.handmade = 0
    p.box((40, 62, 26), foot=(0, 0, 0), bevel=7, look="gloss", material="SmoothPlastic", color=CORAL, gradient=("E04F4A", "FF8A74"),
          parts=[block((31, 62, 26)), rod(6.5, 62, (15, 0, -6.5)), rod(6.5, 62, (-15, 0, -6.5)), block((44, 62, 13), (0, 0, 6.5))])
    p.cylinder(10, 9, foot=(0, 61, 0), segments=24, bevel=1.5, look="gloss", material="SmoothPlastic", color=CREAM)
    p.cylinder(3.2, 14, foot=(0, 69, 0), segments=14, look="gloss", material="SmoothPlastic", color=CREAM)
    p.box((11, 7, 26), at=(0, 86, -7), bevel=2.6, look="gloss", material="SmoothPlastic", color=CREAM)
    p.box((29, 34, 1.4), at=(0, 31, -13.2), bevel=0.6, color=CREAM, material="SmoothPlastic")
    p.cylinder(10.5, 1.4, at=(0, 31, -14.2), axis="z", segments=20, bevel=0.4, color="8ED8EE", material="SmoothPlastic")
    for x in (-3.6, 3.6):
        p.ball((1.5, 2.3, 0.8), at=(x, 33.5, -15), detail=2, color=INK)
    p.tube([(-4.6, 27.5, -15), (-2.4, 25.4, -15), (0, 24.8, -15), (2.4, 25.4, -15), (4.6, 27.5, -15)], 0.75, color=INK, parts=[block((5, 1.5, 1), (0, 25, -15)), block((3.8, 1.5, 1), (3.8, 26.4, -15), (0, 0, 42)), block((3.8, 1.5, 1), (-3.8, 26.4, -15), (0, 0, -42))])


@prop("bay_mug", file="cove")
def mug(p):
    """A tooth mug with two brushes, 90 high."""
    p.handmade = 0
    p.lathe([(15, 0), (17, 1.5), (19, 40), (18.6, 42), (17, 41), (15.5, 6), (0.5, 6)], segments=28, look="gloss", material="SmoothPlastic", color=TEAL, gradient=("2C958F", "66CFC6"),
            parts=[rod(18, 42, (0, 21, 0))])
    p.torus(18.3, 1.5, at=(0, 24, 0), axis="y", segments=20, color=CREAM, material="SmoothPlastic", parts=[rod(18.9, 5)])
    p.torus(9, 2.6, at=(21, 22, 0), axis="z", segments=14, look="gloss", material="SmoothPlastic", color=TEAL,
            parts=[block((12, 5, 5), (4, 9, 0)), block((12, 5, 5), (4, -9, 0)), block((5, 20, 5), (9, 0, 0))])
    for x, lean, tone, bristle in ((-6, 13, PINK, "FFFFFF"), (7, -17, GOLD, "8ED8EE")):
        with p.group(at=(x, 8, 2), rot=(0, 0, lean)):
            p.box((5.4, 78, 3.6), foot=(0, 0, 0), bevel=1.5, look="gloss", material="SmoothPlastic", color=tone)
            p.box((6.6, 17, 7), at=(0, 68, -4.6), bevel=0.9, color=bristle, material="SmoothPlastic")


@prop("bay_towel", file="cove")
def towel(p):
    """A striped towel that hangs over the rim into the water. Put it on the rim, facing the middle."""
    p.handmade = 0
    for i, tone in enumerate((CORAL, CREAM, CORAL, CREAM, CORAL)):
        x = 10 * (i - 2)
        # Over the top of the rim and down its inside.
        path = [(math.cos(math.radians(a)), math.sin(math.radians(a))) for a in (78, 128, 178)]
        for k in range(len(path) - 1):
            (z0, y0), (z1, y1) = path[k], path[k + 1]
            r = THICK + 2.2
            middle = ((z0 + z1) / 2 * r, (y0 + y1) / 2 * r)
            long = math.hypot(z1 - z0, y1 - y0) * r + 0.6
            p.box((10, 1.6, long), at=(x, middle[1], middle[0]), rot=(-math.degrees(math.atan2(y1 - y0, z1 - z0)), 0, 0), bevel=0.1, look="fabric", material="Fabric", color=tone)
