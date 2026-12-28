"""Hole 7: the hay elevator carries the ball up to the loft. Down again by the slide, or out of the window."""

from golfkit import outline, track
from golfkit.course import hole

from . import farm

LOFT = 8.0


@hole("clover_7", "Up to the Loft", par=3, hint="Ride up, then slide down or jump out of the window!")
def up_to_the_loft(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(16)
    lane.tee(3)
    lift = track.bridge(h, lane.end(), width=5, rail_height=2, blend=2)
    lift.straight(34, rise=LOFT)
    farm.elevator(h, lift, 1, 4)
    loft = h.deck(y=LOFT, surface="Turf")
    floor = loft.lane(lift.end(), width=12).straight(16)
    side = loft.lane((-2, LOFT, -57), heading=90, width=6).straight(7)
    loft.open(outline.rect(0, floor.xz(-0.1)[1], 7.5, 3))
    slide = (
        track.bridge(h, side.end(), width=4.6, rail_height=2.4)
        .straight(3, rise=-0.4)
        .right(90, 8, rise=-2.6)
        .straight(9, rise=-2.6)
        .right(38, 9, rise=-1.8)
        .straight(9, rise=-0.6)
    )
    low = h.deck()
    green = low.lane((0, 0, -66.3), width=11).straight(37)
    low.circle(*green.xz(-9), 9)
    low.lane(slide.end(), width=6).straight(7)
    green.cup(-9)
    low.rail(green.stretch(0, 16), 3)
    h.place("big_trampoline", green.at(3.9), scale=0.8)
    farm.island(h, around=[deck, low], shape=outline.rect(-3, -45, 34, 60))
    # The barn is open like a doll's house. Beside it the sheep has a trampoline of her own.
    h.place("barn_loft", (0, 0, -66.35, 0, 0, 0))
    h.stand("silo", 18, -56, 180)
    hop = h.decor("Slide", (0, 0, 0), (0, 5, 0), 1.7)
    h.stand("trampoline", 15.5, -79, 0, 1.1, solid=False)
    h.stand("sheep", 15.5, -79, 120, 0.85, up=0.3, decor=hop)
    for dx, dz, turn in ((-4.2, -52.2, 90), (4.4, -52.6, 80)):
        h.place("hay_bale", (dx, LOFT, dz, 0, turn, 0), 0.7)
    h.stand("number_sign_7", -8.4, -7, 160)
    h.stand("field_cabbage", 15, -36, 90)
    h.stand("sunflowers", -9.5, -30, 160)
    farm.grow(h, 25, trees=6, bushes=4, flowers=2, pumpkins=2, daisies=0)
    h.corner("corner_barrow", 10.7, -2.7, 155)
    h.corner("corner_mole", -10.7, -1.2, 210, lie=True)
    farm.sky(h, ("a", -44, 12, -84, 15, 1.1), ("b", 40, 8, -40, 0, 1.2), ("c", 16, 16, -136, 5, 1.0))
    # Our own flight: the planned one ends up behind the roof.
    h.flyover = [
        [-6, 7.5, -83.3, 0, 0.5, -94.3],
        [27, 15, -84, 0, 4, -72],
        [-4.7, 21, -40.5, 0, 0, -71.8],
        [4.9, 15.5, -16.9, 0.4, 8, -52.3],
        [0, 8.2, 11.8, 0, 0.5, -7],
    ]
    h.sound("conveyor", (0, 4, -34), range=30)
    h.sound("meadow", (0, 3, -85), range=50)
