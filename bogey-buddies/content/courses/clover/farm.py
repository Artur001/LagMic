"""What several holes of the farm need: machines of our own, and the usual scenery round a lane."""

import math
from dataclasses import replace

import numpy as np

from golfkit import frames
from golfkit.land import STYLES


def elevator(h, lane, first, count, speed=14.0):
    """`count` sections of hay elevator, 8 studs each, that carry a ball up a slope from `first` studs along the lane."""
    spacing = 1.6
    for i in range(count):
        # Each section lies on the chord between two points of the floor, so that the belt has no gaps on a curved slope.
        rear, front = (np.array(lane.at(first + 8 * (i + end))[:3]) for end in (0, 1))
        way = front - rear
        pitch = math.degrees(math.asin(way[1] / np.linalg.norm(way)))
        at = (*((rear + front) / 2 + (0, 0.05, 0)), pitch, lane.at(first + 8 * i + 4)[4], 0)
        h.place("hay_elevator", at, solid=False)
        flow = h.decor("Flow", at[:3], tuple(way / np.linalg.norm(way) * spacing), spacing / speed * 3)
        h.place("hay_elevator_slats", at, decor=flow, solid=False)
        bed = frames.to_matrix(at) @ frames.to_matrix((0, -0.22, 0))
        h.solid("Box", "Conveyor", frames.to_frame(bed), (5, 0.5, 8.04), power=speed)


def grow(h, seed=1, trees=7, bushes=4, flowers=5, pumpkins=0, region=None, around=2.0):
    """Trees far from the lane, bushes nearer, flowers in clumps, one lucky clover for those who look."""
    h.scatter(["tree_a", "tree_b", "tree_c"], trees, clumps=max(2, trees // 2), scale=(0.75, 1.2), keep_off=6, space=2.0, seed=seed, region=region)
    h.scatter(["bush_a", "bush_b", "bush_a"], bushes, clumps=3, scale=(0.75, 1.15), keep_off=3, seed=seed + 1, region=region)
    h.scatter(["flowers_a", "flowers_b", "tulips"], flowers, clumps=3, scale=(0.8, 1.15), keep_off=around, seed=seed + 2, region=region)
    if pumpkins:
        h.scatter("pumpkin", pumpkins, clumps=1, scale=(0.7, 1.2), keep_off=2.5, seed=seed + 3, region=region)
    h.scatter("lucky_clover", 1, scale=(0.8, 0.9), keep_off=2.5, seed=seed + 4)


def sky(h, *places):
    """Cotton clouds: (name, x, y, z, turn, scale)."""
    for name, x, y, z, turn, scale in places:
        h.place(f"cloud_{name}", (x, y, z, 0, turn, 0), scale)


def fence(h, x, z, turn, count):
    """`count` pieces of picket fence, 8 studs each; (x, z) is the middle of the first one, `turn` its heading."""
    way = math.radians(turn)
    for i in range(count):
        h.stand("picket_8", x + 8 * i * math.cos(way), z - 8 * i * math.sin(way), turn, up=-0.1)


def island(h, **options):
    """The usual meadow on one plate of card less: the plain version has parts to spare for the farm."""
    *plates, last = STYLES["meadow"].layers[:4]
    return h.island(layers=(*plates, replace(last, height=6.0)), **options)
