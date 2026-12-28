"""What several holes of the farm need: machines of our own, and the usual scenery round a lane."""

import math

from golfkit import frames


def elevator(h, lane, first, count, speed=14.0):
    """`count` sections of hay elevator, 8 studs each, that carry a ball up a slope from `first` studs along the lane."""
    spacing = 1.6
    for i in range(count):
        at = lane.at(first + 4 + 8 * i, lying=True)
        base = frames.to_matrix(at)
        along = tuple(base[:3, :3] @ (0, 0, -spacing))
        h.place("hay_elevator", at, solid=False)
        flow = h.decor("Flow", at[:3], along, spacing / speed * 3)
        h.place("hay_elevator_slats", at, decor=flow, solid=False)
        h.solid("Box", "Conveyor", frames.to_frame(base @ frames.to_matrix((0, -0.22, 0))), (5, 0.5, 8), power=speed)
