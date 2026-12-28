"""Flat shapes on the ground (X/Z plane), rounding their corners and choosing the points that describe their edges.

Shapes are ordinary shapely polygons, so a | b joins two, a - b cuts one out of the other and a & b keeps the overlap.
They are drawn very finely here; pick_points() later chooses the few corner points that end up in the hole.
"""

import math

import numpy as np
import shapely
import shapely.ops
from shapely.geometry import LineString, Polygon
from shapely.geometry.polygon import orient

from .lines import ARC_STEP, directions

QUARTER = round(90 / ARC_STEP)  # segments per quarter circle when shapely draws round corners
# Constraint lines that run closer than this to an edge would only make slivers, so they are dropped.
GRAZE = 0.05
# Decks may not be narrower than this; a ball has a diameter of 1.
NARROWEST = 2.0
# A line that turns more than this in one point (radians) has a real corner there.
SHARP = math.radians(8)


# Shapes for authors ---------------------------------------------------------------------------------------------------


def circle(x, z, radius):
    return ellipse(x, z, radius, radius)


def ellipse(x, z, width_radius, length_radius, heading=0.0):
    """`length_radius` is measured along the heading, `width_radius` across it."""
    a = np.radians(np.arange(0, 360, ARC_STEP))
    forward, right = directions(math.radians(heading))
    points = np.outer(np.cos(a) * width_radius, right) + np.outer(np.sin(a) * length_radius, forward)
    return orient(Polygon(points + (x, z)))


def rect(x, z, width, length, heading=0.0):
    """A rectangle around its middle; `length` runs along the heading."""
    forward, right = directions(math.radians(heading))
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    return orient(Polygon([(x, z) + right * (a * width / 2) + forward * (b * length / 2) for a, b in corners]))


def polygon(points):
    """A shape with straight sides through (x, z) points."""
    shape = Polygon([tuple(p) for p in points])
    if not shape.is_valid:
        raise ValueError(f"these points do not make a simple shape: {shapely.is_valid_reason(shape)}")
    return orient(shape)


def blob(points):
    """A soft, organic shape through (x, z) points (kidney greens, ponds, islands)."""
    p = np.asarray(points, float)
    before, after = np.roll(p, 1, 0), np.roll(p, -1, 0)
    t = np.linspace(0, 1, 24, endpoint=False)[None, :, None]
    # A spline through the points; tangents scaled by the distance to the neighbours avoid loops at uneven spacing.
    chord = np.linalg.norm(after - p, axis=1, keepdims=True)
    chord_before = np.roll(chord, 1, 0)
    slope = (after - before) / (chord + chord_before)
    slope_next = np.roll(slope, -1, 0)
    a, b = p[:, None], after[:, None]
    ma, mb = (slope * chord)[:, None], (slope_next * chord)[:, None]
    curve = (2 * t**3 - 3 * t**2 + 1) * a + (t**3 - 2 * t**2 + t) * ma + (-2 * t**3 + 3 * t**2) * b + (t**3 - t**2) * mb
    shape = Polygon(curve.reshape(-1, 2))
    if not shape.is_valid:
        raise ValueError("this blob crosses itself: list its points in order around the shape")
    return orient(shape)


def polygons(shape):
    """The separate pieces of a shape, biggest first, all turned the same way round."""
    if shape.is_empty:
        return []
    pieces = shape.geoms if hasattr(shape, "geoms") else [shape]
    pieces = [orient(p) for p in pieces if isinstance(p, Polygon) and p.area > 1e-6]
    return sorted(pieces, key=lambda p: -p.area)


def loops(shape):
    """All edges of a shape, outer ones and holes, as closed lines."""
    return [loop for p in polygons(shape) for loop in (p.exterior, *p.interiors)]


def grow(shape, distance):
    """The shape made bigger by `distance` on all sides (smaller when negative), with round corners."""
    return shape.buffer(distance, quad_segs=QUARTER)


def round_corners(shape, outer, inner):
    """Rounds the corners that stick out with radius `outer` and the ones that reach in with radius `inner`.

    Where the shape is narrower than two outer radii (beside an island, on a narrow lane) its corners get as round as
    there is room for.
    """
    rounded = grow(grow(shape, -outer), outer)
    kept = [p for p in polygons(shape.difference(rounded)) if not _is_corner(p, rounded, outer)]
    if kept:
        # The seams between the rounded shape and its narrow parts must not leave hairline cracks.
        shape = shapely.union_all([rounded, *(grow(p, 1e-4) for p in kept)]).intersection(shape)
        rounded = grow(grow(shape, -NARROWEST / 2), NARROWEST / 2)
        for p in polygons(shape.difference(rounded)):
            if not _is_corner(p, rounded, NARROWEST / 2):
                x, z = p.representative_point().coords[0]
                raise ValueError(
                    f"the deck is narrower than {NARROWEST:g} studs near ({x:.0f}, {z:.0f}): make it wider there"
                )
    closed = grow(grow(rounded, inner), -inner)
    extra = [p for p in polygons(closed.difference(rounded)) if p.area > 3 * inner**2 + 0.3]
    if extra:
        x, z = extra[0].representative_point().coords[0]
        raise ValueError(
            f"two edges of the deck are less than {2 * inner:.1f} studs apart near ({x:.0f}, {z:.0f}): "
            "leave 2 studs for the rails between them or join the shapes"
        )
    return closed.simplify(0.0003)


def _is_corner(piece, rounded, radius):
    """Whether a piece that rounding took away was a corner, and not a passage or the end of a narrow lane."""
    if piece.area > 1.6 * radius**2:
        return False
    touching = piece.boundary.intersection(grow(rounded, 1e-3))
    touching = shapely.line_merge(touching) if touching.geom_type == "MultiLineString" else touching
    return sum(line.length > 0.01 for line in getattr(touching, "geoms", [touching])) <= 1


# Choosing points ------------------------------------------------------------------------------------------------------


class DenseLine:
    """A finely drawn line, addressed by the distance along it."""

    def __init__(self, points, closed):
        points = np.asarray(points, float)
        if closed and np.allclose(points[0], points[-1]):
            points = points[:-1]
        self.closed = closed
        around = np.vstack([points, points[:1]]) if closed else points
        steps = np.hypot(*np.diff(around, axis=0).T)
        keep = np.concatenate([[True], steps[: len(around) - 1] > 1e-7])
        around = around[keep]
        self.points = around
        self.steps = np.hypot(*np.diff(around, axis=0).T)
        self.at = np.concatenate([[0.0], np.cumsum(self.steps)])
        self.length = self.at[-1]
        d = np.diff(around, axis=0)
        angle = np.arctan2(d[:, 1], d[:, 0])
        bend = (np.diff(angle) + np.pi) % (2 * np.pi) - np.pi
        if closed:
            last = (angle[0] - angle[-1] + np.pi) % (2 * np.pi) - np.pi
            self.bends = np.abs(np.concatenate([[last], bend, [last]]))
        else:
            self.bends = np.abs(np.concatenate([[0.0], bend, [0.0]]))
        self.string = LineString(around)
        self._turning = None

    def point(self, at):
        if self.closed:
            at = np.mod(at, self.length)
        return np.stack([np.interp(at, self.at, self.points[:, i]) for i in (0, 1)], axis=-1)

    def nearest(self, points):
        """Distance along the line of the place nearest to each point."""
        return shapely.line_locate_point(self.string, shapely.points(np.asarray(points, float).reshape(-1, 2)))

    def deviation(self, a, b):
        """Largest distance between the line from a to b and a straight line."""
        start, stop = self.point(np.array([a, b]))
        inside = np.concatenate([self.at, self.at + self.length]) if self.closed else self.at
        inside = inside[(inside > a) & (inside < b)]
        along = stop - start
        length = math.hypot(*along)
        if not len(inside) or length < 1e-9:
            return 0.0
        offset = self.point(inside) - start
        return float(np.abs(offset[:, 0] * along[1] - offset[:, 1] * along[0]).max() / length)

    def corners(self):
        """Where the character of the line changes: real corners, the places where straight parts meet arcs, and where
        tight arcs meet wide ones."""
        count = len(self.at)
        first, last = (0, count - 1) if self.closed else (1, count - 1)
        found = []
        for i in range(first, last):
            before, after = self.steps[i - 1], self.steps[i]
            if self.bends[i] > SHARP or max(before, after) > max(0.6, 1.5 * min(before, after)):
                found.append(self.at[i])

        window = 0.35
        at = self.at[first:last]
        here = self.turned(at)
        before, after = here - self.turned(at - window), self.turned(at + window) - here
        change = np.abs(after - before) / window
        change[np.maximum(before, after) < 2 * np.minimum(before, after)] = 0
        for i in np.argsort(-change, kind="stable"):
            if change[i] < 0.25:
                break
            if all(abs(at[i] - f) > window for f in found):
                found.append(at[i])
        return found

    def turned(self, at):
        """How far the line has turned (radians) up to a distance, real corners not counted. Works around laps."""
        if self._turning is None:
            soft = np.where(self.bends > SHARP, 0.0, self.bends)
            self._turning = np.concatenate([[0.0], np.cumsum((soft[:-1] + soft[1:]) / 2)])
        laps = np.floor(at / self.length) if self.closed else 0
        return np.interp(at - laps * self.length, self.at, self._turning) + laps * self._turning[-1]


def pick_points(line, must=(), height=None, turn=6.5, sag=0.015, level=0.02, gap=0.12):
    """Chooses corner points on a DenseLine. Returns their distances along it.

    `must` are distances that have to be among them; other points keep a distance of `gap` to them. Between two chosen
    points the line stays within `sag` studs of a straight line, and `height(points)` within `level` studs of one. It
    turns at most `turn` degrees, or 15 where that would make segments shorter than half a stud.
    """
    marks = [(0, m % line.length if line.closed else m) for m in must] + [(1, c) for c in line.corners()]
    if not line.closed:
        marks += [(0, 0.0), (0, line.length)]
    elif not marks:
        marks = [(0, 0.0)]
    chosen = []
    for _, at in sorted(marks):  # the ones that must be there come first, others keep a distance
        gaps = [abs(at - c) for c in chosen]
        if line.closed:
            gaps = [min(g, line.length - g) for g in gaps]
        if not gaps or min(gaps) > gap:
            chosen.append(at)
    chosen.sort()

    # Points are spread evenly by turning; the bit of length keeps straight stretches from collapsing.
    creep = 1e-4
    measure = line.turned(line.at) + creep * line.at

    def share(at):
        return float(line.turned(at) + creep * at)

    def place(value):
        laps = math.floor(value / measure[-1] + 1e-12) if line.closed else 0
        return float(np.interp(value - laps * measure[-1], measure, line.at)) + laps * line.length

    spans = list(zip(chosen, chosen[1:]))
    if line.closed:
        spans.append((chosen[-1], chosen[0] + line.length))

    def turned(a, b):
        return math.degrees(line.turned(b) - line.turned(a))

    def refined(a, b, depth=6):
        """Splits a stretch that still bends too much; happens where tight and wide curves follow each other."""
        angle = turned(a, b)
        fine = angle <= (turn if b - a > 0.6 else max(turn, 15)) * 1.05 and line.deviation(a, b) <= sag * 1.1
        if fine or depth == 0 or b - a < 0.15:
            return [a]
        middle = place((share(a) + share(b)) / 2)
        return refined(a, middle, depth - 1) + refined(middle, b, depth - 1)

    result = []
    for a, b in spans:
        angle = turned(a, b)
        count = min(math.ceil(angle / turn - 0.02), math.ceil((b - a) / 0.5))
        count = max(count, math.ceil(angle / max(turn, 15) - 0.02), 1)
        low, high = share(a), share(b)
        cuts = [a] + [place(low + (high - low) * i / count) for i in range(1, count)] + [b]
        cuts = [at for c, d in zip(cuts, cuts[1:]) for at in refined(c, d)] + [b]
        for c, d in zip(cuts, cuts[1:]):
            result.append(c)
            if height is not None:
                result.extend(_level_cuts(line, height, c, d, level, 6))
    if not line.closed:
        result.append(chosen[-1])
    return np.array(result)


def _level_cuts(line, height, a, b, level, depth):
    """Extra points between a and b where the height does not follow a straight line."""
    if depth == 0 or b - a < 0.3:
        return []
    t = np.linspace(0, 1, 9)
    y = height(line.point(a + (b - a) * t))
    if np.abs(y - (y[0] + (y[-1] - y[0]) * t)).max() <= level:
        return []
    middle = (a + b) / 2
    left = _level_cuts(line, height, a, middle, level, depth - 1)
    return [*left, middle, *_level_cuts(line, height, middle, b, level, depth - 1)]


def outward(points, closed=True):
    """For each point of an edge the direction away from the deck. Longer than 1 at corners, so that offset lines stay
    parallel to the edge."""
    points = np.asarray(points, float)
    if closed:
        edges = np.roll(points, -1, axis=0) - points
        before, after = np.roll(edges, 1, axis=0), edges
    else:
        edges = np.diff(points, axis=0)
        before, after = np.vstack([edges[:1], edges]), np.vstack([edges, edges[-1:]])
    a, b = (np.stack([e[:, 1], -e[:, 0]], axis=1) / np.linalg.norm(e, axis=1, keepdims=True) for e in (before, after))
    middle = a + b
    middle /= np.maximum(np.linalg.norm(middle, axis=1, keepdims=True), 1e-9)
    stretch = 1 / np.maximum(np.einsum("ij,ij->i", middle, b), 0.5)
    return middle * stretch[:, None]


def free_width(points, normals, edges, limit):
    """How far each point can move along its normal before it is nearer to another part of `edges` (at most `limit`)."""
    units = normals / np.linalg.norm(normals, axis=1, keepdims=True)
    shapely.prepare(edges)
    low, high = np.zeros(len(points)), np.full(len(points), float(limit))

    def fits(t):
        return shapely.distance(shapely.points(points + units * t[:, None]), edges) >= t * 0.985 - 0.012

    low = np.where(fits(high), high, low)
    for _ in range(11):
        middle = (low + high) / 2
        ok = fits(middle)
        low, high = np.where(ok, middle, low), np.where(ok, high, middle)
    return low


# Lines inside a shape -------------------------------------------------------------------------------------------------


def clip_lines(shape, lines):
    """The parts of `lines` inside `shape`, cut where they cross each other, with their ends exactly on its edge.

    Returns a list of (n, 2) arrays; closed ones repeat their first point.
    """
    lines = [line for line in lines if not line.is_empty]
    if not lines:
        return []
    inner = shape.buffer(-GRAZE, quad_segs=8)
    edge = shape.boundary
    joined = shapely.unary_union(shapely.intersection(lines, inner))
    if joined.is_empty:
        return []
    joined = shapely.line_merge(joined) if joined.geom_type == "MultiLineString" else joined
    pieces = [g for g in getattr(joined, "geoms", [joined]) if g.geom_type == "LineString" and g.length > 0.02]
    rim = inner.boundary
    result = []
    for piece in pieces:
        points = np.array(piece.coords)
        if not piece.is_ring:
            for end, beside in ((0, 1), (-1, -2)):
                if rim.distance(shapely.Point(points[end])) < 1e-6:
                    points[end] = _reach_edge(points[end], points[end] - points[beside], edge)
        result.append(points)
    return result


def _reach_edge(point, direction, edge):
    """Prolongs a line that stops just before the edge until it meets it."""
    direction = direction / max(np.linalg.norm(direction), 1e-12)
    hit = LineString([point, point + direction * GRAZE * 6]).intersection(edge)
    if hit.is_empty:
        hit = edge
    return np.array(shapely.ops.nearest_points(hit, shapely.Point(point))[0].coords[0])
