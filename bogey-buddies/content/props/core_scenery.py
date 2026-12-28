"""Small scenery every world needs: signs, lamps, a bench, bunting, balloons, clouds, boxes to put things in."""

import math
from dataclasses import replace

import numpy as np

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, LEAF, RED, SKY, SUN, TEAL
from golfkit.shapes import block, lump, orb, rod, rounded, softened, star, triangle

PAPER = (RED, SUN, SKY, LEAF, CREAM)
WARM_LIGHT, WARM_GLASS = "FFC66B", "FFD98A"
DARK_WOOD = "8A5B36"


# Signs ------------------------------------------------------------------------------------------------------------


def _sign_foot(p):
    """A little mound that hides where the post enters the ground."""
    p.lathe(
        [(0.72, 0), (0.66, 0.16), (0.42, 0.3), (0, 0.32)],
        bevel=0.06,
        segments=16,
        color=DARK_WOOD,
        material="Wood",
        parts=[rod(0.6, 0.26, (0, 0.13, 0))],
    )


@prop("arrow_sign")
def arrow_sign(p):
    """Seen from its front (-Z) the arrow points to the right, towards -X. Turn it by 180 degrees and it points left."""
    _sign_foot(p)
    p.box(
        (0.46, 4.9, 0.46),
        foot=(0, 0, 0),
        color=CREAM,
        material="Wood",
        taper=0.86,
        wobble=0.012,
        parts=[block((0.42, 4.9, 0.42))],
    )
    p.ball(0.36, at=(0, 5.02, 0), detail=2, color=BRASS, material="Metal")
    with p.group(at=(0, 3.72, 0), rot=(0, 0, -4)):
        tip, neck, back, half, wide = -2.25, -0.95, 1.95, 0.62, 1.12
        outline = [
            (tip, 0),
            (neck, wide),
            (neck, half),
            (back, half),
            (back - 0.42, 0),
            (back, -half),
            (neck, -half),
            (neck, -wide),
        ]
        soft = softened(outline, 0.12)
        p.prism(
            soft, 0.62, bevel=0.12, tint=True, color=RED, material="Wood",
            parts=[
                block((2.6, half * 2, 0.6), (0.38, 0, 0)),
                *triangle([(tip, 0), (neck, -wide), (neck, wide)], 0.6),
            ],
        )  # fmt: skip
        inner = soft.buffer(-0.2)
        p.prism(inner, 0.72, bevel=0.05, color=CREAM, parts=[block((1.9, 0.5, 0.7), (0.3, 0, 0), color=CREAM)])
        p.prism(inner.buffer(-0.12), 0.78, bevel=0.04, tint=True, color=RED, parts=False)
        for side in p.mirror("z"):
            p.button(0.27, at=(0, 0, -0.37), rot=(-90, 0, 14), color=SUN, parts=False)


def _plaque(width, height, depth, corner):
    """A board with round corners: two crossed blocks and four discs."""
    x, y = width / 2 - corner, height / 2 - corner
    discs = [rod(corner, depth * 0.96, (u, v, 0), (90, 0, 0)) for u in (-x, x) for v in (-y, y)]
    return [block((width, y * 2, depth)), block((x * 2, height, depth * 0.98)), *discs]


def _number_sign(number):
    def build(p):
        """A golf ball on a post holds up the number of the hole."""
        _sign_foot(p)
        p.box(
            (0.5, 3.0, 0.42),
            foot=(0, 0, 0),
            color=CREAM,
            material="Wood",
            wobble=0.012,
            parts=[block((0.46, 3.0, 0.4))],
        )
        with p.group(at=(0, 4.1, 0), rot=(0, 0, 2.5 * math.sin(number * 2.3))):
            plaque = rounded(2.9, 3.0, 0.85)
            p.prism(plaque, 0.5, bevel=0.13, tint=True, color=RED, material="Wood", parts=_plaque(2.9, 3.0, 0.5, 0.75))
            for side in p.mirror("z"):
                p.prism(
                    rounded(2.36, 2.46, 0.62),
                    0.12,
                    at=(0, 0, -0.26),
                    bevel=0.05,
                    color=CREAM,
                    parts=[block((2.2, 2.3, 0.12))] if side > 0 else False,
                )
            for turn in (0, 180):
                with p.group(rot=(0, turn, 0)):
                    p.text3d(str(number), 1.8, 0.2, at=(0, -0.9, -0.36), color=INK, parts=turn == 0)
            for x in p.mirror("x"):
                p.peg(0.13, at=(1.18, -1.18, -0.24), rot=(-90, 0, 0), color=BRASS, parts=False)
        p.ball(0.52, at=(0, 5.98, 0), detail=3, color="FFFFFF", gradient=("D8DCE8", "FFFFFF"))
        p.torus(0.3, 0.08, at=(0, 5.57, 0), color=BRASS, parts=False, segments=16)

    return build


for _number in range(1, 10):
    prop(f"number_sign_{_number}")(_number_sign(_number))


# Light ------------------------------------------------------------------------------------------------------------


@prop("lamp")
def lamp(p):
    """A garden lamp 8 studs high. The tin hat takes the tint."""
    p.lathe(
        [(0.95, 0), (0.95, 0.25), (0.7, 0.45), (0.48, 0.62), (0.36, 1.2)],
        bevel=0.07,
        segments=18,
        color=INK,
        material="Metal",
        parts=[rod(0.95, 0.3, (0, 0.15, 0)), rod(0.55, 0.9, (0, 0.72, 0))],
    )
    p.tube(
        [(0, 1.0, 0), (0, 3.4, 0), (0, 5.9, 0), (0, 7.35, -0.35), (0, 7.75, -1.15), (0, 7.3, -1.85)],
        [0.24, 0.22, 0.2, 0.19, 0.18, 0.18],
        color=INK,
        material="Metal",
    )
    for y in (1.2, 5.3):
        p.torus(0.27, 0.11, at=(0, y, 0), segments=16, color=BRASS, material="Metal", parts=[rod(0.36, 0.2)])
    # A curl of wire under the arm.
    p.tube(
        [(0, 5.6, -0.12), (0, 6.1, -0.75), (0, 6.65, -0.95), (0, 6.95, -0.6), (0, 6.65, -0.38), (0, 6.48, -0.62)],
        0.09,
        color=BRASS,
        look="metallic",
        parts=False,
    )
    with p.group(at=(0, 7.1, -1.9), rot=(-10, 0, 0)):
        p.lathe(
            [(1.12, -0.72), (1.02, -0.62), (0.52, -0.1), (0.3, 0.16), (0.2, 0.42), (0, 0.44)],
            bevel=0.05,
            segments=24,
            tint=True,
            color=TEAL,
            material="Metal",
            parts=[rod(1.05, 0.26, (0, -0.58, 0)), rod(0.74, 0.3, (0, -0.32, 0)), rod(0.36, 0.5, (0, 0.05, 0))],
        )
        p.ball(0.24, at=(0, 0.5, 0), detail=2, color=BRASS, material="Metal")
        p.ball((0.58, 0.55, 0.58), at=(0, -0.78, 0), detail=3, color=WARM_GLASS, look="neon")
    p.light((0, 6.0, -1.9), WARM_LIGHT, range=18, brightness=1.1)


@prop("lantern")
def lantern(p):
    """A tin lantern, 2.3 high, to stand on something or to hang from its ring."""
    p.lathe([(0.72, 0), (0.72, 0.18), (0.6, 0.3)], bevel=0.05, segments=24, color=INK, material="Metal")
    p.cylinder(0.5, 0.98, at=(0, 0.76, 0), segments=16, color=WARM_GLASS, look="neon")
    for _ in p.repeat_circle(4, radius=0.58, start=45):
        p.box((0.14, 1.02, 0.14), at=(0, 0.77, 0), color=INK, material="Metal")
    p.torus(0.57, 0.06, at=(0, 0.77, 0), segments=20, color=INK, parts=False)
    p.lathe(
        [(0.78, 1.24), (0.76, 1.34), (0.42, 1.62), (0.3, 1.78), (0, 1.8)],
        bevel=0.05,
        segments=24,
        tint=True,
        color=TEAL,
        material="Metal",
        parts=[rod(0.76, 0.16, (0, 1.32, 0)), rod(0.5, 0.36, (0, 1.56, 0))],
    )
    p.torus(0.27, 0.07, at=(0, 2.02, 0), axis="z", segments=16, color=BRASS, look="metallic", parts=False)
    p.light((0, 0.8, 0), WARM_LIGHT, range=12, brightness=0.9)


# To sit on, walk through and lean against -------------------------------------------------------------------------


@prop("bench")
def bench(p):
    """5 studs wide, seat 1.6 high; one looks out over the front (-Z)."""
    with p.group(color=RED, material="Wood", tint=True):
        for i, z in enumerate((-0.72, -0.18, 0.36)):
            p.box(
                (5.0, 0.24, 0.48),
                at=(0, 1.62 - 0.03 * i, z),
                bevel=0.09,
                wobble=0.01,
                parts=[block((5.0, 0.24, 0.5))] if i != 1 else True,
            )
        for y, z in ((2.35, 0.86), (3.0, 1.03)):
            p.box((5.0, 0.52, 0.22), at=(0, y, z), rot=(14, 0, 0), bevel=0.09, wobble=0.01)
    for _ in p.mirror("x"):
        with p.group(color=INK, material="Metal"):
            x = 2.05
            p.tube(
                [
                    (x, 0.12, -0.95),
                    (x, 0.9, -0.62),
                    (x, 1.36, -0.66),
                    (x, 1.42, -0.1),
                    (x, 1.4, 0.55),
                    (x, 2.2, 0.98),
                    (x, 3.25, 1.24),
                ],
                0.16,
                parts=[block((0.3, 1.5, 0.3), (x, 0.75, -0.65)), block((0.3, 2.2, 0.26), (x, 2.4, 1.06), (14, 0, 0))],
            )
            p.tube(
                [(x, 1.36, 0.45), (x, 0.8, 0.62), (x, 0.12, 1.05)],
                0.16,
                parts=[block((0.3, 1.5, 0.3), (x, 0.75, 0.75))],
            )
            p.tube(
                [(x, 1.5, -0.62), (x, 2.05, -0.86), (x, 2.36, -0.45), (x, 2.3, 0.25), (x, 2.42, 0.98)],
                0.13,
                parts=[block((0.26, 0.22, 1.7), (x, 2.36, 0.1))],
            )
            for z in (-0.98, 1.08):
                p.ball((0.26, 0.18, 0.3), at=(x, 0.16, z), detail=2, parts=False)


@prop("arch")
def arch(p):
    """A gateway over a lane: 11 studs of room between the posts, 7.5 high at the sides and 9 in the middle."""
    reach = 6.1
    for side in p.mirror("x"):
        p.box((1.7, 0.7, 1.7), foot=(reach, 0, 0), color=INK, material="Slate", bevel=0.14)
        for i in range(6):
            p.cylinder(
                0.56,
                1.14,
                at=(reach, 1.24 + 1.12 * i, 0),
                bevel=0.08,
                segments=20,
                color=CREAM if i % 2 else RED,
                material="Wood",
                tint=not i % 2,
            )
        p.cylinder(0.8, 0.36, at=(reach, 7.55, 0), segments=20, color=BRASS, material="Metal")
        p.solid("Cylinder", "Wood", (7.8, 1.5, 1.5), at=(reach, 3.9, 0), rot=(0, 0, 90))

    def curve(share, lift=0.0):
        turn = math.radians(-62 + 124 * share)
        return 7.55 * math.sin(turn), 5.05 + lift + (
            7.55 * math.cos(turn) - 7.55 * math.cos(math.radians(62))
        ) * 0.92 + 2.6

    outside = [curve(i / 20, 0.95) for i in range(21)]
    inside = [curve(i / 20, -0.55) for i in range(21)]
    board = softened([*inside, *outside[::-1]], 0.14)
    segments = 7
    stands = []
    for i in range(segments):
        (x, y), (x2, y2) = curve(i / segments, 0.2), curve((i + 1) / segments, 0.2)
        length = math.dist((x, y), (x2, y2))
        stands.append(
            block(
                (length + 0.36, 1.5, 0.7 - 0.02 * (i % 2)),
                ((x + x2) / 2, (y + y2) / 2, 0),
                (0, 0, math.degrees(math.atan2(y2 - y, x2 - x))),
            )
        )
    p.prism(board, 0.72, bevel=0.14, tint=True, color=RED, material="Wood", parts=stands)
    p.prism(board.buffer(-0.24), 0.84, bevel=0.05, color=CREAM, parts=False)
    shift = np.eye(4)
    shift[2, 3] = 0.55
    for turn in (0, 180):
        with p.group(rot=(0, turn, 0)):
            # In the part version one thick star shows on both sides.
            thick = [replace(one, matrix=shift @ one.matrix) for one in _flat_star(1.15, 1.4)]
            p.prism(star(1.15), 0.3, at=(0, curve(0.5, 0.25)[1], -0.55), color=SUN, parts=thick if turn == 0 else False)
            for i in (1, 2, 3, 5, 6, 7):
                x, y = curve(i / 8, 0.2)
                p.ball(0.27, at=(x, y, -0.46), detail=2, color=WARM_GLASS, look="neon", parts=i % 2 == 0)
    for side in p.mirror("x"):
        p.ball(0.62, at=(reach + 0.35, 9.0, 0), detail=3, color=SUN)


@prop("fence_4")
def fence_4(p):
    """4 studs of fence without end posts, so pieces join up. Seen from the front, the pickets are in front of the rails."""
    with p.group(color=CREAM, material="Wood"):
        for y in (0.85, 1.85):
            p.box((4.0, 0.3, 0.24), at=(0, y, 0.2), bevel=0.06)
        for i in p.array(4, (1.0, 0, 0)):
            high = 2.55 + (0.12, -0.05, 0.06, -0.1)[i]
            picket = softened([(-0.34, 0), (0.34, 0), (0.34, high - 0.38), (0, high), (-0.34, high - 0.38)], 0.08)
            p.prism(
                picket,
                0.26,
                at=(0, 0.06, -0.06),
                rot=(0, 0, (1.4, -1.0, 0.4, -1.6)[i]),
                bevel=0.07,
                vary=0.02,
                parts=[
                    block((0.66, high - 0.36, 0.26), (0, (high - 0.36) / 2, 0)),
                    block((0.47, 0.47, 0.25), (0, high - 0.36, 0), (0, 0, 45)),
                ],
            )
            for y in (0.85, 1.85):
                p.peg(0.085, at=(0, y, -0.18), rot=(-90, 0, 0), color=RED, parts=False)


@prop("steps")
def steps(p):
    """Three wooden steps, 4 wide, that climb 2.4 studs towards the back (+Z)."""
    rise, run = 0.8, 1.2
    for i in range(3):
        z = -1.2 + run * i
        with p.group(look="timber", grain="x", material="WoodPlanks"):
            p.box((4.0, 0.34, run + 0.16), at=(0, rise * (i + 1) - 0.17, z - 0.06), bevel=0.1, wobble=0.006)
        p.box(
            (3.5, rise - 0.24, 0.24),
            at=(0, rise * i + (rise - 0.34) / 2, z - 0.42),
            color=CREAM,
            material="Wood",
            bevel=0.05,
        )
        p.solid("Box", "Wood", (4.0, rise * (i + 1), run), at=(0, rise * (i + 1) / 2, z))
    for side in p.mirror("x"):
        shape = [(-1.6, 0), (1.74, 0), (1.74, 2.1), (0.7, 2.1), (0.7, 1.3), (-0.5, 1.3), (-0.5, 0.5), (-1.6, 0.5)]
        p.prism(
            softened(shape, 0.1),
            0.34,
            at=(1.72, 0, 0),
            axis="x",
            color=DARK_WOOD,
            material="Wood",
            parts=[block((3.7, 0.36, 0.32), (0.05, 1.0, 0), (0, 0, 34)), block((0.4, 2.0, 0.33), (1.5, 1.0, 0))],
        )


# Things to look at ------------------------------------------------------------------------------------------------


@prop("bunting_8")
def bunting_8(p):
    """8 studs of paper flags on a string. It hangs from (-4, 0, 0) and (4, 0, 0), a stud lower in the middle."""
    count, reach, sag = 7, 4.0, 1.0

    def string(x):
        return -sag * (1 - (x / reach) ** 2)

    p.tube([(x, string(x), 0) for x in np.linspace(-reach, reach, 9)], 0.07, color=CREAM, material="Fabric")
    for i in range(count):
        x = (i - (count - 1) / 2) * reach * 2 / count
        slope = math.degrees(math.atan(2 * sag * x / reach**2))
        shape = [(-0.48, 0.04), (0.48, 0.04), (0, -1.08)]
        p.sheet(
            shape,
            0.12,
            at=(x, string(x), 0),
            rot=(p.random.uniform(-9, 9), 0, slope),
            color=PAPER[i % 5],
            curl=p.random.uniform(-16, 16),
            cell=0.6,
            parts=triangle(shape, 0.14),
        )


@prop("balloon_bunch")
def balloon_bunch(p):
    """Six balloons that sway on their strings, tied to a big button on the ground."""
    p.button(0.59, color=SUN, thickness=0.3)
    sway = p.decor("Swing", (0, 0.4, 0), (0.35, 0, 1), 5.2, 0.055)
    knot = np.array([0, 1.6, 0])
    spots = [
        (-1.15, 5.7, 0.25, 0.86, RED),
        (1.05, 5.9, -0.3, 0.9, SKY),
        (-0.1, 7.35, 0.15, 0.98, SUN),
        (0.15, 5.0, -1.0, 0.8, CREAM),
        (-0.95, 6.9, 1.2, 0.8, LEAF),
        (1.15, 7.0, 1.0, 0.78, "C77DD8"),
    ]
    with p.group(decor=sway):
        p.tube([(0, 0.25, 0), (0.05, 0.9, 0), tuple(knot)], 0.07, color=CREAM, parts=[rod(0.07, 1.5, (0, 0.95, 0))])
        for x, y, z, size, color in spots:
            end = np.array([x, y - size * 1.22, z])
            middle = (knot + end) / 2 + [x * 0.22, -0.15, z * 0.22]
            p.tube([tuple(knot), tuple(middle), tuple(end)], 0.045, color=CREAM, look="painted")
            lean = (z * 9, 0, -x * 9)
            with p.group(at=(x, y, z), rot=lean, color=color, look="gloss"):
                p.ball((0.96 * size, 1.1 * size, 0.96 * size), detail=4, warp=_balloon)
                p.frustum(0.17, 0.06, 0.22, at=(0, -size * 1.16, 0), segments=8, bevel=0, parts=False)


def _balloon(q):
    """Makes an egg slimmer towards the knot."""
    below = np.clip(-q[:, 1], 0, None)[:, None]
    return q * (1 - 0.24 * below**2 * [1, 0, 1])


def _cloud(p, lumps, triangles):
    """Cotton wool: white on top, a cool blue below."""
    p.handmade = 0
    p.blob(
        lumps,
        melt=0.45,
        bumpy=0.12,
        triangles=triangles,
        color="FFFFFF",
        gradient=("DAE6FA", "FFFFFF"),
        parts=[orb(tuple(one.radii), tuple(one.at), color="FFFFFF" if one.at[1] > 1.6 else "E9F1FC") for one in lumps],
    )


@prop("cloud_a")
def cloud_a(p):
    """A cotton wool cloud, 14 studs wide."""
    _cloud(
        p,
        [
            lump((0, 3.0, 0), (3.6, 3.0, 2.7)),
            lump((-3.6, 2.1, 0.3), (2.6, 2.1, 2.2)),
            lump((3.5, 2.2, -0.2), (2.7, 2.2, 2.1)),
            lump((1.6, 4.4, 0.4), (2.0, 1.8, 1.8)),
            lump((-5.6, 1.4, 0), (1.6, 1.25, 1.4)),
            lump((5.8, 1.45, 0.2), (1.5, 1.3, 1.4)),
        ],
        1700,
    )


@prop("cloud_b")
def cloud_b(p):
    """A small round cloud, 9 studs wide."""
    _cloud(
        p,
        [
            lump((-0.6, 2.6, 0), (2.7, 2.6, 2.3)),
            lump((2.3, 1.8, 0.2), (2.1, 1.75, 1.8)),
            lump((-3.0, 1.5, -0.1), (1.7, 1.4, 1.5)),
            lump((1.0, 3.7, -0.3), (1.5, 1.35, 1.3)),
        ],
        1300,
    )


@prop("cloud_c")
def cloud_c(p):
    """A long flat cloud, 21 studs wide."""
    _cloud(
        p,
        [
            lump((-1.5, 2.5, 0), (3.5, 2.5, 2.6)),
            lump((3.0, 2.9, 0.3), (3.2, 2.7, 2.4)),
            lump((-5.6, 1.8, 0.2), (2.9, 1.8, 2.1)),
            lump((7.0, 1.7, -0.2), (2.6, 1.7, 1.9)),
            lump((-9.0, 1.1, 0), (1.7, 1.05, 1.3)),
            lump((9.8, 1.0, 0), (1.4, 0.95, 1.2)),
            lump((0.8, 4.2, -0.2), (1.9, 1.5, 1.6)),
        ],
        1900,
    )


@prop("paper_star")
def paper_star(p):
    """A folded paper star, 3 studs wide, standing on two of its tips. Hang it up, lean it on things; it takes the tint."""
    p.handmade = 0
    radius, inner, deep, up = 1.55, 0.72, 0.42, 1.27
    ring = []
    for i in range(10):
        turn, reach = math.pi / 2 + math.pi * i / 5, inner if i % 2 else radius
        ring.append((reach * math.cos(turn), reach * math.sin(turn) + up, 0.0))
    points = [*ring, (0, up, deep), (0, up, -deep)]
    faces = [side for i in range(10) for side in ((10, i, (i + 1) % 10), (11, (i + 1) % 10, i))]
    tips = [ring[i][:2] for i in range(0, 10, 2)]
    notches = [ring[i][:2] for i in range(1, 10, 2)]
    stands = [rod(inner * 0.98, deep * 1.3, (0, up, 0), (90, 0, 0))]
    for i, tip in enumerate(tips):
        stands += triangle([tip, notches[i], notches[i - 1]], deep)
    p.facets(points, faces, tint=True, color=SUN, parts=stands)


@prop("button_big")
def button_big(p):
    """A coat button of 3.2 studs with thread in its holes. Lies face up; it takes the tint."""
    p.button(1.6, thickness=0.5, tint=True, color=RED)


@prop("windup_key")
def windup_key(p):
    """A wind-up key, 3 studs wide, slowly turning. Its origin is where it enters something; it sticks out towards -Z."""
    turn = p.decor("Spin", (0, 0, 0), (0, 0, 1), 7)
    p.key(3.0, decor=turn, material="Metal")


def _flat_star(radius, depth):
    """A star of three crossed triangles, enough for a painted one."""
    corners = [(1.06 * radius * math.sin(a), 1.06 * radius * math.cos(a)) for a in np.arange(5) * 2 * math.pi / 5]
    inner = [(0.42 * radius * math.sin(a), 0.42 * radius * math.cos(a)) for a in (np.arange(5) + 0.5) * 2 * math.pi / 5]
    stands = [rod(radius * 0.44, depth * 0.98, rot=(90, 0, 0))]
    for i, corner in enumerate(corners):
        stands += triangle([corner, inner[i - 1], inner[i]], depth)
    return stands


@prop("crate")
def crate(p):
    """A packing case of 2.6 studs with a star on its front and back. The ball bounces off it."""
    p.handmade, size = 0.004, 2.6
    half = size / 2
    p.solid("Box", "Wood", (size, size, size), at=(0, half, 0))
    p.box((size - 0.3,) * 3, at=(0, half, 0), look="timber", material="WoodPlanks")
    with p.group(color="D9A766", material="Wood", wobble=0.006):
        for x in (-1, 1):
            for z in (-1, 1):
                p.box((0.42, size, 0.42), at=(x * (half - 0.2), half, z * (half - 0.2)), vary=0.02)
        for y in (0.2, size - 0.2):
            for turn in (0, 90):
                for side in (-1, 1):
                    with p.group(rot=(0, turn, 0)):
                        p.box((size - 0.76, 0.4, 0.34), at=(0, y, side * (half - 0.2)), vary=0.02)
    for turn in (0, 2):
        with p.group(rot=(0, 90 * turn, 0)):
            p.prism(
                star(0.62),
                0.12,
                at=(0, half, -half + 0.12),
                rot=(0, 0, 8 - 5 * turn),
                bevel=0.04,
                color=RED,
                parts=_flat_star(0.62, 0.12) if turn == 0 else False,
            )
    for x in (-1, 1):
        for z in (-1, 1):
            p.peg(0.11, at=(x * (half - 0.2), size, z * (half - 0.2)), color=INK, parts=False)


@prop("barrel")
def barrel(p):
    """2.4 studs across and 3 high, with tin hoops. The ball bounces off it."""
    p.handmade = 0.004
    p.solid("Cylinder", "Wood", (3.0, 2.4, 2.4), at=(0, 1.5, 0), rot=(0, 0, 90))
    profile = [(0.95, 0), (1.11, 0.6), (1.2, 1.5), (1.11, 2.4), (0.95, 3.0)]
    slab = 2 * math.pi * 1.2 / 10
    for _ in p.repeat_circle(10):
        shape = [(-slab / 2 + 0.015, -1.5), (slab / 2 - 0.015, -1.5), (slab / 2 - 0.015, 1.5), (-slab / 2 + 0.015, 1.5)]
        p.sheet(shape, 0.24, at=(0, 1.5, -1.08), look="timber", cell=1.0, parts=False, warp=_stave)
    p.lathe([*profile, (0.8, 2.86), (0, 2.86)], bevel=0.05, segments=24, mesh=False, look="timber", color="FFFFFF")
    p.cylinder(1.0, 2.6, at=(0, 1.5, 0), segments=12, color="5B3A26", parts=False)
    p.cylinder(0.92, 0.2, at=(0, 2.78, 0), segments=20, look="timber", parts=False)
    for y in (0.52, 2.48):
        hoop = [(1.08, -0.2), (1.17, -0.2), (1.17, 0.2), (1.08, 0.2), (1.08, -0.2)]
        p.lathe(hoop, at=(0, y, 0), bevel=0.04, segments=20, color="6E7686", look="metallic", parts=[rod(1.17, 0.36)])
    p.peg(0.24, at=(0, 1.5, -1.2), rot=(-90, 0, 0), color=RED)


def _stave(q):
    """Bends a board so that ten of them close to a barrel."""
    share = np.clip(q[:, 1] / 1.5, -1.05, 1.05)
    size = (1.2 - 0.25 * share**2) / 1.2
    out = 1.08 - q[:, 2]  # distance from the axis; the front is -Z
    turn = q[:, 0] / 1.2
    return np.column_stack([out * size * np.sin(turn), q[:, 1], 1.08 - out * size * np.cos(turn)])
