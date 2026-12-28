"""Lift Off: a straight launch pad with a booster on its right half, a small hill and a green shaped like a star."""

import math

from golfkit import gadgets, outline
from golfkit.course import hole

from .dress import dust, moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, inlay, sky


CUP = (-4.4, -43.0)


@hole("nebula_1", "Lift Off", par=2, hint="The arrows give your ball a push.")
def lift_off(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=9).straight(36).tee()
    x, z = lane.xz(-1)
    z -= 9
    points, small = [], []
    for i in range(10):
        a, r = math.radians(36 * i), 14.5 if i % 2 == 0 else 8.6
        points.append((x - r * math.sin(a + math.pi), z - r * math.cos(a + math.pi)))
        small.append((x + 0.72 * r * math.sin(a), z + 0.72 * r * math.cos(a)))
    deck.polygon(points)
    lane.hump(20, 11, 0.8)
    deck.rail(outline.rect(x, z + 14, 60, 90), 1.9)
    gadgets.boost(h, lane.at(10, 2.1, lying=True))
    h.place("oil_can", lane.at(28.5, -2.5, turn=60), tint=ORANGE)  # stands on the straight line to the cup
    # Over the arrows, once off the right rail and past the can: that is the way to a hole in one.
    deck.cup(*CUP)
    deck.slope(0, 2.6, about=(x, z + 9), shape=outline.rect(x, z - 12, 40, 42))  # the star leans towards the players
    line = [
        deck.at(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)[:3]
        for a, b in zip(small, small[1:] + small[:1])
        for t in (0, 0.33, 0.67)
    ]
    inlay(h, line, "FFE27A", 0.45, closed=True, up=0.09)
    h.island(hills=[(-24, -34, 9, 3)], **moon("lilac", 1.0))

    h.stand("launch_pad", 18, -29, turn=0)
    h.stand("rocket", 17.2, -29.5, turn=165, up=1.1)
    h.stand("robot_golfer", -10.5, -13, turn=195, scale=1.05)
    h.stand("control_desk", 11, -20.5, turn=135)
    h.stand("cable_reel", 11, -11, turn=30, tint=PINK)
    h.stand("moon_cheese", 17, -52, turn=200, scale=1.3)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 7, clumps=3, scale=(0.8, 1.3))
    h.scatter("crater_small", 5, scale=(0.6, 1.2))
    h.scatter(["screw_big", "nut_big", "moon_rock"], 7, scale=(0.5, 0.9))
    # Beside the tee.
    h.corner("moon_flag", 9.6, -1.5, 160, tint=dust("lilac"))
    h.corner("moon_helmet", -9.5, 1.5, 205, tint=dust("lilac"))
    tracks(
        h,
        "lilac",
        ("boots", [(-6.5, 8.5), (0, 8), (5.5, 5), (7.6, 0.2)]),
        ("round", [(-9.5, -9), (-11.5, -4), (-10, -1)]),
    )
    sky(
        h,
        [
            (-30, 13, -60, 1.5),
            (-42, 24, -80, 2.2),
            (28, 26, -78, 1.7),
            (4, 24, -96, 1.3),
            (-14, 30, -90, 1),
            (44, 14, -60, 1.2),
        ],
    )
    h.place("tin_planet", (-27, 14, -66, 0, 20, 0), scale=1.7, tint=PINK, solid=False)
    h.place("satellite", (33, 17, -74, 12, 200, 14), scale=1.2, solid=False)
    h.light((-7, 7, -43), CYAN, 20)
    h.light((-9, 6, -12), LIME, 14)
    h.effect("steam", (17, 2.6, -25), scale=1.4)
    h.sound("fan", (17, 2, -29), range=30)  # the rocket breathes
