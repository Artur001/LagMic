"""Ring Road: the lane runs around a tin planet on its own ring. Leave it at the exit or go round once more."""

from shapely import Polygon

from golfkit import gadgets, outline
from golfkit.course import hole

from .dress import moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, octagon, sky

RING, HALF = 19.0, 4.0


@hole("nebula_4", "Ring Road", par=3, hint="Once round the planet, please!")
def ring_road(h):
    start = h.deck(**FELT)
    lane = start.lane((RING, 36), width=8).straight(14).tee()
    ring = h.deck(**FELT)
    way_in = ring.lane(lane.end(), width=8).straight(24)
    ring.polygon(octagon(0, 0, RING + HALF, 16))  # sixteen sides look round and cost half as many parts
    ring.cut(Polygon(octagon(0, 0, RING - HALF, 16)))
    way_out = ring.lane((-RING, 0), 180, width=8).straight(22)
    ring.patch(way_out.stretch(12, 18), "Rough")  # moon dust calms the ball before the exit
    ring.slope(0, 3.5, about=(0, 22))  # tilted as a whole, like the ring of a real planet
    end = h.deck(**FELT)
    last = end.lane(way_out.end(), width=8).straight(8).right(70, 11).straight(9)
    x, z = last.xz(-1)
    end.circle(x, z, 10)
    cup = (x - 1.5, z + 1)
    end.cup(*cup)
    gadgets.boost(h, ring.at(13.4, -13.4, 45, lying=True), power=0.6)
    gadgets.boost(h, ring.at(-13.4, -13.4, 135, lying=True), power=0.6)
    ring.rail(outline.circle(0, 0, 40), 1.9)
    end.rail(outline.circle(x, z, 40), 1.6)
    # A little moon circles the cup. It is slow, and half of the way is always free.
    orbit = h.mover("Spin", (cup[0], 0, cup[1]), (0, 1, 0), 9)
    h.place("orbit_moon", (cup[0] + 5.2, 0, cup[1], 0, 0, 0), mover=orbit, tint=CYAN)
    # Where two decks meet at an angle their rails leave a hair's breadth; a fast ball must not find it.
    for x_ in (-RING, RING):
        for side in (-1, 1):
            h.solid("Box", "Wall", (x_ + side * (HALF + 0.55), 0.5, 22), (1, 1.6, 3))
    h.connect(lane.at(-1), way_in.at(2))
    h.connect(way_out.at(-2), last.at(2))
    h.island(around=[start, end], **moon("peach", 1.0))

    h.place("sleepy_planet", (0, 2.6, 0, 6, 209, 6), solid=False)  # its sleeping face looks to the tee
    h.stand("robot_golfer", 7, 30, turn=205)
    h.stand("neon_arrow", 12, 28, turn=180, tint=PINK, scale=1.1)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 6, clumps=2, scale=(0.8, 1.4))
    h.scatter("crater_small", 5, scale=(0.6, 1.2))
    h.scatter(["screw_big", "nut_big", "moon_rock"], 5, scale=(0.5, 0.9))
    # Beside the tee.
    h.corner("moon_marbles", 27.5, 34, 165, 1.05)
    h.corner("crystal_e", 9.5, 35.5, 200, 1.0, tint=LIME)
    tracks(h, "peach", ("round", [(8.5, 41), (14, 44.5), (22, 43), (27, 38.5)]))
    sky(h, [(-34, 16, -30, 1.6), (34, 20, -40, 2), (2, 30, -50, 1.5), (-44, 26, 0, 1.2), (46, 12, 0, 1.2)])
    h.place("saucer", (30, 13, -22, 0, 200, 8), scale=1.2, solid=False)
    h.place("satellite", (-32, 14, -26, 0, 150, -12), solid=False)
    h.place("tin_planet", (8, 14, -42, 0, 0, 0), scale=1.6, tint=LIME, solid=False)
    h.light((*cup, 0)[:1] + (7, cup[1]), LIME, 20)
    h.light((0, 6, 17), ORANGE, 26)
    h.light((0, 8, -18), PINK, 26)
    h.sound("clockwork", (0, 12, 0), range=40)  # the key of the planet
