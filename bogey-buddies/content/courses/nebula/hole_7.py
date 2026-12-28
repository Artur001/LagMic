"""Tube Station: three glass tunnels. Express behind a gate, City with a bend, Scenic once around the station."""

import math

from golfkit import gadgets, outline
from golfkit.course import hole

from .pieces import CYAN, FELT, LIME, PINK, tunnel


@hole("nebula_7", "Tube Station", par=3, hint="Which train will you take?")
def tube_station(h):
    top, low = h.deck(y=7, **FELT), h.deck(**FELT)
    lane = top.lane(width=10).straight(9).widen(20, 8).straight(5).tee()
    gadgets.gate(h, top.at(0, -20.5), width=6, period=5, open_share=0.52)
    low.rect(-4, -66, 32, 26)

    def line(entry, points, turn, neon, hoops=1, run=4.0):
        """One tunnel from the platform to the hall below; `turn` is the way the ball leaves it."""
        platform = top.lane(entry, width=5).straight(4)
        x, _, z = platform.at(-1)[:3]
        way = [(x, 7, z), (x, 7, z - 1.5), *points]
        tunnel(h, way, neon=neon, hoops=hoops)
        top.join(platform.end(), 5)
        exit = low.lane((points[-1][0], points[-1][2]), turn, width=5).straight(run)
        low.join(exit.start(), 5)
        h.connect((x, 7, z), exit.at(1))

    line((0, -21), [(0, 0, -50)], 0, CYAN)
    line((-7, -21), [(-11, 4.5, -33), (-17, 2, -41), (-17, 0, -50)], 0, PINK)
    around, count = [], 12
    for i in range(count + 1):
        a = 2 * math.pi * i / count
        around.append((7 + 9.5 * (1 - math.cos(a)), 6.7 - 5.2 * i / count, -28 - 9.5 * math.sin(a)))
    line((7, -21), [*around[:-1], (7, 1.4, -30), (7, 0, -50)], 0, LIME, hoops=2)
    low.cut(outline.circle(0.4, -61, 1.5))  # the station clock stands between Express and the cup
    low.cup(-3.5, -70)
    h.island()
