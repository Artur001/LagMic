"""What the party items put on a lane or around a ball. src/shared/Items.luau says what each of them does.

Things that wrap a ball have their origin in its middle and leave it easy to recognise.
"""

import math

import numpy as np
import shapely
import shapely.affinity
from golfkit import forms
from golfkit.props import prop
from golfkit.shapes import block, limb, lump, orb, rod, rounded

from .balls.globe import Globe, Stamp, either, latitude, longitude, mix, paint, plate, put, ramp, strand, turned, unit

THREAD = "C8446C"


def item(name):
    return prop(name, file="collect")


def sewn_button(p, radius, color, thread="FFF6E0", at=(0, 0, 0), rot=(0, 0, 0), parts=True):
    """A coat button that lies face up, with a cross of thread."""
    with p.group(at=at, rot=rot):
        stand = [rod(radius, radius * 0.35, (0, radius * 0.12, 0), color=color)] if parts else False
        rows = [(1, 0), (1, 0.24), (0.86, 0.32), (0.7, 0.18), (0, 0.18)]
        turned(p, [(r * radius, h * radius) for r, h in rows], 12, color, look="gloss", parts=stand)
        for turn in (45, 135):
            way = np.array([math.cos(math.radians(turn)), 0, math.sin(math.radians(turn))]) * radius
            path = [
                way * 0.42 + (0, radius * 0.1, 0),
                way * 0.3 + (0, radius * 0.3, 0),
                -way * 0.3 + (0, radius * 0.3, 0),
                -way * 0.42 + (0, radius * 0.1, 0),
            ]
            put(p, strand(path, radius * 0.1, 4), color=thread)


def dashes(p, points, count, radius, color):
    """Stitches along a closed line of 3D points."""
    points = np.asarray(points, float)
    ring = np.concatenate([points, points[:1]])
    travelled = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(ring, axis=0), axis=1))])
    for i in range(count):
        marks = (i + np.array([0.12, 0.68])) / count * travelled[-1]
        put(p, strand(np.stack([np.interp(marks, travelled, ring[:, k]) for k in range(3)], axis=1), radius, 4), color=color)


@item("item_box")
def item_box(p):
    with p.group(scale=0.9):
        _present(p)


def _present(p):
    half, teal = 0.76, "23A6A0"
    p.box(
        (half * 2,) * 3,
        bevel=0.17,
        color="F6E3BF",
        gradient=("E8C894", "FBEFD5"),
        parts=[block((half * 2,) * 3, material="SmoothPlastic")],
    )
    # The ribbon runs around both ways and stands a little off the paper.
    for turn in (0, 90):
        size = half + 0.03
        frame = rounded(size * 2, size * 2, 0.2).difference(rounded(size * 2 - 0.12, size * 2 - 0.12, 0.15))
        p.prism(frame, 0.4, rot=(0, turn, 0), bevel=0.02, color=teal, parts=[block((size * 2, size * 2, 0.4))])
        for z in (-0.14, 0.14):  # stitches where they are seen: on the lid
            for x in (-0.56, -0.4, 0.4, 0.56):
                with p.group(rot=(0, turn, 0)):
                    put(p, strand([(x - 0.05, size + 0.006, z), (x + 0.05, size + 0.006, z)], 0.018, 4), color="E9FFFB")
    curve = forms.spline(
        np.array(
            [
                (-0.21, 0.15, 0),
                (-0.15, 0.33, 0),
                (0.03, 0.39, 0),
                (0.2, 0.27, 0),
                (0.15, 0.09, 0),
                (0.0, -0.02, 0),
                (-0.01, -0.15, 0),
            ]
        )
    )
    curve = curve[np.linspace(0, len(curve) - 1, 15).round().astype(int)]
    knots = np.linspace(0, len(curve) - 1, 6).round().astype(int)
    for turn in (0, 90, 180, 270):
        with p.group(rot=(0, turn, 0)), p.group(at=(0, 0, -half - 0.02), rot=(-90, 0, 0)):
            # Everything here lies flat; +Z of the group is up on the side of the box, +X the left of who looks at it.
            turned(
                p,
                [(0.6, 0.0), (0.6, 0.045), (0.575, 0.065), (0.0, 0.065)],
                24,
                "FFCA3A",
                parts=[rod(0.6, 0.09, (0, 0.02, 0), color="FFCA3A")],
            )
            circle = [(math.cos(a) * 0.52, 0.066, math.sin(a) * 0.52) for a in np.linspace(0, 2 * math.pi, 40)[:-1]]
            dashes(p, circle, 12, 0.017, "FFF6E0")
            path = np.column_stack([-curve[:, 0], np.full(len(curve), 0.1), curve[:, 1]])
            put(
                p,
                strand(path, 0.072, 6),
                [
                    rod(0.075, float(np.linalg.norm(b - a)) + 0.06, tuple((a + b) / 2), _along(a, b))
                    for a, b in zip(path[knots[:-1]], path[knots[1:]])
                ],
                color=THREAD,
            )
            sewn_button(p, 0.115, THREAD, at=(0, 0.06, -0.32))
    with p.group(at=(0, half + 0.03, 0), rot=(0, 24, 5)):
        for side, size, high in ((-1, 1.0, 14), (1, 0.86, 26)):
            with p.group(rot=(0, 0, side * high)):
                loop = (
                    np.array(
                        [
                            (0.02, 0.05, 0),
                            (0.2, 0.24, 0),
                            (0.42, 0.3, 0),
                            (0.55, 0.17, 0),
                            (0.42, 0.04, 0),
                            (0.2, 0.03, 0),
                            (0.02, 0.04, 0),
                        ]
                    )
                    * size
                )
                _band(
                    p,
                    forms.spline(loop) * [side, 1, 1],
                    0.17 * size,
                    teal,
                    [orb((0.27 * size, 0.13, 0.17), (side * 0.3 * size, 0.15, 0))],
                )
            tail = np.array([(0.05, 0.05, 0), (0.25, 0.05, -0.25), (0.42, 0.02, -0.42)]) * [side, 1, 1]
            _band(p, forms.spline(tail), 0.1, "1D8C88", False)
        p.ball((0.13, 0.115, 0.15), at=(0, 0.1, 0), color="2FBDB5", detail=2)


def _along(a, b):
    """Angles that turn an upright rod so that it runs from a to b in the X/Z plane."""
    way = np.subtract(b, a)
    return (90, math.degrees(math.atan2(way[0], way[2])), 0)


def _band(p, path, wide, color, parts):
    """A ribbon that stands on its edge along a path in the X/Y plane."""
    path = np.asarray(path, float)
    way = np.gradient(path, axis=0)
    out = unit(np.column_stack([-way[:, 1], way[:, 0], np.zeros(len(way))]) + 1e-9) * 0.022
    share = np.linspace(0, 1, len(path))
    broad = (
        wide * (0.45 + 0.55 * np.sin(share * math.pi) ** 0.7)
        if np.linalg.norm(path[0] - path[-1]) < 0.2
        else np.full(len(path), wide)
    )
    edges = [
        path + out + np.outer(broad, (0, 0, 1)),
        path + out - np.outer(broad, (0, 0, 1)),
        path - out - np.outer(broad, (0, 0, 1)),
        path - out + np.outer(broad, (0, 0, 1)),
    ]
    points, normals, faces = [], [], []
    for k in range(4):
        a, b = edges[k], edges[(k + 1) % 4]
        side = unit((a + b) / 2 - path)
        start = len(points) * len(path)
        points += [a, b]
        normals += [side, side]
        n = len(path)
        for i in range(n - 1):
            faces += [[start + i, start + i + 1, start + n + i], [start + n + i, start + i + 1, start + n + i + 1]]
    put(p, forms._build(np.concatenate(points), faces, np.concatenate(normals)), parts, color=color)


@item("item_spring")
def item_spring(p):
    p.handmade = 0
    for low in (0.0, 0.86):
        rows = [(0.42, low), (0.48, low + 0.03), (0.48, low + 0.11), (0.42, low + 0.14), (0, low + 0.14)]
        if low == 0:
            rows = rows[1:]
        turned(
            p,
            rows,
            24,
            lambda i, j, h, n=len(rows): "E58A1F" if i < n - 2 else "FFCA3A",
            look="gloss",
            parts=[rod(0.48, 0.14, (0, low + 0.07, 0), color="FFCA3A")],
        )
    turned(p, [(0.0, 0.86), (0.42, 0.86)], 24, "E58A1F", look="gloss")
    turns = np.linspace(0, 2 * math.pi * 3.5, 57)
    reach = 0.33 - 0.03 * np.cos(turns / turns[-1] * 2 * math.pi)
    coil = np.column_stack([np.cos(turns) * reach, 0.17 + 0.66 * turns / turns[-1], np.sin(turns) * reach])
    rings = [rod(0.37, 0.07, (0, 0.25 + 0.165 * k, 0), (7, 0, 5)) for k in range(4)]
    put(p, strand(coil, 0.062, 8), rings, look="metallic", color="D5DDEA")
    turned(p, [(0.09, 0.99), (0.09, 1.015), (0.0, 1.02)], 10, "E58A1F", look="gloss")


@item("ice_shell")
def ice_shell(p):
    p.handmade = 0
    size, cut = 0.6, 0.17
    corners = []
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                for axis in range(3):
                    corner = np.array([x, y, z], float) * size
                    corner[axis] -= (x, y, z)[axis] * cut * p.random.uniform(0.7, 1.35)
                    corners.append(corner * p.random.uniform(0.98, 1.02))
    p.facets(
        [tuple(c) for c in corners],
        look="glass",
        color="8AD4F7",
        parts=[block((1.2, 1.2, 1.2), rot=(2, 5, -3), material="Glass")],
    )
    snow = [
        lump((x, 0.61 + 0.02 * math.sin(k), z), (r, 0.07, r))
        for k, (x, z, r) in enumerate(
            ((-0.12, 0.08, 0.36), (0.22, -0.12, 0.3), (0.3, 0.28, 0.24), (-0.32, -0.26, 0.24), (-0.33, 0.33, 0.2))
        )
    ]
    snow += [
        lump((-0.3, 0.52, -0.52), (0.1, 0.13, 0.07)),
        lump((0.12, 0.54, -0.54), (0.09, 0.1, 0.06)),
        lump((0.56, 0.53, 0.1), (0.06, 0.12, 0.1)),
        lump((-0.1, 0.53, 0.55), (0.12, 0.13, 0.06)),
        lump((-0.56, 0.54, 0.05), (0.06, 0.1, 0.11)),
    ]
    p.blob(snow, melt=0.09, triangles=420, color="FFFFFF", parts=[orb((0.52, 0.085, 0.5), (0, 0.6, 0))])
    for x, z, long in ((-0.3, -0.42, 0.2), (0.1, -0.46, 0.13), (0.38, 0.2, 0.17)):
        with p.group(at=(x, -0.56, z)):
            turned(p, [(0.0, -long), (0.035, -long * 0.55), (0.075, 0.0), (0.0, 0.03)], 7, "D3F2FF", look="gloss", crease=20)
    for x, y, z, r in ((0.43, 0.36, -0.44, 0.055), (0.34, 0.44, -0.42, 0.032)):
        p.ball(r, at=(x, y, z), color="FFFFFF", look="gloss", detail=2, parts=False)
    # Bright edges make the block readable around any ball.
    for a, b in (
        ((-0.55, 0.42, -0.6), (-0.55, -0.4, -0.6)),
        ((0.6, -0.4, 0.52), (0.6, 0.35, 0.54)),
        ((-0.6, -0.42, 0.55), (-0.6, 0.38, 0.55)),
    ):
        put(p, strand([a, b], 0.022, 5), color="FFFFFF", look="gloss")


@item("bubble_shell")
def bubble_shell(p):
    p.handmade = 0
    radius = 0.65

    window = Stamp((0.5, 0.62, -0.75))
    pane = window.inside(
        shapely.LineString([(0.27 * math.cos(a), 0.3 * math.sin(a) - 0.05) for a in np.linspace(0.5, 2.5, 9)]).buffer(
            0.085, quad_segs=4
        )
    )
    glint = Stamp((-0.6, -0.5, -0.75)).inside(shapely.LineString([(-0.08, 0.05), (0.05, -0.05)]).buffer(0.05, quad_segs=3))
    back = Stamp((-0.4, 0.6, 0.8)).inside(
        shapely.LineString([(0.27 * math.cos(a), 0.3 * math.sin(a) - 0.05) for a in np.linspace(0.5, 2.5, 9)]).buffer(
            0.07, quad_segs=4
        )
    )
    light = either(pane, glint, back)
    globe = Globe(0.17).line(light)

    def rainbow(d):
        share = (np.sin(longitude(d) * 2 + 3 * np.sin(latitude(d) * 1.6)) + 1) / 2
        tones = mix(paint(len(d), "4FD2FF"), paint(len(d), "FF6FD0"), ramp(share, 0, 0.5))
        return mix(tones, paint(len(d), "FFE650"), ramp(share, 0.6, 1))

    put(p, globe.mesh(None, rainbow, lambda d: -light(d), base=radius), look="glass")
    put(p, globe.mesh(None, "FFFFFF", light, base=radius + 0.004), look="gloss")
    put(p, None, [orb(radius, color="BFF1FF")], look="glass")
    put(p, None, [orb((0.13, 0.05, 0.025), (0.26, 0.4, -0.42), (38, -30, 20), color="FFFFFF")], look="gloss")


@item("goo_puddle")
def goo_puddle(p):
    p.handmade = 0
    pink = "FF6FC0"
    lobes = [(0.0, 0.0, 0.92), (0.82, 0.35, 0.62), (-0.55, 0.85, 0.6), (-0.9, -0.25, 0.55), (0.2, -0.95, 0.56), (0.35, 1.0, 0.45)]

    def outline(i, t):
        return 1 + (0.11 * math.sin(5 * t + 0.4) + 0.13 * math.sin(3 * t + 1.1) + 0.07 * math.sin(2 * t)) * min(i, 4) ** 0.5 / 2

    # Rows run from the rim to the middle: `outline` gets the number of rows left.
    rows = [(1.2, 0.0), (1.27, 0.04), (1.24, 0.09), (1.13, 0.13), (0.85, 0.145), (0.45, 0.155), (0.0, 0.17)]
    tones = ["F884C8", "FFC2E6", "FFB0E0", "FF8FD0", "F25FB4", "DE3A98", "D42E8E"]
    turned(p, rows, 44, lambda i, j: tones[i], radius=lambda i, t: outline(6 - i, t), crease=80, smooth=True, look="gloss")
    turned(
        p,
        [(0.15, 0.0), (0.17, 0.05), (0.1, 0.1), (0.0, 0.115)],
        12,
        lambda i, j: tones[i],
        at=(1.36, 0, -0.66),
        crease=80,
        smooth=True,
        look="gloss",
    )
    stands = [orb((r, 0.1 + 0.004 * i, r), (x, 0.0, z), color="F557AC" if i == 0 else pink) for i, (x, z, r) in enumerate(lobes)]
    put(p, None, [*stands, orb((0.17, 0.11, 0.17), (1.36, 0, -0.66), color=pink)], look="gloss")
    for x, z, r in ((-0.3, 0.25, 0.2), (0.42, -0.25, 0.13)):
        p.ball((r, r * 0.8, r), at=(x, 0.15, z), color="FF9BD8", look="gloss", detail=3)
        p.ball(
            (r * 0.28, r * 0.12, r * 0.2),
            at=(x - r * 0.3, 0.15 + r * 0.7, z - r * 0.35),
            rot=(-25, 0, 20),
            color="FFFFFF",
            look="gloss",
            detail=1,
        )
    for x, z, turn, long in ((0.95, 0.5, 40, 0.16), (-1.0, -0.38, 120, 0.13), (-0.62, 1.05, -10, 0.12)):
        p.ball((long, 0.012, 0.045), at=(x, 0.142, z), rot=(0, turn, 0), color="FFE3F4", look="gloss", detail=2, parts=False)


def surprised(p, depth, stands=True):
    """Two button eyes, one crooked, and a round mouth. The face looks to the front; `depth(x, y)` is how far out it lies there."""
    for x, y, size, turn in ((-0.14, 0.09, 0.085, 0), (0.145, 0.105, 0.1, 25)):
        with p.group(at=(x, y, -depth(x, y)), rot=(-90, 0, 0)), p.group(rot=(0, turn, 0)):
            sewn_button(p, size, "2A2430", parts=stands)
    with p.group(at=(0.01, -0.13, -depth(0.01, -0.13)), rot=(-90, 0, 0)):
        turned(
            p,
            [(0.062, -0.02), (0.056, 0.022), (0.036, 0.026), (0.03, 0.01), (0.0, 0.01)],
            12,
            lambda i, j, h: "E8465A" if i < 2 else "7A1F33",
            radius=lambda i, t: 1 + 0.18 * math.sin(t) ** 2,
            parts=[orb((0.055, 0.02, 0.07), color="7A1F33")] if stands else False,
        )


@item("shape_cube")
def shape_cube(p):
    p.handmade = 0
    p.box((0.95, 0.95, 0.95), bevel=0.15, color="E0B07A", parts=[block((0.95, 0.95, 0.95), material="Wood")])
    square = np.array(rounded(0.62, 0.62, 0.14).exterior.coords)[:-1]
    ring = np.array(rounded(0.51, 0.51, 0.1).exterior.coords)[:-1]
    for rot in ((-90, 0, 0), (-90, 90, 0), (-90, 180, 0), (-90, 270, 0), (0, 0, 0), (180, 0, 0)):
        with p.group(rot=(0, rot[1], 0)), p.group(rot=(rot[0], 0, 0)), p.group(at=(0, 0.47, 0)):
            plate(p, square, 0.04, color="A6E34B", parts=[block((0.64, 0.05, 0.64))])
            dashes(p, [(x, 0.042, z) for x, z in ring], 10, 0.015, "FFF6E0")
    for turn in (0, 180):  # two sides have a face, so one of them is often seen
        with p.group(rot=(0, turn, 0)):
            surprised(p, lambda x, y: 0.505, turn == 0)


@item("shape_egg")
def shape_egg(p):
    p.handmade = 0

    def egg(d):
        """Radius of the egg in every direction: 0.95 wide, 1.25 long, its tip up."""
        y = d[:, 1]
        wide, long = 0.475, 0.625
        base = 1 / np.sqrt((1 - y * y) / wide**2 + y * y / long**2)
        return base * (1 - 0.05 * np.clip(y, 0, 1) * np.sqrt(1 - y * y) * 2 + 0.04 * np.clip(-y, 0, 1) * np.sqrt(1 - y * y) * 2)

    wave = lambda d: np.abs(latitude(d) + 0.12 - 0.13 * np.sin(5 * longitude(d))) - 0.22  # noqa: E731
    dots = [
        unit((math.cos(a) * math.cos(h), math.sin(h), math.sin(a) * math.cos(h)))
        for i in range(10)
        for a, h in ((i * math.pi / 5 + math.pi / 10, -0.12 + 0.13 * math.sin(5 * (i * math.pi / 5 + math.pi / 10))),)
    ]
    spot = lambda d: np.arccos(np.clip(d @ np.array(dots).T, -1, 1)).min(axis=1) - 0.085  # noqa: E731
    rows = ((0.62, 6, 0.3), (-0.86, 6, 0.8), (-1.25, 3, 0.0))
    teal = unit(
        [
            (math.cos(high) * math.cos(a), math.sin(high), math.cos(high) * math.sin(a))
            for high, count, start in rows
            for a in start + np.arange(count) * 2 * math.pi / count
        ]
    )
    speck = lambda d: np.arccos(np.clip(d @ teal.T, -1, 1)).min(axis=1) - 0.095  # noqa: E731
    front = Stamp((0.1, 0.95, -0.55), (0, 1, 0.4))
    crack = front.line([(-0.3, 0.02), (-0.16, 0.1), (-0.06, -0.02), (0.06, 0.09), (0.16, -0.03), (0.3, 0.05)], 0.035, False)
    globe = Globe(0.2).line(wave, step=0.18).line(spot).line(speck).line(crack)

    def color(d):
        tones = mix(paint(len(d), "F2DDB8"), paint(len(d), "FFF8E8"), ramp(d[:, 1], -1, 0.6))
        tones[speck(d) < 0] = np.array([0x3F, 0xB6, 0xA8]) / 255
        tones[wave(d) < 0] = np.array([0xFF, 0x6B, 0x5A]) / 255
        tones[spot(d) < 0] = np.array([0xFF, 0xF3, 0xDC]) / 255
        tones[crack(d) < 0] = np.array([0x7A, 0x5A, 0x46]) / 255
        return tones

    put(p, globe.mesh(lambda d: egg(d) - 0.5, color), look="gloss")
    put(
        p,
        None,
        [
            orb((0.475, 0.625, 0.475), color="F8EBD2"),
            rod(0.482, 0.2, (0, -0.06, 0), color="FF6B5A"),
            *(
                orb(
                    (0.05, 0.05, 0.02), (math.sin(a) * 0.475, -0.06, math.cos(a) * 0.475), (0, math.degrees(a), 0), color="FFF3DC"
                )
                for a in np.arange(6) * math.pi / 3
            ),
        ],
        look="gloss",
        material="SmoothPlastic",
    )


@item("shape_star")
def shape_star(p):
    p.handmade = 0
    tips = [np.array([math.sin(k * 2 * math.pi / 5), math.cos(k * 2 * math.pi / 5), 0]) for k in range(5)]
    shapes = [lump((0, 0, 0), (0.33, 0.33, 0.27))]
    shapes += [limb(tuple(t * 0.12), tuple(t * 0.47), 0.22, 0.115) for t in tips]
    parts = [orb((0.36, 0.36, 0.27))] + [orb((0.15, 0.3, 0.17), tuple(t * 0.3), (0, 0, -72 * k)) for k, t in enumerate(tips)]
    p.blob(shapes, melt=0.12, triangles=640, color="FFD32E", parts=parts)
    cushion = p._items[-1].mesh.vertices
    front = cushion[cushion[:, 2] < 0]

    def depth(x, y):
        near = np.linalg.norm(front[:, :2] - (x, y), axis=1).argsort()[:4]
        return -front[near, 2].mean() - 0.018

    seam = []
    for a in np.linspace(0, 2 * math.pi, 101)[:-1]:  # the outline of the cushion, a hair outside
        way = np.array([math.sin(a), math.cos(a), 0])
        near = cushion[np.abs(cushion @ np.cross(way, [0, 0, 1])) < 0.045]
        seam.append(way * ((near @ way).max() + 0.004))
    dashes(p, seam, 34, 0.018, "FFF6E0")
    for turn in (0, 180):
        with p.group(rot=(0, turn, 0)):
            surprised(p, depth, turn == 0)
            for x in (-0.27, 0.27):
                p.ball((0.06, 0.045, 0.02), at=(x, -0.05, -depth(x, -0.05)), color="FF8F7A", detail=2, parts=False)
