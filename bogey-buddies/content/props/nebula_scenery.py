"""Neon Nebula: what lies around on the moon and hangs in its sky: stars, crystals, craters, screws, cheese, meteors ..."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM
from golfkit.shapes import block, chevron, gear, lump, orb, rod, softened, star, triangle

from .nebula_toys import CYAN, DEEP, HULL, INDIGO, LIME, ORANGE, PAINT, PINK, TIN, star_parts

MOON, SHADE = "B9AEE4", "8A7CC4"


@prop("glow_star", file="nebula")
def glow_star(p):
    """A glow-in-the-dark star like those on bedroom ceilings, 3 across. Upright, for the sky."""
    p.prism(star(1.8, 0.7), 0.45, bevel=0.14, tint=True, color="D8FF8A", look="neon", parts=star_parts(1.7))


@prop("glow_star_far", file="nebula")
def glow_star_far(p):
    """The same star for far away: its plain version is two squares with eight points between them."""
    squares = [block((2.3, 2.3, 0.45), (0, 0, 0), (0, 0, turn)) for turn in (0, 45)]
    p.prism(star(1.8, 0.7), 0.45, bevel=0, tint=True, color="D8FF8A", look="neon", parts=squares)


@prop("glow_moon", file="nebula")
def glow_moon(p):
    """A glow-in-the-dark crescent, 4 tall, for the sky."""
    outer = [(math.cos(a) * 2, math.sin(a) * 2) for a in (math.radians(d) for d in range(60, 301, 20))]
    inner = [(math.cos(a) * 1.55 + 0.75, math.sin(a) * 1.75) for a in (math.radians(d) for d in range(285, 74, -21))]
    chunks = [
        block((0.95, 1.5, 0.45), (math.cos(a) * 1.5, math.sin(a) * 1.5, 0), (0, 0, math.degrees(a)))
        for a in (math.radians(d) for d in (105, 142, 180, 218, 255))
    ]
    p.prism(softened(outer + inner, 0.12), 0.45, bevel=0.14, tint=True, color="FFE27A", look="neon", parts=chunks)


def crystal(p, spikes, color):
    """Cut stones that lean apart from one spot. Each is one glowing block with a dimmer foot in the parts version."""
    for x, z, lean, turn, high, wide in spikes:
        with p.group(at=(x, -0.3, z), rot=(0, turn, 0)), p.group(rot=(lean, 0, 0)):
            ring = [(math.cos(a) * wide, math.sin(a) * wide) for a in (math.radians(60 * k + 10) for k in range(6))]
            points = (
                [(px * 0.8, 0, pz * 0.8) for px, pz in ring]
                + [(px, high * 0.72, pz) for px, pz in ring]
                + [(wide * 0.15, high, 0)]
            )
            p.facets(
                points,
                color=color,
                tint=True,
                look="gloss",
                parts=[
                    block((wide * 1.45, high * 0.8, wide * 1.45), (0, high * 0.4, 0)),
                    block((wide * 1.0, wide * 1.0, wide * 1.0), (0, high * 0.8, 0), (45, 0, 35)),
                ],
            )


@prop("crystal_a", file="nebula")
def crystal_a(p):
    """Five cyan crystals, 5 tall."""
    crystal(
        p,
        (
            (0, 0, 4, 20, 5.2, 0.85),
            (0.9, 0.5, 24, 210, 3.4, 0.6),
            (-0.8, 0.4, 28, 130, 2.9, 0.55),
            (0.1, -0.9, 32, 0, 2.5, 0.5),
        ),
        CYAN,
    )


@prop("crystal_b", file="nebula")
def crystal_b(p):
    """A low pair of pink crystals."""
    crystal(p, ((0, 0, 14, 40, 3.2, 0.75), (0.8, -0.4, 30, 290, 2.3, 0.55)), PINK)


@prop("crystal_c", file="nebula")
def crystal_c(p):
    """A single tall crystal with a chip beside it."""
    crystal(p, ((0, 0, 7, 100, 4.3, 0.8), (-1.0, 0.5, 40, 60, 1.7, 0.45)), LIME)


@prop("crater_small", file="nebula")
def crater_small(p):
    """A round crater rim, 7 across, that sits on the ground."""
    p.lathe(
        [(3.6, -0.5), (3.2, 0.35), (2.7, 0.75), (2.2, 0.55), (1.9, 0.05), (0, -0.05), (0, -0.5)],
        smooth=True,
        segments=24,
        color=MOON,
        gradient=("9486CE", "D8D0F4"),
        wobble=0.02,
        material="Slate",
        look="painted",
        parts=[
            rod(3.45, 0.6, (0, 0.05, 0), color=SHADE),
            rod(2.95, 1.0, (0, 0.12, 0), color=MOON),
            rod(2.2, 0.1, (0, 0.63, 0), color="5F529A"),
        ],
    )


@prop("moon_rock", file="nebula")
def moon_rock(p):
    """A lump of moon with two dents, 4 wide."""
    p.blob(
        [
            lump((0, 0.9, 0), (1.9, 1.3, 1.6)),
            lump((1.1, 0.7, 0.6), (1.0, 0.9, 1.0)),
            lump((-0.9, 1.4, 0.2), (1.0, 0.9, 1.0)),
        ],
        melt=0.3,
        bumpy=0.12,
        triangles=420,
        color=MOON,
        gradient=("7A6CB8", "D4CBF2"),
        material="Slate",
        parts=[
            orb((1.9, 1.35, 1.6), (0, 0.85, 0)),
            orb((1.05, 0.9, 1.0), (1.2, 0.7, 0.6)),
            orb((1.0, 0.9, 1.0), (-0.9, 1.45, 0.2)),
        ],
    )
    p.cylinder(0.5, 0.2, at=(0.35, 1.35, -1.35), rot=(-68, 0, 0), color=SHADE, bevel=0.06, segments=14)


@prop("moon_cheese", file="nebula")
def moon_cheese(p):
    """A wedge of moon cheese with holes, 5 long. Somebody has tried it already."""
    wedge = softened([(-2.4, -1.7), (2.6, 0), (-2.4, 1.7)], 0.3)
    p.prism(
        wedge,
        2.2,
        at=(0, 1.1, 0),
        axis="y",
        bevel=0.18,
        color="FFD35C",
        gradient=("F0A93A", "FFE68A"),
        parts=triangle([(-2.4, -1.75), (2.7, 0), (-2.4, 1.75)], 2.2),
    )
    for x, y, z, r in (
        (-1.2, 1.5, -1.38, 0.42),
        (0.2, 0.8, -0.95, 0.32),
        (1.2, 1.6, -0.6, 0.25),
        (-0.4, 2.2, 0.3, 0.4),
        (-1.6, 2.2, -0.5, 0.3),
    ):
        up = y > 2
        p.cylinder(r, 0.14, at=(x, y, z), rot=(0, 0, 0) if up else (90, 18, 0), color="D98E2B", bevel=0.04, segments=14)


@prop("screw_big", file="nebula")
def screw_big(p):
    """A lost screw that lies on its side, 5 long."""
    with p.group(at=(0, 0.85, 0), rot=(0, 0, -78)):
        p.lathe(
            [(0, 1.6), (0.75, 1.55), (1.05, 1.9), (0.95, 2.25), (0, 2.4)],
            segments=20,
            color=HULL,
            smooth=False,
            bevel=0.08,
            parts=[rod(1.05, 0.7, (0, 2.0, 0))],
            **TIN,
        )
        p.cylinder(0.5, 3.6, at=(0, -0.1, 0), segments=14, color=HULL, **TIN)
        for k in range(5):
            p.torus(
                0.52,
                0.13,
                at=(0, 1.1 - 0.62 * k, 0),
                rot=(6, 0, 0),
                segments=14,
                color="8E9ADB",
                parts=[rod(0.64, 0.16, (0, 0, 0))] if k % 2 == 0 else False,
                **TIN,
            )
        p.cone(0.5, 0.9, at=(0, -2.3, 0), rot=(180, 0, 0), color=HULL, parts=False, **TIN)
        p.box((1.6, 0.16, 0.3), at=(0, 2.36, 0), bevel=0.04, color=DEEP)


@prop("nut_big", file="nebula")
def nut_big(p):
    """A lost nut, 3 across, leaning on nothing in particular."""
    ring = [(math.cos(math.radians(60 * k)) * 1.6, math.sin(math.radians(60 * k)) * 1.6) for k in range(6)]
    p.prism(
        softened(ring, 0.15),
        0.95,
        at=(0, 0.475, 0),
        axis="y",
        bevel=0.18,
        tint=True,
        color=ORANGE,
        parts=[block((1.6, 2.75, 0.95), (0, 0, 0), (0, 0, 60 * k)) for k in range(3)],
        **TIN,
    )
    p.cylinder(0.85, 1.0, at=(0, 0.5, 0), segments=18, color=DEEP, bevel=0.03)


@prop("oil_can", file="nebula")
def oil_can(p):
    """The robots' favourite drink: an oil can with a long spout and a heart of oil drops. Solid, 2.4 across, 3.6 tall."""
    p.cylinder(1.2, 1.9, foot=(0, 0, 0), bevel=0.2, segments=22, tint=True, color=ORANGE, **PAINT)
    p.cylinder(1.24, 0.3, at=(0, 1.0, 0), bevel=0.05, segments=22, color=CREAM)
    p.frustum(1.1, 0.35, 0.9, foot=(0, 1.85, 0), segments=20, color=HULL, parts=[rod(0.75, 0.8, (0, 0, 0))], **TIN)
    p.tube(
        [(0, 2.6, 0), (0.1, 3.3, 0), (0.7, 4.0, 0), (1.5, 4.3, 0)],
        [0.24, 0.2, 0.15, 0.12],
        color=HULL,
        look="metallic",
        parts=[rod(0.18, 2.1, (0.6, 3.5, 0), (0, 0, -45))],
    )
    p.solid("Cylinder", "Metal", (3, 2.4, 2.4), at=(0, 1.5, 0), rot=(0, 0, 90))


@prop("tin_planet", file="nebula")
def tin_planet(p):
    """A small planet on a wire, 5 across with its ring. The wire goes up 14 studs into the dark."""
    sway = p.decor("Swing", (0, 14, 0), (0, 0, 1), period=7, amount=0.05)
    with p.group(decor=sway):
        p.ball(1.9, detail=4, tint=True, color=ORANGE, look="gloss")
        with p.group(rot=(16, 0, 20)):
            p.lathe(
                [(2.4, -0.1), (3.3, -0.1), (3.3, 0.1), (2.4, 0.1), (2.4, -0.1)],
                segments=30,
                color=CREAM,
                bevel=0.05,
                look="gloss",
                parts=[rod(3.2, 0.2, (0, 0, 0))],
            )
        p.cylinder(0.3, 0.4, at=(0, 1.95, 0), color=HULL, parts=False, **TIN)
        p.cylinder(0.06, 12.0, at=(0, 8.0, 0), color=HULL)


@prop("neon_arrow", file="nebula")
def neon_arrow(p):
    """A sign with a big glowing arrow that points to the right of someone who looks at its front. 5.5 tall, three bulbs chase each other."""
    p.cylinder(0.9, 0.4, foot=(0, 0, 0), segments=18, color=DEEP, bevel=0.1, **TIN)
    p.cylinder(0.22, 3.0, foot=(0, 0.3, 0), color=HULL, **TIN)
    outline = [(-2.0, 0.65), (0.5, 0.65), (0.5, 0.0), (2.3, 1.1), (0.5, 2.2), (0.5, 1.55), (-2.0, 1.55)]
    shape = softened([(-x, y) for x, y in outline], 0.12)
    plain = [block((2.5, 0.9, 0.5), (0.75, 1.1, 0)), block((1.45, 1.45, 0.48), (-0.95, 1.1, 0), (0, 0, 45))]
    p.prism(
        shape.buffer(0.3),
        0.5,
        at=(0, 3.2, 0),
        bevel=0.12,
        color=DEEP,
        look="gloss",
        parts=[block((4.9, 2.7, 0.4), (0, 1.1, 0.1))],
    )
    p.prism(shape, 0.5, at=(0, 3.2, -0.16), bevel=0.1, tint=True, color=CYAN, look="neon", parts=plain)


@prop("star_box", file="nebula")
def star_box(p):
    """An open cardboard box full of glow stars, 3.2 cube."""
    with p.group(color="D9A36A", material="Cardboard"):
        p.box((3.2, 2.5, 3.2), foot=(0, 0, 0), bevel=0.1, taper=1.03)
        for side in p.mirror("x"):
            p.box((1.5, 0.18, 3.1), at=(2.1, 2.45, 0), rot=(0, 0, -30), bevel=0.05)
    for x, z, turn in ((-0.7, 0.4, 10), (0.6, -0.5, 60), (0.1, 0.7, 35)):
        p.prism(
            star(0.85, 0.42),
            0.4,
            at=(x, 2.75, z),
            rot=(-70, turn, 0),
            color=(LIME, "FFE27A", CYAN)[turn % 3],
            look="neon",
            bevel=0.1,
            parts=star_parts(0.9),
        )
    p.prism(star(0.8, 0.4), 0.14, at=(0, 1.3, -1.66), color=PINK, bevel=0.03, parts=star_parts(0.8, 0.14))


@prop("cable_reel", file="nebula")
def cable_reel(p):
    """A reel of glowing cable, 4 tall, its loose end curls away over the ground."""
    for side in p.mirror("x"):
        p.cylinder(2.0, 0.4, at=(1.2, 2.0, 0), axis="x", bevel=0.12, segments=24, color=INDIGO, **PAINT)
        p.cylinder(0.5, 0.2, at=(1.45, 2.0, 0), axis="x", segments=14, color=ORANGE, **PAINT)
    p.cylinder(1.45, 2.0, at=(0, 2.0, 0), axis="x", bevel=0.05, segments=22, tint=True, color=PINK, look="neon")
    p.tube(
        [(0.5, 0.75, -0.7), (0.6, 0.25, -1.8), (-0.6, 0.2, -3.0), (-2.2, 0.2, -2.6), (-3.2, 0.2, -3.6)],
        0.17,
        tint=True,
        color=PINK,
        look="neon",
        parts=[
            block((0.3, 0.3, 2.6), (0.1, 0.25, -2.0), (0, 24, 0)),
            block((2.8, 0.3, 0.3), (-1.9, 0.2, -3.0), (0, 12, 0)),
        ],
    )


@prop("gear_big", file="nebula")
def gear_big(p):
    """A cogwheel that turns, upright, 6 across; for walls and machines."""
    turn = p.decor("Spin", (0, 0, 0), (0, 0, 1), period=10)
    p.prism(
        gear(3.0, 10),
        0.7,
        bevel=0.14,
        tint=True,
        color=ORANGE,
        decor=turn,
        parts=[
            rod(2.45, 0.7, (0, 0, 0), (90, 0, 0)),
            *(block((6.0, 0.9, 0.68), (0, 0, 0), (0, 0, 36 * k)) for k in range(5)),
        ],
        **TIN,
    )
    p.cylinder(0.9, 1.0, axis="z", segments=18, color=DEEP, decor=turn, bevel=0.1, **TIN)


def meteor(p, top, top_color, seed):
    """A rock 10 or 11 wide with a flat top at y = 0, craggy below and with stone lips on both sides (X)."""
    wide, long = top
    p.blob(
        [
            lump((0, -1.9, 0), (wide * 0.48, 1.9, long * 0.5)),
            lump((wide * 0.22, -3.0, 0.9), (wide * 0.27, 1.8, long * 0.3)),
            lump((-wide * 0.24, -2.8, -1.0), (wide * 0.25, 1.6, long * 0.32)),
            lump((0.4 * seed, -4.2, 0), (1.9, 1.3, 1.8)),
        ],
        melt=0.5,
        bumpy=0.2,
        triangles=900,
        color=SHADE,
        gradient=("4E4290", "A79BDC"),
        material="Slate",
        parts=[
            orb((wide * 0.5, 2.0, long * 0.52), (0, -2.5, 0), color=SHADE),
            orb((wide * 0.27, 1.9, long * 0.3), (wide * 0.2, -3.0, 0.9), color="6E60AC"),
            orb((wide * 0.25, 1.7, long * 0.32), (-wide * 0.24, -2.9, -1.0), color="6E60AC"),
        ],
    )
    p.box(
        (wide, 0.9, long),
        at=(0, -0.45, 0),
        bevel=0.2,
        color=top_color,
        material="Sand" if top_color == MOON else "Fabric",
        parts=[block((wide, 0.9, long))],
    )
    for side in p.mirror("x"):
        for z, r in ((-long * 0.33, 0.72), (0, 0.85), (long * 0.33, 0.7)):
            p.ball(
                (0.55, r, long * 0.19), at=(wide / 2 - 0.3, 0.2, z), detail=3, color=MOON, material="Slate", wobble=0.02
            )


@prop("meteor_ride", file="nebula")
def meteor_ride(p):
    """The slow meteor you can ride: 10 x 9, arrows to both sides, a glowing edge at the front and back."""
    p.handmade = 0
    meteor(p, (10, 9), MOON, 1)
    # Two arrows on the dust show without a word that this one goes to and fro.
    p.cylinder(1.7, 0.1, at=(0, 0.05, 0), segments=24, color="8F80CA", bevel=0.02)
    for side in p.mirror("x"):
        with p.group(at=(2.9, 0.06, 0), rot=(0, -90, 0)):
            p.prism(
                chevron(3.2, 1.7, 0.75),
                0.12,
                axis="y",
                color=LIME,
                look="neon",
                parts=[
                    block((2.0, 0.7, 0.12), (0.72, 0, 0), (0, 0, -32)),
                    block((2.0, 0.7, 0.12), (-0.72, 0, 0), (0, 0, 32)),
                ],
            )
    for side in p.mirror("z"):
        p.box((8.6, 0.3, 0.3), at=(0, -0.12, -4.5), bevel=0.08, color=LIME, look="neon")
    for side in p.mirror("x"):
        p.solid("Box", "Stone", (0.7, 1.0, 9), at=(4.7, 0.4, 0))
    p.solid("Box", "Rough", (10, 1.2, 9), at=(0, -0.6, 0))


@prop("meteor_stop", file="nebula")
def meteor_stop(p):
    """A meteor that stands still, with felt on top: 11 x 8. The place to wait for the next ride."""
    p.handmade = 0
    meteor(p, (11, 8), "7484EA", -1)
    for side in p.mirror("z"):
        p.box((9.6, 0.3, 0.3), at=(0, -0.12, -4.0), bevel=0.08, color=CYAN, look="neon")
    for side in p.mirror("x"):
        p.solid("Box", "Stone", (0.8, 1.3, 8), at=(5.2, 0.45, 0))
    p.solid("Box", "Turf", (11, 1.2, 8), at=(0, -0.6, 0))
