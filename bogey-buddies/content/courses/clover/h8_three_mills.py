"""Hole 8: up the stepped hill past two mills that turn against each other and a gate between them. A plank leads round
the outside, straight and narrow."""

import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from . import farm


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
    deck.rail(lane.stretch(23, 70), 2.4)
    # The plank cuts the corner, past the gate and the second mill.
    x, z = lane.xz(35, -1)
    top = lane.xz(-5)
    aim = math.degrees(math.atan2(x - top[0], z - top[1]))
    away = math.hypot(x - top[0], z - top[1])
    stub = deck.lane((x, z), heading=aim, width=4.2).straight(7)
    plank = track.bridge(h, stub.end(), width=4.2, rails=False).straight(away - 7 - 9.5, rise=2)
    deck.lane(plank.end(), width=4.2).straight(5)
    h.path = [lane.at(d)[:3] for d in range(3, int(lane.length) - 4, 6)] + [lane.at(-5)[:3]]
    farm.island(h, around=[deck], shape=outline.rect(-18, -38, 30, 24))
    # The third mill sits on the sheep's cap.
    h.stand("sheep_mill", -20, -40, 215, 1.25)
    h.stand("flour_sacks", 8.6, -17, 200)
    h.stand("cat", 8.4, -36, 120)
    h.stand("number_sign_8", -8.2, -8, 160)
    h.stand("field_cabbage", -30, -31, 75)
    h.stand("hay_bale", -20.5, -23, 30)
    h.stand("hay_bale", -22, -27.5, 100)
    farm.fence(h, 9, -48, 90, 1)
    h.stand("field_wheat", -13, -24, 60)
    farm.grow(h, 31, trees=7, bushes=4, flowers=5)
    farm.sky(h, ("a", -36, 10, -96, 15, 1.1), ("b", 34, 8, -40, 0, 1.2), ("c", -84, 6, -50, 85, 1.0))
    h.sound("windmill", (0, 8, -15), range=40)
    h.sound("windmill", (-28, 12, -59), range=40)
