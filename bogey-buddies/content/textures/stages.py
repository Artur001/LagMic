"""What stands in the painted sky of each world: one function per sky that sets up a Stage (diorama.py).

The sun stands where the light of the course comes from: `sun()` takes the ClockTime and GeographicLatitude of its lighting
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
    return join(moved(ball(1.7, color), (0, 2.6, 0)), moved(ball(1.2, color), (0.9, 3.9, 0.2)), turned([(0.4, -1), (0.4, 2)], "8C5F41", 8))


def pine(color="2F6B4F"):
    skirts = [turned([(1.9 - 0.45 * i, 1 + 1.5 * i), (0.25, 3.4 + 1.5 * i)], color, 14) for i in range(3)]
    snow = [turned([(1.25 - 0.4 * i, 2.35 + 1.5 * i), (0.2, 3.6 + 1.5 * i)], "F4F8FF", 14) for i in range(3)]
    return join(*skirts, *snow, turned([(0.4, -1), (0.4, 1.4)], "8C5F41", 8))


def cottage(wall="8A5A3C"):
    """A cottage under snow with a lit window; it looks along +Z."""
    window = [box((0.8, 0.9, 0.12), "FFC66B", (x, 1.5, 1.55)) for x in (-0.8, 0.8)]
    return join(box((4, 3.6, 3), wall, (0, 1, 0)), roof((4.9, 2.2, 4.1), "F4F8FF", (0, 2.7, 0)), *window,
                box((0.8, 2, 0.8), "7C5848", (1.2, 4, -0.4)))  # fmt: skip


def facing(turn):
    """The turn with which something in this direction looks back at the middle."""
    return -turn


def clover():
    """Early afternoon over sewn fields; far hills with windmills swim on a sea of cotton."""
    stage = Stage(sun(14.5, 12), ("FFF0D2", 2.5), ("CBE8FF", 0.75), ("EAF4FF", 0.62), soft=9)
    greens = ["8CC860", "79BB4F", "A2D06B", "D9CF6A", "6FB04A", "E6C864", "93C95B"]
    back = stage.ridge(2100, 330, -160, (0.9, 3.9), greens, 4, patch=170, bumps=19)
    front = stage.ridge(1450, 240, -160, (-1.6, 2.1), greens, 11, patch=110, bumps=23)
    for i, turn in enumerate((-152, -118, -63, -24, 17, 58, 104, 149)):
        stage.solid(moved(windmill(11 + 23 * i), back(turn, 6), 6.6 + 0.8 * (i % 3), facing(turn) + 18 * (-1) ** i))
    for i, turn in enumerate((-137, -84, -8, 41, 79, 127, 172)):
        stage.solid(moved(farm(), front(turn, 5), 5.2, facing(turn) + 25))
    rng = np.random.default_rng(3)
    for turn in rng.uniform(-180, 180, 90):
        hill, size = (back, 8.5) if rng.random() < 0.5 else (front, 6.0)
        stage.solid(moved(tree(("5FA845", "6DB44E", "4E9A3B")[rng.integers(3)]), hill(turn, 4), size * rng.uniform(0.7, 1.3)))
    stage.sea_of_clouds(100, 2, gaps=0.10, far=1250)
    for i, (turn, rise, away, width) in enumerate(((-36, 11, 1500, 430), (-8, 21, 1500, 330), (26, 8.5, 1700, 420), (63, 17, 1400, 460),
                                                   (98, 9, 1700, 380), (131, 24, 1300, 400), (165, 10, 1600, 470), (-158, 19, 1500, 340),
                                                   (-122, 9.5, 1600, 440), (-93, 26, 1300, 300), (-70, 8, 1800, 350))):  # fmt: skip
        stage.cloud(place(turn, rise, away), width, 2 + 5 * i, facing(turn) + (-1) ** i * 14, flat=0.8)
    return stage


STAGES = {"clover": clover}
