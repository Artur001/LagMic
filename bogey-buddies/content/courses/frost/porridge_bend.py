from golfkit import outline
from golfkit.course import hole

from .machines import spot


@hole("frost_2", "Porridge Bend", par=2, hint="Round the bowl - or over the spoon!")
def porridge_bend(h):
    deck = h.deck()
    lane = deck.lane((0, 6), width=8).straight(13).left(180, 13, bank=9).straight(9)
    deck.circle(-26, 2, 7.5)
    lane.tee(10)
    deck.cup(-26, 1.2, dish=0.35)
    deck.rail(lane.stretch(11, 56, "right"), 2.5)
    deck.rail(outline.circle(-26, 2, 10), 1.8)
    spoon = (-13, 0, -1.7, 0, 99, 0)
    h.solid("Box", "Metal", spot(spoon, (0, -0.25, 0)), (3.6, 0.5, 18.6))
    for side in (-1, 1):
        h.solid("Box", "Metal", spot(spoon, (side * 1.65, 0.1, 0)), (0.4, 0.8, 18.6))
    deck.open(outline.rect(-13, -1.7, 2.9, 20, 99))
    h.island(hills=[(-13, -5, 9, -2)])
