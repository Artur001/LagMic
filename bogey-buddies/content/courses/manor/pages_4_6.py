from golfkit import gadgets
from golfkit.course import hole

from .looks import floor


@hole("manor_4", "Grandfather's Clock", par=3, hint="Tick: wait. Tock: go!")
def grandfathers_clock(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(42).right(85, 14, bank=9).straight(12).tee()
    deck.circle(*lane.xz(-1), 8.5)
    lane.cup(-1, dish=0.4)
    deck.rail(lane.stretch(36, 74, "left"), 2)
    gadgets.pendulum(h, lane.at(20), period=5)
    h.island()


@hole("manor_5", "Three Mirrors", par=3, hint="One mirror shows the flag.")
def three_mirrors(h):
    hall = floor(h)
    hall.polygon([(-5, 1), (5, 1), (5, -9), (15, -16), (15, -34), (-15, -34), (-15, -16), (-5, -9)], heading=0)
    hall.tee(0, -3)
    top = floor(h, y=5)
    top.circle(0, -66, 10)
    good = top.lane((0, -44), width=8).straight(14)
    right = top.lane((29, -30), width=8).straight(24).left(90, 12).straight(12)
    left = top.lane((-29, -24), width=8).straight(16).right(50, 11).left(50, 11).right(90, 11).straight(10)
    top.cup(0, -66, dish=0.45)
    for x, way, tint in ((-10, good, "9FFFD0"), (0, right, "FF8B3D"), (10, left, "B98CFF")):
        gadgets.portal_pair(h, hall.at(x, -31.5), way.at(2.5), tint=tint)
    h.island()


@hole("manor_6", "Pumpkin Belly", par=2, hint="Everything rolls to the middle.")
def pumpkin_belly(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(18).tee()
    x, z = 0, -34
    deck.circle(x, z, 17)
    deck.bowl(x, z, 17, 1.6)
    deck.cup(x, z, dish=0.3)
    for bx, bz in ((-8, -28), (8, -28), (-6, -43), (6, -43)):
        gadgets.bumper(h, deck.at(bx, bz))
    h.island()
