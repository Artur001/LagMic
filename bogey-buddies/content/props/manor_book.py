"""Midnight Manor: the book itself. Every hole stands on an open double page, and pop-up hills and small paper things
fold up around it. Also the mice's cottages, the secret way that two of the holes have."""

import math

import numpy as np

from golfkit.props import prop
from golfkit.shapes import block, orb, rod, star, triangle

from .manor_scenery import BERRY, BONE, FLAME, LILAC, MINT, PAGE, PUMPKIN, VELVET

PAPER, PRINT = "C4A48E", "9A6F78"
GOLD = {"color": "E0A63A", "look": "gloss"}

# How wide and long the double page of every hole is: its land and a margin around it.
SPREADS = {1: (92, 124), 2: (104, 100), 3: (96, 104), 4: (96, 140), 5: (112, 130), 6: (112, 112), 7: (104, 132), 8: (104, 144), 9: (112, 140)}


def _spread(number, wide, long):
    @prop(f"haunt_spread_{number}", file="manor")
    def spread(p):
        """An open book seen from above, its spine along the hole. The origin is the middle of the paper's surface."""
        p.handmade = 0
        p.box((wide + 5, 1.1, long + 5), at=(0, -4.2, 0), bevel=0.4, color=BERRY)
        half = wide / 2
        for side in p.mirror("x"):
            # The pages swell beside the spine and thin out towards the edge.
            swell = [(half * s, -0.1 + 0.75 * math.sin(math.pi * s**0.6)) for s in np.linspace(0.03, 1, 9)]
            p.prism([(0.2, -3.7), (0.2, -0.9), *swell, (half + 0.5, -3.7)], long, bevel=0.1, color=PAPER, parts=[block((half - 0.2, 3.7, long), (half / 2 + 0.1, -1.85, 0))])
            for y in (-3.1, -2.3, -1.5):
                p.box((half, 0.16, long + 0.14), at=(half / 2 + 0.45 + 0.1 * y, y, 0), color="A98672", parts=[block((half, 0.16, long + 0.2), (half / 2 + 0.3, 0, 0))] if y == -2.3 else False)
            for z in p.mirror("z"):
                p.prism([(0, 0), (-5, 0), (0, 5)], 1.5, at=(half + 2.7, -4.1, long / 2 + 2.7), rot=(90, 0, 0), bevel=0.1, parts=[block((3.2, 3.2, 1.5), (-1.6, 1.6, 0))], **GOLD)
            # What is printed there: a picture frame at the edge.
            p.box((0.5, 0.1, long - 7), at=(half - 3.2, 0.2, 0), color=PRINT)
        for z in p.mirror("z"):
            p.box((wide - 6, 0.1, 0.5), at=(0, 0.2, long / 2 - 3.2), color=PRINT)
        # A ribbon marks the page and hangs out at the front.
        p.box((2.6, 0.14, 16), at=(half * 0.3, 0.5, -long / 2 + 5), color=PUMPKIN, material="Fabric")
        p.box((2.6, 9, 0.2), at=(half * 0.3, -3.6, -long / 2 - 3), rot=(4, 0, 0), color=PUMPKIN, material="Fabric")


for _number, _size in SPREADS.items():
    _spread(_number, *_size)


def _hills(name, words, layers):
    @prop(name, file="manor")
    def hills(p):
        p.handmade = 0
        for i, (x, radius, squash, z, color, rim) in enumerate(layers):
            arc = np.linspace(0, math.pi, 13)
            curve = [(x + radius * math.cos(a), -0.8 + radius * squash * math.sin(a)) for a in arc]
            p.prism([*curve], 0.35, at=(0, 0, z), bevel=0.08, color=color, parts=[rod(radius * 0.985, 0.4, (x, -0.8 - radius * (1 - squash), 0), (90, 0, 0))] )
            edge = [(x + (radius + 0.28) * math.cos(a), -0.8 + (radius * squash + 0.28) * math.sin(a)) for a in arc]
            p.prism([*edge], 0.2, at=(0, 0, z + 0.2), bevel=0.04, color=rim, parts=[rod(radius + 0.22, 0.2, (x, -0.8 - radius * (1 - squash), 0), (90, 0, 0))])
        p.prism(star(0.7), 0.25, at=(layers[-1][0] + 0.3, layers[-1][1] * layers[-1][2] + 1.6, layers[-1][3]), look="neon", color=FLAME, parts=[orb(0.45)])
        p.cylinder(0.05, 1.5, at=(layers[-1][0] + 0.3, layers[-1][1] * layers[-1][2] + 0.2, layers[-1][3]), color=BONE, segments=6, parts=False)

    hills.__doc__ = words


# x, radius, how much of a circle is seen, z, colour, colour of the cut edge
_hills("haunt_hills_a", "Three pop-up hills one behind the other, 17 wide and 6 high, with pale cut edges.",
       [(-4.5, 4.2, 1, -1.6, "4F9A83", MINT), (3.8, 5.0, 1, 0, "3E6FA0", BONE), (-1.2, 6.6, 1, 1.6, VELVET, LILAC)])  # fmt: skip
_hills("haunt_hills_b", "Two pop-up hills, 12 wide and 4 high.", [(2.8, 3.2, 1, -0.9, "5BA38B", MINT), (-1.4, 4.4, 1, 0.9, "4A5FA5", BONE)])


@prop("haunt_tuft", file="manor")
def tuft(p):
    """Folded paper grass with a flower that glows, 2 studs wide."""
    for x, high, lean, color in ((-0.6, 1.3, 14, "4F9A83"), (0.05, 1.8, -4, "6BB79B"), (0.7, 1.2, -18, "4F9A83")):
        p.prism([(-0.42, 0), (0.42, 0), (0, high)], 0.16, at=(x, -0.1, 0.12 * x), rot=(0, 25 * x, lean), bevel=0.03, color=color, parts=[block((0.45, high, 0.16), (0, high / 2, 0))])
    p.prism(star(0.5, 0.25), 0.2, at=(0.0, 1.95, -0.1), rot=(-20, 0, 10), look="neon", color=FLAME, bevel=0.03, parts=[orb((0.36, 0.36, 0.14))])


@prop("haunt_mousehole", file="manor")
def mousehole(p):
    """A mouse's cottage that sits astride a rail, 3.6 wide and 4.6 high, its door on the lane and big enough for a
    ball. The origin is on the floor at the inner face of the rail, the front looks into the lane."""
    p.handmade = 0
    door = [(-0.95, 0), (0.95, 0), (0.95, 0.75)] + [(0.95 * math.cos(a), 0.75 + 0.95 * math.sin(a)) for a in np.linspace(0.25, math.pi - 0.25, 7)] + [(-0.95, 0.75)]
    p.box((3.4, 2.7, 1.9), foot=(0, 0, 0.85), bevel=0.12, color="F0A66B")
    p.prism([(-2.2, 0), (2.2, 0), (0, 2.0)], 2.6, at=(0, 2.6, 0.8), bevel=0.14, color=BERRY, parts=[block((2.95, 0.4, 2.6), (s * 1.02, 1.0, 0), (0, 0, -s * 42)) for s in (-1, 1)] + [block((2.0, 1.2, 2.0), (0, 0.4, 0))])
    p.prism([(x * 1.3, y * 1.17) for x, y in door], 0.4, at=(0, 0, -0.05), bevel=0.08, parts=[block((2.5, 1.0, 0.4), (0, 0.5, 0)), rod(1.24, 0.4, (0, 0.95, 0), (90, 0, 0))], **GOLD)
    p.prism(door, 0.5, at=(0, 0.02, -0.08), bevel=0.02, look="neon", color=MINT, parts=[block((1.9, 0.9, 0.5), (0, 0.45, 0)), rod(0.95, 0.5, (0, 0.8, 0), (90, 0, 0))])
    p.cylinder(0.42, 0.3, at=(0, 3.35, -0.55), axis="z", bevel=0.06, segments=16, color=FLAME, look="neon")
    p.box((0.5, 1.5, 0.5), at=(1.1, 4.0, 1.0), rot=(0, 0, -6), bevel=0.08, color=PAGE)
    p.box((1.9, 0.08, 1.2), at=(0, 0.04, -0.95), color=PUMPKIN, material="Fabric")
    # Two garden posts: a ball that only rolls along the rail bumps past, one that comes across the lane gets in.
    for _ in p.mirror("x"):
        p.capsule(0.32, 1.5, at=(1.45, 0.65, -0.55), color=PAGE, solid="Wood")
        p.ball(0.36, at=(1.45, 1.45, -0.55), color=PUMPKIN, detail=2)
        p.solid("Box", "Wood", (0.5, 1.2, 0.7), at=(1.45, 0.6, -0.2))


@prop("haunt_down_arrow", file="manor")
def down_arrow(p):
    """A glowing arrow, 5 high, that bobs over a hole in the floor: down here!"""
    p.handmade = 0
    bob = p.decor("Slide", (0, 0, 0), (0, 1.4, 0), period=2.4)
    shape = [(0, 0), (2.5, 2.5), (1.1, 2.5), (1.1, 5), (-1.1, 5), (-1.1, 2.5), (-2.5, 2.5)]
    flat = [block((2.2, 2.6, 0.7), (0, 3.7, 0)), *triangle([(-2.5, 2.5), (2.5, 2.5), (0, 0)], 0.7)]
    p.prism(shape, 0.7, bevel=0.15, look="neon", color="36D9A0", decor=bob, parts=flat)
    p.prism([(x * 1.16, 2.5 + (y - 2.5) * 1.12) for x, y in shape], 0.4, at=(0, 0, 0.2), bevel=0.1, color=VELVET, decor=bob, parts=False)
