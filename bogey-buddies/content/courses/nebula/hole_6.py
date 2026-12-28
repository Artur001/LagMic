"""Crater Bowl: a breather. The ball floats from the rim into a wide crater with the cup in its middle."""

from golfkit import outline
from golfkit.course import hole

from .pieces import FELT, crater, octagon

CRATER = (0, -28)


@hole("nebula_6", "Crater Bowl", par=2, hint="Just let it float.")
def crater_bowl(h):
    h.gravity = 0.5
    rim = h.deck(y=5, **FELT)
    lane = rim.lane((0, 4), width=12).straight(14).tee(4)
    rim.open(outline.rect(0, -10, 11, 3))
    bowl = h.deck(**FELT)
    bowl.polygon(octagon(*CRATER, 19))
    crater(h, bowl, *CRATER, [(15, 0), (10.5, -1.9), (5.5, -2.5), (3.7, -2.52)], floor=False)
    ground = h.deck(y=-2.5, **FELT)
    ground.circle(*CRATER, 4)
    ground.open(outline.circle(*CRATER, 9))
    ground.cup(*CRATER)
    bowl.rail(outline.circle(*CRATER, 25), 3)
    h.connect(lane.at(-1), ground.at(0, -24))
    h.island()
