"""Hole 9, the finale: past the gate, up the tongue, twice round the glass belly of the clockwork cow and out of the milk
can onto a big round green."""

from golfkit import gadgets, outline, track
from golfkit.course import hole


@hole("clover_9", "The Clockwork Cow", par=3, hint="Feed the cow. She gives the ball back!")
def clockwork_cow(h):
    deck = h.deck(y=4)
    lane = deck.lane(width=9).straight(31).widen(6, 6)
    lane.tee(3)
    gadgets.pendulum(h, lane.at(25), period=4, tint="E8B23A")
    gadgets.gate(h, lane.at(14), period=4.4, open_share=0.55, width=8)
    gadgets.boost(h, lane.at(-3), length=4)
    tongue = track.bridge(h, lane.end(), width=6, rail_height=2).straight(14, rise=3).straight(6)
    belly = track.helix(h, tongue.end(), turns=1, radius=8, drop=5.5, width=6)
    belly.rail_height = 2
    out = track.bridge(h, belly.end(), width=6, rail_height=2).straight(15, rise=-1)
    green = h.deck()
    way = green.lane(out.end(), width=8).straight(17)
    x, z = way.xz(-4)
    green.circle(x, z, 10.5)
    green.rail(outline.circle(x, z, 13), 2.4)
    green.cup(x, z, dish=0.7)
    h.island(around=[deck, green])
