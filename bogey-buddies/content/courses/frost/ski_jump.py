from golfkit import outline
from golfkit.course import hole

from .dress import forest, snowfall, street_lamp


@hole("frost_4", "Ski Jump", par=3, hint="Go for it! The snow is soft.")
def ski_jump(h):
    tower = h.deck(y=12)
    run = tower.lane((0, 0), width=8).straight(11).straight(22, rise=-6).straight(4)
    run.tee()
    tower.open(outline.rect(0, -37, 9, 3))
    tower.rail(run.stretch(6, 37), 2.6)
    low = h.deck(y=0)
    land = low.lane((0, 0, -54), width=14).straight(4).straight(24, rise=-6).straight(12)
    low.open(outline.rect(0, -54, 15.5, 3))
    low.circle(*land.xz(-3), 9)
    land.cup(-3)
    low.rail(outline.rect(0, -72, 30, 38), 3)
    low.rail(outline.circle(*land.xz(-3), 11), 2.4)
    gutter = h.deck(y=-2.5, rails="snow")
    path = gutter.lane((-9, -2.5, -44.5), -90, width=14).straight(18, rise=-0.9)
    path.widen(8, 6).straight(5, rise=-0.2).left(90, 9, rise=-0.5).straight(24.5, rise=-1.3).left(90, 13, rise=-0.6)
    low.lane(path.end(), width=8).straight(12)
    gutter.patch(path.stretch(10, 86), "Ice")
    gutter.rail(outline.rect(0, -45, 40, 20), 3)
    h.connect(run.at(-1), land.at(8))
    h.solid("Box", "Wall", (0, -1.6, -53.2), (18, 3, 1.6))
    h.place("snow_bank", (0, -6.6, -103, 0, 180, 0))
    h.island(shape=outline.polygon([(-22, 4), (20, 4), (38, -40), (34, -100), (-24, -104)]))

    h.place("ski_arch", (0, 12, -9.5, 0, 180, 0))
    h.stand("judges", -16, -70, turn=-80, scale=1.15)
    h.stand("snowman_dive", 14, -72, turn=60, scale=1.2)
    h.stand("cottage_a", -19, -88, turn=-70)
    h.stand("snowman_builder", -10, -24, turn=-120)
    h.stand("sledge", 11, -8, turn=200)
    street_lamp(h, 11.5, -98, turn=-60)
    street_lamp(h, -11, -58, turn=60)
    h.stand("number_sign_4", -7.2, -4, turn=165)
    forest(h, 14, clumps=5, seed=2)
    snowfall(h, (0, 12, -45), (0, 2, -80))
    h.sound("snow", (0, 3, -45), range=70)
