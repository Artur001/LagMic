"""Things for the promo pictures that the game itself does not have: the name in big toy letters, cotton smoke, paper confetti.

The letters are the ones of the logo (content/textures/logo.py), sawn out of thick wood, with a felt front that is sewn on.
They face +Z, towards somebody who looks along the hole.
"""

import math

import numpy as np
from cycles_stage import grow, shift, spin, standing
from golfkit import frames
from golfkit.shapes import PropBuilder, lump
from textures.logo import BALL, BOTTOM, LETTERS, TOP

TALL = 14.0  # units; the letters are drawn this high


def _letter(name, face, thread):
    """One letter, 14 units high, centred on its middle, about 5 thick."""
    p = PropBuilder(f"promo_{name}_{face}".lower())
    p.handmade = 0
    left, low, right, high = LETTERS[name].bounds
    middle = ((left + right) / 2, TALL / 2)
    outline = np.array(middle)

    def moved(shape):
        from shapely.affinity import translate

        return translate(shape, *-outline)

    shape = moved(LETTERS[name])
    p.prism(shape, 3.6, at=(0, 0, -0.9), bevel=0.45, look="timber", tile=9)
    felt = shape.buffer(-0.18, 8)
    p.prism(felt, 2.0, at=(0, 0, 1.0), bevel=0.75, look="fabric", color=face, tile=5)
    seam = shape.buffer(-1.0, 8).simplify(0.03)
    for part in getattr(seam, "geoms", [seam]):
        if part.length > 6:
            points = [(x, y, 1.98) for x, y in part.exterior.coords[:-1]]
            p.stitches(points, pitch=1.7, length=1.05, width=0.42, up=(0, 0, 1), closed=True, color=thread)
    return p.finish()


def title(stage, base, size=6.0, arch=0.12, ball="ball_classic", hat=None, rows=((TOP, 1.12), (BOTTOM, 1.0)), gap=1.12, flat=None):
    """The name of the game around a frame's origin: "BOGEY" above "BUDDIES", letters `size` studs high, on a gentle arch.

    `flat` puts both words on one line with so many units between them.
    """
    base = np.asarray(base, float)
    base = base if base.shape == (4, 4) else frames.to_matrix(base)
    unit, made = size / TALL, {}
    line = [(TOP, 1.0), (BOTTOM, 1.0)] if flat else rows
    widths = [_width(row) * scale for row, scale in line]
    start = -(sum(widths) + (flat or 0)) / 2
    for number, ((row, scale), width) in enumerate(zip(line, widths)):
        x = start if flat else -width / 2
        start += width + (flat or 0)
        lift = 0 if flat else (TALL * gap * 1.06 if number == 0 else 0)
        for name, face, thread, tilt, step in row:
            wide = (BALL if name == "O" else np.ptp(np.reshape(LETTERS[name].bounds, (2, 2)), axis=0)[0]) * scale
            middle = x + wide / 2
            x += wide + 1.0 * scale
            place = (middle, lift + step - arch * middle**2 / 60 + TALL / 2, 0.25 * tilt)
            turn = math.radians(tilt - arch * middle * 1.9)
            at = base @ grow(unit) @ shift(place) @ spin((0, 0, 1), turn) @ spin((0, 1, 0), math.radians(1.2 * tilt)) @ grow(scale)
            if name == "O":
                at = at @ grow(BALL * 1.04)
                stage.prop(ball, at @ spin((1, 0, 0), 0.25) @ spin((0, 0, 1), -0.3), tint="E8465A")
                if hat:
                    stage.prop(hat, at @ shift((0, 0.49, 0)) @ spin((0, 1, 0), math.pi * 0.92))
                continue
            key = (name, face)
            if key not in made:
                made[key] = _letter(name, face, thread)
            stage.built(made[key], at)
            if name == "I":
                stage.prop(ball, at @ shift((-0.1, 4.9, 0.2)) @ grow(5.6) @ spin((1, 0, 0), 1.2), tint="2F9BE0")


def _width(row):
    return sum(BALL if name == "O" else np.ptp(np.reshape(LETTERS[name].bounds, (2, 2)), axis=0)[0] for name, *_ in row) + len(row) - 1


def cotton(stage, at, size, seed, tint=("DDE3F2", "FFFFFF"), count=9, long=(1, 1, 1)):
    """A puff of cotton wool, about `size` studs wide."""
    random = np.random.default_rng(seed)
    p = PropBuilder(f"promo_cotton_{seed}")
    p.handmade = 0
    lumps = [lump((0, 0, 0), 0.34)]
    for _ in range(count):
        away = random.normal(0, 1, 3)
        away *= random.uniform(0.2, 0.36) / np.linalg.norm(away) * np.asarray(long)
        lumps.append(lump(away, float(random.uniform(0.12, 0.24))))
    p.blob(lumps, melt=0.07, bumpy=0.025, triangles=2600, color="FFFFFF", gradient=tint)
    stage.built(p.finish(), np.asarray(shift(at)) @ grow(size))


def confetti(stage, middle, spread, count, seed, colors=("E8465A", "FFCB3D", "2F9BE0", "5DBB4B", "8F63D9", "FF9A2E", "FFF3DC"), size=0.55):
    """Paper stars and discs in the air."""
    random, made = np.random.default_rng(seed), {}
    for number in range(count):
        color, star = colors[random.integers(len(colors))], random.random() < 0.45
        if (color, star) not in made:
            p = PropBuilder(f"promo_paper_{color}_{'star' if star else 'dot'}".lower())
            p.handmade = 0
            turns = np.arange(10) * math.pi / 5 + math.pi / 2
            reach = np.where(np.arange(10) % 2, 0.27, 0.55)
            outline = np.column_stack([np.cos(turns), np.sin(turns)]) * reach[:, None] if star else None
            if star:
                p.prism(outline, 0.1, bevel=0.04, color=color)
            else:
                p.cylinder(0.36, 0.1, axis="z", bevel=0.04, segments=20, color=color)
            made[color, star] = p.finish()
        place = np.asarray(middle) + random.uniform(-1, 1, 3) * spread
        turn = spin(random.normal(0, 1, 3), random.uniform(0, math.tau))
        stage.built(made[color, star], shift(place) @ turn @ grow(size * random.uniform(0.7, 1.3)))


def racer(stage, at, towards, ball="ball_classic", hat=None, tint=None, scale=2.0, roll=0.3, lean=0.0, up=(0, 1, 0)):
    """A ball with its hat, as a player sees it: `at` is the floor under it, the hat looks where the ball goes.

    `roll` turns the ball forwards (radians), `lean` tips the hat back.
    """
    base = standing(at, up, towards) @ shift((0, 0.5 * scale, 0)) @ grow(scale)
    stage.prop(ball, base @ spin((1, 0, 0), -roll), tint=tint)
    if hat:
        stage.prop(hat, base @ spin((1, 0, 0), lean) @ shift((0, 0.49, 0)), tint=tint)
