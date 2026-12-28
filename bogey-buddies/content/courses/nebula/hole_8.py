"""Meteor Belt: the hard one. Hop over slow meteors in low gravity, or take the long road around."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import CYAN, FELT, LIME, ORANGE, PINK, octagon, sky

STEP, GAP, REACH = 0.8, 1.7, 5.5


@hole("nebula_8", "Meteor Belt", par=4, hint="Wait until a meteor drifts by.")
def meteor_belt(h):
    h.gravity = 0.5
    y = 7 * STEP
    start = h.deck(y=y, **FELT)
    lane = start.lane(width=12).straight(14).tee()
    start.open(outline.rect(0, -14, 9, 2.5))
    start.rail(outline.rect(0, -7, 24, 24), 1.8)
    z, way = -14, [(0, y, -3), (0, y, -13)]
    stops = (0, -5, 5, 0)  # the still meteors lie to the left and to the right, so nobody flies over all of them at once
    for i in range(3):
        # A slow meteor of dust, 9 long, then one that stands still, 8 long: the place to wait for the next.
        y -= STEP
        z -= GAP + 4.5
        slide = h.mover("Slide", ((stops[i] + stops[i + 1]) / 2 - REACH, y, z), (2 * REACH, 0, 0), 12, phase=(0.25, 0.75, 0.25)[i])
        middle = (stops[i] + stops[i + 1]) / 2
        h.place("meteor_ride", (middle - REACH, y, z, 0, 0, 0), mover=slide)
        way.append((middle, y, z))
        z -= 4.5 + GAP
        y -= STEP
        if i < 2:
            h.place("meteor_stop", (stops[i + 1], y, z - 4, 0, 0, 0))
            way += [(stops[i + 1], y, z - 1.5), (stops[i + 1], y, z - 6.5)]
            z -= 8
    y = 0
    green = h.deck(y=y, **FELT)
    green.lane((0, z), width=12).straight(8)
    green.polygon(octagon(0, z - 14, 11, 10))
    green.open(outline.rect(0, z, 13, 2.5))
    green.rail(outline.circle(0, z - 14, 20), 2.8)
    cup = (1, z - 17)
    green.cup(*cup)
    h.path = [*way, (0, 0, z - 2), (0, 0, z - 8), (cup[0], 0, cup[1])]
    side = start.lane((-4, -7), 90, width=6).straight(4)
    into = green.lane((-14, z - 14), -90, width=6).straight(5)
    road = track.bridge(h, side.end(), rail_height=2.2).straight(10).right(90, 10).straight(10).left(60, 9)
    road.right(120, 9, rise=-1.6).left(60, 9).to(into.start())
    h.island(around=[start, green], margin=9)

    h.stand("robot_golfer", 10.5, -5, turn=150)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 7, clumps=3, scale=(0.8, 1.4))
    h.scatter("crater_small", 4, scale=(0.6, 1.2))
    h.scatter(["screw_big", "moon_rock", "nut_big"], 5, scale=(0.5, 0.9))
    h.place("saucer", (20, 10, -48, 0, 150, 0), scale=1.3, solid=False)
    h.place("satellite", (26, 16, -80, 10, 200, 16), scale=1.2, solid=False)
    h.place("sandwich", (15, 3, -26, 20, 40, 30), scale=0.7, solid=False)
    sky(h, [(-52, 18, -60, 1.6), (-30, 32, -100, 2), (18, 32, -110, 1.5), (38, 20, -30, 1.2)])
    h.place("tin_planet", (-16, 14, -108, 0, 0, 0), scale=1.9, tint=ORANGE, solid=False)
    h.light((cup[0], 7, cup[1]), LIME, 22)
    h.light((0, 9, -22), PINK, 20)
    h.light((0, 7, -48), CYAN, 22)
    h.effect("stardust", (0, 5, -30), scale=2)
    h.effect("stardust", (0, 4, -58), scale=2)
