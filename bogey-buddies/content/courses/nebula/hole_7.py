"""Tube Station: three glass tunnels. Express behind a gate, City with a bend, Scenic once around the station."""

import math

from golfkit import gadgets, outline
from golfkit.course import hole

from .dress import dust, moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, inlay, sky, tunnel


CUP = (-9, -71)


@hole("nebula_7", "Tube Station", par=3, hint="Which train will you take?")
def tube_station(h):
    top, low = h.deck(y=7, **FELT), h.deck(**FELT)
    top.lane(width=10).straight(12).tee()
    top.rect(0, -16, 20, 11)
    gadgets.gate(h, top.at(0, -20.5), width=6, period=4.4, open_share=0.6)
    low.rect(-4, -66, 32, 26)

    def line(entry, points, turn, neon, hoops=1, run=4.0):
        """One tunnel from the platform to the hall below; `turn` is the way the ball leaves it."""
        platform = top.lane(entry, width=5).straight(4)
        x, _, z = platform.at(-1)[:3]
        way = [(x, 7, z), (x, 7, z - 1.5), *points]
        tunnel(h, way, neon=neon, hoops=hoops)
        top.join(platform.end(), 5)
        exit = low.lane((points[-1][0], points[-1][2]), turn, width=5).straight(run)
        low.join(exit.start(), 5)
        h.connect((x, 7, z), exit.at(1))

    line((0, -21), [(0, 0, -50)], 0, CYAN)
    line((-7, -21), [(-11, 4.5, -33), (-17, 2, -41), (-17, 0, -50)], 0, PINK)
    around, count = [], 10
    for i in range(count + 1):
        a = 2 * math.pi * i / count
        around.append((7 + 9.5 * (1 - math.cos(a)), 6.7 - 5.2 * i / count, -28 - 9.5 * math.sin(a)))
    line((7, -21), [*around[:-1], (7, 1.4, -30), (7, 0, -50)], 0, LIME, hoops=2)
    low.patch(outline.rect(-4, -56.5, 40, 5), "Rough")  # a dusty platform: trains stop here
    h.place("station_clock", (-3.6, 0, -58.8, 0, 180, 0))  # stands between Express and the cup
    low.cup(*CUP)
    # The map of the station is painted on its floor: every line in its colour, from the tee to its tunnel, and from there
    # to the cup.
    for color, points in (
        (PINK, [(-1.6, -6), (-1.6, -9), (-7, -14.4), (-7, -21.5)]),
        (CYAN, [(0, -6), (0, -18.6)]),
        (LIME, [(1.6, -6), (1.6, -9), (7, -14.4), (7, -21.5)]),
    ):
        inlay(h, [(x, 7, z) for x, z in points], color, 0.4)
    for color, points in (
        (PINK, [(-17, -53), (-17, -64), (-11.2, -69.8)]),
        (CYAN, [(0, -53), (0, -57.5), (-7.8, -65.3), (-7.8, -68.7)]),
        (LIME, [(7, -53), (7, -65), (1, -71), (-6.4, -71)]),
    ):
        inlay(h, [(x, 0, z) for x, z in points], color, 0.4)
    low.rail(outline.rect(-4, -66, 40, 40), 1.8)
    h.island(margin=8, **moon("ash", 1.0))

    # Every line has its sign, the same colour as its hoops: star for Express, planet for City, moon for Scenic.
    for x, prop, color, scale in ((0, "glow_star", CYAN, 0.95), (7, "glow_moon", LIME, 0.75)):
        h.place(prop, (x, 14.4, -24.6, 0, 180, 0), scale=scale, tint=color, solid=False)
    h.place("tin_planet", (-7.4, 13.8, -24.8, 0, 0, 0), scale=0.7, tint=PINK, solid=False)
    for x, tall in ((3.6, 13), (-3.6, 13), (10, 13), (-10.4, 13)):
        bar(h, (x, 5, -24.8), (x, tall, -24.8), 0.45, "C9D2F0", "gloss")
    bar(h, (-10.6, 12.8, -24.8), (10.2, 12.8, -24.8), 0.6, "5561B8", "gloss")
    h.stand("station_tower", 16.5, -28, scale=1.05)
    h.stand("robot_conductor", 16.5, -58, turn=205, scale=1.2)
    h.scatter("crater_small", 1, scale=(0.6, 1.2))
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 2, clumps=2, scale=(0.8, 1.4))
    h.scatter("moon_rock", 1, scale=(0.5, 0.9))
    # Beside the tee.
    h.corner("moon_train", 10.3, -1, 145, tint=dust("ash"))
    h.corner("moon_helmet", -9.8, 1.5, 205, tint=dust("ash"))
    tracks(h, "ash", ("boots", [(-6, 7.5), (0, 8.5), (6, 6), (8.5, 2.5)]))
    sky(h, [(-34, 18, -60, 1.6), (-14, 30, -96, 2), (30, 28, -86, 1.4)])
    h.light((-9, 7, -70), LIME, 20)
    h.light((0, 10, -36), CYAN, 20)
    h.light((0, 12, -14), ORANGE, 16)
    h.sound("clockwork", (-3.6, 6, -58.8), range=30)
    h.sound("fan", (16.5, 3, -28), range=30)
