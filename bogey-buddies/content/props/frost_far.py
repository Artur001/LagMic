"""What stands around every hole of Frosty Hollow in the distance: rolling hills with villages whose windows are lit.
They are seen from a hundred studs and more through the haze, so shapes are big and simple. Front (-Z) towards the hole."""

import math

from golfkit.props import prop
from golfkit.shapes import block, lump, orb, rod

FAR_SNOW = {"color": "DCE9FA", "gradient": ("B4CDEE", "F4F9FF"), "material": "SmoothPlastic"}
FAR_PINE, FAR_ROOF, FAR_WALL, FAR_WINDOW = "23584F", "F4F9FF", "B4674F", "FFC861"


def _island(p, wide, deep, hills):
    """A floating island like the one we play on: snow on top, blue rock below."""
    p.lathe(
        [
            (0.1 * wide, -0.42 * wide),
            (0.5 * wide, -0.24 * wide),
            (0.86 * wide, -0.1 * wide),
            (wide, -1),
            (0.9 * wide, 0.6),
            (0, 0.8),
        ],
        smooth=True,
        segments=15,
        wobble=0.06,
        color="A9BFE0",
        gradient=("7C90BE", "F4F9FF"),
        material="SmoothPlastic",
        parts=[rod(wide, 4, (0, -1.4, 0)), rod(0.72 * wide, 0.16 * wide, (0, -3.4 - 0.08 * wide, 0))],
    )
    p.blob(
        [lump((x, 0, z), (rx, tall, rz)) for x, z, rx, tall, rz in hills],
        melt=3,
        floor=0,
        triangles=600,
        parts=[orb((rx, tall, rz), (x, 0, z)) for x, z, rx, tall, rz in hills],
        **FAR_SNOW,
    )


def _pine(p, at, tall, plain=True):
    """A pointed pine; in plain parts two steps, or nothing."""
    p.lathe(
        [(0.3 * tall, 0), (0.17 * tall, 0.42 * tall), (0.2 * tall, 0.42 * tall), (0, tall)],
        at=at,
        bevel=0.1,
        segments=7,
        color=FAR_PINE,
        gradient=(FAR_PINE, "E4EFFB"),
        material="SmoothPlastic",
        parts=[rod(0.26 * tall, 0.5 * tall, (0, 0.25 * tall, 0)), rod(0.14 * tall, 0.45 * tall, (0, 0.7 * tall, 0))]
        if plain
        else False,
    )


def _house(p, at, size, turn, plain=True):
    """A cottage with one lit window; the roof is a turned square block, as in a child's drawing."""
    with p.group(at=at, rot=(0, turn, 0), scale=size):
        p.box((4, 4, 4.4), foot=(0, -1, 0), bevel=0.1, color=FAR_WALL, material="SmoothPlastic", parts=plain and None)
        p.box(
            (3.7, 3.7, 5.2),
            at=(0, 3.1, 0),
            rot=(0, 0, 45),
            bevel=0.4,
            color=FAR_ROOF,
            material="SmoothPlastic",
            parts=[block((3.7, 3.7, 5.2))] if plain else False,
        )
        p.box((1.5, 1.6, 0.3), at=(0, 1.4, -2.2), look="neon", color=FAR_WINDOW, parts=plain and None)


@prop("far_village", file="frost")
def far_village(p):
    """An island with a church and cottages on two hills; 60 wide, 34 high."""
    p.handmade = 0
    _island(p, 30, 12, [(-9, 3, 17, 9, 12), (11, 2, 15, 7, 12)])
    _house(p, (3, 3.4, -9), 1.5, 14)
    _house(p, (17, 4.6, -5), 1.4, -20)
    _house(p, (-20, 5.6, -3), 1.3, -12, plain=False)
    _house(p, (10, 6.4, 1), 1.2, 6, plain=False)
    # The church
    p.box((4, 11, 4), foot=(-9, 5, -4), bevel=0.1, color=FAR_WALL, material="SmoothPlastic")
    p.cone(
        3.2,
        8,
        foot=(-9, 16, -4),
        segments=6,
        color=FAR_ROOF,
        material="SmoothPlastic",
        parts=[rod(2.9, 2.2, (0, -2.9, 0)), rod(1.5, 3.4, (0, -0.8, 0))],
    )
    p.box((1.3, 2, 0.3), at=(-9, 12.6, -6), look="neon", color=FAR_WINDOW)
    for x, y, z, tall in ((24, 0.6, -10, 11), (-23, 0.8, -11, 10), (-16, 5, -8, 7), (26, 1, -2, 8), (-4, 5, -8.5, 6)):
        _pine(p, (x, y, z), tall, plain=tall > 10)


@prop("far_peaks", file="frost")
def far_peaks(p):
    """An island with two round-topped mountains and a wood at their feet; 64 wide, 45 high."""
    p.handmade = 0
    _island(p, 32, 12, [(0, -8, 24, 5, 12)])
    for x, z, wide, tall, turn in ((-8, 5, 18, 32, 10), (13, 3, 14, 21, 40)):
        with p.group(at=(x, 0, z), rot=(0, turn, 0)):
            p.lathe(
                [(wide, 0), (0.72 * wide, 0.3 * tall), (0.4 * wide, 0.68 * tall), (0, 0.7 * tall)],
                smooth=True,
                segments=9,
                wobble=0.05,
                color="8FAAD8",
                gradient=("7F9CCF", "B5CBEC"),
                material="SmoothPlastic",
                parts=[
                    rod(0.86 * wide, 0.3 * tall, (0, 0.15 * tall, 0)),
                    rod(0.66 * wide, 0.22 * tall, (0, 0.4 * tall, 0)),
                ],
            )
            p.lathe(
                [(0.58 * wide, 0.5 * tall), (0.42 * wide, 0.68 * tall), (0.13 * wide, 0.97 * tall), (0, tall)],
                smooth=True,
                segments=9,
                wobble=0.05,
                color="F8FBFF",
                material="SmoothPlastic",
                parts=[
                    rod(0.46 * wide, 0.2 * tall, (0, 0.6 * tall, 0)),
                    rod(0.27 * wide, 0.18 * tall, (0, 0.78 * tall, 0)),
                    rod(0.11 * wide, 0.12 * tall, (0, 0.92 * tall, 0)),
                ],
            )
    for i, (x, z, tall) in enumerate(
        ((-25, -10, 12), (-17, -17, 9), (22, -14, 11), (-7, -20, 8), (8, -20, 9), (28, -4, 9))
    ):
        _pine(p, (x, 0.8, z), tall, plain=i in (0, 2))
