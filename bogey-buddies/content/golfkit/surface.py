"""Turns outlines and height functions into triangles, and flat pieces into plain parts.

The same routine makes the collision mesh, the visible floor and the coarser floor of the part version, so they always
describe the same surface.
"""

import math

import mapbox_earcut
import numpy as np
import shapely
import triangle
from scipy.spatial import cKDTree
from shapely.geometry import Polygon

from . import frames
from .parts import BLOCK, WEDGE, Part

# Points closer together than this are one point.
WELD = 0.004
# Where a triangle is compared with the height function: weights of its corners.
_PROBES = (
    np.array(
        [[4, 4, 4], [6, 6, 0], [0, 6, 6], [6, 0, 6], [8, 2, 2], [2, 8, 2], [2, 2, 8], [9, 3, 0], [3, 9, 0]]
        + [[0, 9, 3], [0, 3, 9], [9, 0, 3], [3, 0, 9]]
    )
    / 12.0
)


def rounded(points):
    """Coordinates exactly as they are written to the hole file."""
    return np.round(np.asarray(points, float), 3) + 0.0


class Sheet:
    """Triangles on a height function. Corners run counter-clockwise seen from above."""

    def __init__(self, points, heights, triangles):
        self.points, self.heights, self.triangles = points, heights, triangles

    @property
    def vertices(self):
        return np.column_stack([self.points[:, 0], self.heights, self.points[:, 1]])

    @property
    def centres(self):
        return self.points[self.triangles].mean(axis=1)


def _weld(points):
    """Number of the first point within WELD of each point."""
    parent = np.arange(len(points))
    for a, b in sorted(cKDTree(points).query_pairs(WELD)):
        while parent[a] != a:
            a = parent[a]
        while parent[b] != b:
            b = parent[b]
        if a != b:
            parent[max(a, b)] = min(a, b)
    for i in range(len(parent)):
        parent[i] = parent[parent[i]]
    return parent


def triangulate(loops, lines, seeds, height, level=0.02, bend=6.0, finest=0.5):
    """Fills the area inside `loops` (outer edge first, then holes) with triangles.

    `lines` are drawn as edges of triangles, `seeds` are extra corners. Where the height curves, long edges are cut in
    half until the floor differs by less than `level` studs from `height(points)` and neighbours meet at less than
    `bend` degrees. No edge longer than `finest` stays rough, and new corners keep away from old ones and from lines, so
    that there are no needle-like triangles.
    """
    loops = [rounded(loop) for loop in loops]
    points, segments, edge = _graph(loops, [rounded(line) for line in lines])
    area = Polygon(loops[0], loops[1:])
    seeds = _spread(rounded(np.asarray(seeds, float).reshape(-1, 2)), area, points, segments)
    points = np.vstack([points, seeds])
    holes = [Polygon(loop).representative_point().coords[0] for loop in loops[1:]]
    rounds = 14
    for last in [False] * rounds + [True]:
        mesh = {"vertices": points, "segments": segments, "segment_markers": np.where(edge, 2, 3)[:, None]}
        if holes:
            mesh["holes"] = holes
        mesh = triangle.triangulate(mesh, "p")
        points, segments, faces = mesh["vertices"], mesh["segments"], mesh["triangles"]
        edge = mesh["segment_markers"][:, 0] == 2
        y = np.round(height(points), 3) + 0.0
        if last:
            break
        extra, split = _refinement(points, y, faces, segments, edge, height, level, bend, finest)
        if not len(extra) and not len(split):
            break
        middles = rounded((points[segments[split, 0]] + points[segments[split, 1]]) / 2)
        numbers = len(points) + np.arange(len(split))
        halves = np.concatenate(
            [np.column_stack([segments[split, 0], numbers]), np.column_stack([numbers, segments[split, 1]])]
        )
        segments = np.concatenate([np.delete(segments, split, axis=0), halves])
        edge = np.concatenate([np.delete(edge, split), np.zeros(len(halves), bool)])
        points = np.concatenate([points, middles, extra])
    faces = faces[_areas(points, faces) > 1e-6]
    return Sheet(points, y, faces[:, ::-1])


def _graph(loops, lines):
    """Points and segments of all lines, near points joined. The last result tells which segments are the edge."""
    chunks = [*loops, *lines]
    points = np.concatenate(chunks)
    parent = _weld(points)
    used, numbers = np.unique(parent, return_inverse=True)
    segments, offset = {}, 0
    for i, chunk in enumerate(chunks):
        own = numbers[offset : offset + len(chunk)]
        offset += len(chunk)
        for a, b in zip(own, np.roll(own, -1) if i < len(loops) else own[1:]):
            if a != b:
                segments.setdefault((min(a, b), max(a, b)), i < len(loops))
    keys = sorted(segments)
    return points[used], np.array(keys), np.array([segments[k] for k in keys])


def _areas(points, faces):
    a, b, c = (points[faces[:, i]] for i in range(3))
    return ((b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])) / 2


def _spread(seeds, area, points, segments, gap=0.3):
    """Drops seeds that are outside, too close to a line or too close to each other."""
    if not len(seeds):
        return seeds
    lines = shapely.multilinestrings(shapely.linestrings(points[segments]))
    shapely.prepare(lines)
    spots = shapely.points(seeds)
    seeds = seeds[shapely.contains_xy(area, seeds) & (shapely.distance(spots, lines) > gap)]
    if len(seeds) < 2:
        return seeds
    keep = np.ones(len(seeds), bool)
    for a, b in sorted(cKDTree(seeds).query_pairs(gap)):
        if keep[a]:
            keep[b] = False
    return seeds[keep]


def _refinement(points, y, faces, segments, edge, height, level, bend, finest):
    """New corners inside the area, and the numbers of lines that should be cut in half."""
    corners, heights = points[faces], y[faces]
    ideal = height(np.einsum("pk,mkd->mpd", _PROBES, corners).reshape(-1, 2)).reshape(len(faces), -1)
    severity = np.abs(ideal - heights @ _PROBES.T).max(axis=1) / level
    severity[severity <= 1] = 0
    pairs, angles = _creases(points, y, faces)
    for face in pairs.T:
        np.maximum.at(severity, face, np.where(angles > bend * 1.25, angles / bend, 0))

    sides = np.linalg.norm(corners[:, [1, 2, 0]] - corners, axis=2)
    longest = sides.argmax(axis=1)
    length = sides.max(axis=1)
    rough = np.flatnonzero((severity > 0) & (length > finest))
    if not len(rough):
        return np.empty((0, 2)), np.empty(0, int)
    number = {(min(a, b), max(a, b)): i for i, (a, b) in enumerate(segments)}
    lines = shapely.STRtree(shapely.linestrings(points[segments]))
    tree = cKDTree(points)

    extra, split, taken = [], [], []
    for face in rough[np.lexsort((faces[rough, 0], -severity[rough]))]:
        a, b = faces[face][longest[face]], faces[face][(longest[face] + 1) % 3]
        on_line = number.get((min(a, b), max(a, b)))
        size = length[face]
        if on_line is not None and edge[on_line]:
            spot = corners[face].mean(axis=0)
        else:
            spot = (points[a] + points[b]) / 2
        if any((spot[0] - p[0]) ** 2 + (spot[1] - p[1]) ** 2 < (0.45 * max(size, r)) ** 2 for p, r in taken):
            continue
        if on_line is not None and not edge[on_line]:
            split.append(on_line)
        elif tree.query(spot)[0] > 0.2 and not len(
            lines.query(shapely.Point(spot), predicate="dwithin", distance=min(0.15, size / 5))
        ):
            extra.append(spot)
        else:
            continue
        taken.append((spot, size))
    return rounded(np.array(extra).reshape(-1, 2)), np.array(split, int)


def face_normals(points, y, faces):
    v = np.column_stack([points[:, 0], y, points[:, 1]])
    a, b, c = (v[faces[:, i]] for i in range(3))
    n = np.cross(b - a, c - a)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    return np.where(n[:, 1:2] < 0, -n, n)


def neighbours(faces):
    """Pairs of triangles that share an edge, and that edge."""
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    owner = np.tile(np.arange(len(faces)), 3)
    edges = np.sort(edges, axis=1)
    order = np.lexsort((edges[:, 1], edges[:, 0]))
    edges, owner = edges[order], owner[order]
    same = (edges[1:] == edges[:-1]).all(axis=1)
    return np.stack([owner[:-1][same], owner[1:][same]], axis=1), edges[:-1][same]


def _creases(points, y, faces):
    """Neighbouring triangles and the angle in degrees between them."""
    pairs, _ = neighbours(faces)
    n = face_normals(points, y, faces)
    cos = np.einsum("ij,ij->i", n[pairs[:, 0]], n[pairs[:, 1]])
    return pairs, np.degrees(np.arccos(np.clip(cos, -1, 1)))


# Plain parts ----------------------------------------------------------------------------------------------------------

THINNEST = 0.05  # Roblox parts cannot be thinner
SEAL = 0.012  # parts of one plate overlap by this much, so that no light shines through


def _basis(right, up, back, centre):
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = right, up, back, centre
    return frames.to_frame(m)


def _unit(v):
    return v / max(np.linalg.norm(v), 1e-12)


UP = np.array([0.0, 1.0, 0.0])


def _right_triangle(corner, along, across, depth, paint, front=UP):
    """A wedge whose flat side is the triangle with its right angle at `corner`; the solid lies behind it, seen from
    the side `front` points to."""
    leg_a, leg_b = along - corner, across - corner
    a, b = np.linalg.norm(leg_a), np.linalg.norm(leg_b)
    if a < THINNEST or b < THINNEST:
        return []
    back, up = -leg_a / a, leg_b / b
    # The two short sides grow a little, the long one stays where it is.
    grown_a, grown_b = a * (1 + SEAL / b) + SEAL, b * (1 + SEAL / a) + SEAL
    corner = corner + (back - up) * SEAL
    a, b = grown_a, grown_b
    along, across = corner - back * a, corner + up * b
    right = np.cross(up, back)
    down = -right if right @ front > 0 else right
    centre = (along + across) / 2 + down * depth / 2
    return [Part(WEDGE, _basis(right, up, back, centre), (depth, b, a), paint)]


def triangle_parts(a, b, c, depth, paint, front=UP):
    """One or two wedges whose upper sides are exactly the triangle a, b, c."""
    corners = [np.asarray(p, float) for p in (a, b, c)]
    sides = [np.linalg.norm(corners[(i + 1) % 3] - corners[(i + 2) % 3]) for i in range(3)]
    top = int(np.argmax(sides))
    p, q, r = corners[top], corners[(top + 1) % 3], corners[(top + 2) % 3]
    along = _unit(r - q)
    foot = q + along * np.dot(p - q, along)
    if np.linalg.norm(p - foot) < THINNEST:
        return []
    return _right_triangle(foot, q, p, depth, paint, front) + _right_triangle(foot, r, p, depth, paint, front)


def trapezoid_parts(a0, a1, b0, b1, depth, paint):
    """A block and up to two wedges for the flat shape a0, a1, b1, b0 whose sides a0-a1 and b0-b1 are parallel."""
    a0, a1, b0, b1 = (np.asarray(p, float) for p in (a0, a1, b0, b1))
    u = _unit(a1 - a0 if np.linalg.norm(a1 - a0) > np.linalg.norm(b1 - b0) else b1 - b0)
    lift = b0 - a0
    v = lift - u * np.dot(lift, u)
    tall = np.linalg.norm(v)
    if tall < THINNEST:
        return []
    v /= tall
    normal = np.cross(u, v)
    normal = -normal if normal[1] < 0 else normal
    ends = [(np.dot(p - a0, u), np.dot(q - a0, u)) for p, q in ((a0, a1), (b0, b1))]
    low, high = max(e[0] for e in ends), min(e[1] for e in ends)
    if high - low < 0.01:
        corners = [a0, a1, b1, b0]
        whole = [p for i, p in enumerate(corners) if np.linalg.norm(p - corners[i - 1]) > 0.01]
        if len(whole) < 3:
            return []
        parts = triangle_parts(*whole[:3], depth, paint)
        return parts + (triangle_parts(whole[0], whole[2], whole[3], depth, paint) if len(whole) == 4 else [])

    def spot(along, side):
        return a0 + u * along + v * (tall * side)

    parts = []
    if high - low >= THINNEST:
        centre = spot((low + high) / 2, 0.5) - normal * depth / 2
        back = np.cross(u, normal)
        size = (high - low + 2 * SEAL, depth, tall + 2 * SEAL)
        parts.append(Part(BLOCK, _basis(u, normal, back, centre), size, paint))
    for edge, pick in ((low, 0), (high, 1)):
        for side in (0, 1):
            tip = ends[side][pick]
            if abs(tip - edge) > 0.03:
                parts += _right_triangle(spot(edge, side), spot(tip, side), spot(edge, 1 - side), depth, paint)
    return parts


def plate_parts(shape, heading, plane, depth, paint):
    """Blocks and wedges for a flat 2D polygon lying on `plane(points)`. `heading` (radians) is its main direction."""
    points = np.array(shape.exterior.coords)[:-1]
    c, s = math.cos(heading), math.sin(heading)
    turn = np.array([[c, -s], [s, c]])  # across, along (negative) <- x, z
    ways = [_ears(points, plane, depth, paint)]
    if len(points) > 3:
        ways += [_slabs(shape, points, axes, plane, depth, paint) for axes in (turn, turn[::-1])]
    return min((parts for parts in ways if parts), key=len, default=[])


def _ears(points, plane, depth, paint):
    """Two wedges for each triangle of the polygon."""
    solid = np.column_stack([points[:, 0], plane(points), points[:, 1]])
    corners = mapbox_earcut.triangulate_float64(points, np.array([len(points)])).reshape(-1, 3)
    return [part for ear in corners for part in triangle_parts(*solid[ear], depth, paint)]


def _slabs(shape, points, axes, plane, depth, paint):
    """Cuts a polygon into strips along the first axis; every strip is a trapezoid."""
    local = points @ axes.T
    # Corners at nearly the same level count as one level: (its lowest corner, its highest corner).
    levels = []
    for value in np.sort(local[:, 1]):
        if not levels or value - levels[-1][0] > 0.06:
            levels.append((value, value))
        else:
            levels[-1] = levels[-1][0], value
    if len(levels) < 2:
        return []
    turned = Polygon(local)
    left, right = local[:, 0].min() - 1, local[:, 0].max() + 1

    def ends(level, inside):
        """Where the polygon starts and ends just inside this level."""
        cut = turned.intersection(shapely.LineString([(left, inside), (right, inside)]))
        spans = [g for g in getattr(cut, "geoms", [cut]) if g.length > 1e-7]
        return [(g.bounds[0], g.bounds[2]) for g in sorted(spans, key=lambda g: g.bounds[0])]

    parts = []
    for (low, above), (below, high) in zip(levels, levels[1:]):
        a, b = above + (below - above) * 1e-3, below - (below - above) * 1e-3
        at_a, at_b = ends(low, a), ends(high, b)
        if len(at_a) != len(at_b):
            return None
        for (a0, a1), (b0, b1) in zip(at_a, at_b):
            # Prolong the sides to the ends of the strip.
            before, after = (a - low) / (b - a), (high - b) / (b - a)
            corners = [
                (a0 - (b0 - a0) * before, low),
                (a1 - (b1 - a1) * before, low),
                (b0 + (b0 - a0) * after, high),
                (b1 + (b1 - a1) * after, high),
            ]
            flat = np.array(corners) @ axes
            solid = np.column_stack([flat[:, 0], plane(flat), flat[:, 1]])
            parts += trapezoid_parts(*solid, depth, paint)
    return parts


def beam_part(a, b, out, up, across, tall, paint, before=0.0, after=0.0):
    """A block along the line a-b. `across` (from, to) is measured along `out`, `tall` (from, to) along `up`; `before`
    and `after` make it longer at its ends."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    along = _unit(b - a)
    out = _unit(out - along * np.dot(out, along))
    up_across = np.cross(along, out)
    up_across = -up_across if np.dot(up_across, up) < 0 else up_across
    length = np.linalg.norm(b - a) + before + after
    centre = (a + b) / 2 + along * (after - before) / 2
    centre = centre + out * (across[0] + across[1]) / 2 + up_across * (tall[0] + tall[1]) / 2
    frame = _basis(np.cross(up_across, -along), up_across, -along, centre)
    return Part(BLOCK, frame, (across[1] - across[0], tall[1] - tall[0], length), paint)
