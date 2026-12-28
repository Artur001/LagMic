"""The giant snowman of the last hole, in pieces that stand around the scarf and the slide of courses/frost/keep_your_head_on.py.
All pieces share one origin: the middle of his tummy on the ground; he looks along -Z."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, orb, rod

from .frost_people import CARROT, TWIG
from .frost_scenery import CANDY, NIGHT, SNOW

TUMMY, TUMMY_Y = 11.6, 6.0


@prop("giant_body", file="frost")
def giant_body(p):
    """Glass tummy with brass buttons, a collar of snow, twig arms, boots with room for a lane between them."""
    p.handmade = 0
    p.ball(TUMMY, at=(0, TUMMY_Y, 0), detail=6, look="glass", color="D6F0FF", parts=[orb(TUMMY)])
    p.lathe(
        [(6.6, 15.2), (7.6, 15.5), (7.4, 17.0), (5.6, 17.7), (0, 17.8)],
        bevel=0.4,
        smooth=True,
        segments=28,
        **SNOW,
        parts=[rod(7.4, 1.6, (0, 16.2, 0)), rod(5.8, 0.8, (0, 17.3, 0))],
    )
    p.torus(8.5, 0.95, at=(0, 14.6, 0), segments=32, color="D43C50", material="Fabric", parts=[rod(9.3, 1.7)])
    p.box((3.0, 5.2, 0.8), at=(5.2, 12.2, -8.4), rot=(-16, -30, 8), bevel=0.3, color="D43C50", material="Fabric")
    p.box((3.05, 0.9, 0.85), at=(5.05, 11.1, -8.85), rot=(-16, -30, 8), bevel=0.2, color=CREAM, material="Fabric")
    for y in (4.2, 7.6):
        z = -math.sqrt(TUMMY**2 - (y - TUMMY_Y) ** 2)
        p.button(
            1.15,
            at=(0, y + 2.2, z * 0.985),
            rot=(-90 + math.degrees(math.asin((y + 2.2 - TUMMY_Y) / TUMMY)), 0, 0),
            color=CANDY,
            parts=[rod(1.15, 0.4)],
        )
    for side in (-1, 1):
        # Boots with a fur edge, soles towards the green.
        x = side * 7.9
        p.box(
            (5.0, 3.0, 7.4),
            foot=(x, -1.4, -11.0),
            bevel=1.0,
            color=NIGHT,
            parts=[block((5, 2.8, 6.6), (0, 0, 0.4)), rod(2.5, 2.8, (0, 0, -2.9))],
        )
        p.box(
            (5.3, 0.7, 7.8),
            foot=(x, -1.7, -11.0),
            bevel=0.3,
            color="152A44",
            material="Wood",
            parts=[block((5.3, 0.6, 7.4))],
        )
        p.lathe(
            [(2.4, 0), (2.7, 0.5), (2.4, 1.1), (0, 1.15)],
            at=(x, 1.3, -9.4),
            bevel=0.3,
            segments=16,
            color=CREAM,
            material="Fabric",
            parts=[rod(2.5, 1.0, (0, 0.55, 0))],
        )
        arm = p.decor("Swing", (side * 7.5, 13.5, 0), (0, 0, 1), 5, amount=0.09, phase=0.5 if side > 0 else 0)
        a, b, c = (side * 7.5, 13.5, 0), (side * 15, 18, -1.5), (side * 19.5, 25.5, -2.5)
        with p.group(decor=arm):
            p.tube(
                [a, b, c],
                [0.85, 0.7, 0.5],
                color=TWIG,
                material="Wood",
                parts=[
                    rod(0.7, 8.9, (side * 11.2, 15.75, -0.75), (11, 0, -side * 59)),
                    rod(0.55, 8.8, (side * 17.2, 21.75, -2), (6, 0, -side * 31)),
                ],
            )
            for dx, dy in ((-2.6, 2.6), (0.6, 3.6), (3.0, 1.6)):
                p.tube(
                    [c, (c[0] + side * dx, c[1] + dy, c[2])],
                    [0.42, 0.26],
                    color=TWIG,
                    material="Wood",
                    parts=[
                        rod(
                            0.32,
                            math.hypot(dx, dy),
                            (c[0] + side * dx / 2, c[1] + dy / 2, c[2]),
                            (0, 0, -side * math.degrees(math.atan2(dx, dy))),
                        )
                    ],
                )
            p.ball((1.5, 1.8, 1.0), at=(c[0], c[1] - 0.4, c[2]), detail=3, color=CANDY, material="Fabric")


@prop("giant_head", file="frost")
def giant_head(p):
    """His head. It rides on a hop of the hole; the surprise is painted on. Middle of the head at y = 24."""
    p.handmade = 0
    p.ball((7.3, 6.9, 7.3), at=(0, 24, 0), detail=6, **SNOW)
    for side in (-1, 1):
        p.ball((1.15, 1.6, 0.6), at=(side * 2.5, 25.8, -6.6), detail=4, color=INK, look="gloss")
        p.ball((0.4, 0.45, 0.25), at=(side * 2.5 - 0.35, 26.5, -7.05), detail=2, color="FFFFFF")
        p.tube(
            [(side * 1.3, 29.0, -5.3), (side * 2.5, 29.2, -5.0), (side * 3.9, 28.0, -5.1)],
            0.34,
            color=TWIG,
            parts=[rod(0.32, 2.6, (side * 2.6, 28.8, -5.3), (0, 0, 90))],
        )
        p.ball((1.2, 0.75, 0.4), at=(side * 4.7, 22.9, -5.3), rot=(0, -side * 40, 0), detail=3, color="F9B8B4")
    p.lathe(
        [(1.35, 0), (1.2, 1.4), (0.75, 4.4), (0.18, 6.4), (0, 6.5)],
        at=(0, 24.2, -6.8),
        rot=(-96, 0, 5),
        bevel=0.15,
        segments=16,
        color=CARROT,
        parts=[rod(1.2, 2.4, (0, 1.2, 0)), rod(0.8, 2.4, (0, 3.4, 0)), rod(0.4, 1.8, (0, 5.4, 0))],
    )
    p.ball((1.1, 1.45, 0.5), at=(0, 20.9, -6.1), rot=(22, 0, 0), detail=4, color=INK)
    p.ball((0.7, 0.55, 0.3), at=(0, 20.2, -6.35), rot=(26, 0, 0), detail=2, color=CANDY, parts=False)
    # Ear muffs, because the wind up here is cold.
    p.torus(
        7.35,
        0.45,
        at=(0, 24.4, 0.6),
        axis="z",
        segments=28,
        color=CANDY,
        parts=[
            rod(0.42, 6.2, (-5.4, 5.1, 0), (0, 0, -47)),
            rod(0.42, 6.2, (5.4, 5.1, 0), (0, 0, 47)),
            rod(0.42, 4.4, (0, 7.35, 0), (0, 0, 90)),
        ],
    )
    for side in (-1, 1):
        p.ball((1.2, 2.3, 2.3), at=(side * 7.4, 24.2, 0.4), detail=4, color=CANDY, material="Fabric")


@prop("giant_hat", file="frost")
def giant_hat(p):
    """His top hat, on its side: the lane runs through it, in at the brim (+Z). The floor is y = 0; 5 high inside."""
    p.handmade = 0
    p.lathe(
        [(7.0, 0), (7.0, 0.6), (4.9, 0.8), (4.7, 5.5), (4.3, 5.5), (4.4, 0.7), (4.4, 0)],
        at=(0, 2.4, 2.4),
        rot=(-90, 0, 0),
        bevel=0.2,
        segments=30,
        color=NIGHT,
        material="Fabric",
        parts=_hat_rings(),
    )
    p.torus(
        4.75,
        0.5,
        at=(0, 2.4, 1.1),
        axis="z",
        segments=28,
        color=CANDY,
        material="Fabric",
        parts=_ring(4.95, 1.4, 8, (0, 0, 0)),
    )


def _ring(radius, deep, count, at):
    """Blocks around a round opening that looks along Z."""
    wide = 2 * math.pi * radius / count * 1.08
    return [
        block(
            (wide, 0.5, deep),
            (at[0] + radius * math.sin(a), at[1] + radius * math.cos(a), at[2]),
            (0, 0, -math.degrees(a)),
        )
        for a in (math.tau * k / count for k in range(count))
    ]


def _hat_rings():
    """The brim and the pipe of the hat; relative to the lathe, whose axis is Y."""
    parts = []
    for radius, tall, high, thick in ((5.7, 2.4, 0.3, 0.5), (4.6, 0.5, 3.2, 4.6)):
        for k in range(10):
            a = math.tau * k / 10
            wide = 2 * math.pi * (radius + tall / 2) / 10 * 1.05
            parts.append(
                block((wide, thick, tall), (radius * math.sin(a), high, radius * math.cos(a)), (0, math.degrees(a), 0))
            )
    return parts
