from golfkit import track
from golfkit.course import hole

from .dress import forest, snowfall, street_lamp
from .tracks import Scarf


@hole("frost_9", "Keep Your Head On", par=3, hint="Up the scarf and into the hat!")
def keep_your_head_on(h):
    deck = h.deck(rails="logs_long")
    lane = deck.lane((0, 21), width=8).straight(33)
    lane.tee()
    scarf = Scarf(h, lane.end())
    scarf.straight(8).left(360, 15.5, rise=11.5, bank=8).left(90, 6.5).straight(9)
    for d in (4, 26, 48, 70):
        scarf.boost(d)
    tummy = Scarf(h, scarf.end(), width=4.6, felt=("7CC4E8", "C9ECFB"), material="Ice", facet=18.0)
    tummy.left(810, 6.5, rise=-11, bank=8)
    green = h.deck(rails="snow")
    exit_ = green.lane((-15.5, -1), 180, width=8).straight(11).right(75, 11).straight(9)
    green.circle(*exit_.xz(-1), 9)
    exit_.cup(-1)
    green.rail(exit_.stretch(0, 40), 1.8)
    tummy.to(exit_.start())
    h.island(margin=15)

    giant = (-15.5, 0, -20, 0, 180, 0)
    h.place("giant_body", giant)
    hop = h.decor("Slide", giant[:3], (0, 5.5, 0), 5, dwell=0.6)
    h.place("giant_head", giant, decor=hop)
    h.place("giant_hat", scarf.at(-4.5))
    h.stand("snowman_builder", 9, -8, turn=120)
    h.stand("snowman_dive", -36, -16, turn=-60)
    street_lamp(h, 8, 14, turn=90)
    h.light((-15.5, 7, -20), "CDEBFF", range=26)
    forest(h, 5, clumps=2, seed=11)
    h.effect("ice_glitter", (-15.5, 6, -20), scale=2)
    snowfall(h, (-15, 20, 0))
    x, z = exit_.xz(-1)
    h.flyover = [
        (x + 6, 9, z + 11, x, 0.5, z),
        (-15.5, 27, 38, -15.5, 16, -20),
        (-52, 25, 2, -15.5, 11, -20),
        (18, 22, -2, -12, 10, -20),
        (0, 10, 34, 0, 1, 12),
    ]
    h.sound("snow", (-12, 4, 0), range=70)
