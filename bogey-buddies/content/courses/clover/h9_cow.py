"""Hole 9, the finale: through the gate, up the tongue, twice round the glass belly of the clockwork cow and out of the milk
can onto a big round green."""

from golfkit import gadgets, outline, track
from golfkit.course import hole

from . import farm


@hole("clover_9", "The Clockwork Cow", par=3, hint="Feed the cow. She gives the ball back!")
def clockwork_cow(h):
    deck = h.deck(y=4)
    lane = deck.lane(width=9).straight(31).widen(6, 6)
    lane.tee(3)
    gadgets.gate(h, lane.at(16), period=4.4, open_share=0.55, width=8)
    gadgets.boost(h, lane.at(-3), length=4)
    tongue = track.bridge(h, lane.end(), width=6, rail_height=2).straight(14, rise=3).straight(6)
    belly = track.helix(h, tongue.end(), turns=1, radius=8, drop=5.5, width=6)
    belly.rail_height = 2
    out = track.bridge(h, belly.end(), width=6, rail_height=2).straight(15, rise=-1.5)
    green = h.deck()
    way = green.lane(out.end(), width=8).straight(17)
    x, z = way.xz(-4)
    green.circle(x, z, 10.5)
    green.rail(outline.circle(x, z, 13), 2.4)
    green.cup(x, z)
    # From behind the green one sees her spotted back, the tail with the bow and every ball that comes out of the can.
    h.gallery = (7, 1.9, -104, 0, 164, 0)
    farm.island(h, around=[deck, green], shape=outline.rect(-6, -58, 42, 44))
    # The cow. The middle of her belly is the middle of the spiral.
    foot = belly.at(belly.length)
    cx, cy, cz = foot[0] - 8, foot[1], foot[2]
    h.place("cow_belly", (cx, cy, cz, 0, 0, 0))
    h.place("cow_head", tongue.at(5.2, turn=180))
    h.place("milk_can", out.at(9))
    h.place("sheep", (cx - 1.5, cy + 17.6, cz + 1, 0, 200, 0), 0.9)
    for x_, z_ in ((14, -36), (16.4, -34.6), (13.4, -33)):
        h.stand("milk_churn", x_, z_, 0, 1.1, solid=False)
    h.stand("number_sign_9", -8.4, -7, 160)
    h.stand("sunflowers", -11, -22, 170)
    h.stand("field_cabbage", 16, -20, 85)
    farm.grow(h, 41, trees=7, bushes=4, flowers=4, daisies=4, wool=False)
    h.land.clear(3, 9, 9)
    h.corner("button_snail", 8.4, 3, 170, tint="6EC5FF")
    h.corner("corner_letter", 10.7, -3.2, 155)
    h.corner("corner_garden", -11.2, -1.2, 205, lie=True)
    farm.sky(h, ("a", -50, 12, -84, 15, 1.2), ("b", 38, 10, -50, 0, 1.2), ("c", 6, 18, -128, 5, 1.1))
    h.effect("steam", (cx + 8, cy + 22, cz + 12), 0.7)
    # Our own flight: the planned one goes too close to her back.
    h.flyover = [
        [-6, 7.5, -74, 0, 0.5, -85],
        [3, 18, -65, -1, 0, -86],
        [30, 17, -50, -5, 6, -58],
        [15, 11, -20, -3, 8, -46],
        [0, 12.2, 11.8, 0, 4.5, -7],
    ]
    h.sound("clockwork", (cx, cy + 8, cz + 10), range=45)
