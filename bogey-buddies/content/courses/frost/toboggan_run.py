import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .tracks import IcePipe


@hole("frost_7", "Toboggan Run", par=3, hint="Hold on tight!")
def toboggan_run(h):
    top = h.deck(y=12)
    lane = top.lane((0, 0), width=8).straight(14)
    lane.tee()
    top.rect(-4, -6, 8, 12)
    plank = top.lane((-5.6, 12, -6), 11, width=3.4).straight(8)
    pipe = IcePipe(h, lane.end())
    pipe.straight(8, rise=-1.5).right(50, 11, rise=-2.5).straight(3, rise=-0.4)
    pipe.left(145, 11, rise=-4.2).straight(4, rise=-0.5).right(95, 11, rise=-2.9).straight(7)
    beam = track.bridge(h, plank.end(), width=3.4, rails=False)
    beam.surface = "Ice"
    beam.straight(60, rise=-0.8)
    gadgets.boost(h, lane.at(11))
    low = h.deck(y=0)
    out = low.lane(pipe.end(), width=8).straight(4)
    ramp = track.jump(h, out.end(), angle=14, speed=42)
    x, y, z, _, turn, _ = ramp.lands(-1)
    away = math.radians(turn)
    end = h.deck(y=-1)
    green = end.lane((x + 9 * math.sin(away), -1, z + 9 * math.cos(away)), turn, width=13).straight(34)
    end.open(outline.circle(*green.xz(0), 6.4))
    end.rail(green.stretch(-14, 0), 2.2)
    green.cup(-8, dish=0.4)
    print("plank ends", beam.end(), "pipe ends", pipe.end(), "lands", x, z, turn)
    h.island()
