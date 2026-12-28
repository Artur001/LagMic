"""Dressing that several holes of Frosty Hollow share."""

import math

from golfkit import footprints, outline

PINES = ["pine_a", "pine_b", "pine_c"]


def street_lamp(h, x, z, turn=0.0, range=20):
    """A lamp in a bobble hat, with its light."""
    h.stand("lamp_hat", x, z, turn)
    h.light((x, h.ground(x, z) + 7, z), "FFC66B", range=range, brightness=1.1)


def forest(h, count, clumps=3, seed=1, avoid=()):
    """Pines in groups, and soft humps of snow between them; none right behind the tee, where the camera flies."""
    x, z = h.tee_spot[1:3]
    region = h.land.shape - outline.circle(x, z + 11, 17)
    for shape in avoid:
        region -= shape
    h.scatter(PINES, count, region=region, clumps=clumps, scale=(0.75, 1.15), keep_off=4, seed=seed)
    h.scatter("snow_lump", count // 2 + 2, region=region, scale=(0.7, 1.5), keep_off=2.5, seed=seed + 7)


def tracks(h, *ways, plain=0):
    """Tracks in the snow, each (kind, points): see footprints.walk(). They lead to somebody, and tell what happened.
    The plain version has none: its terrain is too rough for such thin things."""
    for kind, points in ways:
        footprints.walk(h, points, kind, plain=plain, size=1.15 if kind == "boots" else 1.0)


def snowfall(h, *spots):
    for spot in spots:
        h.effect("snow_gust", spot, scale=1.4)


def horizon(h, *views, far=125, low=-17):
    """Hills with villages far away, so that the island never floats in plain white: (prop, direction) with 0 straight
    ahead of the tee and 90 to its left. `low` is the height of their feet."""
    middle = h.land.shape.centroid
    for prop, turn in views or (("far_village", 24), ("far_peaks", -26), ("far_peaks", 128), ("far_village", 236)):
        a = math.radians(turn)
        at = (middle.x - far * math.sin(a), low, middle.y - far * math.cos(a), 0, turn + 180, 0)
        h.place(prop, at, solid=False)
