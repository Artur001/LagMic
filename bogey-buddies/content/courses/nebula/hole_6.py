"""Crater Bowl: a breather. The ball floats from the rim into a wide crater with the cup in its middle."""

from golfkit import outline
from golfkit.course import hole

from .pieces import FELT, crater_wall, glass_wall, octagon

CRATER = (0, -30)


@hole("nebula_6", "Crater Bowl", par=2, hint="Just let it float.")
def crater_bowl(h):
    h.gravity = 0.5
    rim = h.deck(y=6, **FELT)
    lane = rim.lane((0, 4), width=12).straight(14).tee(4)
    rim.open(outline.rect(0, -10, 14, 2.5))
    rim.rail(outline.rect(0, -3, 20, 22), 2.6)
    ground = h.deck(**FELT)
    ground.polygon(octagon(*CRATER, 10))
    ground.open(outline.circle(*CRATER, 16))
    ground.cup(*CRATER)
    crater_wall(h, *CRATER, [(20.5, 4), (15.5, 1.5), (10, 0), (9.5, -0.02)])
    panes = [(x, 4, z) for x, z in octagon(*CRATER, 20.4)]
    glass_wall(h, panes, 11, neon="B6FF4A", low=-0.2)
    h.connect(lane.at(-1), ground.at(0, -26))
    h.island(shape=[outline.circle(*CRATER, 24)])
