"""Hole 1: straight over one soft hill to the barn. Nothing moves on the lane; everybody gets in."""

from golfkit import outline
from golfkit.course import hole

from . import farm


@hole("clover_1", "Warm Welcome", par=2, hint="Roll it over the hill, right up to the barn!")
def warm_welcome(h):
    deck = h.deck()
    lane = deck.lane(width=10).straight(47)
    deck.circle(*lane.xz(-4), 9)
    lane.hump(21, 17, 1.0)
    lane.tee(4)
    deck.rail(lane.stretch(-3, 9), 2.2)
    lane.cup(-4, side=2.6)
    farm.island(h, shape=outline.rect(1, -66, 48, 26), wild=0.7)

    # The barn at the end of the lane, with the silo, the tractor's shed corner and washing in the wind.
    h.stand("barn", 1, -70, 180)
    h.stand("silo", 17, -69, 150)
    h.stand("paper_sun", -20, -56, 160)
    h.stand("clothes_line", -17, -34, 115)
    farm.fence(h, -13.5, -57, 180, 1)
    farm.fence(h, 16, -58, 0, 1)
    for x, z in ((12.4, -57.5), (14.6, -56.6), (13.2, -55)):
        h.stand("milk_churn", x, z, 30, solid=False)
    h.stand("apple_tree", 17, -27, 160)
    h.stand("hen", 11, -19, 100)
    h.stand("hen", 13.4, -16.8, 230, 0.8)
    h.stand("signpost_farm", -9, -9, 165, 0.9)
    h.stand("number_sign_1", 8.6, -9.5, 200)
    h.stand("field_wheat", 21.5, -44, 100)
    h.stand("sunflowers", -11, -52, 200)
    farm.grow(h, 3, trees=6, bushes=4, flowers=5)
    farm.sky(h, ("a", -34, 6, -70, 20, 1.1), ("c", 40, 14, -88, -10, 1.0), ("b", 32, -4, -30, 0, 1.0))
    h.effect("pollen", (0, 4, -24))
    h.sound("meadow", (0, 3, -40), range=60)
