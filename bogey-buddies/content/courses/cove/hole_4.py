from golfkit import outline
from golfkit.course import hole

from .machines import afloat


@hole("cove_4", "Walk the Plank", par=3, hint="Brave? Take the plank. Clever? Take the pier.")
def walk_the_plank(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 16)
    dock.tee(3.5, -2.5)
    stub = dock.lane((-3.5, 0, -14), width=2.8).straight(2)
    side = dock.lane((6, 0, -9), heading=-90, width=8).straight(4).left(90, 11).straight(17).left(90, 11)
    dock.cut(outline.circle(*side.xz(29), 1.25))
    plank = h.deck(rails=None)
    plank.lane(stub.end(), width=2.8).straight(22.3)
    isle = h.deck()
    isle.circle(-4, -48, 10.4)
    isle.cup(-8, -50.5)
    isle.lane(side.end(), width=8).straight(4)
    isle.open(outline.rect(-3.5, -38, 2.1, 3))
    h.path = [(3.5, 0, -2.5), (6, 0, -9), *[tuple(side.at(d)[:3]) for d in (4, 9, 14, 20, 28, 36, 43, 50)], (-8, 0, -50.5)]
    h.island(around=[isle], margin=15)

    afloat(h, "bay_wreck", 7, -27, turn=12, up=-0.6, scale=1.0)
    # Paper sharks patrol both sides of the plank. All fin, no bite.
    for x, z, reach, period, scale in ((-11, -26, 4.2, 17, 1.0), (1.6, -36, 2.6, -13, 0.7)):
        ring = h.decor("Spin", (x, h.land.water, z), (0, 1, 0), period=abs(period))
        h.place("bay_shark", (x + reach, h.land.water - 0.35, z, 0, 0, 0), scale=scale, decor=ring, solid=False)
    h.stand("bay_chest", -14.5, -56, turn=205, scale=1.15)
    h.stand("bay_palm_a", -23, -49, turn=100, scale=1.15)
    h.stand("bay_palm_b", 8, -67.5, turn=20, scale=1.1)
    h.stand("bay_duck", 8.5, -60, turn=165)
    h.stand("bay_crab", -18.5, -44, turn=220, scale=0.9)
    afloat(h, "bay_mooring", -9.3, -15.5)
    afloat(h, "bay_mooring", 27, -27, turn=70)
    afloat(h, "bay_gull", 27, -9, turn=120)
    afloat(h, "bay_buoy", -22, -12)
    h.scatter(["bay_shell_a", "bay_starfish", "bay_shell_b"], 7, clumps=3, scale=(0.6, 1.0))
    h.sound("bay", (0, 0, -30), range=90)
