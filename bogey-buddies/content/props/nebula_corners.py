"""Neon Nebula: small groups on the moon beside the tee. The toys have been out here all night, and it shows."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, lump, orb, rod, star

from .nebula_scenery import crystal
from .nebula_toys import CYAN, DEEP, HULL, INDIGO, LIME, ORANGE, PAINT, PINK, TIN, star_parts

DUST, HOLLOW, GOLD = "CFC8EE", "8A7FC4", "FFE27A"


def dust(p, *humps):
    """Soft humps of moon dust, (x, z, wide, high): whatever stands here has stood here for a while. The holes tint them
    in the colour of their ground."""
    lumps = [lump((x, 0, z), (wide, high, wide * 0.85)) for x, z, wide, high in humps]
    p.blob(lumps, melt=0.25, triangles=160, floor=0, color=DUST, material="Slate", tint=True, parts=False)


@prop("moon_flag", file="nebula")
def moon_flag(p):
    """Our flag on the moon, 7 tall: a golf ball with a smile. Without wind a wire holds it up, and it does so proudly."""
    p.cylinder(0.14, 7.0, foot=(1.6, -0.2, 0), segments=10, color=HULL, look="metallic")
    p.ball(0.3, at=(1.6, 6.95, 0), detail=2, color=GOLD, look="gloss")
    p.box((4.2, 0.14, 0.14), at=(-0.4, 6.55, 0), bevel=0.03, color=HULL)
    waves = [(-2.4 + 0.5 * i, 0.16 * math.sin(i * 1.25)) for i in range(9)]
    for (x0, z0), (x1, z1) in zip(waves, waves[1:]):
        turn = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
        p.box(
            (math.hypot(x1 - x0, z1 - z0) + 0.05, 2.6, 0.16),
            at=((x0 + x1) / 2, 5.2, (z0 + z1) / 2),
            rot=(0, turn, 0),
            bevel=0.03,
            color=PINK,
            parts=False,
        )
    p.box((4.0, 2.6, 0.2), at=(-0.4, 5.2, 0), color=PINK, bevel=0.02, mesh=False)
    # The ball laughs on both sides.
    for face in (-1, 1):
        z = face * 0.2
        p.cylinder(0.92, 0.16, at=(-0.45, 5.2, z), axis="z", bevel=0.03, segments=20, color=CREAM)
        for x in (-0.3, 0.3):
            p.ball((0.11, 0.17, 0.08), at=(x - 0.45, 5.38, z * 1.5), detail=1, color=INK, parts=face < 0)
        smile = [(math.sin(a) * 0.5 - 0.45, 5.22 - math.cos(a) * 0.5, z * 1.55) for a in (-0.9, -0.45, 0, 0.45, 0.9)]
        p.tube(smile, 0.06, color=INK, parts=[block((0.6, 0.12, 0.08), (-0.45, 4.8, z * 1.5))] if face < 0 else False)
    dust(p, (1.6, 0, 1.0, 0.5), (0.7, 0.35, 0.7, 0.25))


@prop("moon_helmet", file="nebula")
def moon_helmet(p):
    """A lost space helmet, 3 wide, that somebody has turned over and planted. The star flower likes it: it glows."""
    p.torus(1.05, 0.26, at=(0, 0.2, 0), segments=18, color=ORANGE, look="gloss", parts=[rod(1.25, 0.4)])
    p.lathe(
        [(0.8, 0.2), (1.35, 0.7), (1.55, 1.5), (1.4, 2.2), (1.16, 2.3), (1.16, 2.05), (0, 2.0)],
        segments=22,
        smooth=True,
        bevel=0,
        color=CREAM,
        look="gloss",
        parts=[rod(1.5, 1.9, (0, 1.25, 0))],
    )
    p.torus(1.3, 0.15, at=(0, 2.26, 0), segments=20, color=HULL, look="gloss", parts=False)
    p.cylinder(1.18, 0.14, at=(0, 2.06, 0), segments=16, color="6E5FB4", parts=[rod(1.2, 0.5, (0, 0, 0))])
    # The visor is a window onto the roots, with a drawn smile.
    p.ball((1.0, 0.62, 0.4), at=(0, 1.35, -1.28), detail=3, color="3A4AA0", look="gloss")
    p.box((0.55, 0.14, 0.06), at=(-0.32, 1.62, -1.6), rot=(18, 14, 10), bevel=0.02, color="CDEBFF", parts=False)
    p.cylinder(0.3, 0.3, at=(1.52, 1.2, 0), axis="x", segments=12, color=PINK, look="gloss")
    p.cylinder(0.3, 0.3, at=(-1.52, 1.2, 0), axis="x", segments=12, color=PINK, look="gloss")
    for x, z, high, size, color, lean in (
        (0.1, 0, 2.3, 0.85, GOLD, 4),
        (-0.6, 0.2, 1.3, 0.5, PINK, 20),
        (0.7, 0.15, 1.5, 0.55, CYAN, -20),
    ):
        with p.group(at=(x, 2.0, z), rot=(-6, 0, lean)):
            p.cylinder(0.09, high, foot=(0, 0, 0), segments=6, color=LIME)
            p.prism(
                star(size, size * 0.45),
                0.24,
                at=(0, high + size * 0.7, 0),
                bevel=0.05,
                color=color,
                look="neon",
                parts=[block((size * 1.15, size * 1.15, 0.24), (0, 0, 0), (0, 0, a)) for a in (0, 45)],
            )
            p.ball(
                (size * 0.28, size * 0.28, 0.16), at=(0, high + size * 0.7, -0.12), detail=1, color=CREAM, parts=False
            )
    dust(p, (0.9, 0.4, 1.3, 0.4), (-1.1, 0.3, 1.0, 0.3))


@prop("moon_rover", file="nebula")
def moon_rover(p):
    """A tiny tin rover, 5 long, wound up with a key. It has found a golf ball and has no idea what it is."""
    for x in (-1.35, 1.35):
        for z in (-1.35, 1.35):
            p.cylinder(0.78, 0.6, at=(x, 0.72, z), axis="x", bevel=0.14, segments=16, color=DEEP)
            p.cylinder(
                0.4, 0.68, at=(x, 0.72, z), axis="x", bevel=0.05, segments=10, color=LIME, look="gloss", parts=x * z > 0
            )
    p.box((2.1, 0.9, 3.7), at=(0, 1.35, 0), bevel=0.28, color=HULL, tint=True, **TIN)
    p.box((1.7, 0.75, 1.7), at=(0, 2.05, 0.75), bevel=0.24, color=INDIGO, **PAINT)
    p.box((1.8, 0.14, 1.5), at=(0, 2.62, 0.8), rot=(8, 0, 0), bevel=0.03, color="2747A8", look="gloss")
    for x in (-0.45, 0.45):
        p.box((0.05, 0.16, 1.45), at=(x, 2.63, 0.8), rot=(8, 0, 0), bevel=0.01, color=CYAN, parts=False)
    # The neck and the head: one lamp wide awake, the other one winks.
    p.cylinder(0.16, 1.5, at=(0, 2.4, -1.05), rot=(12, 0, 0), segments=8, color=HULL, look="metallic")
    with p.group(at=(0, 3.35, -1.35), rot=(-18, 8, -6)):
        p.box((1.7, 0.95, 0.85), bevel=0.24, color=ORANGE, **PAINT)
        p.cylinder(0.33, 0.2, at=(-0.42, 0.02, -0.45), axis="z", bevel=0.04, segments=14, color=CYAN, look="neon")
        p.cylinder(0.33, 0.2, at=(0.42, 0.02, -0.45), axis="z", bevel=0.04, segments=14, color=CYAN, look="neon")
        p.ball((0.13, 0.13, 0.06), at=(-0.36, -0.06, -0.58), detail=1, color=DEEP, parts=False)
        p.ball((0.13, 0.13, 0.06), at=(0.48, -0.06, -0.58), detail=1, color=DEEP, parts=False)
        p.cylinder(0.05, 0.8, at=(0.55, 0.8, 0.1), rot=(0, 0, -14), segments=6, color=HULL, parts=False)
        p.ball(0.16, at=(0.65, 1.22, 0.1), detail=1, color=PINK, look="neon", parts=False)
    # The arm with the ball.
    p.tube(
        [(0.55, 1.5, -1.7), (0.7, 1.55, -2.5), (0.35, 0.8, -3.0)],
        0.13,
        color=HULL,
        look="metallic",
        parts=[rod(0.15, 1.5, (0.55, 1.25, -2.4), (55, 0, 0))],
    )
    p.ball(0.5, at=(0.25, 0.5, -3.15), detail=2, color="FFFFFF", look="gloss")
    turn = p.decor("Spin", (0, 1.6, 1.8), (0, 0, 1), period=6)
    p.key(1.1, at=(0, 1.6, 1.8), rot=(0, 180, 0), color=GOLD, decor=turn)


@prop("moon_top", file="nebula")
def moon_top(p):
    """A tin spinning top, 4 wide, that has run out of spin and leans in the dust it dug itself."""
    with p.group(at=(0, 0.1, 0), rot=(0, 0, 24)):
        p.lathe(
            [(0, 0), (0.2, 0.1), (0.5, 0.75), (1.55, 1.35)],
            segments=24,
            bevel=0,
            smooth=True,
            color=INDIGO,
            look="gloss",
            parts=[rod(0.8, 0.9, (0, 0.8, 0))],
        )
        p.lathe(
            [(1.55, 1.35), (1.95, 1.75), (1.95, 2.0)],
            segments=24,
            bevel=0,
            smooth=True,
            color=GOLD,
            look="gloss",
            parts=[rod(1.9, 0.6, (0, 1.65, 0))],
        )
        p.lathe(
            [(1.95, 2.0), (1.75, 2.35), (1.1, 2.75)],
            segments=24,
            bevel=0,
            smooth=True,
            color=PINK,
            look="gloss",
            parts=[rod(1.6, 0.5, (0, 2.2, 0))],
        )
        p.lathe(
            [(1.1, 2.75), (0.6, 2.95), (0.28, 3.2), (0, 3.2)],
            segments=20,
            bevel=0,
            smooth=True,
            color=CREAM,
            look="gloss",
            parts=[rod(0.95, 0.5, (0, 2.65, 0))],
        )
        p.torus(1.97, 0.1, at=(0, 1.9, 0), segments=24, color=CREAM, look="gloss", parts=False)
        for _ in p.repeat_circle(6, radius=1.47):
            p.prism(
                star(0.34, 0.15), 0.1, at=(0, 2.52, 0), rot=(58, 0, 0), bevel=0, color=GOLD, look="neon", parts=False
            )
        p.cylinder(0.17, 1.4, foot=(0, 3.1, 0), segments=10, color=HULL, look="metallic")
        p.ball(0.42, at=(0, 4.6, 0), detail=2, color=ORANGE, look="gloss")
    dust(p, (0.1, 0.2, 1.4, 0.35), (-1.3, -0.4, 1.0, 0.4), (1.1, 0.9, 0.9, 0.3))


@prop("moon_blocks", file="nebula")
def moon_blocks(p):
    """Three tin building blocks, 2 studs each, with pictures of what one needs in space: a star, a moon, a golf ball."""

    def tin_block(at, rot, color, picture):
        with p.group(at=at, rot=rot):
            p.box((2.0, 2.0, 2.0), bevel=0.2, color=color, **PAINT)
            p.box((1.5, 1.5, 0.12), at=(0, 0, -0.98), bevel=0.03, color=CREAM)
            p.box((1.5, 0.12, 1.5), at=(0, 0.98, 0), bevel=0.03, color=CREAM, parts=False)
            p.box((0.12, 1.5, 1.5), at=(-0.98, 0, 0), bevel=0.03, color=CREAM, parts=False)
            if picture == "star":
                p.prism(star(0.6, 0.27), 0.1, at=(0, 0, -1.06), bevel=0, color=ORANGE, parts=star_parts(0.6, 0.12))
            elif picture == "moon":
                p.cylinder(0.55, 0.1, at=(0.05, 0, -1.06), axis="z", segments=16, bevel=0, color=GOLD)
                p.cylinder(0.46, 0.1, at=(0.3, 0.1, -1.09), axis="z", segments=14, bevel=0, color=CREAM)
            else:
                p.cylinder(0.55, 0.1, at=(0, 0, -1.06), axis="z", segments=16, bevel=0, color=CYAN)
                for x, y in ((-0.2, 0.15), (0.2, 0.15), (0, -0.2)):
                    p.ball((0.1, 0.1, 0.05), at=(x, y, -1.12), detail=1, color=INK, parts=False)

    tin_block((-1.2, 1.0, 0), (0, 12, 0), INDIGO, "moon")
    tin_block((1.35, 1.0, 0.25), (0, -14, 0), PINK, "ball")
    tin_block((-0.1, 3.0, 0.15), (0, 28, 0), "35B8A6", "star")
    p.ball(0.5, at=(0.2, 0.45, -1.7), detail=2, color=ORANGE, look="gloss")
    dust(p, (-1.9, 0.9, 1.0, 0.35), (2.2, 0.6, 1.0, 0.4))


@prop("moon_marbles", file="nebula")
def moon_marbles(p):
    """A bag of marbles, 3 wide, has tipped over: seven planets have run away, and one of them has taken its ring along."""
    with p.group(at=(0.9, 0.95, 0.5), rot=(0, 32, 0)):
        p.lathe(
            [
                (0, 0),
                (0.75, 0.1),
                (1.15, 0.8),
                (1.1, 1.6),
                (0.55, 2.3),
                (0.72, 2.75),
                (0.6, 2.75),
                (0.42, 2.3),
                (0, 2.25),
            ],
            at=(0, 0, 1.2),
            rot=(-90, 0, 0),
            segments=18,
            bevel=0,
            smooth=True,
            tint=True,
            color="7A4FD0",
            material="Fabric",
            parts=[orb((1.1, 1.3, 1.05), (0, 1.0, 0)), rod(0.62, 0.6, (0, 2.5, 0))],
        )
        p.torus(0.52, 0.1, at=(0, 0, -1.1), axis="z", segments=12, color=GOLD, parts=False)
        p.prism(star(0.5, 0.22), 0.1, at=(0, 1.1, 0.4), rot=(-90, 0, 0), bevel=0.01, color=GOLD, parts=False)
    for x, z, size, color, band in (
        (-0.3, -1.4, 0.62, ORANGE, "FFD0A0"),
        (-1.7, -0.6, 0.46, CYAN, "D8FBFF"),
        (0.6, -2.0, 0.36, LIME, "7ACB2C"),
        (-1.4, -2.0, 0.5, PINK, "FFC4EC"),
        (-2.8, -1.7, 0.4, GOLD, "E0A93E"),
    ):
        with p.group(at=(x, size, z), rot=(24, x * 40, 16)):
            p.ball(size, detail=2, color=color, look="gloss")
            p.torus(size * 0.96, size * 0.13, segments=12, color=band, look="gloss", parts=False)
    p.cylinder(0.95, 0.09, at=(-0.3, 0.62, -1.4), rot=(24, 12, 16), segments=20, bevel=0.02, color=CREAM, look="gloss")


@prop("moon_train", file="nebula")
def moon_train(p):
    """The end of a tin toy railway, 6 long: the little engine has run over the last sleeper and nods off in the dust."""
    for x in (-0.62, 0.62):
        p.box((0.16, 0.2, 3.6), at=(x, 0.42, 1.5), bevel=0.03, color=HULL, look="metallic")
    for i in range(4):
        p.box(
            (2.1, 0.2, 0.42),
            at=(0, 0.22, 0.1 + i),
            rot=(0, 3 * (-1) ** i, 0),
            bevel=0.05,
            color="8A5FB8",
            parts=i % 2 == 0,
        )
    with p.group(at=(0.15, 0.36, -0.9), rot=(-9, 14, 4)):
        p.box((1.7, 0.4, 3.4), at=(0, 0.75, 0), bevel=0.1, color=DEEP, **TIN)
        p.cylinder(0.78, 2.1, at=(0, 1.55, -0.55), axis="z", bevel=0.14, segments=18, color=PINK, **PAINT)
        p.cylinder(
            0.84, 0.2, at=(0, 1.55, -0.2), axis="z", bevel=0.04, segments=18, color=GOLD, look="gloss", parts=False
        )
        p.box((1.75, 1.9, 1.3), at=(0, 1.85, 1.05), bevel=0.16, color=INDIGO, **PAINT)
        p.box((2.0, 0.24, 1.6), at=(0, 2.86, 1.05), bevel=0.08, color=ORANGE, **PAINT)
        for side in (-1, 1):
            p.box((0.1, 0.75, 0.7), at=(side * 0.88, 2.15, 1.05), bevel=0.02, color=GOLD, look="neon", parts=False)
        p.lathe(
            [(0.24, 0), (0.24, 0.5), (0.42, 0.85), (0.3, 0.85), (0, 0.8)],
            at=(0, 2.2, -1.1),
            segments=12,
            bevel=0.02,
            color=GOLD,
            look="gloss",
            parts=[rod(0.34, 0.85, (0, 0.42, 0))],
        )
        for x in (-0.3, 0.3):  # its eyes are shut
            p.box((0.34, 0.1, 0.08), at=(x, 1.7, -1.63), rot=(0, 0, 12 if x < 0 else -12), bevel=0.02, color=CREAM)
        for x in (-0.86, 0.86):
            for z in (-1.05, 0.0, 1.05):
                p.cylinder(
                    0.46,
                    0.24,
                    at=(x, 0.5, z),
                    axis="x",
                    bevel=0.05,
                    segments=12,
                    color=GOLD,
                    look="gloss",
                    parts=z != 0 and x < 0,
                )
    dust(p, (0.5, -2.7, 1.5, 0.7), (-0.8, -2.3, 1.0, 0.45))


@prop("moon_geode", file="nebula")
def moon_geode(p):
    """A moon rock that has fallen in two halves, 5 wide. It has been full of light the whole time."""
    for x, turn, roll, size in ((-0.9, 30, 14, 1.55), (1.5, -38, -20, 1.1)):
        with p.group(at=(x, size * 0.72, 0.1 * turn / 30), rot=(-24, turn, roll)):
            shell = []
            for k in range(8):
                a = math.radians(45 * k + 12)
                far = size * (1 + 0.08 * math.sin(k * 2.4))
                shell += [
                    (far * math.cos(a), far * math.sin(a), -0.02),
                    (far * 0.86 * math.cos(a), far * 0.86 * math.sin(a), size * 0.62),
                ]
            p.facets(
                [*shell, (size * 0.2, 0.1, size * 1.05), (-size * 0.25, -0.1, size)],
                color="7F72BE",
                material="Slate",
                parts=[
                    rod(size * 0.98, size * 0.55, (0, 0, size * 0.26), (90, 0, 0)),
                    orb((size * 0.9, size * 0.9, size * 0.6), (0, 0, size * 0.5)),
                ],
            )
            p.cylinder(size * 0.9, 0.12, at=(0, 0, -0.05), axis="z", segments=14, bevel=0.02, color=CREAM)
            p.cylinder(
                size * 0.72, 0.1, at=(0, 0, -0.1), axis="z", segments=14, bevel=0.01, tint=True, color=PINK, look="neon"
            )
            for k in range(6):
                a = math.radians(60 * k + 20)
                far = 0.42 * size if k else 0
                base, high = size * 0.17, size * (0.42 + 0.14 * (k % 3))
                ring = [(base * math.cos(b), base * math.sin(b), 0) for b in (math.radians(72 * j) for j in range(5))]
                with p.group(
                    at=(far * math.cos(a), far * math.sin(a), -0.12), rot=(26 * math.sin(a), -26 * math.cos(a), 0)
                ):
                    p.facets(
                        [*ring, *((x_ * 0.8, y_ * 0.8, -high * 0.7) for x_, y_, _ in ring), (0, 0, -high)],
                        tint=True,
                        color=PINK,
                        look="gloss",
                        parts=[block((base * 1.5, base * 1.5, high), (0, 0, -high / 2))] if k < 2 else False,
                    )


@prop("crystal_d", file="nebula")
def crystal_d(p):
    """A tuft of thin crystal needles, 4 tall, like frozen grass."""
    spikes = [(0.1 * i - 0.3, 0.12 * (i % 3) - 0.1, 8 + 9 * (i % 4), i * 137, 4.2 - 0.33 * i, 0.27) for i in range(7)]
    for i, (x, z, lean, turn, high, wide) in enumerate(spikes):
        with p.group(at=(x, -0.3, z), rot=(0, turn, 0)), p.group(rot=(lean, 0, 0)):
            ring = [(math.cos(a) * wide, math.sin(a) * wide) for a in (math.radians(90 * k) for k in range(4))]
            points = [(a * 0.6, 0, b * 0.6) for a, b in ring] + [(a, high * 0.6, b) for a, b in ring] + [(0, high, 0)]
            bar = [block((wide * 1.3, high * 0.92, wide * 1.3), (0, high * 0.46, 0))] if i < 5 else False
            p.facets(points, tint=True, color=CYAN, look="gloss", parts=bar)


@prop("crystal_e", file="nebula")
def crystal_e(p):
    """Crystals like organ pipes with flat ends, 3 tall: six-sided steps for somebody small."""
    for x, z, high, wide in (
        (0, 0, 3.0, 0.72),
        (1.12, 0.35, 1.9, 0.62),
        (-1.05, 0.5, 2.3, 0.6),
        (0.45, -1.05, 1.2, 0.6),
        (-0.75, -0.75, 0.8, 0.5),
    ):
        with p.group(at=(x, -0.3, z), rot=(4 * z, 20 * x, -5 * x)):
            p.cylinder(
                wide,
                high + 0.3,
                foot=(0, 0, 0),
                segments=6,
                bevel=0.1,
                tint=True,
                color=LIME,
                look="gloss",
                parts=[block((wide * 1.6, high + 0.3, wide * 1.6), (0, high / 2 + 0.15, 0))],
            )
            p.cylinder(
                wide * 0.62,
                0.1,
                foot=(0, high + 0.27, 0),
                segments=6,
                bevel=0.02,
                color=CREAM,
                look="neon",
                parts=False,
            )
