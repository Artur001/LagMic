"""Hole 8: up the stepped hill past two mills that turn against each other and a gate between them. A plank cuts the corner,
straight and narrow, and the third and smallest mill stands astride it."""

import math

from golfkit import frames, gadgets, outline, track
from golfkit.course import hole

from . import farm


@hole("clover_8", "Three Mills", par=4, hint="One mill, one gate, one more mill. Rest in between.")
def three_mills(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(24).straight(8, rise=2).straight(15).left(90, 11).straight(4)
    lane.straight(8, rise=2).straight(31)
    deck.circle(*lane.xz(-5), 8.5)
    lane.tee(3)
    lane.cup(-5)
    gadgets.windmill(h, lane.at(18), period=9, tint="E4572E")
    gadgets.gate(h, lane.at(43), period=4, open_share=0.53)
    gadgets.windmill(h, lane.at(-20), period=-9, phase=0.4, tint="3E8FC4")
    deck.rail(lane.stretch(23, 70), 2.4)
    # The plank cuts the corner, past the gate and the second mill.
    x, z = lane.xz(35, -1)
    top = lane.xz(-5, side=-6.5)
    aim = math.degrees(math.atan2(x - top[0], z - top[1]))
    away = math.hypot(x - top[0], z - top[1])
    stub = deck.lane((x, z), heading=aim, width=4).straight(7)
    plank = track.bridge(h, stub.end(), width=4, rails=False).straight(away - 7 - 9.5, rise=2)
    deck.lane(plank.end(), width=4).straight(5)
    # The third mill borrows the sails of the big ones, but they pass over the ball: the plank is hard enough.
    astride = plank.at(plank.length / 2 + 1, up=1.3)
    h.place("mill_little", astride, solid=False)
    base = frames.to_matrix(astride)
    hub = frames.apply(base, [(0, gadgets.MILL_HUB, gadgets.MILL_FACE)])[0]
    sails = h.decor("Spin", hub, base[:3, :3] @ (0, 0, 1), 11)
    h.place("windmill_blades", astride, decor=sails, tint="FFCA3A", solid=False)
    h.path = [lane.at(d)[:3] for d in range(3, int(lane.length) - 4, 6)] + [lane.at(-5)[:3]]
    farm.island(h, around=[deck], shape=outline.rect(-18, -38, 30, 24))
    # The sheep has a mill as well, on her cap.
    h.stand("sheep_mill", -25, -26, 215, 1.25)
    h.stand("flour_sacks", 8.6, -17, 200)
    h.stand("cat", 8.4, -36, 120)
    h.stand("number_sign_8", -8.2, -8, 160)
    h.stand("field_cabbage", -30, -31, 75)
    h.stand("field_wheat", -13, -24, 60)
    farm.grow(h, 31, trees=7, bushes=4, flowers=5, daisies=2)
    h.corner("corner_picnic", 11.7, -5, 200, lie=True)
    h.corner("button_snail", -8.4, 4.6, 200)
    farm.sky(h, ("a", -36, 10, -96, 15, 1.1), ("b", 34, 8, -40, 0, 1.2), ("c", -84, 6, -50, 85, 1.0))
    h.sound("windmill", (0, 8, -15), range=40)
    h.sound("windmill", (-28, 12, -59), range=40)
