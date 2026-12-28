"""What stands in the painted sky of each world: one function per sky that sets up a Stage (diorama.py).

The sun stands where the light of the course comes from: `sun()` takes ClockTime and GeographicLatitude of its lighting
table. Everything here is far away, small and calm; nothing may look like a ball, a cup or a place to aim at.
"""

import math

import numpy as np

from .diorama import Stage, ball, box, join, moved, place, roof, turned


def sun(clock, latitude):
    """The way to the sun in Roblox at this time of the day."""
    angle, tilt = clock / 24 * 2 * math.pi, math.radians(23.5 - latitude)
    return np.array([math.sin(angle) * math.cos(tilt), -math.cos(angle) * math.cos(tilt), -math.sin(tilt)], np.float32)


def windmill(sails=20.0):
    """A toy windmill, 10 high, looking along +Z."""
    tower = turned([(2.3, -3), (2.2, 0), (1.5, 7)], "F4EBD9")
    cap = moved(turned([(2.0, 0), (1.9, 0.7), (1.1, 1.8), (0.1, 2.3)], "E4572E"), (0, 7, 0))
    wings = [moved(box((1.5, 5.4, 0.35), "FFF7E6", (0, 3.6, 2.1)), lean=sails + 90 * i) for i in range(4)]
    return join(tower, cap, *(moved(wing, (0, 7.6, 0)) for wing in wings), moved(ball(0.6, "E4572E"), (0, 7.6, 2.4)))


def farm():
    house = join(box((5, 4, 4), "E4572E", (0, 1, 0)), roof((5.8, 2.6, 5), "8C4A3A", (0, 3, 0)))
    return join(house, moved(turned([(1.1, -1), (1.1, 6), (0.7, 7), (0.1, 7.3)], "F4EBD9"), (4.2, 0, 0)))


def tree(color="4E9A3B"):
    return join(
        moved(ball(1.7, color), (0, 2.6, 0)),
        moved(ball(1.2, color), (0.9, 3.9, 0.2)),
        turned([(0.4, -1), (0.4, 2)], "8C5F41", 8),
    )


def pine(color="2F6B4F"):
    skirts = [turned([(1.9 - 0.45 * i, 1 + 1.5 * i), (0.25, 3.4 + 1.5 * i)], color, 14) for i in range(3)]
    snow = [turned([(1.25 - 0.4 * i, 2.35 + 1.5 * i), (0.2, 3.6 + 1.5 * i)], "F4F8FF", 14) for i in range(3)]
    return join(*skirts, *snow, turned([(0.4, -1), (0.4, 1.4)], "8C5F41", 8))


def cottage(wall="8A5A3C"):
    """A cottage under snow with a lit window; it looks along +Z."""
    window = [box((0.8, 0.9, 0.12), "FFC66B", (x, 1.5, 1.55)) for x in (-0.8, 0.8)]
    return join(
        box((4, 3.6, 3), wall, (0, 1, 0)),
        roof((4.9, 2.2, 4.1), "F4F8FF", (0, 2.7, 0)),
        *window,
        box((0.8, 2, 0.8), "7C5848", (1.2, 4, -0.4)),
    )


def facing(turn):
    """The turn with which something in this direction looks back at the middle."""
    return -turn


def island(top, side="B27C48", edge="E9DFC6"):
    """A small floating world, 20 wide, its ground at height 0."""
    ground = turned([(9.4, -0.9), (10, -0.3), (9.7, 0.1), (8.5, 0.25)], top, 28)
    rim = turned([(9.0, -1.5), (9.3, -1.2), (9.3, -0.8)], edge, 28)
    root = turned([(0.6, -8.5), (2.2, -7.4), (4.2, -5), (7.4, -3.2), (9.0, -1.4)], side, 28)
    return join(ground, rim, root)


def farm_world():
    return join(
        island("6DBE4F"),
        moved(windmill(), (-2.5, 0.2, 0), 1.15),
        moved(farm(), (4.6, 0.2, -1), 0.8, -20),
        moved(tree(), (-7, 0.2, 1.5), 0.8),
        moved(tree("5FA845"), (2.2, 0.2, 3.5), 0.6),
    )


def winter_world():
    snowman = join(
        ball(1.2, "FFFFFF"),
        moved(ball(0.85, "FFFFFF"), (0, 1.6, 0)),
        turned([(0.7, 2.3), (0.7, 2.5), (0.45, 2.6), (0.45, 3.4)], "E8465A", 12),
    )
    return join(
        island("F4F8FF", "8C5F41", "A9DDF5"),
        moved(cottage(), (1.2, 0, 0), 1.35, 15),
        moved(pine(), (-4.6, 0, -1), 1.25),
        moved(pine(), (-6.8, 0, 2), 0.85),
        moved(pine(), (6.6, 0, -2), 1.05),
        moved(snowman, (5.4, 0.8, 3), 0.9),
    )


def pirate_world():
    hull = turned([(1.0, 0), (2.0, 0.9), (2.2, 2.2), (1.9, 2.2)], "B5793E", 20)
    hull = hull[0] * np.array([1.9, 1, 0.9]), hull[1], hull[2]
    masts = [turned([(0.16, 1), (0.16, 10.5 - 2 * i)], "8C5F41", 8) for i in range(2)]
    sails = [box((3.4, 2.6, 0.35), "FFF3DF", (0, h, 0.5)) for h in (4.6, 7.8)]
    ship = join(
        hull,
        moved(join(masts[0], *sails), (-0.9, 0, 0)),
        moved(join(masts[1], moved(sails[0], (0, 0.6, 0), 0.9)), (2.4, 0, 0)),
        box((1.7, 0.9, 0.2), "FF6B5A", (-0.1, 10, 0)),
    )
    palm = join(
        turned([(0.32, -1), (0.24, 3.6)], "B5793E", 10),
        *(moved(box((2.6, 0.2, 0.8), "3FAE62", (1.2, 0, 0)), (0, 3.7, 0), 1, 72 * i, -16) for i in range(5)),
    )
    return join(
        island("2FB3AC", "C79A6B", "F2D49B"),
        moved(ship, (-1.2, -0.2, 0.5), 1.0, 12),
        moved(ball(2.6, "F2D49B", 0.3), (6, 0.1, -1)),
        moved(palm, (6, 0.7, -1), 1.1),
    )


def haunted_world():
    def tower(high, wide, color="5B3A8C"):
        hat = moved(turned([(wide * 1.35, 0), (0.1, wide * 3)], "2B2350", 8), (0, high, 0))
        return join(
            box((wide * 1.8, high + 1, wide * 1.8), color, (0, high / 2 - 0.5, 0)),
            hat,
            box((wide * 0.7, wide * 1.1, 0.2), "FFC66B", (0, high * 0.68, wide * 0.95)),
        )

    pumpkin = join(ball(1.5, "FF8B3D", 0.8), turned([(0.25, 1), (0.2, 1.7)], "4F7D5C", 8))
    return join(
        island("4F7D5C", "6B5A9A", "E9E2CF"),
        moved(tower(4.4, 2.0), (0, 0, 0), lean=-2),
        moved(tower(7, 1.2, "6E4AA3"), (-3.4, 0, -0.4), lean=4),
        moved(tower(3.2, 1.1, "6E4AA3"), (3.3, 0, 0.4), lean=-5),
        moved(pumpkin, (6.4, 1.0, 2.4)),
    )


def space_world():
    rocket = join(
        turned([(1.0, 1), (1.5, 2.6), (1.5, 5), (0.9, 7.2), (0.1, 8.6)], "E8ECFA", 20),
        turned([(1.53, 3.6), (1.53, 4.6)], "FF4FD8", 20),
        *(moved(box((1.9, 2.4, 0.4), "FF9A3D", (1.7, 1.4, 0)), turn=120 * i + 30) for i in range(3)),
    )
    planet = join(ball(1.9, "FF9A3D"), turned([(2.6, -0.1), (3.6, -0.1), (3.6, 0.1), (2.6, 0.1)], "FFE39A", 28))
    dish = join(
        turned([(0.3, -1), (0.3, 1.6)], "C9D2F0", 8),
        moved(turned([(0.2, 0), (1.6, 0.8), (1.7, 1)], "22C7E3", 16), (0, 1.6, 0), lean=30),
    )
    return join(
        island("8E86CF", "3A3F88", "22C7E3"),
        moved(rocket, (-2, 0, 0), 1.1),
        moved(planet, (5.2, 7.4, 0), 1.0, lean=18),
        moved(dish, (5, 0, 1.5), 1.1),
    )


def clover():
    """Early afternoon over sewn fields; far hills with windmills swim on a sea of cotton."""
    stage = Stage(sun(14.5, 12), ("FFEFD0", 2.2), ("A9D4FF", 0.62), ("BFE0FF", 0.5), soft=9)
    greens = ["8CC860", "79BB4F", "A2D06B", "D9CF6A", "6FB04A", "E6C864", "93C95B"]
    back = stage.ridge(2300, 330, -330, (0.6, 3.9), greens, 4, patch=170, bumps=17, flat=0.12)
    front = stage.ridge(1650, 260, -300, (-2.6, 2.0), greens, 11, patch=120, bumps=21, flat=0.1)
    for i, turn in enumerate((-152, -118, -63, -24, 17, 58, 104, 149)):
        stage.solid(moved(windmill(11 + 23 * i), back(turn, 6), 7.4 + 0.8 * (i % 3), facing(turn) + 18 * (-1) ** i))
    for i, turn in enumerate((-137, -84, -8, 41, 79, 127, 172)):
        stage.solid(moved(farm(), front(turn, 5), 6, facing(turn) + 25))
    rng = np.random.default_rng(3)
    for turn in rng.uniform(-180, 180, 90):
        hill, size = (back, 9.5) if rng.random() < 0.5 else (front, 7.0)
        stage.solid(
            moved(tree(("5FA845", "6DB44E", "4E9A3B")[rng.integers(3)]), hill(turn, 4), size * rng.uniform(0.7, 1.3))
        )
    stage.sea_of_clouds(150, 2, gaps=0.46, color="E2EEFA")
    clouds = (
        (-36, 11, 430), (-8, 21, 300), (26, 9, 420), (63, 17, 460), (98, 9, 330), (131, 25, 400), (165, 10, 470),
        (-158, 19, 320), (-122, 10, 440), (-93, 27, 300), (-66, 9, 330),
    )  # fmt: skip
    for i, (turn, rise, width) in enumerate(clouds):
        stage.cloud(place(turn, rise, 800), width * 0.68, 2 + 5 * i, facing(turn) + 5 * (-1) ** i, flat=0.95)
    return stage


def frost():
    """Morning over snowy hills: villages with lit windows, bands of cloud, lilac mist where the ground should be."""
    stage = Stage(sun(9.5, 38), ("FFDCC0", 2.0), ("C9C6FF", 0.62), ("F3CFE6", 0.5), soft=8)
    snow = ["ECEFFF", "E4E8FB", "F3F0FF"]
    back = stage.ridge(2400, 340, -330, (1.2, 4.6), snow, 21, patch=300, bumps=15, flat=0.3)
    middle = stage.ridge(1900, 280, -330, (-0.4, 2.6), snow, 5, patch=300, bumps=19)
    front = stage.ridge(1450, 240, -300, (-3.4, 0.4), snow, 14, patch=300, bumps=17)
    lit = {"FFC66B": 5.0}
    rng = np.random.default_rng(8)
    for hill, size, count in ((back, 9.5, 46), (middle, 8.5, 60), (front, 7.0, 60)):
        for turn in rng.uniform(-180, 180, count):
            green = ("2F6B4F", "3B7A62", "447F74")[rng.integers(3)]
            stage.solid(moved(pine(green), hill(turn, 6), size * rng.uniform(0.7, 1.35)))
    for turn in (-164, -128, -71, -33, 12, 47, 88, 139):
        for step in range(4):
            wall = ("8A5A3C", "A85A55", "6E86A8")[rng.integers(3)]
            where = turn + 1.15 * (step - 1.5) + rng.uniform(-0.2, 0.2)
            stage.solid(
                moved(cottage(wall), middle(where, 7), rng.uniform(9, 12), facing(where) + rng.uniform(-30, 30)),
                lit,
                smooth=False,
            )
    stage.sea_of_clouds(160, 31, gaps=0.34, color="E4DCF8", flat=0.6, top=-4.6)
    clouds = (
        (-150, 9, 520), (-104, 13, 430), (-58, 8.5, 560), (-14, 14, 420), (33, 9.5, 540), (76, 15, 460),
        (118, 8, 560), (160, 16, 430),
    )  # fmt: skip
    for i, (turn, rise, width) in enumerate(clouds):
        stage.cloud(place(turn, rise, 900), width, 3 + 4 * i, facing(turn), flat=0.42)
        stage.cloud(place(turn + 13, rise - 1.7, 950), width * 0.6, 5 + 4 * i, facing(turn + 13), flat=0.42)
    return stage


def cove():
    """Rows of foam on the edge of the sea, in the late light that falls through the bathroom window."""
    stage = Stage(sun(16.4, 14), ("FFCFA6", 2.3), ("DCE6F2", 0.72), ("F8C6B8", 0.6), soft=8)
    rng = np.random.default_rng(12)
    for away, rise, width, count, seed in ((2300, 1.2, 640, 30, 1), (1700, -0.3, 400, 34, 2), (1300, -1.6, 260, 38, 3)):
        for i in range(count):
            turn = (i + rng.uniform(-0.35, 0.35)) / count * 360
            wide = width * rng.uniform(0.7, 1.3)
            stage.cloud(
                place(turn, rise, away) - np.array([0, 0.16 * wide, 0]),
                wide,
                seed + 3 * i,
                facing(turn),
                flat=0.8,
                kind="cloud",
            )
    clouds = (
        (-150, 12, 300), (-128, 18, 220), (-38, 15, 330), (-8, 10, 260), (22, 19, 300), (55, 11, 340), (96, 16, 300),
        (128, 10, 260), (158, 20, 320),
    )  # fmt: skip
    for i, (turn, rise, width) in enumerate(clouds):
        stage.cloud(place(turn, rise, 800), width, 2 + 5 * i, facing(turn), flat=0.95)
    return stage


def clubhouse():
    """Dusk over a rosy sea of clouds. The five worlds float in the distance."""
    stage = Stage(
        sun(17.75, 18) + np.array([0, 0.09, 0], np.float32), ("FFB184", 2.6), ("A89CE8", 0.62), ("E8A6C4", 0.42), soft=7
    )
    stage.sea_of_clouds(150, 41, gaps=0.3, far=2300.0, color="FFF4F2", top=-1.2)
    worlds = (
        (farm_world, -48, 9.5),
        (winter_world, 42, 11),
        (pirate_world, 84, 7.5),
        (haunted_world, 128, 11.5),
        (space_world, -142, 10),
    )
    for world, turn, rise in worlds:
        stage.solid(moved(world(), place(turn, rise, 620), 5.4, facing(turn) + 14), {"FFC66B": 2.5}, smooth=True)
    clouds = (
        (-108, 9, 340), (-70, 17, 300), (-18, 13, 360), (12, 20, 260), (64, 18, 300), (106, 15, 320), (158, 9, 380),
        (-176, 19, 280),
    )  # fmt: skip
    for i, (turn, rise, width) in enumerate(clouds):
        stage.cloud(place(turn, rise, 900), width, 1 + 5 * i, facing(turn), flat=0.7)
    return stage


def manor():
    """A sea of clouds in the light of the moon, which hangs a little to the left of the front."""
    stage = Stage(place(-17, 24, 1), ("E6BFEA", 1.5), ("7F74DC", 0.5), ("5A3F9A", 0.4), soft=7)
    stage.sea_of_clouds(150, 57, gaps=0.42, color="B9A2E6", top=-3.5)
    return stage


STAGES = {"manor": manor, "clover": clover, "frost": frost, "cove": cove, "clubhouse": clubhouse}
