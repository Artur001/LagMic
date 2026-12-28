"""Neon Nebula: the big tin toys, one or two for each hole: rocket, robots, planet, saucer, satellite, sandwich ..."""

import math

from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import block, orb, rod, softened, star, triangle


def star_parts(size, thick=0.4, color=None):
    """A star with five points for the version made of parts: three long triangles, six wedges."""

    def corner(turn, far):
        a = math.radians(turn)
        return far * math.cos(a), far * math.sin(a)

    tips = [corner(90 + 72 * k, size) for k in range(5)]
    dents = [corner(126 + 72 * k, size * 0.382) for k in range(5)]
    found = []
    for i, corners in enumerate(
        ((tips[4], tips[1], dents[2]), (tips[0], tips[2], dents[3]), (tips[0], tips[3], dents[1]))
    ):
        found += triangle(corners, thick * (1 - 0.04 * i), color=color)
    return found


HULL, INDIGO, DEEP = "C9D2F0", "5561B8", "2C3168"
CYAN, PINK, LIME, ORANGE = "22E3FF", "FF4FD8", "B6FF4A", "FF9A3D"
TIN = {"look": "gloss", "material": "SmoothPlastic"}  # painted tin: real metal is nearly black without a sun
PAINT = {"look": "gloss", "material": "SmoothPlastic"}
GLOW = {"look": "neon"}


def rivets(p, count, radius, y, size=0.16, color=HULL):
    """A ring of round rivet heads, for the sculpted version only."""
    for _ in p.repeat_circle(count, radius=radius):
        p.ball((size, size, size * 0.6), at=(0, y, 0), detail=1, color=color, parts=False, **TIN)


def face(p, y, z, width, eyes=CYAN, smile=True):
    """Two round lamps for eyes, a little crooked, and a smile."""
    for side, size in ((-1, 0.3), (1, 0.34)):
        p.cylinder(
            size * 1.35, 0.2, at=(side * width, y, z), axis="z", bevel=0.05, segments=16, color=DEEP, parts=False, **TIN
        )
        p.ball(size, at=(side * width, y, z - 0.1), detail=2, color=eyes, **GLOW)
    if smile:
        points = [
            (math.sin(a) * width * 1.3, y - 0.35 - math.cos(a) * width * 0.9, z - 0.08)
            for a in (-1.0, -0.5, 0, 0.5, 1.0)
        ]
        p.tube(
            points,
            0.1,
            color=PINK,
            look="neon",
            parts=[block((width * 1.7, 0.2, 0.2), (0, y - 0.35 - width * 0.8, z - 0.06))],
        )


@prop("rocket", file="nebula")
def rocket(p):
    """The tin rocket with the dented nose, 16 studs tall, on its three fins."""
    p.lathe(
        [(0, 1.8), (1.5, 1.8), (2.25, 2.6), (2.75, 5.0), (2.7, 7.6), (2.2, 9.9), (0, 9.9)],
        smooth=True,
        segments=28,
        color=CREAM,
        gradient=("C7C2E6", "FFF8EC"),
        look="gloss",
        parts=[
            rod(1.95, 1.4, (0, 2.5, 0)),
            rod(2.55, 3.0, (0, 4.6, 0)),
            rod(2.7, 2.4, (0, 7.0, 0)),
            rod(2.35, 1.8, (0, 9.0, 0)),
        ],
    )

    def dent(q):
        """Somebody dropped it: the nose leans over and has a dimple."""
        t = ((q[:, 1:2] - q[:, 1:2].min()) / 4.6).clip(0, 1)
        lean = q + t**2 * [0.75, 0, 0.2]
        near = ((lean - [1.6, lean[:, 1].min() + 1.9, -1.0]) ** 2).sum(axis=1, keepdims=True)
        return lean - [0.55, 0, -0.35] * (2.718 ** (-near / 0.9))

    p.lathe(
        [(0, 0), (2.3, 0), (1.95, 1.6), (1.15, 3.2), (0.4, 4.3), (0, 4.5)],
        at=(0, 9.85, 0),
        smooth=True,
        segments=28,
        color=PINK,
        gradient=("E43CBC", "FF7BE2"),
        look="gloss",
        warp=dent,
        parts=[
            rod(2.15, 1.3, (0, 0.65, 0)),
            rod(1.75, 1.1, (0.1, 1.75, 0)),
            rod(1.2, 1.0, (0.3, 2.7, 0.05), (0, 0, -12)),
            orb((0.75, 0.95, 0.75), (0.62, 3.5, 0.1)),
        ],
    )
    p.ball(0.5, at=(0.85, 14.7, 0.2), detail=3, color=CYAN, **GLOW)
    for y, radius in ((3.35, 2.52), (9.75, 2.38)):
        p.cylinder(radius, 0.42, at=(0, y, 0), bevel=0.1, segments=28, color=INDIGO, **TIN)
        rivets(p, 14, radius, y)
    # Window with somebody's sleepy glow behind it.
    p.torus(
        1.15, 0.26, at=(0, 6.7, -2.55), axis="z", segments=24, color=ORANGE, parts=[rod(1.4, 0.4, (0, 0, 0))], **PAINT
    )
    p.cylinder(
        1.05,
        0.3,
        at=(0, 6.7, -2.6),
        axis="z",
        bevel=0.08,
        segments=22,
        color=CYAN,
        look="neon",
        parts=[rod(1.05, 0.5, (0, 0, 0))],
    )
    with p.group(at=(0, 6.7, -2.82), color=DEEP, look="painted"):
        for x in (-0.38, 0.38):
            p.box((0.42, 0.16, 0.12), at=(x, 0.1, 0), bevel=0.05)
        p.box((0.3, 0.14, 0.12), at=(0, -0.38, 0), bevel=0.05, parts=False)
    for i in p.repeat_circle(3):
        fin = [(-2.1, 5.4), (-4.7, 2.7), (-5.0, 0.0), (-3.7, 0.0), (-3.2, 1.5), (-1.7, 2.2)]
        p.prism(
            softened(fin, 0.35),
            0.62,
            axis="z",
            bevel=0.16,
            color=ORANGE,
            gradient=("E8742A", "FFB45E"),
            parts=[block((1.3, 2.9, 0.6), (-4.35, 1.45, 0)), *triangle([(-2.0, 5.6), (-5.0, 2.8), (-1.6, 2.2)], 0.58)],
            **PAINT,
        )
        p.ball((0.75, 0.32, 0.75), at=(-4.35, 0.1, 0), detail=2, color=DEEP, parts=False)
    p.lathe(
        [(0.9, 0.7), (1.45, 0.75), (1.1, 1.9), (0, 1.9)],
        segments=20,
        color=DEEP,
        bevel=0.08,
        parts=[rod(1.3, 1.2, (0, 1.3, 0))],
        **TIN,
    )
    p.solid("Cylinder", "Metal", (12, 5.6, 5.6), at=(0, 6, 0), rot=(0, 0, 90))


@prop("launch_pad", file="nebula")
def launch_pad(p):
    """The round table under the rocket and the gantry that holds it: 13 wide, 15 tall, its arm reaches to -X."""
    p.cylinder(6.3, 0.9, foot=(0, 0, 0), bevel=0.2, segments=32, color=INDIGO, gradient=("3C468F", "6A77D0"), **TIN)
    p.torus(5.9, 0.2, at=(0, 0.92, 0), segments=36, color=CYAN, look="neon", parts=[rod(6.05, 0.3, (0, 0.02, 0))])
    p.cylinder(5.6, 0.36, at=(0, 0.95, 0), bevel=0.08, segments=32, color=HULL, **TIN)
    for i in p.repeat_circle(8, radius=5.0):
        p.box((0.5, 0.2, 1.2), at=(0, 1.15, 0), bevel=0.06, color=ORANGE if i % 2 else DEEP, parts=i % 2 == 1)
    with p.group(at=(5.4, 0, 1.6), color=ORANGE, **PAINT):
        for x in (-1.1, 1.1):
            for z in (-1.1, 1.1):
                p.box((0.42, 14.2, 0.42), foot=(x, 0.6, z), bevel=0.1, parts=[rod(0.24, 14.2, (0, 0, 0))])
        for k in range(4):
            y = 2.4 + 3.4 * k
            for side in p.mirror("z"):
                p.box(
                    (0.3, 4.0, 0.3),
                    at=(0, y + 0.2, -1.1),
                    rot=(0, 0, 33 if k % 2 else -33),
                    bevel=0.07,
                    parts=k in (0, 1, 2, 3) and [block((0.3, 3.9, 0.3))],
                )
            p.box((2.7, 0.3, 2.7), at=(0, y + 1.9, 0), bevel=0.08, color=HULL, parts=k % 2 == 1)
        p.box((3.3, 0.5, 3.3), at=(0, 14.8, 0), bevel=0.12, color=PINK)
        p.ball(0.5, at=(0, 15.5, 0), detail=2, color=LIME, **GLOW)
    p.box((3.6, 0.5, 1.5), at=(3.4, 9.9, 1.0), rot=(0, -14, 0), bevel=0.1, color=HULL, **TIN)
    p.tube(
        [(4.6, 6.4, 1.2), (3.8, 5.3, 0.8), (2.9, 5.6, 0.4), (2.4, 6.4, 0.2)],
        0.24,
        color=PINK,
        parts=[rod(0.24, 3.4, (3.4, 6.0, 0.7), (0, 0, 78))],
    )
    p.effect("steam", (0, 1.4, 0))
    p.light((0, 2.5, -5.5), ORANGE, 16)


def head(p, trim, hat=None):
    """The head all robots share; its neck stands at y = 5."""
    with p.group(at=(0, 5.0, 0), rot=(0, 0, 4)):
        p.box((2.5, 1.8, 1.9), foot=(0, 0, 0), bevel=0.4, color=HULL, gradient=("AEB9E6", "E9EEFF"), **TIN)
        face(p, 1.12, -0.98, 0.55)
        for side in p.mirror("x"):
            p.cylinder(0.36, 0.34, at=(1.36, 0.95, 0), axis="x", color=trim, parts=False, **PAINT)
        if hat is None:
            p.cylinder(0.1, 0.8, foot=(0.3, 1.75, 0), color=DEEP, **TIN)
            p.ball(0.3, at=(0.3, 2.7, 0), detail=2, color=PINK, **GLOW)


def robot(p, body, trim, hat=None):
    """Body, legs, head and wind-up key that all three robots share. 7 studs tall without what they hold."""
    for side in p.mirror("x"):
        p.box((1.15, 0.7, 1.7), foot=(0.8, 0, -0.15), bevel=0.24, color=DEEP, **TIN)
        p.cylinder(0.36, 1.2, foot=(0.8, 0.6, 0), color=HULL, **TIN)
        p.ball(0.46, at=(1.75, 4.05, 0), detail=2, color=trim, parts=False, **PAINT)
    p.box((3.1, 2.9, 2.2), foot=(0, 1.7, 0), bevel=0.42, taper=0.9, color=body, **PAINT)
    p.box((2.1, 1.3, 0.24), at=(0, 3.1, -1.14), bevel=0.1, color=HULL, **TIN)
    for i, color in enumerate((LIME, ORANGE, CYAN)):
        p.ball((0.27, 0.27, 0.14), at=(-0.6 + 0.6 * i, 3.3, -1.28), detail=2, color=color, parts=i != 1, **GLOW)
    p.box((1.4, 0.2, 0.12), at=(0, 2.75, -1.28), bevel=0.05, color=DEEP, parts=False)
    p.cylinder(0.5, 0.5, at=(0, 4.75, 0), color=DEEP, parts=False, **TIN)
    head(p, trim, hat)
    turn = p.decor("Spin", (0, 3.2, 0), (0, 0, 1), period=5)
    p.key(1.5, at=(0, 3.2, 1.1), rot=(0, 180, 0), color=ORANGE, decor=turn)


def arm(p, shoulder, elbow, hand, color=HULL):
    """A bendy tin arm with a round fist."""
    p.tube(
        [shoulder, elbow, hand],
        0.27,
        color=color,
        look="metallic",
        smooth=True,
        parts=[*limb_rods(shoulder, elbow, hand)],
    )
    p.ball(0.46, at=hand, detail=3, color=ORANGE, **PAINT)


def limb_rods(*points):
    """Rods between points, for the arms of the version made of parts."""
    found = []
    for a, b in zip(points, points[1:]):
        x, y, z = (b[i] - a[i] for i in range(3))
        length = math.sqrt(x * x + y * y + z * z)
        tilt = math.degrees(math.acos(y / length))
        found.append(
            rod(
                0.27,
                length + 0.2,
                tuple((a[i] + b[i]) / 2 for i in range(3)),
                (tilt, math.degrees(math.atan2(x, z)), 0),
            )
        )
    return found


@prop("robot_golfer", file="nebula")
def robot_golfer(p):
    """He would love to be a golfer and holds his club the wrong way round: head up, grip on the ball. The ball waits."""
    robot(p, PINK, LIME)
    hands = (-0.35, 2.2, -1.9)
    arm(p, (1.7, 4.0, 0), (1.7, 2.9, -1.2), (0.1, 2.35, -1.95))
    arm(p, (-1.7, 4.0, 0), (-1.8, 3.0, -1.2), hands)
    # The club: its grip points at the ball, its head is up beside his ear.
    low, high = (-0.9, 0.35, -2.55), (1.75, 7.2, -1.35)
    p.tube([low, high], 0.13, color=CREAM, look="painted", parts=limb_rods(low, high))
    p.tube([low, tuple(low[i] + (high[i] - low[i]) * 0.24 for i in range(3))], 0.2, color=INK, parts=False)
    p.box((1.7, 0.75, 0.6), at=(2.2, 7.4, -1.3), rot=(0, 0, 21), bevel=0.2, color=ORANGE, **PAINT)
    p.ball(0.5, at=(-1.6, 0.5, -2.7), detail=3, color="FFFFFF", look="gloss")
    p.cylinder(0.2, 0.12, foot=(-1.6, 0, -2.7), color=PINK, parts=False)


@prop("robot_packer", file="nebula")
def robot_packer(p):
    """Packs glow stars into a box, very carefully, one at a time."""
    robot(p, "7C6BE8", ORANGE)
    arm(p, (1.7, 4.0, 0), (2.0, 3.2, -1.3), (1.2, 3.3, -2.5))
    arm(p, (-1.7, 4.0, 0), (-2.0, 3.2, -1.3), (-1.2, 3.3, -2.5))
    swing = p.decor("Slide", (0, 3.6, -2.6), (0, 0.9, 0), period=2.4)
    p.prism(
        star(1.15, 0.55),
        0.5,
        at=(0, 3.7, -2.75),
        bevel=0.12,
        color=LIME,
        look="neon",
        decor=swing,
        parts=star_parts(1.25),
    )
    with p.group(at=(0, 0, -3.6), color="D9A36A", look="painted", material="Cardboard"):
        for side in p.mirror("z"):
            p.box((3.0, 1.7, 0.25), foot=(0, 0, -1.1), bevel=0.05)
        for side in p.mirror("x"):
            p.box((0.25, 1.7, 2.2), foot=(1.4, 0, 0), bevel=0.05)
            p.box((1.0, 0.2, 2.2), at=(1.85, 1.75, 0), rot=(0, 0, -24), bevel=0.05, parts=False)
        p.box((2.7, 0.9, 2.0), foot=(0, 0, 0), color=LIME, look="neon", bevel=0.2)


@prop("robot_conductor", file="nebula")
def robot_conductor(p):
    """The conductor of the tube station with cap, whistle and a round green signal."""
    robot(p, INDIGO, PINK, hat=True)
    with p.group(at=(0, 6.75, 0), rot=(-4, 0, 7)):
        p.cylinder(1.3, 0.75, foot=(0, 0, 0), bevel=0.2, segments=22, color="E4406A", **PAINT)
        p.cylinder(1.36, 0.25, foot=(0, 0.02, 0), bevel=0.06, segments=22, color=DEEP)
        p.box((1.9, 0.2, 0.9), at=(0, 0.1, -1.3), rot=(10, 0, 0), bevel=0.09, color=DEEP, **PAINT)
        p.prism(star(0.38, 0.18), 0.16, at=(0, 0.5, -1.32), color=ORANGE, look="neon", parts=False)
    wave = p.decor("Swing", (-1.7, 4.0, 0), (0, 0, 1), period=2.6, amount=0.22)
    arm(p, (1.7, 4.0, 0), (2.2, 3.0, -0.4), (1.5, 2.2, -1.2))
    with p.group(decor=wave):
        p.tube(
            [(-1.7, 4.0, 0), (-2.6, 4.9, -0.3), (-2.7, 6.0, -0.6)],
            0.27,
            color=HULL,
            look="metallic",
            parts=limb_rods((-1.7, 4.0, 0), (-2.6, 4.9, -0.3), (-2.7, 6.0, -0.6)),
        )
        p.ball(0.46, at=(-2.7, 6.0, -0.6), detail=3, color=ORANGE, **PAINT)
        p.cylinder(0.12, 1.4, at=(-2.7, 6.9, -0.6), color=CREAM)
        p.cylinder(1.0, 0.3, at=(-2.7, 8.3, -0.6), axis="z", bevel=0.08, segments=22, color=LIME, look="neon")
        p.torus(1.05, 0.16, at=(-2.7, 8.3, -0.6), axis="z", segments=24, color=CREAM, parts=[rod(1.2, 0.2, (0, 0, 0))])


@prop("sleepy_planet", file="nebula")
def sleepy_planet(p):
    """A tin planet 20 studs across, made of two halves pressed together. It sleeps, and it snores a little star."""
    p.handmade = 0
    p.ball(10, detail=5, color="FF8E6E", gradient=("C74FA8", "FFC27A"), look="gloss", parts=[orb(10, color="F58A78")])
    p.torus(10.0, 0.3, at=(0, 0, 0), segments=44, color=CREAM, look="metallic", parts=[rod(10.12, 0.5, (0, 0, 0))])
    for _ in p.repeat_circle(28, radius=10.1):
        p.ball(0.3, detail=1, color=ORANGE, parts=False, **TIN)
    # Bands of paint and tin craters.
    for y, color in ((5.2, "FFD9A0"), (-5.4, "8F4FC0")):
        r = math.sqrt(100 - y * y)
        p.cylinder(
            r + 0.34,
            1.1,
            at=(0, y, 0),
            bevel=0.3,
            segments=36,
            color=color,
            look="gloss",
            parts=[rod(r + 0.3, 1.0, (0, 0, 0))],
        )
    for yaw, pitch, size in (
        (60, 28, 1.7),
        (120, -20, 2.2),
        (200, 24, 2.0),
        (285, -30, 1.6),
        (240, -8, 1.2),
        (330, 48, 1.2),
    ):
        with p.group(rot=(0, yaw, 0)), p.group(rot=(pitch, 0, 0)):
            p.torus(
                size,
                0.34,
                at=(0, 0, -9.8),
                axis="z",
                segments=22,
                color="FFB48E",
                look="gloss",
                parts=[rod(size + 0.3, 0.9, (0, 0, 0))],
            )
            p.cylinder(
                size,
                0.3,
                at=(0, 0, -9.85),
                axis="z",
                segments=22,
                color="B8589C",
                bevel=0.05,
                parts=[rod(size - 0.1, 1.0, (0, 0, 0))],
            )
    # The face looks to the front: closed eyes with lashes, rosy cheeks, a snoring mouth.
    for side in p.mirror("x"):
        curve = [
            (x, 1.6 + 0.5 * (x - 3.0) ** 2 * 0.55, -math.sqrt(max(1, 100 - x * x - 3)) + 0.05)
            for x in (1.8, 2.4, 3.0, 3.6, 4.2)
        ]
        p.tube(curve, 0.3, color=DEEP, parts=[block((2.5, 0.6, 0.7), (3.0, 1.7, -9.5), (0, -18, 0))])
        p.ball((1.0, 0.75, 0.4), at=(4.5, -0.9, -8.95), rot=(0, 26, 0), detail=2, color="FF5FA8", look="painted")
    p.ball((0.75, 0.95, 0.4), at=(0, -1.6, -9.85), detail=3, color="7A2F6E")
    p.key(5.0, at=(0, 10.0, 0), rot=(90, 0, 0), color=CYAN, decor=p.decor("Spin", (0, 10, 0), (0, 1, 0), period=9))


@prop("saucer", file="nebula")
def saucer(p):
    """A flying saucer with a smiling pilot, 9 wide. It wobbles, its lamps run around."""
    sway = p.decor("Swing", (0, 5, 0), (0.4, 0, 1), period=5, amount=0.09)
    with p.group(decor=sway):
        p.lathe(
            [(0, -1.2), (1.6, -1.1), (4.3, 0.0), (4.5, 0.3), (4.2, 0.6), (2.2, 1.3), (0, 1.4)],
            smooth=True,
            segments=32,
            color=HULL,
            gradient=("8E9ADB", "F0F3FF"),
            look="metallic",
            parts=[rod(4.4, 0.6, (0, 0.3, 0)), rod(3.2, 0.7, (0, 0.85, 0)), rod(2.6, 0.9, (0, -0.4, 0))],
        )
        p.torus(4.4, 0.3, at=(0, 0.3, 0), segments=36, color=PINK, look="gloss", parts=[rod(4.6, 0.3, (0, 0, 0))])
        for i in p.repeat_circle(8, radius=3.55):
            p.ball(0.34, at=(0, 1.0, 0), detail=2, color=(LIME, ORANGE)[i % 2], **GLOW)
        p.ball(2.1, at=(0, 1.3, 0), detail=4, color="BFF6FF", look="glass")
        # The pilot: a lime jelly bean with one antenna.
        p.ball((0.95, 1.25, 0.9), at=(0, 1.75, 0), detail=3, color=LIME, look="gloss")
        for x in (-0.36, 0.36):
            p.ball(0.27, at=(x, 2.2, -0.78), detail=2, color="FFFFFF", look="gloss")
            p.ball(0.15, at=(x, 2.2, -1.0), detail=1, color=INK)
        p.box((0.6, 0.14, 0.14), at=(0, 1.72, -0.9), bevel=0.05, color=DEEP)
    p.cylinder(1.4, 0.3, at=(0, -1.15, 0), color=CYAN, decor=sway, segments=20, **GLOW)


@prop("satellite", file="nebula")
def satellite(p):
    """A satellite made of a tin can, two chocolate-bar solar panels and a paper clip for an antenna. 13 wide."""
    p.cylinder(1.5, 3.6, axis="x", bevel=0.2, segments=24, color=HULL, **TIN)
    for x in (-1.2, 0, 1.2):
        p.torus(1.5, 0.14, at=(x, 0, 0), axis="x", segments=24, color=INDIGO, parts=False)
    p.cylinder(1.54, 0.8, axis="x", segments=24, color=PINK, bevel=0.05, **PAINT)
    for side in p.mirror("x"):
        p.cylinder(0.22, 1.2, at=(2.3, 0, 0), axis="x", color=DEEP)
        p.box((3.6, 0.3, 3.0), at=(4.6, 0, 0), bevel=0.1, color=ORANGE, **PAINT)
        for i in range(2):
            for k in range(2):
                p.box(
                    (1.55, 0.44, 1.25), at=(3.75 + 1.7 * i, 0, -0.7 + 1.4 * k), bevel=0.1, color="3E63E8", look="gloss"
                )
    clip = [
        (0, 1.4, 0),
        (0, 4.6, 0),
        (0.45, 5.2, 0),
        (0.9, 4.6, 0),
        (0.9, 2.6, 0),
        (0.55, 2.2, 0),
        (0.25, 2.6, 0),
        (0.25, 4.1, 0),
    ]
    p.tube(
        clip,
        0.14,
        color=CREAM,
        look="metallic",
        parts=[
            *limb_rods(*[(x, y, z) for x, y, z in clip[:2]]),
            *limb_rods((0.9, 4.6, 0), (0.9, 2.6, 0)),
            block((1.1, 0.28, 0.28), (0.45, 4.95, 0)),
        ],
    )
    p.ball(0.34, at=(0, 1.6, -1.2), detail=2, color=LIME, **GLOW)
    p.lathe(
        [(0, 0), (0.6, 0.1), (1.35, 0.7), (1.25, 0.8), (0.5, 0.25), (0, 0.2)],
        at=(0, -0.2, -1.4),
        rot=(-80, 0, 0),
        segments=22,
        color=CREAM,
        parts=[rod(1.3, 0.3, (0, 0.5, 0))],
        **PAINT,
    )


@prop("sandwich", file="nebula")
def sandwich(p):
    """The astronaut's sandwich. It drifts, one bite is missing. 6 studs wide."""
    turn = p.decor("Swing", (0, 0, 0), (0.3, 1, 0.2), period=11, amount=0.5)
    slice_ = softened([(-3, -2.2), (3, -2.2), (3, 0.2), (2.2, 0.5), (1.9, 1.3), (1.1, 1.5), (0.9, 2.2), (-3, 2.2)], 0.4)
    plain = [block((6, 2.6, 0.7), (0, -0.9, 0)), block((3.9, 1.9, 0.7), (-1.05, 1.25, 0))]
    with p.group(decor=turn):
        for y in (-0.95, 0.95):
            p.prism(
                slice_,
                0.75,
                at=(0, y, 0),
                axis="y",
                bevel=0.18,
                color="E8B474",
                gradient=("D79A5A", "F6D09A"),
                parts=plain,
            )
            p.prism(slice_.buffer(-0.35), 0.8, at=(0, y, 0), axis="y", bevel=0.1, color="FBE7C4", parts=False)
        p.sheet(
            slice_.buffer(0.35),
            0.16,
            at=(0, 0.42, 0),
            rot=(-90, 0, 0),
            color="86D64E",
            wave=(0.16, 1.1),
            cell=0.5,
            parts=[block((6.6, 4.6, 0.2), (0, 0, 0))],
        )
        p.box((5.9, 0.24, 4.1), at=(-0.15, 0.12, 0.1), bevel=0.08, color="FFC93D")
        for x, z in ((-1.7, 0.8), (0.5, 1.2), (-1.2, -1.2)):
            p.cylinder(0.95, 0.3, at=(x, -0.28, z), bevel=0.08, segments=16, color="F2503F", look="gloss", parts=False)
        p.box((5.6, 0.3, 4.0), at=(0, -0.3, 0.05), bevel=0.08, color="F2503F", mesh=False)
        p.cylinder(0.1, 2.6, at=(-1.4, 1.6, 0), color=CREAM)
        p.ball(0.42, at=(-1.4, 3.0, 0), detail=2, color="7BB93F", look="gloss")


@prop("station_tower", file="nebula")
def station_tower(p):
    """Control tower of the tube station, 14 tall: a big clock whose hands turn, and three round lamps in the tunnels' colours."""
    p.lathe(
        [(3.6, 0), (3.6, 0.6), (2.6, 1.4), (2.2, 5.5), (2.4, 7.0)],
        segments=28,
        color=INDIGO,
        gradient=("4A3F92", "7C88E0"),
        bevel=0.1,
        parts=[rod(3.5, 0.8, (0, 0.4, 0)), rod(2.45, 6.4, (0, 3.9, 0))],
        **PAINT,
    )
    p.cylinder(4.0, 0.5, at=(0, 7.1, 0), bevel=0.12, segments=30, color=HULL, **TIN)
    p.cylinder(3.0, 2.6, at=(0, 8.6, 0), bevel=0.1, segments=28, color="FFE2A6", look="neon")
    for _ in p.repeat_circle(8, radius=3.05):
        p.box((0.35, 2.7, 0.35), at=(0, 8.6, 0), bevel=0.08, color=DEEP)
    p.lathe(
        [(4.3, 0), (4.1, 0.5), (2.4, 1.7), (0.6, 2.3), (0, 2.35)],
        at=(0, 9.9, 0),
        smooth=True,
        segments=30,
        color=PINK,
        look="gloss",
        parts=[rod(4.2, 0.6, (0, 0.3, 0)), rod(3.0, 0.7, (0, 0.9, 0)), rod(1.6, 0.7, (0, 1.5, 0))],
    )
    p.ball(0.7, at=(0, 12.8, 0), detail=3, color=CYAN, **GLOW)
    for i, (y, color) in enumerate(((2.2, LIME), (3.6, CYAN), (5.0, PINK))):
        p.cylinder(0.55, 0.3, at=(0, y, -2.5), axis="z", segments=18, bevel=0.06, color=color, look="neon")
    p.light((0, 8.6, -3.5), "FFD9A0", 20)


@prop("station_clock", file="nebula")
def station_clock(p):
    """A double-faced clock on a sturdy post, solid. 7 tall."""
    p.lathe(
        [(1.45, 0), (1.45, 0.5), (0.9, 1.0), (0.55, 1.5), (0.5, 3.6)],
        segments=22,
        color=INDIGO,
        bevel=0.08,
        parts=[rod(1.42, 1.0, (0, 0.5, 0)), rod(0.55, 2.8, (0, 2.3, 0))],
        **PAINT,
    )
    p.cylinder(1.7, 0.8, at=(0, 5.2, 0), axis="z", bevel=0.18, segments=28, color=ORANGE, **PAINT)
    for turn in (0, 180):
        with p.group(rot=(0, turn, 0)):
            p.cylinder(
                1.4,
                0.2,
                at=(0, 5.2, -0.42),
                axis="z",
                bevel=0.05,
                segments=26,
                color="FFF6DA",
                look="neon",
                parts=turn == 0,
            )
            for i, (length, period) in enumerate(((0.75, 24), (1.1, 5))):
                spin = p.decor("Spin", (0, 5.2, -0.6), (0, 0, 1), period=-period)
                p.box(
                    (0.22, length, 0.16),
                    at=(0, 5.2 + length / 2, -0.58 - 0.04 * i),
                    bevel=0.05,
                    color=DEEP,
                    decor=spin,
                    parts=turn == 0,
                )
    p.solid("Cylinder", "Metal", (4, 2.9, 2.9), at=(0, 2, 0), rot=(0, 0, 90))


@prop("control_desk", file="nebula")
def control_desk(p):
    """A desk full of big buttons and a lever. 6 wide."""
    side = softened([(-1.6, 0), (1.6, 0), (1.6, 3.4), (0.9, 3.4), (-1.6, 1.9)], 0.25)
    p.prism(
        side,
        5.6,
        axis="x",
        bevel=0.2,
        color=INDIGO,
        parts=[block((5.6, 1.9, 3.2), (0, 0.95, 0)), block((5.6, 1.6, 2.9), (0, 1.95, 0.05), (31, 0, 0))],
        **PAINT,
    )
    with p.group(at=(0, 2.72, -0.42), rot=(31, 0, 0)):
        for i, (x, z, color) in enumerate(
            ((-2.0, 0.5, PINK), (-1.0, -0.4, LIME), (0.0, 0.5, ORANGE), (0.9, -0.4, CYAN))
        ):
            p.cylinder(
                0.46, 0.4, foot=(x, 0, z), bevel=0.12, segments=16, color=color, look="neon" if i % 2 else "gloss"
            )
        p.cylinder(0.12, 1.3, foot=(2.0, 0, 0), color=HULL, **TIN)
        p.ball(0.36, at=(2.0, 1.4, 0), detail=2, color=PINK, look="gloss")
    p.box((4.6, 2.0, 0.4), foot=(0, 3.3, 1.2), bevel=0.15, color=HULL, **TIN)
    p.box(
        (4.0, 1.5, 0.3), at=(0, 4.3, 0.95), bevel=0.08, color="123B66", look="painted", parts=[block((4.0, 1.5, 0.3))]
    )
    p.prism(star(0.55, 0.26), 0.2, at=(-1.0, 4.3, 0.76), color=LIME, look="neon", parts=star_parts(0.55, 0.2))
    p.tube(
        [(-0.3, 4.0, 0.78), (0.3, 4.6, 0.78), (0.8, 4.1, 0.78), (1.5, 4.7, 0.78)],
        0.09,
        color=CYAN,
        look="neon",
        parts=[block((1.8, 0.16, 0.16), (0.6, 4.35, 0.78), (0, 0, 14))],
    )


@prop("machine_head", file="nebula")
def machine_head(p):
    """The upright head of the pinball machine: a glowing picture of a comet between stars, 34 wide and 15 tall, bulbs all around."""
    p.box((34, 14, 3), foot=(0, 0, 1.5), bevel=0.7, color=INDIGO, gradient=("4A3A96", "7A6BE8"), **PAINT)
    p.box((31, 11, 0.6), at=(0, 7, -0.1), bevel=0.25, color="1B1F66", look="painted")
    p.ball((3.0, 3.0, 0.9), at=(7.6, 8.2, -0.5), detail=4, color=ORANGE, **GLOW)
    for i, (dy, length, color) in enumerate(((1.5, 13, PINK), (0, 17, "FFD35C"), (-1.5, 12, CYAN))):
        p.box(
            (length, 0.9, 0.5),
            at=(7.6 - length / 2, 8.2 + dy - 1.0 - 0.2 * i, -0.55),
            rot=(0, 0, 7),
            bevel=0.2,
            color=color,
            look="neon",
        )
    for x, y, size in ((-12, 11, 0.9), (-6, 3.6, 0.7), (12.6, 3.6, 1.1), (0, 11.2, 0.6), (13, 11, 0.7)):
        p.prism(
            star(size * 1.3, size * 0.6),
            0.4,
            at=(x, y, -0.55),
            color=LIME,
            look="neon",
            bevel=0.08,
            parts=size > 0.8 and star_parts(size * 1.4),
        )
    for i in p.array(9, (3.9, 0, 0)):
        p.ball(0.62, at=(0, 14.3, 0.6), detail=2, color=(PINK, CYAN, LIME)[i % 3], **GLOW)
    for side in p.mirror("x"):
        for k in range(3):
            p.ball(0.62, at=(17.2, 2.6 + 4.2 * k, 0.6), detail=2, color=(CYAN, LIME, PINK)[k], **GLOW)
    p.prism(
        star(3.6, 1.45), 1.2, at=(0, 16.6, 1.2), bevel=0.25, color="FFD35C", look="neon", parts=star_parts(3.6, 1.0)
    )
    p.light((0, 8, -6), PINK, 26)


@prop("bumper_star", file="nebula")
def bumper_star(p):
    """The glowing star on top of a bumper; it turns slowly. Stands on the bumper's floor."""
    turn = p.decor("Spin", (0, 0, 0), (0, 1, 0), period=6)
    p.prism(
        star(2.0, 0.8),
        0.55,
        at=(0, 1.75, 0),
        axis="y",
        bevel=0.16,
        tint=True,
        color=PINK,
        look="neon",
        decor=turn,
        parts=star_parts(2.0, 0.5),
    )
    p.cylinder(0.55, 0.3, at=(0, 2.12, 0), bevel=0.1, segments=16, color=CREAM, look="gloss", decor=turn)


@prop("glow_peg", file="nebula")
def glow_peg(p):
    """A peg of the pinball machine, radius 0.6, 2.4 tall, solid."""
    p.handmade = 0
    p.cylinder(0.6, 1.9, foot=(0, -0.1, 0), bevel=0.12, segments=16, color=CREAM, look="gloss")
    p.ball(0.62, at=(0, 1.95, 0), detail=3, tint=True, color=CYAN, look="neon")
    p.solid("Cylinder", "Metal", (2.4, 1.2, 1.2), at=(0, 1.2, 0), rot=(0, 0, 90))


@prop("orbit_moon", file="nebula")
def orbit_moon(p):
    """A little moon on a trolley that circles something. Solid, radius 1.2."""
    p.handmade = 0
    p.cylinder(1.0, 0.35, at=(0, 0.2, 0), bevel=0.1, segments=20, color=DEEP)
    p.ball(1.2, at=(0, 1.35, 0), detail=4, color="FFF1C9", gradient=("E8C98A", "FFF8E0"), look="gloss")
    for x, y, z, r in ((0.5, 1.7, -0.9, 0.3), (-0.6, 1.2, -0.95, 0.38), (0.2, 2.35, -0.4, 0.26)):
        p.ball((r, r, r * 0.6), at=(x, y, z), detail=2, color="D9B26E", parts=False)
    p.torus(
        1.3,
        0.14,
        at=(0, 1.35, 0),
        rot=(0, 0, 18),
        segments=26,
        tint=True,
        color=CYAN,
        look="neon",
        parts=[rod(1.42, 0.18, (0, 0, 0))],
    )
    p.solid("Cylinder", "Metal", (2.6, 2.5, 2.5), at=(0, 1.3, 0), rot=(0, 0, 90))
