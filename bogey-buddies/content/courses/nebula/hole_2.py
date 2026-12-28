"""Moon Hop: the first hole with little gravity. A kicker throws the ball over a crater; who misses it rolls through."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, crater, glass_wall, octagon, ring, sky

CRATER = (0, -26)


@hole("nebula_2", "Moon Hop", par=2, hint="Up here everything falls slowly.")
def moon_hop(h):
    h.gravity = 0.5
    yard = h.deck(y=5, **FELT)
    lane = yard.lane((0, 6), width=14).straight(16).tee(4)
    ramp = track.jump(h, lane.end(), angle=22, speed=36, width=6)
    yard.open(outline.rect(0, -10, 15, 2.5))
    yard.rail(outline.rect(0, 0, 30, 30), 1.9)
    low = h.deck(y=0, **FELT)
    low.polygon(octagon(*CRATER, 16.5, 12))
    crater(h, low, *CRATER, [(11.5, 0), (8, -0.9), (4.5, -1.3)])
    for z in (-14, -38):
        h.connect((0, 0, z), (0, 0, -52 - z))
    x, y, z = ramp.lands(3)[:3]
    low.lane((0, -36), width=20).straight(-38 - z, rise=3).straight(28)
    low.cup(3, z - 13)
    low.open(outline.rect(0, -10, 15, 4))
    low.rail(outline.rect(0, -45, 50, 90), 2.8)
    for side in (-1, 1):
        round_ = ring(*CRATER, 17.7, 0, 32 * side, 140 * side, 4)
        glass_wall(h, [*round_, (side * 11.3, 0, -42), (side * 11.3, 0, z - 30)], 10, neon=CYAN)
        h.solid("Cylinder", "Wall", (side * 6.7, 6, -9.4, 0, 0, 90), (2.4, 1.3, 1.3))
        bar(h, (side * 6.7, 4, -9.4), (side * 6.7, 7.2, -9.4), 1.2, "C9D2F0", "gloss")
    glass_wall(h, [(-11.3, 0, z - 30.2), (11.3, 0, z - 30.2)], 10, neon=CYAN)
    h.island()

    # A friendly saucer watches the flight from the side; stardust shows how slowly everything falls here.
    h.place("saucer", (15, 13, -47, 0, 155, 0), scale=1.35, solid=False)
    h.stand("robot_golfer", -12.5, 1, turn=120, up=0)
    h.stand("neon_arrow", 11.5, -6, turn=180, tint=PINK, scale=1.2)
    h.scatter("crater_small", 8, scale=(0.6, 1.5))
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 6, clumps=2, scale=(0.8, 1.4))
    h.scatter(["moon_rock", "screw_big", "moon_cheese"], 6, scale=(0.6, 1))
    sky(h, [(-30, 16, -60, 1.6), (-20, 28, -90, 2), (24, 30, -86, 1.4), (38, 12, -40, 1.2), (2, 34, -100, 1.1)])
    h.place("glow_moon", (-15, 21, -78, 0, 15, 10), scale=2.4, solid=False)
    h.place("tin_planet", (27, 15, -72, 0, 0, 0), scale=1.6, tint=ORANGE, solid=False)
    for spot in ((0, 3, -26), (-7, 2, -30), (6, 2, -21)):
        h.effect("stardust", spot, scale=1.6, color=CYAN)
    h.light((3, 9, z - 12), LIME, 20)
    h.light((0, 5, -27), CYAN, 22)
