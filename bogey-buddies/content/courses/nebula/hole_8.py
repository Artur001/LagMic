"""Meteor Belt: the hard one. Hop over slow meteors in low gravity, or take the long road around."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import FELT

STEP = 0.8


def meteor(h, z, y, period, phase, reach=5.0):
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
    start.open(outline.rect(0, -14, 9, 3))
    z, decks = -14, [start]
    for i in range(3):
        meteor(h, z - 7, y - STEP, 11, (0.25, 0.75, 0.25)[i])
        y -= 2 * STEP
        z -= 14
        if i < 2:
            islet = h.deck(y=y, **FELT)
            islet.lane((0, z), width=10).straight(7)
            islet.open(outline.rect(0, z, 8, 3) | outline.rect(0, z - 7, 8, 3))
            h.connect((0, y + 2 * STEP, z + 14), (0, y, z - 2))
            decks.append(islet)
            z -= 7
    y = 0
    green = h.deck(y=y, **FELT)
    green.lane((0, z), width=12).straight(8)
    green.circle(0, z - 14, 11)
    green.open(outline.rect(0, z, 10, 3))
    h.connect((0, 2 * STEP, z + 14), (0, y, z - 2))
    green.cup(0, z - 17)
    decks.append(green)
    side = start.lane((-4, -8), 90, width=6).straight(4)
    into = green.lane((-14, z - 12), -90, width=6).straight(5)
    road = track.bridge(h, side.end()).straight(8).right(90, 13)
    road.straight(40, rise=-3).to(into.start())
    h.island(around=[start, green], margin=9)
