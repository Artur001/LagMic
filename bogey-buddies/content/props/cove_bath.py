"""Bathroom heroes of Cannonball Cove: tap, tub, plug, soap, bubbles, the sponge ferry with its cork gates, and the sock kraken."""

import math

import numpy as np
import shapely
from golfkit.gadgets import PENDULUM_AXLE
from golfkit.props import prop
from golfkit.shading import BRASS, CORK, CREAM, INK, RED, SKY, SUN, TIN, WOOD
from golfkit.shapes import block, limb, lump, orb, rod, rounded

from .cove_ships import foot_parts, webbed_foot

CORAL, NAVY, LAGOON, PLANK, GOLD = "FF6B5A", "1E3A5F", "1FA6A0", "D9A066", "FFC83D"
PORCELAIN, SPONGE = "F6FAFB", "FFD94A"
SOCK = ("E8506E", "FFF0DC", "3FB7B0", "FFF0DC")


@prop("bay_tap", file="cove")
def tap(p):
    """The tap somebody left running. 11 high; the water falls 6 studs in front of it."""
    p.lathe([(1.6, 0), (1.9, 0.1), (1.9, 0.6), (1.2, 1.1), (1.05, 2.4), (1.25, 2.7), (1.25, 3.2), (1.0, 3.4)], segments=16, look="metallic", color=BRASS,
            parts=[rod(1.9, 0.6, (0, 0.3, 0)), rod(1.1, 2.8, (0, 1.9, 0))])
    p.tube([(0, 3.0, 0), (0, 7.4, 0), (0, 9.8, -1.3), (0, 10.3, -3.3), (0, 9.6, -5.2), (0, 7.9, -6.0)], 0.85, look="metallic", color=BRASS)
    p.cylinder(1.12, 0.8, at=(0, 7.7, -6.0), segments=18, bevel=0.14, look="metallic", color="D99A2B")
    for s, dot in ((1, CORAL), (-1, "4AA8F0")):
        p.cylinder(0.55, 2.6, at=(1.9 * s, 2.0, 0), axis="x", segments=12, look="metallic", color=BRASS)
        turn = p.decor("Swing", (3.4 * s, 2.0, 0), (1, 0, 0), period=6 + s, amount=0.25)
        with p.group(decor=turn):
            for a in (0, 90):
                p.capsule(0.42, 3.4, at=(3.5 * s, 2.0, 0), rot=(a, 0, 0), color=PORCELAIN, look="gloss", material="SmoothPlastic", parts=[rod(0.42, 3.4)])
            p.cylinder(0.62, 0.8, at=(3.75 * s, 2.0, 0), axis="x", segments=14, bevel=0.12, look="gloss", material="SmoothPlastic", color=dot)


@prop("bay_stream", file="cove")
def stream(p):
    """Falling water, 1 high at scale 1 along Y: stretch it with `tall` pieces. Its top is the origin."""
    p.handmade = 0
    p.cylinder(0.62, 9.0, at=(0, -4.5, 0), segments=14, look="glass", color="9BE7F2")
    p.cylinder(0.36, 9.0, at=(0, -4.5, 0), segments=10, color="E4FAFF", look="gloss", material="SmoothPlastic")
    for i, r in enumerate((1.5, 1.05, 0.7)):
        p.torus(r, 0.24, at=(0, -8.7 + 0.24 * i, 0), axis="y", segments=16, color="F4FCFB", parts=[rod(r + 0.15, 0.3)])


@prop("bay_tub", file="cove")
def tub(p):
    """The belly of the bath tub under a round deck of radius 13 at y = 0, on four brass lion's paws that reach 11 down."""
    p.handmade = 0
    curve = [(14.3, 0.35), (14.9, 0.0), (14.7, -0.75), (13.9, -1.2), (13.0, -2.6), (10.2, -4.2), (6.4, -5.2), (3.0, -5.6)]
    p.lathe([*curve, (3.0, -5.2), (6.2, -4.8), (9.8, -3.8), (12.6, -2.2), (13.4, -0.6), (14.3, 0.35)], segments=26, look="gloss", material="SmoothPlastic", color=PORCELAIN,
            gradient=("BFD6DE", PORCELAIN), smooth=False,
            parts=[*(block((7.2, 4.3, 0.5), (12.1 * math.sin(math.radians(a)), -2.3, 12.1 * math.cos(math.radians(a))), (46, a, 0)) for a in range(0, 360, 30)),
                   rod(9.6, 0.8, (0, -4.0, 0)), rod(7.2, 0.8, (0, -4.75, 0))])
    for k in range(4):
        a = math.radians(45 + 90 * k)
        c, s = math.cos(a), math.sin(a)
        p.tube([(9.6 * c, -3.4, 9.6 * s), (11.6 * c, -5.6, 11.6 * s), (10.8 * c, -8.6, 10.8 * s), (11.6 * c, -11.4, 11.6 * s)], [1.15, 1.0, 0.62, 0.8], look="metallic", color=BRASS)
        p.ball((1.35, 0.95, 1.35), at=(11.8 * c, -11.4, 11.8 * s), detail=3, look="metallic", color=BRASS)


@prop("bay_plug", file="cove")
def plug(p):
    """The plug on its chain, swinging gently. Origin where the chain is fixed, 7.5 above the plug."""
    swing = p.decor("Swing", (0, 0, 0), (0.8, 0, 0.6), period=5, amount=0.13)
    with p.group(decor=swing):
        for i in range(13):
            p.ball(0.24, at=(0, -0.2 - 0.46 * i, 0), detail=2, look="metallic", color=TIN if i % 2 else "E6EDF2", parts=True if i % 2 == 0 else False)
        p.torus(0.42, 0.13, at=(0, -6.35, 0), axis="z", segments=14, look="metallic", color=BRASS, parts=[rod(0.45, 0.2)])
        p.lathe([(1.15, 0), (1.3, 0.12), (1.6, 0.85), (1.75, 0.95), (1.75, 1.25), (0.6, 1.4)], at=(0, -8.0, 0), segments=22, color="3B4256", gradient=("2A3044", "56607A"),
                parts=[rod(1.35, 0.9, (0, 0.45, 0)), rod(1.75, 0.4, (0, 1.05, 0))])


@prop("bay_soap", file="cove")
def soap(p):
    """A bar of soap standing on its edge in a dish, stamped with a duck's foot. 7 wide."""
    p.box((7.0, 4.2, 2.0), at=(0, 3.0, 0), rot=(-9, 0, 0), bevel=0.75, tint=True, color="FF9DB0", look="gloss", material="SmoothPlastic",
          parts=[block((7.0, 3.0, 1.9)), block((5.7, 4.2, 1.9)), *(rod(0.65, 1.9, (2.85 * x, 1.45 * y, 0), (90, 0, 0)) for x in (1, -1) for y in (1, -1))])
    p.prism(webbed_foot(1.1), 0.2, at=(0, 3.1, -1.02), rot=(-9, 0, 0), bevel=0.06, color="FFF3F5", parts=foot_parts(1.1, 0.2))
    p.box((8.2, 0.7, 3.6), at=(0, 0.45, 0), bevel=0.3, taper=1.08, color=PORCELAIN, look="gloss", material="SmoothPlastic")


@prop("bay_bubbles", file="cove")
def bubbles(p):
    """Foam: glassy bubbles in all sizes, the top ones bobbing."""
    bob = p.decor("Slide", (0, 0, 0), (0, 0.7, 0), period=4)
    for i, (x, y, z, r) in enumerate(((0, 0.7, 0, 1.25), (1.5, 0.4, 0.3, 0.85), (-1.35, 0.45, 0.4, 0.95), (0.5, 0.3, -1.2, 0.7), (-0.8, 0.2, -1.1, 0.55), (0.5, 2.5, 0.2, 0.55), (-0.7, 3.3, 0, 0.36))):
        glassy = i in (1, 3, 5, 6)
        p.ball(r, at=(x, y, z), detail=3 if r > 0.6 else 2, look="glass" if glassy else "gloss", material=None if glassy else "SmoothPlastic",
               color="D8F6FF" if glassy else "FDFEFF", decor=bob if y > 2 else 0)
        p.ball(r * 0.2, at=(x - r * 0.4, y + r * 0.62, z - r * 0.62), detail=1, color="FFFFFF", decor=bob if y > 2 else 0, parts=False)


@prop("bay_suds", file="cove")
def suds(p):
    """A raft of foam on the water, 9 wide: a lacy rim, white hills, a few glassy bubbles. It rises and sinks a little."""
    p.handmade = 0
    bob = p.decor("Slide", (0, 0, 0), (0.5, 0.12, 0), period=7)
    lace = [(0, 0, 2.3), (2.4, 0.7, 1.5), (-2.3, -0.5, 1.7), (0.7, -1.9, 1.3), (-1.0, 1.9, 1.35), (3.7, -0.4, 0.75), (-3.9, 0.6, 0.8), (1.8, 2.4, 0.7)]
    with p.group(decor=bob):
        for grow, high, tone in ((0.55, 0.05, "BFEAF2"), (0.1, 0.16, "F4FCFB")):
            shape = shapely.union_all([shapely.Point(x, z).buffer(r + grow, quad_segs=4) for x, z, r in lace]).buffer(-0.12).buffer(0.12)
            stands = [rod(r + grow, 0.12, (x, z, 0), (90, 0, 0)) for x, z, r in lace[:3]]
            p.prism(shape.simplify(0.08), 0.14, at=(0, high - 0.07, 0), axis="y", bevel=0.05, color=tone, look="gloss", material="SmoothPlastic", parts=stands if high > 0.1 else False)
        hills = ((0, 0, 1.15), (1.5, 0.4, 0.8), (-1.5, -0.3, 0.9), (0.4, -1.3, 0.65), (-0.6, 1.2, 0.7), (2.9, 0.3, 0.5), (-2.9, 0.3, 0.45))
        for i, (x, z, r) in enumerate(hills):
            p.ball((r, r * 0.8, r), at=(x, 0.12, z), detail=2 if r > 0.6 else 1, color="FDFEFF", look="gloss", material="SmoothPlastic", parts=i < 2)
        for x, y, z, r in ((0.8, 1.0, 0.5, 0.42), (-0.7, 0.9, -0.8, 0.5), (3.4, 0.4, -0.9, 0.34)):
            p.ball(r, at=(x, y, z), detail=1, look="glass", color="D8F6FF", parts=False)


@prop("bay_ripples", file="cove")
def ripples(p):
    """Rings on the water around something that stands or swims in it: strokes of foam at 6 and 8.5 from the middle, breathing."""
    p.handmade = 0
    for radius, count, phase, wide in ((6.0, 5, 0.0, 0.3), (8.5, 6, 0.5, 0.22)):
        breath = p.decor("Swing", (0, 0, 0), (0, 1, 0), period=9 + radius, amount=0.12, phase=phase)
        for i in range(count):
            a0 = 2 * math.pi * (i + phase) / count
            span = np.linspace(a0, a0 + (0.72 + 0.12 * (i % 3)) * 2 * math.pi / count, 8)
            thick = wide * np.sin(np.linspace(0.12, math.pi - 0.12, 8))
            rim = [(r * math.sin(a), r * math.cos(a)) for r, a in [*zip(radius + thick, span), *zip((radius - thick)[::-1], span[::-1])]]
            middle, long = float(span.mean()), radius * float(span[-1] - span[0])
            p.prism(rim, 0.08, at=(0, 0, 0), axis="y", bevel=0, color="DFF6FA", look="gloss", material="SmoothPlastic", decor=breath,
                    parts=[block((long * 0.8, 1.4 * wide, 0.08), (radius * math.sin(middle), radius * math.cos(middle), 0), (0, 0, -math.degrees(middle)))] if radius < 7 else False)


@prop("bay_whale", file="cove")
def whale(p):
    """A whale sewn from a washcloth, taking a bath of its own: towel on its head, bubbles from the blowhole, and a tail that
    slaps the water. 13 long, 6 wide, its waterline at y = 0, its nose towards -Z."""
    skin, belly = "FF7F6E", "FFF1DC"  # coral: a blue one is lost on the water
    p.blob([lump((0, 0.6, -1.6), (3.0, 2.9, 3.4)), limb((0, 0.7, 1.2), (0, 0.7, 5.2), 2.2, 0.8)], melt=1.1, triangles=1000, color=skin, gradient=("EE5F58", "FF9C82"), look="fabric", material="Fabric",
           parts=[orb((3.0, 2.9, 3.4), (0, 0.6, -1.6)), orb((2.2, 2.0, 3.0), (0, 0.6, 1.6)), orb((1.2, 1.1, 2.2), (0, 0.7, 4.2))])
    p.blob([lump((0, -0.35, -2.0), (2.85, 1.9, 3.35))], triangles=300, color=belly, look="fabric", material="Fabric", parts=[orb((2.85, 1.9, 3.35), (0, -0.35, -2.0))])
    smile = [(2.62 * math.sin(math.radians(a)), 1.12 + 0.55 * (a / 62) ** 2, -2.0 - 3.12 * math.cos(math.radians(a))) for a in range(-62, 63, 8)]
    p.stitches(smile, pitch=0.62, length=0.42, width=0.15, color=NAVY)
    for s in p.mirror("x"):
        p.button(0.5, at=(2.52, 1.9, -3.0), rot=(0, 28, -78), color=INK)
        p.ball((0.42, 0.3, 0.2), at=(2.36, 1.25, -3.7), rot=(0, -52, 0), detail=2, color="FF9DB0", parts=False)
        flap = p.decor("Swing", (2.6, 0.2, -0.8), (0, 0, 1), period=3.4, amount=0.22)
        p.ball((1.5, 0.26, 0.8), at=(3.6, 0.35, -0.5), rot=(0, 24, 16), detail=2, color=skin, look="fabric", material="Fabric", decor=flap)
    tail = p.decor("Swing", (0, 0.7, 4.8), (1, 0, 0), period=2.8, amount=0.3)
    with p.group(decor=tail):
        p.tube([(0, 0.7, 4.6), (0, 1.2, 5.9), (0, 2.3, 6.6)], [0.85, 0.62, 0.42], color=skin, look="fabric", material="Fabric")
        for s in (1, -1):
            p.ball((1.45, 0.3, 0.72), at=(1.1 * s, 2.65, 6.75), rot=(20, 24 * s, 16 * s), detail=2, color=skin, look="fabric", material="Fabric")
    # A rolled hand towel, as in the sauna.
    with p.group(at=(0, 3.45, -2.5), rot=(-10, 14, 0)):
        for x, tone in ((-1.0, CREAM), (-0.33, "3FA7D6"), (0.33, CREAM), (1.0, "3FA7D6")):
            p.cylinder(0.52, 0.68, at=(x, 0.1, 0), axis="x", segments=18, bevel=0.1, color=tone, look="fabric", material="Fabric")
    rise = p.decor("Slide", (0, 0, 0), (0, 0.9, 0), period=3.2)
    for i, (x, y, z, r) in enumerate(((0, 4.2, -0.4, 0.42), (0.55, 5.1, -0.2, 0.55), (-0.5, 5.7, -0.6, 0.4), (0.2, 6.6, -0.3, 0.7), (-0.75, 7.3, 0.1, 0.32))):
        p.ball(r, at=(x, y, z), detail=2, look="glass", color="D8F6FF", decor=rise, parts=i % 2 == 1)


@prop("bay_sponge", file="cove")
def sponge(p):
    """The ferry: a kitchen sponge 6 x 6 with its floor at y = 0 and the open sides at the front and the back."""
    p.handmade = 0
    p.box((6.0, 1.2, 6.0), at=(0, -0.92, 0), bevel=0.1, color=SPONGE, gradient=("F0B22C", "FFE36A"), material="Sand")
    for s in (1, -1):
        p.box((6.0, 0.6, 1.5), at=(0, -0.45, 2.22 * s), rot=(-12.9 * s, 0, 0), bevel=0.1, color="FFE36A", material="Sand")
    p.box((5.9, 0.6, 5.9), at=(0, -1.75, 0), bevel=0.12, color="3FAE72", material="Grass")
    p.prism(rounded(4.4, 3.0, 0.5), 0.08, at=(0, -0.31, 0), axis="y", bevel=0.02, color="FFEB94", material="Fabric", parts=[block((4.4, 3.0, 0.08))])
    pores = ((-1.4, -0.9, 0.3), (1.5, -1.0, 0.38), (0.4, 1.1, 0.3), (-1.2, 0.7, 0.24), (1.6, 0.8, 0.22), (0.1, -0.5, 0.22))
    for i, (x, z, r) in enumerate(pores):
        p.cylinder(r, 0.12, at=(x, -0.3, z), segments=12, bevel=0.02, color="E2A02A", parts=True if i % 2 == 0 else False)
    for s in (1, -1):
        for i, (x, y, r) in enumerate(((-2.1, -0.7, 0.32), (-0.7, -1.0, 0.24), (0.6, -0.55, 0.36), (1.9, -0.95, 0.27))):
            p.cylinder(r, 0.12, at=(x, y, 3.0 * s), axis="z", segments=12, bevel=0.02, color="E2A02A", parts=True if i % 2 == 0 else False)
    for s in (1, -1):
        # Corks on a string keep the ball aboard.
        for z in (-2.05, 0, 2.05):
            p.cylinder(0.42, 1.8, at=(2.68 * s, 0.48, z), axis="z", segments=14, bevel=0.1, color=CORK)
        p.cylinder(0.14, 5.9, at=(2.68 * s, 0.48, 0), axis="z", segments=6, color=CORAL)
        p.solid("Box", "Wood", (0.66, 1.2, 5.96), at=(2.68 * s, 0.36, 0))
    # Squashed in the middle, so that a ball always comes to rest there and never under a gate.
    p.solid("Box", "Rough", (6, 0.8, 3.2), at=(0, -0.72, 0))
    for s in (1, -1):
        p.solid("Box", "Wood", (6, 0.8, 1.46), at=(0, -0.55, 2.21 * s), rot=(-12.9 * s, 0, 0))
    p.cylinder(0.12, 3.6, foot=(2.68, 0.8, 1.0), segments=8, color=CREAM)
    p.sheet([(0, 0), (0, 1.2), (1.8, 0.6)], 0.12, at=(2.76, 3.0, 1.0), wave=(0.14, 0.8), color=CORAL, parts=[block((1.3, 0.8, 0.12), (0.65, 0.6, 0))])


@prop("bay_roller", file="cove")
def roller(p):
    """A cork roller that bars a ferry gate. It closes on the floor (y = 0) and is raised by a little more than a ball."""
    p.handmade = 0
    p.cylinder(0.56, 4.9, at=(0, 0.6, 0), axis="x", segments=16, bevel=0.12, tint=True, color=CORAL)
    for x in (-1.5, 0, 1.5):
        p.cylinder(0.6, 0.42, at=(x, 0.6, 0), axis="x", segments=16, bevel=0.05, color=CREAM)
    p.solid("Cylinder", "Wood", (4.9, 1.16, 1.16), at=(0, 0.6, 0))


@prop("bay_gatepost", file="cove")
def gatepost(p):
    """A post beside a ferry gate, with the rope its roller hangs on."""
    p.handmade = 0
    p.cylinder(0.42, 3.4, foot=(0, -0.3, 0), segments=12, bevel=0.1, color=CREAM, material="Wood", solid="Wood")
    p.ball(0.5, at=(0, 3.35, 0), detail=2, look="neon", color=GOLD)


# The sock kraken ------------------------------------------------------------------------------------------------------


def _striped(p, points, radii, bands, colors=SOCK, **style):
    """A stuffed sock along a curve: fat rings of changing colour, one per band."""
    points, radii = np.asarray(points, float), np.asarray(radii, float)
    long = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    edges = [np.array([np.interp(long[-1] * i / bands, long, points[:, k]) for k in range(3)]) for i in range(bands + 1)]
    fat = [float(np.interp(long[-1] * i / bands, long, radii)) for i in range(bands + 1)]
    for i in range(bands):
        a, b = edges[i], edges[i + 1]
        reach = float(np.linalg.norm(b - a))
        way = (b - a) / reach
        turn = (-math.degrees(math.atan2(math.hypot(way[0], way[2]), way[1])), math.degrees(math.atan2(-way[0], -way[2])), 0)
        p.frustum(fat[i], fat[i + 1], reach + 0.5, at=tuple(float(v) for v in (a + b) / 2), rot=turn, segments=12, bevel=0.3, color=colors[i % len(colors)],
                  look="fabric", material="Fabric", parts=[rod((fat[i] + fat[i + 1]) / 2, reach + 0.35)], **style)


def _smooth(points, count=16):
    from scipy.interpolate import CubicSpline

    points = np.asarray(points, float)
    t = np.linspace(0, 1, len(points))
    return CubicSpline(t, points)(np.linspace(0, 1, count))


@prop("bay_kraken", file="cove")
def kraken(p):
    """A friendly monster that used to be a sock. Its cuff is its mouth: open to the sky, 9.6 above the water, 5 wide."""
    bands = ((4.6, -5.0, 4.9, -1.5), (4.9, -1.5, 5.3, 1.0), (5.3, 1.0, 5.2, 2.7), (5.2, 2.7, 4.9, 4.3), (4.9, 4.3, 4.4, 5.8), (4.4, 5.8, 3.8, 7.2))
    for i, (r0, y0, r1, y1) in enumerate(bands):
        middle = (r0 + r1) / 2 * 1.03
        p.lathe([(r0, y0), (middle, (y0 + y1) / 2), (r1, y1)], segments=30, look="fabric", material="Fabric", color=SOCK[i % 4], bevel=0,
                parts=[rod(middle, y1 - y0, (0, (y0 + y1) / 2, 0))])
    p.solid("Cylinder", "Wood", (8.0, 9.4, 9.4), at=(0, 3.2, 0), rot=(0, 0, 90))
    # The ribbed cuff, rolled outwards, and the dark throat.
    p.lathe([(3.8, 7.2), (3.5, 8.4), (3.75, 9.3), (3.3, 9.7), (2.7, 9.5), (2.6, 8.6), (2.4, 7.4)], segments=30, look="fabric", material="Fabric", color=SOCK[0],
            parts=[rod(3.65, 1.6, (0, 8.0, 0))])
    p.torus(3.2, 0.62, at=(0, 9.35, 0), axis="y", segments=30, look="fabric", material="Fabric", color=CREAM, parts=[rod(3.75, 0.95)])
    p.cylinder(2.65, 0.5, at=(0, 9.42 - 0.05, 0), segments=24, color="5B1F3A", parts=[rod(2.65, 1.1, (0, 0.02, 0))], bevel=0.05)
    p.ball((1.3, 0.3, 1.7), at=(0, 9.55, 0.7), detail=3, color="FF8FA6", rot=(0, 0, 0))
    for x in (-1.0, 1.0):
        p.box((0.8, 0.9, 0.4), at=(x, 9.9, -2.75), rot=(14, 0, 4 * x), bevel=0.14, color="FFFFFF")
    # Button eyes, one bigger than the other, sewn on.
    for x, r, tone in ((1.75, 1.35, "FFFFFF"), (-1.75, 1.15, "FFFFFF")):
        p.button(r, at=(x, 6.35, -4.35), rot=(-72, -x * 11, 0), color=tone, thread=INK, thickness=0.45, parts=[rod(r, 0.45)])
        p.cylinder(r * 0.5, 0.36, at=(x * 0.93, 6.25, -4.72), rot=(-72, -x * 11, 0), segments=16, bevel=0.05, color=INK, parts=[rod(r * 0.5, 0.7)])
        p.ball(r * 0.15, at=(x * 0.93 - 0.25, 6.62, -4.95), detail=1, color="FFFFFF", parts=False)
        p.tube([(x - 0.95, 8.0, -3.75), (x, 8.25 - 0.1 * x, -4.1), (x + 0.95, 7.85, -3.75)], 0.2, color=INK, parts=[block((1.7, 0.35, 0.35), (x, 7.95, -3.95), (0, 0, -8 * (1 if x > 0 else -1)))])
    # A smile in thread, two rosy patches.
    p.stitches([(-1.6, 4.1, -5.05), (-0.8, 3.65, -5.2), (0, 3.5, -5.25), (0.8, 3.65, -5.2), (1.6, 4.1, -5.05)], width=0.22, color=INK, up=(0, 0, -1))
    for x in (-3.1, 3.1):
        p.cylinder(0.72, 0.16, at=(x, 4.6, -3.95), rot=(-84, -x * 12, 0), segments=14, bevel=0.05, color="FF9DB0")
    # A darned hole on its side.
    p.box((1.9, 1.7, 0.2), at=(-4.75, 5.4, 0.6), rot=(0, 82, 6), bevel=0.06, color=GOLD, look="fabric", material="Fabric")


@prop("bay_kraken_arm", file="cove")
def kraken_arm(p):
    """An arm that rises from the water at the origin, bows over the lane and ends 10.2 above a point 14 studs in front, where the
    swinging end hangs."""
    p.handmade = 0
    curve = _smooth([(0, -5.5, 0), (0, 4.0, 0.9), (0, 8.8, -1.6), (0, 11.6, -6.6), (0, 11.9, -11), (0, PENDULUM_AXLE + 0.1, -14)], 22)
    _striped(p, curve, np.linspace(1.5, 0.75, 22), 9)
    for i in (8, 13, 17):
        x, y, z = curve[i]
        p.button(0.42, at=(0.0, y - 1.05 + 0.02 * i, z - 0.35 + 0.045 * (i - 5)), rot=(150 + 3 * i, 0, 0), color=GOLD, parts=False)
    p.torus(0.75, 0.2, at=(0, PENDULUM_AXLE, -14), axis="z", segments=16, look="metallic", color=BRASS, parts=[rod(0.8, 0.5)])


@prop("bay_kraken_sock", file="cove")
def kraken_sock(p):
    """The swinging end: a stuffed sock on a rope, its foot sweeping the lane. Same size as the padded hammer of the kit."""
    p.handmade = 0
    p.cylinder(0.2, 6.6, at=(0, PENDULUM_AXLE - 3.4, 0), segments=8, color="E8CF9B", material="Fabric")
    for i, (y, r) in enumerate(((3.9, 0.62), (3.2, 0.74), (2.5, 0.86), (1.9, 0.95))):
        p.cylinder(r, 0.76, at=(0, y, 0), segments=16, bevel=0.12, look="fabric", material="Fabric", color=SOCK[i % 4])
    p.capsule(0.94, 2.5, at=(0, 1.16, 0), axis="x", look="fabric", material="Fabric", color=SOCK[0])
    for s in (1, -1):
        p.ball((0.72, 0.97, 0.97), at=(0.6 * s, 1.16, 0), detail=3, look="fabric", material="Fabric", color=SOCK[2], parts=[orb((0.7, 0.97, 0.97))])
        p.button(0.4, at=(0, 1.2, 0.93 * s), rot=(90 * s, 0, 0), color=GOLD, parts=[rod(0.4, 0.16)])
    p.solid("Box", "Wood", (1.0, 1.92, 1.6), at=(0, 1.16, 0))
    for x in (0.5, -0.5):
        p.solid("Cylinder", "Wood", (1.92, 1.6, 1.6), at=(x, 1.16, 0), rot=(0, 0, 90))


@prop("bay_kraken_bridge", file="cove")
def kraken_bridge(p):
    """An arm that lies flat on the water like a gangway: 0.56 wide, 12 long, its top at y = 0. One stuffed stripe after the other."""
    p.handmade = 0
    long, stripes = 12.0, 6
    for i in range(stripes):
        z = long * ((i + 0.5) / stripes - 0.5)
        p.box((0.62, 0.7, long / stripes), at=(0, -0.35, z), bevel=0.1, look="fabric", material="Fabric", color=SOCK[i % 4])
        if i % 2:
            p.button(0.34, at=(-0.31, -0.38, z), rot=(0, 0, 90), color=GOLD, parts=False)
    p.solid("Box", "Wood", (0.56, 0.7, long), at=(0, -0.35, 0))


@prop("bay_whirl", file="cove")
def whirl(p):
    """Rings of foam that turn around the kraken. Flat, radius 13."""
    p.handmade = 0
    spin = p.decor("Spin", (0, 0, 0), (0, -1, 0), period=16)
    for arm in range(3):
        turn = 120 * arm
        path = []
        for i in range(9):
            a = math.radians(turn + 17 * i)
            r = 7.2 + 0.72 * i
            path.append((r * math.cos(a), 0.05, r * math.sin(a)))
        p.tube(path, [0.12, 0.3, 0.42, 0.5, 0.5, 0.46, 0.4, 0.28, 0.1], color="EAFBFA", decor=spin,
               parts=[block((2.9, 0.2, (0.3, 0.55, 0.8, 0.95, 0.95, 0.85, 0.65, 0.35)[i]), tuple((np.array(path[i]) + np.array(path[i + 1])) / 2), (0, -(turn + 17 * (i + 0.5)) - 93 , 0)) for i in range(8)])


@prop("bay_drain", file="cove")
def drain(p):
    """The brass ring around the plughole and the dark below it. The floor is at y = 0."""
    p.torus(1.95, 0.2, at=(0, 0.0, 0), axis="y", segments=26, look="metallic", color=BRASS, parts=[rod(2.15, 0.12, (0, -0.14, 0))])
    p.cylinder(1.62, 0.1, at=(0, -0.6, 0), segments=22, color="26324A", bevel=0.02, parts=[rod(1.62, 0.1, (0, 0.5, 0))])


@prop("bay_foam", file="cove")
def foam(p):
    """A stroke of foam that lies flat on the porcelain, along Z. Several in a row show the way the water turns."""
    p.handmade = 0
    p.prism([(0.1 * math.sin(math.radians(a)) + 0.42 * math.cos(math.radians(a)), 1.25 * math.sin(math.radians(a))) for a in range(0, 360, 30)], 0.06, at=(0, 0.03, 0), axis="y",
            bevel=0.01, tint=True, color="8FD9EC", look="gloss", material="SmoothPlastic", parts=[block((0.7, 2.2, 0.05))])
