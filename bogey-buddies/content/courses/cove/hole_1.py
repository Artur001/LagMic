from golfkit import outline
from golfkit.course import hole


@hole("cove_1", "Land Ahoy", par=2, hint="Follow the pier onto the sand!")
def land_ahoy(h):
    pier = h.deck()
    dock = pier.lane((0, 0), width=10).straight(20).tee(4)
    isle = h.deck()
    lane = isle.lane(dock.end()).straight(4).left(42, 20).straight(12)
    isle.circle(*lane.xz(-1), 9)
    lane.cup(-1, side=1.5, dish=0.4)
    isle.patch(outline.ellipse(*lane.xz(-9, 3.6), 2.2, 3.2, lane.heading(-9)), "Sand")
    h.path = [(0, 0, -4), (0, 0, -20), *[tuple(lane.at(d)[:3]) for d in (4, 10, 16, 24)], tuple(lane.at(-1, 1.5)[:3])]
    h.island(around=[isle], margin=16)
