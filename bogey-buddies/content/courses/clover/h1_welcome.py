"""Hole 1: straight over one soft hill to the barn. Nothing moves on the lane; everybody gets in. A ball that is much too
fast knocks at the barn door and rolls back down to the cup."""

from golfkit import outline
from golfkit.course import hole

from . import farm


BARN = 1.0


@hole("clover_1", "Warm Welcome", par=2, hint="Roll it over the hill. Too fast? Knock, knock!")
def warm_welcome(h):
    deck = h.deck()
    lane = deck.lane(width=10).straight(47)
    deck.circle(*lane.xz(-4), 9)
    drive = deck.lane((BARN, -44), width=6).straight(8).straight(10, rise=1.5)
    deck.open(outline.rect(BARN, -62.3, 5.6, 2))
    lane.hump(21, 17, 1.0)
    deck.rail(drive.stretch(5, 18), 2.2)
    lane.tee(4)
    deck.rail(lane.stretch(-3, 9), 2.2)
    lane.cup(-4, side=2.6)
    farm.island(h, shape=outline.rect(1, -66, 48, 26), wild=0.7)

    # The barn at the end of the lane, with the silo, the tractor's shed corner and washing in the wind.
    h.place("barn", (BARN, drive.end()[1] - 0.05, -70.1, 0, 180, 0))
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
    h.corner("corner_picnic", 12.2, -2.7, 205, lie=True)
    h.corner("corner_mole", -11.7, -2.7, 215, lie=True)
    h.corner("button_snail", 8, 2.6, 160, 0.9)
    h.place("balloon_sheep", (-30, 10, -64, 0, 165, 0), decor=farm.float_(h))
    farm.sky(h, ("a", -34, 6, -70, 20, 1.1), ("c", 40, 14, -88, -10, 1.0), ("b", 32, -4, -30, 0, 1.0))
    h.effect("pollen", (0, 4, -24))
    h.sound("meadow", (0, 3, -40), range=60)
