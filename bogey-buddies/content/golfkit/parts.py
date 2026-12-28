"""Roblox parts: the version of everything that works without any uploaded mesh."""

import difflib
import json
from dataclasses import dataclass
from functools import cache
from pathlib import Path

import numpy as np

from . import frames

BLOCK, WEDGE, CYLINDER, BALL, CORNER = "B", "W", "C", "S", "K"


@cache
def materials():
    """The names of Enum.Material, from the engine's own list."""
    api = json.loads((Path(__file__).parents[2] / "sim/data/api.json").read_text())
    return frozenset(name for name in api["enums"]["Material"] if isinstance(name, str))


@dataclass
class Paint:
    color: str  # "RRGGBB"
    material: str = "SmoothPlastic"  # Enum.Material name
    transparency: float = 0.0
    reflectance: float = 0.0

    def __post_init__(self):
        if self.material not in materials():
            close = difflib.get_close_matches(self.material, materials(), 3) or sorted(materials())
            raise ValueError(f'Roblox has no material "{self.material}"; there is {", ".join(close)}')


@dataclass
class Part:
    """shape is one of the letters above. A cylinder's axis is its X, a wedge slopes down towards its front (-Z)."""

    shape: str
    frame: tuple  # centre and rotation
    size: tuple  # x, y, z in studs
    paint: Paint


class PaintTable:
    """Collects the paints of one file; parts refer to them by number."""

    def __init__(self):
        self.rows = []

    def number(self, paint):
        row = [paint.color.lstrip("#").upper(), paint.material]
        if paint.transparency or paint.reflectance:
            row.append(round(paint.transparency, 3))
        if paint.reflectance:
            row.append(round(paint.reflectance, 3))
        if row not in self.rows:
            self.rows.append(row)
        return self.rows.index(row) + 1


def part_row(part, paints):
    return [part.shape, *frames.rounded(part.frame), *frames.rounded(part.size), paints.number(part.paint)]


def moved(part, matrix):
    """A copy of the part moved by a rigid matrix."""
    return Part(part.shape, frames.to_frame(np.asarray(matrix) @ frames.to_matrix(part.frame)), part.size, part.paint)
