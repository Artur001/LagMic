"""Machines that move. A machine that stands and a machine that moves are two props which share one origin on the floor, so
golfkit/gadgets.py puts both on the same frame and only lets the second one ride on a mover.

Coloured pieces take the accent of the world. Solids are exact where a rolling ball touches them.
"""

import math

import numpy as np
import shapely

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, INK, RED, SKY, SUN, TIN, WOOD
from golfkit.shapes import block, chevron, rod, rounded, star

PLATE = "3B4060"  # the dark blue tin of pads and machines
DARK_WOOD = "8A5B36"
WHITE = "FFFDF6"
RAIL = 1.0  # the room a rail takes beside a lane; frames stand on it


def cog(p, radius, teeth, width, at, axis="z", **style):
    """A toy cog wheel: a disc with bars across it, their ends are the teeth (an even number)."""
    style = {"look": "metallic", "color": BRASS, **style}
    with p.group(at=at, rot={"x": (0, 0, -90), "z": (90, 0, 0)}[axis], **style):
        p.cylinder(radius * 0.82, width, bevel=0.05, segments=20, parts=[rod(radius * 0.92, width)])
        for i in range(teeth // 2):
            p.box((radius * 2, width * 0.94, radius * 0.3), rot=(0, 360 * i / teeth, 0), bevel=0.05, parts=False)
        p.cylinder(radius * 0.3, width * 1.5, bevel=0.05, segments=12, color=DARK_WOOD, look="painted", parts=False)


# Spinners ---------------------------------------------------------------------------------------------------------

ARM = 0.5  # radius of a padded arm
ARM_HEIGHT = 0.62  # its middle, so that it meets the ball almost level


def _bolster(p, reach):
    """A stuffed roll of felt through the middle, `reach` studs to both sides."""
    cap = 0.62
    p.cylinder(ARM, reach * 2 - 2 * cap, at=(0, ARM_HEIGHT, 0), axis="x", bevel=0.06, segments=20, tint=True, color=RED)
    for _ in p.mirror("x"):
        p.ball(ARM * 1.08, at=(reach - ARM * 1.08, ARM_HEIGHT, 0), detail=3, color=CREAM)
        p.cylinder(
            ARM * 1.08,
            0.7,
            at=(reach - ARM * 1.08 - 0.35, ARM_HEIGHT, 0),
            axis="x",
            bevel=0.05,
            segments=20,
            color=CREAM,
        )
        for x in np.arange(1.75, reach - 1.5, 1.3):
            p.cylinder(ARM * 1.07, 0.3, at=(x, ARM_HEIGHT, 0), axis="x", bevel=0.05, segments=20, color=WHITE)
        p.solid("Ball", "Wood", (ARM * 2,) * 3, at=(reach - ARM, ARM_HEIGHT, 0))
    p.solid("Cylinder", "Wood", (reach * 2 - ARM * 2, ARM * 2, ARM * 2), at=(0, ARM_HEIGHT, 0))


def _spinner(name, reach, arms):
    @prop(name)
    def spinner(p):
        """All of it turns: a round post with padded arms and a wind-up key."""
        p.handmade = 0
        for i in range(arms):
            with p.group(rot=(0, 90 * i, 0)):
                _bolster(p, reach)
        p.lathe(
            [(0, 0.02), (1.05, 0.02), (0.95, 0.24), (0, 0.24)],
            bevel=0.08,
            segments=28,
            color=DARK_WOOD,
            material="Wood",
            parts=[rod(1.0, 0.22, (0, 0.13, 0))],
        )
        p.lathe(
            [(0, 0.2), (0.78, 0.2), (0.78, 1.12), (0.6, 1.32), (0.44, 1.6), (0, 1.66)], bevel=0.06, segments=28, color=SUN,
            parts=[rod(0.78, 1.0, (0, 0.66, 0)), rod(0.52, 0.44, (0, 1.36, 0))],
        )  # fmt: skip
        p.key(1.35, at=(0, 1.6, 0), rot=(90, 0, 0))
        p.solid("Cylinder", "Wood", (1.6, 1.6, 1.6), at=(0, 0.8, 0), rot=(0, 0, 90))

    return spinner


for _size, _reach in (("", 4.5), ("_small", 3.5)):
    _spinner(f"spinner{_size}", _reach, 1)
    _spinner(f"spinner_cross{_size}", _reach, 2)


# Pendulum ---------------------------------------------------------------------------------------------------------

PENDULUM_AXLE = 10.2


def _pendulum(width):
    @prop("pendulum" if width == 8 else f"pendulum_{width}")
    def pendulum(p):
        """The frame for a lane `width` studs wide. Its shoes sit on the rails, the hammer passes between its legs."""
        side = width / 2 + RAIL / 2
        for _ in p.mirror("x"):
            for _ in p.mirror("z"):
                foot, head = np.array([side, 1.3, 1.95]), np.array([side - 0.35, PENDULUM_AXLE + 0.2, 0.35])
                lean = head - foot
                p.box(
                    (0.62, float(np.linalg.norm(lean)), 0.62), at=(foot + head) / 2, bevel=0.12, taper=0.85, color=WOOD, material="Wood", solid="Wood",
                    rot=(math.degrees(math.atan2(lean[2], lean[1])), 0, math.degrees(math.atan2(-lean[0], lean[1]))),
                    parts=[block((0.6, float(np.linalg.norm(lean)), 0.6))],
                )  # fmt: skip
                p.box((1.24, 1.0, 1.25), at=(side, 1.0, 1.95), bevel=0.16, color=CREAM, material="Wood", solid="Wood")
                p.peg(0.155, at=(side + 0.62, 1.1, 1.95), rot=(0, 0, -90), color=RED, parts=False)
            p.box((0.4, 0.4, 2.3), at=(side - 0.13, 4.6, 0), bevel=0.09, color=DARK_WOOD, material="Wood")
            p.ball(0.42, at=(side + 0.5, PENDULUM_AXLE + 0.35, 0), color=BRASS, detail=2, look="metallic")
        p.box(
            (width + 1.5, 0.95, 0.95),
            at=(0, PENDULUM_AXLE + 0.35, 0),
            bevel=0.16,
            color=CREAM,
            material="Wood",
            wobble=0.006,
        )
        for z in (-0.62, 0.62):
            cog(p, 0.95, 10, 0.3, at=(0, PENDULUM_AXLE + 0.1, z))
        p.key(1.5, at=(0, PENDULUM_AXLE + 0.75, 0), rot=(90, 0, 0))


for _width in (6, 8, 10):
    _pendulum(_width)


@prop("pendulum_arm")
def pendulum_arm(p):
    """The padded hammer, hanging still. It swings around the axle, 10.2 above the floor, and its head hits sideways (X)."""
    p.handmade = 0
    head = 1.14
    p.cylinder(0.24, PENDULUM_AXLE - 2.0, foot=(0, 1.9, 0), segments=14, color=CREAM, material="Wood")
    p.cylinder(0.4, 0.5, at=(0, 2.15, 0), segments=20, look="metallic", color=BRASS)
    p.cylinder(0.46, 1.0, at=(0, PENDULUM_AXLE, 0), axis="z", segments=20, color=RED)
    p.cylinder(0.94, 1.3, at=(0, head, 0), axis="x", bevel=0.085, segments=28, tint=True, color=RED)
    for _ in p.mirror("x"):
        p.ball((0.68, 0.96, 0.96), at=(0.6, head, 0), detail=4, color=CREAM)
        p.cylinder(1.0, 0.16, at=(0.6, head, 0), axis="x", bevel=0.04, segments=28, look="metallic", color=BRASS)
    for _ in p.mirror("z"):
        p.prism(
            star(0.4), 0.14, at=(0, head, -0.93), bevel=0.04, color="FFF3D0", parts=[rod(0.3, 0.12, rot=(90, 0, 0))]
        )
    # Round at both ends, so that a ball caught against a rail slips out to the front or the back.
    p.solid("Box", "Wood", (1.0, 1.92, 1.6), at=(0, head, 0))
    for x in (-0.48, 0.48):
        p.solid("Cylinder", "Wood", (1.92, 1.6, 1.6), at=(x, head, 0), rot=(0, 0, 90))


# Gate -------------------------------------------------------------------------------------------------------------

GATE_TOP = 5.3


def _gate(width):
    name = "gate" if width == 8 else f"gate_{width}"

    @prop(name)
    def gate(p):
        """Two posts on the rails of a lane `width` wide and a beam above. The door runs up behind the beam."""
        side = width / 2 + RAIL / 2
        for _ in p.mirror("x"):
            p.box(
                (1.16, GATE_TOP + 0.3, 1.3),
                foot=(side, -0.2, 0),
                bevel=0.15,
                color=CREAM,
                material="Wood",
                solid="Wood",
            )
            p.box((1.36, 0.5, 1.5), foot=(side, 1.15, 0), bevel=0.13, color=WOOD, material="Wood")
            p.box((1.5, 0.4, 1.6), foot=(side, GATE_TOP - 0.05, 0), bevel=0.13, color=WOOD, material="Wood")
            p.ball(0.52, at=(side, GATE_TOP + 0.75, 0), tint=True, color=SUN, detail=3)
            for z in (-0.68, 0.68):
                p.peg(0.155, at=(side, 2.9, z), rot=(90 if z > 0 else -90, 0, 0), color=RED, parts=False)
        arch = [
            (-side + 0.4, -0.45),
            (side - 0.4, -0.45),
            (side - 0.4, 0.3),
            (side * 0.5, 0.62),
            (0, 0.76),
            (-side * 0.5, 0.62),
            (-side + 0.4, 0.3),
        ]
        for z in (-0.42, 0.42):
            p.prism(
                arch, 0.34, at=(0, GATE_TOP - 0.55, z), bevel=0.1, color=WOOD, material="Wood",
                parts=[block((width, 0.8, 0.34), (0, -0.05, 0)), block((width * 0.55, 0.42, 0.33), (0, 0.42, 0))],
            )  # fmt: skip
        for _ in p.mirror("z"):
            cog(p, 0.62, 8, 0.22, at=(0, GATE_TOP - 0.45, -0.66))

    @prop(f"{name}_door")
    def door(p):
        """Closed. It slides straight up between the beams."""
        p.handmade = 0
        boards = round(width / 1.3)
        pitch = (width - 0.1) / boards
        for i in range(boards):
            x = (i - (boards - 1) / 2) * pitch
            top = 1.95 + 0.16 * math.cos(math.pi * x / width)
            shape = [
                (-pitch / 2 + 0.03, 0.12),
                (pitch / 2 - 0.03, 0.12),
                (pitch / 2 - 0.03, top - 0.3),
                (0, top),
                (-pitch / 2 + 0.03, top - 0.3),
            ]
            stripe = {"tint": True, "color": SUN} if i % 2 == 0 else {"color": WHITE}
            p.prism(
                shape,
                0.4,
                at=(x, 0, 0),
                bevel=0.08,
                material="Wood",
                parts=[block((pitch - 0.05, top - 0.2, 0.4), (0, top / 2 - 0.02, 0))],
                **stripe,
            )
        for y in (0.52, 1.4):
            for z in (-0.24, 0.24):
                p.box(
                    (width - 0.3, 0.26, 0.14),
                    at=(0, y, z),
                    bevel=0.05,
                    color=DARK_WOOD,
                    material="Wood",
                    parts=z < 0 or y < 1,
                )
        # The lower edge is round: a ball underneath is pushed out to the front or the back instead of being crushed.
        p.cylinder(0.3, width - 0.1, at=(0, 0.34, 0), axis="x", segments=14, color=RED)
        p.solid("Box", "Wood", (width - 0.1, 1.5, 0.6), at=(0, 1.1, 0))
        p.solid("Cylinder", "Wood", (width - 0.1, 0.6, 0.6), at=(0, 0.34, 0))


for _width in (6, 8, 10):
    _gate(_width)


# Piston -----------------------------------------------------------------------------------------------------------


@prop("piston")
def piston(p):
    """The housing: 3 wide, 2.5 high, 3.8 deep. Its face stands at z = 0, from there the block comes out along the front."""
    p.box((3.0, 2.3, 3.6), foot=(0, 0.02, 1.9), bevel=0.22, color=PLATE, solid="Metal")
    p.box((3.3, 0.42, 4.0), foot=(0, 0, 1.95), bevel=0.12, color=CREAM, material="Wood")
    p.box((3.24, 0.36, 0.7), at=(0, 2.24, 0.36), bevel=0.12, color=CREAM, material="Wood")
    for _ in p.mirror("x"):
        p.box((0.34, 2.0, 0.7), at=(1.47, 1.25, 0.36), bevel=0.1, color=CREAM, material="Wood")
        cog(p, 0.72, 10, 0.24, at=(1.58, 1.3, 1.75), axis="x")
        cog(p, 0.46, 8, 0.2, at=(1.57, 1.02, 2.8), axis="x", color=TIN)
    p.box((2.5, 1.9, 0.2), at=(0, 1.2, 0.03), bevel=0.02, color="1D1A26", parts=[block((2.5, 1.9, 0.1))])
    for z in (1.4, 2.6):
        p.cylinder(0.3, 0.5, at=(0.6, 2.45, z), segments=16, color=RED if z < 2 else SUN)
    p.key(1.4, at=(-0.35, 1.35, 3.7), rot=(0, 180, 0))


@prop("piston_block")
def piston_block(p):
    """The moving block at rest, its padded face at z = -0.9. It may travel up to 3.6."""
    p.handmade = 0
    p.box((2.4, 1.72, 0.5), at=(0, 1.03, -0.28), bevel=0.12, color=CREAM, material="Wood")
    p.box((2.3, 1.62, 0.52), at=(0, 1.03, -0.66), bevel=0.2, tint=True, color=RED)
    p.prism(star(0.52), 0.12, at=(0, 1.03, -0.93), bevel=0.03, color="FFF3D0", parts=[rod(0.4, 0.1, rot=(90, 0, 0))])
    for x in (-0.7, 0.7):
        p.cylinder(0.24, 3.7, at=(x, 1.03, 1.75), axis="z", segments=14, look="metallic", color=TIN)
    p.solid("Box", "Wood", (2.4, 1.72, 0.9), at=(0, 1.03, -0.47))
    p.solid("Box", "Metal", (1.9, 1.0, 3.6), at=(0, 1.03, 1.75))


# Turntable --------------------------------------------------------------------------------------------------------


def _turntable(name, radius):
    @prop(name)
    def turntable(p):
        """A disc that lies 0.03 above the floor and carries the ball round. All of it turns."""
        p.handmade = 0
        slices = 8
        for i in range(slices):
            turns = np.radians(np.linspace(0, 360 / slices, 7) + 360 / slices * i)
            shape = [(0, 0), *zip((radius - 0.35) * np.cos(turns), (radius - 0.35) * np.sin(turns))]
            style = {"tint": True, "color": SKY} if i % 2 else {"color": WHITE}
            wide = 2 * radius * math.sin(math.pi / slices)
            middle = math.pi * (2 * i + 1) / slices
            p.prism(
                shapely.Polygon(shape).buffer(-0.02), 0.2, at=(0, -0.07, 0), axis="y", bevel=0.02, material="Fabric",
                parts=[block((radius * 0.92, wide * 0.4, 0.2), (radius * 0.5 * math.cos(middle), radius * 0.5 * math.sin(middle), 0.004), (0, 0, math.degrees(middle)))] if i % 2 else False,
                **style,
            )  # fmt: skip
        p.cylinder(radius - 0.2, 0.2, at=(0, -0.07, 0), mesh=False, color=WHITE, material="Fabric")
        p.lathe(
            [(radius - 0.42, -0.2), (radius, -0.2), (radius, 0.045), (radius - 0.42, 0.045), (radius - 0.42, -0.2)],
            bevel=0.03,
            segments=56,
            color=DARK_WOOD,
            parts=[rod(radius, 0.2, (0, -0.085, 0), material="Wood")],
        )
        for i in p.repeat_circle(4, radius=radius * 0.62, start=22.5 + 45):
            p.prism(
                chevron(1.5, 0.9, 0.4),
                0.05,
                at=(0, 0.035, 0),
                rot=(0, 90, 0),
                axis="y",
                bevel=0.015,
                color=INK,
                parts=[block((0.86, 0.34, 0.05), (x * 0.34, 0.03, 0.01), (0, 0, -x * 31)) for x in (-1, 1)],
            )
        p.lathe(
            [(0, -0.1), (0.8, -0.1), (0.8, 0.04), (0.6, 0.06), (0, 0.06)],
            bevel=0.02,
            segments=28,
            look="metallic",
            color=BRASS,
        )
        p.solid("Cylinder", "Wood", (0.5, radius * 2, radius * 2), at=(0, -0.22, 0), rot=(0, 0, 90))


_turntable("turntable", 5.0)
_turntable("turntable_small", 3.4)


# Raft and drawbridge ----------------------------------------------------------------------------------------------


@prop("raft")
def raft(p):
    """6 x 6, its deck at y = 0. Low bumpers on both sides (X), open at the front and the back."""
    p.handmade = 0
    p.planks((6, 0.4, 6), at=(0, -0.2, 0), count=8, run="x", color=WOOD, material="WoodPlanks", vary=0.04)
    for _ in p.mirror("z"):
        p.cylinder(0.78, 5.5, at=(0, -1.12, 1.75), axis="x", bevel=0.085, segments=18, color=DARK_WOOD, material="Wood")
        for x in (-1.9, 1.9):
            p.cylinder(0.84, 0.3, at=(x, -1.12, 1.75), axis="x", bevel=0.05, segments=18, look="metallic", color=BRASS)
    for _ in p.mirror("x"):
        p.capsule(0.36, 6.0, at=(2.78, 0.3, 0), axis="z", tint=True, color=RED)
        for z in (-1.7, 0, 1.7):
            p.cylinder(0.41, 0.34, at=(2.78, 0.3, z), axis="z", bevel=0.05, segments=14, color=CREAM)
        p.solid("Box", "Wood", (0.7, 0.72, 5.9), at=(2.78, 0.3, 0))
    # The shaggy mat stops a ball that would roll across bare planks and off the other side.
    p.prism(rounded(4.5, 5.0, 0.35), 0.16, at=(0, -0.05, 0), axis="y", bevel=0.03, color=CREAM, material="Fabric")
    p.prism(
        rounded(3.6, 4.1, 0.25),
        0.1,
        at=(0, 0.0, 0),
        axis="y",
        bevel=0.02,
        tint=True,
        color=RED,
        material="Fabric",
        parts=[block((3.6, 4.1, 0.1))],
    )
    p.prism(
        rounded(2.9, 3.4, 0.2),
        0.1,
        at=(0, 0.01, 0),
        axis="y",
        bevel=0.02,
        color=CREAM,
        material="Fabric",
        parts=[block((2.9, 3.4, 0.1))],
    )
    for _ in p.mirror("z"):
        for x in np.linspace(-2.05, 2.05, 9):
            p.box(
                (0.22, 0.1, 0.4),
                at=(x, 0.0, 2.6),
                rot=(0, 8 * math.sin(x * 9), 0),
                bevel=0.03,
                color=WHITE,
                parts=False,
            )
    p.solid("Box", "Rough", (6, 0.8, 6), at=(0, -0.4, 0))
    # A paper pennant on one corner shows from afar where the raft is.
    p.cylinder(0.13, 3.4, foot=(2.78, 0.4, 2.45), segments=12, color=WHITE)
    p.ball(0.24, at=(2.78, 3.9, 2.45), detail=2, color=BRASS)
    p.sheet(
        [(0, 0), (0, 1.15), (1.7, 0.58)],
        0.12,
        at=(2.86, 2.55, 2.45),
        wave=(0.14, 0.8),
        tint=True,
        color=RED,
        parts=[block((0.8, 0.95, 0.12), (0.45, 0.58, 0)), block((0.75, 0.45, 0.12), (1.15, 0.58, 0.04))],
    )


BRIDGE_LENGTH = 8.0


@prop("drawbridge")
def drawbridge(p):
    """Lying flat: 6 wide, 8 long, from the hinge at the origin towards the front."""
    p.handmade = 0
    middle = -BRIDGE_LENGTH / 2
    p.planks(
        (6, 0.42, BRIDGE_LENGTH), at=(0, -0.21, middle), count=10, run="x", color=WOOD, material="WoodPlanks", vary=0.04
    )
    p.solid("Box", "Wood", (6, 0.6, BRIDGE_LENGTH), at=(0, -0.3, middle))
    for _ in p.mirror("x"):
        p.box(
            (0.5, 0.95, BRIDGE_LENGTH),
            at=(2.95, 0.12, middle),
            bevel=0.14,
            tint=True,
            color=RED,
            solid="Wood",
            material="Wood",
        )
        p.box((0.5, 0.4, BRIDGE_LENGTH - 0.4), at=(1.6, -0.55, middle), bevel=0.08, color=DARK_WOOD, material="Wood")
        for z in (-1.4, -4, -6.6):
            p.peg(0.155, at=(2.95, 0.58, z), color=BRASS, parts=False)
        # A cog on each side of the hinge, as if the bridge were lifted by clockwork.
        cog(p, 1.15, 12, 0.34, at=(3.4, -0.25, 0), axis="x")


@prop("drawbridge_posts")
def drawbridge_posts(p):
    """Two posts beside the hinge, each with a cog that turns to and fro and a lamp."""
    for side in p.mirror("x"):
        p.box(
            (1.0, 5.4, 1.1),
            foot=(4.25, -1.6, 0),
            bevel=0.15,
            taper=0.86,
            color=CREAM,
            material="Wood",
            solid="Wood",
            parts=[block((0.95, 5.4, 1.0))],
        )
        p.box((1.3, 0.4, 1.4), foot=(4.25, 3.6, 0), bevel=0.12, color=WOOD, material="Wood")
        p.cylinder(0.3, 0.75, foot=(4.25, 4.0, 0), segments=14, look="neon", color="FFE3A3")
        p.lathe(
            [(0, 0), (0.62, 0), (0.3, 0.42), (0, 0.5)],
            at=(4.25, 4.7, 0),
            bevel=0.05,
            segments=18,
            tint=True,
            color=RED,
            parts=[rod(0.55, 0.22, (0, 0.12, 0)), rod(0.28, 0.24, (0, 0.34, 0))],
        )
        cog(p, 0.7, 8, 0.28, at=(3.4, 1.5, 0), axis="x", color=TIN)
    p.light((4.25, 4.5, 0), range=12, brightness=0.7)


# Windmill ---------------------------------------------------------------------------------------------------------

MILL_HUB = 8.1  # height of the axle
MILL_FACE = 3.45  # the sails turn this far behind the middle (+Z), where the ball comes from


@prop("windmill_tower")
def windmill_tower(p):
    """The lane, up to 8 wide, runs through the arch: 5 wide, 4 high, 5.4 deep. The sails belong on its back, where the ball
    comes from."""
    depth, half = 5.4, 5.05
    arch = shapely.box(-2.5, -1, 2.5, 2.2).union(
        shapely.affinity.scale(shapely.Point(0, 2.2).buffer(1, quad_segs=9), 2.5, 1.85)
    )
    wall = shapely.box(-half + 0.35, -0.6, half - 0.35, 4.45).buffer(0.35, quad_segs=4).difference(arch)
    p.prism(
        wall, depth, bevel=0.2, look="cobble", color="E9E2D2",
        parts=[
            *(block((half - 2.5, 4.9, depth), (x * (half + 2.5) / 2, 1.85, 0)) for x in (-1, 1)), block((5.02, 0.95, depth), (0, 4.35, 0)),
            *(block((1.0, 1.0, depth - 0.05), (x * 2.35, 3.72, 0), (0, 0, 45)) for x in (-1, 1)),
        ],
    )  # fmt: skip
    # A ring of dressed stones around both mouths.
    for _ in p.mirror("z"):
        for i in range(9):
            turn = math.pi * i / 8
            x, y = 2.62 * math.cos(turn), 2.2 + 1.98 * math.sin(turn)
            lean = math.degrees(math.atan2(y - 2.2, x * 0.75)) if 0 < i < 8 else (0 if i == 0 else 180)
            p.box(
                (0.62, 0.86, 0.5),
                at=(x + 0.12 * math.cos(turn), y + 0.08, depth / 2 - 0.02),
                rot=(0, 0, lean),
                bevel=0.085,
                color="C9BFA8" if i % 2 else "B8AC93",
                wobble=0.02,
                parts=i % 2 == 0,
                material="Slate",
            )
    for x in (-1, 1):
        p.solid("Box", "Stone", (half - 2.5, 5.6, depth), at=(x * (half + 2.5) / 2, 2.2, 0))
    p.solid("Box", "Stone", (5, 0.8, depth), at=(0, 4.45, 0))
    p.solid("Cylinder", "Wood", (7, 6.4, 6.4), at=(0, 8.4, 0), rot=(0, 0, 90))

    # Balcony with a fence.
    p.lathe(
        [(0, 4.75), (3.85, 4.75), (4.0, 4.95), (3.95, 5.12), (0, 5.12)],
        bevel=0.08,
        segments=36,
        color=WOOD,
        material="WoodPlanks",
        parts=[rod(3.95, 0.36, (0, 4.93, 0))],
    )
    for i in p.repeat_circle(12, radius=3.7, start=15):
        p.box((0.26, 0.95, 0.26), foot=(0, 5.05, 0), bevel=0.06, color=CREAM, material="Wood", parts=i % 2 == 0)
    p.lathe(
        [(3.55, 5.94), (3.86, 5.94), (3.86, 6.18), (3.55, 6.18), (3.55, 5.94)],
        bevel=0.05,
        segments=28,
        color=CREAM,
        parts=False,
    )

    # The tower, its cap and the axle.
    tower = [(0, 5.05), (3.05, 5.05), (2.72, 7.6), (2.36, 10.3), (0, 10.3)]
    p.lathe(
        tower,
        bevel=0.08,
        segments=32,
        color="FBF3E2",
        gradient=("EADFC8", "FFFAEE"),
        parts=[rod(2.9, 2.6, (0, 6.3, 0)), rod(2.6, 1.7, (0, 8.4, 0)), rod(2.42, 1.2, (0, 9.75, 0))],
    )
    p.lathe(
        [(0, 10.1), (2.95, 10.1), (3.05, 10.32), (2.5, 11.0), (1.72, 12.1), (0.72, 13.1), (0, 13.45)],
        bevel=0.08,
        segments=32,
        tint=True,
        color=RED,
        parts=[
            rod(3.0, 0.42, (0, 10.32, 0)),
            rod(2.5, 0.75, (0, 10.85, 0)),
            rod(1.9, 0.8, (0, 11.55, 0)),
            rod(1.2, 0.75, (0, 12.25, 0)),
            rod(0.6, 0.6, (0, 12.85, 0)),
        ],
    )
    for y, r in ((10.9, 2.62),):
        p.cylinder(r, 0.2, at=(0, y, 0), bevel=0.06, segments=32, color="FFF3D0", parts=False)
    p.key(1.7, at=(0, 13.3, 0), rot=(90, 0, 0))
    p.cylinder(0.5, 2.6, at=(0, MILL_HUB, 2.4), axis="z", segments=20, color=DARK_WOOD, material="Wood")
    p.cylinder(0.95, 0.5, at=(0, MILL_HUB, 2.72), axis="z", bevel=0.1, segments=28, color=WOOD, material="Wood")

    # Windows, one with a flower box, and a round button window at the front.
    for turn, y in ((90, 7.0), (-90, 7.0), (0, 6.9)):
        with p.group(rot=(0, turn, 0)):
            z = -2.82
            p.box((1.3, 1.6, 0.3), at=(0, y, z), rot=(7, 0, 0), bevel=0.1, color=WOOD, material="Wood")
            p.box((0.94, 1.22, 0.36), at=(0, y, z), rot=(7, 0, 0), bevel=0.05, look="neon", color="FFD98A")
            p.box((0.14, 1.24, 0.46), at=(0, y, z), rot=(7, 0, 0), bevel=0.04, color=WOOD, parts=False)
            p.box((0.96, 0.14, 0.46), at=(0, y, z), rot=(7, 0, 0), bevel=0.04, color=WOOD, parts=False)
            p.box((1.5, 0.34, 0.55), at=(0, y - 0.98, z - 0.24), bevel=0.09, tint=True, color=RED)
    p.cylinder(0.6, 0.3, at=(0, 9.2, -2.45), rot=(-8, 0, 0), axis="z", bevel=0.08, segments=20, color=SKY)
    p.light((0, 3.4, 0), range=14, brightness=0.8)


@prop("windmill_blades")
def windmill_blades(p):
    """Four cloth sails around the hub, their tips 0.35 above the floor. They turn around Z."""
    p.handmade = 0
    tip, root = MILL_HUB - 0.35, 2.0
    with p.group(at=(0, MILL_HUB, MILL_FACE)):
        for i in p.repeat_circle(4, axis="z"):
            p.box(
                (0.36, tip - 0.2, 0.3),
                at=(0, (tip + 0.2) / 2, 0),
                bevel=0.08,
                taper=0.8,
                color=WOOD,
                material="Wood",
                parts=[block((0.34, tip - 0.2, 0.3))],
            )
            cloth = {"tint": True, "color": RED} if i % 2 == 0 else {"color": WHITE}
            length = tip - root - 0.2
            p.prism(
                rounded(1.5, length, 0.2), 0.14, at=(0, root + length / 2, 0.14), bevel=0.05, warp=lambda q: q + np.outer(0.13 * np.cos(q[:, 0] * 2.0), (0, 0, 1)), material="Fabric",
                parts=[block((1.5, length, 0.14), (0, 0, 0.08))], **cloth,
            )  # fmt: skip
            for y in np.linspace(root + 0.15, tip - 0.3, 5):
                p.box((1.76, 0.2, 0.2), at=(0, y, -0.02), bevel=0.05, color=WOOD, material="Wood", parts=False)
            for x in (-0.8, 0.8):
                p.box((0.2, length + 0.25, 0.22), at=(x, root + length / 2, 0), bevel=0.05, color=WOOD, material="Wood")
            p.solid("Box", "Wood", (1.8, tip - root, 0.44), at=(0, (tip + root) / 2, 0.04))
        p.cylinder(0.78, 0.6, at=(0, 0, 0.05), axis="z", bevel=0.14, segments=28, color=CREAM, material="Wood")
        p.prism(star(0.55), 0.2, at=(0, 0, 0.4), bevel=0.06, color=SUN, parts=[rod(0.4, 0.2, rot=(90, 0, 0))])


# Logs and barrels -------------------------------------------------------------------------------------------------

ROLLER = 0.42


@prop("roller")
def roller(p):
    """A lagged drum, 3.2 long, radius 0.42, its axis along X through the origin."""
    p.handmade = 0
    p.cylinder(ROLLER - 0.05, 3.2, axis="x", bevel=0.05, segments=16, color=DARK_WOOD, material="Wood")
    for i in p.repeat_circle(6, radius=ROLLER - 0.06, axis="x"):
        style = {"tint": True, "color": SUN} if i % 2 == 0 else {"color": CREAM}
        p.box((3.1, 0.12, 0.34), bevel=0.04, material="Wood", parts=[block((3.1, 0.12, 0.34))], **style)


BARREL = 1.15


@prop("barrel_gate")
def barrel_gate(p):
    """A barrel lying on its side, 3 long and 2.3 high, its axis along the lane (Z). It rolls sideways."""
    p.handmade = 0
    with p.group(at=(0, BARREL, 0)):
        p.lathe(
            [(0, -1.5), (0.82, -1.5), (0.94, -1.4), (1.05, -0.8), (1.1, 0), (1.05, 0.8), (0.94, 1.4), (0.82, 1.5), (0, 1.5)], axis="z", bevel=0.05, segments=32, color=WOOD, material="WoodPlanks",
            parts=[rod(0.95, 2.95), rod(1.07, 1.7)],
        )  # fmt: skip
        for z, r in ((-1.22, 1.03), (-0.5, 1.13), (0.5, 1.13), (1.22, 1.03)):
            p.cylinder(r, 0.26, at=(0, 0, z), axis="z", bevel=0.05, segments=32, tint=True, color=RED)
        for _ in p.mirror("z"):
            p.prism(
                star(0.5),
                0.2,
                at=(0, 0, -1.5),
                bevel=0.06,
                color="FFF3D0",
                parts=[block((1.0, 0.3, 0.2)), block((0.3, 1.0, 0.2))],
            )
        p.solid("Cylinder", "Wood", (3.0, BARREL * 2, BARREL * 2), rot=(0, 90, 0))


@prop("barrel_track")
def barrel_track(p):
    """Two flat strips across the lane that show where the barrel rolls."""
    p.handmade = 0
    for _ in p.mirror("z"):
        p.box((6.8, 0.12, 0.3), at=(0, -0.025, 0.85), bevel=0.02, color=DARK_WOOD, material="Wood")
        for x in np.linspace(-3, 3, 5):
            p.cylinder(0.09, 0.05, at=(x, 0.03, 0.85), bevel=0, segments=8, color=BRASS, parts=False)
