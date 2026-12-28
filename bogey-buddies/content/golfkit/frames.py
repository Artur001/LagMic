"""Positions and rotations.

A frame is (x, y, z, rx, ry, rz) in studs and degrees, exactly like
CFrame.new(x, y, z) * CFrame.fromOrientation(rx, ry, rz) in Roblox. Matrices are 4x4 numpy arrays that act on column
vectors; their first three columns are the right, up and back directions.
"""

import math

import numpy as np

IDENTITY = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)


def rotation(rx=0.0, ry=0.0, rz=0.0):
    """3x3 matrix for angles in degrees, applied in Roblox's order (Y, then X, then Z)."""
    ax, ay, az = math.radians(rx), math.radians(ry), math.radians(rz)
    cx, sx, cy, sy, cz, sz = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    return np.array(
        [
            [cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx],
            [cx * sz, cx * cz, -sx],
            [-sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx],
        ]
    )


def angles(matrix):
    """The three angles in degrees that rotation() turns back into this 3x3 matrix."""
    flat = math.hypot(matrix[1, 0], matrix[1, 1])
    rx = math.atan2(-matrix[1, 2], flat)
    if flat > 1e-6:
        ry = math.atan2(matrix[0, 2], matrix[2, 2])
        rz = math.atan2(matrix[1, 0], matrix[1, 1])
    else:  # looking straight up or down: only the sum of the other two angles matters
        ry = math.atan2(-matrix[2, 0], matrix[0, 0])
        rz = 0.0
    return math.degrees(rx), math.degrees(ry), math.degrees(rz)


def to_matrix(frame):
    m = np.eye(4)
    m[:3, 3] = frame[:3]
    if len(frame) > 3:
        m[:3, :3] = rotation(*frame[3:6])
    return m


def to_frame(matrix):
    return (*(float(v) for v in matrix[:3, 3]), *angles(matrix[:3, :3]))


def look_along(position, forward, up=(0.0, 1.0, 0.0)):
    """Frame at `position` whose front (-Z) points along `forward`."""
    back = -np.asarray(forward, float)
    back /= np.linalg.norm(back)
    right = np.cross(np.asarray(up, float), back)
    length = np.linalg.norm(right)
    right = right / length if length > 1e-9 else np.array([1.0, 0.0, 0.0])
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = right, np.cross(back, right), back, position
    return to_frame(m)


def apply(matrix, points):
    """Transforms an (n, 3) array of points."""
    return np.asarray(points, float) @ matrix[:3, :3].T + matrix[:3, 3]


def rounded(values):
    """Numbers as they are written to files: three decimals, no -0.0, whole numbers without a dot."""
    out = []
    for value in values:
        value = round(float(value), 3)
        out.append(int(value) if value == int(value) else value)
    return out
