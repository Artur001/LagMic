"""Ring Road: the lane runs around a tin planet on its own ring. Leave it at the exit or go round once more."""

from golfkit import gadgets, outline
from golfkit.course import hole

from .pieces import FELT

RING, HALF = 19.0, 4.0


@hole("nebula_4", "Ring Road", par=3, hint="Once round the planet, please!")
def ring_road(h):
    start = h.deck(**FELT)
    lane = start.lane((RING, 36), width=8).straight(14).tee()
    ring = h.deck(**FELT)
    way_in = ring.lane(lane.end(), width=8).straight(24)
    ring.circle(0, 0, RING + HALF)
    ring.cut(outline.circle(0, 0, RING - HALF))
    way_out = ring.lane((-RING, 0), 180, width=8).straight(22)
    ring.slope(0, 3.5, about=(0, 22))  # tilted as a whole, like the ring of a real planet
    end = h.deck(**FELT)
    last = end.lane(way_out.end(), width=8).straight(10)
    end.circle(*last.xz(-1, 2), 9.5)
    end.cup(-RING - 3.5, 32)
    gadgets.boost(h, way_in.at(4, lying=True))
    gadgets.boost(h, ring.at(0, -RING, 90, lying=True), power=0.7)
    ring.rail(outline.circle(0, 0, 40), 1.9)
    h.connect(lane.at(-1), way_in.at(2))
    h.connect(way_out.at(-2), last.at(2))
    h.island(around=[start, end])
