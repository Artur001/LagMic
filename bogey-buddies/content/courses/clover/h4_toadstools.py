"""Hole 4: a pinball clearing. The queen toadstool in the middle throws a brave ball right onto the green."""

from golfkit import outline
from golfkit.course import hole

CLEARING = (0, -33)


@hole("clover_4", "Toadstool Bounce", par=3, hint="Boing! The big red one knows the way.")
def toadstool_bounce(h):
    deck = h.deck()
    x, z = CLEARING
    lane = deck.lane(width=9).straight(20)
    deck.circle(x, z, 17)
    way = deck.lane((x, z), heading=-50, width=9).straight(24).straight(24, rise=1.6)
    deck.circle(*way.xz(-3), 8)
    deck.lane((16, -26.5), heading=-38.4, width=3.6).straight(37, rise=1.4)
    deck.rail(outline.circle(x, z, 19), 1.8)
    lane.tee(3)
    way.cup(-3, dish=0.4)
    h.island()
    for name, dx, dz, turn in (("big", -1.6, 0.5, 0), ("mid", 8.8, 7.0, 40), ("mid", -9.6, 6.4, 150), ("small", 6.2, -9.6, 80), ("small", -7.5, -8.8, 10)):
        h.place(f"toadstool_{name}", deck.at(x + dx, z + dz, turn))
