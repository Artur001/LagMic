"""The snowmen of Frosty Hollow. Up all night, short of a head here and a carrot there, and very proud of their work."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK, WOOD
from golfkit.shapes import block, lump, orb, rod

from .frost_scenery import CANDY, NIGHT, SNOW, WINDOW

CARROT, TWIG, TEAL = "FF8B3D", "6B4630", "3A93A7"


def carrot(p, at, rot=(-90, 0, 0), size=1.0, **more):
    """Points up without `rot`; the usual one makes a nose at the front."""
    p.cone(0.2 * size, 1.0 * size, at=at, rot=rot, color=CARROT, parts=[rod(0.15 * size, size)], **more)


def face(p, at, r, mouth="smile", nose=True, eye=1.0, plain=False):
    """A face on the front of a head with radius `r` in the middle of `at`."""
    x, y, z = at
    for side in (-1, 1):
        p.ball(
            (0.13 * r * eye, 0.17 * r * eye, 0.09 * r),
            at=(x + side * 0.33 * r, y + 0.24 * r, z - 0.9 * r),
            detail=2,
            color=INK,
            look="gloss",
        )
    if mouth == "smile":
        for k in range(5):
            a = math.radians(-50 + 25 * k)
            p.ball(
                0.07 * r,
                at=(
                    x + 0.52 * r * math.sin(a),
                    y - 0.12 * r - 0.34 * r * math.cos(a),
                    z - (0.93 - 0.06 * abs(k - 2)) * r,
                ),
                detail=1,
                color=INK,
                parts=[orb(0.08 * r)] if k % 2 == 1 and not plain else False,
            )
    else:
        p.ball((0.17 * r, 0.24 * r, 0.1 * r), at=(x, y - 0.42 * r, z - 0.86 * r), detail=2, color=INK)
    if nose:
        carrot(p, (x, y + 0.02 * r, z - 1.35 * r), size=1.0 * r)


def twig(p, start, mid, end, thick=0.16):
    """An arm with two fingers."""
    p.tube(
        [start, mid, end],
        [thick, thick * 0.9, thick * 0.65],
        color=TWIG,
        material="Wood",
        parts=[
            rod(thick * 0.9, math.dist(a, b), tuple((i + j) / 2 for i, j in zip(a, b)), _lean(a, b))
            for a, b in ((start, end),)
        ],
    )
    way = [e - m for e, m in zip(end, mid)]
    for turn in (-0.45, 0.45):
        tip = (end[0] + 0.4 * way[0] - turn * way[1], end[1] + 0.4 * way[1] + turn * way[0], end[2] + 0.3 * way[2])
        p.tube([end, tip], [thick * 0.6, thick * 0.4], color=TWIG, parts=False)


def _lean(a, b):
    """The rotation that lays an upright rod along a-b (which lies in the plane of the front, more or less)."""
    dx, dy, dz = (j - i for i, j in zip(a, b))
    return (math.degrees(math.atan2(dz, math.hypot(dx, dy))), 0, math.degrees(math.atan2(-dx, dy)))


def body(p, low=1.7, mid=1.25, buttons=CANDY, scarf=CANDY, foot=True):
    """The two lower balls with buttons and scarf. Returns the height at which a head of radius 0.95 sits."""
    p.ball((low, 0.92 * low, low), at=(0, 0.8 * low, 0), detail=4, **SNOW)
    y = 1.5 * low + 0.72 * mid
    p.ball((mid, 0.94 * mid, mid), at=(0, y, 0), detail=4, **SNOW)
    for k in range(2):
        p.button(
            0.2,
            at=(0, y + 0.42 - 0.62 * k, -mid * (0.95 if k else 0.92)),
            rot=(-90 + (8 if k else 20), 0, 0),
            color=buttons,
            parts=[orb(0.18)],
        )
    top = y + 0.88 * mid
    if scarf:
        p.torus(0.74 * mid, 0.25, at=(0, top - 0.04, 0), color=scarf, material="Fabric", parts=[rod(0.9 * mid, 0.42)])
        p.box((0.46, 1.35, 0.2), at=(0.5, top - 0.7, -0.92 * mid), rot=(-8, 0, 9), color=scarf, material="Fabric")
    if foot:
        p.lathe(
            [(1.3 * low, 0), (1.15 * low, 0.2), (0.6 * low, 0.45), (0, 0.5)],
            smooth=True,
            segments=12,
            **SNOW,
            parts=False,
        )
    return top


def top_hat(p, at, rot=(0, 0, 0), size=1.0, band=CANDY):
    with p.group(at=at, rot=rot, scale=size):
        p.lathe(
            [(1.15, 0), (1.15, 0.18), (0.74, 0.24), (0.68, 1.0), (0.8, 1.6), (0, 1.62)],
            bevel=0.08,
            segments=16,
            color=NIGHT,
            material="Fabric",
            parts=[rod(1.12, 0.2, (0, 0.1, 0)), rod(0.72, 1.5, (0, 0.85, 0))],
        )
        p.cylinder(0.75, 0.36, at=(0, 0.45, 0), color=band, material="Fabric")


@prop("snowman_wave", file="frost")
def snowman_wave(p):
    """Waves. His carrot sits on top of his hat, and he has not noticed. 7 high."""
    y = body(p) + 0.72
    p.ball(0.95, at=(0, y, 0), detail=4, **SNOW)
    face(p, (0, y, 0), 0.95, nose=False)
    top_hat(p, (0.12, y + 0.7, 0), (0, 0, -8), 0.85)
    carrot(p, (0.35, y + 2.45, 0), (0, 0, -8), 1.0)
    twig(p, (1.1, 3.7, 0), (2.0, 4.0, 0), (2.5, 5.0, -0.1))
    wave = p.decor("Swing", (-1.1, 3.7, 0), (0, 0, 1), 1.6, amount=0.3)
    with p.group(decor=wave):
        twig(p, (-1.1, 3.7, 0), (-2.0, 4.3, 0), (-2.2, 5.5, -0.1))


@prop("snowman_headless", file="frost")
def snowman_headless(p):
    """Carries his head under his arm. The head is as surprised as you are. 5 high."""
    y = body(p, scarf=TEAL, buttons=TEAL)
    p.ball((0.55, 0.2, 0.55), at=(0, y + 0.06, 0), detail=2, **SNOW, parts=False)
    with p.group(at=(-1.85, 3.2, -0.55), rot=(0, 8, 14)):
        p.ball(0.92, detail=4, **SNOW)
        face(p, (0, 0, 0), 0.92, mouth="oh", eye=1.25)
        top_hat(p, (0, 0.72, 0), (0, 0, 6), 0.72, band=WINDOW)
    twig(p, (-1.0, 3.9, 0.3), (-2.4, 3.2, 0.5), (-2.5, 2.2, -0.9))
    twig(p, (1.1, 3.8, 0), (2.1, 3.4, -0.1), (2.3, 4.4, -0.3))


@prop("snowman_builder", file="frost")
def snowman_builder(p):
    """Builds things he should not: a bucket for a hat, a spanner in one hand and a spare nose in the other."""
    y = body(p, scarf=WINDOW, buttons=NIGHT) + 0.72
    p.ball(0.95, at=(0, y, 0), detail=4, **SNOW)
    face(p, (0, y, 0), 0.95)
    p.lathe(
        [(0.95, 0), (0.72, 1.25), (0, 1.27)],
        at=(-0.1, y + 0.55, 0),
        rot=(0, 0, 9),
        bevel=0.07,
        segments=16,
        look="metal",
        color="C9D6E4",
        material="Metal",
        parts=[rod(0.82, 1.2, (0, 0.6, 0))],
    )
    twig(p, (1.1, 3.7, 0), (2.0, 3.5, -0.4), (2.5, 4.3, -0.8))
    carrot(p, (2.75, 5.0, -0.9), (0, 0, -20), 1.3)
    turn = p.decor("Swing", (-1.1, 3.7, 0), (1, 0, 0), 1.3, amount=0.35)
    with p.group(decor=turn):
        twig(p, (-1.1, 3.7, 0), (-1.9, 3.3, -0.6), (-2.1, 3.9, -1.3))
        p.box((0.34, 2.0, 0.24), at=(-2.15, 4.6, -1.4), color="C9D6E4", look="metallic", material="Metal")
        p.torus(
            0.42,
            0.2,
            at=(-2.15, 5.75, -1.4),
            axis="z",
            color="C9D6E4",
            look="metallic",
            material="Metal",
            parts=[block((0.95, 0.6, 0.26))],
        )


@prop("snowman_dive", file="frost")
def snowman_dive(p):
    """Tried the ski jump himself: two boots and a round behind stick out of the snow, the hat lies beside. 4 high."""
    p.blob(
        [lump((0, 0.1, 0), (2.4, 0.9, 2.2)), lump((0.9, 0.1, -1.1), (1.2, 0.8, 1.1))],
        melt=0.5,
        triangles=260,
        floor=0,
        **SNOW,
    )
    p.ball((1.5, 1.35, 1.5), at=(0, 1.35, 0), detail=4, **SNOW)
    kick = p.decor("Swing", (0, 2.3, 0), (1, 0, 0), 0.9, amount=0.25)
    for side, d in ((-1, kick), (1, 0)):
        with p.group(at=(side * 0.6, 2.3, 0), rot=(0, 0, -side * 14), decor=d):
            p.cylinder(0.27, 1.2, foot=(0, 0, 0), color=TWIG, material="Wood")
            p.box((0.7, 0.9, 0.7), at=(0, 1.4, 0), bevel=0.2, color=CANDY)
            p.box((0.72, 0.5, 1.3), at=(0, 1.75, -0.3), bevel=0.2, color=CANDY)
    top_hat(p, (-2.6, 0.55, -0.9), (0, 0, 62), 0.9)


@prop("judges", file="frost")
def judges(p):
    """Three snowmen behind a long table hold up their marks; the last one marks everything with a carrot. 12 wide."""
    p.box((11.4, 0.4, 2.2), at=(0, 2.7, 0), look="planks", color="C98F4E", material="WoodPlanks")
    p.box((11, 2.4, 0.3), at=(0, 1.35, -0.85), look="planks", color=CANDY, material="WoodPlanks")
    p.blob(
        [lump((x, 2.95, 0.2 * math.sin(x)), (1.5, 0.24, 1.0)) for x in (-4.4, -1.6, 1.4, 4.3)],
        melt=0.4,
        triangles=260,
        **SNOW,
        parts=[block((11.5, 0.2, 2.3), (0, 2.95, 0))],
    )
    for i, (x, scarf) in enumerate(((3.7, WINDOW), (0, TEAL), (-3.7, "F0687A"))):
        lift = p.decor("Slide", (0, 0, 0), (0, 0.9, 0), 3.2, phase=0.3 * i, dwell=0.4)
        p.ball((1.35, 1.3, 1.25), at=(x, 3.4, 1.5), detail=3, **SNOW)
        p.torus(0.75, 0.24, at=(x, 4.45, 1.4), segments=14, color=scarf, material="Fabric", parts=[rod(0.9, 0.4)])
        p.ball(0.95, at=(x, 5.2, 1.35), detail=3, **SNOW)
        face(p, (x, 5.2, 1.35), 0.95, mouth="smile" if i != 1 else "oh", plain=True)
        with p.group(at=(x + 1.35, 5.0, -0.2), rot=(0, 0, -5 + 5 * i), decor=lift):
            p.cylinder(0.12, 2.2, foot=(0, -1.8, 0), color=WOOD, material="Wood")
            p.box((1.7, 1.9, 0.26), at=(0, 1.2, 0), bevel=0.12, color=CREAM, material="Wood")
            if i < 2:
                p.text3d("10" if i == 0 else "9", 1.25, at=(0, 0.6, -0.2), color=NIGHT)
            else:
                carrot(p, (0, 1.2, -0.25), (0, 0, 150), 1.4)


@prop("skater", file="frost")
def skater(p):
    """A wind-up snow lady on a padded puck, in a knitted skirt, with a key in her back. She glides sideways along X."""
    p.handmade = 0
    p.lathe(
        [(1.45, 0.12), (1.62, 0.3), (1.62, 1.0), (1.4, 1.2), (0, 1.22)],
        bevel=0.12,
        segments=18,
        tint=True,
        color=CANDY,
        material="Fabric",
        parts=[rod(1.6, 1.0, (0, 0.65, 0))],
    )
    p.torus(1.6, 0.14, at=(0, 0.65, 0), color=CREAM, parts=[rod(1.66, 0.24)])
    p.ball((1.05, 0.95, 1.05), at=(0, 1.9, 0), detail=4, **SNOW)
    p.lathe(
        [(1.75, 1.75), (1.8, 1.95), (0.7, 2.6), (0.5, 2.6)],
        bevel=0.08,
        segments=16,
        color="FBE3E0",
        material="Fabric",
        parts=[rod(1.7, 0.24, (0, 1.95, 0))],
    )
    p.ball((0.85, 0.8, 0.85), at=(0, 3.0, 0), detail=4, **SNOW)
    p.ball(0.72, at=(0, 4.2, 0), detail=4, **SNOW)
    face(p, (0, 4.2, 0), 0.72, plain=True)
    p.torus(0.52, 0.18, at=(0, 3.62, 0), tint=True, color=CANDY, material="Fabric", parts=[rod(0.64, 0.3)])
    p.ball((0.74, 0.5, 0.74), at=(0, 4.62, 0.08), detail=3, tint=True, color=CANDY, material="Fabric")
    p.ball(0.24, at=(0, 5.12, 0.1), detail=2, color=CREAM, material="Fabric")
    twig(p, (0.7, 3.2, 0), (1.5, 3.4, 0), (2.1, 4.0, 0), 0.13)
    twig(p, (-0.7, 3.2, 0), (-1.5, 3.3, 0), (-2.2, 3.1, 0), 0.13)
    turn = p.decor("Spin", (0, 2.9, 0), (0, 0, 1), 4)
    p.key(1.5, at=(0, 2.9, 0.75), rot=(0, 180, 0), decor=turn)


@prop("organist", file="frost")
def organist(p):
    """The snowman at the organ. Seen from behind most of the time; his hands never rest. 6 high, sits on a stool."""
    p.cylinder(1.1, 0.4, at=(0, 1.5, 0), color=CANDY, material="Fabric")
    for _ in p.repeat_circle(3, radius=0.7):
        p.cylinder(0.14, 1.4, foot=(0, 0, 0), color=WOOD, material="Wood")
    p.ball((1.45, 1.25, 1.35), at=(0, 2.75, 0), detail=4, **SNOW)
    p.ball(0.95, at=(0, 4.55, 0), detail=4, **SNOW)
    face(p, (0, 4.55, 0), 0.95)
    p.torus(0.7, 0.24, at=(0, 3.8, 0), color=TEAL, material="Fabric", parts=[rod(0.85, 0.4)])
    top_hat(p, (0, 5.25, 0), (6, 0, 0), 0.85)
    for side in (-1, 1):
        p.sheet(
            [(-0.5, 0), (0.5, 0), (0.24, -2.0), (0, -1.8), (-0.24, -2.0)],
            0.2,
            at=(side * 0.55, 2.9, 1.3),
            rot=(14, 0, side * 8),
            color=NIGHT,
            material="Fabric",
            parts=[block((0.75, 1.9, 0.2), (0, -0.95, 0))],
        )
        play = p.decor("Swing", (side * 1.1, 3.4, 0), (1, 0, 0), 0.75, amount=0.28, phase=0.5 if side > 0 else 0)
        with p.group(decor=play):
            twig(p, (side * 1.1, 3.4, 0), (side * 1.6, 3.5, -0.9), (side * 1.1, 3.2, -1.9))


@prop("sledge", file="frost")
def sledge(p):
    """A sledge full of parcels, 6.5 long. The front has curls."""
    for side in (-1, 1):
        p.tube(
            [
                (side * 1.3, 0.25, 3),
                (side * 1.3, 0.22, 0),
                (side * 1.3, 0.25, -2.4),
                (side * 1.3, 0.9, -3.5),
                (side * 1.3, 1.7, -3.2),
                (side * 1.3, 1.5, -2.8),
            ],
            0.2,
            color=CANDY,
            material="Metal",
            parts=[
                rod(0.2, 5.6, (side * 1.3, 0.25, 0.2), (90, 0, 0)),
                rod(0.2, 1.4, (side * 1.3, 0.7, -3.0), (55, 0, 0)),
                orb(0.34, (side * 1.3, 1.35, -3.3)),
            ],
        )
        for z in (-1.8, 0.2, 2.2):
            p.cylinder(0.14, 1.0, foot=(side * 1.3, 0.2, z), color=NIGHT, material="Metal")
    p.planks(
        (3.4, 0.3, 5.4), 4, run="z", across="x", at=(0, 1.2, 0.3), look="painted", color=WOOD, material="WoodPlanks"
    )
    for size, at, turn, color, band in (
        ((2.0, 1.6, 1.8), (-0.3, 1.35, 1.6), 8, TEAL, CREAM),
        ((1.6, 1.2, 1.6), (0.6, 1.35, -0.6), -14, CANDY, WINDOW),
        ((1.1, 0.9, 1.1), (-0.8, 1.35, -0.9), 24, WINDOW, CANDY),
        ((1.2, 0.9, 1.2), (-0.1, 2.95, 1.5), 32, CREAM, CANDY),
    ):
        with p.group(at=at, rot=(0, turn, 0)):
            w, t, d = size
            p.box(size, foot=(0, 0, 0), bevel=0.12, color=color)
            p.box((0.28, t + 0.06, d + 0.06), foot=(0, 0, 0), color=band, material="Fabric")
            p.box((w + 0.06, t + 0.05, 0.28), foot=(0, 0, 0), color=band, parts=False)
            p.ball((0.4, 0.22, 0.26), at=(0, t + 0.15, 0), rot=(0, 0, 20), detail=2, color=band, parts=False)
