"""What the game itself puts on every hole: the cup, its flag, the mat on the tee. The stands are in core_stands.py."""

import math

import numpy as np
import shapely

from golfkit.props import prop
from golfkit.shading import BRASS, CREAM, RED
from golfkit.shapes import block, chevron, rod, rounded, star


@prop("cup")
def cup(p):
    """The opening has a radius of 1.15 and the ring lies flush with the floor. The part version lies on top of it."""
    p.handmade = 0
    p.lathe(
        [(1.15, -1.7), (1.15, 0.035), (1.42, 0.035), (1.42, -0.12), (1.27, -0.12), (1.27, -1.7), (1.15, -1.7)],
        bevel=0.035, segments=40, gradient=("4B4456", "FFFFFF"),
        parts=[rod(1.42, 0.4, (0, -0.17, 0), color="FBF8F1"), rod(1.15, 0.4, (0, -0.155, 0), color="1D1A26")],
    )  # fmt: skip
    p.cylinder(1.25, 0.2, at=(0, -1.7, 0), color="3B3547", parts=False)


@prop("flag")
def flag(p):
    """Stands in the cup and is pulled out by the game, so nothing may be wider than the opening below y = 0."""
    p.handmade = 0
    with p.group(piece="pole"):
        p.frustum(0.5, 0.34, 0.24, foot=(0, -1.6, 0), color=CREAM, parts=False)
        p.cylinder(0.14, 8.45, foot=(0, -1.5, 0), color="FFFDF6")
        p.ball(0.32, at=(0, 7.1, 0), color=BRASS, material="Metal")
        for y in (4.72, 6.86):
            p.cylinder(0.21, 0.16, at=(0, y, 0), color=BRASS, material="Metal")

    left, right, low, high = 0.05, 2.75, 4.85, 6.72
    middle = (left + right) / 2

    def wind(q):
        out = np.clip((q[:, 0] - left) / (right - left), 0, 1)
        sway = 0.2 * np.sin(out * 5.2 + 0.3) * np.sqrt(out)
        return q + np.column_stack([np.zeros(len(q)), -0.16 * out**2, sway])

    cloth = [(left, low), (right, low - 0.05), (right - 0.62, (low + high) / 2), (right, high + 0.05), (left, high)]
    strips = [
        block(((right - left) / 3 * 1.02, high - low, 0.14), (left + (right - left) * (i + 0.5) / 3, (low + high) / 2, z), (0, turn, 0))
        for i, z, turn in ((0, 0.09, -14), (1, 0.1, 12), (2, -0.08, 8))
    ]  # fmt: skip
    p.sheet(cloth, 0.13, warp=wind, cell=0.3, tint=True, color="FF5A5F", piece="cloth", parts=strips)
    star_shape = [(x + middle - 0.1, y + (low + high) / 2) for x, y in star(0.56).exterior.coords]
    # Its centre has to stay as far from the pole as the middle of the cloth, or it would flutter differently.
    p.sheet(star_shape, 0.24, warp=wind, cell=0.3, color="FFFDF6", piece="cloth_star", parts=[rod(0.42, 0.56, (middle, (low + high) / 2, 0.02), (90, 0, 0))])  # fmt: skip


MAT, RAYS = 0.38, 0.46  # the field of the tee mat: shares of the accent of the world


@prop("tee_marker")
def tee_marker(p):
    """A felt mat of 5 x 5, thinner than 0.06, with a nest of thread for the ball in the middle and three arrows towards the front.

    Its field is a dark shade of the world's accent, because the first ball of everybody is cream white: a bright mat hides it.
    """
    p.handmade = 0
    size, band = 5.0, 0.62
    inner = rounded(size - band * 2, size - band * 2, 0.4)
    edge = rounded(size, size, 0.75).difference(inner.buffer(0.02))
    side = (size - band) / 2
    felt = dict(axis="y", tint=True, color=RED, material="Fabric")
    p.prism(
        edge, 0.09, at=(0, -0.01, 0), bevel=0.03,
        parts=[
            *(block((size, band, 0.09), (0, y, 0)) for y in (-side, side)),
            *(block((band, size - band * 2, 0.09), (x, 0, 0)) for x in (-side, side)),
        ],
        **felt,
    )  # fmt: skip

    # The field: rays of two shades that run out from the ball. The part version has one shade.
    count = 16
    for i in range(count):
        turns = [2 * math.pi * (i + step / 4) / count for step in range(5)]
        ray = shapely.Polygon([(0, 0), *((4 * math.sin(turn), 4 * math.cos(turn)) for turn in turns)])
        whole = [block((size - band * 2, size - band * 2, 0.08))] if i == 1 else False
        p.prism(ray.intersection(inner), 0.08, at=(0, -0.012, 0), bevel=0, parts=whole, **{**felt, "tint": RAYS if i % 2 else MAT})

    corner = side - 0.12
    path = [(x * corner, 0.03, z * corner) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    p.stitches(path, closed=True, pitch=0.6, length=0.36, width=0.1, color="FFFDF6", gradient=("FFFDF6", "FFFDF6"))
    nest = [(0.94 * math.cos(math.radians(a)), 0.026, 0.94 * math.sin(math.radians(a))) for a in range(0, 360, 6)]
    p.stitches(nest, closed=True, pitch=0.42, length=0.27, width=0.09, color="FFFDF6", gradient=("FFFDF6", "FFFDF6"))
    for radius, high, share in ((0.98, 0.04, True), (0.87, 0.045, RAYS)):  # the nest of the part version
        p.cylinder(radius, 0.05, at=(0, high - 0.025, 0), mesh=False, tint=share, color=RED, material="Fabric")
    for i, z in enumerate((-1.2, -1.52, -1.8)):
        width = 1.3 - 0.24 * i
        p.prism(
            chevron(width, 0.2 + width * 0.25, 0.17), 0.05, at=(0, 0.024, z), bevel=0.015,
            parts=[block((width * 0.54, 0.16, 0.05), (x * width * 0.22, 0, 0), (0, 0, -x * 27)) for x in (-1, 1)],
            **felt,
        )  # fmt: skip
