"""The exact shape of a finished deck: its edge as corner points that floor, rails and walls share, and its triangles."""

import math

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon

from . import outline, surface
from .lines import directions
from .outline import DenseLine

RAIL, OPEN, JOINT, PIPE = "rail", "open", "joint", "pipe"
FILLET = 0.7  # radius of corners that reach into the deck
SNAP = 0.12  # lines that meet the edge closer than this to a corner go to the corner


class Plan:
    """rings  the edge: outer loop first, then holes, each (n, 2) and running so that the deck is on its left
    kinds  for each ring what stands on the stretch from each point to the next: rail, open, joint or pipe
    shape  the polygon through these points
    floor  the triangles the ball rolls on (surface.Sheet)
    """

    def __init__(self, deck):
        self.deck = deck
        self.roof = False  # whether something passes below
        dense = _outline(deck)
        self.dense = dense
        rings = [_pick(deck, ring) for ring in (dense.exterior, *dense.interiors)]
        shape = Polygon(rings[0], rings[1:])
        self.patches = [(patch, _coarse(patch.shape, 10, 0.02)) for patch in deck.patches]

        lines = []
        for lane in deck.lanes:
            lines += cross_lines(lane.route, lane.route.stations())
        for feature in deck.features:
            lines += feature.lines
        for patch, shape_ in self.patches:
            lines += _edges(shape_)
            if patch.depth:
                for inset in (0.5, 1.0):
                    lines += _edges(_coarse(outline.grow(patch.shape, -patch.rim * inset), 14, 0.03))
        lines = outline.clip_lines(shape, lines)
        self.rings, self.lines = insert_ends(rings, lines)
        self.shape = Polygon(self.rings[0], self.rings[1:])
        self.kinds = [self._kinds_of(ring) for ring in self.rings]
        self.heights = [np.round(deck.height(ring), 3) for ring in self.rings]

        seeds = [np.asarray(f.seeds, float).reshape(-1, 2) for f in deck.features if len(f.seeds)]
        for x, z, radius in deck.flats:
            seeds.append(circle_points(x, z, radius, 16))
            seeds.append([(x, z)])
        seeds.append(_corner_centres(deck, dense))
        self.seeds = np.concatenate([np.asarray(s, float).reshape(-1, 2) for s in seeds])
        self.floor = surface.triangulate(self.rings, self.lines, self.seeds, deck.height)

    def _kinds_of(self, ring):
        deck = self.deck
        middles = (ring + np.roll(ring, -1, axis=0)) / 2
        spots = shapely.points(middles)
        kinds = np.full(len(ring), RAIL if deck.rails else OPEN, dtype=object)
        for shape in deck.openings:
            kinds[shapely.contains_xy(shape, middles)] = OPEN
        for joint in deck.joints:
            line = LineString(joint.ends)
            on_line = shapely.distance(shapely.points(ring), line) < 0.02
            kinds[on_line & np.roll(on_line, -1)] = JOINT
        for mouth, _ in deck.pipes:
            kinds[shapely.distance(spots, mouth.boundary) < 0.1] = PIPE
        return kinds

    def surface_of(self, points):
        """Number of the patch each point lies on, -1 for the lane itself."""
        found = np.full(len(points), -1)
        for i, (_, shape) in enumerate(self.patches):
            found[shapely.contains_xy(shape, points)] = i
        return found


def stretches(kinds, wanted):
    """Runs of neighbouring stretches of the given kinds: lists of point numbers, and whether they go all around."""
    match = np.isin(kinds, wanted)
    count = len(kinds)
    if match.all():
        return [(list(range(count)), True)]
    runs = []
    for start in np.flatnonzero(match & ~np.roll(match, 1)):
        stop = start
        while match[stop % count]:
            stop += 1
        runs.append(([i % count for i in range(start, stop + 1)], False))
    return runs


def _outline(deck):
    """All shapes melted together, corners rounded, cut off straight where something else goes on."""
    shapes = [a.shape for a in deck.areas if not a.shape.is_empty]
    if not shapes:
        raise ValueError(f"deck {deck.name!r} is empty: draw a lane or a green on it")
    base = shapely.unary_union(shapes)
    for cut in deck.cuts:
        base = base.difference(cut)

    widths = [lane.narrowest for lane in deck.lanes]
    for area in deck.areas:
        if area not in deck.lanes:
            corners = np.array(area.shape.minimum_rotated_rectangle.exterior.coords)
            widths.append(min(np.linalg.norm(corners[1] - corners[0]), np.linalg.norm(corners[2] - corners[1])))
    # Tongues lead over the joints while the corners get rounded, so that the corners at a joint stay sharp.
    tongues = [joint.beyond(-1.0, 3.0) for joint in deck.joints]
    shape = outline.round_corners(
        shapely.unary_union([base, *tongues]), min(deck.corner, 0.47 * min(widths)), FILLET
    )
    for joint in deck.joints:
        shape = shape.difference(joint.beyond(0.0, 1.6))
        shape = shape.difference(joint.beyond(0.0, 3.5, FILLET + 0.1).difference(base))
    pieces = [p for p in outline.polygons(shape) if p.area > 0.05]
    if len(pieces) > 1:
        x, z = pieces[1].representative_point().coords[0]
        raise ValueError(
            f"deck {deck.name!r} falls into {len(pieces)} separate pieces, one of them near ({x:.0f}, {z:.0f}): "
            "let its shapes overlap, or use a second hole.deck()"
        )
    clean = Polygon(pieces[0].exterior, [r for r in pieces[0].interiors if Polygon(r).area > 0.05])
    return shapely.simplify(clean, 0.0003)


def _pick(deck, loop):
    """The corner points of one edge loop."""
    line = DenseLine(np.array(loop.coords), closed=True)
    must = []
    for joint in deck.joints:
        for end in joint.ends:
            at = line.nearest([end])[0]
            if np.linalg.norm(line.point(np.array([at]))[0] - end) < 0.03:
                must.append(at)
    for shape in (*deck.openings, *(s for s, _ in deck.heights)):
        crossing = shape.boundary.intersection(line.string)
        points = [g for g in getattr(crossing, "geoms", [crossing]) if g.geom_type == "Point"]
        must.extend(line.nearest([p.coords[0] for p in points]) if points else [])
    for lane in deck.lanes:  # where the floor bends, both edges bend at the same place
        s = lane.route.stations()
        if len(s):
            _, right = directions(lane.route.heading(s))
            for side in (-0.5, 0.5):
                spots = lane.route.point(s) + right * (side * lane.route.width(s))[:, None]
                at = line.nearest(spots)
                must.extend(at[np.linalg.norm(line.point(at) - spots, axis=1) < 0.02])
    at = outline.pick_points(line, must, deck.height)
    return surface.rounded(line.point(at))


def _coarse(shape, turn, sag):
    """A shape drawn with few points."""
    result = []
    for piece in outline.polygons(shape):
        loops = []
        for loop in (piece.exterior, *piece.interiors):
            line = DenseLine(np.array(loop.coords), closed=True)
            points = line.point(outline.pick_points(line, turn=turn, sag=sag, gap=0.25))
            loops.append(points)
        if len(loops[0]) >= 3:
            result.append(Polygon(loops[0], [p for p in loops[1:] if len(p) >= 3]))
    return shapely.unary_union(result) if result else Polygon()


def _edges(shape):
    return [LineString(loop.coords) for loop in outline.loops(shape)]


def cross_lines(route, stations, reach=0.7):
    """Lines across a route. They stop before they meet each other on the inner side of tight bends."""
    lines = []
    for s in stations:
        half = float(route.width(s)) / 2 + reach
        curvature = float(route.curvature(min(s, route.length - 1e-6)))
        left = right = half
        if abs(curvature) > 1e-9:
            limit = 0.96 / abs(curvature)
            left, right = (min(half, limit), half) if curvature > 0 else (half, min(half, limit))
        _, side = directions(route.heading(s))
        middle = route.point(s)
        lines.append(LineString([middle - side * left, middle + side * right]))
    return lines


def circle_points(x, z, radius, count):
    a = 2 * math.pi * (np.arange(count) + 0.5) / count
    return np.column_stack([x + radius * np.cos(a), z + radius * np.sin(a)])


def _corner_centres(deck, dense):
    """Middles of the rounded corners: triangles that fan out from there are better shaped."""
    centres = []
    for inset in (0.5, 1.0):
        for ring in outline.loops(outline.grow(dense, -min(deck.corner, 2.0) * inset)):
            points = np.array(ring.coords)[:-1]
            before, after = points - np.roll(points, 1, axis=0), np.roll(points, -1, axis=0) - points
            turn = np.arctan2(
                before[:, 0] * after[:, 1] - before[:, 1] * after[:, 0], np.einsum("ij,ij->i", before, after)
            )
            centres.append(points[np.abs(turn) > math.radians(20)])
    return np.concatenate(centres) if centres else np.empty((0, 2))


def insert_ends(rings, lines):
    """Makes corners on the edge where lines end there. Returns the edge loops and the lines, sharing these points."""
    rings = [np.asarray(ring, float) for ring in rings]
    added = [[] for _ in rings]  # (edge number, share, point)
    result = []
    strings = [LineString(np.vstack([ring, ring[:1]])) for ring in rings]
    for line in lines:
        line = np.array(line, float)
        if not np.allclose(line[0], line[-1]):
            for end in (0, -1):
                spot = shapely.Point(line[end])
                away = [string.distance(spot) for string in strings]
                k = int(np.argmin(away))
                if away[k] < 1e-3:
                    line[end] = _corner_at(rings[k], added[k], line[end])
        result.append(line)
    for k, ring in enumerate(rings):
        if added[k]:
            points = []
            for i, corner in enumerate(ring):
                points.append(corner)
                points.extend(p for _, p in sorted(((t, tuple(q)) for e, t, q in added[k] if e == i)))
            rings[k] = np.array(points)
    return rings, result


def _corner_at(ring, added, point):
    """The corner of the edge nearest to a point on it; makes a new one if there is none close by."""
    following = np.roll(ring, -1, axis=0)
    along = following - ring
    length = np.maximum(np.einsum("ij,ij->i", along, along), 1e-12)
    share = np.clip(np.einsum("ij,ij->i", point - ring, along) / length, 0, 1)
    away = np.linalg.norm(ring + along * share[:, None] - point, axis=1)
    i = int(np.argmin(away))
    known = [ring[i], following[i], *(q for e, _, q in added if e == i)]
    nearest = min(known, key=lambda q: np.linalg.norm(q - point))
    if np.linalg.norm(nearest - point) < SNAP:
        return nearest
    spot = surface.rounded(ring[i] + along[i] * share[i])
    added.append((i, share[i], spot))
    return spot
