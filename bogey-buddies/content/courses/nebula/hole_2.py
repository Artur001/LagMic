"""Moon Hop: the first hole with little gravity. A kicker throws the ball over a crater; who misses it rolls through."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import FELT, crater as dig


@hole("nebula_2", "Moon Hop", par=2, hint="Up here everything falls slowly.")
def moon_hop(h):
    h.gravity = 0.45
    yard = h.deck(y=5, **FELT)
    lane = yard.lane((0, 6), width=14).straight(16).tee(4)
    ramp = track.jump(h, lane.end(), angle=22, speed=36, width=6)
    for side in (-1, 1):
        yard.open(outline.rect(side * 5.3, -10, 3, 3))
    low = h.deck(y=0, **FELT)
    crater = (0, -26)
    low.circle(*crater, 16.5)
    low.rail(outline.circle(*crater, 20), 1.8)
    dig(h, low, *crater, [(11.5, 0), (8.5, -1.3), (4.5, -1.8)])
    for x, z in ((0, -14), (0, -38)):
        h.connect((x, 0, z), (0, 0, -52 - z))
    x, y, z = ramp.lands(3)[:3]
    low.lane((0, -36), width=9).straight(-38 - z, rise=3).widen(20, 6).straight(24)
    low.cup(2.5, z - 14)
    low.open(outline.rect(0, -10, 15, 4))
    low.rail(outline.rect(0, z - 10, 30, 40), 2.4)
    h.island()
