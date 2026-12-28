from golfkit import outline
from golfkit.course import hole


@hole("frost_4", "Ski Jump", par=3, hint="Go for it! The snow is soft.")
def ski_jump(h):
    tower = h.deck(y=12)
    run = tower.lane((0, 0), width=8).straight(11).straight(22, rise=-6).straight(4)
    run.tee()
    tower.open(outline.rect(0, -37, 9, 3))
    tower.rail(run.stretch(9, 37), 2.2)
    low = h.deck(y=0)
    land = low.lane((0, 0, -54), width=14).straight(4).straight(24, rise=-6).straight(12)
    low.open(outline.rect(0, -54, 15.5, 3))
    low.circle(*land.xz(-3), 9)
    land.cup(-3, dish=0.4)
    low.rail(outline.rect(0, -70, 30, 34), 2.6)
    low.rail(outline.circle(*land.xz(-3), 11), 1.8)
    side = low.lane((19, -6, land.xz(-3)[1]), 90, width=8).straight(12)
    gutter = h.deck(y=-4, rails="snow")
    path = gutter.lane((-9, -4, -44.5), -90, width=14).straight(18, rise=-1.4)
    path.widen(8, 6).straight(5, rise=-0.3).left(90, 9).straight(14, rise=-0.3)
    path.to(side.start())
    gutter.rail(outline.rect(0, -45, 40, 20), 2.8)
    h.connect(run.at(-1), land.at(8))
    h.solid("Box", "Wall", (0, -2.6, -53.2), (18, 5, 1.6))
    h.island()
