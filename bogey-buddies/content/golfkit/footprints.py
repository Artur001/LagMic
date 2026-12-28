"""Tracks on the land: boots, birds, runners and wheels. Flat shapes that lie on the slopes, for snow, moon dust and sand."""

import math

import numpy as np

from .mesh import Mesh
from .parts import BLOCK, Paint, Part
from .shading import shade

_ABOVE = 0.09  # the land is a mesh of its own, a little rougher than height_at() says


def walk(h, points, kind="boots", color="9DB7DE", edge="E3ECFA", size=1.0, plain=4, name="tracks", wobble=0.0):
    """Tracks along the line through `points` [(x, z), ...]; the last one is where somebody arrived.

    kind: "boots", "bird" (three toes), "round" (small round feet of a robot), "runners" (two grooves of a sledge) or
    "wheels" (two rows of cross marks). `color` is the hollow, `edge` its rim, best nearly the colour of the land.
    Every `plain`-th print also gets a part for the plain version, 0 gives none. `wobble` lets the way swing."""
    line = _curve(points)
    steps = np.linalg.norm(np.diff(line, axis=0), axis=1)
    way = np.concatenate([[0], np.cumsum(steps)])
    if kind == "runners":
        _runners(h, line, color, edge, size, plain, name)
        return
    pitch = {"boots": 1.25, "bird": 0.8, "round": 1.1, "wheels": 0.62}[kind] * size
    count = max(2, int(way[-1] / pitch))
    for i in range(count):
        d = way[-1] * (i + 0.5) / count
        x, z = np.interp(d, way, line[:, 0]), np.interp(d, way, line[:, 1])
        x2, z2 = np.interp(d + 0.1, way, line[:, 0]), np.interp(d + 0.1, way, line[:, 1])
        x1, z1 = np.interp(d - 0.1, way, line[:, 0]), np.interp(d - 0.1, way, line[:, 1])
        ahead = np.array([x2 - x1, z2 - z1]) / max(math.hypot(x2 - x1, z2 - z1), 1e-9)
        side = np.array([-ahead[1], ahead[0]])
        swing = wobble * math.sin(d * 0.9)
        for foot in (-1, 1) if kind == "wheels" else ((-1) ** i,):
            apart = {"boots": 0.42, "bird": 0.2, "round": 0.36, "wheels": 0.85}[kind] * size
            at = np.array([x, z]) + side * (foot * apart + swing)
            wide = {"boots": 0.5, "round": 0.62, "bird": 0.16, "wheels": 0.5}[kind] * size
            long = {"boots": 0.92, "round": 0.62, "bird": 0.62, "wheels": 0.2}[kind] * size
            for lean in (-0.6, 0, 0.6) if kind == "bird" else (0.12 * foot if kind == "boots" else 0,):
                turned = ahead * math.cos(lean) + side * math.sin(lean)
                start = at + turned * long * 0.4 if kind == "bird" else at
                if kind == "boots":  # a sole and a heel
                    _hollow(h, at + turned * long * 0.24, turned, wide * 0.86, long * 0.84, color, edge, name)
                    _hollow(h, at - turned * long * 0.5, turned, wide * 0.76, long * 0.42, color, edge, name)
                else:
                    _hollow(h, start, turned, wide, long, color, edge, name)
            if plain and i % plain == 0:
                turn = math.degrees(math.atan2(-ahead[0], -ahead[1]))
                frame = h.land.lying(at[0], at[1], turn, reach=1.0)
                mark = (0.5 * size, 0.12, 0.5 * size) if kind == "bird" else (wide, 0.12, long)
                h.scenery(name, parts=[Part(BLOCK, frame, mark, Paint(color, "SmoothPlastic"))])


def _hollow(h, at, ahead, wide, long, color, edge, name):
    """One print: a dark hollow with a soft rim."""
    side = np.array([-ahead[1], ahead[0]])
    a = np.arange(10) * math.tau / 10
    soft = np.column_stack([np.sign(np.cos(a)) * np.abs(np.cos(a)) ** 0.8 * wide / 2, np.sin(a) * long / 2])
    flat = np.concatenate([soft * 1.28, soft * 0.92])
    xz = at + flat[:, :1] * side + flat[:, 1:] * ahead
    points = np.column_stack([xz[:, 0], h.land.height(xz) + _ABOVE, xz[:, 1]])
    n = len(soft)
    faces = [(n, n + i, n + i + 1) for i in range(1, n - 1)]
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j), (i, n + j, n + i)]
    tones = np.array([_tone(edge)] * n + [_tone(color)] * n)
    _lay(h, name, points, faces, tones)


def _runners(h, line, color, edge, size, plain, name):
    ahead = np.gradient(line, axis=0)
    ahead /= np.maximum(np.linalg.norm(ahead, axis=1, keepdims=True), 1e-9)
    side = np.column_stack([-ahead[:, 1], ahead[:, 0]])
    for foot in (-1, 1):
        rows = [line + side * (foot * 1.3 * size + off) for off in (-0.3, -0.14, 0.14, 0.3)]
        points = [np.column_stack([row[:, 0], h.land.height(row) + _ABOVE, row[:, 1]]) for row in rows]
        n = len(line)
        faces = [
            f
            for r in range(3)
            for i in range(n - 1)
            for f in ((r * n + i, r * n + i + 1, r * n + n + i + 1), (r * n + i, r * n + n + i + 1, r * n + n + i))
        ]
        tones = np.concatenate([np.tile(_tone(c), (n, 1)) for c in (edge, color, color, edge)])
        _lay(h, name, np.concatenate(points), faces, tones)
        if plain:
            for i in range(0, n - plain, plain):
                a, b = rows[0][i] * 0.5 + rows[3][i] * 0.5, rows[0][i + plain] * 0.5 + rows[3][i + plain] * 0.5
                middle, turn = (a + b) / 2, math.degrees(math.atan2(-(b - a)[0], -(b - a)[1]))
                frame = h.land.lying(*middle, turn, reach=1.0)
                long = float(np.linalg.norm(b - a))
                h.scenery(name, parts=[Part(BLOCK, frame, (0.35, 0.12, long), Paint(color, "SmoothPlastic"))])


def _tone(color):
    return np.append(np.asarray(shade(color, 0))[:3], 1.0)


def _lay(h, name, points, faces, tones):
    """Adds the triangles, all of them facing up."""
    faces = np.array(faces)
    a, b, c = (points[faces[:, k]] for k in range(3))
    down = np.cross(b - a, c - a)[:, 1] < 0
    faces[down] = faces[down][:, ::-1]
    normals = np.tile([0.0, 1.0, 0.0], (len(points), 1))
    h.scenery(name, Mesh("painted", points, faces, normals, None, tones))


def _curve(points, step=0.9):
    """A smooth line through all points, a corner every `step` studs."""
    points = np.array(points, float)
    if len(points) == 2:
        fine = points
    else:
        ends = np.concatenate([[2 * points[0] - points[1]], points, [2 * points[-1] - points[-2]]])
        fine = []
        for p0, p1, p2, p3 in zip(ends, ends[1:], ends[2:], ends[3:]):
            t = np.linspace(0, 1, 12, endpoint=False)[:, None]
            fine.append(
                0.5
                * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t**2 + (3 * p1 - p0 - 3 * p2 + p3) * t**3)
            )
        fine = np.concatenate([*fine, points[-1:]])
    way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
    at = np.linspace(0, way[-1], max(2, round(way[-1] / step)))
    return np.column_stack([np.interp(at, way, fine[:, 0]), np.interp(at, way, fine[:, 1])])
