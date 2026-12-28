"""A helper for the paper and cloth of the cove: flat triangles anywhere in space, as plain Roblox parts."""

from dataclasses import replace

import numpy as np
from golfkit.shapes import triangle


def facet(corners, depth, color=None, material=None):
    """Parts for a triangle given by three (x, y, z) corners, `depth` thick."""
    a, b, c = (np.asarray(corner, float) for corner in corners)
    right = (b - a) / np.linalg.norm(b - a)
    normal = np.cross(right, c - a)
    normal /= np.linalg.norm(normal)
    up = np.cross(normal, right)
    place = np.eye(4)
    place[:3, 0], place[:3, 1], place[:3, 2], place[:3, 3] = right, up, normal, a
    flat = [((p - a) @ right, (p - a) @ up) for p in (a, b, c)]
    return [replace(one, matrix=place @ one.matrix) for one in triangle(flat, depth, color, material)]
