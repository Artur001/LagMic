"""Crater Bowl: a breather. The ball floats from the rim into a wide crater with the cup in its middle."""

from golfkit import outline
from golfkit.course import hole

from .dress import moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, crater_wall, glass_roof, glass_wall, inlay, octagon, sky

CRATER = (0, -30)


@hole("nebula_6", "Crater Bowl", par=2, hint="Just let it float.")
def crater_bowl(h):
    h.gravity = 0.5
    rim = h.deck(y=6, **FELT)
    lane = rim.lane((0, 4), width=12).straight(14).tee(4)
    rim.open(outline.rect(0, -10, 14, 2.5))
    rim.rail(outline.rect(0, -3, 20, 22), 2.6)
    ground = h.deck(**FELT)
    ground.polygon(octagon(*CRATER, 10))
    ground.open(outline.circle(*CRATER, 16))
    ground.cup(*CRATER)
    for radius, color in ((3.6, PINK), (6.6, CYAN), (9.6, LIME)):  # a target as big as the crater
        inlay(h, [(x, 0, z) for x, z in octagon(*CRATER, radius)], color, 0.4, closed=True)
    crater_wall(h, *CRATER, [(20.5, 4), (15.5, 1.5), (10, 0), (9.5, -0.02)])
    corners = [(x, 4, z) for x, z in octagon(*CRATER, 20.4)]
    way = [corners[(4 + i) % 8] for i in range(8)]
    door = way[0][2]
    side = 1 if way[0][0] > 0 else -1
    glass_wall(h, [(side * 7.1, 4, door), *way, (-side * 7.1, 4, door)], 9, neon=LIME, low=-0.2)
    # Two posts close the corners between the rim and the glass.
    for side in (-1, 1):
        h.solid("Box", "Wall", (side * 6.6, 6, -9.7), (2.6, 5, 1.0))
        bar(h, (side * 6.9, 3, -9.7), (side * 6.9, 9, -9.7), 1.5, "C9D2F0", "gloss")
    # A little moon circles the cup, slowly.
    orbit = h.mover("Spin", (CRATER[0], 0, CRATER[1]), (0, 1, 0), 10)
    h.place("orbit_moon", (6, 0, CRATER[1], 0, 0, 0), mover=orbit, tint=PINK)
    h.connect(lane.at(-1), ground.at(0, -26))
    h.gallery = (-33, 4.5, -16, 0, -66, 0)
    h.island(shape=[outline.circle(*CRATER, 25)], **moon("cheese", 0.8))

    # The dome: ribs of neon that meet in a lamp high above the cup.
    glass_roof(h, [(x, 13, z) for x, _, z in corners], (0, 20, CRATER[1]))
    h.place("glow_star", (0, 21.4, CRATER[1], 0, 0, 0), scale=1.4, tint="FFE27A", solid=False)
    drift = h.decor("Slide", (0, 0, 0), (-13, 2.5, -4), 26)
    h.place("sandwich", (7, 9.5, -34, 14, 30, -12), scale=0.95, solid=False, decor=drift)
    h.stand("robot_fisher", -11.5, -5, turn=135)
    h.stand("control_desk", 12, -5, turn=205)
    h.scatter("crater_small", 7, scale=(0.6, 1.5))
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 8, clumps=3, scale=(0.8, 1.5))
    h.scatter(["moon_rock", "moon_cheese", "screw_big"], 6, scale=(0.6, 1.0))
    # Beside the tee.
    h.land.clear(0, 10, 8)
    h.corner("moon_geode", 11, 2, 160, 1.1, tint=LIME)
    h.corner("crystal_d", -10.8, 3.2, 200, 1.0, tint=CYAN)
    tracks(h, "cheese", ("round", [(-11.5, -1), (-12.5, 4), (-8, 12.5), (0, 14.5), (8, 12.5)]))
    sky(h, [(-36, 18, -60, 1.6), (-24, 32, -80, 2), (32, 28, -76, 1.5), (42, 14, -40, 1.2)])
    h.place("glow_moon", (22, 30, -84, 0, -15, -14), scale=2.6, solid=False)
    h.place("tin_planet", (-32, 18, -54, 0, 0, 0), scale=1.6, tint=PINK, solid=False)
    for spot in ((0, 5, -30), (-9, 6, -26), (9, 6, -36)):
        h.effect("stardust", spot, scale=1.6, color=LIME)
    h.light((0, 9, -30), LIME, 24)
    h.light((-13, 8, -38), CYAN, 18)
    h.light((13, 8, -38), ORANGE, 18)
    h.sound("nebula", (0, 8, -30), range=50)
