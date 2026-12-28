from golfkit import gadgets, track
from golfkit.course import hole

from .looks import floor


@hole("manor_7", "Upstairs, Downstairs", par=3, hint="Fall down to fly up.")
def upstairs_downstairs(h):
    top = floor(h, y=10)
    top.rect(0, -8, 12, 18)
    top.tee(0, -3)
    walk = top.lane((5, -6), heading=-90, width=8).straight(9).left(90, 11).straight(34).left(90, 11).straight(4)
    end = top.lane((0, -46), width=12).straight(26)
    top.circle(*end.xz(-2), 9)
    walk.to(end.at(18))
    end.cup(-2, dish=0.4)
    from golfkit import outline

    top.open(outline.rect(0, -17, 11, 3))
    top.open(outline.rect(0, -46, 13, 2))
    pit = floor(h, y=0)
    pit.rect(0, -23, 12, 12)
    entry = h.zone("Portal", (0, 1.2, -23, 0, 0, 0), (11, 1.6, 11))
    leave = h.zone("PortalExit", (0, 11, -31, 18, 0, 0), (4, 5, 2))
    h.link(entry, leave)
    for x in (-6.5, 6.5):
        h.solid("Box", "Wood", (x, 7, -23, 0, 0, 0), (1, 14, 13))
    h.solid("Box", "Wood", (0, 7, -29.5, 0, 0, 0), (12, 14, 1))
    gadgets.pendulum(h, walk.at(44), period=5)
    h.island(around=[pit])


@hole("manor_8", "The Long Hall", par=4, hint="Three gates open like a wave.")
def long_hall(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(66).right(90, 12, bank=6).straight(24).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1, dish=0.4)
    side = deck.path([(-3, -8), (-14, -14), (-14, -46), (-3, -53)], width=5.4, radius=6)
    for i in range(3):
        gadgets.gate(h, lane.at(18 + 13 * i), period=5, phase=0.55 - 0.12 * i)
    gadgets.conveyor(h, lane.at(61), length=8, speed=22)
    gadgets.pendulum(h, lane.at(-14), period=5)
    h.island()


@hole("manor_9", "The Last Page", par=4, hint="Turn the pages, then go in.")
def last_page(h):
    first = floor(h, y=6)
    a = first.lane(width=8).straight(18).tee()
    second = floor(h, y=6)
    b = second.lane((0, -26.3), width=9).straight(18)
    third = floor(h, y=6)
    c = third.lane((0, -52.6), width=9).widen(12, 5).straight(20)
    gadgets.drawbridge(h, a.end(), period=6)
    gadgets.drawbridge(h, b.end(), period=6, phase=0.5)
    attic = floor(h, y=19)
    d = attic.lane((13, -80), heading=90, width=6).straight(9)
    gadgets.portal_pair(h, c.at(-3), d.at(2.5), tint="9FFFD0")
    slide = track.tube(h, d.end()).straight(22, rise=-6).left(30, 10, rise=-1).right(30, 10, rise=-1).straight(9)
    tray = floor(h, y=11)
    e = tray.lane(slide.end(), width=6).straight(6)
    x, z = e.xz(-1)
    tray.circle(x - 6, z, 9.5)
    tray.cup(x - 8, z, dish=0.4)
    h.island(around=[first, second, third])
