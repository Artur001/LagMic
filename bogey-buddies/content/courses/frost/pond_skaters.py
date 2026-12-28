from golfkit import outline
from golfkit.course import hole

from .machines import skater


@hole("frost_3", "Pond Skaters", par=3, hint="Wait for a gap between the skaters.")
def pond_skaters(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(14)
    deck.ellipse(0, -35, 15, 23)
    away = deck.lane((5, -54), -10, width=8).straight(12).left(100, 11).straight(12)
    deck.circle(*away.xz(-1), 8)
    lane.tee()
    away.cup(-1)
    deck.rail(outline.circle(*away.xz(-1), 11), 1.6)
    deck.patch(outline.ellipse(0, -35, 11.2, 19), "Ice")
    for z, phase in ((-22, 0), (-31, 0.3), (-40, 0.6), (-49, 0.9)):
        skater(h, deck.at(0, z), phase=phase, travel=14, period=6.5)
    h.island()
