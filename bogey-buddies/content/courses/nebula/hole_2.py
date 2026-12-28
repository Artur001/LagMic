"""Moon Hop: the first hole with little gravity. A kicker throws the ball over a crater; who misses it rolls through."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import CYAN, FELT, crater, glass_wall, ring

CRATER = (0, -26)


@hole("nebula_2", "Moon Hop", par=2, hint="Up here everything falls slowly.")
def moon_hop(h):
    h.gravity = 0.5
    yard = h.deck(y=5, **FELT)
    lane = yard.lane((0, 6), width=14).straight(16).tee(4)
    ramp = track.jump(h, lane.end(), angle=22, speed=36, width=6)
    yard.open(outline.rect(0, -10, 15, 2.5))
    low = h.deck(y=0, **FELT)
    low.circle(*CRATER, 16.5)
    crater(h, low, *CRATER, [(11.5, 0), (8, -0.9), (4.5, -1.3)])
    for z in (-14, -38):
        h.connect((0, 0, z), (0, 0, -52 - z))
    x, y, z = ramp.lands(3)[:3]
    green = low.lane((0, -36), width=9).straight(-38 - z, rise=3).widen(20, 6).straight(22)
    low.cup(3, z - 13)
    low.open(outline.rect(0, -10, 15, 4))
    low.rail(outline.rect(0, -45, 50, 90), 2.8)
    for side in (-1, 1):
        glass_wall(h, ring(*CRATER, 17.7, 0, 32 * side, 146 * side, 5), 8, neon=CYAN)
        glass_wall(h, [(side * 11.2, 3, z - 4), (side * 11.2, 3, z - 25)], 6, neon=CYAN)
    h.island()
