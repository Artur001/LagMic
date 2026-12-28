"""What several holes of the farm need: machines of our own, and the usual scenery round a lane."""

import math

import numpy as np

from golfkit import frames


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
