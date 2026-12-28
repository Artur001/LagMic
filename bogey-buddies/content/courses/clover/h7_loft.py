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
    lift = track.bridge(h, lane.end(), width=5, rail_height=2)
    lift.blend = 2
    lift.straight(34, rise=LOFT)
    farm.elevator(h, lift, 1, 4)
    loft = h.deck(y=LOFT, surface="Turf")
    floor = loft.lane(lift.end(), width=12).straight(16)
    side = loft.lane((-2, LOFT, -57), heading=90, width=6).straight(7)
    loft.open(outline.rect(0, floor.xz(-0.1)[1], 7.5, 3))
    slide = track.bridge(h, side.end(), width=4.6, rail_height=2.4).straight(3, rise=-0.4).right(90, 8, rise=-2.6).straight(9, rise=-2.6).right(38, 9, rise=-1.4).straight(9, rise=-0.4)
    low = h.deck()
    green = low.lane((0, 0, -66.3), width=11).straight(37)
    low.circle(*green.xz(-9), 9)
    low.lane(slide.end(), width=6).straight(7)
    green.cup(-9)
    low.rail(green.stretch(0, 16), 3)
    h.place("big_trampoline", green.at(3.9), scale=0.8)
    h.island(around=[deck, low], shape=outline.rect(-3, -45, 34, 60))
