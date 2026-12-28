from golfkit import outline
from golfkit.course import hole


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
    h.solid("Box", "Rough", (0, -4, -103.2), (17, 9, 2))
    h.island()
