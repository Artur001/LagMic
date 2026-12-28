"""Hole 6: a breather. The lane runs into the edge of a big plate, and the ball spirals down to the cup."""

from golfkit import outline
from golfkit.course import hole


@hole("clover_6", "Duck Pond", par=2, hint="Round and round it goes. The ducks do it too.")
def duck_pond(h):
    deck = h.deck()
    lane = deck.lane(width=7).straight(33)
    x, z, radius = -9, -33, 12.5
    deck.circle(x, z, radius)
    deck.bowl(x, z, 11.8, 2.2)
    deck.rail(outline.circle(x, z, radius + 1.5), 2.4)
    lane.tee(3)
    deck.cup(x, z)
    pond = outline.circle(x, z, 30) - outline.circle(x, z, 16)
    h.island(ponds=[pond - outline.rect(4, -5, 60, 34)])
