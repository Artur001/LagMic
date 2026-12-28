"""What several holes of the farm need: machines of our own, and the usual scenery round a lane."""

import math
from dataclasses import replace

import numpy as np

from golfkit import frames
from golfkit.land import STYLES


def elevator(h, lane, first, count, speed=14.0, prop="hay_elevator", slats="hay_elevator_slats"):
    """`count` sections of hay elevator (or of the brook), 8 studs each, that carry a ball up a slope from `first` studs along the lane."""
    spacing = 1.6
    for i in range(count):
        # Each section lies on the chord between two points of the floor, so that the belt has no gaps on a curved slope.
        rear, front = (np.array(lane.at(first + 8 * (i + end))[:3]) for end in (0, 1))
        way = front - rear
        pitch = math.degrees(math.asin(way[1] / np.linalg.norm(way)))
        at = (*((rear + front) / 2 + (0, 0.05, 0)), pitch, lane.at(first + 8 * i + 4)[4], 0)
        h.place(prop, at, solid=False)
        flow = h.decor("Flow", at[:3], tuple(way / np.linalg.norm(way) * spacing), spacing / speed * 3)
        h.place(slats, at, decor=flow, solid=False)
        _belt(h, lane, first + 8 * i, speed)


def _belt(h, lane, start, speed):
    """What the ball feels of one section: short pieces that follow the floor, so nothing can get stuck between two."""
    for piece in range(4):
        rear, front = (np.array(lane.at(start + 2 * (piece + end))[:3]) for end in (0, 1))
        pitch = math.degrees(math.asin((front - rear)[1] / np.linalg.norm(front - rear)))
        top = (*((rear + front) / 2 + (0, 0.08, 0)), pitch, lane.at(start + 2 * piece + 1)[4], 0)
        bed = frames.to_matrix(top) @ frames.to_matrix((0, -0.25, 0))
        h.solid("Box", "Conveyor", frames.to_frame(bed), (5, 0.5, 2.04), power=speed)


def grow(h, seed=1, trees=7, bushes=4, flowers=5, pumpkins=0, region=None, around=2.0, daisies=7, wool=True):
    """Trees far from the lane, bushes nearer, flowers in clumps, one lucky clover for those who look.
    `wool` is for holes that have triangles to spare: a tree of wool costs twice a felt one."""
    # What the hole has put up by hand keeps its place.
    for record, size in h.prop_sizes():
        x, _, z = record["at"][:3]
        h.land.taken.append((x, z, max(size[0], size[2]) / 2 * record.get("scale", 1)))
    # No round tree tops beside the tee, where they would fill half the picture.
    tee = [(h.tee[0] + side, h.tee[2] - 1, 11) for side in (-15, 15)]
    h.land.taken.extend(tee)
    h.scatter(
        ["tree_a", "tree_b", "tree_c"],
        trees,
        clumps=max(2, trees // 2),
        scale=(0.75, 1.2),
        keep_off=6,
        space=2.0,
        seed=seed,
        region=region,
    )
    h.land.taken = [place for place in h.land.taken if place not in tee]
    h.scatter(["bush_a", "bush_b", "bush_a"], bushes, clumps=3, scale=(0.75, 1.15), keep_off=3, seed=seed + 1, region=region)
    h.scatter(
        ["flowers_a", "flowers_b", "tulips"],
        flowers,
        clumps=3,
        scale=(0.8, 1.15),
        keep_off=around,
        seed=seed + 2,
        region=region,
    )
    if daisies:
        h.scatter("daisies", daisies, scale=(0.8, 1.2), keep_off=2.5, seed=seed + 5)
    if pumpkins:
        h.scatter("pumpkin", pumpkins, clumps=1, scale=(0.7, 1.2), keep_off=2.5, seed=seed + 3, region=region)
    h.scatter("lucky_clover", 1, scale=(0.8, 0.9), keep_off=2.5, seed=seed + 4)
    # Every other round tree is a ball of wool.
    round_trees = [record for record, _ in h.land.strewn if record["prop"] == "tree_a"]
    for record in round_trees[::2] if wool else ():
        record["prop"], record["scale"] = "tree_wool", round(record.get("scale", 1) * 0.95, 3)


def sky(h, *places):
    """Cotton clouds: (name, x, y, z, turn, scale)."""
    for name, x, y, z, turn, scale in places:
        h.place(f"cloud_{name}", (x, y, z, 0, turn, 0), scale)


def float_(h):
    """A motion for what hangs in the sky: slowly up and down."""
    return h.decor("Slide", (0, 0, 0), (0, 2.2, 0), 9)


def fence(h, x, z, turn, count):
    """`count` pieces of picket fence, 8 studs each; (x, z) is the middle of the first one, `turn` its heading."""
    way = math.radians(turn)
    for i in range(count):
        h.stand("picket_8", x + 8 * i * math.cos(way), z - 8 * i * math.sin(way), turn, up=-0.1)


def island(h, **options):
    """The usual meadow on one plate of card less: the plain version has parts to spare for the farm. Patches of
    meadow in another green are sewn on."""
    *plates, last = STYLES["meadow"].layers[:4]
    return h.island(layers=(*plates, replace(last, height=6.0)), tones=("3F8C3E", "86A53E"), patches=1.5, **options)
