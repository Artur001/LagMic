"""Hole 5: an S round the brook over the footbridge, or straight over the water from the grassy ramp."""

from golfkit import outline
from golfkit.course import hole

from . import farm


@hole("clover_5", "Brook Hop", par=3, hint="Hop over the brook, or take the little bridge.")
def brook_hop(h):
    high = h.deck()
    lane = high.lane((0, 3, 3), width=10).straight(20).straight(7, rise=1.3)
    safe = high.path([(3, 3, -8), (15, 3, -8), (15, 0, -22.6)], width=7, radius=5)
    high.open(outline.rect(0, -24, 9.6, 1))
    # Whoever jumps too short lands on the belt, which carries the ball to the bridge.
    low = h.deck()
    down = low.lane(safe.end(), width=7).straight(27.4)
    gutter = low.lane((-6, 0, -26.5), heading=-90, width=5.6).straight(19)
    landing = low.lane((0, 0, -35.5), width=12).straight(20).left(60, 11).straight(17)
    low.path([(15, -44), (15, -50), (2, -56)], width=7, radius=5)
    lane.tee(3)
    low.circle(*landing.xz(-3), 8)
    landing.cup(-4, side=2.5)
    farm.elevator(h, gutter, 0.6, 2, speed=9)
    brook = outline.blob([(-34, -36), (-20, -31.5), (0, -31), (24, -31), (40, -26), (40, -33), (24, -34), (0, -34), (-20, -37)])
    h.connect(lane.at(-1), landing.at(4))
    h.island(ponds=[brook])
