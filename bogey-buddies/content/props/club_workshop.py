"""The clubhouse: the toymaker's workshop with its gear window, and the loft with stairs of bricks and a slide."""

import math

import numpy as np
import shapely

from golfkit import shading
from golfkit.props import prop
from golfkit.shading import BERRY, BRASS, CREAM, LEAF, TEAL
from golfkit.shapes import block, rod, softened, triangle

from .club_kit import (
    APRICOT, GOLD, LAMP, LOFT, LOFT_HIGH, PENCILS, PINE, PLUM, SKYBLUE, SLIDE, STAIRS, WALL, WALNUT, bar, pencil, ring, spool, wind_key,
)  # fmt: skip

HALF, EAVES, PEAK, DEEP = 12.5, 9.0, 20.5, 8.6
WINDOW = (0.0, 8.2)


def half_disc(radius, height):
    """A doorway: straight sides and a round top, standing on y = 0."""
    arc = [(radius * math.cos(a), height - radius + radius * math.sin(a)) for a in np.linspace(0, math.pi, 13)]
    return [(-radius, 0), (radius, 0), *arc[0:]]


@prop("club_workshop", file="club")
def club_workshop(p):
    """The toymaker's house, 27 wide and 21 high. Its round window is a gear with warm light behind it."""
    p.handmade = 0
    with p.group(at=(0, 0, WALL)):
        for name, build in (
            ("walls", _walls),
            ("window", _gear_window),
            ("door", _door),
            ("shelves", _niche),
            ("roof", _roof),
        ):
            with p.group(piece=name):
                build(p)


def _walls(p):
    shape = [(-HALF, -1.6), (HALF, -1.6), (HALF, EAVES), (0, PEAK), (-HALF, EAVES)]
    gable = [(-HALF, 0), (HALF, 0), (0, PEAK - EAVES)]
    p.prism(
        shape,
        DEEP,
        at=(0, 0, -DEEP / 2),
        bevel=0.15,
        look="planks",
        tile=9,
        color="4A8FA3",
        parts=[
            block((2 * HALF, EAVES + 1.6, DEEP), (0, EAVES / 2 - 0.8, 0)),
            *[_moved(t, (0, EAVES, 0)) for t in triangle(gable, DEEP)],
        ],
    )
    # Boards to the knees, beams at the corners.
    p.planks(
        (2 * HALF + 0.3, 2.1, 0.3),
        11,
        run="y",
        across="x",
        at=(0, 1.05, 0.1),
        look="planks",
        color="F3E2C4",
        uneven=0.0,
        blocks=1,
    )
    p.box((2 * HALF + 0.7, 0.36, 0.7), at=(0, 2.2, 0.16), bevel=0.1, look="timber", grain="x", color="D9B48F")
    for x in (-HALF, HALF):
        p.box((0.9, EAVES + 1.2, 0.9), at=(x, EAVES / 2 - 0.6, -0.1), bevel=0.14, look="timber", color="B98A68")
    for side in (-1, 1):
        p.box((0.6, 3.6, 0.4), at=(side * 7.6, 3.9, 0.05), bevel=0.1, look="timber", color="B98A68", parts=False)
        p.box(
            (5.2, 0.55, 0.4),
            at=(side * 10.1, 8.75, 0.05),
            bevel=0.1,
            look="timber",
            grain="x",
            color="B98A68",
            parts=False,
        )
        p.box(
            (0.5, 4.6, 0.36),
            at=(side * 7.5, 12.4, 0.02),
            rot=(0, 0, side * 52),
            bevel=0.1,
            look="timber",
            color="B98A68",
            parts=False,
        )


def _moved(stand, by):
    from dataclasses import replace

    matrix = stand.matrix.copy()
    matrix[:3, 3] += by
    return replace(stand, matrix=matrix)


def _gear_window(p):
    x, y = WINDOW
    with p.group(at=(x, y, 0)):
        # Rings of light, brightest behind the winner's head.
        low, high = shading.rgb("D2602A"), shading.rgb("FFE08F")
        for i in range(8):
            share = i / 7
            p.cylinder(
                6.2 - 0.72 * i,
                0.1,
                at=(0, 0, 0.1 + 0.055 * i),
                axis="z",
                segments=32 - 2 * i,
                look="neon",
                color=shading.hex_of(low + (high - low) * share**0.8),
                bevel=0,
                parts=i % 2 == 0,
            )
        # What stands on the workbench behind the glass, dark against the light.
        dusk = "6E3220"
        with p.group(at=(0, -3.9, 0.62), color=dusk, material="Wood"):
            p.box((9.6, 0.4, 0.3), at=(0, 0, 0), bevel=0.05)
            p.prism(
                [(-0.7, 0), (-0.35, 0.5), (-0.6, 1.7), (0, 3.1), (0.6, 1.7), (0.35, 0.5), (0.7, 0)],
                0.2,
                at=(-3.3, 0.2, 0),
                bevel=0.04,
                parts=[block((0.95, 2.4, 0.2), (0, 1.2, 0))],
            )
            p.prism(
                [(-1.2, 0.8), (1.2, 0.8), (0.8, 0), (-0.8, 0)],
                0.2,
                at=(3.2, 0.2, 0),
                bevel=0.04,
                parts=[block((2.0, 0.7, 0.2), (0, 0.4, 0))],
            )
            p.prism([(-1.0, 1.0), (0.1, 1.0), (0.1, 3.0)], 0.2, at=(3.2, 0.2, 0), bevel=0.04)
            p.ball((0.62, 0.62, 0.12), at=(-1.2, 0.8, 0), detail=2, parts=False)
        p.prism(
            _cog(7.4, 6.5, 16).difference(shapely.Point(0, 0).buffer(6.0, quad_segs=9)),
            0.7,
            at=(0, 0, 0.35),
            bevel=0,
            look="metallic",
            color="E3A63A",
            gradient=("B9752B", "F6C95C"),
            material="SmoothPlastic",
            parts=_ring_parts(6.4, 0.95, 0.7, 14),
        )
        p.prism(ring(6.35, 5.7, 36), 0.4, at=(0, 0, 0.7), bevel=0, color=CREAM, parts=False)
        for i in p.repeat_circle(9, radius=6.52, axis="z", start=20):
            p.cylinder(0.27, 0.3, at=(0.12, 0, 0.75), axis="z", segments=10, bevel=0.05, color=BERRY, parts=False)
        # The bars run like rays from the middle.
        for i in range(8):
            a = math.radians(45 * i + 22.5)
            p.box(
                (3.7, 0.3, 0.34),
                at=(4.15 * math.cos(a), 4.15 * math.sin(a), 0.55),
                rot=(0, 0, 45 * i + 22.5),
                bevel=0.08,
                color="8A4F33",
                material="Wood",
            )
        p.torus(
            2.25,
            0.2,
            at=(0, 0, 0.55),
            axis="z",
            segments=20,
            color="8A4F33",
            material="Wood",
            parts=_ring_parts(2.25, 0.4, 0.34, 8),
        )
    p.light((0, 9.0, 4.5), LAMP, 26, 1.3)


def _cog(outer, inner, teeth):
    """A gear with soft teeth."""
    points = []
    for i in range(teeth):
        for share, r in ((-0.27, inner), (-0.17, outer), (0.17, outer), (0.27, inner)):
            a = math.tau * (i + share) / teeth
            points.append((r * math.cos(a), r * math.sin(a)))
    return shapely.Polygon(points)


def _ring_parts(radius, wide, deep, count):
    long = 2 * (radius + wide / 2) * math.tan(math.pi / count)
    return [
        block((long, wide, deep), (radius * math.sin(a), radius * math.cos(a), 0), (0, 0, -math.degrees(a)))
        for a in np.arange(count) * math.tau / count
    ]


def _door(p):
    """Berry red with a round window; the lamp above it is on."""
    with p.group(at=(-9.9, 0, 0.2)):
        p.prism(
            half_disc(1.95, 7.3),
            0.35,
            at=(0, 0, 0),
            bevel=0.1,
            color=CREAM,
            parts=[block((3.7, 6.6, 0.35), (0, 3.3, 0))],
        )
        p.prism(
            half_disc(1.55, 6.9),
            0.45,
            at=(0, 0, 0.12),
            bevel=0.12,
            color=BERRY,
            gradient=("8F2C50", "DB5A80"),
            parts=[block((3.0, 6.0, 0.5), (0, 3.0, 0)), rod(1.5, 0.5, (0, 5.5, 0), (90, 0, 0))],
        )
        p.cylinder(0.8, 0.2, at=(0, 5.1, 0.34), axis="z", segments=22, look="neon", color="FFD48A")
        p.torus(0.84, 0.13, at=(0, 5.1, 0.42), axis="z", segments=22, color=BRASS, parts=False)
        for a in (0, 90):
            p.box((1.6, 0.14, 0.12), at=(0, 5.1, 0.48), rot=(0, 0, a), bevel=0.03, color=BRASS, parts=False)
        p.ball(0.3, at=(1.0, 2.9, 0.45), detail=2, color=GOLD)
        for y in (1.2, 2.2):
            p.box((2.2, 0.14, 0.1), at=(0, y, 0.35), bevel=0.04, color="8F2C50", parts=False)
        p.box((4.6, 0.4, 1.6), at=(0, 0.2, 0.7), bevel=0.12, look="timber", grain="x", color="D9B48F")


def _niche(p):
    """Open shelves with toys that are not finished yet: bare wood, one coat of paint, one wheel missing."""
    with p.group(at=(10.0, 2.5, 0.25)):
        p.box((4.0, 5.9, 0.2), at=(0, 2.95, -0.05), look="neon", gradient=("E8803C", "FFC878"), color="F2A65A")
        for y in (0, 2.05, 4.1):
            p.box((4.0, 0.25, 0.9), at=(0, y + 0.05, 0.35), bevel=0.07, look="timber", grain="x", color="D9B48F")
        for x in (-2.1, 2.1):
            p.box((0.35, 6.4, 1.0), at=(x, 3.0, 0.3), bevel=0.09, look="timber", color="B98A68")
        p.box((4.9, 0.5, 1.2), at=(0, 6.2, 0.35), bevel=0.14, color=TEAL)
        with p.group(at=(0, 0.18, 0.4)):  # a cart without its second wheel, a stack of blanks
            p.box((1.5, 0.6, 0.6), at=(-0.9, 0.75, 0), bevel=0.12, color=PINE, material="Wood")
            p.cylinder(0.36, 0.2, at=(-1.3, 0.36, 0.3), axis="z", segments=14, color=BERRY, parts=False)
            for i, r in enumerate((0.6, 0.48, 0.34)):
                p.cylinder(
                    r, 0.34, foot=(1.0, i * 0.35, 0), segments=16, color=(PINE, SKYBLUE, PINE)[i], material="Wood"
                )
        with p.group(at=(0, 2.23, 0.4)):  # three little golfers waiting for their colours
            for i, x in enumerate((-1.2, 0, 1.2)):
                p.lathe(
                    [(0.36, 0), (0.42, 0.3), (0.2, 0.9), (0, 0.95)],
                    at=(x, 0, 0),
                    bevel=0,
                    segments=10,
                    color=(TEAL, PINE, PINE)[i],
                    parts=[rod(0.34, 0.9, (0, 0.45, 0))],
                )
                p.ball(0.33, at=(x, 1.15, 0), detail=2, color="F7D9B5")
        with p.group(at=(0, 4.28, 0.4)):  # a rocket in one coat of paint
            p.lathe(
                [(0.42, 0), (0.5, 0.5), (0.36, 1.1), (0, 1.6)],
                at=(-0.9, 0, 0),
                bevel=0.05,
                smooth=True,
                segments=14,
                color=CREAM,
                parts=[rod(0.42, 1.2, (0, 0.6, 0))],
            )
            p.ball(0.52, at=(0.9, 0.52, 0), detail=3, color="FFFDF6")


def _roof(p):
    slope = math.degrees(math.atan2(PEAK - EAVES, HALF))
    long = math.hypot(HALF, PEAK - EAVES) + 0.9
    way = np.array([math.cos(math.radians(slope)), -math.sin(math.radians(slope))])
    out = np.array([way[1] * -1, way[0]])
    top = np.array([0, PEAK])
    for side in (1, -1):
        middle = top + way * long / 2 + out * 0.42
        with p.group(at=(side * middle[0], middle[1], -DEEP / 2 + 0.35), rot=(0, 0, -side * slope)):
            p.box(
                (long + 0.4, 0.6, DEEP + 1.0),
                bevel=0.2,
                look="shingles",
                grain="x",
                tile=7,
                color="B5476C",
                material="RoofShingles",
            )
            # The board along the edge with its row of lamps.
            p.box(
                (long + 0.6, 1.05, 0.4),
                at=(0, -0.42, DEEP / 2 + 0.6),
                bevel=0.14,
                color=CREAM,
                gradient=("DFC79E", "FFF6E4"),
            )
            for i in p.array(9, (long / 9, 0, 0)):
                p.ball(
                    0.27,
                    at=(0, -0.42, DEEP / 2 + 0.92),
                    detail=1,
                    look="neon",
                    color=LAMP if i % 2 else "FFE3A8",
                    parts=i % 2 == 0,
                )
    p.box(
        (1.0, 0.7, DEEP + 3), at=(0, PEAK + 0.85, -DEEP / 2 + 0.35), bevel=0.2, look="timber", grain="z", color="B98A68"
    )
    # Weather vane: the flag of the club.
    p.cylinder(0.16, 4.6, foot=(0, PEAK + 1.0, 0.8), color=CREAM, segments=10)
    p.ball(0.36, at=(0, PEAK + 5.7, 0.8), detail=2, color=GOLD)
    wave = p.decor("Swing", (0, PEAK + 4, 0.8), (0, 1, 0), 3.6, 0.22)
    p.sheet(
        [(0, 0), (0, 2.2), (3.6, 1.1)],
        0.14,
        at=(0.1, PEAK + 3.1, 0.8),
        wave=(0.4, 1),
        color=BERRY,
        material="Fabric",
        decor=wave,
        parts=[*triangle([(0, 0), (0, 2.2), (3.6, 1.1)], 0.16)],
    )
    # The chimney is a reel of thread, the house has a key like every good toy.
    spool(p, 1.35, 4.2, GOLD, at=(-6.2, PEAK - 6.3, -4.6))
    p.effect("chimney_smoke", (-6.2, PEAK - 1.8, -4.6))
    turn = p.decor(
        "Spin", (7.6, PEAK - 6.4, -3.6), (math.sin(math.radians(slope)), math.cos(math.radians(slope)), 0), 9
    )
    with p.group(at=(7.6, PEAK - 6.4, -3.6), rot=(0, 0, -slope)):
        wind_key(p, 6.4, at=(0, -0.2, 0), rot=(-90, 0, 0), decor=turn, segments=12)


@prop("club_loft", file="club")
def club_loft(p):
    """A lookout on four pencils beside the workshop: up over toy bricks, down over the slide."""
    p.handmade = 0
    x0, x1, z0, z1 = LOFT
    mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
    p.planks(
        (x1 - x0 + 0.4, 0.45, z1 - z0 + 0.4),
        7,
        run="z",
        across="x",
        at=(mx, LOFT_HIGH - 0.23, mz),
        look="planks",
        color="DDAE7B",
        blocks=1,
    )
    p.box(
        (x1 - x0 + 0.8, 0.7, 0.4), at=(mx, LOFT_HIGH - 0.75, z1), bevel=0.12, look="timber", grain="x", color="B98A68"
    )
    for i, (x, z) in enumerate(((x0 + 0.4, z1), (x1 - 0.4, z1), (x0 + 0.4, z0 + 0.3), (x1 - 0.4, z0 + 0.3))):
        pencil(p, (x, -1.0, z), (x, 15.0, z), 0.52, PENCILS[(i * 3 + 1) % 4], eraser=False)
    # Railings around three sides and beside the slide.
    for a, b in (
        ((x0 + 0.5, z0 + 0.2), (x1 - 0.5, z0 + 0.2)),
        ((x0 + 0.2, z0), (x0 + 0.2, z1)),
        ((x1 - 0.3, z0), (x1 - 0.3, z1)),
        ((SLIDE[1] + 0.2, z1), (x1 - 0.5, z1)),
    ):
        a, b = np.array([a[0], LOFT_HIGH, a[1]]), np.array([b[0], LOFT_HIGH, b[1]])
        for y, r in ((2.9, 0.2), (1.5, 0.13)):
            bar(p, a + [0, y, 0], b + [0, y, 0], r, look="planks", color="FFF3E2", material="SmoothPlastic")
        count = max(2, round(np.linalg.norm(b - a) / 1.3))
        for k in range(1, count):
            x, y, z = a + (b - a) * k / count
            p.cylinder(0.13, 2.8, foot=(x, y, z), segments=6, bevel=0, look="planks", color="FFF3E2", parts=False)
    _slide(p)
    _stairs(p)
    _store(p)
    _pennants(p)


def _slide(p):
    x0, x1, z0, z1 = SLIDE
    mx, wide = (x0 + x1) / 2, x1 - x0
    tilt = math.degrees(math.atan2(LOFT_HIGH, z1 - z0))
    long = math.hypot(LOFT_HIGH, z1 - z0)
    line = [
        (z0 - 0.4, LOFT_HIGH + 0.05),
        (z0 + 0.6, LOFT_HIGH - 0.2),
        (z0 + 2.6, LOFT_HIGH * (1 - 2.6 / (z1 - z0))),
        (z1 - 3.0, LOFT_HIGH * 3.0 / (z1 - z0)),
        (z1 - 0.9, 0.42),
        (z1 + 0.4, 0.3),
    ]
    under = [(z, y - 0.45) for z, y in line[::-1]]
    top = [(z, y + 0.95) for z, y in line]
    middle = (0, LOFT_HIGH / 2, (z0 + z1) / 2)
    # The sides show the people a long smooth curve in cream, the way down is berry red.
    p.prism(
        softened([*under, *line], 0.1),
        wide - 0.5,
        at=(mx, 0, 0),
        axis="x",
        bevel=0.06,
        look="gloss",
        color=BERRY,
        gradient=("B33A60", "E8668C"),
        parts=False,
    )
    side = (
        shapely.LineString(line)
        .buffer(0.55, quad_segs=3)
        .union(shapely.Polygon([*line, *top[::-1]]).buffer(0.1, quad_segs=2))
        .simplify(0.03)
    )
    for x in (x0 + 0.2, x1 - 0.2):
        p.prism(
            side,
            0.42,
            at=(x, 0, 0),
            axis="x",
            bevel=0.085,
            color=CREAM,
            gradient=("E3CDA6", "FFF6E4"),
            parts=[block((0.0 + long + 0.6, 1.5, 0.42), (middle[2], middle[1] + 0.35, 0), (0, 0, -tilt))],
        )
    with p.parts_only():
        p.box(
            (wide - 0.5, 0.45, long + 0.5),
            at=(mx, middle[1] - 0.2, middle[2]),
            rot=(tilt, 0, 0),
            look="gloss",
            color=BERRY,
        )
    for z in (z0 + 3.4, z0 + 7.4):
        y = LOFT_HIGH * (1 - (z - z0) / (z1 - z0))
        for x in (x0 + 0.5, x1 - 0.5):
            p.cylinder(0.26, y, foot=(x, -0.05, z), segments=10, color=TEAL)


def _stairs(p):
    x0, x1, count, run = STAIRS
    wide, mx = x1 - x0, (x0 + x1) / 2
    colours = (TEAL, GOLD, BERRY, SKYBLUE, APRICOT, LEAF, PLUM, GOLD)
    for i in range(count):
        z = LOFT[3] + run * (count - 1 - i) + run / 2
        y = LOFT_HIGH * (i + 1) / count
        if i == count - 1:
            continue  # the last step is the floor of the loft
        z -= run
        p.box(
            (wide, LOFT_HIGH / count + 0.3, run + 0.1),
            at=(mx, y - LOFT_HIGH / count / 2 - 0.13, z + run),
            bevel=0.14,
            color=colours[i],
            vary=0.02,
        )
        for x in p.array(2, (1.9, 0, 0)):
            p.cylinder(0.42, 0.14, at=(mx, y + 0.05, z + run), segments=8, bevel=0, color=colours[i], parts=False)
    foot = LOFT[3] + run * (count - 1)
    side = [(LOFT[3], 0), (foot, 0), (foot, 0.7), (LOFT[3], LOFT_HIGH - 0.6)]
    p.prism(
        side,
        wide - 0.5,
        at=(mx, 0, 0),
        axis="x",
        bevel=0.1,
        color=WALNUT,
        material="Wood",
        parts=[
            block((3.6, 5.4, wide - 0.5), (LOFT[3] + 1.8, 2.7, 0)),
            block((3.0, 2.4, wide - 0.5), (LOFT[3] + 5.1, 1.2, 0)),
        ],
    )


def _store(p):
    """Under the loft: a wall of boxes where the toymaker keeps wood, wheels and wool."""
    x0, x1, _, z1 = LOFT
    p.box(
        (x1 - x0 - 0.8, LOFT_HIGH - 1, 0.4),
        at=((x0 + x1) / 2, (LOFT_HIGH - 1) / 2, z1 - 1.5),
        color="5E3D2E",
        material="WoodPlanks",
    )
    with p.group(at=(-15.4, 0, z1 - 0.7)):
        for y in (0.2, 3.5, 6.7):
            p.box((3.6, 0.25, 1.5), at=(0, y, 0), bevel=0.07, look="timber", grain="x", color="D9B48F")
        for i, (x, y, r, color) in enumerate(
            (
                (-0.9, 0.35, 0.8, GOLD),
                (0.9, 0.35, 0.8, TEAL),
                (0, 1.85, 0.75, BERRY),
                (-0.8, 3.65, 0.85, SKYBLUE),
                (0.95, 3.65, 0.75, APRICOT),
            )
        ):
            spool(p, r, 1.45, color, at=(x, y, 0), sides=12, fine=False)
        p.ball(0.62, at=(-0.2, 5.6, 0.1), detail=3, color="F39AA4", material="Fabric")


def _pennants(p):
    """Bunting between the points of the front pencils."""
    from .club_kit import hang

    a, b = (LOFT[0] + 0.4, 13.9, LOFT[3]), (LOFT[1] - 0.4, 13.9, LOFT[3])
    line = hang(a, b, 1.1, 8)
    p.tube(line, 0.08, color="4A3340", parts=False)
    with p.parts_only():
        p.tube(line[::4], 0.08, smooth=False, color="4A3340")
    for i, (u, v) in enumerate(zip(line, line[1:])):
        spot = (u + v) / 2
        flag = [(-0.62, 0), (0, -1.35), (0.62, 0)]
        p.prism(
            flag,
            0.12,
            at=spot,
            bevel=0,
            color=(TEAL, CREAM, BERRY, GOLD)[i % 4],
            material="Fabric",
            parts=[*triangle(flag, 0.12)] if i % 2 == 0 else False,
        )
