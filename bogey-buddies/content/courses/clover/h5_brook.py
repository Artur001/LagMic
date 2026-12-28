"""Hole 5: an S round to the footbridge, or straight over the brook from the grassy ramp. The brook runs across the lane: it
carries whoever jumps too short to the bridge, so nobody loses a ball."""

from golfkit import outline
from golfkit.course import hole

from . import farm


@hole("clover_5", "Brook Hop", par=3, hint="Hop over the brook, or take the little bridge.")
def brook_hop(h):
    high = h.deck()
    lane = high.lane((0, 3, 3), width=10).straight(20).straight(7, rise=1.3)
    safe = high.path([(3, 3, -8), (15, 3, -8), (15, 0, -22.6)], width=7, radius=5)
    high.open(outline.rect(0, -24, 9.6, 1))
    # The brook in its bed, and the far bank right behind it: no rail between them.
    low = h.deck()
    low.lane(safe.end(), width=7).straight(27.4)
    gutter = low.lane((-10.4, 0, -26.5), heading=-90, width=5.6).straight(24)
    landing = low.lane((0, 0, -29), width=12).straight(26.5).left(60, 11).straight(17)
    low.polygon([(-10.4, -29), (7.4, -29), (7.4, -34), (5.9, -43), (-5.9, -43)])
    low.path([(15, -44), (15, -50), (2, -56)], width=7, radius=5)
    low.rail(landing.stretch(12, 45), 2.0)
    low.rail(outline.rect(-1, -31, 24, 22), 2.9)
    lane.tee(3)
    low.circle(*landing.xz(-3), 8)
    landing.cup(-4, side=2.5)
    farm.elevator(h, gutter, 0.2, 3, speed=9, prop="brook_bed", slats="brook_waves")
    brook = outline.blob(
        [(-36, -31), (-20, -24.4), (0, -24.2), (22, -24.2), (40, -17), (41, -25), (24, -29), (0, -28.8), (-19, -30.4)]
    )
    h.connect(lane.at(-1), landing.at(8))
    farm.island(h, ponds=[brook], shape=outline.rect(-16, -34, 22, 26))
    # The water wheel stands in the brook, paper boats sail by, and the sheep has climbed onto the mill's roof.
    h.stand("water_wheel", -21, -27.5, 0, up=0.6, solid=False)
    h.place("sheep", (-16, h.ground(-21, -27.5) + 13.2, -27.5, 0, 200, 0), 0.7)
    sail = h.decor("Slide", (0, 0, 0), (13, 0, 0.6), 16)
    h.place("paper_boat", (22, h.land.water + 0.05, -26.4, 0, 0, 0), 0.9, tint="E4572E", decor=sail)
    h.place("paper_boat", (24.5, h.land.water + 0.05, -25.4, 0, 20, 0), 0.7, tint="FFCA3A", decor=sail)
    h.stand("reeds", -13.4, -33.5, 0)
    h.stand("reeds", 23, -30.6, 60, 0.9)
    h.stand("reeds", -28, -34, 120, 1.1)
    h.stand("number_sign_5", -9, -6, 160)
    h.stand("milk_churn", 20.6, -11, 0, solid=False)
    h.stand("field_wheat", 26, -52, 75)
    h.stand("sunflowers", 24, -14, 200)
    farm.grow(h, 17, trees=6, bushes=4, flowers=3, daisies=0)
    h.corner("corner_picnic", -12.2, -1.2, 160, lie=True)
    h.corner("corner_barrow", 12.2, -2.2, 165)
    h.corner("button_snail", 8.4, 5.5, 190, tint="FFCA3A")
    farm.sky(h, ("a", 34, 9, -78, -15, 1.1), ("b", -46, 6, -58, 0, 1.2), ("c", -20, 8, -104, 5, 1.0))
    h.sound("water_flow", (-6, 0, -27), range=45)
