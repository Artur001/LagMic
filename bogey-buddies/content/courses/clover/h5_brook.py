"""Hole 5: an S round the brook over the footbridge, or straight over the water from the grassy ramp."""

from golfkit import outline
from golfkit.course import hole

from . import farm


@hole("clover_5", "Brook Hop", par=3, hint="Hop over the brook, or take the little bridge.")
def brook_hop(h):
    high = h.deck()
    lane = high.lane((0, 3, 3), width=10).straight(20).straight(7, rise=1.3)
    safe = high.path([(3, 3, -8), (15, 3, -8), (15, 0, -22.6)], width=7, radius=5)
    high.open(outline.rect(0, -24, 9.6, 1))
    # Whoever jumps too short lands on the belt, which carries the ball to the bridge.
    low = h.deck()
    low.lane(safe.end(), width=7).straight(27.4)
    gutter = low.lane((-6, 0, -26.5), heading=-90, width=5.6).straight(19)
    landing = low.lane((0, 0, -31.8), width=12).straight(23.7).left(60, 11).straight(17)
    low.path([(15, -44), (15, -50), (2, -56)], width=7, radius=5)
    low.rail(outline.rect(0, -29.4, 14, 1.4), 1.9)
    low.rail(landing.stretch(8, 45), 2.2)
    lane.tee(3)
    low.circle(*landing.xz(-3), 8)
    landing.cup(-4, side=2.5)
    farm.elevator(h, gutter, 0.6, 2, speed=9)
    brook = outline.blob([(-34, -36), (-20, -31.5), (0, -31), (24, -31), (40, -26), (40, -33), (24, -34), (0, -34), (-20, -37)])
    h.connect(lane.at(-1), landing.at(7.7))
    farm.island(h, ponds=[brook], shape=outline.rect(-16, -34, 22, 26))
    # The water wheel stands in the brook, paper boats sail by, and the sheep has climbed onto the mill's roof.
    h.stand("water_wheel", -17, -33.5, 0, up=0.6, solid=False)
    h.place("sheep", (-12, h.ground(-17, -33.5) + 13.2, -33.5, 0, 200, 0), 0.7)
    sail = h.decor("Slide", (0, 0, 0), (13, 0, 0.6), 16)
    h.place("paper_boat", (22, h.land.water + 0.05, -32.4, 0, 0, 0), 0.9, tint="E4572E", decor=sail)
    h.place("paper_boat", (24.5, h.land.water + 0.05, -31.4, 0, 20, 0), 0.7, tint="FFCA3A", decor=sail)
    h.stand("reeds", -9.4, -29.4, 0)
    h.stand("reeds", 22, -35.6, 60, 0.9)
    h.stand("reeds", -23, -38, 120, 1.1)
    h.stand("number_sign_5", -9, -6, 160)
    h.stand("milk_churn", 20.6, -11, 0, solid=False)
    h.stand("field_wheat", 26, -52, 75)
    h.stand("sunflowers", 24, -20, 200)
    farm.grow(h, 17, trees=6, bushes=4, flowers=5)
    farm.sky(h, ("a", 34, 9, -78, -15, 1.1), ("b", -46, 6, -58, 0, 1.2), ("c", -20, 8, -104, 5, 1.0))
    h.sound("water_flow", (0, 0, -32), range=45)
