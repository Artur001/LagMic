from golfkit import outline
from golfkit.course import hole


@hole("frost_6", "The Snow Globe", par=2, hint="In through the little door.")
def snow_globe(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=8).straight(18, rise=0.8)
    deck.circle(0, -31, 14)
    deck.bowl(0, -31, 12.5, 1.1)
    lane.tee()
    deck.cup(0, -31)
    deck.rail(outline.circle(0, -31, 16), 1.8)
    for x, z, turn in ((0.6, -23.5, 5), (-6.8, -34.5, 110), (6.2, -35.5, 235)):
        h.solid("Box", "Wood", (*deck.at(x, z)[:3], 0, turn, 0), (2.6, 5, 2.2))
    h.island()
