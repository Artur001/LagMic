"""Dressing that several holes of Frosty Hollow share."""

from golfkit import outline

PINES = ["pine_a", "pine_b", "pine_c"]


def street_lamp(h, x, z, turn=0.0, range=20):
    """A lamp in a bobble hat, with its light."""
    h.stand("lamp_hat", x, z, turn)
    h.light((x, h.ground(x, z) + 7, z), "FFC66B", range=range, brightness=1.1)


def forest(h, count, clumps=3, seed=1, avoid=(), **more):
    """Pines in groups, and soft humps of snow between them; none right behind the tee, where the camera flies."""
    x, z = h.tee_spot[1:3]
    more["region"] = h.land.shape - outline.circle(x, z + 11, 17)
    for shape in avoid:
        more["region"] -= shape
    h.scatter(PINES, count, clumps=clumps, scale=(0.75, 1.15), keep_off=4, seed=seed, **more)
    h.scatter("snow_lump", count // 2 + 2, scale=(0.7, 1.5), keep_off=2.5, seed=seed + 7, region=more["region"])


def snowfall(h, *spots):
    for spot in spots:
        h.effect("snow_gust", spot, scale=1.4)
