"""Ships and shore heroes of Cannonball Cove: the bottle, the clothes-peg pirate ship and its pieces, the wreck, the treasure,
the lighthouse of thread reels and the duck captain."""

import math

import numpy as np
import shapely
import shapely.affinity
from golfkit.props import prop
from golfkit.shading import BRASS, CORK, CREAM, INK, RED, SUN, TIN, WOOD
from golfkit.shapes import block, heart, limb, lump, orb, rod, rounded, star, triangle

from .cove_paper import facet

CORAL, NAVY, LAGOON, SAND, PLANK = "FF6B5A", "1E3A5F", "1FA6A0", "F2D49B", "D9A066"
GOLD, DUCK = "FFC83D", "FFD23F"
STRING = "E8CF9B"


def _peg(p, at, rot=(0, 0, 0), size=1.0, color=PLANK):
    """A clothes-peg: two prongs and a wire spring. Hangs down from `at`."""
    with p.group(at=at, rot=rot, scale=size):
        for s in (1, -1):
            p.box((0.42, 2.0, 0.26), at=(0, -0.6, 0.17 * s), rot=(5 * s, 0, 0), bevel=0.06, color=color, look="timber", material="Wood")
        p.cylinder(0.16, 0.56, at=(0, -0.35, 0), axis="x", segments=8, look="metallic", color=TIN, parts=False)


def webbed_foot(size=1.0):
    """The mark of the bath pirates, one shape: three round toes with the web hanging between them, and a short heel. 3 wide."""
    toes = [(1.75 * math.sin(math.radians(a)), 1.75 * math.cos(math.radians(a)) - 1.0) for a in (-42, 0, 42)]
    heel = (0, -1.25)
    shape = shapely.union_all([shapely.LineString([heel, toe]).buffer(0.17) for toe in toes] + [shapely.Point(toe).buffer(0.33) for toe in toes])
    web = shapely.Polygon([heel, *toes])
    for a, b in zip(toes, toes[1:]):  # the web is scalloped between two toes
        middle = ((a[0] + b[0]) * 0.55, (a[1] + b[1]) / 2 + 0.36)
        web = web.difference(shapely.Point(middle).buffer(0.44))
    foot = shape.union(web).union(shapely.Point(heel).buffer(0.3)).buffer(0.08).buffer(-0.08).simplify(0.015)
    return shapely.affinity.scale(foot, size, size, origin=(0, 0))


def foot_parts(size=1.0, deep=0.14):
    """The same for the version without art: two webs as triangles, three round toes, a heel."""
    toes = [(1.75 * size * math.sin(math.radians(a)), (1.75 * math.cos(math.radians(a)) - 1.0) * size) for a in (-42, 0, 42)]
    heel = (0, -1.35 * size)
    webs = [part for a, b in zip(toes, toes[1:]) for part in triangle([heel, b, a], deep)]
    return [*webs, *(rod(0.42 * size, deep, (x, y, 0), (90, 0, 0)) for x, y in toes)]


def _sail(p, width, height, at, color, belly=1.0, patch=None):
    """Cloth that hangs from `at` and is blown towards the front."""
    w, h = width / 2, height
    p.sheet([(-w * 0.94, 0), (w * 0.94, 0), (w, -h), (w * 0.5, -h * 0.94), (0, -h * 0.92), (-w * 0.5, -h * 0.94), (-w, -h)], 0.18, at=at, color=color,
            gradient=("E2CFA6" if color == CREAM else color, color), look="fabric", material="Fabric", cell=0.8,
            warp=lambda q: q + np.stack([0 * q[:, 0], 0 * q[:, 0], -belly * np.sin(np.pi * np.clip(-q[:, 1] / h, 0, 1) * 0.86) * (1 - 0.45 * (q[:, 0] / w) ** 2)], 1),
            parts=[block((width * 0.95, h * 0.52, 0.18), (0, -h * 0.25, -belly * 0.5), (math.degrees(math.atan2(belly, h * 0.5)), 0, 0)),
                   block((width, h * 0.5, 0.18), (0, -h * 0.73, -belly * 0.75), (-math.degrees(math.atan2(belly * 0.5, h * 0.5)), 0, 0))])
    if patch:
        x, y, tone = patch
        p.box((width * 0.2, width * 0.18, 0.12), at=(at[0] + x * w, at[1] - y * h, at[2] - belly * 0.98 - 0.1), rot=(0, 0, 9), bevel=0.04, color=tone, material="Fabric")


@prop("bay_bottle", file="cove")
def bottle(p):
    """A green bottle as long as a bus, half sunk in the sand. The lane runs through it along z; the ball enters at +Z."""
    p.handmade = 0
    glass = dict(look="clear", color="BDF6DF")
    # Seen from its bottom: z = 11 studs in front of the middle, the lips of the neck 17 behind it.
    body = [(3.5, -10.4), (6.1, -10.6), (6.75, -9.6), (6.8, -4), (6.8, 5.4), (6.2, 8.2), (4.6, 10.4), (3.75, 12), (3.6, 16.4)]
    inside = [(3.35, 16.4), (3.45, 12), (4.35, 10.2), (5.9, 8), (6.5, 5.4), (6.5, -9.4), (6.0, -10.2), (3.5, -10.2)]
    p.lathe([*body, *inside, body[0]], at=(0, 2.0, 0), axis="z", segments=40, bevel=0,
            parts=[rod(6.75, 16.6, (0, -2.0, 0)), rod(5.0, 3.6, (0, 8.1, 0)), rod(3.6, 6.4, (0, 13.1, 0))], **glass)
    p.torus(3.85, 0.55, at=(0, 2.0, 16.3), axis="z", segments=30, look="gloss", color="5FBF9C", parts=False)
    for i in range(7):  # the lip once more for the part version: seven glass beads over the way in
        a = math.radians(180 * i / 6)
        p.box((2.2, 0.95, 1.0), at=(3.9 * math.cos(a), 2.0 + 3.9 * math.sin(a), 16.3), rot=(0, 0, math.degrees(a) + 90), color="5FBF9C", material="Glass", mesh=False)
    # A paper label around the belly, with a picture instead of words: an anchor and three stars.
    p.sheet(rounded(8.5, 6.6, 0.5), 0.12, at=(0, 2.0, -1.5), rot=(-90, 0, 0), color=CREAM, cell=0.7,
            warp=lambda q: np.stack([6.95 * np.sin(q[:, 0] / 6.95), q[:, 1], 6.92 * np.cos(q[:, 0] / 6.95) + q[:, 2]], 1),
            parts=[block((3.0, 6.6, 0.14), (0, 0, 6.88)), block((2.9, 6.6, 0.14), (2.88, 0, 6.3), (0, 24.5, 0)), block((2.9, 6.6, 0.14), (-2.88, 0, 6.3), (0, -24.5, 0))])
    p.torus(0.5, 0.16, at=(0, 9.05, 0.3), axis="y", color=NAVY, parts=[rod(0.62, 0.2)])
    p.box((0.4, 0.2, 2.7), at=(0, 9.05, -1.5), bevel=0.06, color=NAVY)
    p.box((1.6, 0.2, 0.38), at=(0, 9.05, -0.7), bevel=0.06, color=NAVY)
    for s in (1, -1):
        p.box((1.3, 0.2, 0.4), at=(0.62 * s, 9.0, -2.6), rot=(0, 32 * s, 0), bevel=0.06, color=NAVY)


@prop("bay_big_cork", file="cove")
def big_cork(p):
    """The cork of the big bottle stands crooked in the sand. On its string hangs the message, and it is a short one: a heart."""
    with p.group(at=(0, -0.45, 0), rot=(5, 0, 7)):
        p.frustum(2.45, 2.95, 5.6, at=(0, 2.8, 0), segments=28, bevel=0.3, color=CORK)
        for i in range(34):  # the dark grains, without which it is a loaf of bread
            a, y = math.tau * (i * 0.618 % 1), 0.7 + 4.4 * ((i + 0.5) / 34)
            if 3.0 < y < 3.9:
                continue  # the string runs here
            r, long = 2.45 + 0.5 * y / 5.6, 0.16 + 0.3 * (i * 0.41 % 1)
            p.ball((long, 0.09, 0.06), at=(r * math.sin(a), y, -r * math.cos(a)), rot=(0, -math.degrees(a), 0), detail=1, color="96683B", parts=False)
        for x, z, r in ((1.2, 0.9, 0.3), (-1.3, 0.5, 0.22), (0.4, -1.3, 0.26), (-0.7, -0.9, 0.3), (-0.3, 1.5, 0.2)):
            p.ball((r, 0.05, 0.5 * r), at=(x, 5.6, z), rot=(0, 70 * x, 0), detail=1, color="96683B", parts=False)
        for y in (3.25, 3.65):
            p.torus(2.5 + 0.09 * y, 0.17, at=(0, y, 0), segments=28, color=STRING, parts=[rod(2.86, 0.62)] if y > 3.5 else False)
        with p.group(at=(0.35, 3.3, -2.95), rot=(-10, 6, -8)):
            p.tube([(0, 0.35, 0.1), (-0.25, 0.05, -0.12), (0, -0.35, -0.1), (0.25, 0.05, -0.12), (0, 0.35, 0.1)], 0.09, color=STRING, parts=False)
            p.sheet(rounded(2.5, 2.1, 0.3), 0.14, at=(0, -1.35, -0.06), color=CREAM, curl=8, cell=0.5, parts=[block((2.5, 2.1, 0.14))])
            p.prism(heart(0.68), 0.12, at=(0, -1.4, -0.18), bevel=0.04, color=CORAL, parts=[block((0.68, 0.68, 0.1), (0, -0.02, 0), (0, 0, 45)), rod(0.34, 0.1, (0.24, 0.22, 0), (90, 0, 0)), rod(0.34, 0.1, (-0.24, 0.22, 0), (90, 0, 0))])


@prop("bay_ship", file="cove")
def ship(p):
    """The ship from the bottle: a cork hull, matchstick masts, paper sails. 7 long, bow at the front. Also a fine sight far
    out at sea when it is scaled up."""
    p.blob([lump((0, 0.75, 0.6), (1.35, 0.85, 2.5)), limb((0, 1.0, -1.2), (0, 1.35, -3.1), 0.8, 0.3)], melt=0.5, color="B9783F", gradient=("7A4A28", "D09355"),
           triangles=520, parts=[block((2.3, 1.2, 3.8), (0, 0.8, 0.9)), *facet([(1.15, 1.4, -1.0), (-1.15, 1.4, -1.0), (0, 1.5, -3.3)], 0.35),
                                 *facet([(1.1, 1.4, -1.0), (0.4, 0.2, -1.0), (0, 1.5, -3.2)], 0.25), *facet([(-1.1, 1.4, -1.0), (-0.4, 0.2, -1.0), (0, 1.5, -3.2)], 0.25)])
    p.box((2.5, 0.26, 4.2), at=(0, 1.55, 0.85), bevel=0.1, color=CREAM)
    p.box((2.2, 1.0, 1.4), at=(0, 2.05, 2.3), bevel=0.14, taper=1.1, color=CORAL)
    for x in (-0.6, 0.6):
        p.box((0.5, 0.42, 0.14), at=(x, 2.15, 3.05), bevel=0.04, color=GOLD, look="neon")
    for z, tall in ((-0.9, 5.4), (1.2, 6.4)):
        p.cylinder(0.13, tall - 1.4, foot=(0, 1.4, z), segments=8, color=WOOD)
        for y, w, h in ((tall - 0.35, 1.9, 1.35), (tall - 1.95, 2.7, 1.7)):
            p.cylinder(0.09, w + 0.4, at=(0, y, z - 0.05), axis="x", segments=6, color=WOOD, parts=False)
            p.sheet([(-w / 2 * 0.86, 0), (w / 2 * 0.86, 0), (w / 2, -h), (-w / 2, -h)], 0.1, at=(0, y - 0.05, z - 0.15), color=CREAM, cell=0.6,
                    warp=lambda q, w=w, h=h: q + np.stack([0 * q[:, 0], 0 * q[:, 0], -0.45 * np.sin(np.clip(-q[:, 1] / h, 0, 1) * 2.8)], 1),
                    material="Fabric", parts=[block((w * 0.93, h, 0.14), (0, -h / 2, -0.3))])
    p.sheet([(0, 0), (0, 0.55), (0.95, 0.28)], 0.1, at=(0, 6.0, 1.2), color=CORAL, parts=[block((0.8, 0.42, 0.1), (0.4, 0.28, 0))])
    p.cylinder(0.1, 1.9, at=(0, 1.75, -3.5), rot=(-72, 0, 0), segments=6, color=WOOD)


@prop("bay_mast", file="cove")
def mast(p):
    """A mast of the big ship: a broom handle, two sails held by clothes-pegs, a thread reel as crow's nest."""
    p.cylinder(0.48, 21, foot=(0, -0.3, 0), segments=14, color=PLANK, look="timber", material="Wood")
    for y, w, h in ((17.4, 7.6, 4.4), (12.4, 10.4, 5.2)):
        p.cylinder(0.28, w + 1.6, at=(0, y + 0.25, -0.5), axis="x", segments=10, bevel=0.1, color="B5793E", material="Wood")
        _sail(p, w, h, (0, y, -0.62), CREAM, belly=1.25)
        for x in (-0.38, 0.38):
            _peg(p, (x * w, y + 0.75, -0.55), size=0.85, color=RED if x < 0 else SUN)
    # Skull and bones would be rude; the pirates fly a duck's foot.
    p.sheet(webbed_foot(1.25), 0.14, at=(0, 9.7, -1.95), color=NAVY, cell=0.5, warp=lambda q: q + np.stack([0 * q[:, 0], 0 * q[:, 0], 0.021 * q[:, 0] ** 2], 1), parts=foot_parts(1.25))
    p.lathe([(0.7, 18.3), (1.35, 18.3), (1.35, 18.7), (0.95, 18.85), (0.95, 19.6), (1.35, 19.75), (1.35, 20.15), (0.7, 20.15)], segments=18, color=CORAL,
            parts=[rod(1.35, 0.4, (0, 18.5, 0)), rod(0.95, 1.1, (0, 19.2, 0)), rod(1.35, 0.4, (0, 19.95, 0))])
    p.sheet([(0, 0), (0, 1.4), (3.4, 0.7)], 0.14, at=(0.1, 20.3, 0), wave=(0.25, 1.6), color=RED, parts=[block((1.8, 1.1, 0.14), (0.9, 0.7, 0)), block((1.3, 0.6, 0.14), (2.4, 0.7, 0.08), (0, 8, 0))])


@prop("bay_hull", file="cove")
def hull(p):
    """The belly of the big ship, 46 long along X with its bow at -X, hanging below a deck at y = 0."""
    p.handmade = 0
    top = [(-24, 0), (-17.6, 8.2), (18, 8.2), (22.2, 5.6), (22.2, -5.6), (18, -8.2), (-17.6, -8.2)]
    layers = (("D09A58", 1.0, -0.95, 1.2), (CREAM, 0.985, -1.85, 0.6), (NAVY, 0.95, -3.1, 1.9), ("17304F", 0.86, -4.7, 1.4))
    for color, grow, y, deep in layers:
        p.prism([(x * grow, z * (grow if y > -3 else grow * 0.94)) for x, z in top], deep, at=(0, y, 0), axis="y", bevel=0.14, color=color,
                look="painted" if color == CREAM else "planks", grain="x", material="WoodPlanks" if color != CREAM else "Wood",
                parts=[block((35.6 * grow, 16.4 * grow, deep), (0.2 * grow, 0, 0)), block((4.4 * grow, 11.4 * grow, deep), (20 * grow, 0, 0)),
                       *facetless(grow, deep)])
    for z, turn in ((-8.05, 0), (8.05, 180)):
        for x in (-12, 0, 12) if z < 0 else (-12, 12):
            p.box((2.4, 1.8, 0.4), at=(x, -2.6, z), bevel=0.1, color=GOLD)
            p.box((1.7, 1.15, 0.5), at=(x, -2.6, z), bevel=0.05, color=INK)
    # Bowsprit: a pencil, sharpened.
    with p.group(at=(-23.4, 0.5, 0), rot=(0, 0, 68)):
        p.cylinder(0.62, 7, foot=(0, -1.6, 0), segments=8, color=SUN, bevel=0.05)
        p.cone(0.62, 1.5, foot=(0, 5.4, 0), color="F6D7A8")
        p.cone(0.24, 0.6, foot=(0, 6.35, 0), color=INK)


def facetless(grow, deep):
    """The pointed bow of a hull layer as two wedges lying on their side."""
    from golfkit.shapes import triangle

    return triangle([(-17.6 * grow, 8.2 * grow), (-17.6 * grow, -8.2 * grow), (-24 * grow, 0)], deep)


@prop("bay_stern", file="cove")
def stern(p):
    """The captain's cabin at the stern, 7 wide: a match box with windows and a lantern. Its front looks along the ship."""
    p.box((8.4, 5.0, 4.6), foot=(0, 0, 0), bevel=0.3, taper=1.08, color=CORAL, gradient=("C94B43", CORAL), look="planks", grain="x", material="WoodPlanks")
    p.box((9.6, 0.5, 5.6), at=(0, 5.2, 0), bevel=0.14, color=CREAM)
    for x in (-2.5, 0, 2.5):
        p.box((1.6, 2.0, 0.3), at=(x, 2.9, -2.42), bevel=0.1, color=CREAM)
        p.box((1.1, 1.5, 0.4), at=(x, 2.9, -2.45), bevel=0.05, look="neon", color="FFD98A")
    for x in (-4.4, -1.5, 1.5, 4.4):
        p.cylinder(0.22, 1.3, foot=(x, 5.4, -2.5), segments=10, color=PLANK, parts=True if abs(x) > 2 else False)
    p.box((9.4, 0.32, 0.4), at=(0, 6.75, -2.5), bevel=0.1, color=PLANK)
    p.cylinder(0.2, 3.4, foot=(0, 5.4, 1.4), segments=8, color=BRASS, look="metallic")
    p.ball(0.75, at=(0, 9.1, 1.4), detail=3, look="neon", color="FFE08A")
    p.cone(0.95, 0.8, foot=(0, 9.55, 1.4), color=NAVY)


@prop("bay_wreck", file="cove")
def wreck(p):
    """Half a ship that met a sandbank: ribs of clothes-pegs, a tilted mast with a torn sail. Leans to +X."""
    p.box((1.0, 1.1, 13), at=(0, 0.4, 0), rot=(4, 0, 0), bevel=0.2, color="A9743F", look="timber", material="Wood")
    for i, z in enumerate((-4.8, -2.4, 0, 2.4, 4.8)):
        tall = (3.0, 4.0, 4.4, 3.4, 4.6)[i]
        for s in (1, -1):
            short = tall * (0.75 if (i + s) % 3 == 0 else 1)
            for size, at, tilt in (((2.6, 0.6, 0.6), (1.3 * s, 0.75, z), 14 * s), ((0.62, short, 0.6), (2.75 * s, short / 2 + 0.5, z), -7 * s)):
                p.box(size, at=at, rot=(0, 0, tilt), bevel=0.16, color=PLANK, look="timber", grain="x" if size[0] > 1 else "y", material="Wood")
    for s, y, z, long in ((1, 1.5, 0.4, 10.4), (1, 2.7, 1.4, 7.4), (-1, 1.5, -1.2, 7.6), (-1, 2.6, 2.6, 5)):
        p.box((0.3, 0.9, long), at=((2.75 if y < 2 else 3.1) * s, y, z), rot=(0, 0, -9 * s), bevel=0.08, color="8C5A33", look="planks", grain="z", material="WoodPlanks")
    with p.group(at=(0, 0.6, 1.0), rot=(6, 0, -17)):
        p.cylinder(0.42, 12, foot=(0, 0, 0), segments=12, color=PLANK, look="timber", material="Wood")
        p.cylinder(0.24, 7, at=(0, 10, -0.4), axis="x", rot=(0, 0, 7), segments=8, color="B5793E")
        _sail(p, 5.4, 5.0, (0, 9.8, -0.5), "F0E2C4", belly=0.8, patch=(-0.3, 0.45, LAGOON))
        for x in (-2.0, 2.0):
            _peg(p, (x, 10.5, -0.4), size=0.8, color=RED)


@prop("bay_peg", file="cove")
def peg(p):
    """A giant clothes-peg, stuck in the sand like a tent pole. 5 high."""
    for s in (1, -1):
        p.box((1.0, 5.2, 0.62), foot=(0, -0.4, 0.42 * s), rot=(4.5 * s, 0, 0), bevel=0.14, tint=True, color=PLANK, material="Wood")
    p.cylinder(0.42, 1.4, at=(0, 3.1, 0), axis="x", segments=14, look="metallic", color=TIN)
    p.tube([(0.62, 3.1, 0), (0.62, 4.2, 0.9), (-0.62, 4.2, 0.9), (-0.62, 3.1, 0)], 0.1, look="metallic", color=TIN, parts=False)


@prop("bay_ruler", file="cove")
def ruler(p):
    """A wooden ruler that lies between two decks as a bridge, a little narrower than the ball: 0.7 wide, 13 long, its top at y = 0."""
    p.handmade = 0
    long = 13.0
    p.box((0.7, 0.36, long), at=(0, -0.18, 0), bevel=0.05, color="F0C987", look="timber", grain="z", material="Wood")
    for x in (0.38, -0.38):
        p.box((0.08, 0.3, long - 0.3), at=(x, -0.19, 0), bevel=0.02, look="metallic", color=BRASS, parts=[block((0.08, 0.3, long))])
    # Marks that nobody has to read: a long one for every stud, a short one between them.
    for i in range(1, 26):
        wide = 0.42 if i % 2 == 0 else 0.24
        p.box((wide, 0.03, 0.09), at=(0.33 - wide / 2, 0.005, long * (i / 26 - 0.5)), bevel=0.01, color=INK, parts=i % 4 == 2)
    for z in (-4.6, 4.6):  # string that ties it to two corks, so that it floats
        p.torus(0.54, 0.12, at=(0, -0.3, z), axis="z", segments=14, color=STRING, parts=False)
        p.cylinder(0.75, 2.4, at=(0, -1.12, z), axis="x", segments=18, bevel=0.14, color=CORK)
    p.solid("Box", "Wood", (0.7, 0.36, long), at=(0, -0.18, 0))


@prop("bay_chest", file="cove")
def chest(p):
    """A treasure chest that cannot be closed any more: buttons, coins and one lost golf ball."""
    p.box((4.4, 2.1, 2.9), foot=(0, 0, 0), bevel=0.18, color="A8683A", look="planks", grain="x", material="WoodPlanks", solid="Wood")
    with p.group(at=(0, 2.1, 1.35), rot=(-62, 0, 0)):
        p.cylinder(1.45, 4.4, at=(0, 0.1, -1.4), axis="x", segments=20, bevel=0.14, color="A8683A", look="planks", grain="x", material="WoodPlanks",
                   parts=[block((2.0, 4.4, 2.7), (0.35, 0, 0)), rod(1.3, 4.38)])
        for x in (-1.6, 1.6):
            p.torus(1.46, 0.17, at=(x, 0.1, -1.4), axis="x", segments=20, look="metallic", color=BRASS, parts=[rod(1.52, 0.42)])
    for x in (-1.6, 1.6):
        p.box((0.45, 2.2, 3.05), foot=(x, 0, 0), bevel=0.08, look="metallic", color=BRASS)
    p.ball((1.95, 0.8, 1.15), at=(0, 2.1, -0.05), detail=3, look="metallic", color=GOLD)
    p.button(0.62, at=(0.95, 2.72, -0.75), rot=(-35, 0, -18), color=CORAL)
    p.button(0.55, at=(-1.0, 2.75, -0.7), rot=(-28, 0, 20), color="4BC3C0")
    p.ball(0.45, at=(0.05, 2.95, -0.75), detail=3, color="FFFFFF")
    p.box((0.9, 0.95, 0.3), at=(0, 1.55, -1.5), bevel=0.1, look="metallic", color=BRASS)
    p.box((0.22, 0.4, 0.36), at=(0, 1.5, -1.52), bevel=0.03, color=INK, parts=False)
    for i, (x, z) in enumerate(((-2.7, -1.6), (-1.9, -2.3), (2.4, -2.1), (3.0, -0.9), (1.4, -2.7))):
        p.cylinder(0.46, 0.16, at=(x, 0.1 + 0.02 * i, z), rot=(9 * (i % 3 - 1), 0, 7), segments=14, bevel=0.04, look="metallic", color=GOLD)


@prop("bay_coins", file="cove")
def coins(p):
    """A dune of gold: every coin is a button with a star."""
    p.ball((3.0, 1.35, 2.5), at=(0, 0.1, 0), detail=3, look="metallic", color="F0B62E")
    p.ball((1.7, 0.9, 1.5), at=(2.2, 0.0, 1.1), detail=2, look="metallic", color=GOLD)
    for i in range(11):
        a = i * 2.4
        r = 0.55 + 0.23 * i
        y = 0.1 + 1.36 * math.sqrt(max(0, 1 - (r / 3.05) ** 2))
        p.cylinder(0.55, 0.18, at=(r * math.cos(a), y, 0.83 * r * math.sin(a)), rot=(24 * math.sin(a) * r / 3, 0, -26 * math.cos(a) * r / 3), segments=14,
                   bevel=0.05, look="metallic", color="FFE07A" if i % 3 else CORAL, parts=True if i % 2 == 0 else False)
    p.box((0.9, 0.9, 0.9), at=(-1.2, 1.35, -1.3), rot=(35, 40, 12), bevel=0.2, look="glass", color="59D7F0")


@prop("bay_lighthouse", file="cove")
def lighthouse(p):
    """Four thread reels on top of each other, a jam jar with a lamp and a thimble as roof. 17 high."""
    y = 0
    for i, (r, thread) in enumerate(((2.6, CORAL), (2.25, "FFF3DC"), (1.95, CORAL), (1.65, "FFF3DC"))):
        tall = 3.2
        p.lathe([(r * 0.5, 0), (r, 0.02), (r, 0.42), (r * 0.72, 0.62), (r * 0.72, tall - 0.62), (r, tall - 0.42), (r, tall - 0.02), (r * 0.5, tall)], at=(0, y, 0), segments=24,
                color=PLANK, parts=[rod(r, 0.45, (0, 0.22, 0)), rod(r, 0.45, (0, tall - 0.22, 0))], material="Wood")
        p.lathe([(r * 0.7, 0.55), (r * 0.9, 0.8), (r * 0.92, tall / 2), (r * 0.9, tall - 0.8), (r * 0.7, tall - 0.55)], at=(0, y, 0), segments=24, look="fabric", color=thread,
                material="Fabric", parts=[rod(r * 0.9, tall - 0.9, (0, tall / 2, 0))])
        y += tall
    p.cylinder(2.1, 0.4, at=(0, y + 0.1, 0), segments=24, bevel=0.1, color=NAVY)
    for k in range(6):
        a = math.radians(60 * k)
        p.cylinder(0.1, 0.9, foot=(1.85 * math.cos(a), y + 0.25, 1.85 * math.sin(a)), segments=6, color=CREAM, parts=False)
    p.torus(1.85, 0.1, at=(0, y + 1.15, 0), axis="y", segments=20, color=CREAM, parts=False)
    p.cylinder(1.15, 1.9, foot=(0, y + 0.3, 0), segments=20, look="glass", color="FFF1C2")
    p.ball(0.7, at=(0, y + 1.2, 0), detail=3, look="neon", color="FFE08A")
    p.lathe([(1.45, 0), (1.3, 0.9), (0.9, 1.5), (0.3, 1.75)], at=(0, y + 2.2, 0), segments=20, look="metallic", color=BRASS, smooth=True,
            parts=[rod(1.42, 0.6, (0, 0.3, 0)), rod(1.1, 0.6, (0, 0.9, 0)), orb((0.8, 0.5, 0.8), (0, 1.25, 0))])
    p.box((1.0, 1.7, 0.4), foot=(0, 0.5, -2.35), bevel=0.14, color=NAVY)
    p.light((0, y + 1.2, 0), "FFD98A", 26)


@prop("bay_duck", file="cove")
def duck(p):
    """The captain. Rubber duck, eye patch, paper hat, and a telescope held the wrong way round. 6 high."""
    p.blob([lump((0, 1.5, 0.3), (1.75, 1.4, 2.1)), limb((0, 2.0, 1.7), (0, 2.75, 2.7), 0.8, 0.28), lump((0, 3.55, -0.75), (1.28, 1.22, 1.25))], melt=0.35, triangles=1300,
           color=DUCK, gradient=("F4A81E", "FFE062"), look="gloss", material="SmoothPlastic",
           parts=[orb((1.75, 1.4, 2.1), (0, 1.5, 0.3)), orb((0.7, 0.8, 1.0), (0, 2.1, 1.9), (-40, 0, 0)), orb((1.28, 1.22, 1.25), (0, 3.55, -0.75))])
    for s in (1, -1):
        p.ball((0.42, 0.75, 1.15), at=(1.55 * s, 1.75, 0.45), rot=(18, 0, -8 * s), detail=3, look="gloss", material="SmoothPlastic", color="FFC52E")
    p.ball((0.72, 0.24, 0.72), at=(0, 3.3, -1.95), rot=(8, 0, 0), detail=3, look="gloss", material="SmoothPlastic", color="FF8A2B")
    # The patch sits on his good eye (+X); the telescope on the other one, with the wide end at the eye.
    p.ball((0.36, 0.4, 0.16), at=(0.55, 3.9, -1.82), rot=(0, -26, 0), detail=2, color=INK)
    p.torus(1.24, 0.09, at=(0, 3.95, -0.75), axis="y", rot=(0, 0, 16), segments=22, color=INK, parts=False)
    with p.group(at=(-0.52, 3.9, -1.75), rot=(-4, 14, 0)):
        for r, z, long in ((0.52, -0.45, 1.0), (0.4, -1.35, 0.9), (0.28, -2.15, 0.8)):
            p.cylinder(r, long, at=(0, 0, z), axis="z", segments=14, bevel=0.07, look="metallic", color=BRASS)
            p.cylinder(r * 1.12, 0.18, at=(0, 0, z - long / 2 + 0.05), axis="z", segments=14, bevel=0.04, color=NAVY, parts=False)
    # A three-cornered hat folded from a chart.
    with p.group(at=(0, 4.55, -0.7), rot=(-6, 0, 5)):
        p.facets([(-1.9, 0.35, 0), (1.9, 0.35, 0), (0, 0.15, -1.25), (0, 0.15, 1.1), (0, 1.75, 0), (-0.9, 0.0, 0), (0.9, 0.0, 0)], color=NAVY,
                 parts=[*facet([(-1.9, 0.2, -0.35), (1.9, 0.2, -0.35), (0, 1.75, 0)], 0.3), *facet([(-1.9, 0.2, 0.4), (1.9, 0.2, 0.4), (0, 1.7, 0.1)], 0.3), block((2.3, 0.3, 1.8), (0, 0.15, 0))])
        p.button(0.36, at=(0, 0.72, -0.72), rot=(-62, 0, 0), color=GOLD, parts=[rod(0.36, 0.2)])
