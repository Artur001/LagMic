"""Hole 4: a pinball clearing. The queen toadstool in the middle throws a brave ball right onto the green."""

from golfkit import outline
from golfkit.course import hole

from . import farm

CLEARING = (0, -33)


@hole("clover_4", "Toadstool Bounce", par=3, hint="Boing! The big red one knows the way.")
def toadstool_bounce(h):
    deck = h.deck()
    x, z = CLEARING
    lane = deck.lane(width=9).straight(20)
    deck.circle(x, z, 17)
    way = deck.lane((x, z), heading=-50, width=9).straight(48)
    deck.circle(*way.xz(-3), 8)
    log = deck.lane((16, -26.5), heading=-38.4, width=3.6).straight(37)
    deck.rail(outline.circle(x, z, 19), 1.8)
    lane.tee(3)
    way.cup(-3, side=-2)
    farm.island(h)
    for name, dx, dz, turn in (
        ("big", -1.6, 0.5, 0),
        ("mid", 8.8, 7.0, 40),
        ("mid", -9.6, 6.4, 150),
        ("small", 11.6, -9.4, 80),
        ("small", -4.6, -10.2, 10),
    ):
        h.place(f"toadstool_{name}", deck.at(x + dx, z + dz, turn))
    # A ring of toadstools for spectators, and the sheep on holiday.
    h.place("log_tunnel", log.at(18), solid=True)
    h.stand("sheep_sun", -21, -20, 210)
    h.stand("number_sign_4", 8.4, -8, 200)
    for dx, dz, s, name in ((-22, -44, 1.2, "big"), (-26, -38, 1.1, "mid"), (-18, -53, 1.0, "small"), (24, -20, 0.9, "mid")):
        h.stand(f"toadstool_{name}", dx, dz, dx * 7, s, up=-0.2, solid=False)
    h.stand("bee_hive", -11, -9, 200)
    h.stand("paper_sun", 8, -66, 170, 0.9)
    h.stand("sunflowers", 15, -12, 190)
    farm.grow(h, 12, trees=8, bushes=4, flowers=5)
    farm.sky(h, ("a", -34, 8, -74, 15, 1.1), ("b", 50, 6, -28, 0, 1.2), ("c", 30, 6, -100, 0, 1.0))
    h.sound("meadow", (0, 3, -33), range=60)
