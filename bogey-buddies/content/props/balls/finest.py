"""The finest balls: rewards for the best players and what the biggest savings buy. They have to look it at once."""

import math

import numpy as np
import shapely
import shapely.affinity
from golfkit import forms, shading
from golfkit.shading import CREAM
from golfkit.shapes import block, heart, orb, rod

from .globe import (
    Globe,
    R,
    Stamp,
    around_axis,
    away,
    dome,
    either,
    hoop,
    latitude,
    longitude,
    mix,
    on,
    paint,
    plain,
    plate,
    put,
    ramp,
    spots,
    turned,
    unit,
    welded,
)
from .simple import DOWN, UP, _oval, ball
from .special import AHEAD, _rgb


class Flat:
    """Collects flat triangles with sharp edges: tiles, crystals, scales."""

    def __init__(self):
        self.corners, self.tones = [], []

    def fan(self, points, color, middle=None):
        """A flat piece from its outline. `color` is one colour or one for every point; the outside looks away from
        `middle`, by default the middle of the ball."""
        points = np.asarray(points, float)
        tones = (
            np.array([shading.rgb(c) for c in color])
            if isinstance(color, (list, tuple))
            else np.tile(shading.rgb(color), (len(points), 1))
        )
        for i in range(1, len(points) - 1):
            pick = [0, i, i + 1]
            corners = points[pick]
            normal = np.cross(corners[1] - corners[0], corners[2] - corners[0])
            if normal @ (corners.mean(axis=0) - (0 if middle is None else middle)) < 0:
                pick = pick[::-1]
            self.corners.append(points[pick])
            self.tones.append(tones[pick])
        return self

    def mesh(self):
        corners = np.array(self.corners)
        normals = unit(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]))
        return welded(corners.reshape(-1, 3), np.repeat(normals, 3, axis=0), np.concatenate(self.tones))


@ball("disco")
def disco(p):
    tiles, high = Flat(), 0.26
    put(p, Globe(0.3).mesh(None, "4B4F66", base=0.47), look="metallic")
    accents = ["FF7AD9", "4FE0F5", "FFCB45"]
    for row, lat in enumerate(np.arange(-5, 6) * high):
        count = max(1, round(2 * math.pi * math.cos(lat) / high))
        for i in range(count):
            lon = 2 * math.pi * (i + 0.5 * (row % 2)) / count
            wide = 2 * math.pi / count * 0.45
            tone = shading.shade(["E4ECF8", "B4C2DA", "FFFFFF", "8C9BB8"][p.random.integers(4)], p.random.normal(0, 0.015))
            if p.random.random() < 0.2:
                tone = shading.rgb(accents[p.random.integers(3)])
            tilt = p.random.normal(0, 0.008, 4)

            def corner(x, y, r, lat=lat, lon=lon, wide=wide):
                a, b = lat + y * high * 0.45, lon + x * wide
                return np.array([math.cos(a) * math.cos(b), math.sin(a), math.cos(a) * math.sin(b)]) * r

            ways = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            top = [corner(x * 0.86, y * 0.86, 0.503 + t) for (x, y), t in zip(ways, tilt)]
            low = [corner(x, y, 0.474) for x, y in ways]
            tiles.fan(top, tone)
            for a in range(4):
                b = (a + 1) % 4
                tiles.fan([low[a], low[b], top[b], top[a]], shading.shade(tone, -0.16), np.mean(low, axis=0) * 0.9)
    put(p, tiles.mesh(), look="metallic")
    for pole in (UP, DOWN):
        with on(p, pole, lift=-0.012, look="metallic", color="FFCB45", parts=False):
            p.torus(0.062, 0.02, segments=12)
    plain(
        p,
        orb(R, color="C9D4E8", material="DiamondPlate"),
        *(
            dome(at, 0.085, accents[i % 3], 0.012, "Neon")
            for i, at in enumerate(
                unit(
                    [
                        (1, 0.4, -0.6),
                        (-0.7, 0.6, -0.8),
                        (0.1, -0.5, -1),
                        (0.6, -0.7, 0.8),
                        (-0.9, -0.3, 0.5),
                        (0.1, 0.9, 0.7),
                        (0, 0.3, 1),
                    ]
                )
            )
        ),
        look="metallic",
    )


@ball("planet")
def planet(p):
    def drift(d):
        lon = longitude(d)
        return latitude(d) + (0.07 * np.sin(3 * lon) + 0.04 * np.sin(5 * lon + 1)) * np.cos(latitude(d))

    levels = [-1.12, -0.86, -0.55, -0.3, 0.27, 0.42, 0.78, 1.0]
    tones_ = _rgb("7C5BD6", "B48BE8", "F2B36B", "FFE9C4", "F2A45C", "FFE9C4", "9A6FE0", "F2B36B", "7C5BD6")
    storm = Stamp((0.45, -0.42, -1), (0.1, 1, 0))
    eye = storm.inside(_oval(0.36, 0.24))
    turns = np.linspace(0, 3.4 * math.pi, 26)
    whirl = storm.line(
        np.column_stack([np.cos(turns) * (0.31 - 0.026 * turns), np.sin(turns) * (0.2 - 0.0165 * turns)]), 0.04, False
    )
    globe = Globe(0.2).line(drift, *levels, step=0.22).line(eye, 0, 0.05).line(whirl, step=0.2)

    def height(d):
        return 0.012 * np.maximum(1 - np.abs(eye(d) - 0.0) / 0.06, 0) - 0.012 * ramp(-eye(d), 0.0, 0.2)

    def color(d):
        tones = tones_[np.searchsorted(levels, drift(d))]
        tones[eye(d) < 0.05] = shading.rgb("FFF3DC")
        tones[eye(d) < 0] = shading.rgb("E8604C")
        tones[whirl(d) < 0] = shading.rgb("FFD9A0")
        return tones

    put(p, globe.mesh(height, color), look="gloss")
    with p.group(look="metallic", color="FFC83D", parts=False):
        p.lathe(
            [(0.48, -0.06), (0.525, -0.06), (0.545, -0.045), (0.545, 0.045), (0.525, 0.06), (0.48, 0.06)], bevel=0, segments=40
        )
    stars = Flat()
    for i in range(12):
        angle = 2 * math.pi * (i + 0.5) / 12
        side, front = np.array([math.cos(angle), 0, math.sin(angle)]), np.array([-math.sin(angle), 0, math.cos(angle)])
        ring = []
        for k in range(10):
            turn, reach = math.pi / 2 + k * math.pi / 5, 0.036 if k % 2 == 0 else 0.016
            ring.append(side * 0.549 + front * math.cos(turn) * reach + UP * math.sin(turn) * reach)
        for k in range(10):
            stars.fan([side * 0.549, ring[k], ring[(k + 1) % 10]], "6B3FB5")
    put(p, stars.mesh())
    p.ball(0.062, at=(0, 0.0, 0.515), color="E9E4F5", detail=2, parts=False, look="gloss")
    plain(
        p,
        orb(R, color="F2B36B"),
        dome(UP, 0.4, "FFE9C4", 0.004),
        dome(UP, 0.31, "9A6FE0", 0.012),
        dome(DOWN, 0.4, "FFE9C4", 0.004),
        dome(DOWN, 0.31, "7C5BD6", 0.012),
        dome((0.45, -0.42, -1), 0.11, "E8604C", 0.014, wide=1.4),
        look="gloss",
    )
    plain(p, hoop(UP, 0.05, "FFC83D", 0.04, material="Metal"), look="metallic")


@ball("geode")
def geode(p):
    rough = forms.Noise(p.random, 0.28)
    at = [
        Stamp((0.1, 0.35, -1)),
        Stamp((0.95, -0.1, 0.6)),
        Stamp((-0.85, -0.15, 0.55)),
        Stamp((0.0, -1, -0.1), (0, 0, -1), 0.6),
        Stamp((0.0, 1, 0.5), (0, 0, -1), 0.6),
    ]
    shapes = []
    for one in at:
        turns = np.arange(8) * math.pi / 4 + p.random.normal(0, 0.12, 8)
        reach = p.random.uniform(0.55, 0.8, 8)
        shapes.append(one.inside(np.column_stack([np.cos(turns) * reach, np.sin(turns) * reach * 0.95])))
    window = either(*shapes)
    globe = Globe(0.21).line(window, 0, -0.06, -0.115, step=0.15)

    def height(d):
        stone = rough(d * R)[:, 0] * 0.011
        return np.where(window(d) > 0, stone, -0.012 * ramp(-window(d), 0, 0.02) - 0.13 * ramp(-window(d), 0.1, 0.24))

    def color(d):
        tones = mix(paint(len(d), "6E6878"), paint(len(d), "A59EAC"), ramp(rough(d * R)[:, 1], -0.8, 0.8))
        tones[window(d) < 0] = shading.rgb("FFF7E6")
        tones[window(d) < -0.06] = shading.rgb("FFC04A")
        tones[window(d) < -0.115] = shading.rgb("7B3FE0")
        return tones

    put(p, globe.mesh(height, color, crease=30))
    gems = Flat()
    for number, (one, shape) in enumerate(zip(at, shapes)):
        places = one.out(
            [
                (0, 0),
                *[
                    (math.cos(a) * r, math.sin(a) * r)
                    for a, r in zip(np.arange(8) * 2.4, (0.24, 0.27, 0.3, 0.33, 0.36, 0.4, 0.44, 0.48))
                ],
            ]
        )
        for i, place in enumerate(places):
            if shape(place[None])[0] > -0.13:
                continue
            wide = p.random.uniform(0.055, 0.075)
            lean = unit(place + p.random.normal(0, 0.16, 3))
            side = unit(np.cross(lean, [0.3, 1, 0.2]))
            front = np.cross(lean, side)
            top = 0.515 if i == 0 else p.random.uniform(0.45, 0.5)
            spin = p.random.uniform(0, 2)
            around = [side * math.cos(spin + k * math.pi / 3) + front * math.sin(spin + k * math.pi / 3) for k in range(6)]
            foot = [place * 0.33 + w * wide * 0.8 for w in around]
            neck = [place * 0.33 + lean * (top - 0.33 - wide * 1.1) + w * wide for w in around]
            tip = place * 0.33 + lean * (top - 0.33)
            body, bright = ("9A5BF0", "E6CCFF") if i % 3 else ("B071FF", "FBEFFF")
            centre = place * 0.33 + lean * 0.05
            for k in range(6):
                j = (k + 1) % 6
                facet = shading.shade(bright if k % 2 else body, 0.02 * (k % 3 - 1))
                gems.fan([foot[k], foot[j], neck[j], neck[k]], ["5A2BB8", "5A2BB8", body, body], centre)
                gems.fan([neck[k], neck[j], tip], facet, centre)
    put(p, gems.mesh(), look="gloss")
    plain(p, orb(R, color="8D8592", material="Slate"))
    plain(p, *(dome(one.centre, 0.2, "FFE9C4", 0.008) for one in at[:3]))
    plain(p, *(dome(one.centre, 0.16, "9A5BF0", 0.03, "Glass") for one in at[:3]), look="gloss")


@ball("snowglobe")
def snowglobe(p):
    low = lambda d: d[:, 1] + 0.12  # noqa: E731
    knit = lambda d: np.abs(d[:, 1] + 0.27) - 0.15  # noqa: E731
    flake = Stamp(DOWN, AHEAD)
    arms = shapely.unary_union(
        [
            shapely.affinity.rotate(
                shapely.unary_union(
                    [
                        shapely.LineString([(0, 0), (0, 0.62)]).buffer(0.05, quad_segs=1),
                        shapely.LineString([(-0.17, 0.52), (0, 0.34), (0.17, 0.52)]).buffer(0.045, quad_segs=1),
                    ]
                ),
                i * 60,
                origin=(0, 0),
            )
            for i in range(6)
        ]
    )
    snowflake = flake.inside(arms)
    rib = lambda d: np.where(knit(d) < 0.02, np.sin(11 * longitude(d)) / 11, 5)  # noqa: E731
    globe = Globe(0.24).line(knit, -0.1, 0, step=0.24).line(rib, step=0.4).line(snowflake, step=0.2)

    def height(d):
        ribs = 0.024 - 0.02 * (1 - ramp(np.abs(rib(d)), 0, 0.07))
        return np.where(knit(d) < 0, ribs * np.clip(-knit(d) / 0.05, 0, 1) + 0.004, 0) + np.where(snowflake(d) < 0.003, 0.01, 0)

    def color(d):
        tones = paint(len(d), "2F7FA8")
        tones[snowflake(d) < 0] = 1
        tones[knit(d) < 0] = shading.rgb("E8465A")
        return tones

    put(p, globe.mesh(height, color, low))
    put(p, globe.mesh(None, "6DBBE8", lambda d: -low(d)), look="glass")
    with p.group(parts=False):
        p.ball((0.47, 0.13, 0.47), at=(0, -0.09, 0), color="FFFFFF", detail=4)
        with p.group(at=(0.07, 0.02, -0.03), rot=(0, 24, 0)):
            p.box((0.25, 0.17, 0.21), foot=(0, -0.01, 0), color="E0263E", bevel=0.012)
            for side in (-1, 1):
                p.box((0.2, 0.05, 0.28), at=(side * 0.075, 0.215, 0), rot=(0, 0, -side * 40), color="FFFFFF", bevel=0.02)
            p.box((0.05, 0.1, 0.05), at=(0.08, 0.27, 0.06), color="8A5530", bevel=0.01)
            for z in (-1, 1):
                p.box((0.07, 0.075, 0.02), at=(-0.05, 0.085, z * 0.106), color="FFD36B", look="neon", bevel=0.005)
                p.box((0.06, 0.11, 0.02), at=(0.065, 0.05, z * 0.106), color="7A3B22", bevel=0.005)
        for x, z, size in ((-0.23, 0.02, 1.0), (-0.05, 0.26, 0.85), (-0.06, -0.3, 0.6), (0.3, 0.13, 0.65)):
            with p.group(at=(x, 0.0, z), scale=size):
                for y, r in ((0.04, 0.12), (0.14, 0.095), (0.24, 0.065)):
                    p.lathe([(r, y), (0, y + 0.15)], bevel=0, segments=8, gradient=("0F4A30", "2F8A55"))
                p.lathe([(0.04, 0.325), (0, 0.4)], bevel=0, segments=6, color="FFFFFF")
        for _ in range(11):
            way = unit(p.random.normal(0, 1, 3) * (1, 0.6, 1) + (0, 0.75, 0))
            p.ball(0.022, at=tuple(way * p.random.uniform(0.38, 0.44) + (0, 0.02, 0)), color="FFFFFF", detail=1)
    plain(p, orb(R, color="CFEBFA"), orb((0.33, 0.33, 0.33), (0, -0.19, 0), color="2F7FA8"), look="glass", material="Glass")
    plain(
        p,
        rod(0.508, 0.15, (0, -0.13, 0), color="E8465A", material="Fabric"),
        rod(0.46, 0.02, (0, -0.045, 0), color="FFFFFF"),
        block((0.24, 0.2, 0.2), (0.07, 0.05, 0), color="E8465A"),
        block((0.2, 0.2, 0.24), (0.07, 0.15, 0), (0, 0, 45), color="FFFFFF"),
        orb((0.09, 0.17, 0.09), (-0.22, 0.1, 0.03), color="2F6B4F"),
        orb((0.08, 0.14, 0.08), (0.02, 0.08, 0.25), color="2F6B4F"),
    )


@ball("friendship")
def friendship(p):
    axes = unit(np.array([(0.15, 1, 0.1), (1, 0.15, -0.3), (0.25, -0.2, 1), (0.75, 0.8, 0.7)]))
    wide = np.array([0.33, 0.33, 0.33, 0.1])
    level = np.array([-0.022, -0.01, 0.002, -0.028])
    sides = [np.array(Stamp(a).right) for a in axes]
    palette = [_rgb("FF9A3D", "FFF6E0", "4FC4CF"), _rgb("FFF6E0", "2A8FA8", "FFCA3A"), _rgb("FF7FB0", "FFF6E0", "FF7FB0")]

    def layer(d):
        high = np.arcsin(np.clip(d @ axes.T, -1, 1))
        top = np.where(np.abs(high) < wide, np.arange(4), -1).max(axis=1)
        across = high[np.arange(len(d)), top]
        turn = np.empty(len(d))
        for i, (a, s) in enumerate(zip(axes, sides)):
            here = top == i
            turn[here] = np.arctan2(d[here] @ np.cross(a, s), d[here] @ s)
        return top, across, turn

    def pattern(d):
        """Smooth numbers whose whole values are the borders between two colours."""
        top, v, u = layer(d)
        arrows = u * 6 / math.pi + np.abs(v) * 3.4
        diamonds = np.abs(((u * 5 / math.pi) % 2) - 1) * 1.7 + np.abs(v) / 0.33 * 1.6
        waves = 1.5 + 1.3 * np.sin((v - 0.13 * np.sin(u * 5)) * math.pi / 0.42)
        return np.choose(np.clip(top, 0, 3), [arrows, diamonds, waves, np.full(len(d), 0.5)]), top

    globe = Globe(0.22)
    for number in range(4):

        def rim(d, number=number):
            top = layer(d)[0]
            return np.where(top <= number, np.abs(np.arcsin(np.clip(d @ axes[number], -1, 1))) - wide[number], 5.0)

        globe.line(rim, -0.035, 0, step=0.22)
        if number < 3:

            def border(d, number=number):
                value, top = pattern(d)
                return np.where(top == number, np.sin(value * math.pi) / math.pi / 5, 5.0)

            globe.line(border, step=0.24, tolerance=0.012)

    def height(d):
        top, v, _ = layer(d)
        edge = np.clip((wide[top] - np.abs(v)) / 0.035, 0, 1)
        return np.where(top < 0, -0.045, level[top] + 0.02 * edge * np.where(top == 3, 0, 1) - 0.01)

    def color(d):
        value, top = pattern(d)
        number = np.floor(value).astype(int) % 3
        tones = np.array(palette)[np.clip(top, 0, 2), number]
        tones[top == 3] = shading.rgb("7A4B2A")
        tones[top < 0] = shading.rgb("5B3A6E")
        return tones

    put(p, globe.mesh(height, color))
    beads = ["FFCA3A", "E4572E", "4FC4CF", CREAM, "FF7FB0", "8CD93A"]
    for i in range(16):
        angle = 2 * math.pi * i / 16
        way = sides[3] * math.cos(angle) + np.cross(axes[3], sides[3]) * math.sin(angle)
        if layer(way[None])[0][0] != 3:
            continue
        if i % 4 == 2:
            with on(p, way, up=axes[3], lift=-0.005, look="gloss", color="FF4F7B", parts=False):
                plate(p, shapely.simplify(heart(0.09), 0.006), 0.05, chamfer=0.5)
        else:
            with on(p, way, lift=-0.032):
                turned(p, [(0.066, -0.03), (0.075, 0.0), (0.058, 0.044), (0.0, 0.068)], 8, beads[i % 6], look="gloss", crease=60)
    plain(p, orb(R, color="5B3A6E"))
    plain(
        p,
        *(
            hoop(a, 0.075, c, 0.004 + 0.004 * i, material="Fabric")
            for i, (a, c) in enumerate(zip(axes[:3], ("FF9A3D", "4FC4CF", "FF7FB0")))
        ),
    )
    plain(
        p,
        *(
            orb(
                0.075,
                tuple(unit(sides[3] * math.cos(t) + np.cross(axes[3], sides[3]) * math.sin(t)) * 0.46),
                color=c,
                material="Wood",
            )
            for t, c in ((0.6, "FFCA3A"), (1.4, "E4572E"), (3.6, "8CD93A"), (4.6, "FF4F7B"))
        ),
        look="gloss",
    )


@ball("galaxy")
def galaxy(p):
    arms, cores = [], []
    for side, mirror in ((AHEAD, 1), (-AHEAD, 1)):
        one = Stamp(side)
        for start in (0.0, math.pi):
            turns = np.linspace(0.15, 1.0, 22)
            reach, angle = 1.28 * turns, start + mirror * 3.9 * np.sqrt(turns)
            thick = 0.21 * np.sin(np.linspace(0.35, math.pi, 22)) ** 0.8 + 0.004
            centre = np.column_stack([np.cos(angle), np.sin(angle)]) * reach[:, None]
            way = unit(np.gradient(centre, axis=0))
            normal = np.column_stack([-way[:, 1], way[:, 0]]) * thick[:, None]
            arms.append(one.inside(np.concatenate([centre + normal, (centre - normal)[::-1]])))
        cores.append(one.inside(shapely.affinity.rotate(_oval(0.3, 0.22), 30)))
    arm, core = either(*arms), either(*cores)
    hot = lambda d: core(d) + 0.11  # noqa: E731
    point = [
        (math.cos(k * math.pi / 4) * (0.16 if k % 2 == 0 else 0.042), math.sin(k * math.pi / 4) * (0.16 if k % 2 == 0 else 0.042))
        for k in range(8)
    ]
    lights = []
    for place, size in (
        ((1, 0.2, -0.1), 1.2),
        ((-1, -0.25, 0.1), 1.2),
        ((0.1, 1, 0.15), 1.1),
        ((-0.15, -1, -0.1), 1.2),
        ((0.8, 0.8, -0.35), 0.75),
        ((-0.75, 0.75, 0.3), 0.8),
        ((0.8, -0.75, 0.3), 0.8),
        ((-0.8, -0.8, -0.3), 0.75),
        ((0.62, 0.35, 0.95), 0.6),
        ((-0.62, 0.42, -0.95), 0.6),
    ):
        lights.append(Stamp(place, (0.1, 1, 0), size).inside(point))
    star_ = either(*lights)
    bright = lambda d: np.where(star_(d) < 0.05, star_(d), np.minimum(np.minimum(arm(d), core(d)), star_(d)))  # noqa: E731
    globe = Globe(0.21).line(arm, step=0.17).line(core).line(hot).line(star_)
    dust = forms.Noise(p.random, 0.45)

    def night(d):
        return mix(
            paint(len(d), "120C38"),
            paint(len(d), "4A2494"),
            ramp(-arm(d), -0.4, 0.0) * 0.75 + 0.25 * ramp(dust(d * R)[:, 0], -0.5, 1),
        )

    def glow(d):
        out = np.minimum(away(d, AHEAD), away(d, -AHEAD))
        tones = mix(paint(len(d), "FF6FD0"), paint(len(d), "A86BFF"), ramp(out, 0.3, 0.75))
        tones = mix(tones, paint(len(d), "79E4FF"), ramp(out, 0.7, 1.15))
        tones[core(d) < 0] = shading.rgb("FFB46B")
        tones[hot(d) < 0] = shading.rgb("FFF6D8")
        tones[star_(d) < 0] = shading.rgb("FFFFFF")
        return tones

    put(p, globe.mesh(None, night, lambda d: -bright(d)), look="gloss")
    put(p, globe.mesh(None, glow, bright), look="neon")
    plain(p, orb(R, color="1A1446"), look="gloss")
    plain(
        p,
        dome(AHEAD, 0.24, "FF7AD9", 0.006),
        dome(-AHEAD, 0.24, "FF7AD9", 0.006),
        dome(AHEAD, 0.11, "FFF6D8", 0.04),
        dome(-AHEAD, 0.11, "FFF6D8", 0.04),
        *(dome(at, 0.05, "8FE8FF", 0.012) for at in ((1, 0.2, 0), (-1, -0.2, 0), (0, 1, 0.1), (0, -1, 0))),
        look="neon",
        material="Neon",
    )


@ball("dragon")
def dragon(p):
    front = Stamp((0, 0.02, -1))
    x = np.linspace(-0.95, 0.95, 11)
    jag = np.array([0.0, 0.2, 0.14, 0.33, 0.25, 0.32, 0.26, 0.35, 0.14, 0.18, 0.0])
    gap = front.inside(np.concatenate([np.column_stack([x, jag]), np.column_stack([x, -np.roll(jag, 1) * 0.95])[::-1][1:-1]]))
    pupils = either(
        *(front.inside(shapely.affinity.translate(_oval(0.045, 0.165), side * 0.32 + 0.02, 0.02)) for side in (-1, 1))
    )
    eyes = either(*(front.inside(shapely.affinity.translate(_oval(0.21, 0.2), side * 0.32, 0.0)) for side in (-1, 1)))
    glints = either(*(front.inside(shapely.Point(side * 0.32 + 0.1, 0.09).buffer(0.042, quad_segs=2)) for side in (-1, 1)))
    globe = Globe(0.24).line(gap, 0, -0.045).line(eyes).line(pupils).line(glints)

    def deep(d):
        tones = paint(len(d), "1B7A74")
        tones[gap(d) < -0.045] = shading.rgb("2A0F1E")
        tones[eyes(d) < 0] = mix(paint(len(d), "FF9A1F"), paint(len(d), "FFE45C"), ramp(front.flat(d)[:, 1], -0.12, 0.1))[
            eyes(d) < 0
        ]
        tones[pupils(d) < 0] = shading.rgb("1C1020")
        tones[glints(d) < 0] = 1
        return tones

    edge = lambda d: np.maximum(gap(d), -0.045 - gap(d))  # noqa: E731
    lift = lambda d: np.where(eyes(d) < 0.004, 0.012, 0)  # noqa: E731
    put(p, globe.mesh(lift, deep, lambda d: -edge(d), base=0.465), look="gloss")
    put(p, globe.mesh(None, "FF8A1F", edge, base=0.47), look="neon")
    skin, gold = Flat(), Flat()
    rows = np.linspace(0.12, math.pi - 0.42, 9)
    for row, angle in enumerate(rows):
        count = max(4, round(2 * math.pi * math.sin(angle + 0.12) / 0.5))
        for i in range(count):
            lon = 2 * math.pi * (i + 0.5 * (row % 2)) / count
            half = min(0.36, math.pi * 1.3 / count * math.sin(angle + 0.2))
            long = 0.6
            outline = [(-0.85, 0.0), (-1.0, 0.42), (-0.62, 0.78), (0, 1.0), (0.62, 0.78), (1.0, 0.42), (0.85, 0.0)]

            def place(x, y, r, angle=angle, lon=lon, half=half, long=long):
                a = angle - 0.02 + y * long
                b = lon + x * half / max(math.sin(min(max(a, 0.2), math.pi - 0.2)), 0.2)
                return np.array([math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b)]) * r

            middle = unit(place(0, 0.6, 1))
            if gap(middle[None])[0] < 0.07:
                continue
            tone = shading.blend("0C4B54", "1FA37F", 0.5 + 0.5 * math.cos((angle + 0.3 - math.pi / 2) * 2.0))
            tone = shading.shade(tone, p.random.normal(0, 0.015))
            rim = [place(x, y, 0.474 + 0.036 * y) for x, y in outline]
            inner = [place(x * 0.7, 0.04 + y * 0.75, 0.488 + 0.034 * y) for x, y in outline]
            ridge = place(0, 0.42, 0.52)
            light, dark = shading.shade(tone, 0.08), shading.shade(tone, -0.1)
            for k in range(6):
                skin.fan([ridge, inner[k], inner[k + 1]], [light, dark, dark] if k < 3 else [light, tone, tone])
                gold.fan([rim[k], rim[k + 1], inner[k + 1], inner[k]], "FFD234" if k < 3 else "F2AC1E")
    put(p, skin.mesh(), look="gloss")
    put(p, gold.mesh(), look="metallic")
    plain(p, orb(R, color="1E8C7A"), look="gloss")
    plain(p, *(hoop(UP, 0.012, "FFC94D", 0.006, at, "Metal") for at in (0.3, -0.2, -0.36)), look="metallic")
    plain(p, *(dome(front.out((x * 0.4, 0.0))[0], 0.11, "FFC83D", 0.03) for x in (-1, 1)), look="gloss")
    plain(p, *(dome(front.out((x * 0.38, 0.0))[0], 0.05, "2A0F1E", 0.045) for x in (-1, 1)), look="gloss")


def _cog(radius, teeth):
    """A cog wheel with few corners."""
    turns = [(i + share) * 2 * math.pi / teeth for i in range(teeth) for share in (0.0, 0.25, 0.4, 0.85)]
    return [(math.cos(t) * r * radius, math.sin(t) * r * radius) for t, r in zip(turns, (0.76, 0.76, 1, 1) * teeth)]


@ball("clockwork")
def clockwork(p):
    planes = np.eye(3)
    windows = unit(np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float))
    clock = [w for w in windows if w[0] * w[1] * w[2] > 0]
    velvet = [w for w in windows if w[0] * w[1] * w[2] < 0]
    quilt = lambda d: spots(d, windows, 0.42)[0]  # noqa: E731
    put(p, Globe(0.3).dots(windows).mesh(lambda d: 0.03 * ramp(-quilt(d), 0.0, 0.35), "9A2436", base=0.455))
    for i, rot in enumerate(((0, 0, 0), (90, 0, 0), (0, 0, 90))):
        # Raised at both edges, with a darker groove between them; each band lies a hair above the one before.
        r = 0.002 * i
        rows = [(0.45, -0.08), (0.505 + r, -0.074), (0.494 + r, -0.046), (0.494 + r, 0.046), (0.505 + r, 0.074), (0.45, 0.08)]
        turned(p, rows, 32, lambda row, _, h: "B8721A" if row == 2 else "F2A81D", rot=rot, look="metallic")
    wheels = ["FFC93C", "F0A024", "FFD45E", "E08E1E"]
    for number, way in enumerate(clock):
        with on(p, way, lift=-0.03, parts=False):
            turned(p, [(0.205, -0.03), (0.2, 0.02), (0.165, 0.02), (0.16, -0.02)], 18, "FFE2A0", look="metallic")
            with p.group(rot=(0, number * 17, 0), look="metallic", color=wheels[number]):
                plate(p, _cog(0.15, 8), 0.035)
                plate(p, _cog(0.08, 5), 0.028, at=(0.045, 0.033, 0.03), color="C76A14")
            turned(p, [(0.028, 0.045), (0.024, 0.072), (0.0, 0.08)], 7, "E0315A", at=(0.045, 0, 0.03), look="gloss")
    for way in velvet:
        with on(p, way, lift=-0.026):
            turned(p, [(0.042, -0.01), (0.032, 0.014), (0.0, 0.024)], 9, "FFE2A0", look="metallic")
    for i, axis in enumerate(np.concatenate([planes, -planes])):
        pole = abs(axis[1]) > 0.5
        with on(p, axis, lift=0.0, turn=i * 37, parts=False):
            if pole:
                turned(p, [(0.115, -0.01), (0.105, 0.018), (0.085, 0.018)], 14, "FFE2A0", look="metallic")
                turned(p, [(0.088, 0.0), (0.088, 0.018), (0.05, 0.036), (0, 0.036)], 8, "F01F50", look="gloss", crease=20)
            else:
                turned(p, [(0.072, -0.01), (0.072, 0.012), (0.055, 0.024), (0, 0.026)], 12, "5B86E0", look="metallic")
                p.box((0.1, 0.008, 0.02), at=(0, 0.026, 0), color="27407A", bevel=0.002)
    plain(p, orb(0.485, color="7C2D2D", material="Fabric"))
    plain(
        p,
        *(hoop(axis, 0.055, "D9A441", 0.004 + 0.003 * i, material="Metal") for i, axis in enumerate(planes)),
        *(
            dome(axis * s, 0.08, c, 0.03, "Metal")
            for axis, s, c in ((planes[2], 1, "5B86E0"), (planes[2], -1, "5B86E0"), (planes[0], 1, "5B86E0"))
        ),
        look="metallic",
    )
    plain(p, dome(UP, 0.09, "F01F50", 0.035), dome(DOWN, 0.09, "F01F50", 0.035), look="gloss")


@ball("gold")
def gold(p):
    rings = [around_axis(UP, math.radians(90 - high), count, turn) for high, count, turn in ((33, 11, 0), (-33, 11, 0.28))]
    rings += [around_axis(UP, math.radians(90 - high), 6, turn) for high, turn in ((59, 0.2), (-59, 0.5))]
    dimples = np.concatenate(rings)
    size = 0.215
    dent = lambda d: spots(d, dimples, size)[0]  # noqa: E731
    band = lambda d: np.abs(latitude(d)) - 0.285  # noqa: E731
    turns = np.linspace(0, 2 * math.pi, 9)[:-1]
    shape = shapely.Polygon([(math.sin(t) * 0.085 * (1 + 0.35 * math.cos(t)), -math.cos(t) * 0.19) for t in turns])
    leaves = []
    for i in range(12):
        lon = 2 * math.pi * i / 12
        for side in (-1, 1):
            at = (math.cos(lon), side * 0.12, math.sin(lon))
            # Laurel: the leaves of each half circle lean towards the place where the halves meet.
            turn = 1 if i < 6 else -1
            along_ = np.array([-math.sin(lon) * turn, side * 0.75, math.cos(lon) * turn])
            leaves.append(Stamp(at, along_).inside(shape))
    leaf = either(*leaves)
    globe = (
        Globe(0.25)
        .line(dent, step=0.17, tolerance=0.016)
        .line(lambda d: dent(d) + size * 0.5, step=0.17, tolerance=0.02)
        .dots(dimples)
    )
    globe.line(band, -0.035, 0, step=0.2).line(leaf, step=0.2, tolerance=0.016)

    def height(d):
        bowl = np.where(dent(d) < 0, -0.045 * (1 - (1 + dent(d) / size) ** 2), 0)
        return bowl + np.where(band(d) < -0.03, -0.012, 0) + np.where(leaf(d) < 0.003, 0.018, 0)

    def color(d):
        tones = mix(paint(len(d), "FFB400"), paint(len(d), "D26A00"), ramp(-dent(d) / size, 0.0, 0.9))
        tones = mix(tones, paint(len(d), "FFE46B"), np.maximum(1 - np.abs(dent(d) - 0.01) / 0.03, 0) * 0.9)
        tones[band(d) < 0] = shading.rgb("FFD23F")
        tones[band(d) < -0.035] = shading.rgb("A85400")
        tones[leaf(d) < 0] = shading.rgb("FFD84D")
        return tones

    put(p, globe.mesh(height, color, crease=32), look="metallic")
    for pole in (UP, DOWN):
        with on(p, pole, lift=-0.01, parts=False):
            p.lathe([(0.15, 0), (0.14, 0.014), (0, 0.014)], look="metallic", color="FFE58F", bevel=0, segments=16)
        gem, flat = Flat(), Stamp(pole, AHEAD)
        outer = [
            flat.out((math.cos(k * math.pi / 5 + math.pi / 2) * r * 2, math.sin(k * math.pi / 5 + math.pi / 2) * r * 2))[0]
            * 0.505
            for k, r in ((k, 0.125 if k % 2 == 0 else 0.058) for k in range(10))
        ]
        for k in range(10):
            gem.fan([pole * 0.54, outer[k], outer[(k + 1) % 10]], "FFFFFF" if k % 2 else "BFE9FF")
        put(p, gem.mesh(), look="gloss")
    plain(
        p,
        orb(R, color="FFC02E", material="Metal"),
        hoop(UP, 0.1, "FFE58F", 0.012, material="Metal"),
        hoop(UP, 0.035, "C9801E", 0.018, material="Metal"),
        dome(UP, 0.14, "FFE58F", 0.014, "Metal"),
        dome(DOWN, 0.14, "FFE58F", 0.014, "Metal"),
        look="metallic",
    )
    plain(p, dome(UP, 0.07, "DDF4FF", 0.035, "Glass"), dome(DOWN, 0.07, "DDF4FF", 0.035, "Glass"), look="gloss")
