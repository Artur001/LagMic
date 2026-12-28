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
    pipe.straight(7, rise=-0.2).right(50, 20, rise=-2.1).straight(3, rise=-0.6)
    pipe.left(145, 11, rise=-5).straight(4, rise=-0.8).right(95, 11, rise=-3.8).straight(7)
    beam = track.bridge(h, plank.end(), width=3.4, rails=False)
    beam.surface = "Ice"
    beam.straight(60, rise=-0.8)
    gadgets.boost(h, lane.at(11), power=0.5)
    low = h.deck(y=0)
    out = low.lane(pipe.end(), width=8).straight(9)
    low.rail(out.stretch(-1, 10), 2.4)
    ramp = track.jump(h, out.end(), angle=6, speed=38)
    ramp.rail_height = 2.6
    x, y, z, _, turn, _ = ramp.lands(-1)
    away = math.radians(turn)
    end = h.deck(y=-1)
    green = end.lane((x + 7 * math.sin(away), -1, z + 7 * math.cos(away)), turn, width=18).straight(16).widen(14, 8).straight(19)
    end.open(outline.rect(*green.xz(0), 20, 3, turn))
    end.rail(green.stretch(0, 36), 2.4)
    green.cup(-8)
    print("plank ends", beam.end(), "pipe ends", pipe.end(), "lands", x, z, turn)
    ground = outline.blob([(-14, 2), (12, 2), (26, -30), (20, -62), (0, -90), (-32, -90), (-34, -40)])
    h.island(shape=ground)
