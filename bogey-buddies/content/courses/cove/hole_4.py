from golfkit import outline
from golfkit.course import hole


@hole("cove_4", "Walk the Plank", par=3, hint="Brave? Take the plank. Clever? Take the pier.")
def walk_the_plank(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 16)
    dock.tee(-1.5, -3)
    stub = dock.lane((-2, 0, -14), width=3.2).straight(2)
    side = dock.lane((6, 0, -8), heading=-90, width=8).straight(3).left(90, 11).straight(18).left(90, 11)
    plank = h.deck(rails=None)
    plank.lane(stub.end(), width=3.2).straight(22)
    isle = h.deck()
    isle.circle(-3, -48, 10)
    isle.cup(-6.5, -50)
    isle.lane(side.end(), width=8).straight(4)
    isle.open(outline.circle(-2, -39, 3.4))
    h.path = [(-1.5, 0, -3), (6, 0, -8), *[tuple(side.at(d)[:3]) for d in (8, 16, 26, 36, 46, 54)], (-6.5, 0, -50)]
    h.island(around=[isle], margin=14)
