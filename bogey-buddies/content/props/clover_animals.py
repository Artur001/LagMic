"""Clover Hills: the animals. The wind-up sheep is the running joke of the world: on every hole she is somewhere she should
not be."""

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, RED, SKY, SUN
from golfkit.shapes import block, limb, lump, orb, rod, star, triangle

WOOL, SKIN = "FBF3E2", "C48A5E"


def _eyes(p, x, y, z, size):
    """Two dark coat buttons, sewn on with light thread; one is a little bigger."""
    for side, r in ((-1, size), (1, size * 1.18)):
        with p.group(at=(side * x, y, z), rot=(-90 + 8, side * -14, 0)):
            p.cylinder(r, 0.2, color="FFFDF6", segments=14, bevel=0.04, parts=False)
            p.cylinder(r * 0.78, 0.26, color=INK, segments=12, bevel=0.05, parts=[rod(r * 0.95, 0.22)])
            p.ball(r * 0.24, at=(r * 0.3, 0.12, r * 0.3), detail=1, color="FFFFFF", parts=False)


def fleece(p, triangles=760):
    curls = [(x, y, z) for z in (-1.0, 0, 1.0) for x, y in ((-0.85, 2.3), (0, 2.85), (0.85, 2.3))]
    p.blob(
        [lump((0, 2.0, 0), (1.2, 1.0, 1.65)), *(lump(at, 0.7) for at in curls)], melt=0.2, triangles=triangles, color=WOOL, gradient=("D9CBB4", "FFFBF2"),
        parts=[orb((1.45, 1.3, 1.95), (0, 2.15, 0)), orb((1.0, 0.9, 1.0), (0, 2.6, -0.9))][:2],
    )  # fmt: skip


def head(p, at=(0, 2.75, -2.1), rot=(0, 0, 0), decor=0):
    with p.group(at=at, rot=rot, decor=decor):
        p.blob(
            [lump((0, 0, 0), (0.62, 0.68, 0.62)), lump((0, -0.28, -0.5), (0.5, 0.46, 0.5))],
            color=SKIN,
            triangles=240,
            parts=[orb((0.62, 0.68, 0.62)), orb((0.5, 0.46, 0.52), (0, -0.28, -0.5))],
        )
        p.ball((0.62, 0.42, 0.52), at=(0, 0.62, 0.12), detail=2, color=WOOL)
        for _ in p.mirror("x"):
            p.ball((0.48, 0.15, 0.26), at=(0.86, 0.16, 0.1), rot=(0, 0, -24), detail=2, color=SKIN)
            p.ball(0.08, at=(0.16, -0.18, -0.97), detail=1, color="2B2432", parts=False)
        _eyes(p, 0.27, 0.2, -0.56, 0.18)


def legs(p, spread=0.62, height=1.3):
    for _ in p.mirror("x"):
        for z in (-0.95, 0.9):
            p.cylinder(0.27, height, foot=(spread, 0, z), segments=10, color=SKIN)


def scarf(p):
    """A red knitted scarf, so that everybody finds her at once."""
    with p.group(at=(0, 2.35, -1.55), rot=(58, 0, 0), color=RED, material="Fabric"):
        p.torus(0.62, 0.24, axis="y", segments=14, parts=[rod(0.86, 0.42)])
    p.box((0.42, 1.3, 0.2), at=(0.62, 1.75, -1.85), rot=(8, 0, 10), bevel=0.07, color=RED, material="Fabric")


def key(p, at=(0, 2.6, 1.65), rot=(0, 180, 0), size=1.9):
    turn = p.decor("Spin", at, (0, 0, 1), period=5)
    p.key(size, at=at, rot=rot, decor=turn)


@prop("sheep", file="clover")
def sheep(p):
    """The wind-up sheep, 4.5 long. She nods."""
    fleece(p)
    nod = p.decor("Swing", (0, 2.7, -1.6), (1, 0, 0), 2.6, 0.16)
    head(p, decor=nod)
    legs(p)
    scarf(p)
    key(p)


@prop("sheep_sun", file="clover")
def sheep_sun(p):
    """The sheep on a beach towel, legs up, with sunglasses and a drink."""
    p.box((5.6, 0.16, 7.4), foot=(0, 0, 0), bevel=0.05, color=SKY, material="Fabric")
    for z in (-2.6, -0.9, 0.9, 2.6):
        p.box((5.62, 0.18, 0.7), foot=(0, 0, z), bevel=0.04, color="FFFDF6", material="Fabric")
    with p.group(at=(0, 3.35, 0.3), rot=(0, 0, 180)):
        fleece(p, 700)
        for x, z, tilt in ((-0.62, -0.95, 12), (0.62, -0.95, -9), (-0.62, 0.9, -10), (0.62, 0.9, 14)):
            with p.group(at=(x, 1.2, z), rot=(tilt, 0, 0)):
                p.cylinder(0.27, 1.5, at=(0, -0.7, 0), segments=10, color=SKIN)
    with p.group(at=(0, 1.1, -2.2), rot=(52, 0, 0)):
        p.blob(
            [lump((0, 0, 0), (0.62, 0.68, 0.62)), lump((0, -0.28, -0.5), (0.5, 0.46, 0.5))],
            color=SKIN,
            triangles=240,
            parts=[orb((0.62, 0.68, 0.62)), orb((0.5, 0.46, 0.52), (0, -0.28, -0.5))],
        )
        p.ball((0.62, 0.42, 0.52), at=(0, 0.62, 0.12), detail=2, color=WOOL)
        for _ in p.mirror("x"):
            p.ball((0.48, 0.15, 0.26), at=(0.86, 0.16, 0.1), rot=(0, 0, -24), detail=2, color=SKIN)
            p.cylinder(0.4, 0.16, at=(0.4, 0.18, -0.78), rot=(-90, 0, 0), segments=14, color=RED, parts=[rod(0.4, 0.16)])
            p.cylinder(
                0.29,
                0.2,
                at=(0.4, 0.18, -0.8),
                rot=(-90, 0, 0),
                segments=14,
                color="241E30",
                look="gloss",
                parts=[rod(0.29, 0.2)],
            )
        p.box((0.4, 0.14, 0.16), at=(0, 0.24, -0.8), color=RED, parts=False)
    p.lathe(
        [(0.3, 0), (0.42, 0.1), (0.62, 1.2), (0.5, 1.2), (0, 0.9)],
        at=(-2.2, 0.16, -1.5),
        segments=14,
        color="FFB35C",
        look="gloss",
        parts=[rod(0.52, 1.2, (0, 0.6, 0))],
    )
    p.cylinder(0.07, 1.4, at=(-2.05, 1.6, -1.5), rot=(0, 0, -14), color=RED)


@prop("sheep_hay", file="clover")
def sheep_hay(p):
    """She believes that nobody sees her: head in the hay, everything else outside. The tail wags."""
    p.blob(
        [
            lump((0, 0.9, -2.4), (2.6, 1.4, 1.7)),
            lump((-1.3, 1.6, -2.6), (1.5, 1.3, 1.3)),
            lump((1.2, 1.9, -2.5), (1.5, 1.4, 1.3)),
            lump((0, 2.7, -2.8), (1.2, 1.1, 1.1)),
        ],
        floor=0,
        bumpy=0.25,
        triangles=700,
        look="hay",
        color="F2C75C",
        material="Grass",
    )
    fleece(p)
    legs(p)
    wag = p.decor("Swing", (0, 2.5, 1.6), (0, 0, 1), 0.7, 0.5)
    p.ball((0.4, 0.55, 0.4), at=(0, 3.0, 1.85), detail=2, color=WOOL, decor=wag)
    turn = p.decor("Spin", (0, 3.3, 0), (0, 1, 0), period=5)
    p.key(1.9, at=(0, 3.3, 0.2), rot=(90, 0, 0), decor=turn)


@prop("sheep_mill", file="clover")
def sheep_mill(p):
    """The third mill: the sheep with a paper pinwheel on a cap."""
    fleece(p)
    head(p)
    legs(p)
    scarf(p)
    key(p)
    p.lathe(
        [(0, 0), (0.62, 0), (0.55, 0.35), (0, 0.5)],
        at=(0, 3.62, -2.0),
        segments=16,
        color=RED,
        parts=[rod(0.6, 0.4, (0, 0.2, 0))],
    )
    p.cylinder(0.12, 2.4, foot=(0, 3.9, -2.0), color="B27C48", material="Wood")
    spin = p.decor("Spin", (0, 6.2, -2.0), (0, 0, 1), period=1.8)
    with p.group(at=(0, 6.2, -2.2), decor=spin):
        for i in p.repeat_circle(4, axis="z"):
            p.sheet(
                [(0, 0.05), (0.9, 0.5), (0.75, 1.6), (0, 1.75)],
                0.12,
                rot=(0, 24, 0),
                color=(RED, SUN, SKY, CREAM)[i],
                parts=[block((0.8, 1.5, 0.12), (0.42, 0.9, 0), (0, 24, 0))],
            )
        p.button(0.26, at=(0, 0, -0.12), rot=(-90, 0, 0), color=INK, parts=[orb(0.24)])


@prop("sheep_ring", file="clover")
def sheep_ring(p):
    """The sheep in a striped swimming ring. Put her on the water; the ring lies at y = 0.3."""
    p.torus(2.35, 0.72, at=(0, 0.35, 0), axis="y", segments=24, color=RED, look="gloss", parts=False)
    for i in p.repeat_circle(8, radius=2.35):
        p.box((1.5, 1.0, 1.5) if i % 2 else (1.52, 1.48, 1.52), at=(0, 0.35, 0), bevel=0.4, color="FFFDF6", mesh=False)
    for i in p.repeat_circle(6, radius=2.35):
        p.torus(0.74, 0.1, at=(0, 0.35, 0), axis="x", segments=12, color="FFFDF6", parts=False)
    p.lathe([(1.7, -0.3), (3.05, -0.3), (3.05, 0.95), (1.7, 0.95)], color=RED, mesh=False, parts=[rod(3.0, 0.95, (0, 0.3, 0))])
    with p.group(at=(0, -1.2, 0)):
        fleece(p, 700)
        head(p)
        scarf(p)
        key(p)


@prop("tractor", file="clover")
def tractor(p):
    """A tin tractor, 9 long and 8 high, with the sheep at the wheel. It shakes; the front is −Z."""
    shake = p.decor("Swing", (0, 0, 0), (1, 0, 0), 0.32, 0.006)
    with p.group(decor=shake):
        p.box((2.7, 2.1, 4.4), at=(0, 3.15, -2.1), bevel=0.42, color=RED, look="gloss", material="SmoothPlastic", taper=0.92)
        p.box((2.0, 1.35, 0.3), at=(0, 3.1, -4.3), bevel=0.12, color=CREAM, parts=[block((2.0, 1.35, 0.3))])
        for y in (2.8, 3.1, 3.4):
            p.box((1.6, 0.13, 0.36), at=(0, y, -4.35), color=INK, parts=y == 3.1)
        for _ in p.mirror("x"):
            p.cylinder(0.46, 0.5, at=(1.02, 3.95, -4.15), axis="z", segments=16, color=SUN, look="neon")
            p.box((0.1, 0.3, 3.4), at=(1.36, 3.3, -2.1), bevel=0.03, color=CREAM, parts=False)
            p.box(
                (1.25, 0.34, 4.0), at=(2.1, 4.35, 1.9), bevel=0.15, bend=None, color=RED, look="gloss", material="SmoothPlastic"
            )
        p.box((3.0, 1.3, 3.2), at=(0, 2.5, 1.7), bevel=0.3, color="C24524", material="SmoothPlastic")
        p.box((2.2, 0.4, 1.7), at=(0, 3.4, 2.3), bevel=0.15, color=INK)
        p.box((2.2, 1.7, 0.4), at=(0, 4.2, 3.2), rot=(8, 0, 0), bevel=0.15, color=INK)
        p.cylinder(0.26, 2.2, at=(0.72, 5.1, -2.9), color=INK)
        p.frustum(0.36, 0.42, 0.5, at=(0.72, 6.2, -2.9), color="6E7686")
        p.torus(
            0.72,
            0.13,
            at=(0, 4.75, -0.1),
            rot=(-28, 0, 0),
            axis="z",
            segments=18,
            color=INK,
            parts=[rod(0.75, 0.14, rot=(90, 0, 0))],
        )
        with p.group(at=(0, 3.0, 2.0), scale=0.82):
            fleece(p, 600)
            head(p, at=(0, 3.4, -1.5))
            scarf(p)
        p.lathe(
            [(0, 0), (1.5, 0), (1.45, 0.16), (0.72, 0.2), (0.62, 0.85), (0, 0.95)],
            at=(0, 6.35, 0.75),
            segments=18,
            color=SUN,
            material="Fabric",
            parts=[rod(1.45, 0.18, (0, 0.09, 0)), rod(0.66, 0.8, (0, 0.5, 0))],
        )
    p.effect("chimney_smoke", (0.72, 6.6, -2.9))
    for z, r, wide in ((-3.2, 1.25, 0.95), (1.9, 2.25, 1.35)):
        for x in (-1, 1):
            with p.group(at=(x * (1.62 + wide / 2), r, z)):
                p.cylinder(r, wide, axis="x", bevel=0.24, segments=20, color="3A3445")
                p.cylinder(r * 0.6, wide + 0.1, axis="x", bevel=0.1, segments=18, color=SUN)
                p.cylinder(
                    r * 0.3,
                    0.2,
                    segments=12,
                    at=(x * (wide / 2 + 0.05), 0, 0),
                    rot=(0, 0, -90 * x),
                    color=RED,
                    parts=[rod(r * 0.3, 0.2)],
                )
                for i in p.repeat_circle(7, radius=r, axis="x"):
                    p.box((wide + 0.04, 0.3, 0.5), bevel=0.06, color="3A3445", parts=False)


@prop("cat", file="clover")
def cat(p):
    """A grey felt cat, 2.6 high, sitting; only her tail moves."""
    fur, light = "8C93A8", "C9CEDC"
    p.blob(
        [
            lump((0, 0.85, 0.1), (0.8, 0.85, 0.85)),
            lump((0, 1.9, -0.25), (0.66, 0.58, 0.58)),
            limb((0.32, 0.9, -0.5), (0.32, 0.1, -0.75), 0.2),
            limb((-0.32, 0.9, -0.5), (-0.32, 0.1, -0.75), 0.2),
        ],
        floor=0,
        triangles=520,
        color=fur,
        gradient=("6E7590", light),
        parts=[orb((0.8, 0.95, 0.85), (0, 0.85, 0.1)), orb((0.68, 0.6, 0.6), (0, 1.95, -0.25))],
    )
    for _ in p.mirror("x"):
        p.cone(
            0.26,
            0.5,
            foot=(0.36, 2.3, -0.2),
            rot=(0, 0, -12),
            segments=6,
            color=fur,
            parts=triangle([(-0.3, -0.25), (0.3, -0.25), (0, 0.4)], 0.2),
        )
        p.button(0.13, at=(0.26, 2.0, -0.8), rot=(-90, 0, 0), color="9FE36B", parts=[orb(0.12)])
    p.ball((0.12, 0.09, 0.1), at=(0, 1.8, -0.84), detail=1, color="F28C8C")
    wag = p.decor("Swing", (0, 0.3, 0.8), (0, 1, 0), 2.4, 0.4)
    p.tube([(0, 0.3, 0.7), (0.5, 0.3, 1.4), (1.1, 0.7, 1.3), (1.2, 1.3, 1.1)], [0.2, 0.19, 0.17, 0.15], color=fur, decor=wag)


def _duck(p):
    p.blob(
        [
            lump((0, 0.75, 0.2), (1.3, 0.95, 1.6)),
            lump((0, 1.05, 1.5), (0.6, 0.55, 0.7)),
            lump((0, 2.2, -0.75), (0.88, 0.85, 0.85)),
        ],
        melt=0.25,
        triangles=620,
        color=SUN,
        look="gloss",
        gradient=("F2A91F", "FFE06A"),
        parts=[
            orb((1.3, 0.95, 1.6), (0, 0.75, 0.2)),
            orb((0.6, 0.5, 0.75), (0, 1.2, 1.5)),
            orb((0.88, 0.85, 0.85), (0, 2.2, -0.75)),
        ],
    )
    p.ball((0.46, 0.18, 0.5), at=(0, 2.08, -1.65), detail=2, color="F58A2C")
    for _ in p.mirror("x"):
        p.ball((0.22, 0.55, 0.85), at=(1.2, 1.0, 0.35), rot=(-14, 0, 12), detail=2, color="FFD54F")
        p.cylinder(0.17, 0.12, at=(0.42, 2.45, -1.44), rot=(-78, -26, 0), segments=12, color=INK, parts=[rod(0.17, 0.12)])


@prop("duck", file="clover")
def duck(p):
    """A rubber duck, 3.4 long. The water line is at y = 0.3."""
    _duck(p)
    p.torus(1.55, 0.09, at=(0, 0.32, 0.2), axis="y", segments=20, color="DFF3FF", parts=False)


@prop("duck_captain", file="clover")
def duck_captain(p):
    """The captain of the ducks, with a hat and a star."""
    _duck(p)
    p.lathe(
        [(0, 0), (0.72, 0), (0.78, 0.3), (1.02, 0.62), (0.95, 0.86), (0, 0.98)],
        at=(0, 2.85, -0.7),
        segments=20,
        color="FFFDF6",
        parts=[rod(0.75, 0.34, (0, 0.17, 0), color="2B3350"), rod(1.0, 0.4, (0, 0.62, 0))],
    )
    p.cylinder(0.79, 0.28, at=(0, 2.99, -0.7), segments=20, color="2B3350", parts=False)
    p.ball((0.7, 0.08, 0.42), at=(0, 2.9, -1.4), rot=(14, 0, 0), detail=2, color="2B3350")
    p.prism(star(0.34), 0.12, at=(0, 3.48, -1.66), bevel=0.03, color=BRASS, parts=[rod(0.24, 0.12, rot=(90, 0, 0))])


@prop("hen", file="clover")
def hen(p):
    """A clay hen, 2.6 high, that pecks."""
    p.blob(
        [lump((0, 1.05, 0.1), (0.85, 0.85, 1.05)), lump((0, 1.7, 1.05), (0.4, 0.62, 0.4))],
        triangles=420,
        color="FFFDF6",
        gradient=("DCCDB2", "FFFFFF"),
    )
    peck = p.decor("Swing", (0, 1.4, -0.5), (1, 0, 0), 1.6, 0.35)
    with p.group(decor=peck):
        p.ball((0.45, 0.55, 0.45), at=(0, 1.95, -0.75), detail=2, color="FFFDF6")
        p.cone(0.17, 0.4, at=(0, 1.9, -1.3), rot=(-90, 0, 0), segments=6, color="F58A2C")
        for y, z in ((2.5, -0.95), (2.6, -0.7), (2.45, -0.45)):
            p.ball(0.18, at=(0, y, z), detail=1, color=RED, parts=z == -0.7)
        for _ in p.mirror("x"):
            p.ball(0.09, at=(0.38, 2.05, -0.98), detail=1, color=INK)
    for _ in p.mirror("x"):
        p.cylinder(0.1, 0.5, foot=(0.35, 0, 0), segments=6, color="F58A2C")
        p.ball((0.2, 0.42, 0.62), at=(0.8, 1.15, 0.2), rot=(-15, 0, 0), detail=2, color="F1E4CC")
