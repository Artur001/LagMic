"""Lift Off: a straight launch pad with a booster on its right half, a small hill and a green shaped like a star."""

import math

from golfkit import gadgets, outline
from golfkit.course import hole

from .pieces import FELT


@hole("nebula_1", "Lift Off", par=2, hint="The arrows give your ball a push.")
def lift_off(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=9).straight(36).tee()
    x, z = lane.xz(-1)
    z -= 9
    points = []
    for i in range(10):
        a, r = math.radians(36 * i), 14.5 if i % 2 == 0 else 8.6
        points.append((x - r * math.sin(a + math.pi), z - r * math.cos(a + math.pi)))
    star = outline.polygon(points)
    deck.polygon(points)
    lane.hump(21, 11, 0.9)
    deck.rail(lane.stretch(12, 34), 1.9)
    gadgets.boost(h, lane.at(11, 2.1, lying=True))
    deck.cup(x - 4.5, z - 1.5, dish=0.35)
    deck.rail(star, 1.6)
    h.island()
