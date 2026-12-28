"""Meteor Belt: the hard one. Hop over slow meteors in low gravity, or take the long road around."""

from golfkit import outline, track
from golfkit.course import hole

from .dress import dust, moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, octagon, sky

STEP, GAP, REACH = 0.5, 1.4, 4.0


@hole("nebula_8", "Meteor Belt", par=3, hint="Wait until a meteor drifts by.")
def meteor_belt(h):
    h.gravity = 0.5
    y = 7 * STEP
    start = h.deck(y=y, **FELT)
    start.lane(width=12).straight(14).tee()
    start.open(outline.rect(1.5, -14, 6, 2.5))
    start.rail(outline.rect(0, -7, 24, 24), 1.8)
    z = -14
    stops = (
        0,
        -3,
        3,
        0,
    )  # the still meteors lie to the left and to the right, so nobody flies over all of them at once
    for i in range(3):
        # A slow meteor of dust, 9 long, then one that stands still, 8 long: the place to wait for the next.
        y -= STEP
        z -= GAP + 4.5
        slide = h.mover(
            "Slide", ((stops[i] + stops[i + 1]) / 2 - REACH, y, z), (2 * REACH, 0, 0), 12, phase=(0.25, 0.75, 0.25)[i]
        )
        middle = (stops[i] + stops[i + 1]) / 2
        h.place("meteor_ride", (middle - REACH, y, z, 0, 0, 0), mover=slide)
        z -= 4.5 + GAP
        y -= STEP
        if i < 2:
            h.place("meteor_stop", (stops[i + 1], y, z - 4, 0, 0, 0))
            z -= 8
    y = 0
    green = h.deck(y=y, **FELT)
    green.lane((0, z), width=12).straight(8)
    green.polygon(octagon(0, z - 14, 11, 10))
    green.open(outline.rect(0, z, 13, 2.5))
    green.rail(outline.circle(0, z - 14, 20), 2.8)
    cup = (1, z - 17)
    green.cup(*cup)
    side = start.lane((-4, -7), 90, width=6).straight(4)
    into = green.lane((-14, z - 14), -90, width=6).straight(5)
    road = track.bridge(h, side.end(), rail_height=2.2).straight(9).right(90, 10).straight(6).left(35, 12)
    road.right(70, 12, rise=-1.6).left(35, 12).to(into.start())
    # Moon dust at both ends of the road: it is safe, but nobody gets around it in one go.
    start.patch(side.stretch(0, 4), "Rough")
    green.patch(into.stretch(0, 4), "Rough")
    h.island(around=[start, green], margin=9, **moon("coral", 0.8))

    drift = h.decor("Slide", (0, 0, 0), (3, 0.8, -5), 15)
    h.place("robot_rider", (14, 3.5, -30, 0, 160, 0), solid=False, decor=drift)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 3, clumps=2, scale=(0.8, 1.4))
    h.scatter("crater_small", 1, scale=(0.8, 1.2))
    h.scatter(["screw_big", "moon_rock", "nut_big"], 1, scale=(0.5, 0.9))
    h.place("saucer", (38, 15, -58, 0, 150, 0), scale=1.7, solid=False)
    # Beside the tee.
    h.corner("moon_flag", 10.8, 0.5, 160, tint=dust("coral"))
    h.corner("crystal_e", -9.8, 0.4, 200, tint=CYAN)
    tracks(h, "coral", ("boots", [(-10, 7.5), (-2, 9), (6, 7), (9.2, 2.6)]))
    sky(h, [(-52, 18, -60, 1.6), (-30, 32, -100, 2)])
    h.place("tin_planet", (-16, 14, -108, 0, 0, 0), scale=1.9, tint=ORANGE, solid=False)
    h.light((cup[0], 7, cup[1]), LIME, 22)
    h.light((0, 9, -22), PINK, 20)
    h.light((0, 7, -48), CYAN, 22)
    h.effect("stardust", (0, 5, -30), scale=2)
    h.effect("stardust", (0, 4, -58), scale=2)
    h.sound("magnet_hum", (0, 2, -40), range=35)
