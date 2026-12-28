import math

from golfkit import outline
from golfkit.course import hole

from .machines import afloat, bathroom


LONG = 22.6  # of the plank


@hole("cove_4", "Walk the Plank", par=3, hint="Brave? Take the plank. Clever? Take the pier.")
def walk_the_plank(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 16)
    dock.tee(3.5, -2.5)
    # The plank points straight from the tee to the cup: whoever dares and aims well can do it in one.
    tee, cup = (3.5, -2.5), (-8.0, -50.5)
    heading = math.degrees(math.atan2(tee[0] - cup[0], tee[1] - cup[1]))
    stub = dock.lane((0.74, 0, -14), heading=heading, width=2.8).straight(2.2)
    side = dock.lane((6, 0, -9), heading=-90, width=8).straight(4).left(90, 11).straight(17).left(90, 11)
    dock.cut(outline.circle(*side.xz(29), 1.25))
    plank = h.deck(rails=None, surface="Wood", felt=("B97F45", "C88E52"))
    board = plank.lane(stub.end(), width=2.8).straight(LONG)
    isle = h.deck()
    isle.circle(-4, -48, 10.4)
    isle.cup(-8, -50.5)
    isle.lane(side.end(), width=8).straight(4)
    tip = board.end()
    isle.open(outline.rect(tip[0], tip[2], 2.1, 4, heading))
    h.path = [(3.5, 0, -2.5), (6, 0, -9), *[tuple(side.at(d)[:3]) for d in (4, 9, 14, 20, 28, 36, 43, 50)], (-8, 0, -50.5)]
    h.island(around=[isle], margin=15)

    afloat(h, "bay_wreck", 7, -27, turn=12, up=-0.6, scale=1.0)
    # Paper sharks patrol both sides of the plank. All fin, no bite.
    for x, z, reach, period, scale in ((-11, -25, 4.4, 17, 1.3), (3.2, -38, 2.4, -13, 0.8)):
        ring = h.decor("Spin", (x, h.land.water, z), (0, 1, 0), period=abs(period))
        h.place("bay_shark", (x + reach, h.land.water - 0.35, z, 0, 0, 0), scale=scale, decor=ring, solid=False)
    h.stand("bay_chest", -14.5, -56, turn=205, scale=1.15)
    h.stand("bay_palm_a", -23, -49, turn=100, scale=1.15)
    h.stand("bay_palm_b", 8, -67.5, turn=20, scale=1.1)
    h.stand("bay_duck", 8.5, -60, turn=165)
    h.stand("bay_crab", -18.5, -44, turn=220, scale=0.9)
    afloat(h, "bay_mooring", -9.3, -14)
    afloat(h, "bay_mooring", 27, -27, turn=70)
    afloat(h, "bay_gull", 27, -9, turn=120)
    afloat(h, "bay_buoy", -22, -12)
    h.scatter(["bay_shell_a", "bay_starfish", "bay_shell_b"], 7, clumps=3, scale=(0.6, 1.0))
    bathroom(h, (0, -30), ("bay_shampoo", 24, 10), ("bay_towel", -12))
    h.sound("bay", (0, 0, -30), range=90)
