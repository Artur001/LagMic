"""Meshes of simple solids, the raw material of every prop.

Each function returns a closed, welded Mesh around the origin with its front faces outside. Round things have smooth
normals; flat faces stay flat because a bevel's normals start and end exactly at the faces beside it. With `tile` (the
size of one texture tile in studs) a mesh also gets texture positions. PropBuilder in shapes.py is the friendly way to
use all this.
"""

import functools
import math

import mapbox_earcut
import numpy as np
import shapely
import triangle
from scipy.spatial import ConvexHull
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient

from . import frames
from .mesh import Mesh

# An odd number on purpose: neat coordinates never sit on the border between two rounding steps.
_WELD = 1.37e-5
# Largest gap in studs between a round form and the flat sides that stand in for it.
_ROUNDNESS = 0.004


def segments_for(radius):
    """How many sides a circle of this radius needs to look round from a normal playing distance."""
    if radius <= _ROUNDNESS * 2:
        return 8
    count = math.pi / math.acos(1 - _ROUNDNESS / radius)
    return int(min(max(4 * math.ceil(count / 4), 12), 64))


def bevel_steps(radius):
    """Flat strips in a quarter round of this radius. One is enough for small ones, the normals do the rest."""
    return 1 if radius < 0.09 else 2 if radius < 0.3 else 3 if radius < 0.7 else 4


# Shared tools -----------------------------------------------------------------------------------------------------


def _build(vertices, faces, normals, uvs=None):
    """Welds equal corners, drops empty triangles and turns every face to the side its normals point to."""
    vertices, normals = np.asarray(vertices, float), np.asarray(normals, float)
    normals = normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
    columns = [vertices, normals * 0.01] if uvs is None else [vertices, normals * 0.01, uvs]
    keys = np.round(np.concatenate(columns, axis=1) / _WELD).astype(np.int64)
    _, first, numbers = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    faces = numbers.reshape(-1)[np.asarray(faces, np.int64)]
    places = np.unique(keys[first, :3], axis=0, return_inverse=True)[1].reshape(-1)[faces]
    faces = faces[(places != np.roll(places, 1, axis=1)).all(axis=1)]
    vertices, normals = vertices[first], normals[first]
    uvs = None if uvs is None else np.asarray(uvs, float)[first]

    a, b, c = (vertices[faces[:, i]] for i in range(3))
    inward = np.einsum("ij,ij->i", np.cross(b - a, c - a), normals[faces].sum(axis=1)) < 0
    faces[inward] = faces[inward][:, ::-1]
    return Mesh("painted", vertices, faces, normals, uvs)


def _grid(rows, columns, offset=0):
    """Triangles for a grid of corners numbered row by row."""
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(columns - 1), indexing="ij")
    a = (i * columns + j).ravel() + offset
    b, c, d = a + 1, a + columns + 1, a + columns
    return np.concatenate([np.stack([a, b, c], axis=1), np.stack([a, c, d], axis=1)])


def with_box_uv(mesh, tile, grain="y"):
    """Texture positions by looking at the mesh along its three axes. The texture's V runs along the `grain` axis."""
    corners = mesh.vertices[mesh.faces]
    facing = np.abs(np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])).argmax(axis=1)
    along = "xyz".index(grain)
    # For each viewing axis: which coordinates become U and V.
    pairs = np.empty((3, 2), np.int64)
    for axis in range(3):
        rest = [i for i in range(3) if i != axis]
        v = along if along in rest else rest[-1]
        pairs[axis] = [rest[0] if rest[1] == v else rest[1], v]
    chosen = np.repeat(pairs[facing], 3, axis=0)
    flat = corners.reshape(-1, 3)
    uvs = np.take_along_axis(flat, chosen, axis=1) / tile
    normals = mesh.normals[mesh.faces].reshape(-1, 3)
    return _build(flat, np.arange(len(flat)).reshape(-1, 3), normals, uvs)


def deform(mesh, function):
    """A copy with every point moved by function(points) -> points. Normals follow the change of shape."""
    step = 1e-4
    points = mesh.vertices
    moved = function(points)
    jacobian = np.empty((len(points), 3, 3))
    for axis in range(3):
        offset = np.zeros(3)
        offset[axis] = step
        jacobian[:, :, axis] = (function(points + offset) - function(points - offset)) / (2 * step)
    normals = np.linalg.solve(np.swapaxes(jacobian, 1, 2), mesh.normals[:, :, None])[:, :, 0]
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
    return Mesh(mesh.look, moved, mesh.faces, normals, mesh.uvs, mesh.colors, mesh.name, mesh.file)


def taper(points, axis, low, high, scale):
    """Shrinks or widens towards the `high` end of an axis; scale is one number or one for each other axis."""
    share = (points[:, axis] - low) / (high - low)
    out = points.copy()
    others = [i for i in range(3) if i != axis]
    for i, factor in zip(others, np.broadcast_to(scale, 2)):
        out[:, i] = points[:, i] * (1 + (factor - 1) * share)
    return out


def bend(points, axis, towards, degrees, length):
    """Rolls a shape that runs along `axis` (centred on the origin) into an arc that curls towards another axis."""
    angle = math.radians(degrees)
    if abs(angle) < 1e-6:
        return points
    radius = length / angle
    turn = points[:, axis] / radius
    distance = radius - points[:, towards]
    out = points.copy()
    out[:, axis] = distance * np.sin(turn)
    out[:, towards] = radius - distance * np.cos(turn)
    return out


def twist(points, axis, degrees, length):
    """Turns one end of a shape against the other."""
    angle = np.radians(degrees) * points[:, axis] / length
    i, j = [(1, 2), (2, 0), (0, 1)][axis]
    out = points.copy()
    out[:, i] = points[:, i] * np.cos(angle) - points[:, j] * np.sin(angle)
    out[:, j] = points[:, i] * np.sin(angle) + points[:, j] * np.cos(angle)
    return out


class Noise:
    """A smooth random field: neighbouring points move together, so nothing tears."""

    def __init__(self, random, wavelength, waves=6):
        directions = random.normal(size=(waves, 3))
        directions /= np.linalg.norm(directions, axis=1, keepdims=True)
        self.rates = directions * (2 * math.pi / (wavelength * random.uniform(0.7, 1.6, size=(waves, 1))))
        self.phases = random.uniform(0, 2 * math.pi, size=(waves, 3))
        self.strength = math.sqrt(2 / waves)

    def __call__(self, points):
        """Three values around -1..1 for every point."""
        return np.sin((points @ self.rates.T)[:, :, None] + self.phases[None]).sum(axis=1) * self.strength


# Lines ------------------------------------------------------------------------------------------------------------


def spline(points, closed=False, max_turn=12):
    """A smooth curve through all points (centripetal Catmull-Rom), with a corner every `max_turn` degrees.

    Points may have more than three numbers; a fourth is handy for a thickness that changes along the way.
    """
    points = np.asarray(points, float)
    if len(points) < 3 and not closed:
        return points
    samples = 24
    if closed:
        points = np.concatenate([points[-1:], points, points[:2]])
    else:
        points = np.concatenate([[2 * points[0] - points[1]], points, [2 * points[-1] - points[-2]]])
    out = []
    for p0, p1, p2, p3 in zip(points, points[1:], points[2:], points[3:]):
        knots = np.cumsum([0] + [max(np.linalg.norm(b - a), 1e-9) ** 0.5 for a, b in ((p0, p1), (p1, p2), (p2, p3))])
        t = np.linspace(knots[1], knots[2], samples, endpoint=False)[:, None]
        t0, t1, t2, t3 = knots
        a1 = ((t1 - t) * p0 + (t - t0) * p1) / (t1 - t0)
        a2 = ((t2 - t) * p1 + (t - t1) * p2) / (t2 - t1)
        a3 = ((t3 - t) * p2 + (t - t2) * p3) / (t3 - t2)
        b1 = ((t2 - t) * a1 + (t - t0) * a2) / (t2 - t0)
        b2 = ((t3 - t) * a2 + (t - t1) * a3) / (t3 - t1)
        out.append(((t2 - t) * b1 + (t - t1) * b2) / (t2 - t1))
    if not closed:
        out.append(points[-2:-1])
    return _thin_out(np.concatenate(out), math.radians(max_turn), closed)


def _thin_out(points, max_turn, closed=False):
    """Drops points where a line is nearly straight, so that bends get the triangles."""
    if closed:
        points = np.concatenate([points, points[:1]])
    keep, turned = [0], 0.0
    for i in range(1, len(points) - 1):
        before, after = points[i] - points[i - 1], points[i + 1] - points[i]
        cosine = before @ after / max(np.linalg.norm(before) * np.linalg.norm(after), 1e-12)
        turned += math.acos(float(np.clip(cosine, -1, 1)))
        if turned >= max_turn * 0.999:
            keep.append(i)
            turned = 0.0
    if not closed:
        keep.append(len(points) - 1)
    return points[keep]


def round_corners(points, radius, steps=None, closed=False):
    """Replaces the corners of a line in 2D or 3D by arcs. Gentle corners (a curve drawn with points) stay as they are."""
    points = np.asarray(points, float)
    count = len(points)
    if radius <= 0 or count < 3:
        return points
    steps = steps or bevel_steps(radius)
    out = []
    for i, corner in enumerate(points):
        if not closed and i in (0, count - 1):
            out.append(corner[None])
            continue
        before, after = points[i - 1] - corner, points[(i + 1) % count] - corner
        reach_before, reach_after = np.linalg.norm(before), np.linalg.norm(after)
        before, after = before / reach_before, after / reach_after
        turn = math.pi - math.acos(float(np.clip(before @ after, -1, 1)))
        if turn < 0.45:
            out.append(corner[None])
            continue
        # An arc may use half of a side, or nearly all of it when no other corner needs the rest.
        share_before = 0.98 if not closed and i == 1 else 0.49
        share_after = 0.98 if not closed and i == count - 2 else 0.49
        cut = min(radius * math.tan(turn / 2), reach_before * share_before, reach_after * share_after)
        size = cut / math.tan(turn / 2)
        middle = before + after
        middle *= math.hypot(cut, size) / max(np.linalg.norm(middle), 1e-9)
        spokes = np.stack([before * cut - middle, after * cut - middle]) / max(size, 1e-9)
        angles = np.linspace(0, turn, max(1, math.ceil(turn / (math.pi / 2) * steps - 1e-6)) + 1)[:, None]
        sine = math.sin(turn)
        if sine > 1e-6:
            arc = (np.sin(turn - angles) * spokes[0] + np.sin(angles) * spokes[1]) / sine
        else:  # the line turns back on itself
            arc = np.cos(angles) * spokes[0] - np.sin(angles) * (middle / np.linalg.norm(middle))
        out.append(corner + middle + arc * size)
    return np.concatenate(out)


def _edge_normals(points, closed=False):
    """Normals to the right of a flat line, one for each point. Long sides win, so that they stay flat."""
    following = np.roll(points, -1, axis=0) - points
    if not closed:
        following[-1] = 0
    sides = np.stack([following[:, 1], -following[:, 0]], axis=1)
    normals = sides + np.roll(sides, 1, axis=0)
    return normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)


# Solids -----------------------------------------------------------------------------------------------------------


@functools.cache
def _box_plan(steps, cells):
    """A bevelled box without a size: station (-1..1 on the box inside the bevel) and normal of every corner."""
    stations, normals, faces = [], [], []
    lines = [np.linspace(-1, 1, count + 1) for count in cells]
    axes = np.eye(3)

    def add(station, normal, new_faces):
        offset = sum(len(s) for s in stations)
        stations.append(station)
        normals.append(normal)
        faces.append(np.asarray(new_faces) + offset)

    for axis in range(3):
        b, c = [i for i in range(3) if i != axis]
        for sign in (-1, 1):
            u, v = (grid.ravel() for grid in np.meshgrid(lines[b], lines[c], indexing="ij"))
            station = np.empty((len(u), 3))
            station[:, axis], station[:, b], station[:, c] = sign, u, v
            add(station, np.tile(axes[axis] * sign, (len(u), 1)), _grid(len(lines[b]), len(lines[c])))
        # The four bevels that run along this axis.
        angles = np.linspace(0, math.pi / 2, steps + 1)
        for sign_b in (-1, 1):
            for sign_c in (-1, 1):
                angle, along = (grid.ravel() for grid in np.meshgrid(angles, lines[axis], indexing="ij"))
                station = np.empty((len(angle), 3))
                station[:, axis], station[:, b], station[:, c] = along, sign_b, sign_c
                normal = np.zeros((len(angle), 3))
                normal[:, b], normal[:, c] = np.cos(angle) * sign_b, np.sin(angle) * sign_c
                add(station, normal, _grid(steps + 1, len(lines[axis])))

    # Corners: an eighth of a ball, divided so that its borders match the bevels.
    number, directions = {}, []
    for i in range(steps + 1):
        for j in range(steps + 1 - i):
            number[i, j] = len(directions)
            directions.append([math.sin(k / steps * math.pi / 2) for k in (i, j, steps - i - j)])
    directions = np.array(directions)
    directions /= np.linalg.norm(directions, axis=1, keepdims=True)
    patch = []
    for i, j in number:
        if i + j < steps:
            patch.append([number[i, j], number[i + 1, j], number[i, j + 1]])
        if i + j < steps - 1:
            patch.append([number[i + 1, j], number[i + 1, j + 1], number[i, j + 1]])
    for signs in np.stack(np.meshgrid([-1, 1], [-1, 1], [-1, 1]), axis=-1).reshape(-1, 3):
        add(np.tile(signs, (len(directions), 1)).astype(float), directions * signs, patch)
    return np.concatenate(stations), np.concatenate(normals), np.concatenate(faces)


def box(size, bevel=0.1, steps=None, cells=(1, 1, 1), tile=None, grain="y"):
    """A block with rounded edges. `cells` divides it along each axis, needed when it is going to be bent."""
    half = np.asarray(size, float) / 2
    bevel = min(bevel, half.min() * 0.96)
    if bevel <= 0:
        raise ValueError(f"a box needs a size and a bevel, got {size} and {bevel}")
    stations, normals, faces = _box_plan(steps or bevel_steps(bevel), tuple(int(c) for c in cells))
    mesh = _build(stations * (half - bevel) + normals * bevel, faces, normals)
    return with_box_uv(mesh, tile, grain) if tile else mesh


def lathe(profile, bevel=0.0, segments=None, steps=None, tile=None):
    """Turns a profile around the Y axis.

    The profile is a list of (radius, height) from bottom to top along the outside. If it does not start and end on the
    axis it is closed with flat ends; if its last point repeats the first it is a ring.
    """
    profile = np.asarray(profile, float)
    ring = len(profile) > 3 and np.allclose(profile[0], profile[-1])
    if ring:
        line = round_corners(profile[:-1], bevel, steps, closed=True)
        normals = _edge_normals(line, closed=True)
        line, normals = np.concatenate([line, line[:1]]), np.concatenate([normals, normals[:1]])
    else:
        if profile[0, 0] > 1e-9:
            profile = np.concatenate([[[0, profile[0, 1]]], profile])
        if profile[-1, 0] > 1e-9:
            profile = np.concatenate([profile, [[0, profile[-1, 1]]]])
        line = round_corners(profile, bevel, steps)
        normals = _edge_normals(line)
        # A dome or a flat end: on the axis the normal can only point up or down.
        normals[0], normals[-1] = (0, -1), (0, 1)

    widest = float(line[:, 0].max())
    segments = segments or segments_for(widest)
    angles = np.linspace(0, 2 * math.pi, segments + 1)
    # The seam must close exactly, so repeat the first column instead of trusting sin(2 pi).
    cos, sin = np.cos(angles), np.sin(angles)
    cos[-1], sin[-1] = cos[0], sin[0]
    rows, columns = len(line), segments + 1
    vertices, directions = np.empty((rows, columns, 3)), np.empty((rows, columns, 3))
    vertices[:, :, 0], vertices[:, :, 2] = line[:, :1] * cos, line[:, :1] * sin
    vertices[:, :, 1] = line[:, 1:]
    directions[:, :, 0], directions[:, :, 2] = normals[:, :1] * cos, normals[:, :1] * sin
    directions[:, :, 1] = normals[:, 1:]

    uvs = None
    if tile:
        around = max(1, round(2 * math.pi * widest / tile))
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]) / tile
        uvs = np.empty((rows, columns, 2))
        uvs[:, :, 0], uvs[:, :, 1] = np.linspace(0, around, columns), along[:, None]
        uvs = uvs.reshape(-1, 2)
    return _build(vertices.reshape(-1, 3), _grid(rows, columns), directions.reshape(-1, 3), uvs)


def ball(radii, detail=None, tile=None):
    """A ball or, with three radii, an egg. Made of even triangles instead of slices, which need fewer."""
    radii = np.broadcast_to(np.asarray(radii, float), 3)
    size = float(radii.max())
    detail = detail or (
        2 if size < 0.2 else 3 if size < 0.6 else 4 if size < 1.3 else 5 if size < 2.4 else 6 if size < 4.5 else 8
    )
    golden = (1 + math.sqrt(5)) / 2
    corners = np.array(
        [p for a in (-1, 1) for b in (-golden, golden) for p in ((0, a, b), (a, b, 0), (b, 0, a))], float
    )
    corners /= np.linalg.norm(corners[0])
    apart = np.linalg.norm(corners[:, None] - corners[None], axis=2)
    near = apart < 1.2
    triples = [
        (i, j, k)
        for i in range(12)
        for j in range(i + 1, 12)
        for k in range(j + 1, 12)
        if near[i, j] and near[j, k] and near[i, k]
    ]
    directions, faces = [], []
    for triple in triples:
        a, b, c = corners[list(triple)]
        number, offset = {}, sum(len(d) for d in directions)
        rows = []
        for i in range(detail + 1):
            for j in range(detail + 1 - i):
                number[i, j] = offset + len(rows)
                rows.append(a * (detail - i - j) + b * i + c * j)
        directions.append(np.array(rows) / detail)
        for i, j in number:
            if i + j < detail:
                faces.append([number[i, j], number[i + 1, j], number[i, j + 1]])
            if i + j < detail - 1:
                faces.append([number[i + 1, j], number[i + 1, j + 1], number[i, j + 1]])
    directions = np.concatenate(directions)
    directions /= np.linalg.norm(directions, axis=1, keepdims=True)
    mesh = _build(directions * radii, faces, directions / radii)
    return with_box_uv(mesh, tile) if tile else mesh


def capsule(radius, length, segments=None, tile=None):
    """A rod with round ends along the Y axis; `length` includes the ends."""
    straight = max(length / 2 - radius, 0)
    turns = np.linspace(-math.pi / 2, 0, max(2, bevel_steps(radius) + 1) + 1)
    lower = np.stack([radius * np.cos(turns), radius * np.sin(turns) - straight], axis=1)
    lower[0, 0] = 0
    upper = lower[::-1] * [1, -1]
    return lathe(
        np.concatenate([lower, upper if straight else upper[1:]]), 0, segments or segments_for(radius), tile=tile
    )


def torus(radius, thickness, segments=None, tile=None):
    """A ring that lies flat; `thickness` is the radius of the ring's own round body."""
    sides = max(8, segments_for(thickness) // 2)
    turns = np.linspace(0, 2 * math.pi, sides + 1)
    profile = np.stack([radius + thickness * np.cos(turns), thickness * np.sin(turns)], axis=1)
    profile[-1] = profile[0]
    return lathe(profile, 0, segments or segments_for(radius + thickness), tile=tile)


def tube(path, radius, closed=False, segments=None, flat_ends=False, tile=None):
    """A round rod along a path of 3D points. `radius` is one number, or one for every point of the path."""
    path = np.asarray(path, float)
    radii = np.broadcast_to(np.asarray(radius, float), len(path)).copy()
    widest = float(radii.max())

    count = len(path)
    if closed:
        tangents = np.roll(path, -1, axis=0) - np.roll(path, 1, axis=0)
    else:
        steps = np.diff(path, axis=0)
        steps /= np.linalg.norm(steps, axis=1, keepdims=True)
        tangents = np.concatenate([steps[:1], steps[:-1] + steps[1:], steps[-1:]])
    tangents /= np.linalg.norm(tangents, axis=1, keepdims=True)

    # Carry one sideways direction along the path without twisting it.
    side = np.cross(tangents[0], [0, 1, 0] if abs(tangents[0][1]) < 0.9 else [1, 0, 0])
    sides = [side / np.linalg.norm(side)]
    for tangent in tangents[1:]:
        side = sides[-1] - tangent * (sides[-1] @ tangent)
        sides.append(side / np.linalg.norm(side))
    sides = np.array(sides)
    segments = segments or max(8, segments_for(widest))
    drift = 0.0
    if closed:
        last = sides[-1] - tangents[0] * (sides[-1] @ tangents[0])
        drift = math.atan2(np.cross(last, sides[0]) @ tangents[0], last @ sides[0])

    travelled = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    slope = np.gradient(radii, travelled) if count > 1 and np.ptp(radii) > 1e-9 else np.zeros(count)
    rings = []  # (centre, tangent, side, radius, tilt of the normal along the path)
    for i in range(count):
        turn = drift * i / count
        turned = sides[i] * math.cos(turn) + np.cross(tangents[i], sides[i]) * math.sin(turn)
        rings.append((path[i], tangents[i], turned, radii[i], -slope[i]))
    if closed:
        rings.append(rings[0])
    elif flat_ends:
        for end, way in ((0, -1), (-1, 1)):
            centre, tangent, sideways, size, _ = rings[end]
            cut = min(size * 0.3, 0.08)
            trimmed = (centre - tangent * way * cut, tangent, sideways, size, 0)
            cap = [
                trimmed,
                (centre, tangent, sideways, size - cut, way * 1e6),
                (centre, tangent, sideways, 0, way * 1e6),
            ]
            rings = (cap[::-1] + rings[1:]) if way < 0 else (rings[:-1] + cap)
    else:
        for end, way in ((0, -1), (-1, 1)):
            centre, tangent, sideways, size, _ = rings[end]
            quarter = np.linspace(0, math.pi / 2, max(2, bevel_steps(size) + 1) + 1)
            cap = [
                (
                    centre + tangent * way * size * math.sin(a),
                    tangent,
                    sideways,
                    size * math.cos(a),
                    way * math.tan(min(a, 1.57)),
                )
                for a in quarter
            ]
            cap[-1] = (cap[-1][0], tangent, sideways, 0.0, way * 1e6)
            rings = (cap[::-1] + rings[1:]) if way < 0 else (rings[:-1] + cap)

    angles = np.linspace(0, 2 * math.pi, segments + 1)
    cos, sin = np.cos(angles), np.sin(angles)
    cos[-1], sin[-1] = cos[0], sin[0]
    vertices, normals = [], []
    for centre, tangent, sideways, size, tilt in rings:
        spokes = cos[:, None] * sideways + sin[:, None] * np.cross(tangent, sideways)
        vertices.append(centre + spokes * size)
        normals.append((spokes + tangent * tilt) / math.hypot(1, tilt))
    uvs = None
    if tile:
        centres = np.array([ring[0] for ring in rings])
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(centres, axis=0), axis=1))]) / tile
        around = np.linspace(0, max(1, round(2 * math.pi * widest / tile)), segments + 1)
        uvs = np.stack([np.tile(around, len(rings)), np.repeat(along, segments + 1)], axis=1)
    return _build(np.concatenate(vertices), _grid(len(rings), segments + 1), np.concatenate(normals), uvs)


def as_polygon(outline):
    """A shapely polygon from a polygon or a list of (x, y) corners, repaired if necessary."""
    polygon = outline if isinstance(outline, shapely.Geometry) else Polygon(outline)
    if not polygon.is_valid:
        polygon = polygon.buffer(0)
    if polygon.is_empty or polygon.geom_type != "Polygon":
        raise ValueError(f"an outline must be one piece, got {polygon.geom_type}")
    return orient(polygon)


def prism(outline, depth, bevel=0.1, steps=None, cell=None, tile=None, grain="y"):
    """An outline in the X/Y plane, `depth` thick along Z, with rounded edges.

    The outline is a list of corners or a shapely polygon and may have holes. Outer corners become as round as the
    bevel. With `cell` the flat sides are divided into pieces of about that size, needed when it is going to be bent.
    """
    polygon = as_polygon(outline)
    bevel = min(bevel, depth * 0.48)
    # Inner corners get a small fillet: easier on the eye, and the bevel can follow them.
    fillet = max(bevel * 0.4, 0.02)
    polygon = polygon.buffer(fillet, join_style="mitre", mitre_limit=12).buffer(-fillet, quad_segs=2)
    core = polygon.buffer(-bevel, quad_segs=2)
    while core.is_empty or core.geom_type != "Polygon" or len(core.interiors) != len(polygon.interiors):
        bevel *= 0.75
        if bevel < 0.004:
            raise ValueError("this outline is too thin or too tangled for a prism")
        core = polygon.buffer(-bevel, quad_segs=2)
    core = orient(shapely.simplify(core, _ROUNDNESS))
    if cell:
        core = shapely.segmentize(core, cell)
    steps = steps or bevel_steps(bevel)

    # From the flat front over the bevel, down the side, over the other bevel to the flat back.
    quarter = np.linspace(0, math.pi / 2, steps + 1)
    layers = [(math.sin(a), depth / 2 - bevel + bevel * math.cos(a), math.cos(a)) for a in quarter]
    layers += [(out, -z, -tilt) for out, z, tilt in reversed(layers)]
    vertices, normals, faces, caps = [], [], [], []
    total = 0
    for loop in [core.exterior, *core.interiors]:
        points, outward = _loop_normals(np.asarray(loop.coords)[:-1])
        columns = len(points)
        for out, z, tilt in layers:
            vertices.append(np.column_stack([points + outward * bevel * out, np.full(columns, z)]))
            normals.append(np.column_stack([outward * out, np.full(columns, tilt)]))
        faces.append(_grid(len(layers), columns, total))
        total += len(layers) * columns
    points, triangles = _fill(core, cell)
    for z, way in ((depth / 2, 1), (-depth / 2, -1)):
        caps.append(triangles + total)
        vertices.append(np.column_stack([points, np.full(len(points), z)]))
        normals.append(np.tile([0.0, 0.0, way], (len(points), 1)))
        total += len(points)
    mesh = _build(np.concatenate(vertices), np.concatenate(faces + caps), np.concatenate(normals))
    return with_box_uv(mesh, tile, grain) if tile else mesh


def _loop_normals(points):
    """Outward normals along a closed outline. A sharp corner gets a small fan of them, first point repeated last."""
    following = np.roll(points, -1, axis=0) - points
    lengths = np.linalg.norm(following, axis=1, keepdims=True)
    after = np.column_stack([following[:, 1], -following[:, 0]]) / lengths
    before, reach = np.roll(after, 1, axis=0), np.roll(lengths, 1, axis=0)
    out_points, out_normals = [], []
    for point, a, b, wa, wb in zip(points, before, after, reach[:, 0], lengths[:, 0]):
        turn = math.atan2(a[0] * b[1] - a[1] * b[0], a @ b)
        if turn > 0.45:
            for angle in np.linspace(0, turn, max(1, math.ceil(turn / math.radians(32))) + 1):
                out_points.append(point)
                out_normals.append(
                    [a[0] * math.cos(angle) - a[1] * math.sin(angle), a[0] * math.sin(angle) + a[1] * math.cos(angle)]
                )
        elif turn < -0.45:
            out_points += [point, point]
            out_normals += [a, b]
        else:
            blend = a * wa + b * wb
            out_points.append(point)
            out_normals.append(blend / np.linalg.norm(blend))
    out_points.append(out_points[0])
    out_normals.append(out_normals[0])
    return np.array(out_points), np.array(out_normals)


def _fill(polygon, cell=None):
    """Triangles inside a polygon with holes, using exactly the corners of its outline (plus inner ones with `cell`)."""
    loops = [np.asarray(loop.coords)[:-1] for loop in [polygon.exterior, *polygon.interiors]]
    points = np.concatenate(loops)
    ends = np.cumsum([len(loop) for loop in loops])
    if cell is None:
        corners = mapbox_earcut.triangulate_float64(points, ends.astype(np.uint32))
        return points, np.asarray(corners, np.int64).reshape(-1, 3)
    segments, start = [], 0
    for end in ends:
        numbers = np.arange(start, end)
        segments.append(np.column_stack([numbers, np.roll(numbers, -1)]))
        start = end
    plan = {"vertices": points, "segments": np.concatenate(segments)}
    if polygon.interiors:
        plan["holes"] = [Polygon(hole).representative_point().coords[0] for hole in polygon.interiors]
    result = triangle.triangulate(plan, f"pq28a{cell * cell * 0.7:.6f}YY")
    return result["vertices"], np.asarray(result["triangles"], np.int64)


# Soft bodies ------------------------------------------------------------------------------------------------------


def facets(points, faces=None, tile=None, grain="y"):
    """Flat faces with sharp creases: folded paper, crystals, cut stones.

    Without `faces` it is the tightest skin around the points. Faces run counter-clockwise seen from outside.
    """
    points = np.asarray(points, float)
    if faces is None:
        hull = ConvexHull(points)
        faces, outside = hull.simplices, hull.equations[:, :3]
    else:
        faces = np.asarray(faces, np.int64)
        outside = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    mesh = _build(points[faces].reshape(-1, 3), np.arange(faces.size).reshape(-1, 3), np.repeat(outside, 3, axis=0))
    return with_box_uv(mesh, tile, grain) if tile else mesh


class Lump:
    """One ingredient of a blob: a ball, an egg (three radii) or, with `to`, a limb that may get thinner."""

    def __init__(self, at, radius, rot=(0, 0, 0), to=None, to_radius=None, color=None):
        self.at = np.asarray(at, float)
        self.radii = np.broadcast_to(np.asarray(radius, float), 3).copy()
        self.rot = rot
        self.to = None if to is None else np.asarray(to, float)
        self.to_radius = float(self.radii[0] if to_radius is None else to_radius)
        self.color = color
        self._turn = frames.rotation(*rot)

    def distance(self, points):
        """Roughly how far each point is outside (negative inside)."""
        local = points - self.at
        if self.to is not None:
            axis = self.to - self.at
            share = np.clip(local @ axis / (axis @ axis), 0, 1)
            size = self.radii[0] + (self.to_radius - self.radii[0]) * share
            return np.linalg.norm(local - share[:, None] * axis, axis=1) - size
        local = local @ self._turn
        near = np.linalg.norm(local / self.radii, axis=1)
        far = np.linalg.norm(local / self.radii**2, axis=1)
        return np.where(near > 1e-6, near * (near - 1) / np.maximum(far, 1e-9), -self.radii.min())

    def bounds(self):
        if self.to is not None:
            size = max(self.radii[0], self.to_radius)
            return np.minimum(self.at, self.to) - size, np.maximum(self.at, self.to) + size
        reach = np.abs(self._turn) @ self.radii
        return self.at - reach, self.at + reach


def _soft_min(a, b, softness):
    overlap = np.maximum(softness - np.abs(a - b), 0) / softness
    return np.minimum(a, b) - overlap * overlap * softness * 0.25


def blob(lumps, melt=0.4, triangles=900, floor=None, bumps=None, tile=None):
    """Melts balls, eggs and limbs into one smooth body: foliage, clouds, snow, clay animals.

    `melt` is how far apart (in studs) two lumps start to flow into each other, `floor` cuts the body off flat at that
    height, `bumps` is a function points -> studs that pushes the skin outwards. Aims for about `triangles`.
    """

    def field(points):
        value = lumps[0].distance(points)
        for lump in lumps[1:]:
            value = _soft_min(value, lump.distance(points), melt)
        if bumps is not None:
            value = value - bumps(points)
        if floor is not None:
            value = -_soft_min(-value, points[:, 1] - floor, min(melt, 0.25))
        return value

    def gradient(points):
        step = 1e-3
        out = np.empty_like(points)
        for axis in range(3):
            offset = np.zeros(3)
            offset[axis] = step
            out[:, axis] = (field(points + offset) - field(points - offset)) / (2 * step)
        return out

    low = np.min([lump.bounds()[0] for lump in lumps], axis=0) - melt * 0.3
    high = np.max([lump.bounds()[1] for lump in lumps], axis=0) + melt * 0.3
    # Measure the skin on a coarse grid first, then choose the cell size that gives the wanted number of triangles.
    cell = float((high - low).max() / 14)
    for _ in range(2):
        vertices, quads = _surface_net(field, low, high, cell)
        cell *= math.sqrt(2 * len(quads) / triangles)
    vertices, quads = _surface_net(field, low, high, cell)

    neighbours = np.concatenate([quads[:, [i, (i + 1) % 4]] for i in range(4)])
    neighbours = np.concatenate([neighbours, neighbours[:, ::-1]])
    count = np.bincount(neighbours[:, 0], minlength=len(vertices))[:, None]
    for _ in range(4):
        middle = np.zeros_like(vertices)
        np.add.at(middle, neighbours[:, 0], vertices[neighbours[:, 1]])
        vertices = vertices + (middle / count - vertices) * 0.6
        for _ in range(2):
            slope = gradient(vertices)
            step = field(vertices)[:, None] * slope / np.maximum((slope**2).sum(axis=1, keepdims=True), 0.05)
            vertices = vertices - np.clip(step, -cell, cell)
    a, b, c, d = (vertices[quads[:, i]] for i in range(4))
    short = np.linalg.norm(a - c, axis=1) <= np.linalg.norm(b - d, axis=1)
    faces = np.concatenate(
        [
            quads[short][:, [0, 1, 2]],
            quads[short][:, [0, 2, 3]],
            quads[~short][:, [0, 1, 3]],
            quads[~short][:, [1, 2, 3]],
        ]
    )
    mesh = _build(vertices, faces, gradient(vertices))
    return with_box_uv(mesh, tile) if tile else mesh


def _surface_net(field, low, high, cell):
    """Corners and four-sided faces of the surface where field(points) changes its sign."""
    origin = low - cell * 1.5
    counts = np.ceil((high - low) / cell).astype(int) + 4
    lines = [origin[i] + np.arange(counts[i]) * cell for i in range(3)]
    grid = np.stack(np.meshgrid(*lines, indexing="ij"), axis=-1)
    values = field(grid.reshape(-1, 3)).reshape(counts)
    values = np.where(np.abs(values) < 1e-9, 1e-9, values)

    total, crossings = np.zeros((*(counts - 1), 3)), np.zeros(counts - 1)
    quads = []
    number = None
    edges = []
    for axis in range(3):
        first, second = np.take(values, range(counts[axis] - 1), axis), np.take(values, range(1, counts[axis]), axis)
        crossed = (first < 0) != (second < 0)
        share = np.where(crossed, first / np.where(crossed, first - second, 1), 0)
        where = np.take(grid, range(counts[axis] - 1), axis).copy()
        where[..., axis] += share * cell
        where *= crossed[..., None]
        others = [i for i in range(3) if i != axis]
        for shift_b in (0, 1):
            for shift_c in (0, 1):
                window = [slice(None)] * 3
                window[others[0]] = slice(shift_b, counts[others[0]] - 1 + shift_b)
                window[others[1]] = slice(shift_c, counts[others[1]] - 1 + shift_c)
                total += where[tuple(window)]
                crossings += crossed[tuple(window)]
        edges.append((axis, others, np.argwhere(crossed)))
    active = crossings > 0
    number = np.cumsum(active.ravel()).reshape(active.shape) - 1
    vertices = total[active] / crossings[active][:, None]
    for _, others, places in edges:
        corners = []
        for shift_b, shift_c in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            cells = places.copy()
            cells[:, others[0]] += shift_b
            cells[:, others[1]] += shift_c
            corners.append(number[tuple(cells.T)])
        quads.append(np.stack(corners, axis=1))
    return vertices, np.concatenate(quads)
