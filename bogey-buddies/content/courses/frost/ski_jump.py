from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks


@hole("frost_4", "Ski Jump", par=2, hint="Go for it! The snow is soft.")
def ski_jump(h):
    tower = h.deck(y=12, rails="logs_long")
    run = tower.lane((0, 0), width=8).straight(11).straight(22, rise=-6).straight(4)
    run.tee()
    tower.open(outline.rect(0, -37, 9, 1))
    tower.rail(run.stretch(6, 37), 2.6)
    low = h.deck(y=0, rails="logs_long")
    land = low.lane((0, 0, -51), width=16).straight(4).straight(24, rise=-6).straight(12)
    low.open(outline.rect(0, -51, 17.5, 1))
    low.circle(*land.xz(-3), 9)
    land.cup(-3)
    low.rail(outline.rect(0, -69, 36, 38), 3)
    low.rail(outline.circle(*land.xz(-3), 11), 3)
    gutter = h.deck(y=-2.5, rails="snow")
    path = gutter.lane((-10, -2.5, -43), -90, width=11).straight(19, rise=-0.9)
    path.widen(8, 6).straight(5, rise=-0.2).left(90, 9, rise=-0.5).straight(24.5, rise=-1.7).left(90, 13, rise=-0.2)
    low.lane(path.end(), width=8).straight(12)
    gutter.patch(path.stretch(10, 60), "Ice")
    gutter.rail(outline.rect(0, -43, 46, 17), 3)
    h.connect(run.at(-1), land.at(8))
    gutter.rail(outline.rect(0, -48.6, 40, 1), 0.9)
    h.solid("Box", "Wall", (0, -1.94, -50.72, 31, 0, 0), (18, 3, 2.5))  # rolls short jumps back into the gutter
    h.place("snow_bank", (0, -6.6, -100, 0, 180, 0))
    h.solid("Box", "Rough", (0, -3.4, -100, -8, 0, 0), (19, 7, 3))
    h.island(shape=outline.polygon([(-22, 4), (20, 4), (38, -40), (34, -100), (-24, -104)]))

    h.place("ski_arch", (0, 12, -9.5, 0, 180, 0))
    h.stand("judges", -17.5, -60, turn=-70, scale=1.15)
    h.stand("snowman_dive", 14, -72, turn=60, scale=1.2)
    h.stand("cottage_a", -18, -36, turn=-80)
    h.stand("sledge", 11, -8, turn=200)
    street_lamp(h, 11.5, -98, turn=-60)
    horizon(h, ("far_village", 26), ("far_peaks", -24))
    forest(h, 5, seed=2)
    h.corner("corner_tray", -9.5, -2.5, 200, lie=True)
    h.corner("corner_mitten", 11, -0.5, 160)
    tracks(h, ("runners", [(-14, -18), (-12.5, -10), (-10.2, -4.5)]), ("runners", [(11, -11.5), (14, -16)]), ("boots", [(9, -4), (8.5, 1), (4, 8), (-2, 10)]), plain=0)
    snowfall(h, (0, 12, -45), (0, 2, -80))
    h.sound("snow", (0, 3, -45), range=70)
