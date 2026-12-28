from golfkit import outline
from golfkit.course import hole

from .machines import snowball


@hole("frost_5", "Snowball Alley", par=3, hint="Let the snowball pass, then go.")
def snowball_alley(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(12).straight(9, rise=1.5).straight(9)
    lane.left(40, 15, rise=1.5).straight(9).straight(9, rise=1.5).straight(10).right(65, 11).straight(9)
    deck.circle(*lane.xz(-1), 8)
    lane.tee()
    lane.cup(-1)
    deck.rail(outline.circle(*lane.xz(-1), 11), 2)
    deck.rail(lane.stretch(20, 90), 2.2)
    for distance, phase in ((25, 0), (45, 0.35), (62.5, 0.7)):
        snowball(h, lane.at(distance), phase=phase, period=4.4)
        deck.rect(*lane.xz(distance + 4, 5), 4.5, 5, lane.heading(distance + 4))
    h.island()
