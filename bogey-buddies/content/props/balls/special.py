"""Special balls: what a player saves up for in the first weeks."""

import math

import numpy as np
import shapely
import shapely.affinity
from golfkit import forms, shading
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, heart, orb, star

from .globe import (
    Globe,
    R,
    Stamp,
    away,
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
    welded,
)
from .simple import DOWN, UP, _oval, ball, swirl

AHEAD = np.array([0, 0, -1.0])


def _rgb(*colors):
    return np.array([shading.rgb(c) for c in colors])


def closed_eye(stamp, x, y, size=0.2, width=0.055, smile=True):
    """An eye that is shut: a bow, open upwards when it smiles in its sleep."""
    bow = [
        (x + size * s, y + (0.3 if smile else -0.3) * size * (1 - s * s) * (-1 if smile else 1) * -1)
        for s in np.linspace(-0.6, 0.6, 7)
    ]
    return stamp.line(bow, width)


@ball("ladybird")
def ladybird(p):
    face = Stamp((0, 0.12, -1))
    head = lambda d: away(d, face.centre) - 0.78  # noqa: E731
    belly = lambda d: away(d, (0, -1, 0.15)) - 0.72  # noqa: E731
    dots = np.array(
        [
            (0, 0.95, -0.36),
            (0.8, 0.62, -0.25),
            (-0.8, 0.62, -0.25),
            (0.55, 0.62, 0.62),
            (-0.55, 0.62, 0.62),
            (0.92, -0.05, 0.5),
            (-0.92, -0.05, 0.5),
        ]
    )
    dot = lambda d: spots(d, dots, [0.27, 0.24, 0.24, 0.25, 0.25, 0.23, 0.23])[0]  # noqa: E731
    back = lambda d: np.where((head(d) < 0) | (belly(d) < 0), 5, np.where((d[:, 1] > 0) | (d[:, 2] > 0), d[:, 0], 5))  # noqa: E731
    cheeks = either(
        face.inside(shapely.affinity.translate(_oval(0.2, 0.24), 0.44, 0.02)),
        face.inside(shapely.affinity.translate(_oval(0.2, 0.24), -0.44, 0.02)),
    )
    eyes = either(closed_eye(face, 0.44, 0.03, 0.22, 0.065), closed_eye(face, -0.44, 0.03, 0.22, 0.065))
    mouth = face.line([(-0.12, -0.2), (0, -0.27), (0.12, -0.2)], 0.055)
    blush = either(*(face.inside(shapely.affinity.translate(_oval(0.08, 0.06), x, -0.3)) for x in (-0.42, 0.42)))
    globe = Globe(0.21).line(head, 0, 0.05).line(belly, -0.04, 0).line(dot).line(back, -0.05, 0, 0.05, step=0.18)
    globe.line(cheeks).line(eyes).line(mouth).line(blush)

    def height(d):
        wings = -0.03 * np.maximum(1 - np.abs(back(d)) / 0.05, 0)
        skin = np.minimum(head(d), belly(d))
        return np.where(skin < 0, -0.028, wings - 0.028 * (1 - ramp(skin, 0, 0.05))) + np.where(cheeks(d) < 0, 0.008, 0)

    def color(d):
        tones = mix(paint(len(d), "D92B2F"), paint(len(d), "FF4A3D"), ramp(d[:, 1], -0.3, 1))
        tones[(dot(d) < 0) | (np.abs(back(d)) < 0.03)] = shading.rgb(INK)
        tones[(head(d) < 0) | (belly(d) < 0)] = shading.rgb("332B3B")
        tones[cheeks(d) < 0] = shading.rgb("FFF3DC")
        tones[eyes(d) < 0] = shading.rgb(INK)
        tones[mouth(d) < 0] = shading.rgb("FFF3DC")
        tones[blush(d) < 0] = shading.rgb("FF7D8A")
        return tones

    put(p, globe.mesh(height, color), look="gloss")
    for side in (-1, 1):
        for z in (-0.42, 0.05, 0.5):
            with on(p, (side * 0.42, -1, z), up=(side, 0, 0), lift=-0.035, look="gloss", color="6A5568", parts=False):
                p.ball((0.05, 0.04, 0.085), detail=2)
    plain(
        p,
        orb(R, color="E93B3B"),
        dome((0, 0.12, -1), 0.31, INK, 0.012),
        *(dome((x, 0.12, -1), 0.1, "FFF3DC", 0.03) for x in (-0.48, 0.48)),
        *(dome(at, 0.13, INK) for at in dots[[0, 3, 4]]),
        dome((0, -1, 0.3), 0.3, INK),
        look="gloss",
    )


@ball("paper")
def paper(p):
    ribs = 14
    ends = lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.3  # noqa: E731

    def fold(shift):
        return lambda d: np.where(ends(d) < 0, 5, np.sin(ribs / 2 * longitude(d) + shift) / ribs * 2 * np.cos(latitude(d)))

    globe = Globe(0.3).line(fold(0), step=0.3).line(fold(math.pi / 2), step=0.3).line(ends, -0.13, 0, step=0.2)

    def deep(d):
        """0 on the outer edge of a rib, 1 in the fold between two."""
        share = (longitude(d) * ribs / (2 * math.pi)) % 1
        return 1 - np.abs(share - 0.5) * 2

    def height(d):
        return np.where(ends(d) < 0, 0.0, -0.095 * deep(d) * ramp(ends(d), -0.35, 0.35) + 0.004)

    def color(d):
        tones = mix(paint(len(d), "FFF3CF"), paint(len(d), "FF8A2B"), deep(d) ** 0.8)
        near = ends(d)
        tones[near < 0] = shading.rgb("E4572E")
        tones[near < -0.13] = shading.rgb("FFE9B8")
        return tones

    put(p, globe.mesh(height, color, crease=12))
    plain(p, orb(R, color="FFE3A8"), dome(UP, 0.15, "E4572E", 0.02), dome(DOWN, 0.15, "E4572E", 0.02))
    plain(p, *(hoop((math.cos(a), 0, math.sin(a)), 0.02, "FF9A45", 0.01) for a in np.arange(5) * math.pi / 5))


@ball("moon")
def moon(p):
    face = Stamp((0, 0.05, -1), (0.12, 1, 0))
    eyes_at = face.out([(-0.36, 0.1), (0.36, 0.14)])
    holes = unit(
        np.array(
            [
                *eyes_at,
                (0.75, 0.62, 0.2),
                (-0.85, 0.3, 0.5),
                (0.1, 0.85, 0.62),
                (0.6, -0.55, 0.75),
                (-0.5, -0.8, 0.2),
                (0.95, -0.1, -0.1),
                (-0.35, 0.9, -0.2),
                (-0.9, -0.35, -0.3),
                (0.35, -0.95, -0.35),
                (-0.25, -0.3, 0.95),
            ]
        )
    )
    sizes = np.array([0.26, 0.26, 0.36, 0.34, 0.22, 0.38, 0.33, 0.22, 0.2, 0.18, 0.24, 0.2])
    hole = lambda d: spots(d, holes, sizes)[0]  # noqa: E731
    lids = either(closed_eye(face, -0.36, 0.08, 0.27, 0.07), closed_eye(face, 0.36, 0.12, 0.27, 0.07))
    mouth = face.line([(-0.13, -0.28), (0.02, -0.35), (0.16, -0.26)], 0.065)
    cheeks = either(*(face.inside(shapely.affinity.translate(_oval(0.1, 0.07), x, y)) for x, y in ((-0.5, -0.22), (0.55, -0.17))))
    landing = Stamp((0.15, 0.35, 1), (0.2, 1, 0), 1.1)
    pole = landing.line([(-0.14, -0.26), (-0.14, 0.28)], 0.045, False)
    flag = landing.inside([(-0.12, 0.28), (0.24, 0.15), (-0.12, 0.02)])
    globe = (
        Globe(0.2)
        .line(hole, 0, 0.05)
        .line(lambda d: spots(d, holes, sizes * 0.62)[0])
        .line(lids)
        .line(mouth)
        .line(cheeks)
        .line(pole)
        .line(flag)
    )
    lumps = forms.Noise(p.random, 0.4)

    def height(d):
        off, which = spots(d, holes, sizes)
        share = np.clip(1 + off / sizes[which], 0, 1)
        bowl = np.where(off < 0, -0.045 * np.clip((1 - share) / 0.38, 0, 1), 0)
        return bowl + 0.014 * np.maximum(1 - np.abs(off - 0.012) / 0.04, 0) + lumps(d * R)[:, 0] * 0.004

    def color(d):
        off, which = spots(d, holes, sizes)
        tones = mix(paint(len(d), "F3EEDB"), paint(len(d), "ABA6BE"), ramp(-off / sizes[which], 0.0, 0.45))
        tones[cheeks(d) < 0] = shading.rgb("F5B8B4")
        tones[(lids(d) < 0) | (mouth(d) < 0) | (pole(d) < 0)] = shading.rgb("4A4560")
        tones[flag(d) < 0] = shading.rgb("E8465A")
        return tones

    put(p, globe.mesh(height, color, crease=48))
    plain(
        p,
        orb(R, color="EDE8D6"),
        *(dome(holes[i], sizes[i] * 0.48, "ABA6BE", 0.004) for i in (0, 1, 2, 3, 5, 6)),
        dome(face.out((0.02, -0.32))[0], 0.05, "4A4560", 0.008, wide=1.6),
        dome((0.2, 0.4, 1), 0.08, "E8465A", 0.01),
    )


@ball("marble")
def marble(p):
    vane = swirl(6, 2.6)
    tones_of = _rgb("1FA6A0", "FFB53E", "FFFFFF")
    globe = Globe(0.2).line(vane, 0.02, step=0.17).line(vane, 0, step=0.17)

    def ribbon(shade):
        def color(d):
            phase = (3 * longitude(d) + 2.6 * latitude(d)) / (2 * math.pi)
            number = np.floor(phase + 0.25).astype(int) % 3
            tones = tones_of[number] * (float(shade) * (0.84 + 0.16 * ramp(vane(d), 0, 0.16)))[:, None]
            tones[vane(d) < 0] = shading.rgb("37B795")
            return tones

        return color

    # The same ribbons twice: on the surface, and darker below the glass. Seen from the side they slide apart.
    put(p, globe.mesh(None, ribbon(1.0), lambda d: 0.02 - vane(d)), look="gloss")
    put(p, globe.mesh(lambda d: 0.02 * ramp(vane(d), 0, 0.1), ribbon(0.86), base=0.39), look="gloss")
    put(p, globe.mesh(None, "7FE8C8", lambda d: vane(d) - 0.02), look="glass")
    for at, size in (((0.55, 0.5, -0.65), 0.028), ((0.68, 0.38, -0.62), 0.016)):
        p.ball(size, at=tuple(unit(at) * 0.475), detail=1, color="FFFFFF", look="gloss", parts=False)
    plain(p, orb(R, color="BFF3E2"), look="gloss", material="Glass")
    plain(
        p,
        *(
            hoop((math.cos(a), 0.25 * s, math.sin(a)), 0.035, c, 0.004)
            for a, c, s in ((0.2, "1FA6A0", 1), (1.25, "FFB53E", -1), (2.3, "FFFFFF", 1))
        ),
        look="gloss",
    )


CROWN = [(-0.2, -0.16), (0.2, -0.16), (0.27, 0.17), (0.12, 0.03), (0, 0.24), (-0.12, 0.03), (-0.27, 0.17)]
KNIGHT = [
    (-0.17, -0.22),
    (0.19, -0.22),
    (0.16, -0.08),
    (0.2, 0.1),
    (0.1, 0.24),
    (0.02, 0.3),
    (-0.02, 0.21),
    (-0.13, 0.13),
    (-0.26, 0.0),
    (-0.22, -0.08),
    (-0.08, -0.02),
    (-0.14, -0.12),
]


@ball("chess")
def chess(p):
    edges = np.array([-1.08, -0.56, 0, 0.56, 1.08])
    coin = lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.44  # noqa: E731
    files = lambda d: np.where(coin(d) < -0.06, 5, np.sin(4 * longitude(d)) / 4 * np.cos(latitude(d)))  # noqa: E731
    ranks = lambda d: np.where(coin(d) < -0.06, 5, np.abs(latitude(d)[:, None] - edges[1:4]).min(axis=1))  # noqa: E731
    crown = Stamp(UP, (0, 0, -1), 1.05).inside(forms.as_polygon(CROWN).buffer(0.02, quad_segs=2))
    horse = Stamp(DOWN, (0, 0, -1), 1.05).inside(forms.as_polygon(KNIGHT).buffer(0.02, quad_segs=2))
    signs = either(crown, horse)
    globe = (
        Globe(0.26)
        .line(files, -0.022, 0.022, step=0.26)
        .line(ranks, 0.022, step=0.26)
        .line(coin, -0.09, 0)
        .line(signs, 0, step=0.14)
    )

    def height(d):
        inlay = np.minimum(np.abs(files(d)), ranks(d)) < 0.023
        disc = np.where(coin(d) < -0.08, 0.0, 0.016)
        return np.where(coin(d) < 0, disc + np.where(signs(d) < 0.004, 0.014, 0), np.where(inlay, 0.004, 0))

    def color(d):
        number = np.searchsorted(edges[1:4], latitude(d)) + np.floor(longitude(d) / (math.pi / 4)).astype(int)
        return np.where((number % 2 == 0)[:, None], shading.rgb("F6E8CB"), shading.rgb("4A3029"))

    brass = lambda d: np.minimum(np.minimum(np.abs(files(d)), ranks(d)) - 0.022, coin(d))  # noqa: E731
    put(p, globe.mesh(height, color, lambda d: -brass(d)), look="gloss")

    def metal(d):
        tones = paint(len(d), "D9A441")
        tones[coin(d) < -0.09] = shading.rgb("A8752A")
        tones[signs(d) < 0] = shading.rgb("FFE08A")
        return tones

    put(p, globe.mesh(height, metal, brass), look="metallic")
    plain(p, orb(R, color="F1E3C4"), look="gloss")
    spots_ = [unit((math.cos(a), h, math.sin(a))) for a, h in zip((np.arange(10) + 0.5) * math.pi / 5, [0.42, -0.42] * 5)]
    squares = [frame_at(at, lift=-0.045) for at in spots_]
    plain(
        p,
        *(block((0.23, 0.1, 0.23), at, rot, "3A2A26") for at, rot in squares),
        dome(UP, 0.17, "D9A441", 0.014, "Metal"),
        dome(DOWN, 0.17, "D9A441", 0.014, "Metal"),
        look="gloss",
    )


@ball("cactus")
def cactus(p):
    ribs = 8
    petals = [
        Stamp(pole, AHEAD).inside(
            shapely.unary_union(
                [
                    shapely.affinity.rotate(shapely.affinity.translate(_oval(0.13, 0.17), 0, 0.2), i * 60, origin=(0, 0))
                    for i in range(6)
                ]
            )
        )
        for pole in (UP, DOWN)
    ]
    flower = either(*petals)
    middle = lambda d: math.pi / 2 - np.abs(latitude(d)) - 0.11  # noqa: E731
    sides = [Stamp(AHEAD, (0.12, 1, 0)), Stamp(-AHEAD, (-0.12, 1, 0))]
    hearts = either(*(one.inside(heart(0.34)) for one in sides))
    free = lambda d: np.minimum(hearts(d), flower(d)) > 0  # noqa: E731
    turn = math.pi / ribs

    def rib(shift):
        return lambda d: np.where(free(d), np.sin(ribs / 2 * (longitude(d) + turn) + shift) / ribs * 2 * np.cos(latitude(d)), 5)

    globe = (
        Globe(0.22)
        .line(rib(0), step=0.22)
        .line(rib(math.pi / 2), step=0.26)
        .line(hearts, 0, 0.05)
        .line(flower, -0.05, 0)
        .line(middle, -0.05, 0)
    )

    def height(d):
        bow = np.abs(np.sin(ribs / 2 * (longitude(d) + turn)))
        body = -0.075 * (1 - np.sqrt(bow)) * np.cos(latitude(d))
        body = np.where(hearts(d) < 0, 0.012, np.minimum(body, 0))
        petal = 0.012 + 0.022 * ramp(-flower(d), 0, 0.06)
        return np.where(middle(d) < 0, 0.03 + 0.012 * ramp(-middle(d), 0, 0.06), np.where(flower(d) < 0, petal, body))

    def color(d):
        bow = np.abs(np.sin(ribs / 2 * (longitude(d) + turn)))
        tones = mix(paint(len(d), "2F8A48"), paint(len(d), "6CCB6B"), np.sqrt(bow))
        tones[hearts(d) < 0] = shading.rgb("FFFAEE")
        tones[flower(d) < 0] = shading.rgb("FF7FB0")
        tones[middle(d) < 0] = shading.rgb("FFCA3A")
        return tones

    put(p, globe.mesh(height, color, crease=50))
    for i in range(ribs):
        for high in (0.62, 0.0, -0.62) if i % 2 == 0 else (0.32, -0.32):
            angle = i * 2 * math.pi / ribs
            at = np.array([math.cos(angle) * math.cos(high), math.sin(high), math.sin(angle) * math.cos(high)])
            if hearts(at[None])[0] < 0.08:
                continue
            stamp = Stamp(at, UP, 0.2)
            for a, b in (((-0.4, -0.4), (0.4, 0.4)), ((-0.4, 0.4), (0.4, -0.4))):
                stitch(p, stamp.out(a)[0], stamp.out(b)[0], 0.013, 0.0, 4, color=CREAM)
    for one in sides:
        for x, y in ((-0.2, 0.14), (0.2, 0.14), (-0.15, -0.09), (0.15, -0.09)):
            way = np.array([x, y - 0.05])
            stitch(p, one.out(way * 1.05)[0], one.out(way * 1.65)[0], 0.013, 0.008, 4, color="FF7FB0")
    plain(p, orb(R, color="5DBB63", material="Fabric"))
    plain(
        p,
        dome(UP, 0.17, "FF7FB0", 0.03),
        dome(UP, 0.07, "FFCA3A", 0.045),
        dome(DOWN, 0.17, "FF7FB0", 0.03),
        dome(AHEAD, 0.15, "FFFAEE", 0.016),
        dome(-AHEAD, 0.15, "FFFAEE", 0.016),
        *(hoop((math.cos(a), 0, math.sin(a)), 0.018, "2F8A48", 0.006) for a in (0.8, 1.57, 2.36)),
    )


@ball("hedgehog")
def hedgehog(p):
    face = Stamp((0, 0.0, -1))
    bare = lambda d: away(d, face.centre) - 0.86  # noqa: E731
    eyes = either(closed_eye(face, -0.33, 0.14, 0.3, 0.085), closed_eye(face, 0.33, 0.14, 0.3, 0.085))
    mouth = face.line([(-0.14, -0.2), (-0.07, -0.26), (0, -0.2), (0.07, -0.26), (0.14, -0.2)], 0.05)
    cheeks = either(*(face.inside(shapely.affinity.translate(_oval(0.11, 0.08), x, -0.08)) for x in (-0.5, 0.5)))
    globe = Globe(0.24).line(bare).line(eyes).line(mouth).line(cheeks)

    def color(d):
        tones = np.where((bare(d) < 0)[:, None], shading.rgb("F6DDB4"), shading.rgb("4A2E22"))
        tones[cheeks(d) < 0] = shading.rgb("F7A08E")
        tones[(eyes(d) < 0) | (mouth(d) < 0)] = shading.rgb("3A2630")
        return tones

    put(p, globe.mesh(lambda d: np.where(bare(d) < 0, 0.0, -0.04) * ramp(bare(d), -0.1, 0.12), color))
    points, tones = [], []
    back = -face.centre
    for row, angle in enumerate(np.arange(0.86, math.pi + 0.1, 0.3)):
        count = max(3, round(2 * math.pi * math.sin(min(angle, 3.0)) / 0.42))
        shade = "8A5A3C" if row % 2 else "7A4C32"
        for i in range(count):
            around = 2 * math.pi * (i + 0.5 * (row % 2)) / count + p.random.normal(0, 0.03)
            side = np.array([math.cos(around), math.sin(around), 0])
            out = lambda a, r, side=side: (face.centre * math.cos(a) + side * math.sin(a)) * r  # noqa: E731
            across = np.cross(side, back) * min(0.13, 0.9 * math.sin(min(angle, 3.0)) * math.pi / count + 0.03)
            reach = angle + 0.5 + p.random.uniform(-0.04, 0.05)
            root, tip, ridge = out(angle, 0.462), out(reach, 0.53), out(angle + 0.12, 0.525)
            left, right = root + across, root - across
            start = out(angle - 0.03, 0.45)
            dark, light = shading.rgb(shade), shading.rgb("E9BE88")
            for corners, color_ in (
                ((left, ridge, tip), (dark, dark, light)),
                ((ridge, right, tip), (dark, dark, light)),
                ((start, right, ridge), (dark,) * 3),
                ((left, start, ridge), (dark,) * 3),
            ):
                corners = np.array(corners)
                normal = np.cross(corners[1] - corners[0], corners[2] - corners[0])
                if normal @ corners.mean(axis=0) < 0:
                    corners, color_, normal = corners[::-1], color_[::-1], -normal
                points.append((corners, np.tile(unit(normal), (3, 1))))
                tones.append(np.array(color_))
    corners = np.concatenate([a for a, _ in points])
    normals = np.concatenate([b for _, b in points])
    put(p, welded(corners, normals, np.concatenate(tones)))
    with on(p, face.out((0, -0.02))[0], look="gloss", color=INK, parts=False):
        p.ball((0.05, 0.035, 0.042), detail=2)
    for x, y in ((-0.3, -0.48), (0.3, -0.48)):
        with on(p, face.out((x, y))[0], color="E0A877", parts=False):
            p.ball((0.055, 0.03, 0.045), detail=2)
    plain(
        p,
        orb(R, color="7A4C32"),
        dome(AHEAD, 0.36, "F6DDB4", 0.006),
        dome(AHEAD, 0.06, INK, 0.04),
        *(dome(face.out((x, 0.17))[0], 0.045, "3A2630", 0.022, wide=1.7) for x in (-0.3, 0.3)),
        *(hoop(AHEAD, 0.03, "B98556", 0.016, -at) for at in (0.02, 0.2, 0.36)),
    )


@ball("tin")
def tin(p):
    zig = lambda d: np.abs(((longitude(d) / (2 * math.pi) * 14) % 1) - 0.5) * 2 - 0.5  # noqa: E731
    border = lambda d: np.abs(latitude(d)) - 0.32 - 0.17 * zig(d)  # noqa: E731
    seam = lambda d: np.abs(latitude(d)) - 0.055  # noqa: E731
    badge = Stamp(DOWN, AHEAD).inside(star(0.5, 0.52, 5))
    disc = lambda d: away(d, DOWN) - 0.66  # noqa: E731
    plate = lambda d: away(d, UP) - 0.6  # noqa: E731
    globe = (
        Globe(0.23).line(border, step=0.16).line(seam, -0.02, 0.02, step=0.2).line(badge).line(disc, 0, 0.06).line(plate, 0, 0.06)
    )

    def height(d):
        ring = np.maximum(1 - np.abs(disc(d) - 0.03) / 0.04, 0) + np.maximum(1 - np.abs(plate(d) - 0.03) / 0.04, 0)
        return np.where(seam(d) < 0.01, 0.026, 0) + 0.01 * ring + np.where(badge(d) < 0, 0.008, 0)

    def color(d):
        tones = np.where((d[:, 1] > 0)[:, None], shading.rgb("E4572E"), shading.rgb("2E8296"))
        tones[border(d) < 0] = shading.rgb("F8CE5A")
        tones[(disc(d) > 0) & (disc(d) < 0.06) | (plate(d) > 0) & (plate(d) < 0.06)] = shading.rgb("F8CE5A")
        tones[plate(d) < 0] = shading.rgb("FFF1CE")
        tones[badge(d) < 0] = shading.rgb("FFF1CE")
        return tones

    printed = lambda d: 0.02 - seam(d)  # noqa: E731
    put(p, globe.mesh(height, color, printed), look="gloss")
    put(p, globe.mesh(height, "C3CAD6", lambda d: -printed(d)), look="metallic")
    for i in range(10):
        angle = 2 * math.pi * (i + 0.5) / 10
        for side in (1, -1):
            with on(p, (math.cos(angle), 0.13 * side, math.sin(angle)), lift=0.004, look="metallic", color="AEB6C4", parts=False):
                p.box((0.075, 0.02, 0.06), bevel=0.008)
    with on(p, UP, lift=-0.02, look="metallic", parts=False):
        p.box((0.05, 0.03, 0.36), color="5B3A20", bevel=0.008)
        for z in (-0.115, 0.115):
            p.torus(0.068, 0.026, at=(0, 0.018, z), color="E8B23A", segments=14)
        p.ball((0.042, 0.032, 0.05), at=(0, 0.018, 0), color="E8B23A", detail=2)
    plain(p, orb(R, color="E4572E"), dome(DOWN, 0.47, "2E8296", 0.012), dome(DOWN, 0.18, "FFF1CE", 0.03), look="gloss")
    plain(p, hoop(UP, 0.09, "F8CE5A", 0.008), look="gloss")
    plain(p, hoop(UP, 0.028, "C3CAD6", 0.02), *(dome((0, 1, z), 0.07, "E8B23A", 0.02) for z in (-0.24, 0.24)), look="metallic")


@ball("peeper")
def peeper(p):
    at = unit(np.array([(0.1, 0.35, -1), (0.95, 0.35, 0.4), (-0.85, 0.45, 0.5), (0.05, -1, 0.25)]))
    ups = [(0.1, 1, 0), (-0.2, 1, 0), (0.25, 1, 0), (0, 0, -1)]
    looks = [(0.08, 0.02), (-0.07, 0.08), (0.02, -0.1), (0.05, 0.08)]
    irises = _rgb("23B8A6", "FF8A2F", "8CD93A", "4CA8FF")
    size, pupil = 0.74, 0.21
    stamps = [Stamp(c, u) for c, u in zip(at, ups)]
    centres = np.concatenate([s.out(q) for s, q in zip(stamps, looks)])
    glints = np.concatenate([s.out((q[0] + 0.15, q[1] + 0.17)) for s, q in zip(stamps, looks)])
    white = lambda d: spots(d, at, size)[0]  # noqa: E731
    iris = lambda d: spots(d, centres, 0.42)[0]  # noqa: E731
    black = lambda d: spots(d, centres, pupil)[0]  # noqa: E731
    glint = lambda d: spots(d, glints, 0.095)[0]  # noqa: E731
    sleepy = stamps[2]
    lid = lambda d: np.where(away(d, at[2]) < 1.1, 0.02 - sleepy.flat(d)[:, 1] + 0.12 * sleepy.flat(d)[:, 0] ** 2, 5)  # noqa: E731
    globe = Globe(0.21).line(white, 0, -0.07, step=0.18).line(iris).line(black).line(glint).line(lid, -0.05, 0)

    def covered(d):
        return lid(d) < 0

    def height(d):
        ball_ = -0.012 + 0.032 * ramp(-white(d), 0.0, 0.07)
        out = np.where(white(d) < 0, ball_, -0.012)
        return np.where(covered(d) & (white(d) < 0), -0.012 + 0.046 * ramp(-white(d), 0, 0.07), out)

    def color(d):
        off, which = spots(d, centres, 0.42)
        tones = paint(len(d), "FFFFFF")
        tones[off < 0] = (irises[which] * (0.72 + 0.35 * ramp(-off, 0, 0.2))[:, None])[off < 0]
        tones[black(d) < 0] = shading.rgb("1C1726")
        tones[glint(d) < 0] = 1
        return tones

    eye = lambda d: np.where(covered(d), 1, white(d))  # noqa: E731

    def fur(d):
        tones = mix(paint(len(d), "55378A"), paint(len(d), "7A55BD"), ramp(white(d), 0, 0.2))
        return np.where(((lid(d) < 0) & (white(d) < 0))[:, None], shading.rgb("9A76DB"), tones)

    put(p, globe.mesh(height, color, eye), look="gloss")
    put(p, globe.mesh(height, fur, lambda d: -eye(d)))
    plain(p, orb(R, color="6B4BA3"))
    shown = [dome(c, 0.27, "FFFFFF", 0.012) for c in at] + [dome(c, 0.13, irises[i], 0.03) for i, c in enumerate(centres)]
    plain(p, *shown, look="gloss")


@ball("lava")
def lava(p):
    plates = unit(
        np.array(
            [(1, 1, 0.8), (-1, 0.9, 1), (0.9, -1, 1), (-0.8, -1, 0.9), (1, 0.8, -1), (-1, 1, -0.8), (0.8, -1, -1), (-1, -0.8, -1)]
        )
        + p.random.normal(0, 0.28, (8, 3))
    )
    rough = forms.Noise(p.random, 0.22)

    def gaps(d):
        off = np.sort(np.arccos(np.clip(d @ plates.T, -1, 1)), axis=1)
        return (off[:, 1] - off[:, 0]) / 2 + rough(d * R)[:, 0] * 0.025, off[:, 2] - off[:, 0]

    crack = lambda d: 0.075 - gaps(d)[0]  # noqa: E731
    globe = Globe(0.19).line(crack, 0, -0.045, step=0.13).line(lambda d: 0.012 - gaps(d)[0], step=0.2)

    def height(d):
        rock = -0.045 + 0.048 * ramp(-crack(d), 0, 0.09) + rough(d * R)[:, 1] * 0.012 * ramp(-crack(d), 0, 0.1)
        return np.where(crack(d) < 0, rock, -0.055)

    def rocky(d):
        tones = mix(paint(len(d), "2A2026"), paint(len(d), "55434A"), ramp(rough(d * R)[:, 2], -0.7, 0.9))
        return mix(tones, paint(len(d), "D9481C"), 0.75 * (1 - ramp(-crack(d), 0.0, 0.06)))

    def glow(d):
        near, third = gaps(d)
        hot = 1 - ramp(third, 0.08, 0.5)
        tones = mix(paint(len(d), "FF4A12"), paint(len(d), "FFC93A"), np.clip(hot + 0.35 * ramp(crack(d), 0.02, 0.07), 0, 1))
        return tones

    put(p, globe.mesh(height, rocky, crack, crease=30))
    put(p, globe.mesh(height, glow, lambda d: -crack(d)), look="neon")
    plain(p, orb(0.478, color="FF7A1F"), look="neon", material="Neon")
    plain(p, *(dome(at, 0.31, ("3B2B2F", "4A373C")[i % 2], 0.0) for i, at in enumerate(plates)), material="Slate")


KOI = [
    (-0.62, 0.0),
    (-0.45, 0.13),
    (-0.2, 0.2),
    (0.08, 0.17),
    (0.32, 0.07),
    (0.45, 0.03),
    (0.72, 0.2),
    (0.66, 0.02),
    (0.76, -0.17),
    (0.45, -0.04),
    (0.3, -0.07),
    (0.08, -0.17),
    (-0.2, -0.2),
    (-0.45, -0.13),
]


@ball("porcelain")
def porcelain(p):
    def bent(points):
        points = np.asarray(points, float)
        return points + np.column_stack([np.zeros(len(points)), 0.16 * np.sin(points[:, 0] * 4)])

    dark, light = [], []
    for side in (AHEAD, -AHEAD):
        fish = Stamp(side, (0.0, 1, 0), 1.3)
        body = forms.spline(np.column_stack([bent(KOI), np.zeros(len(KOI))]), closed=True)[:, :2]
        dark.append(fish.inside(forms.as_polygon(body)))
        dark += [
            fish.inside(forms.as_polygon(bent(q)))
            for q in ([(-0.22, 0.12), (0.0, 0.38), (0.1, 0.12)], [(-0.24, -0.1), (-0.1, -0.36), (0.02, -0.1)])
        ]
        for x in (-0.26, -0.06, 0.14):
            y = 0.16 * math.sin(x * 4)
            light.append(fish.line([(x - 0.03, y + 0.08), (x + 0.03, y), (x - 0.03, y - 0.08)], 0.05))
        light.append(fish.inside(shapely.Point(bent([(-0.46, 0.04)])[0]).buffer(0.04, quad_segs=2)))
    waves = []
    for high in (0.8, -0.8):
        for i in range(5):
            angle = i * math.pi / 2.5 + (0.6 if high < 0 else 0)
            at = (math.cos(angle) * math.cos(high), math.sin(high), math.sin(angle) * math.cos(high))
            one = Stamp(at, (0, 1 if high > 0 else -1, 0), 1.12)
            turns = np.linspace(-0.3, 1.45 * math.pi, 14)
            reach = np.linspace(0.27, 0.05, 14)
            waves.append(one.line(np.column_stack([np.cos(turns) * reach, np.sin(turns) * reach]), 0.1))
    waves.append(lambda d: np.abs(math.pi / 2 - np.abs(latitude(d)) - 0.38) - 0.035)
    koi, scales, wave = either(*dark), either(*light), either(*waves)
    rims = lambda d: np.abs(math.pi / 2 - np.abs(latitude(d)) - 0.24) - 0.05  # noqa: E731
    mend = Stamp((1, 0.12, 0.1))
    crack = mend.line([(-0.05, 0.62), (0.08, 0.35), (-0.1, 0.12), (0.06, -0.1), (-0.04, -0.35), (0.1, -0.6)], 0.045, False)
    branch = mend.line([(-0.1, 0.12), (-0.33, 0.02), (-0.4, -0.15)], 0.04, False)
    gold = either(crack, branch, rims)
    globe = Globe(0.24).line(koi, step=0.2).line(scales, step=0.2).line(wave, step=0.2).line(gold, step=0.2)

    def color(d):
        tones = paint(len(d), "F9FBFF")
        tones[wave(d) < 0] = shading.rgb("5C8FE0")
        tones[koi(d) < 0] = shading.rgb("2450B0")
        tones[scales(d) < 0] = shading.rgb("DCE8FF")
        return tones

    put(p, globe.mesh(None, color, lambda d: -gold(d)), look="gloss")
    put(p, globe.mesh(lambda d: np.where(gold(d) < 0.002, 0.012, 0), "F2BE45", gold), look="metallic")
    plain(
        p,
        orb(R, color="F7FAFF"),
        # A fish on two sides: body, tail fin, eye.
        *(dome((-0.1 * z, 0, z), 0.13, "2450B0", 0.01, wide=1.8) for z in (1, -1)),
        *(dome((0.62 * z, 0, z), 0.15, "2450B0", 0.01, wide=0.5) for z in (1, -1)),
        *(dome((-0.4 * z, 0.05, z), 0.035, "FFFFFF", 0.02) for z in (1, -1)),
        hoop((1, 0, 0), 0.014, "F2BE45", 0.003),
        look="gloss",
    )
    plain(
        p,
        *(
            dome((math.cos(a), h, math.sin(a)), 0.09, "7FA6E6", 0.008)
            for a, h in ((0, 0.9), (math.pi, 0.9), (0.6, -0.9), (3.6, -0.9))
        ),
        look="gloss",
    )
