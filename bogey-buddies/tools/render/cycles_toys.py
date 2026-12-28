"""Things for our pictures that no hole contains: balls with hats, the name in big toy letters, cotton smoke, snow.

The letters are the ones of the logo (content/textures/logo.py), sawn out of thick wood, with a felt front that is sewn on.
They face +Z, towards somebody who looks along the hole.
"""

import math

import numpy as np
from cycles_stage import grow, shift, spin, standing
from golfkit.shapes import PropBuilder, lump
from shapely.affinity import translate
from textures.logo import BALL, BOTTOM, LETTERS, TOP

TALL = 14.0  # units; the letters are drawn this high


def _letter(name, face, thread):
    """One letter, centred on its middle, about 5 units thick."""
    p = PropBuilder(f"promo_{name}_{face}".lower())
    p.handmade = 0
    left, _, right, _ = LETTERS[name].bounds
    shape = translate(LETTERS[name], -(left + right) / 2, -TALL / 2)
    p.prism(shape, 3.6, at=(0, 0, -0.9), bevel=0.45, look="timber", tile=9)
    p.prism(shape.buffer(-0.18, 8), 2.0, at=(0, 0, 1.0), bevel=0.75, look="fabric", color=face, tile=3.4)
    seam = shape.buffer(-1.0, 8).simplify(0.03)
    for part in getattr(seam, "geoms", [seam]):
        if part.length > 6:
            points = [(x, y, 1.98) for x, y in part.exterior.coords[:-1]]
            p.stitches(points, pitch=1.7, length=1.05, width=0.42, up=(0, 0, 1), closed=True, color=thread)
    return p.finish()


def title(stage, base, size, hat=None):
    """The name of the game: "BOGEY" above "BUDDIES" on a gentle arch, letters about `size` studs high.

    `base` is the frame of the middle of the lower edge. As in the logo a golf ball stands in for the O; it may wear a hat.
    """
    unit = size / TALL
    for row, scale, lift in ((TOP, 1.12, 16.6), (BOTTOM, 1.0, 0)):
        x = -sum(_width(name) + 1 for name, *_ in row) * scale / 2
        for name, face, thread, tilt, step in row:
            middle = x + (_width(name) + 1) * scale / 2
            x += (_width(name) + 1) * scale
            place = (middle, lift + step - middle**2 / 500 + TALL / 2, 0.25 * tilt)
            turn = math.radians(tilt - middle * 0.23)
            at = base @ grow(unit) @ shift(place) @ spin((0, 0, 1), turn) @ grow(scale)
            if name == "O":
                at = at @ grow(BALL * 1.04)
                stage.prop("ball_classic", at @ spin((1, 0, 0), 0.25) @ spin((0, 0, 1), -0.3), tint="E8465A")
                if hat:
                    stage.prop(hat, at @ shift((0, 0.49, 0)) @ spin((0, 1, 0), 2.9))
                continue
            stage.built(_letter(name, face, thread), at)
            if name == "I":  # its dot
                stage.prop("ball_classic", at @ shift((-0.1, 4.9, 0.2)) @ grow(5.6) @ spin((1, 0, 0), 1.2), tint="2F9BE0")


def _width(name):
    left, _, right, _ = LETTERS[name].bounds if name != "O" else (0, 0, BALL, 0)
    return right - left


def cotton(stage, at, size, seed, tint=("D3DCF0", "FFFFFF")):
    """A puff of cotton wool, about `size` studs wide."""
    random = np.random.default_rng(seed)
    p = PropBuilder(f"promo_cotton_{seed}")
    p.handmade = 0
    lumps = [lump((0, 0, 0), 0.3)]
    around = np.arange(26) * math.pi * (3 - math.sqrt(5))
    rise = 1 - 2 * (np.arange(26) + 0.5) / 26
    for turn, high in zip(around, rise):
        flat = math.sqrt(1 - high * high)
        away = np.array([math.cos(turn) * flat, high, math.sin(turn) * flat]) + random.normal(0, 0.15, 3)
        lumps.append(lump(away * random.uniform(0.27, 0.36), float(random.uniform(0.1, 0.19))))
    p.blob(lumps, melt=0.035, bumpy=0.02, triangles=6000, color="FFFFFF", gradient=tint)
    stage.built(p.finish(), shift(at) @ spin(random.normal(0, 1, 3), 0.5) @ grow(size))


def shot(stage, muzzle, ball, away, size=3.4, seed=1, puffs=7, sag=1.0):
    """What a cannon leaves in the air: a big puff at its mouth and smaller ones along the way to the ball.

    `away` is the share of the way at which the last puff hangs, `sag` how much the way is bent upwards.
    """
    muzzle, ball = np.asarray(muzzle, float), np.asarray(ball, float)
    for number, share in enumerate(np.linspace(0, away, puffs)):
        at = muzzle + (ball - muzzle) * share + [0, sag * 4 * share * (1 - share), 0]
        cotton(stage, at, size * (1 - 0.78 * (share / away) ** 0.7), seed * 100 + number)


def snowfall(stage, middle, radius, count, seed, size=0.22):
    """Felt snowflakes inside a ball of air."""
    random = np.random.default_rng(seed)
    p = PropBuilder("promo_flake")
    p.handmade = 0
    p.ball(0.5, detail=2, color="FFFFFF")
    flake = p.finish()
    for _ in range(count):
        away = random.normal(0, 1, 3)
        away *= radius * random.random() ** (1 / 3) / np.linalg.norm(away)
        if away[1] > -0.3 * radius:
            stage.built(flake, shift(np.add(middle, away)) @ grow(size * random.uniform(0.6, 1.4)))


def racer(stage, at, towards, ball="ball_classic", hat=None, tint=None, scale=2.0, roll=0.3, lean=0.0, up=(0, 1, 0)):
    """A ball with its hat, as a player sees it: `at` is the floor under it, the hat looks where the ball goes.

    `roll` turns the ball forwards (radians), `lean` tips the hat back.
    """
    base = standing(at, up, towards) @ shift((0, 0.5 * scale, 0)) @ grow(scale)
    stage.prop(ball, base @ spin((1, 0, 0), -roll), tint=tint)
    if hat:
        stage.prop(hat, base @ spin((1, 0, 0), lean) @ shift((0, 0.49, 0)), tint=tint)
