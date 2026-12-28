"""Moon Hop: the first hole with little gravity. A kicker throws the ball over a crater; who misses it rolls through."""

import math

from golfkit import outline, track
from golfkit.course import hole

from .dress import moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, crater, glass_wall, neon_line, octagon, sky

CRATER, RIM = (0, -25), 15.5


@hole("nebula_2", "Moon Hop", par=2, hint="Up here everything falls slowly.")
def moon_hop(h):
    h.gravity = 0.5
    yard = h.deck(y=5, **FELT)
    lane = yard.lane((0, 6), width=14).straight(16).tee(4)
    ramp = track.jump(h, lane.end(), angle=22, speed=36, width=6)
    yard.open(outline.rect(0, -10, 15, 2.5))
    yard.rail(outline.rect(0, 0, 30, 30), 1.9)
    low = h.deck(y=0, **FELT)
    low.polygon(octagon(*CRATER, RIM, 12))
    crater(h, low, *CRATER, [(11.5, 0), (8, -0.9), (4.5, -1.3)])
    for z in (-14, -38):
        h.connect((0, 0, z), (0, 0, -52 - z))
    x, y, z = ramp.lands(3)[:3]
    low.lane((0, -38), width=20).straight(2.5).straight(-40.5 - z, rise=3).straight(28)
    low.cup(3, z - 13)
    low.open(outline.rect(0, -10, 15, 4))
    low.rail(outline.rect(0, -45, 50, 90), 2.8)
    for side in (-1, 1):
        # The glass stands right behind the rails: a ball that hits it must fall back into the crater, not beside it.
        corners = [(x, 0, z_) for x, z_ in octagon(*CRATER, RIM + 1.05, 12) if x * side > 6]
        corners.sort(key=lambda c: -c[2])
        glass_wall(
            h,
            [(side * 8.1, 0, -2), (side * 8.1, 0, -9.9), *corners, (side * 11.1, 0, -37), (side * 11.1, 0, z - 29)],
            15,
            neon=CYAN,
            tube=0.25,
        )
        h.solid("Cylinder", "Wall", (side * 6.7, 6, -9.4, 0, 0, 90), (2.4, 1.3, 1.3))
        bar(h, (side * 6.7, 4, -9.4), (side * 6.7, 7.2, -9.4), 1.2, "C9D2F0", "gloss")
    glass_wall(h, [(-11.1, 0, z - 29.1), (11.1, 0, z - 29.1)], 19, neon=CYAN, tube=0.25)
    h.island(gap=2.4, **moon("mint", 0.8))

    # Three hoops of neon hang exactly where a well hit ball flies: they show the way over the crater, and it feels grand
    # to go through them.
    _, lip, edge = ramp.end()[:3]
    for t, color, size in ((0.16, PINK, 1.9), (0.38, CYAN, 2.1), (0.6, LIME, 2.3)):
        up, along = 36 * math.sin(math.radians(22)), 36 * math.cos(math.radians(22))
        cy, cz = lip + 0.6 + up * t - 47.5 / 2 * t * t, edge - along * t
        ring = [
            (size * math.sin(a), cy + size * math.cos(a), cz) for a in (math.radians(45 * i + 22.5) for i in range(8))
        ]
        neon_line(h, ring, color, 0.32, closed=True, name="hoop")

    # A friendly saucer watches the flight from the side; stardust shows how slowly everything falls here.
    h.place("saucer", (-17, 12, -50, 0, 205, 0), scale=1.35, solid=False)
    h.place("robot_float", (12.5, 6.5, -8, 0, 165, 0), solid=False)
    h.scatter("crater_small", 6, scale=(0.6, 1.5))
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 5, clumps=2, scale=(0.8, 1.4))
    h.scatter(["moon_rock", "screw_big", "moon_cheese"], 6, scale=(0.6, 1))
    # Beside the tee.
    h.corner("moon_rover", 11.6, 2.8, 150, tint=ORANGE)
    h.corner("crystal_d", -10.5, 4.5, 200, 1.1, tint=PINK)
    tracks(h, "mint", ("wheels", [(-13, 8), (-9, 13.5), (1, 15), (9.5, 12), (12.2, 6)]))
    sky(h, [(-30, 16, -60, 1.6), (-20, 28, -90, 2), (24, 30, -86, 1.4), (38, 12, -40, 1.2), (2, 34, -100, 1.1)])
    h.place("glow_moon", (-15, 21, -78, 0, 15, 10), scale=2.4, solid=False)
    h.place("tin_planet", (27, 15, -72, 0, 0, 0), scale=1.6, tint=ORANGE, solid=False)
    for spot in ((0, 3, -26), (-7, 2, -30), (6, 2, -21)):
        h.effect("stardust", spot, scale=1.6, color=CYAN)
    h.light((3, 9, z - 12), LIME, 20)
    h.light((0, 5, -27), CYAN, 22)
    h.sound("magnet_hum", (-17, 12, -50), range=35)  # the saucer
