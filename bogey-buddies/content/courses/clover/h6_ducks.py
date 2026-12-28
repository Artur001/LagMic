"""Hole 6: a breather. The lane runs into the edge of a big plate, and the ball spirals down to the cup."""

import math

from golfkit import outline
from golfkit.course import hole

from . import farm


@hole("clover_6", "Duck Pond", par=2, hint="Round and round it goes. The ducks do it too.")
def duck_pond(h):
    deck = h.deck()
    lane = deck.lane(width=7).straight(33)
    x, z, radius = -9, -33, 12.5
    deck.circle(x, z, radius)
    deck.bowl(x, z, 11.8, 2.2)
    deck.rail(outline.circle(x, z, radius + 1.5), 3)
    lane.tee(3)
    deck.cup(x, z)
    pond = outline.circle(x, z, 25.5) - outline.circle(x, z, 15.2) - outline.rect(4, -5, 46, 24)
    farm.island(h, ponds=[pond], shape=outline.circle(x, z, 31))
    # Ducks go round on the pond as the ball does on the plate; the captain leads, the sheep takes it easy.
    water = h.land.water
    ride = h.decor("Spin", (x, water, z), (0, 1, 0), 60)
    for turn, name, size in (
        (-10, "duck_captain", 1.25),
        (12, "duck", 0.95),
        (24, "duck", 0.8),
        (34, "duck", 0.65),
        (150, "duck", 1.1),
        (235, "sheep_ring", 0.9),
    ):
        a = math.radians(turn)
        r = 20.5
        h.place(name, (x + r * math.cos(a), water - 0.25, z + r * math.sin(a), 0, -turn + 180, 0), size, decor=ride)
    for a, s in ((40, 1.0), (100, 1.2), (150, 0.9)):
        h.stand("reeds", x + 26.5 * math.cos(math.radians(a)), z - 26.5 * math.sin(math.radians(a)), a * 3, s)
    h.stand("number_sign_6", 7, -8, 200)
    h.stand("sunflowers", 13, -12, 160)
    farm.grow(h, 21, trees=5, bushes=4, flowers=5)
    farm.sky(h, ("a", -40, 9, -84, 15, 1.1), ("b", 34, 6, -56, 0, 1.2), ("c", 4, 12, -96, 5, 1.0))
    h.sound("water_flow", (x, 0, z), range=45)
