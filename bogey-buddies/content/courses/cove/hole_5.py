from golfkit import gadgets, outline
from golfkit.course import hole


@hole("cove_5", "Sponge Ferry", par=3, hint="Hop on the sponge and enjoy the ride.")
def sponge_ferry(h):
    dock = h.deck()
    dock.rect(0, -8, 14, 18)
    dock.tee(0, -3)
    reef = dock.lane((-5, 0, -5), heading=90, width=7).straight(5).right(90, 10).straight(8).right(40, 12).left(40, 12).straight(6)
    dock.open(outline.rect(0, -17, 5.6, 3))
    far = h.deck()
    far.rect(0, -45, 12, 12)
    lane = far.lane((0, 0, -46), width=9).straight(9).right(50, 14).straight(8)
    far.circle(*lane.xz(-1), 8.5)
    lane.cup(-1, dish=0.4)
    far.open(outline.rect(0, -39, 5.6, 3))
    far.lane(reef.end()).to((-3, 0, -46))
    gadgets.raft(h, (0, 0, -20.2, 0, 0, 0), (0, 0, -35.8, 0, 0, 0), period=9)
    h.path = [(0, 0, -3), (0, 0, -20), (0, 0, -36), (0, 0, -46), *[tuple(lane.at(d)[:3]) for d in (9, 16, 22)], tuple(lane.at(-1)[:3])]
    h.island(around=[far], margin=13)
