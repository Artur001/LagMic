"""Everyday and nice balls: the three that everybody has, and what a player can afford after the first matches."""

import math

import numpy as np
from golfkit import forms
from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, orb, rounded

from .globe import (
    Globe,
    R,
    Stamp,
    along,
    around_axis,
    away,
    cord,
    cross_stitch,
    crossing,
    dome,
    either,
    frame_at,
    hoop,
    latitude,
    longitude,
    mix,
    on,
    paint,
    plain,
    put,
    ramp,
    spots,
    stitch,
    unit,
)

UP, DOWN = np.array([0, 1.0, 0]), np.array([0, -1.0, 0])


def ball(name):
    """Registers a ball. Balls are never crooked: they have to roll."""

    def register(build):
        def straight(p):
            p.handmade = 0
            build(p)

        straight.__module__ = build.__module__
        return prop(f"ball_{name}", file="collect")(straight)

    return register


def swirl(blades, twist, turn=0.0):
    """Blades from pole to pole: negative and positive ones take turns."""

    def field(d):
        high = latitude(d)
        return np.sin(blades / 2 * (longitude(d) + turn) + twist * high) * np.cos(high) * 2 / blades

    return field


@ball("classic")
def classic(p):
    rings = [
        around_axis(UP, math.radians(90 - high), count, turn)
        for high, count, turn in ((32, 12, 0), (57.5, 7, 0.2), (-32, 12, 0.26), (-57.5, 7, 0.5))
    ]
    dimples = np.concatenate([*rings, around_axis(UP, math.pi / 2, 6)])
    sizes = np.concatenate([np.full(38, 0.198), np.full(6, 0.15)])
    band = lambda d: np.abs(latitude(d)) - 0.27  # noqa: E731
    poles = lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.23  # noqa: E731

    globe = Globe(0.24)
    globe.line(lambda d: spots(d, dimples, sizes)[0], step=0.17, tolerance=0.016)
    globe.line(lambda d: spots(d, dimples, sizes * 0.5)[0], step=0.17, tolerance=0.02).dots(dimples)
    globe.line(band, -0.035, 0, 0.035, step=0.14).line(poles, -0.03, 0, 0.03)

    def height(d):
        off, which = spots(d, dimples, sizes)
        depth = np.where(which < 38, 0.036, 0.022)
        bowl = np.where(off < 0, -depth * (1 - (1 + off / sizes[which]) ** 2), 0)
        groove = np.maximum(1 - np.abs(band(d)) / 0.035, 0) + np.maximum(1 - np.abs(poles(d)) / 0.03, 0)
        return bowl - 0.02 * groove + np.where(band(d) < -0.03, 0.006, 0)

    def cover(d):
        off, which = spots(d, dimples, sizes)
        return mix(paint(len(d), "FFFDF5"), paint(len(d), "D3CFD6"), ramp(-off / sizes[which], 0, 1.0))

    inlay = either(band, poles)
    put(p, globe.mesh(height, cover, lambda d: -inlay(d), crease=26), look="gloss")
    put(p, globe.mesh(height, "FFFFFF", inlay, crease=26), look="gloss", tint=True, color="FFD629")
    plain(p, orb(R, color="FFFDF5"), look="gloss", material="SmoothPlastic")
    plain(p, hoop(UP, 0.135, None), dome(UP, 0.13, None), dome(DOWN, 0.13, None), look="gloss", tint=True, color="FFD629")


def ball_seam(d):
    """The curvy line of a juggling ball. It cuts the ball into two equal halves."""
    return (d[:, 2] + 1.25 * (d[:, 0] ** 2 - d[:, 1] ** 2)) / 1.9


@ball("felt")
def felt(p):
    fluff = forms.Noise(p.random, 0.16)
    globe = Globe(0.155).line(ball_seam, -0.09, 0, 0.09, step=0.15)

    def height(d):
        off = np.abs(ball_seam(d))
        return -0.034 * (1 - ramp(off, 0, 0.1)) + fluff(d * R)[:, 0] * 0.004 * ramp(off, 0.05, 0.15)

    def shade(share):
        def color(d):
            soft = 0.5 + 0.5 * np.clip(fluff(d * R)[:, 1], -1, 1)
            return paint(len(d), "FFFFFF") * (share - 0.05 * soft)[:, None]

        return color

    put(p, globe.mesh(height, shade(1.0), ball_seam), tint=True, color="4C8DFF")
    put(p, globe.mesh(height, shade(0.66), lambda d: -ball_seam(d)), tint=True, color="4C8DFF")
    crossing(p, ball_seam, 24, 0.13, 0.021, lift=-0.004, crooked=5, color=CREAM)
    here, way = along(ball_seam, 24)
    knot = here[15] + way[15] * 0.13
    p.ball((0.05, 0.028, 0.04), at=tuple(unit(knot) * 0.49), color=CREAM, detail=1, parts=False)
    cord(
        p,
        [knot, knot + way[15] * 0.12 + here[15] * 0.1, unit(knot) + np.cross(here[15], way[15]) * 0.2],
        0.013,
        0.004,
        5,
        color=CREAM,
    )
    plain(p, orb(R), material="Fabric", tint=True, color="4C8DFF")
    marks = [here[i] for i in range(0, 24, 3)]
    plain(p, *(_dash(at, np.cross(at, way[i * 3])) for i, at in enumerate(marks)), color=CREAM, material="Fabric")


def _dash(place, way, length=0.15, width=0.045):
    """A thick stitch made of one part."""
    at, rot = frame_at(place, way, -0.012)
    return block((width, 0.05, length), at, rot)


@ball("pinwheel")
def pinwheel(p):
    blade = swirl(6, 1.5)
    rim, pole = 0.035, 0.2
    cap = lambda d: math.pi / 2 - np.abs(latitude(d)) - pole  # noqa: E731
    globe = Globe(0.2).line(blade, -rim, 0, rim, step=0.16).line(cap, 0, 0.03)

    def height(d):
        off = np.abs(blade(d))
        body = 0.02 * np.maximum(1 - off / rim, 0) - 0.012 * ramp(off, rim, 0.25)
        return np.where(cap(d) < 0.03, 0.0, body)

    def cream(d):
        tones = paint(len(d), "FFF6E0")
        tones[np.abs(blade(d)) < rim] = [0.91, 0.70, 0.23]
        return tones

    colored = lambda d: np.maximum(blade(d) + rim, -cap(d))  # noqa: E731
    put(p, globe.mesh(height, "FFFFFF", colored), look="gloss", tint=True, color="FF5D5D")
    put(p, globe.mesh(height, cream, lambda d: -colored(d)), look="gloss")
    for pole_at in (UP, DOWN):
        with on(p, pole_at, lift=-0.015, look="metallic", color="E8B23A", parts=False):
            p.lathe([(0.13, 0), (0.13, 0.022), (0.105, 0.036), (0.07, 0.034), (0.055, 0.048), (0, 0.056)], segments=16, bevel=0)
    plain(
        p,
        orb(R, color="FFF6E0"),
        dome(UP, 0.12, "E8B23A", 0.02, "Metal"),
        dome(DOWN, 0.12, "E8B23A", 0.02, "Metal"),
        look="gloss",
    )
    plain(p, *(hoop(at, 0.1, None, 0.005) for at in ((1, 0, 0), (0, 0, 1))), look="gloss", tint=True, color="FF5D5D")


@ball("wood")
def wood(p):
    axis = np.array([1.0, 0, 0])
    drift = forms.Noise(p.random, 0.9)
    dark, light, core = "8A5530", "E0AE72", "C98F55"

    def rings(d):
        """Radians from the middle of the year rings, a little uneven."""
        end = np.arccos(np.clip(np.abs(d[:, 0]), 0, 1))
        return end + drift(d)[:, 0] * 0.06 * np.minimum(end * 2, 1)

    levels = [0.13, 0.3, 0.37, 0.56, 0.62, 0.83, 0.9, 1.12, 1.17]
    burnt = lambda d: np.abs(d[:, 0]) - 0.075  # noqa: E731
    turns = np.arange(11) * 2 * math.pi / 11 + p.random.normal(0, 0.1, 11)
    grain = [np.array([0, math.cos(t), math.sin(t)]) for t in turns]
    streak = [Stamp(way + axis * 0.02 * i, axis) for i, way in enumerate(grain) if abs(math.cos(turns[i] - 1.0)) < 0.96]
    streaks = either(*(s.inside(_lens(0.3, 0.035)) for s in streak))
    face = Stamp((0.42, math.cos(1.0), math.sin(1.0)), axis)
    knot = face.inside(_oval(0.13, 0.16))
    eyes = either(*(Stamp(face.out((x, 0.25 + abs(x) * 0.1))[0]).inside(_oval(0.05, 0.05)) for x in (-0.15, 0.15)))

    globe = Globe(0.2).line(rings, *levels, step=0.2).line(burnt, -0.04, 0, step=0.16).line(streaks)
    globe.line(knot, -0.05, 0, 0.055).line(eyes)

    def height(d):
        rim = np.maximum(1 - np.abs(knot(d) - 0.02) / 0.05, 0) * 0.016
        hole = -0.07 * ramp(-knot(d), 0, 0.06) - 0.03 * ramp(-eyes(d), 0, 0.03)
        return rim + hole - 0.02 * ramp(-burnt(d), 0, 0.04)

    def color(d):
        away_ = rings(d)
        tones = mix(paint(len(d), core), paint(len(d), light), ramp(away_, 0.1, 1.2))
        for low, high in zip(levels[1::2], levels[2::2]):
            tones[(away_ > low) & (away_ < high)] = paint(1, dark)[0]
        tones[away_ < levels[0]] = paint(1, dark)[0]
        tones[streaks(d) < 0] = paint(1, "B97F48")[0]
        near = knot(d) < 0.055
        tones[near] = paint(1, "A8683A")[0]
        tones[burnt(d) < 0] = paint(1, "4A2C1C")[0]
        tones[(knot(d) < 0) | (eyes(d) < 0)] = paint(1, "3A2016")[0]
        return tones

    put(p, globe.mesh(height, color), look="gloss")
    plain(p, orb(R, color="D9A468", material="Wood"), hoop(axis, 0.035, "4A2C1C", 0.004), look="gloss")
    plain(
        p,
        *(
            dome(axis * s, r, c, 0.006 + 0.005 * k, "Wood")
            for s in (1, -1)
            for k, (r, c) in enumerate(((0.3, dark), (0.22, light), (0.1, dark)))
        ),
        look="gloss",
    )


def _oval(wide, high):
    import shapely
    import shapely.affinity

    return shapely.affinity.scale(shapely.Point(0, 0).buffer(1, quad_segs=5), wide, high)


def _lens(long, thick):
    """A streak that is pointed at both ends, along x."""
    share = np.linspace(-1, 1, 13)
    bow = thick / 2 * (1 - share**2)
    return np.concatenate([np.column_stack([share * long, bow]), np.column_stack([share * long, -bow])[-2:0:-1]])


@ball("beach")
def beach(p):
    colours = ["4CC3E8", "FFFDF5", "FF6B5A", "FFFDF5", "FFD35C", "FFFDF5"]
    panel = swirl(6, 0)
    cap = lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.27  # noqa: E731
    valve = unit((math.cos(math.pi / 6) * 0.75, 0.62, math.sin(math.pi / 6) * 0.75))
    dent = lambda d: away(d, valve) - 0.17  # noqa: E731
    globe = Globe(0.2).line(panel, step=0.2).line(cap, -0.03, 0, 0.03).line(dent, -0.06, 0)

    def height(d):
        puff = -0.026 * (1 - ramp(np.abs(panel(d)), 0, 0.13))
        puff = np.where(cap(d) < 0.03, -0.026 * (1 - ramp(np.abs(cap(d)), 0, 0.04)), puff)
        return puff - 0.03 * ramp(-dent(d), 0, 0.06)

    def color(d):
        number = np.floor((longitude(d) % (2 * math.pi)) / (math.pi / 3)).astype(int) % 6
        tones = np.array([paint(1, c)[0] for c in colours])[number]
        tones[cap(d) < 0] = paint(1, "FFFDF5")[0]
        return tones

    put(p, globe.mesh(height, color), look="gloss")
    with on(p, valve, lift=-0.035, look="gloss", parts=False):
        p.lathe([(0.055, 0), (0.055, 0.02), (0.03, 0.026), (0.03, 0.042), (0, 0.045)], segments=10, bevel=0, color="FF6B5A")
    sides = [unit((math.cos(a), 0, math.sin(a))) for a in np.radians([30, 150, 270])]
    plain(p, orb(R, color="FFFDF5"), *(dome(s, 0.31, c) for s, c in zip(sides, ("4CC3E8", "FF6B5A", "FFD35C"))), look="gloss")


@ball("clay")
def clay(p):
    lumps, fold = forms.Noise(p.random, 0.5), forms.Noise(p.random, 0.8)

    def border(d):
        turn = longitude(d)
        wave = 0.2 * np.sin(2 * turn + 0.6) + 0.13 * np.sin(3 * turn) + 0.1 * fold(d)[:, 0]
        return latitude(d) - wave * np.cos(latitude(d))

    prints = [
        Stamp((0.75, 0.75, 0.45), (0.3, 1, -0.2)),
        Stamp((-0.6, 0.85, -0.5), (1, 0.2, 0.3)),
        Stamp((-0.35, -0.8, 0.75), (0.2, 0.3, 1)),
        Stamp((0.5, -0.9, -0.55), (1, 0.4, 0)),
    ]
    tips = either(*(one.inside(_oval(0.25, 0.33)) for one in prints))
    thumb = Stamp((-0.75, 0.15, 0.85), (0.5, 1, 0.2)).inside(_oval(0.36, 0.42))
    ridges = [-0.035, -0.07, -0.105, -0.14, -0.175, -0.21]
    globe = (
        Globe(0.19).line(border, -0.05, 0, 0.05, step=0.16).line(tips, 0, *ridges, step=0.17).line(thumb, -0.2, -0.08, 0, 0.09)
    )

    def height(d):
        body = lumps(d * R)[:, 0] * 0.016 - 0.03 * np.maximum(1 - np.abs(border(d)) / 0.05, 0)
        off = tips(d)
        ridge = np.where(off < -0.017, np.abs(((-off / 0.07) % 1) - 0.5) * 2, 0)
        press = -0.026 * ramp(-off, 0, 0.12) + 0.013 * ridge
        return body + press - 0.085 * ramp(-thumb(d), -0.02, 0.3) + 0.014 * np.maximum(1 - np.abs(thumb(d) - 0.04) / 0.05, 0)

    def color(d):
        tones = np.where((border(d) > 0)[:, None], paint(1, "FF7A59"), paint(1, "3FB6A8"))
        off = tips(d)
        valley = np.where(off < -0.017, 1 - np.abs(((-off / 0.07) % 1) - 0.5) * 2, 0)
        return tones * (1 - 0.2 * valley)[:, None]

    put(p, globe.mesh(height, color, crease=50))
    plain(p, orb(R, color="FF7A59"), dome(DOWN, 0.485, "3FB6A8", 0.012))
    plain(
        p,
        dome((-0.75, 0.3, 0.85), 0.14, "E0603F", 0.006),
        dome((0.75, 0.75, 0.45), 0.1, "FF9A7E", 0.006),
        dome((0.2, -0.9, -0.6), 0.1, "5CCBBE", 0.02),
    )


@ball("yarn")
def yarn(p):
    axes = unit(np.array([(0.2, 1, 0.1), (1, 0.15, -0.3), (0.35, -0.4, 1), (-0.75, 0.55, 0.75), (0.85, 0.75, 0.55)]))
    wide = np.array([1.6, 0.42, 0.42, 0.42, 0.42])
    level = np.array([-0.05, -0.03, -0.02, -0.01, 0.0])
    tone = [paint(1, c)[0] for c in ("A93259", "C8446C", "D9557D", "BC3B63", "E0668B")]
    thread = 0.21

    def bundle(d):
        """Which bundle lies on top, and how far across it we are."""
        high = np.arcsin(np.clip(d @ axes.T, -1, 1))
        on_top = np.where(np.abs(high) < wide, np.arange(5), -1).max(axis=1)
        return on_top, high[np.arange(len(d)), on_top]

    def strand(d, shift):
        _, across = bundle(d)
        return np.sin((across / thread + shift) * math.pi) * thread / math.pi

    globe = Globe(0.2)
    for number in range(5):

        def only(field, number=number):
            return lambda d: np.where(bundle(d)[0] == number, field(d), 5.0)

        globe.line(only(lambda d: strand(d, 0.0)), step=0.21).line(only(lambda d: strand(d, 0.5)), step=0.21)
        if number:

            def rim(d, number=number):
                high = np.arcsin(np.clip(d @ axes[number], -1, 1))
                return np.where(bundle(d)[0] <= number, np.abs(high) - wide[number], 5.0)

            globe.line(rim, step=0.2)

    def height(d):
        which, across = bundle(d)
        return level[which] + 0.034 * np.sqrt(np.abs(np.sin(across / thread * math.pi)))

    def color(d):
        which, across = bundle(d)
        bow = np.sqrt(np.abs(np.sin(across / thread * math.pi)))
        number = np.floor(across / thread)
        return np.array(tone)[which] * (0.62 + 0.38 * bow + 0.05 * ((number % 2) - 0.5))[:, None]

    put(p, globe.mesh(height, color, crease=70))
    around = around_axis((0.5, 0.5, -0.75), math.pi / 2, 11)[:10]
    cord(p, [*around, around[9] * 0.8 + unit((0.5, 0.5, -0.75)) * 0.35], 0.036, 0.012, 7, step=0.22, color="FFB3C7")
    plain(p, orb(R, color="B63A62", material="Fabric"))
    plain(
        p,
        hoop(axes[2], 0.1, "D9557D", 0.012, material="Fabric"),
        hoop(axes[3], 0.1, "C8446C", 0.016, material="Fabric"),
        hoop(axes[4], 0.1, "E0668B", 0.02, material="Fabric"),
        hoop((0.5, 0.5, -0.75), 0.03, "FFB3C7", 0.03, material="Fabric"),
    )


@ball("melon")
def melon(p):
    def stripe(d):
        high = latitude(d)
        zigzag = np.abs(((high * 1.5) % 1) - 0.5) * 2 - 0.5
        return (np.cos(7 * (longitude(d) + 0.17 * zigzag)) - 0.05) / 7 * np.cos(high) + 0.02 * ramp(np.abs(high), 1.0, 1.4)

    window = Stamp((0.1, 0.25, -1))
    wedge = forms.as_polygon([(-0.52, 0.36), (0.52, 0.36), (0, -0.62)]).buffer(-0.05).buffer(0.1, quad_segs=3)
    cut = window.inside(wedge)
    seeds = either(
        *(
            window.line([(x, y - 0.045), (x * 0.95, y + 0.045)], 0.085, False)
            for x, y in ((-0.25, 0.2), (0.25, 0.2), (0.0, 0.12), (0.02, -0.2))
        )
    )
    hollow = lambda d: away(d, UP) - 0.3  # noqa: E731
    globe = (
        Globe(0.21)
        .line(lambda d: np.where(cut(d) < -0.05, 5, stripe(d)), step=0.2)
        .line(cut, -0.1, -0.03, 0)
        .line(seeds)
        .line(hollow, -0.15, 0)
    )

    def height(d):
        return -0.045 * ramp(-cut(d), 0.0, 0.1) + 0.022 * ramp(-seeds(d), 0, 0.03) - 0.05 * ramp(-hollow(d), 0, 0.3)

    def color(d):
        tones = np.where((stripe(d) > 0)[:, None], paint(1, "1F6B34"), paint(1, "7CCB52"))
        off = cut(d)
        tones[off < 0] = paint(1, "F2F7D5")[0]
        tones[off < -0.1] = paint(1, "FF4B5E")[0]
        tones[seeds(d) < 0] = paint(1, INK)[0]
        return tones

    put(p, globe.mesh(height, color), look="gloss")
    cord(
        p,
        [UP, UP + (0.1, 0, 0.05), UP + (0.22, 0, 0.0), UP + (0.27, 0, -0.14), UP + (0.16, 0, -0.2)],
        0.024,
        -0.02,
        6,
        color="A8843F",
    )
    plain(
        p,
        orb(R, color="6BBE48"),
        dome((0.1, 0.1, -1), 0.24, "F2F7D5", 0.012),
        dome((0.1, 0.1, -1), 0.2, "FF4B5E", 0.02),
        look="gloss",
    )
    plain(
        p,
        *(hoop((math.cos(a), 0, math.sin(a)), 0.045, "1F6B34", 0.005) for a in (0.1, 1.15, 2.2)),
        dome((0.1, 0.13, -1), 0.05, INK, 0.026),
        look="gloss",
    )


@ball("cookie")
def cookie(p):
    dough = forms.Noise(p.random, 0.3)
    bite_at = Stamp((0.95, 0.35, -0.5), (0.25, 1, 0))
    teeth = [(-0.62, 0.05), (-0.25, 0.2), (0.17, 0.2), (0.56, 0.05), (-0.4, -0.3), (0.0, -0.22), (0.4, -0.3)]
    teeth = bite_at.out(teeth) * 0.63
    size = 0.235

    def bitten(d):
        """How deep the teeth went in: studs below the ball, negative where they did not."""
        ahead = d @ teeth.T
        inside = size**2 - 0.63**2 + ahead**2
        return R - np.where(inside > 0, ahead - np.sqrt(np.maximum(inside, 0)), 9).min(axis=1)

    bite = lambda d: -np.clip(bitten(d), -0.3, 1)  # noqa: E731
    top = Stamp((-0.25, 1, 0.1), (0, 0, -1))
    strokes = (
        [(-0.6, 0.25), (-0.3, 0.1), (-0.05, 0.2), (0.2, 0.02), (0.45, 0.1)],
        [(-0.1, -0.7), (-0.2, -0.35), (0.0, -0.15), (0.2, 0.02)],
        [(-0.05, 0.2), (0.0, 0.45), (-0.12, 0.7)],
    )
    cracks = either(*(top.line(way, 0.06) for way in strokes))
    under = Stamp((0.2, -1, 0.1), (0, 0, -1))
    cracks = either(cracks, under.line([(-0.5, 0.1), (-0.15, -0.05), (0.15, 0.12), (0.5, 0.0)], 0.06))
    globe = (
        Globe(0.17)
        .line(bite, 0, step=0.1)
        .dots(bite_at.out([(x / 9, y / 9) for x in range(-6, 7) for y in range(-5, 4)]))
        .line(cracks, 0, 0.05, step=0.16)
    )

    def height(d):
        body = dough(d * R)[:, 0] * 0.012
        return np.where(bite(d) < 0.0, bite(d), body - 0.03 * ramp(-cracks(d), -0.05, 0.03))

    def color(d):
        tones = mix(paint(len(d), "D08F48"), paint(len(d), "EBBB72"), ramp(dough(d * R)[:, 0], -0.8, 0.8))
        tones[cracks(d) < 0] = paint(1, "8E5528")[0]
        tones[bite(d) < 0] = paint(1, "F6D59A")[0]
        return tones

    put(p, globe.mesh(height, color, crease=30))
    places = [
        (-0.7, 0.6, -0.6),
        (-0.95, -0.1, 0.15),
        (-0.45, 0.5, 0.85),
        (0.35, 0.75, 0.62),
        (0.75, -0.1, 0.75),
        (0.1, -0.3, 1),
        (-0.35, -0.75, -0.6),
        (0.45, -0.75, -0.62),
        (-0.3, 0.05, -1),
        (-0.55, -0.8, 0.4),
        (0.4, -0.85, 0.5),
    ]
    for place in places:
        size = p.random.uniform(0.12, 0.16)
        with on(p, place, lift=-0.022, turn=p.random.uniform(0, 90), color="5A3220", look="gloss", parts=False):
            p.box((size, 0.075, size * 0.9), rot=tuple(p.random.normal(0, 7, 3)), bevel=0.018)
    sweets = (
        ((0.15, 1, -0.15), "FF5D8F"),
        ((-0.1, -1, 0.0), "4CC3E8"),
        ((-0.85, 0.15, -0.55), "FFD35C"),
        ((0.45, 0.35, 0.9), "8CE05A"),
        ((0.2, -0.55, -0.85), "FF8A3D"),
    )
    for place, tone in sweets:
        with on(p, place, look="gloss", color=tone, parts=False):
            p.ball((0.055, 0.03, 0.055), detail=2)
    plain(p, orb(R, color="DDA55F"), dome((0.95, 0.35, -0.5), 0.25, "F6D59A", 0.004))
    plain(p, *(orb((0.08, 0.05, 0.08), tuple(unit(places[i]) * 0.48), _lean(places[i]), "5A3220") for i in (0, 1, 3, 5, 6, 7)))


def _lean(direction):
    return frame_at(direction)[1]


@ball("sock")
def sock(p):
    def lane(d):
        return latitude(d) / 0.75 + longitude(d) / (2 * math.pi)

    stripes = lambda d: np.sin(lane(d) * 4 * math.pi) * 0.75 / (4 * math.pi)  # noqa: E731
    mouth = unit((0.75, 0.75, -0.55))
    lip = lambda d: np.abs(away(d, mouth) - 0.92) - 0.17  # noqa: E731
    fold = Stamp(mouth)
    turned = lambda d: np.arctan2(*fold.flat(d).T)  # noqa: E731
    toe = Stamp((-0.75, 0.15, -0.8), (0.2, 1, 0))
    patch = toe.inside(rounded(0.62, 0.56, 0.08))
    rib = lambda d: np.where(np.minimum(lip(d), patch(d)) < -0.04, 5, np.sin(6 * longitude(d)) / 6 * np.cos(latitude(d)))  # noqa: E731
    globe = Globe(0.26).line(lambda d: np.where(np.minimum(lip(d), patch(d)) < -0.04, 5, stripes(d)), step=0.2)
    globe.line(rib, step=0.34).line(lip, -0.16, -0.06, 0).line(patch)

    def height(d):
        ribs = -0.014 * (1 - ramp(np.abs(rib(d)), 0, 0.05))
        knit = 0.012 * np.cos(turned(d) * 16)
        cuff = (0.045 + knit) * np.sqrt(np.clip(-lip(d) / 0.17, 0, 1)) - 0.016
        return np.where(lip(d) < 0, cuff, np.where(patch(d) < 0, 0.012, ribs))

    def color(d):
        number = np.floor(lane(d) * 4 + 0).astype(int) % 4
        tones = np.array([paint(1, c)[0] for c in (CREAM, "E4572E", CREAM, "2E8296")])[number]
        tones[lip(d) < 0] = paint(1, "F2C14E")[0]
        tones[patch(d) < 0] = paint(1, "5C8FD6")[0]
        return tones

    put(p, globe.mesh(height, color, crease=55))
    for x, y in ((-0.2, 0.28), (0.2, 0.28), (-0.2, -0.28), (0.2, -0.28), (-0.31, 0.0), (0.31, 0.0)):
        cross_stitch(p, toe.out((x, y))[0], 0.17, radius=0.014, lift=0.006, color="FFF6E0")
    plain(
        p,
        orb(R, color=CREAM, material="Fabric"),
        *(hoop((0.25, 1, 0.1), 0.035, c, 0.006, at, "Fabric") for at, c in ((0.2, "E4572E"), (0.0, "2E8296"), (-0.2, "E4572E"))),
    )
    plain(p, hoop(mouth, 0.05, "F2C14E", 0.012, 0.3, "Fabric"), dome((-0.75, 0.15, -0.8), 0.15, "5C8FD6", 0.02, "Fabric"))


@ball("button")
def button(p):
    sides = np.array([(0, 1, 0), (0, -1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)], float)
    tones = np.array([paint(1, c)[0] for c in ("3FB6A8", "FF8A5C", "F2C14E", "F4EBD9", "C8446C", "3B5BA9")])
    wide = 0.765
    disc = lambda d: spots(d, sides, wide)[0]  # noqa: E731
    ups = [(0, 0, -1), (0, 0, -1), (0, 1, 0), (0, 1, 0), (0, 1, 0), (0, 1, 0)]
    stamps = [Stamp(side, unit(up) + np.cross(side, up) * t) for side, up, t in zip(sides, ups, (0.2, -0.4, 0.5, 0, -0.2, 0.9))]
    corners = [(x * 0.14, y * 0.14) for x in (-1, 1) for y in (-1, 1)]
    holes_at = np.concatenate([one.out(corners) for one in stamps])
    holes = lambda d: spots(d, holes_at, 0.085)[0]  # noqa: E731
    globe = Globe(0.24).line(disc, 0.0, -0.06, -0.2, -0.27, step=0.22).line(holes, step=0.12)

    def height(d):
        off = disc(d)
        rim = -0.05 + 0.055 * ramp(-off, 0, 0.07) - 0.035 * ramp(-off, 0.18, 0.28)
        return rim - 0.03 * ramp(-holes(d), 0, 0.03)

    def color(d):
        off, which = spots(d, sides, wide)
        out = tones[which]
        out[off > 0] = paint(1, INK)[0]
        out[holes(d) < 0] *= 0.45
        return out

    put(p, globe.mesh(height, color, crease=42), look="gloss")
    for index, one in enumerate(stamps):
        thread = "FFF6E0" if index != 3 else "C8446C"
        places = one.out(corners)
        stitch(p, places[0], places[3], 0.021, -0.026, color=thread)
        stitch(p, places[1], places[2], 0.021, -0.012, color=thread)
    hexes = ("3FB6A8", "FF8A5C", "F2C14E", "F4EBD9", "C8446C", "3B5BA9")
    plain(p, orb(R, color=INK), *(dome(side, 0.335, tone, 0.012) for side, tone in zip(sides, hexes)), look="gloss")


@ball("candy")
def candy(p):
    band = swirl(10, 3.4)
    globe = Globe(0.2).line(band, step=0.17).line(lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.14)

    def height(d):
        return 0.012 * np.sqrt(np.clip(np.abs(band(d)) / 0.12, 0, 1)) - 0.012

    def color(d):
        near = math.pi / 2 - np.abs(latitude(d)) < 0.14
        deep = ramp(np.abs(band(d)), 0, 0.16)
        pink = mix(paint(len(d), "FF6E93"), paint(len(d), "F5336A"), deep)
        white = mix(paint(len(d), "FFE3EC"), paint(len(d), "FFFFFF"), deep)
        return np.where(((band(d) > 0) | near)[:, None], pink, white)

    put(p, globe.mesh(height, color), look="gloss")
    here = Stamp((0.7, 0.5, -0.6))
    for spot in here.out(p.random.normal(0, 0.3, (16, 2))):
        with on(p, spot, lift=0.004, turn=p.random.uniform(0, 90), look="gloss", color="FFFFFF", parts=False):
            size = p.random.uniform(0.013, 0.023)
            cube = [(x * size, y * size, z * size) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
            p.facets(cube, rot=tuple(p.random.uniform(-25, 25, 3)))
    plain(
        p,
        orb(R, color="FFFFFF"),
        *(hoop((math.cos(a), 0, math.sin(a)), 0.07, "F5336A", 0.005) for a in np.arange(3) * math.pi / 3),
        look="gloss",
    )
