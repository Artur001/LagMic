"""Midnight Manor: paper trees, pumpkins, candles, books and everything else that stands around in the haunted book."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shading import BRASS, INK
from golfkit.shapes import block, gear, orb, rod, rounded, softened, star, triangle

MIDNIGHT, VELVET, PLUM, LILAC = "2B2350", "5B3A8C", "7A4FB0", "A583D6"
MOSS, FERN, BONE, PAGE = "4F7D5C", "7DB58A", "E9E2CF", "FBF4E2"
PUMPKIN, CARROT, BERRY, MINT = "FF8B3D", "F26A2E", "C8446C", "9FFFD0"
CANDLE, FLAME = "FFF0CC", "FFC45A"


# Paper trees ------------------------------------------------------------------------------------------------------


def _card(p, outline, color, parts, depth=0.34, y=0.0, turns=(0, 90), rim=None):
    """The same cut-out twice, slotted into each other like the trees of a pop-up book, with a pale cut edge."""
    for turn in turns:
        with p.group(at=(0, y, 0), rot=(0, turn, 0)):
            p.prism(outline, depth, bevel=0.05, color=color, vary=0.03, parts=parts)
            if rim:
                p.prism([(x * 1.06, v * 1.03 - 0.06) for x, v in outline], depth * 0.5, bevel=0, color=rim, parts=False)


def _fir(p, tiers, height, color, light):
    p.box((0.7, 1.8, 0.7), foot=(0, 0, 0), color=PAGE, parts=[block((0.6, 1.8, 0.6))])
    for i in range(tiers):
        wide = 2.7 - 0.62 * i
        low, high = 1.3 + i * height * 0.8, 1.3 + i * height * 0.8 + height * 1.35
        zigzag = [(-wide, low + 0.35), (-wide * 0.66, low - 0.1), (-wide * 0.33, low + 0.3), (0, low - 0.1)]
        zigzag += [(-x, y) for x, y in reversed(zigzag[:-1])]
        shape = [*zigzag, (0.16, high), (-0.16, high)]
        tone = color if i % 2 == 0 else light
        _card(p, shape, tone, triangle([(-wide, low), (wide, low), (0, high)], 0.3), rim=BONE)


@prop("haunt_tree_a", file="manor")
def tree_a(p):
    """A tall fir of folded paper, 9.5 studs high."""
    _fir(p, 3, 2.9, "3F7A66", "5C9C80")
    p.prism(star(0.62), 0.3, at=(0, 9.35, 0), bevel=0.04, color=FLAME, look="neon", parts=[orb(0.42)])


@prop("haunt_tree_b", file="manor")
def tree_b(p):
    """A bare tree with curly branches and a few paper leaves; it looks spooky and is very polite."""
    trunk = [(-0.95, 0), (-0.5, 0.7), (-0.42, 3.2), (-1.9, 5.0), (-2.9, 5.1), (-3.0, 5.7), (-1.7, 5.75), (-0.5, 4.75)]
    trunk += [(-0.75, 7.6), (-0.3, 8.6), (0.1, 7.6), (0.35, 5.6), (1.6, 6.9), (2.7, 6.9), (2.8, 6.3), (1.8, 6.2)]
    trunk += [(0.55, 4.3), (0.5, 0.7), (0.95, 0)]
    limbs = [
        block((0.95, 5.2, 0.4), (0, 2.6, 0)),
        block((0.6, 3.6, 0.4), (-0.25, 6.4, 0), (0, 0, 4)),
        block((0.55, 2.6, 0.4), (-1.35, 4.85, 0), (0, 0, 52)),
        block((0.55, 3.0, 0.4), (1.25, 5.6, 0), (0, 0, -46)),
    ]
    p.prism(softened(trunk, 0.18), 0.6, bevel=0.06, color=VELVET, parts=limbs)
    p.prism(softened(trunk[:5] + trunk[7:9] + trunk[-3:], 0.2), 0.5, rot=(0, 78, 0), bevel=0.05, color=PLUM, parts=False)
    leaves = [(-3.0, 5.9, 0.85), (-0.35, 8.9, 1.05), (2.9, 7.1, 0.9), (1.3, 7.6, 0.6), (-1.6, 6.7, 0.65)]
    for i, (x, y, size) in enumerate(leaves):
        p.cylinder(size, 0.3, at=(x, y, 0.1 * (-1) ** i), axis="z", bevel=0.05, segments=16, color=(LILAC, PLUM, BERRY)[i % 3])
        p.cylinder(size * 0.62, 0.3, at=(x, y, 0.12 * (-1) ** i), axis="z", bevel=0.05, segments=14, color="C7A9EE", parts=False)
    for x in (-0.24, 0.24):
        p.ball((0.13, 0.2, 0.1), at=(x, 3.5, -0.3), color=PAGE, detail=2, parts=False)


@prop("haunt_tree_c", file="manor")
def tree_c(p):
    """A round tree: three paper discs on a stick, threaded onto each other."""
    p.box((0.75, 3.4, 0.75), foot=(0, 0, 0), taper=0.75, color=BONE, parts=[block((0.65, 3.4, 0.65))])
    points = []
    for i in range(14):
        turn = math.radians(i * 360 / 14)
        size = 2.75 if i % 2 else 2.4
        points.append((size * math.cos(turn), size * math.sin(turn)))
    round_card = [rod(2.55, 0.32, (0, 0, 0), (90, 0, 0))]
    for turn, tone in ((0, PLUM), (60, LILAC), (120, VELVET)):
        p.prism(softened(points, 0.35), 0.36, at=(0, 5.3, 0), rot=(0, turn, 0), bevel=0.08, color=tone, parts=round_card)
    for i, (x, y) in enumerate(((-1.1, 6.1), (0.9, 4.6), (0.5, 6.8))):
        p.prism(star(0.42), 0.5, at=(x, y, 0), bevel=0.04, color=FLAME if i == 1 else PAGE, parts=False)


@prop("haunt_bush", file="manor")
def bush(p):
    """A low paper hedge of three layers, 4.4 studs wide."""
    for i, (z, wide, high, tone) in enumerate(((0.45, 2.2, 2.0, "3F7A66"), (0, 1.9, 1.5, "5C9C80"), (-0.45, 1.6, 0.95, "86C49E"))):
        bumps = [(wide * math.cos(a), 0.15 + high * math.sin(a) * (1 + 0.1 * math.cos(9 * a + i))) for a in np.linspace(0, math.pi, 15)]
        p.prism([(-wide, 0), *reversed(bumps), (wide, 0)], 0.36, at=(0, 0, z), bevel=0.08, color=tone,
                parts=[block((wide * 1.95, high * 0.6, 0.34), (0, high * 0.3, 0)), block((wide * 1.35, high, 0.32), (0, high * 0.5, 0))])  # fmt: skip


@prop("haunt_mushrooms", file="manor")
def mushrooms(p):
    """Three glowing mushrooms, 1.8 studs high."""
    for x, z, high, wide, tone in ((0, 0, 1.4, 0.95, MINT), (-0.95, 0.35, 0.85, 0.62, "C7A9EE"), (0.8, 0.5, 0.7, 0.55, MINT)):
        p.cylinder(0.2, high, foot=(x, 0, z), segments=10, color=PAGE)
        p.lathe([(wide, 0), (wide * 0.82, wide * 0.42), (wide * 0.4, wide * 0.68), (0, wide * 0.74)], at=(x, high - 0.1, z), segments=16,
                look="neon", color=tone, parts=[orb((wide, wide * 0.6, wide), (0, wide * 0.15, 0))])  # fmt: skip


# Pumpkins ---------------------------------------------------------------------------------------------------------


def pumpkin(p, radius, at=(0, 0, 0), squash=0.82, color=PUMPKIN, ribs=9, lit=True):
    """A pumpkin with ribs and a curly stem that stands on `at`; its face can go on its -Z side, at `radius`."""
    x, y, z = at

    def ribbed(q):
        around = np.arctan2(q[:, 2], q[:, 0])
        flat = np.hypot(q[:, 0], q[:, 2]) / radius
        q = q.copy()
        q[:, [0, 2]] *= (1 - 0.1 * (0.5 - 0.5 * np.cos(ribs * around)) * np.clip(flat * 1.6, 0, 1))[:, None]
        q[:, 1] -= radius * squash * 0.2 * np.exp(-((flat / 0.3) ** 2)) * np.sign(q[:, 1])
        return q

    middle = y + radius * squash
    p.ball((radius, radius * squash, radius), at=(x, middle, z), detail=6 if radius > 1 else 4, color=color, warp=ribbed,
           parts=[orb((radius * 0.72, radius * squash, radius * 0.95), (s * radius * 0.3, 0, 0)) for s in (-1, 1)])  # fmt: skip
    top = middle + radius * squash * 0.82
    p.tube([(x, top - 0.1, z), (x + 0.05, top + radius * 0.3, z), (x + radius * 0.3, top + radius * 0.5, z)], radius * 0.13, color=MOSS,
           parts=[block((radius * 0.24, radius * 0.5, radius * 0.24), (x + radius * 0.06, top + radius * 0.2, z), (0, 0, -16))])  # fmt: skip


def _glow(p, outline, at, rot=(0, 0, 0), parts=None):
    p.prism(outline, 0.4, at=at, rot=rot, bevel=0.05, look="neon", color=FLAME, parts=parts)


def _face(p, kind, r, y):
    """Carved features on the front of a pumpkin of radius `r`: 1 happy, 2 surprised, 3 sleepy."""
    front = -r * 0.93
    eye = r * 0.2
    for side in p.mirror("x"):
        at = (r * 0.36, y + r * 0.2, front + r * 0.08)
        if kind == 1:
            _glow(p, [(-eye, -eye * 0.8), (eye, -eye * 0.8), (0, eye)], at, (0, -20, 0), triangle([(-eye, -eye * 0.8), (eye, -eye * 0.8), (0, eye)], 0.4))
        elif kind == 2:
            p.cylinder(eye, 0.4, at=at, rot=(0, -20, 0), axis="z", bevel=0.05, segments=14, look="neon", color=FLAME)
        else:
            _glow(p, rounded(eye * 2.2, eye * 0.6, eye * 0.28), at, (0, -20, -8), [block((eye * 2.2, eye * 0.6, 0.4))])
    if kind == 1:
        grin = [(-0.5, 0.12), (-0.26, -0.04), (-0.18, 0.06), (0, 0.02), (0.18, 0.06), (0.26, -0.04), (0.5, 0.12), (0.3, -0.24), (0, -0.33), (-0.3, -0.24)]
        _glow(p, [(u * r, v * r) for u, v in grin], (0, y - r * 0.18, front), parts=[block((r * 0.72, r * 0.18, 0.4), (0, -r * 0.13, 0))])
    elif kind == 2:
        p.cylinder(r * 0.17, 0.4, at=(0, y - r * 0.3, front), axis="z", bevel=0.05, segments=14, look="neon", color=FLAME)
    else:
        _glow(p, rounded(r * 0.5, r * 0.13, r * 0.06), (0, y - r * 0.26, front), parts=[block((r * 0.5, r * 0.13, 0.4))])


def _lantern(kind, radius, squash, name):
    @prop(name, file="manor")
    def build(p):
        """A pumpkin lantern, about 3 studs wide."""
        pumpkin(p, radius, squash=squash, color=(PUMPKIN, CARROT, "FFA64D")[kind - 1])
        _face(p, kind, radius, radius * squash)
        p.light((0, radius, -radius - 0.8), color="FFB45E", range=11, brightness=0.8)

    return build


for _kind, _radius, _squash in ((1, 1.5, 0.82), (2, 1.25, 1.0), (3, 1.7, 0.68)):
    _lantern(_kind, _radius, _squash, f"haunt_pumpkin_{_kind}")
    

def _dark_twin(kind, radius, squash):
    @prop(f"haunt_pumpkin_{kind}_plain", file="manor")
    def build(p):
        """The same pumpkin without a lamp, to strew over the land: a hole may only have eight lamps."""
        pumpkin(p, radius, squash=squash, color=(PUMPKIN, CARROT, "FFA64D")[kind - 1])
        _face(p, kind, radius, radius * squash)


for _kind, _radius, _squash in ((1, 1.5, 0.82), (2, 1.25, 1.0), (3, 1.7, 0.68)):
    _dark_twin(_kind, _radius, _squash)


# Candles ----------------------------------------------------------------------------------------------------------


def candle(p, at, height=1.2, radius=0.26, color=CANDLE):
    """A candle that stands on `at`, with a drip and a flame."""
    x, y, z = at
    p.cylinder(radius, height, foot=at, segments=12, bevel=0.06, color=color, gradient=("E8D3A6", CANDLE))
    p.ball((radius * 0.42, height * 0.24, radius * 0.4), at=(x + radius * 0.75, y + height * 0.82, z - radius * 0.4), detail=2, color=CANDLE, parts=False)
    p.lathe([(0.02, 0), (radius * 0.62, radius * 0.7), (radius * 0.45, radius * 1.4), (0.02, radius * 2.7)], at=(x, y + height + 0.05, z), smooth=True, segments=10,
            look="neon", color=FLAME, parts=[orb((radius * 0.6, radius * 1.3, radius * 0.6), (0, radius * 1.2, 0))])  # fmt: skip


@prop("haunt_candles", file="manor")
def candles(p):
    """Three candles of different height in a puddle of wax."""
    p.lathe([(1.35, 0), (1.25, 0.16), (0, 0.2)], segments=18, warp=lambda q: q * (1 + 0.1 * np.sin(5 * np.arctan2(q[:, 2], q[:, 0])))[:, None] * [1, 0, 1] + q * [0, 1, 0],
            color="E8D3A6", parts=[rod(1.2, 0.2, (0, 0.1, 0))])  # fmt: skip
    for x, z, high, fat in ((0.1, 0.35, 2.3, 0.42), (-0.62, -0.2, 1.4, 0.36), (0.55, -0.45, 0.9, 0.34)):
        candle(p, (x, 0.1, z), high, fat)


@prop("haunt_candelabra", file="manor")
def candelabra(p):
    """A brass candelabra, 7.5 studs high, with three candles."""
    p.lathe([(1.05, 0), (0.95, 0.3), (0.35, 0.55), (0.24, 1.2), (0.42, 1.6), (0.2, 2.0), (0.18, 4.6), (0.34, 4.9), (0.16, 5.3)], segments=16, look="gloss", color=BRASS,
            parts=[rod(1.0, 0.35, (0, 0.17, 0)), rod(0.2, 5.0, (0, 2.6, 0)), orb(0.42, (0, 1.6, 0))])  # fmt: skip
    p.tube([(-1.7, 5.4, 0), (-1.6, 4.6, 0), (-0.9, 4.2, 0), (0, 4.6, 0), (0.9, 4.2, 0), (1.6, 4.6, 0), (1.7, 5.4, 0)], 0.17, look="gloss", color=BRASS,
           parts=[block((3.4, 0.28, 0.28), (0, 4.45, 0))])  # fmt: skip
    for x, y in ((-1.7, 5.3), (0, 5.3), (1.7, 5.3)):
        p.lathe([(0.12, 0), (0.55, 0.14), (0.5, 0.26), (0, 0.24)], at=(x, y, 0), segments=14, look="gloss", color=BRASS, parts=[rod(0.5, 0.2, (0, 0.12, 0))])
        candle(p, (x, y + 0.2, 0), 1.2 if x else 1.6, 0.25)
    p.light((0, 7.2, 0), color="FFB45E", range=16, brightness=1)


@prop("haunt_wall_candle", file="manor")
def wall_candle(p):
    """A single candle on a book, for rails and ledges."""
    p.box((1.3, 0.4, 0.95), foot=(0, 0, 0), color=BERRY, bevel=0.08)
    candle(p, (0, 0.38, 0), 0.9, 0.3)


# Books ------------------------------------------------------------------------------------------------------------

COVERS = (VELVET, BERRY, "2F7F78", "D9902F", "3C4A9E", "8C3B5E")


def book(p, size, at=(0, 0, 0), turn=0.0, color=VELVET, flat=True, band=BRASS):
    """A closed book that lies on `at` (flat) or stands on its lower edge. `size` = width, height of the block, depth."""
    wide, high, deep = size
    with p.group(at=at, rot=(0, turn, 0)):
        if flat:
            p.box((wide - 0.5, high * 0.72, deep - 0.4), at=(-0.1, high / 2, 0), bevel=0.05, color=PAGE, parts=[block((wide - 0.36, high * 0.72, deep - 0.4), (0.05, 0, 0))])
            for y in (high * 0.09, high * 0.91):
                p.box((wide, high * 0.18, deep), at=(0, y, 0), bevel=0.07, color=color)
            p.box((0.42, high, deep), at=(wide / 2 - 0.1, high / 2, 0), bevel=0.16, color=color, parts=False)
            if band:
                for z in (-0.3, 0.3):
                    p.box((0.46, high + 0.06, deep * 0.07), at=(wide / 2 - 0.1, high / 2, z * deep), bevel=0.05, color=band, parts=False)
        else:
            p.box((wide * 0.72, high - 0.4, deep - 0.4), at=(0, high / 2, 0.1), bevel=0.05, color=PAGE)
            for x in (-0.43, 0.43):
                p.box((wide * 0.16, high, deep), at=(x * wide, high / 2, 0), bevel=0.07, color=color)
            p.box((wide, high, 0.42), at=(0, high / 2, -deep / 2 + 0.16), bevel=0.16, color=color)
            if band:
                for y in (0.2, 0.8):
                    p.box((wide + 0.06, high * 0.06, 0.48), at=(0, high * y, -deep / 2 + 0.14), bevel=0.05, color=band)


@prop("haunt_books_a", file="manor")
def books_a(p):
    """A pile of four books, 5 studs wide and 3.4 high."""
    for i, (turn, wide) in enumerate(((4, 4.8), (-9, 4.3), (13, 4.4), (-4, 3.5))):
        book(p, (wide, 0.8, wide * 0.74), (0.1 * (-1) ** i, i * 0.8, 0), turn, COVERS[i])


@prop("haunt_books_b", file="manor")
def books_b(p):
    """Three books, the top one an open one like a little roof."""
    book(p, (3.6, 0.7, 2.7), (0, 0, 0), 8, COVERS[4])
    book(p, (3.2, 0.7, 2.4), (0.1, 0.7, 0), -12, COVERS[3])
    for side in p.mirror("x"):
        p.box((1.8, 0.22, 2.2), at=(0.74, 2.0, 0), rot=(0, 0, -40), bevel=0.07, color=COVERS[1])
        p.box((1.55, 0.2, 2.0), at=(0.66, 1.88, 0), rot=(0, 0, -40), bevel=0.05, color=PAGE, parts=False)


@prop("haunt_books_c", file="manor")
def books_c(p):
    """A row of four standing books, the last one leaning."""
    for i, (x, wide, high) in enumerate(((-1.75, 1.0, 4.6), (-0.72, 0.95, 3.9), (0.28, 0.95, 4.9))):
        book(p, (wide, high, 3.2), (x, 0, 0), 0, COVERS[(i * 2 + 1) % 6], flat=False)
    with p.group(at=(1.35, 0, 0), rot=(0, 0, 15)):
        book(p, (0.9, 4.1, 3.0), (0.1, 0, 0), 0, COVERS[4], flat=False, band=PAGE)


def _tower(name, seed):
    @prop(name, file="manor")
    def build(p):
        """A wall of huge books, 9 studs long and 6 high, to stand beside a lane."""
        for i in range(5):
            wide = 9.4 - 0.35 * ((i * 2 + seed) % 4)
            book(p, (wide, 1.2, 4.2 - 0.2 * ((i + seed) % 3)), (0.25 * math.sin(i * 2.1 + seed), i * 1.2, 0.15 * math.cos(i * 1.7 + seed)), 2.4 * math.sin(i * 1.9 + seed), COVERS[(i * 2 + seed) % 6])

    return build


for _name, _seed in (("haunt_book_wall_a", 0), ("haunt_book_wall_b", 3)):
    _tower(_name, _seed)


# Hanging things ---------------------------------------------------------------------------------------------------


def string(p, at, length=16.0):
    p.cylinder(0.05, length, foot=at, segments=5, bevel=0.0, color=BONE)


@prop("haunt_moon", file="manor")
def moon(p):
    """A sleepy cardboard moon on two strings, 9 studs high. The origin is its middle."""
    sway = p.decor("Swing", (0, 22, 0), (0, 0, 1), period=9, amount=math.radians(2.2))
    outer = [(4.6 * math.cos(a), 4.6 * math.sin(a)) for a in np.radians(np.linspace(62, 298, 26))]
    inner = [(1.55 + 3.75 * math.cos(a), 3.75 * math.sin(a)) for a in np.radians(np.linspace(281, 79, 18))]
    chunk = []
    for a in np.radians(np.linspace(88, 272, 8)):
        thick = 2.9 - 2.0 * abs((math.degrees(a) - 180) / 92) ** 1.5
        chunk.append(block((thick, 2.5, 0.7), ((4.6 - thick / 2) * math.cos(a), (4.6 - thick / 2) * math.sin(a), 0), (0, 0, math.degrees(a))))
    p.prism(softened([*outer, *inner], 0.25), 0.8, bevel=0.2, look="neon", color="FFE9A8", decor=sway, parts=chunk)
    # A nose, a closed eye and a blush: the moon has been hanging here since the book was printed.
    p.ball((0.75, 0.55, 0.4), at=(-1.75, -0.2, -0.3), color="FFDB86", detail=3, decor=sway)
    p.tube([(-3.2, 1.0, -0.5), (-2.8, 0.75, -0.55), (-2.35, 0.98, -0.5)], 0.11, color=VELVET, decor=sway, parts=[block((0.95, 0.2, 0.2), (-2.8, 0.85, -0.45))])
    p.tube([(-2.7, -1.6, -0.5), (-2.2, -1.9, -0.55), (-1.6, -1.7, -0.5)], 0.11, color=VELVET, decor=sway, parts=[block((1.1, 0.2, 0.2), (-2.15, -1.75, -0.45))])
    p.cylinder(0.5, 0.1, at=(-3.2, -0.7, -0.45), axis="z", color="FFB98A", segments=14, decor=sway)
    for x, y in ((-2.6, 3.7), (1.3, 4.2)):
        p.cylinder(0.06, 18, foot=(x, y, 0), segments=5, bevel=0, color=BONE, decor=sway)


@prop("haunt_stars", file="manor")
def stars(p):
    """Five cardboard stars on strings, a cluster 14 studs wide around the origin."""
    for i, (x, y, size, tone) in enumerate(((-6, 1.5, 1.0, "FFE9A8"), (-3, -1.4, 0.7, MINT), (0, 2.6, 0.85, "FFE9A8"), (3.4, -0.4, 1.15, PAGE), (6.4, 2.0, 0.7, "C7A9EE"))):
        p.prism(star(size), 0.36, at=(x, y, i % 3 - 1), rot=(0, 0, 12 * (-1) ** i), color=tone, look="neon",
                parts=[block((size * 1.25, size * 1.25, 0.32)), block((size * 1.25, size * 1.25, 0.3), rot=(0, 0, 45))])  # fmt: skip
        string(p, (x, y + size * 0.8, i % 3 - 1), 12)


@prop("haunt_bats", file="manor")
def bats(p):
    """Three paper bats on strings. Upside down would be bad manners in company."""
    for i, (x, y, z, size) in enumerate(((-3.2, 0, 0, 1.0), (0.4, 1.7, 1.2, 0.8), (3.2, -0.8, -0.6, 0.9))):
        flap = p.decor("Swing", (x, y + 14, z), (0, 0, 1), period=4 + i, amount=math.radians(2.5), phase=i * 0.3)
        with p.group(at=(x, y, z), rot=(0, 14 * (i - 1), 0), scale=size, decor=flap):
            p.ball((0.55, 0.62, 0.5), color=MIDNIGHT, detail=3)
            for side in p.mirror("x"):
                wing = [(0.2, 0.25), (1.2, 0.85), (2.4, 0.4), (2.1, -0.25), (1.6, 0.0), (1.2, -0.45), (0.75, -0.1), (0.3, -0.4)]
                p.prism(wing, 0.26, bevel=0.06, rot=(0, 16, 0), color=VELVET, parts=[block((2.0, 0.6, 0.24), (1.2, 0.15, 0), (0, 0, 6))])
                p.cone(0.17, 0.42, foot=(0.27, 0.45, 0), color=MIDNIGHT, parts=False)
                p.ball(0.16, at=(0.2, 0.12, -0.46), color=PAGE, detail=2)
                p.ball(0.08, at=(0.2, 0.1, -0.6), color=INK, detail=1, parts=False)
            string(p, (0, 0.6, 0), 14)


@prop("haunt_spider", file="manor")
def spider(p):
    """A spider with a top hat that comes down on a thread to say good evening. Origin: 4 studs under its hook."""
    bob = p.decor("Slide", (0, 0, 0), (0, -1.6, 0), period=6)
    with p.group(decor=bob):
        p.ball((0.95, 0.85, 0.9), color=PLUM, detail=4)
        for side in p.mirror("x"):
            for i, turn in enumerate((-46, -14, 18, 50)):
                a = math.radians(turn)
                out, back = math.cos(a), math.sin(a)
                p.tube([(0.7 * out, 0.1, 0.7 * back), (1.6 * out, 0.85, 1.6 * back), (2.1 * out, -0.7, 2.1 * back)], 0.12, color=VELVET, smooth=False,
                       parts=[block((1.7, 0.2, 0.2), (1.3 * out, 0.3, 1.3 * back), (0, -turn, -20))])  # fmt: skip
            p.ball(0.3, at=(0.32, 0.22, -0.72), color=PAGE, detail=3)
            p.ball(0.14, at=(0.3, 0.2, -0.99), color=INK, detail=2, parts=False)
        p.cylinder(0.85, 0.14, at=(0, 0.82, 0), color=INK, segments=18)
        p.frustum(0.5, 0.58, 0.85, foot=(0, 0.85, 0), color=INK, segments=16)
        p.cylinder(0.54, 0.2, at=(0, 1.02, 0), color=PUMPKIN, segments=16)
        string(p, (0, 1.6, 0), 14)


@prop("haunt_cobweb", file="manor")
def cobweb(p):
    """A cobweb of lace, a quarter circle 5 studs wide, to hang into a corner: arms along +X and +Y."""
    for turn in (2, 31, 59, 88):
        a = math.radians(turn)
        p.tube([(0, 0, 0), (5 * math.cos(a), 5 * math.sin(a), 0)], 0.07, color=PAGE, smooth=False)
    for reach in (1.7, 3.1, 4.5):
        for low, high in ((2, 31), (31, 59), (59, 88)):
            ends = [(reach * math.cos(math.radians(t)), reach * math.sin(math.radians(t)), 0) for t in (low, high)]
            middle = [0.44 * (a + b) for a, b in zip(*ends)]
            p.tube([ends[0], middle, ends[1]], 0.055, color=PAGE, parts=False)
    p.prism(star(0.3), 0.2, at=(2.2, 2.2, 0), color=MINT, look="neon", parts=False)


# Furniture and odds and ends --------------------------------------------------------------------------------------


@prop("haunt_armchair", file="manor")
def armchair(p):
    """A velvet wing chair, 5 studs wide, with a cup of tea on its arm."""
    velvet = {"color": BERRY, "material": "Fabric"}
    p.box((3.9, 1.3, 3.4), at=(0, 1.45, 0), bevel=0.3, **velvet)
    p.box((2.9, 0.6, 3.0), at=(0, 2.3, -0.25), bevel=0.28, color="DE6A8E", material="Fabric")
    p.box((3.8, 4.4, 0.95), at=(0, 3.9, 1.5), rot=(-8, 0, 0), bevel=0.42, **velvet)
    p.cylinder(1.9, 0.9, at=(0, 5.8, 1.78), rot=(-8, 0, 0), axis="z", bevel=0.35, segments=24, **velvet)
    for side in p.mirror("x"):
        p.box((0.95, 1.5, 3.4), at=(2.05, 2.5, -0.05), bevel=0.35, **velvet)
        p.cylinder(0.5, 3.4, at=(2.1, 3.2, -0.1), axis="z", segments=14, bevel=0.1, **velvet)
        p.ball(0.4, at=(1.75, 0.35, -1.2), color=BRASS, look="gloss", detail=2)
        p.ball(0.4, at=(1.75, 0.35, 1.2), color=BRASS, look="gloss", detail=2, parts=False)
    for x, y in ((-0.8, 4.0), (0.8, 4.0), (0, 5.0), (0, 3.1)):
        p.ball((0.17, 0.17, 0.08), at=(x, y, 0.98 + (y - 4) * 0.14), detail=1, color=FLAME, parts=False)
    p.lathe([(0.2, 0), (0.42, 0.2), (0.46, 0.55), (0.36, 0.5), (0.0, 0.3)], at=(2.1, 3.7, -0.7), segments=14, color=PAGE, parts=[rod(0.42, 0.5, (0, 0.25, 0))])


@prop("haunt_teapot", file="manor")
def teapot(p):
    """A fat teapot with a face, 3.6 studs wide, that steams a little."""
    p.ball((1.35, 1.15, 1.35), at=(0, 1.2, 0), detail=5, color="7FA7E0")
    p.cylinder(0.8, 0.24, foot=(0, 0, 0), color=PAGE, segments=18)
    p.lathe([(0.85, 0), (0.7, 0.25), (0, 0.4)], at=(0, 2.1, 0), color=PAGE, segments=18, parts=[rod(0.78, 0.26, (0, 0.13, 0))])
    p.ball(0.25, at=(0, 2.65, 0), color=PUMPKIN, detail=2)
    p.tube([(1.1, 0.9, 0), (1.7, 1.3, 0), (1.9, 2.1, 0)], [0.34, 0.26, 0.2], color="7FA7E0", parts=[block((0.5, 1.6, 0.5), (1.55, 1.45, 0), (0, 0, -34))])
    p.torus(0.62, 0.17, at=(-1.35, 1.35, 0), axis="z", color=PAGE, parts=[block((0.8, 0.26, 0.26), (-0.2, 0.55, 0)), block((0.26, 1.2, 0.26), (-0.5, 0, 0)), block((0.8, 0.26, 0.26), (-0.2, -0.55, 0))])
    for side in p.mirror("x"):
        p.ball((0.14, 0.2, 0.1), at=(0.4, 1.45, -1.24), color=INK, detail=2)
        p.cylinder(0.2, 0.08, at=(0.72, 1.15, -1.13), rot=(0, -30, 0), axis="z", color="F59AB5", parts=False)


def _portrait(name, kind, paint, frame):
    @prop(name, file="manor")
    def build(p):
        """A portrait with silly eyes, 3.6 x 4.6 studs; the origin is the middle of its lower edge, for walls."""
        with p.group(at=(0, 2.3, 0)):
            p.box((3.6, 4.6, 0.4), bevel=0.14, color=frame)
            p.box((2.7, 3.7, 0.5), bevel=0.06, color=paint)
            for x in (-1.6, 1.6):
                for y in (-2.1, 2.1):
                    p.ball(0.34, at=(x, y, -0.1), color=BRASS, look="gloss", detail=2, parts=False)
            if kind == "aunt":
                p.ball((0.85, 1.05, 0.3), at=(0, 0, -0.24), color="F1C9A8", detail=3)
                p.ball((1.05, 0.7, 0.3), at=(0, 1.0, -0.2), color="C7A9EE", detail=3)
                p.box((1.9, 0.8, 0.3), at=(0, -1.45, -0.2), bevel=0.15, color=BERRY)
            elif kind == "fish":
                p.ball((1.1, 0.8, 0.3), at=(0.1, -0.1, -0.24), color=PUMPKIN, detail=3)
                p.prism([(-0.6, -0.1), (-1.25, 0.6), (-1.25, -0.8)], 0.3, at=(0, 0, -0.24), color=CARROT, parts=[block((0.5, 1.1, 0.3), (-1.05, -0.1, 0))])
                p.box((1.5, 0.4, 0.3), at=(0, 1.0, -0.22), bevel=0.1, color=INK)
            else:
                p.ball((0.95, 1.2, 0.3), at=(0, -0.2, -0.24), color=PAGE, detail=3)
                p.prism([(-0.9, 0.75), (0.9, 0.75), (0, 2.0)], 0.3, at=(0, 0, -0.22), color=BERRY, parts=[block((1.3, 0.6, 0.3), (0, 1.0, 0))])
            for side, x in enumerate((-0.42, 0.42)):
                p.ball((0.36, 0.36, 0.2), at=(x, 0.25, -0.5), color="FFFFFF", detail=3)
                p.ball((0.15, 0.15, 0.12), at=(x + (0.14 if side else -0.12), 0.2 + 0.1 * side, -0.68), color=INK, detail=2)

    return build


_portrait("haunt_portrait_aunt", "aunt", "3E8C84", "D9A441")
_portrait("haunt_portrait_fish", "fish", "4F6FC0", "D9A441")
_portrait("haunt_portrait_egg", "egg", "7A4FB0", "D9A441")


@prop("haunt_fence", file="manor")
def fence(p):
    """A paper fence that would like to be iron, 6 studs long and 3.6 high; pieces join every 6 studs."""
    p.handmade = 0
    for y in (0.9, 2.5):
        p.box((6, 0.28, 0.26), at=(0, y, 0), bevel=0.06, color="4A3F86")
    for i in range(5):
        x = -2.4 + 1.2 * i
        high = 3.1 + 0.35 * (i % 2)
        p.box((0.3, high, 0.28), foot=(x, 0, 0), bevel=0.06, color="4A3F86")
        p.prism([(0, 0.7), (0.36, 0.1), (0, -0.2), (-0.36, 0.1)], 0.3, at=(x, high + 0.05, 0), bevel=0.05, color=MINT if i == 2 else LILAC, parts=[block((0.42, 0.42, 0.28), (0, 0.15, 0), (0, 0, 45))])


@prop("haunt_signpost_hand", file="manor")
def hand(p):
    """A white glove on a cuff that points to its left (-X), for "this way"; 5 studs high."""
    p.cylinder(0.3, 3.0, foot=(0, 0, 0), color=VELVET, segments=12)
    with p.group(at=(0, 3.9, 0)):
        p.box((0.7, 1.6, 0.9), at=(1.35, 0, 0), bevel=0.2, color=BERRY)
        p.box((1.7, 1.4, 0.8), at=(0.2, 0, 0), bevel=0.35, color=PAGE)
        p.capsule(0.3, 2.0, at=(-1.4, 0.42, 0), axis="x", color=PAGE)
        p.capsule(0.27, 1.1, at=(0.1, 0.85, 0), rot=(0, 0, 60), axis="x", color=PAGE)
        for y in (-0.05, -0.45):
            p.capsule(0.25, 0.9, at=(-0.55, y, -0.18), axis="x", color=PAGE)
        p.button(0.2, at=(1.35, 0, -0.47), rot=(-90, 0, 0), color=FLAME, parts=False)


@prop("haunt_cogs", file="manor")
def cogs(p):
    """Two brass cog wheels that turn against each other, 7 studs high. They stand upright and face the front."""
    for x, y, size, teeth, period, tone in ((-1.1, 2.9, 2.7, 14, 14, BRASS), (2.75, 5.35, 1.75, 9, -9, "C77F4A")):
        turn = p.decor("Spin", (x, y, 0), (0, 0, 1), period=period)
        spokes = [block((size * 1.75, 0.5, 0.42), rot=(0, 0, a)) for a in (0, 90)]
        ring = [block((size * 0.8, 0.62, 0.5), (size * 0.8 * math.cos(math.radians(a)), size * 0.8 * math.sin(math.radians(a)), 0), (0, 0, a + 90)) for a in range(0, 360, 60)]
        p.prism(gear(size, teeth), 0.6, at=(x, y, 0), bevel=0.1, look="gloss", color=tone, decor=turn, parts=[*ring, *spokes[:1]])
        p.cylinder(0.45, 0.9, at=(x, y, 0), axis="z", color=BERRY, segments=14)
    p.box((0.5, 5.6, 0.4), foot=(1.0, 0, 0.55), rot=(0, 0, -8), color=VELVET, parts=[block((0.5, 5.6, 0.4))])
    p.box((5.5, 0.6, 1.4), foot=(0, 0, 0.3), bevel=0.14, color=VELVET)


@prop("haunt_page_leaf", file="manor")
def leaf(p):
    """A loose page that blew out of the book, curled at two corners."""
    p.sheet([(-1.1, -1.5), (1.1, -1.5), (1.1, 1.5), (-1.1, 1.5)], 0.12, at=(0, 0.35, 0), rot=(-90, 0, 0), curl=50, color=PAGE, parts=[block((2.2, 2.9, 0.14))])
    for i in range(4):
        p.box((1.4 - 0.4 * (i == 3), 0.05, 0.13), at=(-0.2 * (i == 3), 0.44, -0.8 + 0.5 * i), bevel=0.01, color=LILAC, parts=False)
