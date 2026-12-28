from golfkit import outline
from golfkit.course import hole

from .dress import forest, snowfall, street_lamp
from .machines import spot


@hole("frost_2", "Porridge Bend", par=2, hint="Round the bowl - or over the spoon!")
def porridge_bend(h):
    deck = h.deck()
    lane = deck.lane((0, 6), width=8).straight(13).left(180, 13, bank=9).straight(9)
    deck.circle(-26, 2, 7.5)
    lane.tee(10)
    deck.cup(-26, 1.2)
    deck.rail(lane.stretch(11, 56, "right"), 2.5)
    deck.rail(outline.circle(-26, 2, 10), 2.1)
    spoon = (-13, 0, -1.7, 0, 99, 0)
    h.place("spoon", spoon)
    h.place("porridge_bowl", (-13, -0.95, -4.6, 0, 0, 0))
    h.zone("Water", (-13, -1.6, -4.6, 0, 0, 0), (13, 1.6, 13))
    deck.open(outline.rect(-13, -1.7, 2.9, 20, 99))
    h.island(hills=[(-13, -5, 9, -2.5)], shape=outline.ellipse(-12, -10, 34, 30))

    h.stand("cottage_c", -20, -33, turn=175, scale=1.15)
    h.stand("cocoa_mug", 11, -13, turn=200)
    h.stand("cottage_a", -41, -10, turn=-75)
    h.stand("snowman_builder", 0, -28, turn=150, scale=1.1)
    h.stand("snowman_headless", -13, 6.5, turn=175, scale=0.85)
    street_lamp(h, -34, 10, turn=-120)
    street_lamp(h, 7, -1, turn=90)
    h.stand("number_sign_2", 7.4, 5, turn=195)
    h.stand("snow_fence", -34.5, -2, turn=90)
    h.light((-13, 4, -5), "FFD9A0", range=18)
    forest(h, 12, seed=3)
    snowfall(h, (-13, 9, -20))
    h.sound("snow", (-13, 3, -8), range=60)
