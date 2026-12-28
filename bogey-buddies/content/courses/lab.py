"""Ten holes that use every part of golfkit's decks, rails and tracks. For testing the kit: they are built into build/lab/.

/opt/art/venv/bin/python build.py lab          builds and checks them
rosim tools/solve.luau build/lab/holes/lab_1.json --quick     plays one with the real physics (from the project root)
"""

from golfkit import outline, track
from golfkit.course import hole


@hole("lab_1", "S-bend with an island", par=3, world="clover")
def s_bend(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(20).left(90, 11).straight(8).right(90, 11).straight(12).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1)
    deck.cut(outline.circle(*lane.xz(14), 1.3))
    deck.cut(outline.rect(*lane.xz(-14), 2.4, 5))
    h.island()


@hole("lab_2", "Banked hairpin", par=2, world="frost")
def hairpin(h):
    deck = h.deck()
    lane = deck.lane(width=7).straight(26).left(180, 9, bank=14).straight(26, width=9).tee()
    lane.cup(-5)
    deck.rail(lane.stretch(24, 56, "right"), 1.8)
    h.island()


@hole("lab_3", "Hill, bowl, ridge and waves", par=3, world="cove")
def bumps(h):
    deck = h.deck()
    lane = deck.lane(width=10).straight(70).tee()
    deck.hill(*lane.xz(14, 1.5), 3.4, 0.7)
    deck.bowl(*lane.xz(25, -1), 3.8, 0.6)
    deck.ridge(*lane.xz(35, -8), *lane.xz(35, 8), 5, 0.7)
    lane.waves(42, 54, 3, 0.5)
    lane.cup(-6, dish=0.35)
    deck.rail(lane.stretch(10, 70), 2.6)
    h.island()


@hole("lab_4", "Sand, ice, rough and a terrace", par=3, world="manor")
def grounds(h):
    deck = h.deck()
    lane = deck.lane(width=9).straight(18).right(60, 12).straight(30).tee()
    deck.patch(outline.circle(*lane.xz(12, 2.5), 2.2), "Sand")
    deck.patch(lane.stretch(20, 30), "Ice")
    deck.patch(outline.ellipse(*lane.xz(-16, -3), 2, 4, lane.heading(-16)), "Rough")
    deck.terrace(*lane.xz(-18), lane.heading(-18), 1.0, over=5)
    lane.cup(-5)
    h.island()


@hole("lab_5", "A bridge above its own lane", par=3, world="clover")
def over_and_under(h):
    low = h.deck()
    start = low.lane(width=8).straight(34).tee()
    bridge = track.bridge(h, start.end()).straight(26, rise=5.5).left(180, 10, bank=8).straight(28).left(90, 10)
    bridge.straight(26).legs(-6, skip=(105,))
    high = h.deck()
    lane = high.lane(bridge.end()).straight(14)
    high.circle(*lane.xz(-3), 8)
    lane.cup(-3)
    h.island()


@hole("lab_6", "Half-pipe and wall ride", par=3, world="frost")
def pipes(h):
    deck = h.deck()
    lane = deck.lane(width=8).straight(14).tee()
    pipe = track.halfpipe(h, lane.end()).straight(12).left(90, 11).straight(8)
    middle = h.deck()
    link = middle.lane(pipe.end()).straight(12)
    middle.rail(link.stretch(0, 12), 2.4)
    ride = track.wall_ride(h, link.end(), -150, 13)
    end = h.deck()
    lane = end.lane(ride.end()).straight(24)
    end.rail(lane.stretch(0, 16), 2.4)
    lane.cup(-5)
    h.island()


@hole("lab_7", "Loop", par=2, world="nebula")
def looping(h):
    deck = h.deck()
    lane = deck.lane(width=6).straight(12).tee()
    loop = track.loop(h, lane.end(), radius=6)
    end = h.deck()
    lane = end.lane(loop.end(), width=6).widen(12, 8).straight(26)
    lane.cup(-6)
    h.island()


@hole("lab_8", "Tube and helix", par=3, world="cove")
def pipework(h):
    deck = h.deck(y=8)
    lane = deck.lane(width=8).straight(16).tee()
    tube = track.tube(h, lane.end()).straight(9, rise=-3).left(90, 8).straight(5)
    middle = h.deck()
    link = middle.lane(tube.end(), width=6).straight(12)
    spiral = track.helix(h, link.end(), turns=1.25, radius=8, drop=7, side="right")
    end = h.deck()
    lane = end.lane(spiral.end()).straight(16)
    end.circle(*lane.xz(-2), 7)
    lane.cup(-2)
    h.island()


@hole("lab_9", "Jump over the pond", par=3, world="clover")
def pond_jump(h):
    deck = h.deck()
    lane = deck.lane(width=7).straight(12).tee()
    ramp = track.jump(h, lane.end(), angle=20, speed=48)
    x, y, z, *_ = ramp.lands(-1)
    end = h.deck(y=-1)
    end.rect(x, z - 11, 14, 34)
    end.cup(x, z - 22)
    lip = ramp.end()[2]
    h.island(ponds=[outline.ellipse(x, (lip + z + 6) / 2, 12, 7)])


@hole("lab_10", "Funnel to a lower level", par=3, world="nebula")
def funnel(h):
    top = h.deck(y=9)
    lane = top.lane(width=8).straight(26).tee()
    x, z = lane.xz(-1)
    top.circle(x, z, 9)
    top.funnel(x, z, 7.5, 2.2, drop=2.5)
    top.rail(outline.circle(x, z, 11), 2.8)
    low = h.deck(y=0)
    lane = low.lane((x, z + 6), width=10).straight(30)
    lane.cup(-5)
    h.island()
