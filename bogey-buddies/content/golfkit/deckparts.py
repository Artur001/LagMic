"""The plain-parts version of a deck's floor: few blocks, no cracks, no flicker.

Every stripe of the felt is one flat tile. A tile has to cover its piece of the floor and may reach a little under the
rails, where nobody sees its edge; that freedom usually makes it a single block. Three things keep it clean:
tiles are a little larger than they need to be, so that they overlap; dark stripes lie a hair lower than light ones, so
that overlapping tiles never fight for the same place; and tiles on a slope meet at exactly the height of the floor.
"""

import math
from dataclasses import dataclass

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon

from . import outline, surface
from .deck import GROUNDS, STRIPE
from .deckplan import JOINT, OPEN, PIPE, RAIL, circle_points, stretches
from .lines import directions
from .parts import CYLINDER, Paint, Part
from .shapes import look_info

SLAB = 0.45  # thickness of the tiles
SUNK = 0.025  # dark stripes lie this much below light ones
LAP = 0.04  # tiles overlap by about this much
HIDDEN = 0.85  # share of a rail's width that hides the floor's edge
FLAT = 0.045  # how far a tile may be off the real floor
TWIST = 0.09  # the same for the middle of a tile whose sides tilt differently
SHEET = 0.03  # other ground lies this much above the felt


@dataclass
class Tile:
    need: object  # the floor it has to cover, (x, z) polygon
    room: object  # where it may be
    heading: float
    tone: int  # 0 dark, 1 light
    plane: tuple = None  # y = a x + b z + c


class Floor:
    """What has to be covered (need), where tiles may be (room), and a simple outline in between (edge)."""

    def __init__(self, plan, runs):
        self.need = plan.shape
        strips = [plan.shape]
        for run in runs:
            foot, reach = run.table[:, [0, 2]], run.table[:, [3, 5]] * run.table[:, 10:11] * HIDDEN
            quads = [
                Polygon([foot[i], foot[i + 1], foot[i + 1] + reach[i + 1], foot[i] + reach[i]])
                for i in range(len(foot) - 1)
            ]
            strips += [q if q.is_valid else q.buffer(0) for q in quads]
        room = shapely.unary_union([s for s in strips if s.area > 1e-9], grid_size=1e-4)
        room = outline.polygons(outline.grow(outline.grow(room, 0.02), -0.01))[0]
        pipes = [mouth.centroid for mouth, _ in plan.deck.pipes]
        # Small islands are covered by their rails completely.
        self.room = Polygon(
            room.exterior,
            [r for r in room.interiors if Polygon(r).area > 1.6 or any(Polygon(r).contains(p) for p in pipes)],
        )
        self.edge = _simple_edge(plan).intersection(self.room).union(self.need.intersection(self.room))
        shapely.prepare(self.room)


def build(plan, runs, chart_of):
    """Adds the floor's parts to the hole. `chart_of(area)` gives the stripes of a shape of the deck."""
    deck = plan.deck
    name = f"{deck.name}_felt"
    floor = Floor(plan, runs)
    hills = [f for f in deck.features if _is_hill(f, floor.need)]
    level = _height_without(deck, hills)
    material = "Grass" if deck.surface == "Turf" else look_info(GROUNDS[deck.surface][0])[1]
    paints = [Paint(color, material) for color in deck.felt]
    parts, rough = [], []
    for tiles, height in _tiles(deck, floor, chart_of, level):
        flat = []
        for tile in tiles:
            tile.plane = _plane(tile, height)
            if tile.plane is None:
                rough.append(tile)
            else:
                flat.append(tile)
        parts += _lay(flat, floor, paints)
    for tile in rough:
        parts += _twisted(tile, level, paints) or []
    crumpled = [t.need for t in rough if t.plane is None]
    if crumpled:
        zone = shapely.unary_union([floor.edge.intersection(outline.grow(c, 0.02)) for c in crumpled])
        # A floor folded on purpose, like paper, says where: its facets then need few parts.
        folds = [np.array(line.coords) for f in deck.features if len(f.coarse) for line in f.lines]
        for piece in outline.polygons(zone.simplify(0.1) if folds else zone):
            parts += _facets(piece, _seeds(deck, piece), level, paints[0], -SUNK, folds)
    for hill in hills:
        zone = hill.shape.simplify(0.15).intersection(floor.edge)
        for piece in outline.polygons(zone):
            parts += _facets(piece, hill.coarse, deck.height, paints[1], 0.004)
    for i, patch in enumerate(deck.patches):
        color, ground = patch.paint
        parts += _sheet(deck, patch, floor, Paint(color, ground), SHEET + 0.012 * i)
    deck.hole.scenery(name, parts=parts)


def _is_hill(feature, need):
    """Whether something only rises above the floor around it: then its parts simply lie on top."""
    if feature.shape is None:
        return False
    points = _probe(feature.shape.intersection(need), 60)
    lift = feature.function(points) if len(points) else np.zeros(1)
    return lift.min() > -1e-6 and lift.max() > 0.05 and len(feature.coarse) > 0


def _probe(shape, count):
    if shape.is_empty:
        return np.empty((0, 2))
    x0, z0, x1, z1 = shape.bounds
    side = max(3, round(math.sqrt(count)))
    grid = np.stack(np.meshgrid(np.linspace(x0, x1, side + 2)[1:-1], np.linspace(z0, z1, side + 2)[1:-1]), -1)
    points = grid.reshape(-1, 2)
    return points[shapely.contains_xy(shape, points)]


def _height_without(deck, hills):
    """The floor's height as if there were no hills and no bunkers."""

    def height(points):
        return deck.height(points, without=hills, patches=False)

    return height


# Tiles ----------------------------------------------------------------------------------------------------------------


def _tiles(deck, floor, chart_of, height):
    """Yields lists of neighbouring tiles, lanes first, and the height function that belongs to them."""
    taken = []
    areas = deck.areas
    for i in reversed(range(len(areas))):
        if areas[i] not in deck.lanes:
            continue
        later = shapely.unary_union([a.shape for a in areas[i + 1 :]]) if i + 1 < len(areas) else Polygon()
        before = shapely.unary_union(taken) if taken else Polygon()
        tiles, own = _lane_tiles(areas[i], deck, floor, chart_of(areas[i]), later, before, height)
        taken += own
        yield tiles, height
    for i in reversed(range(len(areas))):
        if areas[i] in deck.lanes:
            continue
        before = shapely.unary_union(taken) if taken else Polygon()
        # Everything the lanes left over goes to the greens; the first green also gets forgotten corners.
        zone = outline.grow(areas[i].shape, 0.9)
        need = floor.need.intersection(zone).difference(before)
        taken.append(need)
        chart = chart_of(areas[i])
        tiles = []
        for piece in outline.polygons(need):
            for part in _split(piece, chart.stripes(reach=1.3) if deck.stripes else [], smallest=1e-4):
                along = chart([part.representative_point().coords[0]])[0, 1]
                heading = chart.heading(along)
                tone = int(np.floor(along / STRIPE)) % 2 if deck.stripes else 0
                first = math.floor(along / STRIPE) * STRIPE
                room = _slab_between(chart, first, first + STRIPE) if deck.stripes else floor.room
                room = room.intersection(floor.room).difference(outline.grow(before, -LAP))
                tiles.append(Tile(part, room, heading, tone))
        yield tiles, height
    # Corners between the shapes that nobody took.
    rest = floor.need.difference(outline.grow(shapely.unary_union(taken), 0.01)) if taken else floor.need
    chart = chart_of(areas[0])
    left = []
    for piece in outline.polygons(outline.grow(rest, 0.03)):
        along = chart([piece.representative_point().coords[0]])[0, 1]
        tone = int(np.floor(along / STRIPE)) % 2 if deck.stripes else 0
        left.append(Tile(piece, outline.grow(piece, 0.2).union(piece.convex_hull), chart.heading(along), tone))
    yield left, height


def _slab_between(chart, first, last):
    """Everything between two stripe lines of a green."""
    corners = [
        (chart.right * side * 80 + chart.forward * (along - chart.phase)) + chart.origin
        for along, side in ((first - LAP, -1), (first - LAP, 1), (last + LAP, 1), (last + LAP, -1))
    ]
    return Polygon(corners)


def _lane_tiles(lane, deck, floor, chart, later, before, height):
    """The stripes of a lane; where it bends up or down a stripe is cut into shorter pieces."""
    route = lane.route
    start = math.floor(chart.phase / STRIPE) * STRIPE - chart.phase
    marks = (
        np.arange(start, route.length + STRIPE, STRIPE)
        if deck.stripes
        else np.linspace(0, route.length, max(2, round(route.length / STRIPE) + 1))
    )
    tiles, own = [], []
    for k in range(len(marks) - 1):
        a, b = max(marks[k], 0.0), min(marks[k + 1], route.length)
        if b - a < 0.05:
            continue
        band = lane._band(a, b, -1, 1, reach=0.0)
        if later.area and band.intersection(later).area > 0.5 * band.area:
            continue
        tone = int(np.floor((a + b) / 2 + chart.phase + 1e-6) // STRIPE) % 2 if deck.stripes else 0
        for first, last in _short_enough(route, height, a, b):
            # The ends of a lane may be round or reach under the rail.
            low = first - (1.0 if first < 0.05 else 0.0)
            high = last + (1.0 if last > route.length - 0.05 else 0.0)
            need = _strip(route, low, high, 1.0).intersection(floor.need)
            need = need.difference(before) if before.area else need
            room = _strip(route, low - LAP, high + LAP, 1.0).intersection(floor.room)
            heading = float(route.heading((first + last) / 2))
            for piece in outline.polygons(need):
                if piece.area > 1e-3:
                    tiles.append(Tile(piece, room, heading, tone))
                    own.append(piece)
    return tiles, own


def _strip(route, first, last, reach):
    """The lane between two distances, with `reach` studs more on each side."""
    at = np.clip([first, last], 0, route.length)
    forward, right = directions(route.heading(at))
    middle = route.point(at) + forward * (np.array([first, last]) - at)[:, None]
    half = route.width(at) / 2 + reach
    bend = float(route.curvature(min(at.mean(), route.length - 1e-6)))
    inner = np.minimum(half, 0.98 / abs(bend)) if abs(bend) > 1e-9 else half
    # On the outer side of a bend the line between the corners must not cut off a bit of the lane.
    outer = half / math.cos(min(abs(bend) * (last - first) / 2, 1.0)) + 0.1
    left, side = (inner, outer) if bend > 0 else (outer, inner)
    a, b = middle - right * left[:, None], middle + right * side[:, None]
    shape = Polygon([a[0], b[0], b[1], a[1]])
    return shape if shape.is_valid else shape.buffer(0)


def _short_enough(route, height, a, b):
    """Cuts a stripe so that every piece is nearly flat along both edges of the lane, and hardly twisted."""
    half = float(route.width((a + b) / 2)) / 2
    for pieces in range(1, 6):
        s = np.linspace(a, b, pieces * 4 + 1)
        _, right = directions(route.heading(s))
        edges = np.stack([height(route.point(s) + right * side) for side in (-half, half)])
        first, last = edges[:, :-1:4], edges[:, 4::4]
        sag = max(np.abs(edges[:, k:-1:4] - (first + (last - first) * k / 4)).max() for k in (1, 2, 3))
        twist = np.abs((last - first)[0] - (last - first)[1]).max() / 4
        if sag < FLAT and twist < TWIST:
            break
    return list(zip(s[:-1:4], s[4::4]))


def _plane(tile, height):
    """The plane through a tile's corners, or None if the floor below it is not flat."""
    points = np.array(tile.need.convex_hull.exterior.coords)[:-1]
    y = height(points)
    if np.ptp(y) < 1e-6:
        inside = height(_with_middle(tile.need, points))
        return (0.0, 0.0, float(y[0])) if np.abs(inside - y[0]).max() < FLAT else None
    matrix = np.column_stack([points, np.ones(len(points))])
    fit = np.linalg.lstsq(matrix, y, rcond=None)[0]
    probe = _with_middle(tile.need, points)
    error = np.abs(probe @ fit[:2] + fit[2] - height(probe)).max()
    return tuple(fit) if error < FLAT else None


def _with_middle(shape, points):
    middle = np.array(shape.centroid.coords[0])
    return np.vstack([points, middle, middle + (points - middle) * 0.5, _probe(shape, 16)])


# Laying them ----------------------------------------------------------------------------------------------------------


def _lay(tiles, floor, paints):
    """Parts for flat tiles. Neighbours on one plane share a long dark block under the light stripes."""
    parts = []
    start = 0
    while start < len(tiles):
        stop = start + 1
        while stop < len(tiles) and _same_plane(tiles[start], tiles[stop]):
            stop += 1
        run = tiles[start:stop]
        dark = [t for t in run if t.tone == 0]
        for tile in run:
            if tile.tone == 1:
                parts += _cover(tile.need, tile.room, tile.heading, tile.plane, 0.0, paints[1])
        single = [p for t in dark for p in _cover(t.need, t.room, t.heading, t.plane, -SUNK, paints[0])]
        shared = _shared(run, floor, paints[0]) if len(dark) > 1 else None
        parts += shared if shared is not None and len(shared) < len(single) else single
        start = stop
    return parts


def _same_plane(first, second):
    points = np.array(second.need.convex_hull.exterior.coords)
    a, b = (points @ np.array(t.plane[:2]) + t.plane[2] for t in (first, second))
    return np.abs(a - b).max() < 0.004


def _shared(run, floor, paint):
    """Long dark blocks below a run of tiles on one plane; None if they would show elsewhere."""
    allowed = shapely.unary_union([t.room for t in run])

    def lay(tiles, step):
        dark = [t.need for t in tiles if t.tone == 0]
        if not dark:
            return []
        need = shapely.unary_union(dark)
        middle = tiles[len(tiles) // 2]
        found = _fit(need, allowed, middle.heading, only_blocks=True)
        if found is not None:
            # Neighbouring blocks lie at slightly different heights: where they overlap nothing flickers.
            return _plate(found, middle.plane, -SUNK - 0.012 * step, SLAB, paint)
        if len(tiles) < 2:
            return None
        half = len(tiles) // 2
        first, second = lay(tiles[:half], 0), lay(tiles[half:], 1)
        return None if first is None or second is None else first + second

    return lay(run, 0)


def _cover(need, room, heading, plane, lift, paint, depth=0):
    """Parts that cover `need` without leaving `room`."""
    found = _fit(need, room, heading)
    if found is not None:
        return _plate(found, plane, lift, SLAB, paint)
    if depth < 2 and need.area > 4:
        middle = np.array(need.centroid.coords[0])
        ways = [_split(need, [_line(middle, heading + turn)]) for turn in (0.0, math.pi / 2)]
        best = min(
            ([p for half in way for p in _cover(half, room, heading, plane, lift, paint, depth + 1)] for way in ways),
            key=len,
        )
        return best
    shape = need.simplify(0.05)
    if shape.interiors:
        spots = [Polygon(ring).centroid.coords[0] for ring in shape.interiors]
        halves = _split(shape, [_line(np.array(s), heading) for s in spots])
    else:
        halves = [shape]
    return [p for half in halves for p in _polygon(half, heading, plane, lift, SLAB, paint)]


def _fit(need, room, heading, only_blocks=False):
    """The simplest rectangle or trapezoid that contains `need` and lies inside `room`, as four corners a0, a1, b0, b1
    with a0-a1 parallel to b0-b1. None if there is none."""
    core = need.buffer(-0.012)
    if core.is_empty:
        core = need
    hull = np.array(core.convex_hull.exterior.coords) if core.convex_hull.geom_type == "Polygon" else None
    if hull is None:
        return None
    forward, right = directions(heading)
    shapely.prepare(room)
    best = None
    for u, v in ((right, forward), (forward, right)):
        p, q = hull @ u, hull @ v
        for grow in (0.35, 0.06, LAP / 2):
            low, high = q.min() - grow, q.max() + grow
            sides = [_sides(p, q, sign, only_blocks) for sign in (-1, 1)]
            for left in sides[0]:
                for side in sides[1]:
                    cost = 1 + (left[0] != 0) + (side[0] != 0)
                    if best is not None and cost >= best[0]:
                        continue
                    for wide in (0.3, 0.04, 0.022):
                        corners = [
                            (line[0] * level + line[1] + wide * sign, level)
                            for level in (low, high)
                            for line, sign in ((left, -1), (side, 1))
                        ]
                        if corners[1][0] < corners[0][0] or corners[3][0] < corners[2][0]:
                            continue
                        solid = [u * a + v * b for a, b in corners]
                        if room.contains(Polygon([solid[0], solid[1], solid[3], solid[2]])):
                            best = cost, solid
                            break
        if best is not None and best[0] == 1:
            break
    return best[1] if best else None


def _sides(p, q, sign, only_blocks):
    """Lines p = slope * q + offset that touch the hull from one side: the upright one first, then along its edges."""
    lines = [(0.0, (p * sign).max() * sign)]
    if only_blocks:
        return lines
    dp, dq = np.diff(p), np.diff(q)
    length = np.hypot(dp, dq)
    for i in np.argsort(-length)[:8]:
        if length[i] < 0.4 or abs(dq[i]) < 0.35 * length[i] or abs(dp[i]) < 0.02 * length[i]:
            continue
        slope = dp[i] / dq[i]
        offset = ((p - slope * q) * sign).max() * sign
        lines.append((slope, offset))
    return lines


def _plate(corners, plane, lift, thick, paint):
    corners = np.array(corners)
    y = corners @ np.array(plane[:2]) + plane[2] + lift
    solid = np.column_stack([corners[:, 0], y, corners[:, 1]])
    return surface.trapezoid_parts(*solid, thick, paint)


def _polygon(shape, heading, plane, lift, thick, paint):
    """Any flat polygon, a little larger than it is so that it overlaps its neighbours."""
    shape = shape.buffer(LAP / 2, join_style="mitre", mitre_limit=1.5).simplify(0.02)
    flat = np.array(plane[:2])
    parts = []
    for piece in outline.polygons(shape):
        parts += surface.plate_parts(piece, float(heading), lambda p: p @ flat + plane[2] + lift, thick, paint)
    return parts


def _twisted(tile, height, paints):
    """A tile whose sides tilt differently, at the start of a banked turn: two triangles that follow the floor."""
    corners = _fit(tile.need, tile.room, tile.heading)
    if corners is None:
        return None
    a, b, c, d = np.array(corners)[[0, 1, 3, 2]]
    probe = _with_middle(tile.need, np.array(tile.need.convex_hull.exterior.coords)[:-1])
    best = None
    for triangles in (((a, b, c), (a, c, d)), ((b, c, d), (b, d, a))):
        planes = [np.linalg.solve(np.column_stack([np.array(t), np.ones(3)]), height(np.array(t))) for t in triangles]
        first = shapely.contains_xy(Polygon(triangles[0]).buffer(1e-6), probe)
        flat = np.column_stack([probe, np.ones(len(probe))])
        error = np.abs(np.where(first, flat @ planes[0], flat @ planes[1]) - height(probe)).max()
        if best is None or error < best[0]:
            best = error, triangles, planes
    if best[0] > 1.3 * TWIST:
        return None
    tile.plane = tuple(best[2][0])
    lift = 0.0 if tile.tone else -SUNK
    parts = []
    for corners_, plane in zip(best[1], best[2]):
        flat = np.array(corners_)
        solid = np.column_stack([flat[:, 0], flat @ plane[:2] + plane[2] + lift, flat[:, 1]])
        parts += surface.triangle_parts(*solid, SLAB, paints[tile.tone])
    return parts


# Hills and hollows ----------------------------------------------------------------------------------------------------


def _seeds(deck, shape):
    found = [np.asarray(f.coarse, float).reshape(-1, 2) for f in deck.features if len(f.coarse)]
    found += [np.vstack([circle_points(x, z, r, 8), [[x, z]]]) for x, z, r in deck.flats]
    points = np.concatenate(found) if found else np.empty((0, 2))
    return points[shapely.contains_xy(shape, points)] if len(points) else points


def _facets(shape, seeds, height, paint, lift, folds=()):
    """Floor that curves in two directions: triangles, joined to bigger flat pieces where that is possible."""
    loops = [np.array(loop.coords)[:-1] for loop in (shape.exterior, *shape.interiors)]
    sheet = surface.triangulate(loops, folds, seeds, height, level=0.1, bend=24, finest=2.2)
    corners = sheet.vertices[sheet.triangles]
    flat = [Polygon(sheet.points[t]) for t in sheet.triangles]
    normals = surface.face_normals(sheet.points, sheet.heights, sheet.triangles)
    pairs, _ = surface.neighbours(sheet.triangles)
    beside = [[] for _ in flat]
    for a, b in pairs:
        beside[a].append(b)
        beside[b].append(a)

    parts, used = [], set()
    for first in sorted(range(len(flat)), key=lambda i: -flat[i].area):
        if first in used:
            continue
        used.add(first)
        n, base = normals[first], corners[first].mean(axis=0)
        zone, edge = flat[first], list(beside[first])
        while edge:
            other = edge.pop(0)
            if other in used or np.abs((corners[other] - base) @ n).max() > 0.025:
                continue
            joined = zone.union(flat[other])
            if joined.geom_type == "Polygon" and joined.area > 0.985 * joined.convex_hull.area:
                zone = joined
                used.add(other)
                edge += beside[other]
        zone = zone.convex_hull
        ring = np.array(zone.exterior.coords)
        steps = np.diff(ring, axis=0)
        along = steps[np.argmax(np.linalg.norm(steps, axis=1))]
        plane = (-n[0] / n[1], -n[2] / n[1], (base @ n) / n[1])
        parts += _polygon(zone, math.atan2(-along[0], -along[1]), plane, lift, SLAB, paint)
    return parts


# Other ground ---------------------------------------------------------------------------------------------------------


def _sheet(deck, patch, floor, paint, lift):
    """Sand, ice and so on lie on top of the felt as a thin sheet."""
    shape = patch.shape
    x, z = shape.centroid.coords[0]
    radius = math.sqrt(shape.area / math.pi)

    def height(points):
        return deck.height(points, patches=False)

    ring = height(np.vstack([circle_points(x, z, radius * 0.95, 8), [[x, z]]]))
    round_ = shape.area > 0.99 * shapely.minimum_bounding_circle(shape).area
    if round_ and np.ptp(ring) < 0.02 and floor.room.contains(shape):
        top = float(ring[0]) + lift
        return [Part(CYLINDER, (x, top - 0.1, z, 0, 0, 90), (0.2, 2 * radius, 2 * radius), paint)]
    parts = []
    for piece in outline.polygons(shape.simplify(0.1).intersection(floor.edge)):
        tile = Tile(piece, None, 0.0, 0)
        plane = _plane(tile, height)
        if plane is None:
            parts += _facets(piece, _seeds(deck, piece), height, paint, lift)
            continue
        inner = [Polygon(r).centroid.coords[0] for r in piece.interiors]
        ring = np.array(piece.minimum_rotated_rectangle.exterior.coords)
        heading = math.atan2(*-(ring[1] - ring[0]))
        for half in _split(piece, [_line(np.array(s), heading) for s in inner]) if inner else [piece]:
            parts += _polygon(half, heading, plane, lift, 0.2, paint)
    return parts


# Outlines -------------------------------------------------------------------------------------------------------------


def _simple_edge(plan):
    """The floor's edge with few corners: under a rail nobody sees where exactly it ends."""
    loops = []
    for ring, kinds in zip(plan.rings, plan.kinds):
        around = outline.outward(ring)
        runs = [(r, c, True) for r, c in stretches(kinds, [RAIL])]
        runs += [(r, c, False) for r, c in stretches(kinds, [OPEN, JOINT, PIPE])]
        points = []
        for numbers, closed, hidden in sorted(runs):
            line = ring[numbers]
            if hidden:
                line = line + (around[numbers] if closed else outline.outward(line, False)) * 0.45
            line = np.vstack([line, line[:1]]) if closed else line
            line = np.array(LineString(line).simplify(0.35 if hidden else 0.03).coords)
            points.extend(line[:-1] if closed else line)
        loops.append(points)
    shape = Polygon(loops[0]).buffer(0)
    for loop in loops[1:]:
        shape = shape.difference(Polygon(loop).buffer(0)) if len(loop) > 2 else shape
    return shape


def _split(polygon, lines, smallest=0.02):
    """Cuts a polygon along lines."""
    lines = [line for line in lines if line.intersects(polygon)]
    if not lines:
        return [polygon]
    edges = shapely.unary_union([polygon.boundary, *lines])
    pieces = shapely.get_parts(shapely.polygonize([*getattr(edges, "geoms", [edges])]))
    return [p for p in pieces if p.area > smallest and polygon.contains(p.representative_point())]


def _line(middle, heading):
    """A line across a heading."""
    _, right = directions(heading)
    return LineString([middle - right * 200, middle + right * 200])
