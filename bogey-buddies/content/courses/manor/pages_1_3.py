from golfkit import gadgets, outline
from golfkit.course import hole

from .looks import floor


@hole("manor_1", "Page One", par=2, hint="Around the pumpkins, either side.")
def page_one(h):
    deck = floor(h)
    lane = deck.lane(width=9).straight(15).left(55, 15).right(55, 15).straight(10).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1, dish=0.45)
    deck.cut(outline.ellipse(*lane.xz(29, 0.9), 1.3, 2.6, lane.heading(29)))
    h.island()


@hole("manor_2", "Bookworm Bend", par=2, hint="Bounce off the big atlas. Or find the worm's own way.")
def bookworm_bend(h):
    deck = floor(h)
    deck.polygon([(-6, 1), (5, 1), (5, -28), (34, -28), (34, -38), (4, -38), (-6, -28)], heading=0)
    deck.circle(33, -33, 8.5)
    deck.lane((4, -10.4), heading=-49, width=3.6).straight(27)
    deck.tee(-3.2, -3.6)
    deck.cup(33, -34, dish=0.35)
    h.island()


@hole("manor_3", "Mirror, Mirror", par=2, hint="Step into the mirror. Its twin is on the balcony.")
def mirror_mirror(h):
    hall = floor(h)
    lane = hall.lane(width=8).straight(31).tee()
    balcony = floor(h, y=5)
    walk = balcony.lane((17, -6), width=8).straight(17).left(80, 12).straight(8)
    balcony.circle(*walk.xz(-1), 8.5)
    walk.cup(-1, dish=0.4)
    gadgets.portal_pair(h, lane.at(28.5), walk.at(2.5), tint="9FFFD0")
    h.island()
