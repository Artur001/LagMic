"""Hats: one prop called hat_<id> for every hat in src/shared/Catalog.luau.

A hat stands on the top of a ball of radius 0.5: its origin is that point, and beside it the ball falls away, see
under(). All of them face -Z and sit a little crooked.
"""

import math

import numpy as np
import shapely
import shapely.affinity
from golfkit import forms, frames, shading
from golfkit.props import prop
from golfkit.shading import INK
from golfkit.shapes import block, heart, limb, lump, orb, rod, wedge

from .balls.finest import Flat
from .balls.globe import plate, put, strand, turned, unit


def hat(name, tilt=(0, 0, 0), lift=0.0, size=1.0):
    """Registers a hat; `tilt` turns the whole hat around the top of the ball, `lift` keeps its brim above it."""

    def register(build):
        def worn(p):
            p.handmade = 0.004
            with p.group(at=(0, lift, 0), rot=tilt, scale=size):
                build(p)

        worn.__module__ = build.__module__
        return prop(f"hat_{name}", file="collect")(worn)

    return register


def under(reach):
    """Height of the ball at this distance from the middle of the hat."""
    return math.sqrt(max(0.25 - reach * reach, 0)) - 0.5


def bend(height, sideways, start=0.0):
    """Moves points sideways, the higher the more: a hat that leans or has a tired tip."""

    def warp(q):
        share = np.clip((q[:, 1] - start) / (height - start), 0, None) ** 2
        return q + np.outer(share, sideways)

    return warp


def bobble(p, at, radius, color="FFFDF5", triangles=170):
    """A fluffy ball of wool."""
    lumps = [lump(at, radius * 0.86)] + [
        lump(np.add(at, unit(p.random.normal(0, 1, 3)) * radius * 0.42), radius * 0.62) for _ in range(9)
    ]
    p.blob(lumps, melt=radius * 0.3, triangles=triangles, color=color, parts=[orb(radius, at)])


def coloured_star(radius, inner=0.5, points=5):
    turns = np.pi / 2 + np.arange(points * 2) * np.pi / points
    return [(math.cos(t) * r, math.sin(t) * r) for t, r in zip(turns, [radius, radius * inner] * points)]


@hat("party", (0, 0, -9))
def party(p):
    tip = bend(0.62, (0.09, -0.02, 0.0), 0.3)
    rows = [(0.275, -0.085), (0.21, 0.09), (0.145, 0.27), (0.08, 0.45), (0.025, 0.6)]
    turned(p, rows, 15, lambda i, j, half: "FFD629" if j % 5 < 2 else "FF5D8F", twist=1.0, warp=tip, look="gloss")
    turned(p, [(0.262, -0.1), (0.29, -0.1), (0.29, -0.065), (0.268, -0.06)], 15, "FFFFFF")
    bobble(p, (0.09, 0.63, 0), 0.1)
    loop = [
        (-0.275, -0.08, 0.02),
        (-0.36, -0.19, 0.03),
        (-0.42, -0.33, 0.0),
        (-0.37, -0.42, -0.03),
        (-0.33, -0.33, -0.03),
        (-0.29, -0.2, -0.02),
        (-0.27, -0.09, -0.03),
    ]
    put(p, strand(np.array(loop), 0.012, 5), color="FFFDF5")
    parts = [
        rod(0.27 - 0.0345 * k, 0.09, (0.09 * (k / 7) ** 2, -0.045 + 0.088 * k, 0), color="FF5D8F" if k % 2 == 0 else "FFD629")
        for k in range(8)
    ]
    put(p, None, parts, look="gloss", material="SmoothPlastic")


@hat("sprout", (0, 25, 6))
def sprout(p):
    turned(
        p,
        [(0.0, -0.05), (0.2, -0.075), (0.17, 0.0), (0.09, 0.035), (0.0, 0.045)],
        12,
        "8A5A3C",
        radius=lambda i, t: 1 + 0.09 * math.sin(3 * t) + 0.05 * math.sin(5 * t),
        warp=None,
    )
    stem = np.array([(0, 0.0, 0), (0.012, 0.12, 0), (0.0, 0.24, 0.01), (-0.01, 0.32, 0)])
    put(p, strand(forms.spline(stem), 0.027, 7), color="5DAE45")
    turns = np.linspace(0, 2 * math.pi, 15)[:-1]
    for side, size, high, turn in ((1, 0.4, 24, 0), (-1, 0.31, 34, 12)):
        # A leaf grows along +X from the stem, with a fold along its middle.
        outline = np.column_stack([size * (0.5 - 0.52 * np.cos(turns)), size * 0.4 * np.sin(turns) * (1 + 0.25 * np.cos(turns))])
        leaf, thick = Flat(), np.array([0, 0.028, 0])

        def bow(q, size=size):
            return np.array([q[0], abs(q[1]) * 0.42 - 0.9 * (q[0] / size - 0.45) ** 2 * size + 0.18 * size, q[1]])

        rib = [np.array([size * s, 0]) for s in np.linspace(0.0, 1.0, 5)]
        centre = [bow(q) for q in rib]
        rim = [bow(q) for q in outline]
        nearest = [centre[int(np.clip(round(q[0] / size * 4), 0, 4))] for q in rim]
        for k in range(len(rim)):
            j = (k + 1) % len(rim)
            a, b, m, n = rim[k], rim[j], nearest[k], nearest[j]
            sky, ground = m + np.array([0, 5.0, 0]), m - np.array([0, 5.0, 0])
            for corners, tones in (([m, a, b], ["4E9F38", "8CDB5C", "8CDB5C"]), ([m, b, n], ["4E9F38", "8CDB5C", "4E9F38"])):
                if np.linalg.norm(m - n) < 1e-6 and corners[2] is n:
                    continue
                leaf.fan(corners, tones, ground)
                leaf.fan([q - thick for q in corners], "4E9F38", sky)
            leaf.fan([a, b, b - thick, a - thick], "A5EA78", centre[2])
        with p.group(at=(0, 0.31, 0), rot=(0, turn + (0 if side > 0 else 180), high)):
            put(p, leaf.mesh(), [orb((size * 0.5, 0.03, size * 0.38), (size * 0.5, 0.02, 0), color="7CD04F")])
    put(p, None, [orb((0.18, 0.07, 0.17), (0, -0.02, 0), color="8A5A3C"), rod(0.03, 0.34, (0, 0.17, 0), color="5DAE45")])


@hat("beanie", (6, 0, 7))
def beanie(p):
    teal, cream = "2E8296", "FFF6E0"
    wall = [(0.355, -0.11), (0.375, 0.0), (0.35, 0.09), (0.3, 0.2), (0.21, 0.29), (0.1, 0.335), (0, 0.345)]

    def knit(i, j, half):
        if i == 1:
            return cream if half == 0 else teal
        return shading.shade(teal, 0.0 if j % 2 else -0.03)

    turned(p, wall, 22, knit, crease=50)
    turned(
        p,
        [(0.36, -0.16), (0.41, -0.14), (0.425, -0.09), (0.41, -0.035), (0.36, -0.02)],
        28,
        lambda i, j, half: "2E8296" if j % 2 else "3A97AC",
        radius=lambda i, t: 1 + 0.025 * math.cos(14 * t),
        crease=60,
    )
    bobble(p, (0.07, 0.43, 0.02), 0.155, cream, 260)
    parts = [
        orb((0.37, 0.4, 0.37), (0, -0.04, 0), color=teal, material="Fabric"),
        rod(0.415, 0.13, (0, -0.09, 0), color="3A97AC", material="Fabric"),
        rod(0.365, 0.05, (0, 0.06, 0), color=cream, material="Fabric"),
    ]
    put(p, None, parts)


@hat("cone", (3, 20, -10), 0.035)
def cone(p):
    dent = lambda q: q - np.outer(0.05 * np.exp(-((q[:, 1] - 0.42) ** 2) / 0.012) * (q[:, 2] < 0), [0, 0, -1])  # noqa: E731
    corner = 0.3
    p.box((corner * 2, 0.06, corner * 2), at=(0, -0.045, 0), color="2A2A33", bevel=0.02)
    rows = [
        (0.235, -0.02),
        (0.205, 0.06),
        (0.17, 0.16),
        (0.166, 0.17),
        (0.132, 0.275),
        (0.127, 0.285),
        (0.102, 0.36),
        (0.074, 0.44),
        (0.07, 0.45),
        (0.045, 0.53),
        (0.0, 0.535),
    ]
    tones = ["FF7A2F", "FF7A2F", "FF7A2F", "FFFFFF", "FFFFFF", "FF7A2F", "FFFFFF", "FFFFFF", "FF7A2F", "D9561A"]
    turned(p, rows, 16, lambda i, j, half: tones[i], warp=dent, look="gloss")
    parts = [
        rod(0.21, 0.17, (0, 0.06, 0), color="FF7A2F"),
        rod(0.16, 0.13, (0, 0.21, 0), color="FFFFFF"),
        rod(0.12, 0.1, (0, 0.32, 0), color="FF7A2F"),
        rod(0.09, 0.09, (0, 0.41, 0), color="FFFFFF"),
        rod(0.06, 0.09, (0, 0.49, 0), color="FF7A2F"),
    ]
    put(p, None, parts, look="gloss", material="SmoothPlastic")


@hat("chef", (4, 0, -8))
def chef(p):
    turned(p, [(0.25, -0.1), (0.262, -0.09), (0.262, 0.13), (0.24, 0.14)], 20, "F4F1EA")
    puffs = [lump((0.02, 0.33, 0), (0.24, 0.19, 0.24))]
    for i in range(5):
        turn = i * 2 * math.pi / 5 + 0.3
        puffs.append(lump((math.cos(turn) * 0.21 + 0.03, 0.3 + 0.03 * math.sin(i * 2.4), math.sin(turn) * 0.21), 0.155))
    puffs.append(lump((0.1, 0.45, 0.02), 0.17))
    p.blob(
        puffs,
        melt=0.05,
        triangles=520,
        color="FFFDF8",
        parts=[orb((0.36, 0.2, 0.36), (0.03, 0.32, 0)), orb((0.23, 0.18, 0.23), (0.09, 0.44, 0))],
    )
    with p.group(at=(0.24, 0.13, -0.13), rot=(10, 30, -16), color="C98F55"):
        put(p, strand(np.array([(0, -0.16, 0), (0, 0.12, 0)]), 0.02, 6))
        p.ball((0.055, 0.075, 0.025), at=(0, 0.17, 0), detail=2, parts=[orb((0.055, 0.08, 0.03)), rod(0.025, 0.3, (0, -0.18, 0))])
    p.ball((0.05, 0.04, 0.012), at=(-0.07, 0.03, -0.258), color="E4572E", detail=2)
    put(p, None, [rod(0.262, 0.24, (0, 0.02, 0), color="F4F1EA")])


@hat("boat", (0, 32, 5))
def boat(p):
    paper = Flat()
    bow, stern = np.array([0, 0.2, -0.44]), np.array([0, 0.2, 0.44])
    keel_a, keel_b = np.array([0, -0.06, -0.24]), np.array([0, -0.06, 0.24])
    peak = np.array([0, 0.46, 0])
    ink = Flat()
    for side in (-1, 1):
        rim, foot = np.array([side * 0.2, 0.15, 0]), np.array([side * 0.13, -0.09, 0])
        fold_a, fold_b = (bow * 0.45 + rim * 0.55), (stern * 0.45 + rim * 0.55)
        light, dark = "FFFEF8", "DDD8CC"
        inside = np.array([side * -4.0, 0, 0])
        for sheet in ([bow, keel_a, foot, rim], [stern, keel_b, foot, rim]):
            paper.fan(sheet, [light, dark, dark, light], inside)
            paper.fan(sheet, dark, -inside)
        for corners in ([peak, fold_a, rim], [peak, fold_b, rim]):
            paper.fan(corners, [light, "E9E4D8", "E9E4D8"], inside)
        # Print: a picture and lines of text, no letters.
        for end, keel in ((bow, keel_a), (stern, keel_b)):

            def on_hull(u, v, end=end, keel=keel, rim=rim, foot=foot, side=side):
                top, low = rim + (end - rim) * u, foot + (keel - foot) * u
                return low + (top - low) * v + np.array([side * 0.006, -0.002, 0])

            for row in range(4):
                v = 0.24 + row * 0.17
                reach = 0.62 if row % 2 else 0.5
                start = 0.1 if end is bow else 0.36
                if end is stern and row == 0:
                    ink.fan(
                        [on_hull(0.06, 0.24), on_hull(0.27, 0.24), on_hull(0.27, 0.82), on_hull(0.06, 0.82)], "8E93A3", inside
                    )
                ink.fan(
                    [
                        on_hull(start, v),
                        on_hull(start + reach * 0.75, v),
                        on_hull(start + reach * 0.75, v + 0.075),
                        on_hull(start, v + 0.075),
                    ],
                    "A9ABB5",
                    inside,
                )
    paper.fan([keel_a, np.array([-0.13, -0.09, 0]), keel_b, np.array([0.13, -0.09, 0])], "D5D0C4", np.array([0, 5.0, 0]))
    put(p, paper.mesh())
    put(p, ink.mesh())
    put(p, strand(np.array([(0, 0.3, 0), (0, 0.68, 0)]), 0.018, 6), [rod(0.02, 0.4, (0, 0.5, 0))], color="E3B878")
    p.ball((0.034, 0.045, 0.034), at=(0, 0.7, 0), color="E4572E", detail=1)
    flag = Flat()
    wave = [(0, 0.66, 0.02), (0.03, 0.64, 0.12), (-0.01, 0.6, 0.23), (0.02, 0.575, 0.32)]
    low = [(0, 0.46, 0.02), (0.03, 0.485, 0.12), (-0.01, 0.52, 0.23), (0.02, 0.57, 0.32)]
    for k in range(3):
        for middle in ((-5.0, 0.5, 0), (5.0, 0.5, 0)):
            flag.fan([wave[k], wave[k + 1], low[k + 1], low[k]], "4C8DFF" if k % 2 else "6BA2FF", np.array(middle))
    put(p, flag.mesh())
    wedge_ = [one for side in (0, 180) for one in _sail(side)]
    put(
        p,
        None,
        [
            block((0.24, 0.17, 0.5), (0, 0.02, 0), color="F2EFE6"),
            *_tips(),
            *wedge_,
            block((0.02, 0.15, 0.26), (0, 0.57, 0.14), color="4C8DFF"),
            block((0.25, 0.05, 0.3), (0, 0.03, 0), color="A9ABB5"),
        ],
    )


def _tips():
    """Bow and stern of the boat as wedges."""
    return [
        wedge((0.24, 0.17, 0.2), (0, 0.02, -0.35), (180, 180, 0), color="FFFEF8"),
        wedge((0.24, 0.17, 0.2), (0, 0.02, 0.35), (180, 0, 0), color="FFFEF8"),
    ]


def _sail(turn):
    side = 1 if turn == 0 else -1
    return [wedge((0.1, 0.3, 0.22), (0, 0.25, -0.11 * side), (0, turn, 0), color="FFFEF8")]


@hat("propeller", (5, 0, -7), 0.035)
def propeller(p):
    tones = ["FF5D5D", "FFD629", "4C8DFF", "5CC95A"]
    dome = [(0.375, -0.13), (0.37, -0.02), (0.325, 0.1), (0.235, 0.19), (0.12, 0.235), (0.0, 0.245)]
    turned(p, dome, 20, lambda i, j, half: tones[(j // 5) % 4], crease=50, look="gloss")
    turned(p, [(0.37, -0.15), (0.39, -0.14), (0.39, -0.09), (0.37, -0.085)], 20, "3B5BA9", look="gloss")
    turns = np.linspace(math.radians(200), math.radians(340), 13)
    brim = Flat()
    inner = [np.array([math.cos(t) * 0.375, -0.115, math.sin(t) * 0.375]) for t in turns]
    outer = [
        np.array(
            [
                math.cos(t) * (0.375 + 0.19 * math.sin((t - turns[0]) / (turns[-1] - turns[0]) * math.pi) ** 0.6),
                -0.13 - 0.03 * abs(math.cos(t)),
                math.sin(t) * (0.375 + 0.19 * math.sin((t - turns[0]) / (turns[-1] - turns[0]) * math.pi) ** 0.6),
            ]
        )
        for t in turns
    ]
    for k in range(12):
        brim.fan([inner[k], inner[k + 1], outer[k + 1], outer[k]], "3B5BA9", np.array([0, -5.0, 0]))
        brim.fan(
            [inner[k] - (0, 0.03, 0), inner[k + 1] - (0, 0.03, 0), outer[k + 1] - (0, 0.03, 0), outer[k] - (0, 0.03, 0)],
            "2C4683",
            np.array([0, 5.0, 0]),
        )
        brim.fan([outer[k], outer[k + 1], outer[k + 1] - (0, 0.03, 0), outer[k] - (0, 0.03, 0)], "5478D6")
    put(p, brim.mesh(), look="gloss")
    put(
        p,
        strand(np.array([(0, 0.2, 0), (0, 0.36, 0)]), 0.022, 8),
        [rod(0.025, 0.16, (0, 0.29, 0))],
        look="metallic",
        color="C9D2E0",
    )
    turn = p.decor("Spin", (0, 0.37, 0), (0, 1, 0), period=1.1)
    for side in (0, 180):
        with p.group(at=(0, 0.375, 0), rot=(0, side, 0)):
            p.box(
                (0.3, 0.025, 0.12),
                at=(0.175, 0, 0),
                rot=(24, 0, 0),
                bevel=0.012,
                color="FFD629",
                look="gloss",
                decor=turn,
                parts=[block((0.3, 0.04, 0.12))],
            )
    p.ball((0.045, 0.045, 0.045), at=(0, 0.38, 0), detail=2, color="FF5D5D", look="gloss", decor=turn)
    parts = [
        orb((0.375, 0.36, 0.375), (0, -0.115, 0), color="FF5D5D"),
        rod(0.388, 0.06, (0, -0.12, 0), color="3B5BA9"),
        orb((0.27, 0.025, 0.2), (0, -0.13, -0.38), color="3B5BA9"),
    ]
    parts += [orb((0.13, 0.32, 0.379), (0, -0.075, 0), color="FFD629"), orb((0.379, 0.32, 0.13), (0, -0.077, 0), color="4C8DFF")]
    put(p, None, parts, look="gloss", material="SmoothPlastic")


@hat("tophat", (4, 0, -10), 0.045)
def tophat(p):
    velvet, warp = "2B2B3A", bend(0.55, (0.05, 0, 0))
    turned(
        p,
        [(0.21, -0.08), (0.225, 0.12), (0.222, 0.28), (0.25, 0.43), (0.272, 0.475), (0.262, 0.495), (0.0, 0.5)],
        20,
        lambda i, j, h: "3A394D" if i > 4 else velvet,
        warp=warp,
    )
    brim = lambda i, t: 1 + 0.03 * math.cos(2 * t)  # noqa: E731
    curl = lambda i, t: 0.055 * math.cos(t) ** 2 if i in (2, 3) else 0.0  # noqa: E731
    turned(
        p,
        [(0.2, -0.05), (0.3, -0.1), (0.39, -0.115), (0.395, -0.08), (0.3, -0.06), (0.2, -0.01)],
        24,
        lambda i, j, h: velvet if i < 2 else "44435A",
        radius=brim,
        lift=curl,
    )
    turned(p, [(0.225, -0.03), (0.238, -0.02), (0.24, 0.1), (0.225, 0.105)], 20, "D8486F", warp=warp)
    with p.group(at=(0.0, 0.04, -0.235), look="metallic", color="FFC83D"):
        for x, y, w, h in ((0, 0.055, 0.15, 0.025), (0, -0.055, 0.15, 0.025), (-0.063, 0, 0.025, 0.11), (0.063, 0, 0.025, 0.11)):
            p.box((w, h, 0.03), at=(x, y, 0), bevel=0.006, parts=False)
        put(p, None, [block((0.15, 0.13, 0.03))])
    with p.group(at=(-0.17, 0.2, -0.2), rot=(6, 38, 16)):
        p.box((0.17, 0.25, 0.018), bevel=0.006, color="FFFDF8", parts=[block((0.17, 0.25, 0.025))])
        plate(
            p,
            shapely.simplify(heart(0.055), 0.004),
            0.008,
            at=(0, 0.02, -0.007),
            rot=(-90, 0, 0),
            color="E8304F",
            parts=[rod(0.045, 0.012)],
        )
    parts = [
        rod(0.225, 0.4, (0.01, 0.12, 0), color=velvet, material="Fabric"),
        rod(0.26, 0.2, (0.03, 0.4, 0), color=velvet, material="Fabric"),
        rod(0.24, 0.13, (0.005, 0.04, 0), color="D8486F"),
        rod(0.395, 0.04, (0, -0.085, 0), color=velvet, material="Fabric"),
    ]
    put(p, None, parts)


@hat("umbrella", (0, 15, -17))
def umbrella(p):
    tones = ["FF9A3D", "FF5D8F"]
    canopy = [(0.43, 0.4), (0.31, 0.515), (0.17, 0.605), (0.0, 0.66)]
    pleat = lambda i, t: 1 - 0.045 * (3 - i) / 3 * (1 - abs(math.cos(4 * t)))  # noqa: E731
    turned(p, canopy, 16, lambda i, j, h: tones[(j // 2) % 2], radius=pleat, crease=14)
    turned(
        p,
        [(0.0, 0.64), (0.16, 0.585), (0.3, 0.495), (0.42, 0.395)],
        16,
        lambda i, j, h: "E9B77E" if (j + 1) // 2 % 2 else "D9A066",
        radius=lambda i, t: pleat(3 - i, t),
        crease=14,
    )
    dots = Flat()
    for i in range(8):
        turn = (i + 0.5) * math.pi / 4
        way, side = np.array([math.cos(turn), 0, math.sin(turn)]), np.array([-math.sin(turn), 0, math.cos(turn)])
        down = unit(way * 0.12 + np.array([0, -0.115, 0]))
        spot = way * 0.355 + np.array([0, 0.485, 0])
        dots.fan(
            [spot + side * math.cos(a) * 0.042 + down * math.sin(a) * 0.042 for a in np.arange(8) * math.pi / 4],
            "FFFFFF",
            np.array([0, 0.2, 0]),
        )
    put(p, dots.mesh())
    put(p, strand(np.array([(0, -0.02, 0), (0, 0.74, 0)]), 0.02, 6), [rod(0.022, 0.76, (0, 0.36, 0))], color="E3B878")
    p.ball((0.105, 0.1, 0.105), at=(0.06, 0.055, -0.04), color="D9203F", look="gloss", detail=3)
    put(
        p,
        strand(forms.spline(np.array([(0.06, 0.14, -0.04), (0.12, 0.23, -0.07), (0.2, 0.27, -0.06)])), 0.012, 5),
        color="5C8F3A",
    )
    put(
        p,
        None,
        [
            orb((0.42, 0.21, 0.42), (0, 0.44, 0), color="FF5D8F"),
            orb((0.424, 0.213, 0.2), (0, 0.44, 0), color="FF9A3D"),  # wide stripes over the top
            orb((0.2, 0.213, 0.424), (0, 0.44, 0), color="FF9A3D"),
            rod(0.43, 0.03, (0, 0.43, 0), color="FFF3E0"),
        ],
    )


@hat("duck", (0, 0, 4))
def duck(p):
    yellow = "FFD629"
    body = [
        lump((0, 0.1, 0.05), (0.27, 0.19, 0.33)),
        limb((0, 0.16, 0.28), (0, 0.29, 0.43), 0.11, 0.035),
        limb((0, 0.15, -0.1), (0, 0.3, -0.12), 0.15),
    ]
    p.blob(
        body,
        melt=0.12,
        triangles=300,
        color=yellow,
        look="gloss",
        parts=[orb((0.27, 0.2, 0.34), (0, 0.09, 0.05)), orb((0.09, 0.09, 0.14), (0, 0.23, 0.36), (30, 0, 0))],
    )
    p.ball((0.195, 0.19, 0.19), at=(0, 0.46, -0.12), color=yellow, look="gloss", detail=4)
    for _ in p.mirror("x"):
        p.ball((0.065, 0.12, 0.17), at=(0.25, 0.14, 0.07), rot=(18, 6, 10), color="FFC21A", look="gloss", detail=2)
        p.ball((0.034, 0.042, 0.02), at=(0.085, 0.51, -0.29), rot=(0, 24, 0), color=INK, look="gloss", detail=2)
    p.ball((0.11, 0.034, 0.1), at=(0, 0.435, -0.31), rot=(8, 0, 0), color="FF8A2F", look="gloss", detail=2)
    p.ball((0.085, 0.026, 0.075), at=(0, 0.398, -0.295), rot=(-12, 0, 0), color="E86F18", look="gloss", detail=2, parts=False)
    turned(
        p,
        [(0.15, 0.32), (0.235, 0.235), (0.245, 0.25), (0.16, 0.345)],
        18,
        lambda i, j, h: "FF5D5D" if (j // 3) % 2 else "FFFFFF",
        at=(0, 0.0, -0.11),
        parts=[rod(0.225, 0.05, (0, 0.27, 0), color="FFFFFF"), rod(0.19, 0.04, (0, 0.31, 0), color="FF5D5D")],
    )


@hat("birdie", (0, 0, 5))
def birdie(p):
    browns = ["8A5A3C", "A8754B", "6E452C", "B98A5C"]
    for i in range(13):
        start, sweep = p.random.uniform(0, 6.28), p.random.uniform(1.5, 2.6)
        reach, high = 0.33 + 0.035 * math.cos(i * 2.2), -0.07 + 0.155 * (i % 4) / 3
        turns = np.linspace(start, start + sweep, 6)
        wave = high + 0.03 * np.sin(np.linspace(0, 3, 6) + i)
        path = np.column_stack([np.cos(turns) * reach, wave, np.sin(turns) * reach])
        put(p, strand(path, 0.035, 4), color="FF7FB0" if i == 0 else browns[i % 4])
    turned(p, [(0.33, -0.12), (0.36, 0.0), (0.33, 0.1), (0.24, 0.04), (0.0, 0.01)], 14, "7A4C32")
    p.blob(
        [lump((0.07, 0.2, 0.02), (0.17, 0.17, 0.18)), lump((0.07, 0.36, -0.03), 0.135)],
        melt=0.08,
        triangles=200,
        color="6EC5FF",
        parts=[orb((0.17, 0.18, 0.18), (0.07, 0.18, 0.02)), orb(0.14, (0.07, 0.36, -0.03))],
    )
    p.ball((0.11, 0.1, 0.05), at=(0.07, 0.18, -0.13), color="FFF6E0", detail=2, parts=False)
    with p.group(at=(0.07, 0.36, -0.15), color="FFD629", look="gloss"):
        for angle, wide, long, stand in ((28, 0.05, 0.12, [orb((0.05, 0.025, 0.07))]), (-22, 0.045, 0.1, False)):
            with p.group(rot=(angle, 0, 0)):
                turned(p, [(wide, 0.0), (0.0, long)], 7, "FFD629", rot=(-90, 0, 0), crease=70, parts=stand)
    for side in (-1, 1):
        p.ball(0.027, at=(0.07 + side * 0.075, 0.405, -0.13), color=INK, look="gloss", detail=1)
    for x, z in ((-0.13, -0.12), (-0.15, 0.09)):
        p.ball((0.075, 0.095, 0.075), at=(x, 0.11, z), rot=(10, 0, 14), color="FFFDF5", detail=2)
    for a, b in ((-0.4, 0.1), (0.3, 0.3), (0.0, -0.4), (0.75, -0.2)):
        p.ball(
            (0.018, 0.018, 0.008), at=(-0.13 + 0.07 * a, 0.12 + 0.075 * b, -0.12 - 0.066), color="C9C3D0", detail=1, parts=False
        )
    put(
        p,
        None,
        [
            rod(0.36, 0.16, (0, -0.03, 0), color="8A5A3C", material="Wood"),
            rod(0.31, 0.05, (0, 0.05, 0), color="A8754B", material="Wood"),
        ],
    )


@hat("flower", (3, 10, 7))
def flower(p):
    def droop(reach):
        return lambda q: (
            q
            + np.column_stack([np.zeros(len(q)), [under(min(math.hypot(x, z), 0.47)) * reach for x, _, z in q], np.zeros(len(q))])
        )

    turns = np.linspace(0, 2 * math.pi, 13)[:-1]
    for i in range(9):
        long = 0.34 + 0.035 * math.sin(i * 2.7)
        petal = np.column_stack([np.sin(turns) * 0.105 * (1 - 0.3 * np.cos(turns)), 0.1 + long * (0.5 - 0.5 * np.cos(turns))])
        petal = shapely.affinity.rotate(shapely.Polygon(petal), i * 40 + 5 * math.sin(i * 1.9), origin=(0, 0))
        middle = math.radians(i * 40 + 5 * math.sin(i * 1.9))
        parts = [orb((0.105, 0.03, 0.18), (math.sin(middle) * 0.27, -0.045, -math.cos(middle) * 0.27), (-24, -i * 40, 0))]
        plate(
            p,
            petal,
            0.045,
            at=(0, 0.02 + 0.008 * (i % 2), 0),
            warp=droop(0.75),
            chamfer=0.6,
            color="FFFDF5" if i % 2 else "E8DECB",
            parts=parts,
        )
    turned(p, [(0.15, 0.03), (0.155, 0.075), (0.12, 0.125), (0.09, 0.115), (0.0, 0.125)], 16, "FFCA3A", look="gloss", parts=False)
    for x, z in ((-0.035, -0.035), (0.035, -0.035), (-0.035, 0.035), (0.035, 0.035)):
        p.ball((0.018, 0.008, 0.018), at=(x, 0.122, z), color="B9761C", detail=1, parts=False)
    leaf = [(0, 0.1), (0.1, 0.25), (0.08, 0.42), (0, 0.55), (-0.08, 0.42), (-0.1, 0.25)]
    plate(
        p,
        shapely.affinity.rotate(shapely.Polygon(leaf), -65, origin=(0, 0)),
        0.03,
        at=(0, -0.03, 0),
        warp=droop(0.8),
        color="4E9A3B",
    )
    put(p, None, [orb((0.15, 0.075, 0.15), (0, 0.04, 0), color="FFCA3A")], look="gloss", material="SmoothPlastic")


@hat("pirate", (0, 0, -6), 0.02, 0.86)
def pirate(p):
    navy = "1E3A5F"
    turned(p, [(0.24, -0.09), (0.25, 0.08), (0.225, 0.2), (0.13, 0.27), (0.0, 0.285)], 18, "2A4A75", crease=50)

    def corner(t):
        """1 at the three corners, 0 between them. One flat side looks to the front."""
        return (0.5 + 0.5 * math.cos(3 * (t - math.pi / 2))) ** 1.4

    reach = [0.23, 0.33, 0.35, 0.36, 0.335, 0.3, 0.2]
    high = [-0.075, -0.07, 0.08, 0.27, 0.27, 0.0, 0.01]

    def edge(i, t):
        c = corner(t)
        out = [0.24, 0.42, 0.55, 0.62, 0.6, 0.4, 0.2][i]
        return (reach[i] * (1 - c) + out * c) / reach[i]

    def fold(i, t):
        c = corner(t)
        return c * ([0, -0.05, -0.12, -0.24, -0.23, -0.02, 0][i])

    turned(
        p,
        list(zip(reach, high)),
        30,
        lambda i, j, h: "FFC83D" if i == 3 else navy if i < 3 else "16304F",
        radius=edge,
        lift=fold,
        crease=40,
    )
    rim = []
    for t in np.linspace(0, 2 * math.pi, 31)[:-1]:
        r = (reach[3] + reach[4]) / 2 * (edge(3, t) + edge(4, t)) / 2
        rim.append((math.cos(t) * r, 0.27 + fold(3, t), math.sin(t) * r))
    put(p, strand(np.array(rim), 0.026, 5, closed=True), look="metallic", color="FFC83D")
    with p.group(at=(0, 0.1, -0.35), rot=(4, 0, 0), look="metallic", color="FFC83D"):
        for side in (-1, 1):
            with p.group(rot=(0, 0, side * 42)):
                put(p, strand(np.array([(0, -0.15, -0.012), (0, 0.13, -0.012)]), 0.014, 5), [block((0.03, 0.3, 0.03))])
                p.box((0.07, 0.035, 0.03), at=(0.025 * side, -0.15, -0.012), bevel=0.008, parts=False)
        p.ball((0.075, 0.075, 0.04), at=(0, 0.0, -0.03), detail=3, color="FFE08A")
    feather = np.array([(0.24, 0.12, 0.12), (0.31, 0.36, 0.16), (0.3, 0.56, 0.2), (0.17, 0.68, 0.26)])
    put(
        p,
        strand(
            forms.spline(feather),
            np.interp(np.linspace(0, 1, len(forms.spline(feather))), [0, 0.35, 0.8, 1], [0.02, 0.065, 0.055, 0.01]),
            6,
        ),
        [orb((0.05, 0.25, 0.08), (0.29, 0.42, 0.18), (12, 0, 10))],
        color="FF6B5A",
    )
    parts = [orb((0.26, 0.28, 0.26), (0, 0.0, 0), color="2A4A75")]
    for z in (-0.27, 0.2):
        parts += [
            orb((0.5, 0.24, 0.045), (0, 0.06, z * 0.98), color="FFC83D"),
            orb((0.46, 0.205, 0.06), (0, 0.055, z), color=navy),
        ]
    put(p, None, parts)


@hat("antenna", (4, 0, 0))
def antenna(p):
    band = [(math.sin(a) * 0.525, math.cos(a) * 0.525 - 0.5, 0) for a in np.radians(np.linspace(-72, 72, 13))]
    put(
        p,
        strand(np.array(band), 0.04, 8),
        [rod(0.04, 0.32, (side * 0.17, -0.015, 0), (0, 0, side * -70)) for side in (-1, 1)],
        look="metallic",
        color="C9D2F0",
    )
    for side in (-1, 1):
        with p.group(at=(side * 0.24, -0.05, 0), rot=(0, 0, side * -22)):
            turns = np.linspace(0, 2 * math.pi * 4, 33)
            reach = 0.062 * np.clip(np.minimum(turns, turns[-1] - turns) / 1.5, 0.15, 1)
            coil = np.column_stack([np.cos(turns) * reach, 0.01 + turns / turns[-1] * 0.42, np.sin(turns) * reach])
            put(p, strand(coil, 0.019, 5), [rod(0.03, 0.42, (0, 0.21, 0))], look="metallic", color="C9D2F0")
            p.ball(0.115, at=(0, 0.52, 0), look="neon", color="B6FF4A", detail=3)
    with p.group(at=(0, 0.06, -0.02), rot=(-38, 0, 0)):
        turned(
            p,
            [(0.0, 0.0), (0.09, 0.02), (0.15, 0.075), (0.15, 0.09), (0.085, 0.045), (0.0, 0.03)],
            14,
            lambda i, j, h: "8F9CC4" if i < 2 else "F0F4FF",
            parts=[orb((0.15, 0.045, 0.15), (0, 0.05, 0), color="F0F4FF")],
        )
        put(p, strand(np.array([(0, 0.02, 0), (0, 0.13, 0)]), 0.012, 5), color="8F9CC4")
        p.ball(0.032, at=(0, 0.15, 0), look="neon", color="FF4B4B", detail=1)


@hat("halo", (0, 0, 0))
def halo(p):
    with p.group(at=(0, 0.56, 0.0), rot=(-14, 0, 9)):
        turned(
            p,
            [(0.35, 0.0), (0.33, 0.042), (0.28, 0.042), (0.26, 0.0), (0.28, -0.042), (0.33, -0.042), (0.35, 0.0)],
            24,
            lambda i, j, h: "FFCF33" if i not in (1, 2) else "FFE680",
            look="neon",
            crease=80,
        )
        put(p, None, [_chord(k, 8, 0.305) for k in range(8)], look="neon", color="FFD84A")
    wire = forms.spline(np.array([(0, -0.02, 0.1), (0.02, 0.16, 0.2), (-0.01, 0.38, 0.34), (0.0, 0.56, 0.33)]))
    put(p, strand(wire, 0.017, 6), [rod(0.02, 0.6, (0, 0.27, 0.26), (22, 0, 0))], look="metallic", color="D9DEEA")
    outline = [
        (0, -0.09),
        (0.12, -0.13),
        (0.17, -0.07),
        (0.25, -0.06),
        (0.27, 0.01),
        (0.36, 0.06),
        (0.36, 0.17),
        (0.2, 0.15),
        (0.05, 0.06),
    ]
    for side in (-1, 1):
        wing = shapely.affinity.scale(shapely.Polygon(outline), -side, 1, origin=(0, 0))
        with p.group(at=(side * 0.05, 0.07, 0.11), rot=(-72, side * -22, 0)):
            p.prism(
                wing,
                0.04,
                rot=(90, 0, 0),
                bevel=0.012,
                color="FFFFFF",
                parts=[orb((0.18, 0.03, 0.08), (side * 0.18, 0.01, -0.03), (0, side * 24, 0))],
            )
    turned(p, [(0.0, -0.06), (0.13, -0.05), (0.11, 0.0), (0.05, 0.03), (0.0, 0.035)], 12, "FFFFFF", at=(0, 0, 0.09))


def _chord(k, count, radius):
    """One straight piece of a ring of parts."""
    turn = 2 * math.pi * (k + 0.5) / count
    long = 2 * radius * math.tan(math.pi / count) + 0.05
    return block((long, 0.075, 0.075), (math.sin(turn) * radius, 0, math.cos(turn) * radius), (0, math.degrees(turn), 0))


@hat("wizard", (2, 0, -5), 0.08, 0.84)
def wizard(p):
    violet = "6A44A3"
    spine = forms.spline(
        np.array(
            [
                (0, -0.08, 0),
                (0.0, 0.16, 0),
                (0.03, 0.34, 0.01),
                (0.12, 0.52, 0.02),
                (0.18, 0.68, 0.0),
                (0.17, 0.81, -0.03),
                (0.05, 0.9, -0.07),
            ]
        )
    )
    share = np.linspace(0, 1, len(spine))
    put(p, strand(spine, np.interp(share, [0, 0.2, 0.45, 0.7, 1], [0.285, 0.215, 0.135, 0.075, 0.015]), 14), color=violet)
    wave = lambda i, t: [0, 0.01, 0.035, 0.03, 0.01, 0][i] * math.sin(3 * t + 0.6)  # noqa: E731
    turned(
        p,
        [(0.26, -0.06), (0.36, -0.13), (0.455, -0.165), (0.46, -0.14), (0.36, -0.1), (0.24, -0.01)],
        24,
        lambda i, j, h: "4E3080" if i < 2 else violet,
        lift=wave,
    )
    turned(
        p,
        [(0.262, -0.045), (0.3, -0.03), (0.3, 0.005), (0.255, 0.025)],
        18,
        lambda i, j, h: "E9C27A" if (j + i + h) % 2 else "C99A4E",
    )
    for high, turn, size, spin in (
        (0.15, -95, 0.1, 10),
        (0.24, -150, 0.065, -15),
        (0.2, -35, 0.06, 20),
        (0.4, -80, 0.06, 0),
        (0.17, 85, 0.1, 0),
        (0.3, 130, 0.06, 0),
    ):
        number = int(np.argmin(np.abs(spine[: len(spine) // 2 + 4, 1] - high)))
        way = np.array([math.cos(math.radians(turn)), 0.25, math.sin(math.radians(turn))])
        reach = np.interp(share[number], [0, 0.2, 0.45, 0.7, 1], [0.285, 0.215, 0.135, 0.075, 0.015])
        with p.group(at=tuple(spine[number] + way * reach * 0.97), rot=_facing(way)):
            sign = shapely.Polygon(coloured_star(size))
            if turn == 85:  # the moon among the stars
                sign = (
                    shapely.Point(0, 0).buffer(0.09, quad_segs=3).difference(shapely.Point(0.05, 0.02).buffer(0.075, quad_segs=3))
                )
            plate(p, shapely.affinity.rotate(sign, spin, origin=(0, 0)), 0.03, color="FFD629")
    with p.group(at=(0.235, -0.06, -0.225), rot=(0, 0, -8), look="neon"):
        turned(
            p,
            [(0.0, -0.075), (0.045, -0.07), (0.055, -0.02), (0.02, 0.02), (0.02, 0.05), (0.0, 0.05)],
            9,
            "6BFF7A",
            look="neon",
            parts=[orb(0.055, (0, -0.03, 0), color="6BFF7A")],
        )
        p.box((0.045, 0.03, 0.045), at=(0, 0.06, 0), bevel=0.008, color="B98A5C", look="painted", parts=False)
    parts = [
        rod(0.45, 0.035, (0, -0.13, 0), color=violet, material="Fabric"),
        rod(0.27, 0.17, (0, 0.0, 0), color=violet, material="Fabric"),
        rod(0.21, 0.17, (0.01, 0.15, 0), color=violet, material="Fabric"),
        rod(0.145, 0.18, (0.06, 0.32, 0.01), (0, 0, -20), color=violet, material="Fabric"),
        rod(0.09, 0.22, (0.16, 0.48, 0.02), (0, 0, -30), color=violet, material="Fabric"),
        orb((0.13, 0.05, 0.05), (0.13, 0.63, -0.02), (0, 0, -25), color=violet, material="Fabric"),
        rod(0.285, 0.045, (0, -0.045, 0), color="E9C27A"),
        orb((0.075, 0.075, 0.02), (0.02, 0.14, -0.215), color="FFD629"),
    ]
    put(p, None, parts)


def _facing(way):
    """Angles that turn a thing lying face up so that it faces `way`, its top still up."""
    way = unit(way)
    right = unit(np.cross([0, 1, 0], way))
    top = np.cross(way, right)
    return frames.angles(
        np.column_stack([-right, way, -top])
        if np.linalg.det(np.column_stack([-right, way, -top])) > 0
        else np.column_stack([right, way, -top])
    )


@hat("crown", (4, 0, -8))
def crown(p):
    points, columns = 5, 20

    def top(i, t):
        if i not in (2, 3):
            return 0.0
        return 0.17 * abs(((t * points / (2 * math.pi)) % 1) - 0.5) * 2

    # The front (-Z, a quarter turn back) gets a point.
    turned(
        p,
        [(0.33, -0.12), (0.345, 0.06), (0.385, 0.21), (0.355, 0.21), (0.31, 0.02)],
        columns,
        lambda i, j, h: "FFC83D" if i < 2 else "FFE08A" if i == 2 else "D9952A",
        lift=lambda i, t: top(i, t + math.pi / 2),
        look="metallic",
    )
    for i in range(points):
        turn = -math.pi / 2 + i * 2 * math.pi / points
        way = np.array([math.cos(turn), 0, math.sin(turn)])
        p.ball(
            0.05,
            at=tuple(way * 0.375 + (0, 0.4, 0)),
            look="metallic",
            color="FFE08A",
            detail=2,
            parts=[orb((0.08, 0.14, 0.05), (0, -0.19, 0), (0, 90 - math.degrees(turn), 0))],
        )
        tone = ("F0284A", "2F7BFF", "24C26A", "24C26A", "2F7BFF")[i]
        with p.group(at=tuple(way * 0.352 + (0, 0.1, 0)), rot=_facing(way + np.array([0, -0.12, 0]))):
            turned(p, [(0.075, -0.01), (0.07, 0.022), (0.055, 0.022)], 10, "FFE9A8", look="metallic")
            turned(
                p,
                [(0.058, 0.01), (0.056, 0.03), (0.03, 0.05), (0.0, 0.052)],
                8,
                tone,
                look="gloss",
                crease=20,
                parts=[orb((0.06, 0.04, 0.06), color=tone)] if i in (0, 1) else False,
            )
    turned(
        p,
        [(0.33, 0.02), (0.31, 0.12), (0.2, 0.2), (0.0, 0.225)],
        16,
        "C4203C",
        radius=lambda i, t: 1 + 0.03 * math.cos(4 * t),
        crease=60,
    )
    turned(
        p,
        [(0.33, -0.17), (0.4, -0.16), (0.42, -0.105), (0.39, -0.055), (0.33, -0.05)],
        22,
        "FFFFFF",
        radius=lambda i, t: 1 + 0.018 * math.sin(11 * t),
        crease=70,
    )
    for i in range(9):
        turn = (i + 0.5) * 2 * math.pi / 9 - math.pi / 2
        p.ball(
            (0.028, 0.034, 0.02),
            at=(math.cos(turn) * 0.413, -0.105, math.sin(turn) * 0.413),
            rot=(0, 90 - math.degrees(turn), 0),
            color=INK,
            detail=1,
            parts=False,
        )
    put(p, None, [rod(0.36, 0.3, (0, 0.03, 0), color="FFC83D")], look="metallic")
    put(p, None, [rod(0.41, 0.1, (0, -0.11, 0), color="FFFFFF"), orb((0.33, 0.12, 0.33), (0, 0.16, 0), color="C4203C")])


@hat("carousel", (0, 0, -4), 0.02, 0.9)
def carousel(p):
    pink, cream, gold = "FF8AC4", "FFFDF5", "FFC83D"
    turned(
        p,
        [(0.3, -0.13), (0.4, -0.1), (0.4, -0.03), (0.37, 0.0), (0.0, 0.005)],
        20,
        lambda i, j, h: gold if i < 3 else "FFE7B0",
        look="gloss",
    )
    put(p, strand(np.array([(0, 0.0, 0), (0, 0.5, 0)]), 0.045, 8), [rod(0.045, 0.5, (0, 0.24, 0))], look="metallic", color=gold)
    turn = p.decor("Spin", (0, 0, 0), (0, 1, 0), period=9)
    with p.group(decor=turn):
        turned(
            p,
            [(0.44, 0.42), (0.44, 0.475), (0.3, 0.575), (0.12, 0.69), (0.0, 0.75)],
            24,
            lambda i, j, h: pink if (j // 2) % 2 else cream,
            lift=lambda i, t: -0.045 * abs(math.cos(6 * t)) if i == 0 else 0.0,
        )
        turned(p, [(0.43, 0.47), (0.0, 0.5)], 12, "E873AE")
        with p.group(at=(0, 0.79, 0), rot=(-90, 0, 0)):
            p.prism(coloured_star(0.11), 0.05, axis="y", bevel=0.012, look="metallic", color=gold, parts=False)
        tones = ("FFFFFF", "9BE8C8", "CDB2F5")
        for i in range(3):
            with p.group(rot=(0, i * 120, 0)), p.group(at=(0.275, 0.03 * (i - 1), 0)):
                put(p, strand(np.array([(0, 0.0, 0), (0, 0.45, 0)]), 0.014, 5), look="metallic", color=gold)
                horse(p, tones[i])
        put(
            p,
            None,
            [
                rod(0.44, 0.06, (0, 0.46, 0), color=pink),
                rod(0.33, 0.07, (0, 0.52, 0), color=cream),
                rod(0.21, 0.07, (0, 0.585, 0), color=pink),
                rod(0.1, 0.08, (0, 0.65, 0), color=cream),
            ],
        )
    put(p, None, [rod(0.4, 0.1, (0, -0.06, 0), color=gold)], look="gloss", material="SmoothPlastic")


def horse(p, color):
    """A tiny jumping horse that looks along +Z, 0.3 long."""
    p.ball((0.05, 0.058, 0.1), at=(0, 0.2, 0), color=color, detail=2, parts=[orb((0.055, 0.075, 0.12))])
    for start, end, r in (((0, 0.22, 0.07), (0, 0.32, 0.12), 0.034), ((0, 0.325, 0.115), (0, 0.285, 0.185), 0.03)):
        put(p, strand(np.array([start, end]), r, 6), color=color)
    for x, z, forward in ((-0.03, 0.07, 0.05), (0.03, 0.07, 0.07), (-0.03, -0.07, -0.05), (0.03, -0.07, -0.03)):
        put(p, strand(np.array([(x, 0.17, z), (x, 0.085, z + forward)]), 0.018, 4), color=color)
    p.box((0.075, 0.03, 0.07), at=(0, 0.255, -0.01), color="E8465A", bevel=0.008, parts=False)
    put(p, strand(np.array([(0, 0.34, 0.09), (0, 0.24, 0.035)]), 0.022, 4), color="FFC83D")
    put(p, strand(np.array([(0, 0.23, -0.09), (0, 0.14, -0.15)]), 0.02, 4), color="FFC83D")
