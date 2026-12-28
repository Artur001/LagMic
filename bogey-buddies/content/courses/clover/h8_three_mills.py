"""Hole 8: up the stepped hill past two mills that turn against each other and a gate between them. A plank leads round
the outside, straight and narrow."""

import math

from golfkit import gadgets, track
from golfkit.course import hole


@hole("clover_8", "Three Mills", par=4, hint="One mill, one gate, one more mill. Rest in between.")
def three_mills(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(24).straight(8, rise=2).straight(15).left(90, 11).straight(4)
    lane.straight(8, rise=2).straight(27)
    deck.circle(*lane.xz(-5), 8.5)
    lane.tee(3)
    lane.cup(-5)
    gadgets.windmill(h, lane.at(18), period=11, tint="E4572E")
    gadgets.gate(h, lane.at(43), period=4)
    gadgets.windmill(h, lane.at(-20), period=-11, phase=0.4, tint="3E8FC4")
    deck.rail(lane.stretch(23, 50), 2.4)
    # The plank cuts the corner, past the gate and the second mill.
    x, z = lane.xz(35, -1)
    top = lane.xz(-5)
    aim = math.degrees(math.atan2(x - top[0], z - top[1]))
    away = math.hypot(x - top[0], z - top[1])
    stub = deck.lane((x, z), heading=aim, width=3.4).straight(7)
    plank = track.bridge(h, stub.end(), width=3.4, rails=False).straight(away - 7 - 9.5, rise=2)
    deck.lane(plank.end(), width=3.4).straight(5)
    h.path = [lane.at(d)[:3] for d in range(3, int(lane.length) - 4, 6)] + [lane.at(-5)[:3]]
    h.island(around=[deck])
