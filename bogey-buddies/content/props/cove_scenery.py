"""Scenery of Cannonball Cove: what bath-toy pirates would build a coast from. Feathers, corks, pipe cleaners, folded paper."""

import math

import numpy as np
from golfkit.props import prop
from golfkit.shading import BRASS, CORK, CREAM, INK, LEAF, RED, SKY, SUN, TIN, WOOD
from golfkit.shapes import block, limb, lump, orb, rod, star

from .cove_paper import facet
from .cove_ships import foot_parts, webbed_foot

CORAL, NAVY, LAGOON, SAND = "FF6B5A", "1E3A5F", "1FA6A0", "F2D49B"
PINK, LILAC = "FF9DB0", "B79BE8"


def _palm(p, lean, height, fronds, green, nuts=3):
    """A trunk of cork discs threaded on a bent wire, with a crown of dyed feathers."""
    steps = 7
    spine = [(lean * (i / steps) ** 1.8, height * i / steps, 0.25 * math.sin(i * 1.3)) for i in range(steps + 1)]
    for i in range(steps):
        a, b = np.array(spine[i]), np.array(spine[i + 1])
        middle = (a + b) / 2
        tip = -math.degrees(math.atan2(b[0] - a[0], b[1] - a[1]))
        r = 0.78 - 0.05 * i
        p.frustum(r * 0.86, r, height / steps * 0.98, at=tuple(middle), rot=(0, 0, tip), segments=10, bevel=0.1,
                  color=CORK if i % 2 else "C08A52", vary=0.04,
                  parts=[rod(r * 0.95, height / steps * 1.98, (0, -height / steps / 2, 0))] if i % 2 else (True if i == 6 else False))
    top = spine[-1]
    p.ball(0.62, at=top, color="8A5C35", detail=2)
    for k in range(fronds):
        turn = 360 * k / fronds + p.random.uniform(-9, 9)
        long = p.random.uniform(3.7, 4.6)
        drop = p.random.uniform(-14, 4)
        half = [(0.10, 0), (0.55, 0.5), (0.78, 1.3), (0.8, 2.2), (0.66, 3.1), (0.36, long - 0.45), (0, long)]
        outline = half + [(-x, y) for x, y in reversed(half[:-1])]
        shade = green if k % 2 else LEAF
        with p.group(at=(top[0], top[1] + 0.25, top[2]), rot=(0, turn, 0)):
            # Feathers lie flat and bow under their own weight.
            with p.group(rot=(drop, 0, 0)):
                p.sheet(outline, 0.16, rot=(-90, 0, 0), curl=0, color=shade, gradient=(shade, shade), cell=1.3,
                        warp=lambda q: q + np.stack([0 * q[:, 0], 0 * q[:, 0], -0.085 * q[:, 1] ** 2 - 0.22 * np.abs(q[:, 0])], 1),
                        material="Fabric", parts=False)
                for a, b, w in ((0, 2.2, 1.35), (2.05, long, 1.2)):
                    ya, yb = -0.075 * a * a, -0.075 * b * b
                    p.box((w, 0.16, math.hypot(b - a, yb - ya) + 0.1), at=(0, (ya + yb) / 2, -(a + b) / 2),
                          rot=(math.degrees(math.atan2(yb - ya, b - a)), 0, 0), color=shade, material="Fabric", mesh=False)
    for k in range(nuts):
        a = math.radians(360 * k / nuts + 40)
        p.ball(0.36, at=(top[0] + 0.62 * math.cos(a), top[1] - 0.35, top[2] + 0.62 * math.sin(a)), detail=2, color="8A5230", parts=True if k == 0 else False)


@prop("bay_palm_a", file="cove")
def palm_a(p):
    _palm(p, 1.7, 7.6, 7, "4FB85A")


@prop("bay_palm_b", file="cove")
def palm_b(p):
    _palm(p, -2.6, 6.2, 7, "3DA773")


@prop("bay_palm_c", file="cove")
def palm_c(p):
    _palm(p, 0.6, 4.2, 6, "5FC266", nuts=0)


@prop("bay_cork", file="cove")
def cork(p):
    """A wine cork afloat, with a little flag thread around it."""
    p.cylinder(0.55, 1.5, at=(0, 0.25, 0), axis="x", segments=16, bevel=0.1, color=CORK)
    p.torus(0.56, 0.09, at=(0.2, 0.25, 0), axis="x", color=SUN, parts=[rod(0.6, 0.2)])


@prop("bay_shell_a", file="cove")
def shell_a(p):
    """A scallop, propped up like a fan."""
    ribs = 7
    with p.group(rot=(-28, 0, 0)):
        for i in range(ribs):
            a = math.radians(-60 + 120 * i / (ribs - 1))
            r = 1.45 - 0.05 * abs(i - 3) ** 1.4
            c = PINK if i % 2 else "FFD2C4"
            p.capsule(0.3, r, at=(math.sin(a) * r * 0.55, 0.2 + math.cos(a) * r * 0.55, 0), rot=(0, 0, -math.degrees(a)),
                      color=c, gradient=(CORAL, c),
                      parts=[orb((0.32, r * 0.62, 0.3))])
        p.box((0.9, 0.42, 0.42), at=(0, 0.18, 0), bevel=0.12, color=CORAL)


@prop("bay_shell_b", file="cove")
def shell_b(p):
    """A spiral shell lying on its side: five beads, each smaller than the last."""
    x = -0.75
    for i, r in enumerate((0.72, 0.58, 0.44, 0.31, 0.19)):
        p.ball((r * 0.72, r, r), at=(x, r * 0.92, 0.05 * i), rot=(0, 0, -12), detail=3, color=CREAM if i % 2 else "F7B27A")
        x += r * 0.86
    p.ball((0.2, 0.42, 0.3), at=(-1.12, 0.62, -0.1), detail=2, color=CORAL)


@prop("bay_starfish", file="cove")
def starfish(p):
    points = star(1.25, 0.55, 5)
    p.prism(points, 0.36, at=(0, 0.2, 0), axis="y", bevel=0.14, tint=True, color="FF8A4C",
            parts=[block((0.62, 1.35, 0.34), (0.55 * math.sin(a), 0.55 * math.cos(a), 0), (0, 0, -math.degrees(a)))
                   for a in np.radians(range(0, 360, 72))])
    for a in np.radians(range(0, 360, 72)):
        p.ball(0.11, at=(0.62 * math.sin(a), 0.4, -0.62 * math.cos(a)), detail=1, color=CREAM, parts=False)


def _coral(p, arms, color, tip):
    """Pipe cleaners, twisted together and bent up."""
    for x, z, lean_x, lean_z, tall, r in arms:
        mid = (x + lean_x * 0.35, tall * 0.5, z + lean_z * 0.35)
        end = (x + lean_x, tall, z + lean_z)
        p.tube([(x * 0.3, -0.2, z * 0.3), (x, tall * 0.2, z), mid, end], r, color=color, look="fabric", material="Fabric",
               gradient=("C2484A" if color == CORAL else "8E6CC9", color))
        p.ball(r * 1.35, at=end, detail=2, color=tip, material="Fabric")


@prop("bay_coral_a", file="cove")
def coral_a(p):
    _coral(p, [(0, 0, 0.2, 0.1, 3.4, 0.27), (0.6, 0.1, 1.1, 0.2, 2.5, 0.24), (-0.6, 0, -1.2, 0.1, 2.8, 0.24),
               (0.1, 0.5, 0.5, 1.0, 1.9, 0.22)], CORAL, "FFC0A8")


@prop("bay_coral_b", file="cove")
def coral_b(p):
    _coral(p, [(0.2, 0, 0.6, 0, 2.2, 0.3), (-0.5, 0.2, -0.8, 0.3, 1.7, 0.28), (0, -0.4, 0.1, -0.8, 1.3, 0.26)], LILAC, "E7DBFF")


@prop("bay_buoy", file="cove")
def buoy(p):
    """Two halves of a fishing float with a bell lamp; it rocks on the water."""
    rock = p.decor("Swing", (0, 0, 0), (0.6, 0, 0.8), period=3.6, amount=0.12)
    with p.group(decor=rock):
        p.lathe([(0.3, -0.7), (1.35, -0.25), (1.6, 0.3), (1.62, 0.55)], color=CREAM, segments=18, parts=[rod(1.55, 0.9, (0, 0.05, 0))])
        p.lathe([(1.62, 0.55), (1.6, 0.8), (1.25, 1.35), (0.5, 1.7), (0.3, 1.75)], color=CORAL, segments=18, smooth=False,
                parts=[rod(1.55, 0.55, (0, 0.8, 0)), rod(1.05, 0.5, (0, 1.3, 0))])
        p.cylinder(0.2, 1.7, foot=(0, 1.6, 0), segments=10, color=WOOD)
        p.ball(0.42, at=(0, 3.45, 0), detail=3, look="neon", color=SUN)
        p.torus(1.62, 0.13, at=(0, 0.55, 0), axis="y", color=NAVY, segments=18, parts=[rod(1.68, 0.18)])


@prop("bay_paper_boat", file="cove")
def paper_boat(p):
    """Folded from a treasure map."""
    rock = p.decor("Swing", (0, 0, 0), (0.9, 0, 0.3), period=4.4, amount=0.1)
    with p.group(decor=rock):
        for s in (1, -1):
            p.facets([(-2.3, 1.35, 0), (2.3, 1.35, 0), (1.3, -0.2, 0), (-1.3, -0.2, 0), (0.95, 0.9, 0.85 * s), (-0.95, 0.9, 0.85 * s),
                      (0.8, -0.2, 0.55 * s), (-0.8, -0.2, 0.55 * s)], color=CREAM if s > 0 else "E9DCC0", tint=True,
                     parts=[block((2.4, 1.1, 0.25), (0, 0.35, 0.6 * s), (18 * s, 0, 0)),
                            *facet([(1.1, 0.9, 0.6 * s), (2.3, 1.35, 0), (1.1, -0.2, 0.4 * s)], 0.2),
                            *facet([(-1.1, 0.9, 0.6 * s), (-2.3, 1.35, 0), (-1.1, -0.2, 0.4 * s)], 0.2)])
        p.facets([(-1.25, 0.5, 0), (1.25, 0.5, 0), (0, 2.7, 0), (0, 0.7, 0.4), (0, 0.7, -0.4)], color="FFF7E6",
                 parts=[*facet([(-1.25, 0.5, 0), (1.25, 0.5, 0), (0, 2.7, 0)], 0.25)])
        p.sheet([(0, 0), (0, 0.6), (0.95, 0.3)], 0.1, at=(0, 2.6, 0), color=CORAL, parts=[block((0.7, 0.4, 0.1), (0.35, 0.3, 0))])


@prop("bay_shark", file="cove")
def shark(p):
    """A shark of folded blue paper that has read the wrong instructions: all fin, big grin."""
    p.facets([(0, 0.55, -2.7), (1.0, 0.1, -0.9), (-1.0, 0.1, -0.9), (0, 1.0, -0.6), (0, 0.4, 2.0), (0.7, -0.4, -0.4), (-0.7, -0.4, -0.4),
              (0.35, -0.4, 1.2), (-0.35, -0.4, 1.2)], color="5C93BD", gradient=("CFE4F0", "4C86B4"),
             parts=[*(one for s in (1, -1) for nose, tail in (((0, 0.55, -2.7), (0, 1.0, -0.6)), ((0, 1.0, -0.6), (0, 0.4, 2.0)))
                      for one in facet([nose, tail, (s, 0.05, -0.9)], 0.22)), block((1.5, 0.4, 2.0), (0, 0.0, -0.7), color="E3EEF5")])
    p.facets([(0, 0.8, -0.9), (0, 0.8, 0.75), (0, 2.45, 0.95), (0.2, 0.8, 0), (-0.2, 0.8, 0)], color="4C86B4",
             parts=[*facet([(0, 0.6, -0.9), (0, 0.6, 0.75), (0, 2.45, 0.95)], 0.22)])
    p.facets([(0, 0.35, 1.8), (0, 1.55, 2.9), (0, -0.35, 2.75), (0.12, 0.4, 2.2), (-0.12, 0.4, 2.2)], color="4C86B4",
             parts=[*facet([(0, 0.35, 1.7), (0, 1.55, 2.9), (0, -0.35, 2.75)], 0.2)])
    for _ in p.mirror("x"):
        p.button(0.2, at=(0.66, 0.62, -1.35), rot=(-20, 0, -62), color="FFFFFF", parts=[orb(0.18)])
        p.facets([(0.7, 0.1, -0.6), (0.7, 0.1, 0.5), (1.9, -0.25, 0.6), (0.8, 0.0, 0.1)], color="5C93BD",
                 parts=[*facet([(0.6, 0.1, -0.6), (0.6, 0.1, 0.5), (1.9, -0.25, 0.6)], 0.16)])
    for i in range(5):
        p.cone(0.13, 0.26, at=(-0.44 + 0.22 * i, 0.1, -1.95 + 0.35 * abs(i - 2)), rot=(180, 0, 0), color="FFFFFF", parts=False)


@prop("bay_crab", file="cove")
def crab(p):
    """A crab with pliers for claws. He repairs everything, usually twice."""
    p.blob([lump((0, 0.95, 0), (1.15, 0.72, 0.85)), lump((0, 0.75, -0.2), (0.95, 0.5, 0.75))], color="F0523F", triangles=420,
           gradient=("C73B35", "FF7A5E"))
    wave = p.decor("Swing", (1.0, 1.0, -0.3), (0, 0.3, 1), period=2.4, amount=0.35)
    for s, decor in ((1, wave), (-1, 0)):
        with p.group(decor=decor):
            p.tube([(0.95 * s, 1.0, -0.2), (1.65 * s, 1.2, -0.5), (1.85 * s, 1.75, -0.7)], 0.17, color="F0523F",
                   parts=[block((0.9, 0.3, 0.3), (1.35 * s, 1.15, -0.4), (0, 0, 25 * s)), block((0.3, 0.8, 0.3), (1.8 * s, 1.6, -0.65))])
            for k in (-1, 1):
                p.box((0.28, 1.0, 0.24), at=((1.9 + 0.24 * k) * s, 2.3, -0.7), rot=(0, 0, -16 * k * s), bevel=0.08, look="metallic", color=TIN)
            p.cylinder(0.2, 0.36, at=(1.88 * s, 1.95, -0.7), axis="z", segments=10, look="metallic", color=BRASS)
        for k in range(3):
            p.tube([(0.8 * s, 0.6, -0.4 + 0.45 * k), (1.45 * s, 0.75, -0.45 + 0.6 * k), (1.65 * s, 0, -0.5 + 0.7 * k)], 0.12, color="D9453A",
                   parts=False)
        for k in (-0.5, 1.0):
            p.box((1.1, 0.2, 0.2), at=(1.35 * s, 0.32, -0.3 + 0.7 * k), rot=(0, 0, -38 * s), color="D9453A", mesh=False)
        p.cylinder(0.08, 0.5, foot=(0.32 * s, 1.5, -0.45), segments=6, color="F0523F")
        p.ball(0.24, at=(0.32 * s, 2.05, -0.5), detail=2, color="FFFFFF")
        p.ball(0.11, at=(0.34 * s, 2.07, -0.7), detail=1, color=INK)


@prop("bay_sandcastle", file="cove")
def sandcastle(p):
    """Three buckets of sand, a shell door and a paper flag."""
    for x, z, r, tall in ((0, 0.2, 1.35, 2.5), (-1.75, 0.5, 0.95, 1.7), (1.7, 0.3, 1.0, 1.9)):
        p.frustum(r * 1.12, r * 0.86, tall, foot=(x, -0.15, z), segments=16, bevel=0.12, color=SAND, gradient=("D9AE6C", "FBE6B8"),
                  material="Sand")
        for k in range(4):
            a = math.radians(90 * k + 45)
            p.box((0.42, 0.42, 0.42), at=(x + r * 0.6 * math.cos(a), tall - 0.02, z + r * 0.6 * math.sin(a)), rot=(0, 45 - 90 * k, 0),
                  bevel=0.08, color="FBE6B8", material="Sand", parts=(True if r > 1.2 else False))
    p.prism([(-0.45, 0), (0.45, 0), (0.45, 0.7), (0.2, 1.05), (-0.2, 1.05), (-0.45, 0.7)], 0.3, at=(0, 0.5, -1.22), color="8A5C35",
            parts=[block((0.9, 1.0, 0.3), (0, 0, 0))])
    p.cylinder(0.09, 1.7, foot=(0, 2.3, 0.2), segments=8, color=WOOD)
    p.sheet([(0, 0), (0, 0.85), (1.3, 0.42)], 0.12, at=(0.05, 3.1, 0.2), wave=(0.1, 0.8), tint=True, color=CORAL,
            parts=[block((0.95, 0.55, 0.12), (0.48, 0.42, 0))])


@prop("bay_gull", file="cove")
def gull(p):
    """A sock-white seagull on a mooring post. It has seen your last shot."""
    p.cylinder(0.62, 4.6, foot=(0, -1.6, 0), segments=12, color="D9A46A", look="timber", material="Wood")
    p.torus(0.66, 0.16, at=(0, 2.1, 0), axis="y", color=CREAM, parts=[rod(0.72, 0.42)])
    p.torus(0.66, 0.16, at=(0, 1.82, 0), axis="y", color=CREAM, parts=False)
    nod = p.decor("Swing", (0, 4.2, 0), (0, 1, 0), period=5, amount=0.5)
    p.blob([lump((0, 3.9, 0.1), (0.72, 0.68, 1.05)), limb((0, 3.95, 0.7), (0, 4.2, 1.6), 0.36, 0.16)], color="FFFFFF", gradient=("DCE6EE", "FFFFFF"),
           triangles=420)
    for s in (1, -1):
        p.ball((0.18, 0.42, 0.95), at=(0.68 * s, 3.98, 0.35), rot=(-12, 0, 0), detail=3, color="9FB3C4")
        p.cylinder(0.08, 0.5, foot=(0.25 * s, 2.95, 0.05), segments=6, color="FF9A3D", parts=False)
    with p.group(decor=nod):
        p.ball(0.52, at=(0, 4.75, -0.65), detail=3, color="FFFFFF")
        p.cone(0.2, 0.75, at=(0, 4.66, -1.4), rot=(-90, 0, 0), color="FF9A3D", parts=[block((0.3, 0.7, 0.26))])
        for s in (1, -1):
            p.ball(0.1, at=(0.3 * s, 4.88, -1.04), detail=1, color=INK)
            p.box((0.3, 0.09, 0.12), at=(0.3 * s, 5.05, -1.02), rot=(0, 0, -18 * s), bevel=0.03, color=INK, parts=False)


@prop("bay_mail", file="cove")
def mail(p):
    """A small bottle with a letter in it."""
    with p.group(rot=(0, 0, 0)):
        p.lathe([(0.1, 0), (0.62, 0.05), (0.68, 0.4), (0.68, 1.5), (0.5, 1.9), (0.26, 2.15), (0.26, 2.6), (0.32, 2.62)], at=(-1.2, 0.5, 0), rot=(0, 0, -82),
                look="glass", color="9FE0D0", segments=16, parts=[rod(0.66, 1.6, (0, 0.8, 0)), rod(0.3, 1.0, (0, 2.1, 0))])
        p.cylinder(0.26, 1.2, at=(-0.25, 0.62, 0), axis="x", rot=(0, 0, 8), segments=12, color="FFF3D2")
        p.torus(0.27, 0.08, at=(-0.25, 0.62, 0), axis="x", color=RED, parts=[rod(0.3, 0.14)])
        p.cylinder(0.27, 0.55, at=(1.5, 0.88, 0), axis="x", rot=(0, 0, 8), segments=12, color=CORK)


@prop("bay_driftwood", file="cove")
def driftwood(p):
    p.tube([(-2.4, 0.25, 0.2), (-0.9, 0.42, -0.15), (0.8, 0.36, 0.1), (2.3, 0.75, -0.3)], [0.34, 0.46, 0.4, 0.22], color="EBCDA4", look="timber",
           material="Wood")
    p.tube([(-0.4, 0.5, 0), (-0.7, 1.15, 0.5), (-1.3, 1.6, 0.8)], [0.24, 0.2, 0.13], color="DDBB90", look="timber", material="Wood")


@prop("bay_mooring", file="cove")
def mooring(p):
    """Three pegs lashed together with rope: the end of every pier."""
    for x, z, tall in ((-0.45, 0.2, 3.6), (0.5, 0.25, 3.0), (0.05, -0.5, 4.2)):
        p.cylinder(0.46, tall + 2, foot=(x, -2, z), segments=12, bevel=0.14, color="DDA766", look="timber", material="Wood", vary=0.04)
        p.cylinder(0.5, 0.3, at=(x, tall - 0.12, z), segments=12, bevel=0.08, color=CREAM)
    for y in (1.2, 1.55, 1.9):
        p.torus(1.02, 0.18, at=(0, y, 0), axis="y", segments=16, color="E8CF9B", parts=([rod(1.12, 0.9)] if y == 1.55 else False))


@prop("bay_wave", file="cove")
def wave(p):
    """A crest of foam rolling in: paper curls."""
    drift = p.decor("Slide", (0, 0, 0), (0, 0.25, 0.9), period=5)
    with p.group(decor=drift):
        for x, s in ((-1.7, 0.8), (0, 1.0), (1.7, 0.75)):
            p.torus(0.5 * s, 0.17 * s, at=(x, 0.28 * s, 0), axis="z", color="F4FCFB", segments=14, parts=[rod(0.6 * s, 0.4)])
            p.ball((1.0 * s, 0.26, 0.4), at=(x + 0.4, 0.02, 0.1), detail=2, color="D7F3EF")


@prop("bay_steps", file="cove")
def steps(p):
    """Four prints of the captain's feet on the felt, 9 long along Z. The ball rolls over them unhindered."""
    p.handmade = 0
    for i in range(4):
        side = 0.75 if i % 2 else -0.75
        with p.group(at=(side, 0.02, 3.9 - 2.6 * i), rot=(0, -9 * (1 if side > 0 else -1), 0)):
            p.prism(webbed_foot(0.62), 0.05, at=(0, 0, 0), rot=(-90, 0, 0), bevel=0, color="0B6B60", material="Fabric", parts=foot_parts(0.62, 0.05))
