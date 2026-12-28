"""Meteor Belt: the hard one. Hop over slow meteors in low gravity, or take the long road around."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import FELT

STEP = 0.8


def meteor(h, z, y, period, phase, reach=4.5):
    """A platform of 10 x 9 with grippy dust that glides across the way."""
    slide = h.mover("Slide", (-reach, y, z), (2 * reach, 0, 0), period, phase=phase)
    at = (-reach, y, z, 0, 0, 0)
    h.solid("Box", "Rough", (-reach, y - 0.6, z), (10, 1.2, 9), mover=slide)
    for side in (-1, 1):
        h.solid("Box", "Stone", (-reach + side * 4.7, y + 0.35, z), (0.7, 0.9, 9), mover=slide)
    return slide, at


@hole("nebula_8", "Meteor Belt", par=4, hint="Wait until a meteor drifts by.")
def meteor_belt(h):
    h.gravity = 0.5
    y = 7 * STEP
    start = h.deck(y=y, **FELT)
    lane = start.lane(width=12).straight(14).tee()
    start.open(outline.rect(0, -14, 13, 2.5))
    z, way = -14, [(0, y, -3), (0, y, -13)]
    for i in range(3):
        meteor(h, z - 7, y - STEP, 11, (0.25, 0.75, 0.25)[i])
        way.append((0, y - STEP, z - 7))
        y -= 2 * STEP
        z -= 14
        if i < 2:
            h.solid("Box", "Turf", (0, y - 0.6, z - 4), (11, 1.2, 8))
            for side in (-1, 1):
                h.solid("Box", "Stone", (side * 5.2, y + 0.6, z - 4), (0.8, 1.6, 8))
            way += [(0, y, z - 1.5), (0, y, z - 6.5)]
            z -= 8
    y = 0
    green = h.deck(y=y, **FELT)
    green.lane((0, z), width=12).straight(8)
    green.circle(0, z - 14, 11)
    green.open(outline.rect(0, z, 13, 2.5))
    green.rail(outline.circle(0, z - 14, 20), 2.8)
    green.cup(1, z - 17)
    h.path = [*way, (0, 0, z - 2), (0, 0, z - 8), (1, 0, z - 17)]
    side = start.lane((-4, -7), 90, width=6).straight(4)
    into = green.lane((-14, z - 14), -90, width=6).straight(5)
    road = track.bridge(h, side.end(), rail_height=1.6).straight(10).right(90, 10).straight(12).left(60, 9)
    road.right(120, 9, rise=-1.6).left(60, 9).straight(8, rise=-1).to(into.start())
    h.island(around=[start, green], margin=9)
