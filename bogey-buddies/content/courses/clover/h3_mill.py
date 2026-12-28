"""Hole 3: the first windmill. Straight through its arch when the sails let you, or round the mill in peace."""

from golfkit import gadgets
from golfkit.course import hole


@hole("clover_3", "Mill Street", par=2, hint="Wait for the sails, then go! Or roll around.")
def mill_street(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(60)
    deck.path([(1, -9), (12, -15), (12, -37), (1, -43)], width=7, radius=7)
    deck.circle(*lane.xz(-5, -4), 9)
    lane.tee(3)
    lane.cup(-5, side=-5, dish=0.35)
    gadgets.windmill(h, lane.at(27), period=11, tint="E4572E")
    h.island()
