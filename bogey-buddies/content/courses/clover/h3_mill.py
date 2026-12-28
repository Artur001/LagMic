"""Hole 3: the first windmill. Straight through its arch when the sails let you, or round the mill in peace."""

from golfkit import gadgets, outline
from golfkit.course import hole

from . import farm


@hole("clover_3", "Mill Street", par=2, hint="Wait for the sails, then go! Or roll around.")
def mill_street(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(60)
    deck.path([(1, -9), (12, -15), (12, -37), (1, -43)], width=7, radius=7)
    deck.circle(*lane.xz(-5, -4), 9)
    lane.tee(3)
    lane.cup(-5, side=-5)
    gadgets.windmill(h, lane.at(27), period=11, tint="E4572E")
    farm.island(h, shape=outline.rect(18, -26, 26, 30))
    # The mill has a cat on its balcony and flour at its door; the sheep has taken the tractor.
    mill = lane.at(27)
    h.place("cat", (-3.1, 5.12, mill[2] + 1.6, 0, 150, 0), 0.75)
    h.stand("flour_sacks", -9.4, -24, 190)
    h.stand("milk_churn", -8.6, -29.5, 0, 0.8, solid=False)
    h.stand("tractor", 23, -20, 160)
    farm.fence(h, 19, -33, 90, 1)
    h.stand("number_sign_3", -8.4, -7, 160)
    h.stand("apple_tree", -19, -31, 150)
    h.stand("paper_sun", 14, -70, 180, 0.9)
    h.stand("field_cabbage", -16, -20, 95)
    farm.grow(h, 8, trees=6, bushes=4, flowers=5)
    h.corner("corner_barrow", -11.2, -1.7, 200)
    h.corner("button_snail", 8.2, 2.4, 205, tint="6EC5FF")
    farm.sky(h, ("a", -30, 8, -74, 15, 1.1), ("b", 36, 4, -58, 0, 1.1), ("c", 10, 12, -100, 5, 1.0))
    h.sound("windmill", (0, 8, -24), range=40)
