import math

from golfkit import outline
from golfkit.course import hole

from .machines import afloat, bathroom


LONG, WIDTH = 20.6, 3.6  # of the plank


@hole("cove_4", "Walk the Plank", par=3, hint="Brave? Take the plank. Clever? Take the pier.")
def walk_the_plank(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 16)
    dock.tee(3.5, -2.5)
    # The plank points straight at the tee: whoever dares and aims well is on the island with one shot.
    heading = math.degrees(math.atan2(11.5, 48))
    stub = dock.lane((0.74, 0, -14), heading=heading, width=WIDTH).straight(2.2)
    side = dock.lane((6, 0, -9), heading=-90, width=8).straight(4).left(90, 11).straight(17).left(90, 11)
    plank = h.deck(rails=None, surface="Wood", felt=("B97F45", "C88E52"))
    board = plank.lane(stub.end(), width=WIDTH).straight(LONG)
    isle = h.deck()
    isle.circle(-4, -48, 10.4)
    isle.cup(-0.5, -52.5)
    isle.lane(side.end(), width=8).straight(4)
    isle.lane(board.end(), width=WIDTH).straight(4)
    h.path = [(3.5, 0, -2.5), (6, 0, -9), *[tuple(side.at(d)[:3]) for d in (4, 9, 14, 20, 28, 36, 43, 50)], (-0.5, 0, -52.5)]
    h.island(around=[isle], margin=15)
    h.gallery = (-22, 0, -51, 0, -86, 0)

    afloat(h, "bay_wreck", 7, -27, turn=12, up=-0.6, scale=1.0)
    # Paper sharks patrol both sides of the plank. All fin, no bite.
    for x, z, reach, period, scale in ((-11, -25, 4.4, 17, 1.3), (3.2, -38, 2.4, -13, 0.8)):
        ring = h.decor("Spin", (x, h.land.water, z), (0, 1, 0), period=abs(period))
        h.place("bay_shark", (x + reach, h.land.water - 0.35, z, 0, 0, 0), scale=scale, decor=ring, solid=False)
    h.stand("bay_chest", -9, -62.5, turn=195, scale=1.15)
    h.stand("bay_palm_a", -17.5, -64, turn=100, scale=1.15)
    h.stand("bay_palm_b", 8, -67.5, turn=20, scale=1.1)
    h.stand("bay_duck", 8.5, -60, turn=165)
    h.stand("bay_crab", -14, -37.5, turn=200, scale=0.9)
    afloat(h, "bay_mooring", -9.3, -14)
    afloat(h, "bay_mooring", 27, -27, turn=70)
    afloat(h, "bay_gull", 27, -9, turn=120)
    afloat(h, "bay_buoy", -22, -12)
    h.scatter(["bay_shell_a", "bay_starfish", "bay_shell_b"], 7, clumps=3, scale=(0.6, 1.0))
    for x, z, turn, scale in ((-13, 1, 20, 1.0), (13.5, 7, 100, 0.8), (-3, 12.5, 200, 1.1)):
        afloat(h, "bay_suds", x, z, turn=turn, scale=scale)
    afloat(h, "bay_ripples", -9.3, -14, scale=0.55)
    bathroom(h, (0, -30), ("bay_shampoo", 24, 10), ("bay_towel", -12))
    h.sound("bay", (0, 0, -30), range=90)
