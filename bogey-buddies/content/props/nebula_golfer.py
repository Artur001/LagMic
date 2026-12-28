"""The running joke of the nebula: a tin robot who wants to be a golfer. Every hole shows what happens to him next, and on the
last one he holds his club the right way round at last. His first picture, `robot_golfer`, is in nebula_toys.py."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, lump, orb, rod, star

from .nebula_toys import arm, head, limb_rods, robot, star_parts

PINK, LIME, CYAN, ORANGE, GOLD = "FF4FD8", "B6FF4A", "22E3FF", "FF9A3D", "FFD34A"
PAINT = {"look": "gloss"}


def club(p, grip, blade, turn=(0, 0, 0), decor=0):
    """A golf club from the end of its grip to its head."""
    part = tuple(grip[i] + (blade[i] - grip[i]) * 0.24 for i in range(3))
    p.tube([grip, blade], 0.13, color=CREAM, look="painted", parts=limb_rods(grip, blade), decor=decor)
    p.tube([grip, part], 0.2, color=INK, parts=False, decor=decor)
    p.box((1.7, 0.75, 0.6), at=blade, rot=turn, bevel=0.2, color=ORANGE, decor=decor, **PAINT)


@prop("robot_float", file="nebula")
def robot_float(p):
    """Moon Hop: he swung, and off he went. He rows with his arms in the air, his club sails on without him."""
    with p.group(at=(0, 0, 0), rot=(24, 0, 26)):
        robot(p, PINK, LIME)
        arm(p, (1.7, 4.0, 0), (2.9, 4.6, -0.3), (3.3, 5.9, -0.7))
        arm(p, (-1.7, 4.0, 0), (-2.9, 3.9, -0.3), (-4.0, 4.7, -0.7))
    spin = p.decor("Spin", (5.6, 6.6, -1), (0, 0, 1), period=11)
    club(p, (3.4, 5.2, -1), (7.6, 8.2, -1), (0, 0, 35), decor=spin)


@prop("robot_dizzy", file="nebula")
def robot_dizzy(p):
    """Loop the Loop: he tried it on foot. Now he stands on his head, and three stars go round him."""
    with p.group(at=(0, 7.0, 0), rot=(0, 0, 180)):
        robot(p, PINK, LIME)
        arm(p, (1.7, 4.0, 0), (2.9, 4.9, -0.3), (3.2, 6.6, -0.7))
        arm(p, (-1.7, 4.0, 0), (-2.9, 4.9, -0.3), (-3.2, 6.6, -0.7))
    whirl = p.decor("Spin", (0, 1.6, 0), (0.12, 1, 0), period=3.6)
    for i, color in enumerate((GOLD, LIME, CYAN)):
        a = math.radians(120 * i)
        with p.group(at=(2.6 * math.sin(a), 1.7, 2.6 * math.cos(a)), rot=(0, 120 * i, 0)):
            p.prism(
                star(0.6, 0.28),
                0.25,
                color=color,
                look="neon",
                decor=whirl,
                parts=[block((0.8, 0.8, 0.2), (0, 0, 0), (0, 0, 45))],
            )
    club(p, (4.6, 0.25, -3.4), (-1.2, 0.35, -3.2), (0, 6, 0))


@prop("robot_boxed", file="nebula")
def robot_boxed(p):
    """Robot Works: the packers packed him too. He looks out of a box of stars and waves with the wrong end of his club."""
    with p.group(color="D9A36A", look="painted", material="Cardboard"):
        for side in p.mirror("z"):
            p.box((5.4, 3.4, 0.3), foot=(0, 0, -2.05), bevel=0.06)
        for side in p.mirror("x"):
            p.box((0.3, 3.4, 4.0), foot=(2.55, 0, 0), bevel=0.06)
            p.box((1.7, 0.25, 4.0), at=(3.3, 3.25, 0), rot=(0, 0, -28), bevel=0.06)
    p.prism(star(0.95, 0.45), 0.12, at=(0, 1.7, -2.25), color=PINK, look="painted", parts=star_parts(1.0, 0.12))
    p.box((4.9, 1.0, 3.8), foot=(0, 1.9, 0), bevel=0.3, color=LIME, look="neon")
    for x, y, z, turn, color in ((-1.7, 3.2, -1.2, 24, GOLD), (1.9, 3.1, -1.1, -18, CYAN), (1.7, 3.2, 1.2, 40, PINK)):
        p.prism(
            star(0.85, 0.4), 0.3, at=(x, y, z), rot=(-30, 0, turn), color=color, look="neon", parts=star_parts(0.9, 0.3)
        )
    with p.group(at=(0, -2.3, 0)):
        head(p, LIME)
    wave = p.decor("Swing", (2.2, 2.8, 0), (0, 0, 1), period=2.2, amount=0.2)
    with p.group(decor=wave):
        p.tube(
            [(2.2, 2.8, 0), (2.9, 4.4, -0.3)],
            0.27,
            color="C9D2F0",
            look="metallic",
            parts=limb_rods((2.2, 2.8, 0), (2.9, 4.4, -0.3)),
        )
        p.ball(0.46, at=(2.9, 4.5, -0.3), detail=3, color=ORANGE, **PAINT)
    club(p, (2.75, 7.8, -0.5), (3.0, 3.6, -0.2), (0, 0, 90), decor=wave)


@prop("robot_fisher", file="nebula")
def robot_fisher(p):
    """Crater Bowl: a club makes a fine fishing rod, if there is nothing but stars to catch. He has got one on the line."""
    robot(p, PINK, LIME)
    arm(p, (1.7, 4.0, 0), (1.9, 2.9, -1.2), (0.5, 3.0, -2.1))
    arm(p, (-1.7, 4.0, 0), (-1.9, 3.1, -1.4), (-0.3, 3.5, -2.9))
    club(p, (0.9, 2.7, -1.5), (-1.0, 6.2, -7.4), (-30, 18, 0))
    bob = p.decor("Slide", (0, 0, 0), (0, 0.8, 0), period=3.4)
    p.cylinder(0.07, 4.6, at=(-1.0, 3.7, -7.4), color=CREAM, look="painted")
    p.prism(
        star(1.0, 0.47),
        0.35,
        at=(-1.0, 0.9, -7.4),
        rot=(0, 20, 12),
        color=GOLD,
        look="neon",
        decor=bob,
        parts=star_parts(1.05, 0.35),
    )


@prop("robot_rider", file="nebula")
def robot_rider(p):
    """Meteor Belt: he has found a meteor of his own and paddles it with his club."""
    p.blob(
        [
            lump((0, -1.5, 0), (3.6, 1.6, 3.2)),
            lump((1.0, -2.7, 0.4), (1.9, 1.3, 1.7)),
            lump((-1.6, -2.3, -0.4), (1.5, 1.2, 1.5)),
        ],
        melt=0.4,
        bumpy=0.18,
        triangles=700,
        color="7D6EBB",
        gradient=("4E4290", "B7AEDC"),
        parts=[
            orb((3.6, 1.6, 3.2), (0, -1.5, 0), color="8C80CB"),
            orb((2.0, 1.4, 1.8), (0.7, -2.7, 0.3), color="6E60AC"),
        ],
    )
    p.cylinder(2.5, 0.4, at=(0, -0.15, 0), segments=20, bevel=0.1, color="B7AEDC", look="painted")
    robot(p, PINK, LIME)
    stroke = p.decor("Swing", (1.4, 3.4, -1.4), (1, 0, 0), period=3, amount=0.22)
    arm(p, (1.7, 4.0, 0), (2.3, 3.4, -0.8), (2.0, 2.6, -1.6))
    arm(p, (-1.7, 4.0, 0), (-1.5, 3.9, -1.5), (0.4, 4.5, -1.9))
    club(p, (-0.4, 5.6, -1.8), (4.6, -0.8, -1.4), (0, 0, -52), decor=stroke)


@prop("robot_champion", file="nebula")
def robot_champion(p):
    """The Star Machine: at last! The club is the right way round, and the biggest star of the shelf is his."""
    p.cylinder(3.0, 0.9, foot=(0, 0, 0), segments=28, bevel=0.2, color="5B45C8", **PAINT)
    p.torus(3.0, 0.18, at=(0, 0.75, 0), segments=30, color=CYAN, look="neon", parts=[rod(3.06, 0.2, (0, 0, 0))])
    with p.group(at=(0, 0.9, 0)):
        robot(p, PINK, LIME, hat=True)
        with p.group(at=(0.15, 6.75, 0), rot=(0, 0, 4)):
            p.cone(0.85, 1.9, foot=(0, 0, 0), color=GOLD, **PAINT)
            p.ball(0.36, at=(0, 1.95, 0), detail=2, color=PINK, look="neon")
        arm(p, (-1.7, 4.0, 0), (-2.7, 5.1, -0.2), (-2.6, 6.7, -0.5))
        hop = p.decor("Swing", (-2.6, 6.7, -0.5), (0, 0, 1), period=1.6, amount=0.16)
        p.prism(
            star(1.7, 0.8), 0.6, at=(-2.6, 8.5, -0.5), color=GOLD, look="neon", decor=hop, parts=star_parts(1.8, 0.6)
        )
        arm(p, (1.7, 4.0, 0), (2.6, 3.3, -0.4), (2.5, 3.3, -1.5))
        club(p, (2.4, 4.3, -1.3), (3.0, -0.4, -2.5), (0, 90, 0))
    p.effect("confetti_idle", (0, 9.5, 0))
