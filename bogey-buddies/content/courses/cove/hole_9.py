import math

from golfkit import gadgets, outline
from golfkit.course import hole
from golfkit.gadgets import launch

RING = 20


@hole("cove_9", "The Sock Kraken", par=4, hint="Once around, then feed the kraken!")
def the_sock_kraken(h):
    ring = h.deck()
    lane = ring.lane((0, 0), width=9).straight(14).right(60, 10).left(330, RING, bank=0) if False else None
    start = ring.lane((0, 0), width=9).straight(12).tee(4)
    # Once around the whirlpool, from the south counter-clockwise.
    round_ = ring.lane((0, 0, -12), heading=-90, width=9)
    round_.left(285, RING).straight(5)
    centre = (0, -12 - RING)
    mouth = (centre[0], 7.0, centre[1] )
    at = round_.at(-3)
    isle = h.deck()
    isle.circle(0, -92, 12)
    isle.bowl(0, -92, 11.5, 0.9)
    isle.cup(0, -92)
    away = math.degrees(math.atan2(-(centre[0] - at[0]), -(centre[1] - at[2])))
    gadgets.cannon(h, (*at[:3], 0, away, 0), target=mouth, angle=55, mark=False)
    gulp = h.zone("Cannon", (*mouth, 0, 0, 0), (5, 5, 5), power=1)
    out = (centre[0], 9.5, centre[1] - 3)
    speed = launch(out, (0, 0, -86), 50)
    hic = h.zone("PortalExit", (*out, 50, 0, 0), (1.5, 1.5, 1.5), power=speed)
    h.link(gulp, hic)
    for i, d in enumerate((18, 38, 58, 78)):
        gadgets.pendulum(h, round_.at(d), period=4, angle=21, width=10, phase=i * 0.25)
    h.path = [(0, 0, -4), *[tuple(round_.at(d)[:3]) for d in range(0, 100, 10)], (*mouth,), (0, 0, -92)]
    h.island(around=[isle], margin=14)
