"""Hole 1: straight over one soft hill to the barn. Nothing moves on the lane; everybody gets in."""

from golfkit.course import hole


@hole("clover_1", "Warm Welcome", par=2, hint="Roll it over the hill, right up to the barn!")
def warm_welcome(h):
    deck = h.deck()
    lane = deck.lane(width=10).straight(47)
    deck.circle(*lane.xz(-4), 9)
    lane.hump(21, 17, 1.0)
    lane.tee(4)
    lane.cup(-4, side=2.6, dish=0.35)
    h.island()
