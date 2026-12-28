from golfkit import track
from golfkit.course import hole

from .tracks import Scarf


@hole("frost_9", "Keep Your Head On", par=3, hint="Up the scarf and into the hat!")
def keep_your_head_on(h):
    deck = h.deck()
    lane = deck.lane((0, 6), width=8).straight(18)
    lane.tee()
    scarf = Scarf(h, lane.end())
    scarf.straight(8).left(360, 15.5, rise=11.5, bank=8).left(90, 6.5).straight(9)
    for d in (4, 26, 48, 70):
        scarf.boost(d)
    tummy = Scarf(h, scarf.end(), width=4.6, felt=("7CC4E8", "C9ECFB"), material="Ice", facet=18.0)
    tummy.left(810, 6.5, rise=-11, bank=8)
    green = h.deck()
    exit_ = green.lane((-15.5, -1), 180, width=8).straight(11).right(75, 11).straight(9)
    green.circle(*exit_.xz(-1), 9)
    exit_.cup(-1)
    green.rail(exit_.stretch(0, 40), 1.8)
    tummy.to(exit_.start())
    h.island()
