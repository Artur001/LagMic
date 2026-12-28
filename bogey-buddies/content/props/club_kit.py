"""The clubhouse: measures that the scenery and the ground under the avatars share, and the pieces everything is built from.

The big things (terrace, workshop, loft, podium, lamps) are drawn in the coordinates of the clubhouse itself: the terrace
is round, its middle is the origin and its floor is y = 0; the podium looks towards +Z, where the people are.
"""

import math

import numpy as np
import shapely

from golfkit import frames
from golfkit.shading import BERRY, BRASS, INK, TEAL
from golfkit.shapes import rod

LAMP, HONEY, WALNUT, PINE = "FFC66B", "D7A163", "7A4C33", "E9C28C"
PLUM, SKYBLUE, GOLD, APRICOT = "6A3F6E", "7FB9CC", "F0B43C", "F08F5A"
PENCILS = (TEAL, BERRY, GOLD, SKYBLUE)

RADIUS = 30.0  # of the terrace
RAIL = 28.8  # distance of the railing from the middle
RAIL_FROM, RAIL_TO, RAILS = 26.0, 290.0, 22  # bearings: 0 is straight back, 90 to the right as the camera sees it
WALL = -22.0  # z of the front of the workshop

STEP = 1.1
PODIUM_Z, PODIUM_DEEP = -11.0, 5.2
# Middle x, width, height of the podium's blocks, in the order first, second, third; then the small steps beside them.
PODIUM = ((0.0, 5.2, 4 * STEP), (-5.2, 5.2, 3 * STEP), (5.2, 5.2, 2 * STEP))
PODIUM_STEPS = ((-8.7, 1.8, 2 * STEP), (-10.5, 1.8, STEP), (8.8, 2.0, STEP))

LOFT = (-26.5, -13.5, -25.0, -19.0)  # x from, to, z from, to
LOFT_HIGH = 8.0
STAIRS = (-26.3, -22.1, 8, 1.35)  # x from, to, number of steps, depth of one
SLIDE = (-21.6, -17.4, -19.0, -5.2)  # x from, to, z from, to

BOARD = (15.5, 6.9, -18.0, 0, 159, 0)
LAMP_POSTS = (55, 104, 152, 208, 256)
POST_HIGH = 13.0


def bearing(degrees, radius=RAIL):
    """x and z of a place on a circle around the terrace."""
    a = math.radians(degrees)
    return radius * math.sin(a), -radius * math.cos(a)


def along(start, end):
    """(at, rot, length) of a group whose front (-Z) points from start to end."""
    start, end = np.asarray(start, float), np.asarray(end, float)
    up = (0, 1, 0) if abs(end[1] - start[1]) < 0.95 * np.linalg.norm(end - start) else (0, 0, 1)
    frame = frames.look_along(start, end - start, up)
    return frame[:3], frame[3:], float(np.linalg.norm(end - start))


def pencil(p, start, end, radius, color, eraser=True, plain=False, **style):
    """A giant coloured pencil from its blunt end to its tip; `plain` saves triangles and parts for a row of them."""
    at, rot, length = along(start, end)
    tip = radius * 3.4
    blunt = radius * 2.2 if eraser else 0
    body = length - tip - blunt
    sides = 8 if plain else 10
    with p.group(at=at, rot=rot, **style):
        if plain:
            p.cylinder(
                radius * 1.04,
                body,
                at=(0, 0, -blunt - body / 2),
                axis="z",
                segments=6,
                bevel=0,
                color=color,
                vary=0.02,
                parts=False,
            )
            with p.parts_only():
                p.cylinder(
                    radius * 1.04, body + blunt * 0.96, at=(0, 0, -(blunt + body) / 2), axis="z", color=color, vary=0.02
                )
        else:
            corners = [
                (radius * 1.06 * math.cos(math.radians(a)), radius * 1.06 * math.sin(math.radians(a)))
                for a in range(30, 390, 60)
            ]
            p.prism(
                corners,
                body,
                at=(0, 0, -blunt - body / 2),
                bevel=0.08,
                color=color,
                vary=0.02,
                parts=[rod(radius, body, rot=(90, 0, 0))],
            )
        with p.group(at=(0, 0, -blunt - body), rot=(-90, 0, 0)):
            wood = (
                [rod(radius * 0.66, tip * 0.7, (0, tip * 0.35, 0))]
                if plain
                else [
                    rod(radius * 0.8, tip * 0.36, (0, tip * 0.18, 0)),
                    rod(radius * 0.5, tip * 0.36, (0, tip * 0.5, 0)),
                ]
            )
            p.lathe(
                [(radius * 1.02, -0.02), (radius * 0.36, tip * 0.68)],
                bevel=0,
                segments=sides,
                color=PINE,
                material="Wood",
                parts=wood,
            )
            p.lathe(
                [(radius * 0.37, tip * 0.66), (0.05, tip)],
                bevel=0,
                segments=sides,
                color=color,
                parts=False if plain else [rod(radius * 0.24, tip * 0.32, (0, tip * 0.82, 0))],
            )
        if eraser:
            with p.group(rot=(-90, 0, 0)):
                p.lathe(
                    [(0, 0), (radius * 0.82, radius * 0.1), (radius * 0.96, radius * 1.1)],
                    bevel=0,
                    segments=sides,
                    color="F39AA4",
                    parts=False if plain else [rod(radius * 0.94, radius * 1.1, (0, radius * 0.55, 0))],
                )
                p.lathe(
                    [(radius * 1.14, radius * 1.1), (radius * 1.14, radius * 2.25)],
                    bevel=0,
                    segments=sides,
                    look="metallic",
                    color=BRASS,
                    material="Metal",
                    parts=False if plain else [rod(radius * 1.12, radius * 1.15, (0, radius * 1.68, 0))],
                )


def bar(p, start, end, radius, **style):
    """A plain round bar from one place to another."""
    at, rot, length = along(start, end)
    with p.group(at=at, rot=rot):
        p.cylinder(radius, length, at=(0, 0, -length / 2), axis="z", segments=8, bevel=0, **style)


def ring(outer, inner, segments=48):
    """A flat ring as an outline."""
    return (
        shapely.Point(0, 0)
        .buffer(outer, quad_segs=segments // 4)
        .difference(shapely.Point(0, 0).buffer(inner, quad_segs=segments // 4))
    )


def hang(start, end, sag, count):
    """Points of a string that hangs between two hooks."""
    t = np.linspace(0, 1, count + 1)[:, None]
    line = np.asarray(start, float) * (1 - t) + np.asarray(end, float) * t
    line[:, 1] -= sag * 4 * (t * (1 - t))[:, 0]
    return line


def spool(p, radius, height, thread, at=(0, 0, 0), rot=(0, 0, 0), sides=16, fine=True, **style):
    """A wooden reel with coloured thread, standing on `at`."""
    lip, slim = height * 0.17, radius * 0.8
    with p.group(at=at, rot=rot, **style):
        for y in (0, height - lip):
            p.cylinder(
                radius, lip, foot=(0, y, 0), bevel=0.07 if fine else 0, segments=sides, color=HONEY, material="Wood"
            )
        rows = max(3, round((height - 2 * lip) / 0.5)) if fine else 1
        step = (height - 2 * lip) / rows
        profile = [(slim * (0.92 if i % 2 == 0 else 1.03), lip + step * i / 2) for i in range(2 * rows + 1)]
        p.lathe(
            profile,
            bevel=0,
            segments=sides,
            color=thread,
            material="Fabric",
            parts=[rod(slim, height - 2 * lip, (0, height / 2, 0))],
        )


def wind_key(p, size, at=(0, 0, 0), rot=(0, 0, 0), color="E9B23C", segments=12, **style):
    """The key of a wind-up toy: a stem and two round wings, along +Z of the group. Lighter than the one of the kit."""
    wing, thick = size * 0.21, size * 0.075
    with p.group(at=at, rot=rot, **style):
        p.cylinder(
            size * 0.07,
            size * 0.56,
            at=(0, 0, size * 0.26),
            axis="z",
            segments=8,
            bevel=0,
            look="metallic",
            color=color,
            material="SmoothPlastic",
        )
        for side in (-1, 1):
            p.torus(
                wing,
                thick,
                at=(side * wing * 1.12, 0, size * 0.62),
                axis="y",
                segments=segments,
                look="metallic",
                color=color,
                material="SmoothPlastic",
                parts=[rod(wing * 1.1, thick * 1.8)],
            )


def cone(p, radius, height, at=None, foot=None, rot=(0, 0, 0), segments=10, parts=None, **style):
    """A pointed hat or roof with few triangles, standing on `foot` or around `at`; the parts are two round steps."""
    with p.group(at=foot if at is None else at, rot=rot):
        low = 0 if at is None else -height / 2
        if parts is None:
            parts = [
                rod(radius * (0.86 - 0.28 * i), height / 3, (0, low + height * (i + 0.5) / 3, 0)) for i in range(3)
            ]
        elif parts:
            for stand in parts:
                stand.matrix[1, 3] += low + height / 2
        p.lathe(
            [(radius * 0.9, low), (radius, low + height * 0.06), (0, low + height)],
            bevel=0,
            segments=segments,
            parts=parts,
            **style,
        )


def eyes(p, at, size, apart, color=INK):
    """Two button eyes that look towards -Z."""
    for side in (-1, 1):
        p.ball((size, size * 1.15, size * 0.5), at=(at[0] + side * apart, at[1], at[2]), detail=2, color=color)


__all__ = [name for name in dir() if not name.startswith("_")]
