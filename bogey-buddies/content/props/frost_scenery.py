"""Scenery of Frosty Hollow: pines and birches under thick snow, lamps, lights and washing on lines, owls, logs, cocoa."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK, WOOD
from golfkit.shapes import block, lump, orb, rod

SNOW = {"color": "F4F8FF", "gradient": ("CFE1F6", "FBFDFF"), "material": "Snow"}
PINE, PINE_DARK, CANDY, WINDOW, NIGHT = "2F6B4F", "25573F", "E8465A", "FFB950", "27496D"
CHOCOLATE, ICE = "6B4630", "A9DDF5"
PASTEL = ("E8465A", "FFC66B", "3A93A7", "F4F8FF")


def _pine(p, height, width, tiers, lean=0.0, green=PINE):
    """Skirts of needles with a cushion of snow on each; `lean` moves the top sideways."""
    p.cylinder(0.11 * width, 0.25 * height, foot=(0, 0, 0), color="7A5238", material="Wood")
    low = 0.13 * height
    step = (height - low) / (tiers + 0.55)
    for i in range(tiers):
        share = i / tiers
        r = width / 2 * (1 - 0.72 * share)
        tall = step * 1.55
        y, x = low + step * i, lean * share * share
        with p.group(at=(x, y, 0), rot=(0, 47 * i, -lean * 3.2 * share)):
            p.lathe(
                [(0.72 * r, -0.1), (r, 0.12), (0.93 * r, 0.42), (0.2 * r, tall)],
                bevel=0.12,
                segments=11,
                color=green,
                gradient=(PINE_DARK, "4C9170"),
                wobble=0.02,
                material="Grass",
                parts=[rod(r, 0.62 * step, (0, 0.31 * step, 0))],
            )
            lumps = [lump((0, 0.62 * tall, 0), (0.5 * r, 0.42 * tall, 0.5 * r))]
            for k in range(5):
                a = math.tau * k / 5 + p.random.uniform(-0.3, 0.3)
                far = r * p.random.uniform(0.56, 0.68)
                lumps.append(
                    lump((far * math.cos(a), 0.42 * tall, far * math.sin(a)), (0.32 * r, 0.22 * tall, 0.32 * r))
                )
            top = [rod(0.8 * r, 0.42 * step, (0, 0.8 * step, 0))]
            p.blob(
                lumps,
                melt=0.3 * r,
                triangles=170,
                **SNOW,
                parts=top + ([orb((0.62 * r, 0.8 * r, 0.62 * r), (0, 1.05 * step, 0))] if i == tiers - 1 else []),
            )


@prop("pine_a", file="frost")
def pine_a(p):
    """A tall pine, 14 high."""
    _pine(p, 14, 8, 4)


@prop("pine_b", file="frost")
def pine_b(p):
    """A round little pine, 8 high."""
    _pine(p, 8, 6, 3, green="37805E")


@prop("pine_c", file="frost")
def pine_c(p):
    """A pine whose tip nods under its snow, 11 high."""
    _pine(p, 11, 6.4, 4, lean=1.7)


@prop("birch_a", file="frost")
def birch_a(p):
    """A bare birch with snow in its forks."""
    p.tube(
        [(0, 0, 0), (0.25, 3, 0.1), (-0.1, 6.5, 0), (0.3, 10, 0.1)],
        [0.55, 0.45, 0.34, 0.16],
        color="F1ECE2",
        material="Wood",
        parts=[rod(0.45, 5.2, (0.1, 2.6, 0), (0, 0, -2)), rod(0.3, 5, (0.05, 7.4, 0), (0, 0, -3))],
    )
    for y, turn in ((1.2, 20), (2.9, 160), (4.4, 70), (6.0, 250)):
        r = 0.55 - 0.035 * y
        p.box(
            (0.75, 0.24, 0.16),
            at=(0.12 + r * math.sin(math.radians(turn)), y, r * math.cos(math.radians(turn))),
            rot=(0, turn, 0),
            color="4A4550",
            parts=False,
        )
    for y, turn, long in ((4.6, 10, 3.0), (5.8, 190, 2.8), (7.2, 80, 2.2), (8.0, 280, 1.9)):
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        end = (0.1 + long * c, y + 0.75 * long, long * s)
        mid = (0.1 + 0.6 * long * c, y + 0.28 * long, 0.6 * long * s)
        p.tube(
            [(0.1, y, 0), mid, end],
            [0.24, 0.19, 0.12],
            color="E6DFD2",
            material="Wood",
            parts=[rod(0.17, 1.2 * long, tuple((a + b) / 2 for a, b in zip((0.1, y, 0), end)), (0, -turn, -53))],
        )
        p.blob(
            [lump(mid, (0.62, 0.36, 0.62)), lump(end, (0.75, 0.6, 0.75))],
            melt=0.3,
            triangles=130,
            **SNOW,
            parts=[orb((0.8, 0.6, 0.8), end)],
        )
    p.blob([lump((0.3, 10.1, 0.1), (0.8, 0.6, 0.8))], triangles=90, **SNOW)
    p.blob([lump((0, 0.05, 0), (1.5, 0.5, 1.4))], triangles=90, floor=0, **SNOW)


@prop("snow_pile", file="frost")
def snow_pile(p):
    """A heap with a shovel in it, 5 wide."""
    p.blob(
        [
            lump((0, 0.5, 0), (2.4, 1.6, 1.9)),
            lump((1.4, 0.2, 0.6), (1.5, 1.0, 1.3)),
            lump((-1.5, 0.1, 0.4), (1.4, 0.9, 1.2)),
        ],
        melt=0.6,
        triangles=420,
        floor=0,
        **SNOW,
        parts=[
            orb((2.4, 1.7, 1.9), (0, 0.4, 0)),
            orb((1.6, 1.1, 1.4), (1.5, 0.2, 0.6)),
            orb((1.5, 1.0, 1.2), (-1.5, 0.1, 0.4)),
        ],
    )
    with p.group(at=(0.3, 1.6, -0.3), rot=(16, 20, -14)):
        p.cylinder(0.14, 3.2, foot=(0, 0, 0), color=WOOD, material="Wood")
        p.box((1.3, 0.24, 0.26), at=(0, 3.25, 0), color=CANDY)


@prop("snow_lump", file="frost")
def snow_lump(p):
    """A soft hump to strew about."""
    p.blob(
        [lump((0, 0.1, 0), (1.5, 0.8, 1.2)), lump((0.9, 0, 0.4), (0.9, 0.5, 0.8))],
        melt=0.5,
        triangles=160,
        floor=0,
        **SNOW,
        parts=[orb((1.7, 0.8, 1.2), (0.2, 0.1, 0.1))],
    )


@prop("lamp_hat", file="frost")
def lamp_hat(p):
    """A street lamp that wears a bobble hat and a scarf, 9 high. The light itself comes from the hole."""
    p.lathe(
        [(0.85, 0), (0.8, 0.35), (0.42, 0.6), (0.3, 1.2)],
        bevel=0.08,
        segments=14,
        color=NIGHT,
        material="Metal",
        parts=[rod(0.75, 0.6, (0, 0.3, 0))],
    )
    p.cylinder(0.24, 5.6, foot=(0, 0.8, 0), color=NIGHT, material="Metal")
    p.torus(0.42, 0.2, at=(0, 4.9, 0), color=CANDY, material="Fabric", parts=[rod(0.55, 0.45)])
    p.box((0.5, 1.5, 0.22), at=(0.34, 4.1, -0.42), rot=(0, 0, 7), color=CANDY, material="Fabric")
    p.lathe(
        [(0.35, 6.2), (0.62, 6.4), (0.95, 7.7), (0.8, 7.85)],
        bevel=0.06,
        segments=12,
        look="neon",
        color=WINDOW,
        parts=[rod(0.8, 1.5, (0, 7.05, 0))],
    )
    p.cylinder(0.5, 0.3, at=(0, 6.25, 0), color=NIGHT, material="Metal", parts=False)
    for _ in p.repeat_circle(4, radius=0.78):
        p.box((0.14, 1.6, 0.14), at=(0, 7.05, 0), rot=(0, 0, 10), color=NIGHT, parts=False)
    p.torus(0.92, 0.3, at=(0, 7.95, 0), color=CREAM, material="Fabric", parts=[rod(1.1, 0.55)])
    p.lathe(
        [(0.98, 8.0), (0.9, 8.6), (0.42, 9.2), (0, 9.3)],
        bevel=0.2,
        smooth=True,
        segments=14,
        color=CANDY,
        material="Fabric",
        parts=[orb((0.95, 1.25, 0.95), (0, 8.15, 0))],
    )
    p.ball(0.42, at=(0.1, 9.5, 0), color=CREAM, material="Fabric")


@prop("string_lights", file="frost")
def string_lights(p):
    """Warm bulbs on a wire, 12 wide; hangs from (-6, 0, 0) and (6, 0, 0)."""
    p.handmade = 0

    def sag(x):
        return -1.9 * (1 - (x / 6) ** 2)

    p.tube(
        [(x, sag(x), 0) for x in range(-6, 7, 2)],
        0.07,
        color=INK,
        parts=[rod(0.06, 6.4, (s * 3, -0.95, 0), (0, 0, 90 + s * 17.5)) for s in (-1, 1)],
    )
    for i in range(7):
        x = -5.1 + 1.7 * i
        color = ("FFC66B", "E8465A", "FFE9B8")[i % 3]
        p.ball((0.32, 0.42, 0.32), at=(x, sag(x) - 0.48, 0), detail=2, look="neon", color=color)
        p.cylinder(0.17, 0.24, at=(x, sag(x) - 0.06, 0), color=NIGHT, parts=False)


@prop("washing_line", file="frost")
def washing_line(p):
    """Two posts, and on the line between them a bobble hat, a pair of mittens, long underpants and a sock. 11 wide."""
    for side in (-1, 1):
        p.cylinder(0.24, 5.4, foot=(side * 5, 0, 0), color=CHOCOLATE, material="Wood")
        p.blob([lump((side * 5, 5.45, 0), (0.5, 0.32, 0.5))], triangles=70, **SNOW)
        p.blob([lump((side * 5, 0.05, 0), (1.1, 0.5, 1.0))], triangles=70, floor=0, **SNOW)
    p.tube(
        [(-5, 5.1, 0), (-2.5, 4.72, 0), (0, 4.6, 0), (2.5, 4.72, 0), (5, 5.1, 0)],
        0.08,
        color=CREAM,
        parts=[rod(0.07, 5.05, (s * 2.5, 4.85, 0), (0, 0, 90 + s * 5)) for s in (-1, 1)],
    )
    sway = [p.decor("Swing", (0, 4.7, 0), (1, 0, 0), 2.6 + 0.4 * k, amount=0.12, phase=0.3 * k) for k in range(2)]
    with p.group(at=(-3.5, 3.95, 0), decor=sway[0]):
        p.lathe(
            [(0.85, -0.75), (0.9, -0.35), (0.72, 0.3), (0, 0.75)],
            bevel=0.15,
            smooth=True,
            segments=12,
            color=CANDY,
            material="Fabric",
            parts=[orb((0.85, 1.05, 0.85), (0, -0.3, 0))],
        )
        p.torus(0.82, 0.22, at=(0, -0.72, 0), color=CREAM, material="Fabric", parts=[rod(0.98, 0.42)])
        p.ball(0.36, at=(0, 0.85, 0), detail=2, color=CREAM, material="Fabric")
    for x, turn in ((-1.6, 8), (-0.5, -8)):
        with p.group(at=(x, 4.45, 0), rot=(0, 0, turn), decor=sway[1]):
            p.box((0.72, 0.4, 0.34), at=(0, -0.2, 0), color=CREAM, material="Fabric")
            p.ball((0.5, 0.72, 0.3), at=(0, -0.95, 0), detail=3, color="3A93A7", material="Fabric")
            p.ball((0.2, 0.36, 0.2), at=(0.5, -0.75, 0), rot=(0, 0, -30), detail=2, color="3A93A7", material="Fabric")
    with p.group(at=(1.7, 4.55, 0), decor=sway[0]):
        p.box((1.7, 0.62, 0.3), at=(0, -0.3, 0), color="FBE3E0", material="Fabric")
        for side in (-1, 1):
            p.box((0.72, 1.9, 0.28), at=(side * 0.48, -1.4, 0), rot=(0, 0, side * 4), color="F6C9C6", material="Fabric")
            p.ball(0.16, at=(side * 0.45, -0.7, -0.2), detail=1, color=CANDY, parts=False)
    with p.group(at=(3.6, 4.7, 0), rot=(0, 0, -5), decor=sway[1]):
        p.box((0.62, 1.5, 0.32), at=(0, -0.75, 0), color=WINDOW, material="Fabric")
        p.box((1.1, 0.56, 0.32), at=(-0.28, -1.6, 0), bevel=0.16, color=CANDY, material="Fabric")


@prop("owl_house", file="frost")
def owl_house(p):
    """A bird house on a pole; an owl in a scarf looks out of it. 8 high."""
    p.cylinder(0.28, 4.6, foot=(0, 0, 0), color=CHOCOLATE, material="Wood")
    p.blob([lump((0, 0.05, 0), (1.3, 0.6, 1.2))], triangles=90, floor=0, **SNOW)
    p.box((2.5, 2.3, 2.1), foot=(0, 4.5, 0), look="planks", color="3A93A7", material="WoodPlanks")
    p.box((3.0, 0.3, 2.7), at=(0, 4.5, 0), color=CREAM, material="WoodPlanks")
    for side in (-1, 1):
        p.box((2.15, 0.42, 2.8), at=(side * 0.82, 7.28, 0), rot=(0, 0, -side * 38), bevel=0.16, **SNOW)
    p.cylinder(0.78, 0.2, at=(0, 5.65, -1.02), axis="z", color=INK)
    p.blob(
        [
            lump((0, 5.35, -0.95), (0.62, 0.72, 0.5)),
            lump((0, 5.98, -1.05), (0.58, 0.46, 0.46)),
            lump((-0.36, 6.36, -1.0), 0.16),
            lump((0.36, 6.36, -1.0), 0.16),
        ],
        melt=0.14,
        triangles=300,
        color="A8713F",
        parts=[orb((0.62, 0.75, 0.5), (0, 5.35, -0.95)), orb((0.58, 0.5, 0.46), (0, 5.95, -1.05))],
    )
    for side in (-1, 1):
        p.ball((0.26, 0.26, 0.12), at=(side * 0.25, 6.02, -1.45), detail=2, color="FFFFFF")
        p.ball((0.12, 0.13, 0.08), at=(side * 0.22, 6.0, -1.55), detail=1, color=INK, look="gloss")
    p.cone(0.11, 0.26, at=(0, 5.82, -1.55), rot=(-105, 0, 0), color=WINDOW, parts=False)
    p.torus(0.5, 0.17, at=(0, 5.62, -1.0), color=CANDY, material="Fabric", parts=[rod(0.62, 0.3)])
    p.box((0.3, 0.75, 0.16), at=(0.32, 5.2, -1.48), rot=(0, 0, 8), color=CANDY, material="Fabric")


@prop("snow_fence", file="frost")
def snow_fence(p):
    """A fence like a bar of chocolate, 6 long, snow on top."""
    p.handmade = 0
    for x in (-2.4, -0.8, 0.8, 2.4):
        tall = 2.0 + 0.16 * math.sin(3 * x)
        p.box((1.05, tall, 0.4), foot=(x, 0, 0), bevel=0.16, color=CHOCOLATE, vary=0.03, material="Wood")
        p.blob(
            [lump((x, tall, 0), (0.62, 0.3, 0.42))],
            triangles=60,
            **SNOW,
            parts=[block((1.12, 0.32, 0.6), (x, tall + 0.08, 0))],
        )
    for y in (0.6, 1.4):
        p.box((6.1, 0.34, 0.26), at=(0, y, 0.26), color="805339", material="Wood")


@prop("log_stack", file="frost")
def log_stack(p):
    """Firewood under a snow quilt, with an axe that has been knitted a cover. 4.6 wide."""
    rows = [(-1.4, 0.6), (0, 0.6), (1.4, 0.6), (-0.7, 1.75), (0.7, 1.75)]
    for i, (x, y) in enumerate(rows):
        z = 0.12 * math.sin(5 * i)
        p.cylinder(0.66, 3.2, at=(x, y, z), axis="z", look="bark", material="Wood", color="8C5F41")
        for side in (-1, 1):
            p.cylinder(
                0.56,
                0.1,
                at=(x, y, z + side * 1.6),
                axis="z",
                color="EBC78F",
                material="Wood",
                parts=[rod(0.55, 0.12)] if side < 0 else False,
            )
    p.blob(
        [
            lump((0, 2.45, 0), (1.5, 0.45, 1.6)),
            lump((-1.3, 1.6, 0), (0.75, 0.32, 1.5)),
            lump((1.3, 1.6, 0), (0.75, 0.32, 1.5)),
        ],
        melt=0.5,
        triangles=260,
        **SNOW,
        parts=[orb((1.5, 0.5, 1.7), (0, 2.4, 0))],
    )


@prop("cocoa_mug", file="frost")
def cocoa_mug(p):
    """Somebody left the cocoa outside: a mug as big as a car, marshmallows and all. 6 wide, steaming."""
    p.lathe(
        [(2.0, 0), (2.35, 0.3), (2.5, 3.6), (2.5, 4.3), (2.1, 4.3), (2.05, 3.5), (0, 3.4)],
        bevel=0.14,
        segments=24,
        color=CANDY,
        gradient=("C23347", "F0596C"),
        parts=[rod(2.4, 4.2, (0, 2.1, 0))],
    )
    p.cylinder(2.08, 0.3, at=(0, 3.78, 0), color="7B4A32", look="gloss", parts=[rod(2.05, 0.3, (0, 0.42, 0))])
    p.torus(
        1.15,
        0.36,
        at=(2.75, 2.2, 0),
        axis="z",
        color=CANDY,
        parts=[
            rod(0.34, 1.3, (0.3, 0.95, 0), (0, 0, 90)),
            rod(0.34, 2.2, (0.95, 0, 0)),
            rod(0.34, 1.3, (0.3, -0.95, 0), (0, 0, 90)),
        ],
    )
    for x, z, turn in ((-0.7, -0.5, 20), (0.75, -0.2, 70), (0, 0.8, 130)):
        p.box((0.95, 0.75, 0.95), at=(x, 4.2, z), rot=(8, turn, 10), bevel=0.26, color="FFF6EE")
    p.torus(2.42, 0.16, at=(0, 0.95, 0), color=CREAM, parts=False)
    p.torus(2.5, 0.16, at=(0, 3.0, 0), color=CREAM, parts=[rod(2.56, 0.36)])
    p.blob(
        [lump((0, 0.05, 0), (3.4, 0.6, 3.2)), lump((1.6, 0.05, -1.2), (2.2, 0.7, 1.9))],
        melt=0.4,
        triangles=300,
        floor=0,
        **SNOW,
    )


@prop("ice_fountain", file="frost")
def ice_fountain(p):
    """A fountain that froze in the middle of a splash. 7 wide, 7 high."""
    p.lathe(
        [(3.4, 0), (3.5, 0.9), (3.3, 1.3), (2.9, 1.3), (2.8, 0.85), (0, 0.8)],
        bevel=0.12,
        segments=24,
        color="8FA6C6",
        material="Slate",
        parts=[rod(3.4, 1.2, (0, 0.6, 0))],
    )
    p.torus(3.15, 0.3, at=(0, 1.38, 0), **SNOW, parts=[rod(3.45, 0.24)])
    p.cylinder(2.95, 0.2, at=(0, 1.0, 0), look="ice", color=ICE, material="Ice", parts=[rod(2.9, 0.2, (0, 0.55, 0))])
    p.lathe(
        [(0.7, 0.9), (0.45, 1.6), (0.4, 3.0), (0.9, 3.3), (1.7, 3.6), (1.65, 3.85), (0.4, 3.75)],
        bevel=0.1,
        segments=16,
        color="8FA6C6",
        material="Slate",
        parts=[rod(0.5, 2.8, (0, 2.2, 0)), rod(1.65, 0.35, (0, 3.7, 0))],
    )
    for i in range(6):
        a = math.tau * i / 6
        c, s = math.cos(a), math.sin(a)
        far = 2.2 + 0.25 * math.sin(3 * i)
        p.tube(
            [
                (0.2 * c, 4.4, 0.2 * s),
                (0.9 * c, 5.5, 0.9 * s),
                (0.75 * far * c, 4.9, 0.75 * far * s),
                (far * c, 2.6, far * s),
                (far * c, 1.3, far * s),
            ],
            [0.3, 0.27, 0.25, 0.22, 0.1],
            look="gloss",
            color="BFE8FA",
            material="Ice",
            parts=[
                rod(0.17, 1.7, (0.72 * far * c, 4.9, 0.72 * far * s), (0, -math.degrees(a), 60)),
                rod(0.16, 2.9, (far * c, 2.9, far * s)),
            ]
            if i % 3 != 2
            else False,
        )
    p.cone(0.5, 2.4, foot=(0, 3.8, 0), look="gloss", color="D9F2FD", material="Ice")


@prop("icicles", file="frost")
def icicles(p):
    """A row of icicles, 5 wide, that hangs down from y = 0."""
    for i in range(7):
        x, tall = -2.2 + 0.73 * i, 1.0 + 0.75 * abs(math.sin(2.3 * i + 0.7))
        p.cone(
            0.3,
            tall,
            at=(x, -tall / 2, 0),
            rot=(180, 0, 0),
            look="gloss",
            color="CDEEFC",
            material="Ice",
            parts=[rod(0.2, 0.6 * tall, (0, -0.2 * tall, 0)), rod(0.1, 0.5 * tall, (0, 0.25 * tall, 0))]
            if i % 2 == 0
            else [rod(0.17, tall)],
        )
    p.blob(
        [lump((-1.2, 0.1, 0), (1.6, 0.3, 0.6)), lump((1.3, 0.1, 0), (1.5, 0.32, 0.6))],
        melt=0.4,
        triangles=150,
        **SNOW,
        parts=[block((5.2, 0.4, 0.9), (0, 0.1, 0))],
    )
