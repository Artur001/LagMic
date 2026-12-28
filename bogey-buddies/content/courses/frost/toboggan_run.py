import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks
from .tracks import IceBeam, IcePipe


@hole("frost_7", "Toboggan Run", par=2, hint="Hold on tight!")
def toboggan_run(h):
    top = h.deck(y=12, rails="logs_long")
    lane = top.lane((0, 0), width=8).straight(14)
    lane.tee()
    top.rect(-4, -6, 8, 12)
    plank = top.lane((-5.6, 12, -6), 11, width=3.4).straight(8)
    top.rail(lane.stretch(6, 14, "right"), 2.4)
    pipe = IcePipe(h, lane.end())
    pipe.straight(7, rise=-0.2).right(50, 20, rise=-2.1).straight(3, rise=-0.6)
    pipe.left(145, 11, rise=-5).straight(4, rise=-0.8).right(95, 11, rise=-3.8).straight(7)
    beam = IceBeam(h, plank.end(), width=3.4)
    beam.straight(60, rise=-0.8)
    gadgets.boost(h, lane.at(11), power=0.3)
    low = h.deck(y=0, rails="logs_long")
    out = low.lane(pipe.end(), width=8).straight(9)
    low.rail(out.stretch(-1, 10), 2.4)
    ramp = track.jump(h, out.end(), angle=6, speed=38)
    ramp.rail_height = 2.6
    x, _, z, _, turn, _ = ramp.lands(-1)
    away = math.radians(turn)
    end = h.deck(y=-1, rails="snow")
    green = (
        end.lane((x + 7 * math.sin(away), -1, z + 7 * math.cos(away)), turn, width=12)
        .straight(26)
        .right(85, 13)
        .straight(13)
    )
    end.circle(*green.xz(-1), 8.5)
    end.open(outline.rect(*green.xz(0), 22, 1, turn))
    end.rail(green.stretch(0, 48), 2.4)
    green.cup(-1)
    ground = outline.blob([(-14, 2), (12, 2), (26, -30), (20, -62), (0, -90), (-32, -90), (-34, -40)])
    finish = green.at(9)
    x, z = green.xz(-1)
    h.island(shape=ground, hills=[(0, -4, 16, 3)])

    h.place("ski_arch", (finish[0], finish[1], finish[2], 0, turn + 180, 0), scale=1.3)
    h.stand("sledge", 9, -9, turn=10, scale=1.1)
    h.stand("snowman_builder", 8.5, -1, turn=150)
    h.stand("snowman_dive", -8, -42, turn=150, scale=1.2)
    h.stand("cottage_a", x + 17, z - 3, turn=110)
    street_lamp(h, x + 6, z + 11, turn=180)
    horizon(h, ("far_village", -24), ("far_peaks", 26))
    forest(h, 5, seed=8)
    h.corner("corner_breakfast", -13, -1, 205)
    tracks(h, ("runners", [(9, -11), (12, -14), (15, -20)]), ("boots", [(-11, 1.8), (-7, 7), (0, 8.5), (6, 6), (8.5, 2)]))
    snowfall(h, (4, 12, -40))
    h.sound("snow", (0, 6, -50), range=70)
