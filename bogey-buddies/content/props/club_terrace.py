"""The clubhouse terrace: the round floor, the railing of coloured pencils and the strings of lamps."""

import math

import numpy as np
import shapely

from golfkit import outline
from golfkit.props import prop
from golfkit.shading import BERRY, BRASS, CREAM, TEAL
from golfkit.shapes import block, orb, rod, star

from .club_kit import (
    GOLD, HONEY, LAMP, LAMP_POSTS, PENCILS, PODIUM_DEEP, PODIUM_Z, POST_HIGH, RADIUS, RAIL, RAIL_FROM, RAIL_TO, RAILS,
    WALNUT, bar, bearing, hang, pencil, ring,
)  # fmt: skip

INNER = 21.4
RUG = (0.0, 4.0)


@prop("club_terrace", file="club")
def club_terrace(p):
    """The floor, 60 across: a ring of radial boards around straight ones, a carpet for the winners and a round rug."""
    p.handmade = 0
    p.lathe([(26, -1.9), (29.6, -1.9), (30.2, -1.5), (30.2, -0.35), (29.9, 0.0), (29.2, 0.0), (29.2, -0.5), (26, -0.5), (26, -1.9)], bevel=0, segments=48, look="timber", color="C99A72", tile=8,
            parts=[rod(RADIUS + 0.1, 1.8, (0, -1.05, 0), color=WALNUT, material="Wood")])
    for i in p.repeat_circle(16, radius=30.15, start=7.5):
        p.ball((0.45, 0.45, 0.26), at=(0, -0.8, 0), detail=1, color=(TEAL, CREAM, BERRY, CREAM)[i % 4], parts=False)
    # Radial boards.
    count = 32
    half = math.tan(math.pi / count)
    tones = ("F0B878", "E3A664", "F7C68A", "D99A5A", "EBB070")
    with p.parts_only():
        p.cylinder(29.4, 0.3, at=(0, -0.22, 0), color="C98F58", material="WoodPlanks")
        p.cylinder(22.3, 0.3, at=(0, -0.18, 0), color=CREAM)
        p.cylinder(21.5, 0.3, at=(0, -0.15, 0), color="D9A066", material="WoodPlanks")
        for i in p.repeat_circle(20):
            p.box((0.14, 0.2, 6.9), at=(0, -0.13, -25.8), color=WALNUT, material="Wood")
    for i in p.repeat_circle(count, start=5.625):
        a, b = 22.35, 29.15
        board = [(-half * a + 0.05, a), (half * a - 0.05, a), (half * b - 0.05, b), (-half * b + 0.05, b)]
        p.prism(board, 0.5, at=(0, -0.27 + 0.02 * p.random.random(), 0), axis="y", bevel=0, look="planks", tile=9, color=tones[i % 5], vary=0.03, parts=False)
        if i % 2 == 0:
            p.cylinder(0.17, 0.08, at=(0, 0.0, -28.4), segments=6, bevel=0, color=BRASS, parts=False)
    p.prism(ring(22.3, INNER), 0.5, at=(0, -0.23, 0), axis="y", bevel=0.06, color=CREAM, gradient=("E2D2B4", CREAM), parts=False)
    # Straight boards, each cut in two at another place.
    disc = shapely.Point(0, 0).buffer(INNER - 0.06, quad_segs=16)
    wide = 2 * INNER / 15
    for i in range(15):
        x = -INNER + wide * (i + 0.5)
        reach = math.sqrt(max(INNER**2 - x * x, 1))
        cut = reach * (0.55 * math.sin(i * 2.4))
        for low, high in ((-reach - 3, cut - 0.04), (cut + 0.04, reach + 3)):
            for piece in outline.polygons(shapely.box(x - wide / 2 + 0.04, low, x + wide / 2 - 0.04, high).intersection(disc)):
                if piece.area > 0.6:
                    p.prism(piece.simplify(0.08), 0.5, at=(0, -0.26 + 0.02 * p.random.random(), 0), axis="y", bevel=0, look="planks", tile=9, color=tones[(i * 2 + (low > -reach)) % 5], vary=0.03, parts=False)
    # The winners' carpet and the rug.
    front = PODIUM_Z + PODIUM_DEEP / 2
    long = RUG[1] - 4 - front
    with p.group(at=(0, 0.02, front + long / 2)):
        p.box((4.6, 0.14, long), color=BERRY, bevel=0.05, material="Fabric", at=(0, 0.02, 0))
        for x in (-1.85, 1.85):
            p.stitches([(x, 0.1, -long / 2), (x, 0.1, long / 2)], pitch=1.3, length=0.8, width=0.16)
    with p.group(at=(RUG[0], 0, RUG[1])):
        scallops = shapely.union_all([shapely.Point(6.3 * math.cos(a), 6.3 * math.sin(a)).buffer(1.0, quad_segs=2) for a in np.arange(18) * math.tau / 18] + [shapely.Point(0, 0).buffer(6.2, quad_segs=6)]).simplify(0.05)
        p.prism(scallops, 0.14, at=(0, 0.05, 0), axis="y", bevel=0, color=CREAM, material="Fabric", parts=[rod(7.0, 0.14, (0, 0, 0), (90, 0, 0))])
        p.cylinder(5.7, 0.14, at=(0, 0.1, 0), bevel=0, segments=36, color=TEAL, material="Fabric")
        p.prism(ring(5.4, 5.25, 36), 0.06, at=(0, 0.18, 0), axis="y", bevel=0, color="6FB7BF", parts=False)
        p.prism(star(5.0, 0.62, 8), 0.14, at=(0, 0.15, 0), axis="y", bevel=0, color=GOLD, material="Fabric", parts=[block((6.4, 6.4, 0.14)), block((6.4, 6.4, 0.13), rot=(0, 0, 45))])
        p.cylinder(2.3, 0.14, at=(0, 0.2, 0), bevel=0.05, segments=28, color=BERRY, material="Fabric")
        p.prism(star(1.6, 0.5, 5), 0.12, at=(0, 0.27, 0), axis="y", bevel=0.04, color=CREAM, material="Fabric", parts=[rod(0.95, 0.12, rot=(90, 0, 0))])


@prop("club_railing", file="club")
def club_railing(p):
    """Three quarters of a circle: pencils on turned posts, three high."""
    p.handmade = 0
    step = (RAIL_TO - RAIL_FROM) / RAILS
    corners = [bearing(RAIL_FROM + step * i) for i in range(RAILS + 1)]
    for i, (x, z) in enumerate(corners):
        with p.group(piece=f"posts_{i * 2 // len(corners) + 1}"):
            p.lathe([(0.62, 0), (0.6, 0.5), (0.4, 0.8), (0.52, 3.2)], at=(x, 0, z), bevel=0, segments=8, color=CREAM, gradient=("DCC8A4", "FFF4DE"), parts=[rod(0.42, 3.2, (0, 1.6, 0))])
            p.lathe([(0.3, 3.1), (0.56, 3.5), (0.4, 3.9), (0, 4.02)], at=(x, 0, z), bevel=0, segments=8, color=(TEAL, GOLD, BERRY)[i % 3], parts=[orb(0.5, (0, 3.55, 0))])
    for i, ((ax, az), (bx, bz)) in enumerate(zip(corners, corners[1:])):
        a, b = np.array([ax, 0, az]), np.array([bx, 0, bz])
        way = (b - a) / np.linalg.norm(b - a)
        flip = i % 2 == 1
        start, end = a + way * 0.45, b - way * 0.35
        if flip:
            start, end = end, start
        with p.group(piece=f"posts_{i * 2 // RAILS + 1}"):
            pencil(p, start + [0, 2.72, 0], end + [0, 2.72, 0], 0.33, PENCILS[i % 4], plain=True)
        with p.group(piece=f"posts_{i * 2 // RAILS + 1}"):
            for y, r in ((0.55, 0.17), (1.6, 0.13)):
                bar(p, a + [0, y, 0], b + [0, y, 0], r, color=HONEY, material="Wood", parts=None if y > 1 else False)
            for t in (0.33, 0.67):
                x, _, z = a + (b - a) * t
                p.cylinder(0.15, 2.0, at=(x, 1.5, z), segments=6, bevel=0, color=CREAM, parts=None if t < 0.5 else False)


def bulbs(p, start, end, sag, count):
    """A string with lamps that glow; the part version has every second lamp."""
    line = hang(start, end, sag, count)
    p.tube(line[:: 3], 0.06, color="4A3340", parts=False)
    rough = hang(start, end, sag, 3)
    with p.parts_only():
        p.tube(rough, 0.07, smooth=False, color="4A3340")
    for i, spot in enumerate(line[1:-1]):
        p.lathe([(0, -0.95), (0.24, -0.82), (0.34, -0.55), (0.12, 0.0)], at=spot, bevel=0, segments=6, look="neon", color=(LAMP, "FFE0A0", "FFB35C")[i % 3], parts=[orb((0.33, 0.38, 0.33), (0, -0.58, 0))] if i % 2 == 0 else False)


@prop("club_lights", file="club")
def club_lights(p):
    """Tall posts at the railing and the strings of lamps between them, the workshop and the loft."""
    p.handmade = 0
    tops = []
    for i, degrees in enumerate(LAMP_POSTS):
        x, z = bearing(degrees, RAIL + 0.2)
        p.lathe([(0.75, -0.2), (0.75, 0.5), (0.45, 0.9), (0.3, 1.6), (0.27, POST_HIGH - 1), (0.42, POST_HIGH - 0.6), (0.3, POST_HIGH - 0.2)], at=(x, 0, z), bevel=0, segments=8, color=WALNUT, gradient=("5E3A2A", "96633F"), material="Wood",
                parts=[rod(0.3, POST_HIGH, (0, POST_HIGH / 2, 0)), rod(0.7, 0.9, (0, 0.4, 0))])
        p.ball(0.62, at=(x, POST_HIGH + 0.3, z), detail=2, look="neon", color="FFD890")
        tops.append(np.array([x, POST_HIGH - 0.5, z]))
    peak = np.array([0, 20.6, -20.9])
    left, right = np.array([-9.0, 12.2, -20.8]), np.array([9.0, 12.2, -20.8])
    bulbs(p, right, tops[0], 1.0, 8)
    for a, b in zip(tops, tops[1:]):
        bulbs(p, a, b, 2.2, 10)
    bulbs(p, tops[-1], (-26.0, 14.4, -18.9), 2.0, 11)
    bulbs(p, (-26.0, 14.4, -18.9), left, 1.6, 7)
    bulbs(p, peak, tops[2], 2.4, 18)
    bulbs(p, peak, tops[3], 2.4, 18)


assert RAIL < RADIUS
