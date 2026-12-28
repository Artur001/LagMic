"""Moving things of Frosty Hollow and what belongs to them: rolling snowballs, the snowball works, the icicle organ.
Their solids are in courses/frost/machines.py, except for those of the two igloos."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK, WOOD
from golfkit.shapes import block, orb, rod

from .frost_people import TWIG, carrot
from .frost_scenery import CANDY, CHOCOLATE, NIGHT, SNOW, WINDOW


@prop("snowball", file="frost")
def snowball(p):
    """A snowball of radius 1.9 that has picked up a mitten, a carrot, a boot and some twigs on its way. Middle at 0."""
    p.handmade = 0
    p.ball(1.86, detail=5, wobble=0.03, color="F4F8FF", material="Snow")
    carrot(p, (0.4, 0.3, -2.1), (-85, 8, 0), 1.3)
    p.ball((0.5, 0.7, 0.36), at=(-1.45, 1.0, -0.5), rot=(0, 30, 50), detail=2, color="3A93A7", material="Fabric")
    p.box((0.8, 1.3, 0.8), at=(0.9, -1.55, 0.7), rot=(20, 0, 25), bevel=0.2, color=CANDY)
    for at, turn in (((1.6, 0.9, 0.7), -60), ((-0.5, -1.1, 1.6), 150), ((0.2, 1.7, 0.9), 10)):
        p.cylinder(0.12, 1.3, at=at, rot=(30, 0, turn), color=TWIG, material="Wood", parts=False)


def _igloo(p, r, tall):
    """Blocks of snow around a dark round mouth at the front."""
    p.ball(
        (r, tall, r),
        at=(0, 0, 0),
        detail=5,
        color="F4F8FF",
        gradient=("BFD8F2", "FBFDFF"),
        material="Snow",
        parts=[orb((r, tall, r))],
    )
    for k in range(9):
        a = math.radians(-100 + 25 * k)
        p.box(
            (0.95, 1.1, 1.5),
            at=(2.55 * math.sin(a), 2.0 + 2.55 * math.cos(a), -r + 0.35),
            rot=(0, 0, -math.degrees(a)),
            bevel=0.2,
            color="D8E8F8",
            material="Snow",
            parts=[block((1.7, 1.1, 1.5))] if k % 2 == 0 else False,
        )
    p.cylinder(2.3, 0.8, at=(0, 2.0, -r + 0.45), axis="z", color="152A44")


@prop("snowball_works", file="frost")
def snowball_works(p):
    """The igloo in which the snowballs are made: a crank, a sign with a snowball, and a wooden slide of 16 studs that
    leads down to y = 0 along the front (-Z)."""
    p.handmade = 0
    _igloo(p, 4.6, 5.4)
    for side in (-1, 1):
        p.box((0.4, 1.1, 15.5), at=(side * 2.1, 0.15, -11.6), rot=(0, 0, 0), color=WOOD, material="WoodPlanks")
        for z in (-6, -11.6, -17.2):
            p.cylinder(
                0.26,
                5,
                at=(side * 2.1, -1.9, z),
                color=CHOCOLATE,
                material="Wood",
                parts=[rod(0.24, 5)] if z == -17.2 else False,
            )
    p.box((4.0, 0.3, 15.5), at=(0, -0.25, -11.6), look="ice", color="A9DDF5", material="Ice")
    p.cylinder(0.2, 2.2, foot=(0, 5.0, 0), color=CHOCOLATE, material="Wood")
    p.ball(1.0, at=(0, 7.8, 0), detail=3, **SNOW)
    turn = p.decor("Spin", (4.5, 2.6, 0), (1, 0, 0), 2.2)
    p.cylinder(0.9, 0.4, at=(4.5, 2.6, 0), axis="x", color=CANDY, material="Wood", decor=turn)
    p.cylinder(0.16, 1.4, at=(5.2, 3.2, 0), axis="x", color=WINDOW, decor=turn)


@prop("snowball_hole", file="frost")
def snowball_hole(p):
    """Where the snowballs roll in again: an igloo with a doormat."""
    p.handmade = 0
    _igloo(p, 4.4, 5.0)
    p.box((3.4, 0.3, 1.6), at=(0, -0.35, -5.2), color=CANDY, material="Fabric")
    for x, y, z, r in ((-3.6, 0.2, -2.6, 1.0), (3.7, 0.1, -2.4, 1.2), (3.0, 1.5, -2.9, 0.7)):
        p.ball(r, at=(x, y, z), detail=3, **SNOW, parts=False)


@prop("ice_pipes", file="frost")
def ice_pipes(p):
    """Five organ pipes of ice, 6.4 wide, that stand on y = -4 and end at y = 0. They ride on a mover."""
    p.handmade = 0
    for i in range(5):
        x = -2.56 + 1.28 * i
        low = 0.12 * abs(i - 2)
        p.lathe(
            [(0.63, -4), (0.63, -low), (0, -low)],
            at=(x, 0, 0),
            bevel=0.08,
            segments=12,
            look="gloss",
            color="BFE8FA",
            gradient=("6FB6DC", "DDF4FE"),
            material="Ice",
            parts=[rod(0.63, 4 - low, (0, -2 - low / 2, 0))],
        )
        p.lathe(
            [(0.7, -0.45), (0.7, -0.1), (0.5, 0.02)],
            at=(x, -low, 0),
            bevel=0.05,
            segments=12,
            look="metallic",
            color="FFCF6B",
            material="Metal",
            parts=[rod(0.7, 0.35, (0, -0.25, 0))],
        )
        p.box((0.56, 0.5, 0.2), at=(x, -1.2 - low, -0.6), color=NIGHT)
        p.box((0.56, 0.5, 0.2), at=(x, -1.2 - low, 0.6), color=NIGHT, parts=False)


@prop("organ_slot", file="frost")
def organ_slot(p):
    """A brass frame in the ice that shows where the pipes will come up. Lies flat, the ball rolls over it."""
    p.handmade = 0
    p.box((7.0, 0.05, 1.9), at=(0, 0.0, 0), bevel=0.02, color=NIGHT, parts=[block((7.0, 0.05, 1.9))])
    for i in range(5):
        p.cylinder(
            0.6, 0.05, at=(-2.56 + 1.28 * i, 0.02, 0), bevel=0.02, look="metallic", color="FFCF6B", material="Metal"
        )


@prop("organ", file="frost")
def organ(p):
    """The case of the icicle organ: keys at the front, seven tall pipes of ice, snow on every ledge. 13 wide, 15 high."""
    p.box((12.4, 3.4, 4), foot=(0, 0, 0.6), look="planks", color="7A4A8C", material="WoodPlanks")
    p.box((9.5, 0.5, 1.7), at=(0, 3.0, -2.0), color=CHOCOLATE, material="Wood")
    for i in range(9):
        press = p.decor("Slide", (0, 0, 0), (0, -0.2, 0), 0.9 + 0.17 * (i % 4), phase=0.23 * i % 1)
        p.box(
            (0.9, 0.26, 1.4),
            at=(-3.8 + 0.95 * i, 3.4, -2.05),
            bevel=0.06,
            color=CREAM if i % 2 == 0 else INK,
            decor=press,
        )
    p.box((12.8, 0.6, 4.4), at=(0, 3.7, 0.7), bevel=0.2, color=CHOCOLATE, material="Wood")
    p.box((12.9, 0.5, 1.4), at=(0, 4.1, 2.3), bevel=0.22, **SNOW)
    for i in range(7):
        x = -5.1 + 1.7 * i
        tall = (5.4, 7.0, 8.8, 10.4, 8.6, 6.8, 5.2)[i]
        breathe = p.decor("Slide", (0, 0, 0), (0, 0.55, 0), 1.6, phase=i / 7)
        with p.group(decor=breathe):
            p.lathe(
                [(0.3, 0), (0.78, 0.9), (0.78, tall), (0.55, tall + 0.05), (0.55, tall - 0.6), (0, tall - 0.6)],
                at=(x, 3.9, 0.9),
                bevel=0.06,
                segments=16,
                look="gloss",
                color="BFE8FA",
                gradient=("6FB6DC", "E6F7FE"),
                material="Ice",
                parts=[rod(0.75, tall, (0, tall / 2, 0))],
            )
            p.torus(
                0.74,
                0.17,
                at=(x, 3.9 + tall, 0.9),
                look="metallic",
                color="FFCF6B",
                material="Metal",
                parts=[rod(0.9, 0.3)],
            )
            p.box((0.8, 0.8, 0.3), at=(x, 5.3, 0.2), bevel=0.08, color=NIGHT)
    for side in (-1, 1):
        p.box(
            (0.8, 7.0, 1.4),
            foot=(side * 6.3, 3.6, 1.0),
            bevel=0.2,
            look="planks",
            color="7A4A8C",
            material="WoodPlanks",
        )
        p.ball((0.8, 0.6, 0.9), at=(side * 6.3, 10.8, 1.0), detail=3, **SNOW)
        p.box((0.6, 0.9, 0.6), at=(side * 5.2, 4.9, -1.2), look="neon", color=WINDOW)
    p.box((9.5, 1.0, 0.7), at=(0, 6.4, 1.9), color=CHOCOLATE, material="Wood", parts=False)
    p.effect("ice_glitter", (0, 10, 0.5), scale=1.5)
