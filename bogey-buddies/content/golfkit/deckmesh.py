"""Builds a finished deck: collision, felt with stripes and stitches, soft shadows, the body below, and plain parts."""

import math

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon

from . import forms, outline, rails, surface
from .deck import GROUNDS, STRIPE
from .deckplan import JOINT, OPEN, PIPE, RAIL, circle_points, cross_lines, insert_ends, stretches
from .lines import directions
from .mesh import Mesh
from .outline import DenseLine
from .parts import CYLINDER, Paint, Part
from .shading import shade
from .shapes import look_info

CUP = 1.15  # radius of the opening in the visible floor
SHADOW = 1.15  # how far the soft shadow of a rail reaches
SEAM = 0.55  # the stitched line runs this far inside the edge
LEDGE = 0.12  # the body's upper side lies this far below the floor
OVERHANG = 0.22  # how far the body sticks out from under the rails


def build(plan):
    """Adds everything of a deck to its hole."""
    _collision(plan)
    runs = _rails(plan)
    floor = _felt(plan)
    _shadows(plan, floor)
    _seams(plan)
    _body(plan, runs)
    _pipes(plan)
    _felt_parts(plan)


# Collision ------------------------------------------------------------------------------------------------------------


def _collision(plan):
    deck, floor = plan.deck, plan.floor
    owner = plan.surface_of(floor.centres)
    for number in np.unique(owner):
        name = deck.surface if number < 0 else deck.patches[number].surface
        deck.hole.triangles(floor.vertices, floor.triangles[owner == number], name)
    for ring, kinds, heights in zip(plan.rings, plan.kinds, plan.heights):
        solid = np.column_stack([ring[:, 0], heights, ring[:, 1]])
        for kind in (OPEN, PIPE):
            for run, closed in stretches(kinds, [kind]):
                points = np.vstack([solid[run], solid[run[:1]]]) if closed else solid[run]
                away = outline.outward(ring[run], closed)
                away = np.vstack([away, away[:1]]) if closed else away
                out = np.column_stack([away[:, 0], np.zeros(len(away)), away[:, 1]])
                deep = rails.DROP if kind == OPEN else _drop(deck, ring[run[0]])
                deck.hole.triangles(*rails.strip(points, points - [0, deep, 0], out), "Wall")
    if plan.roof:
        # Something passes below: without an underside a ball could come up through the floor.
        below = surface.triangulate(plan.rings, plan.lines, [], deck.height, level=0.3, bend=40)
        deck.hole.triangles(below.vertices - [0, deck.thickness, 0], below.triangles[:, ::-1], "Wall")


def _drop(deck, point):
    """Length of the pipe whose mouth is nearest."""
    return min(deck.pipes, key=lambda pipe: pipe[0].distance(shapely.Point(point)))[1]


# Rails ----------------------------------------------------------------------------------------------------------------


def _rails(plan):
    """Builds the rails and returns their runs."""
    deck = plan.deck
    if not deck.rails:
        return []
    edges = shapely.multilinestrings([LineString(np.vstack([ring, ring[:1]])) for ring in plan.rings])
    built = []
    for ring, kinds, heights in zip(plan.rings, plan.kinds, plan.heights):
        solid = np.column_stack([ring[:, 0], heights, ring[:, 1]])
        for numbers, closed in stretches(kinds, [RAIL]):
            points = ring[numbers]
            away = outline.outward(points, closed)
            room = outline.free_width(points, away, edges, rails.WIDTH)
            ends, pegs = ("round", "round"), (True, True)
            if not closed:
                beyond = kinds[numbers[0] - 1], kinds[numbers[-1]]
                ends = tuple("flat" if kind == JOINT else "round" for kind in beyond)
                pegs = tuple(kind != JOINT or _own_joint(deck, points[i]) for kind, i in zip(beyond, (0, -1)))
            out = np.column_stack([away[:, 0], np.zeros(len(away)), away[:, 1]])
            run = rails.Run(solid[numbers], out, (0, 1, 0), _rail_heights(deck, points), room, closed, ends, pegs)
            rails.build(deck.hole, run, deck.rails)
            built.append(run)
    return built


def _own_joint(deck, point):
    """Of two rails that meet at a joint only the one that was there first gets the peg."""
    near = min(deck.joints, key=lambda j: min(np.linalg.norm(end - point) for end in j.ends))
    return near.first


def _rail_heights(deck, points):
    height = np.full(len(points), deck.rail_height)
    for lane in deck.lanes:
        if lane.route.tilts:
            along, side, away = lane.route.project(points)
            near = away < lane.route.width(along) / 2 + 0.6
            uphill = side * lane.route.tilt(along) > 0
            steep = np.clip(np.abs(lane.route.tilt(along)) / 15, 0, 1)
            height = np.maximum(height, np.where(near & uphill, deck.rail_height + 0.4 * steep, 0))
    for shape, wanted in deck.heights:
        away = shapely.distance(shapely.points(points), shape)
        height = height + (wanted - height) * np.clip(1 - away / 2.5, 0, 1)
    return height


# Felt -----------------------------------------------------------------------------------------------------------------


class Chart:
    """Coordinates across and along a lane or a green, for stripes and textures."""

    def __init__(self, deck, area):
        self.route = self.origin = None
        if area in deck.lanes:
            self.route, self.phase = area.route, area.offset
            return
        self.middle = np.array(area.shape.centroid.coords[0])
        self.reach = shapely.hausdorff_distance(area.shape, shapely.Point(self.middle)) + 1
        heading, self.origin, self.phase = area.heading, self.middle, 0.0
        if heading is None:
            heading = 0.0
            if deck.lanes:
                lane = min(deck.lanes, key=lambda other: other.shape.distance(area.shape.centroid))
                along = lane.route.project([self.middle])[0][0]
                self.origin, self.phase = lane.route.point(along), lane.offset + along
                heading = math.degrees(float(lane.route.heading(along)))
        self.forward, self.right = directions(math.radians(heading))

    def __call__(self, points):
        """(side, along) of each point."""
        if self.route is not None:
            along, side, _ = self.route.project(points)
            return np.column_stack([side, along + self.phase])
        offset = np.asarray(points) - self.origin
        return np.column_stack([offset @ self.right, offset @ self.forward + self.phase])

    def heading(self, along):
        """Direction of the stripes' chart at a distance, in radians."""
        if self.route is not None:
            return float(self.route.heading(along - self.phase))
        return math.atan2(*-self.forward)

    def stripes(self, reach=0.7):
        """Lines between the stripes."""
        if self.route is not None:
            first = math.floor(self.phase / STRIPE) + 1
            marks = np.arange(first * STRIPE - self.phase, self.route.length, STRIPE)
            return cross_lines(self.route, marks, reach)
        middle = (self.middle - self.origin) @ self.forward + self.phase
        first = math.ceil((middle - self.reach) / STRIPE)
        marks = np.arange(first * STRIPE, middle + self.reach, STRIPE)
        start = self.origin + self.right * ((self.middle - self.origin) @ self.right)
        return [
            LineString([start + self.forward * (m - self.phase) + self.right * side * self.reach for side in (-1, 1)])
            for m in marks
        ]


def _owners(deck, points):
    """Which shape of the deck each point belongs to: the last one drawn there, or the nearest."""
    spots = shapely.points(points)
    owner, best = np.zeros(len(points), int), np.full(len(points), np.inf)
    for i, area in enumerate(deck.areas):
        away = np.round(shapely.distance(spots, area.shape), 3)
        owner[away <= best] = i
        best = np.minimum(best, away)
    return owner


def _tiled(chart, points, faces):
    """Texture coordinates for the corners of each triangle, in studs. (m, 3, 2)"""
    corners = points[faces]
    flat = chart(corners.reshape(-1, 2)).reshape(-1, 3, 2)
    size = np.linalg.norm(corners - corners.mean(axis=1, keepdims=True), axis=2).max(axis=1)
    torn = np.ptp(flat[..., 1], axis=1) > 6 * size + 0.5
    if torn.any():  # the lane crosses itself here: lay the texture straight over the triangle
        middle = corners[torn].mean(axis=1)
        along = chart(middle)[:, 1]
        heading = chart.route.heading(along - chart.phase)
        forward, right = directions(heading)
        offset = corners[torn] - middle[:, None]
        flat[torn] = np.stack(
            [np.einsum("mkd,md->mk", offset, right), np.einsum("mkd,md->mk", offset, forward) + along[:, None]], -1
        )
    return flat


def _normals(height, points):
    reach = 0.04
    x, z = np.array([reach, 0]), np.array([0, reach])
    slope_x = (height(points + x) - height(points - x)) / (2 * reach)
    slope_z = (height(points + z) - height(points - z)) / (2 * reach)
    n = np.column_stack([-slope_x, np.ones(len(points)), -slope_z])
    return n / np.linalg.norm(n, axis=1, keepdims=True)


def _felt(plan):
    """The visible floor: stripes, patches of other ground, and the opening for the cup. Returns its triangles."""
    deck, hole = plan.deck, plan.deck.hole
    charts = [Chart(deck, area) for area in deck.areas]
    lines, covered = [], Polygon()
    for area, chart in reversed(list(zip(deck.areas, charts))):
        zone = outline.grow(area.shape, 0.5).difference(covered)
        if deck.stripes:
            lines += [line.intersection(zone) for line in chart.stripes()]
        edge = LineString() if area is deck.areas[0] else area.shape.simplify(0.02).boundary.difference(covered)
        lines.append(edge)
        covered = covered.union(area.shape)
    lines += [LineString(line) for line in plan.lines]
    shadow = _shadow_zone(plan)
    lines += [LineString(loop.coords) for loop in outline.loops(shadow)]
    cup = _cup_here(deck)
    if cup is not None:
        ring = circle_points(*cup, CUP, 28)
        guard = Polygon(circle_points(*cup, CUP + 0.12, 28))
        lines = [line.difference(guard) for line in lines]
        lines.append(LineString(np.vstack([ring, ring[:1]])))
    rings, lines = insert_ends(plan.rings, outline.clip_lines(plan.shape, lines))
    floor = surface.triangulate(rings, lines, plan.seeds, deck.height, bend=9.0, finest=0.8)

    centres = floor.centres
    faces = floor.triangles
    if cup is not None:
        keep = np.hypot(centres[:, 0] - cup[0], centres[:, 1] - cup[1]) > CUP * 0.98
        centres, faces = centres[keep], faces[keep]
    patch = plan.surface_of(centres)
    owner = _owners(deck, centres)
    felt_studs = look_info("turf")[0]
    for i, chart in enumerate(charts):
        mine = (owner == i) & (patch < 0)
        if not mine.any():
            continue
        flat = _tiled(chart, floor.points, faces[mine])
        light = np.floor((chart(centres[mine])[:, 1] + 1e-6) / STRIPE) % 2 == 1 if deck.stripes else np.zeros(mine.sum())
        for tone, color in enumerate(deck.felt):
            pick = light == tone
            if pick.any():
                mesh = _drape(deck, "turf", floor, faces[mine][pick], flat[pick] / felt_studs)
                hole.scenery(f"{deck.name}_felt", mesh, color=color)
    for number, spot in enumerate(deck.patches):
        mine = patch == number
        if mine.any():
            studs = look_info(spot.look)[0]
            tiles = floor.points[faces[mine]] / studs
            mesh = _drape(deck, spot.look, floor, faces[mine], tiles)
            hole.scenery(f"{deck.name}_{spot.surface.lower()}", mesh, color=spot.color)
    floor.triangles = faces
    _lips(plan)
    return floor


def _cup_here(deck):
    spot = deck.hole.cup_spot
    return spot[1:] if spot is not None and spot[0] is deck else None


def _drape(deck, look, floor, faces, uvs, lift=0.0):
    """A mesh of some of the floor's triangles; `uvs` has one pair for each corner of each triangle."""
    corners = np.column_stack([faces.reshape(-1), np.round(uvs.reshape(-1, 2), 5)])
    used, numbers = np.unique(corners, axis=0, return_inverse=True)
    which = used[:, 0].astype(int)
    vertices = floor.vertices[which] + [0, lift, 0]
    normals = _normals(deck.height, floor.points[which])
    return Mesh(look, vertices, numbers.reshape(-1, 3), normals, used[:, 1:])


def _lips(plan):
    """Where there is no rail the felt has a visible, slightly round edge."""
    deck = plan.deck
    for ring, kinds, heights in zip(plan.rings, plan.kinds, plan.heights):
        for numbers, closed in stretches(kinds, [OPEN]):
            order = numbers + numbers[:1] if closed else numbers
            away = outline.outward(ring[numbers], closed)
            away = np.vstack([away, away[:1]]) if closed else away
            foot = np.column_stack([ring[order, 0], heights[order], ring[order, 1]])
            out = np.column_stack([away[:, 0], np.zeros(len(away)), away[:, 1]])
            steps = [(0.0, 0.0, 0.15), (0.05, -0.03, 0.8), (0.06, -0.12, 1.0), (0.04, -0.25, 1.0)]
            mesh = _sweep("turf", foot, out, [(x, y) for x, y, _ in steps], normals=[
                (n, 1.2 - n) for _, _, n in steps
            ])
            deck.hole.scenery(f"{deck.name}_felt", mesh, color=deck.felt[0])


def _sweep(look, foot, out, profile, normals=None, colors=None):
    """A band along a line: `profile` lists (outwards, up) from its first edge to the last, the front on its left."""
    profile = np.asarray(profile, float)
    count, wide = len(foot), len(profile)
    up = np.array([0.0, 1.0, 0.0])
    vertices = foot[:, None] + out[:, None] * profile[None, :, :1] + up * profile[None, :, 1:]
    if normals is None:
        steps = np.diff(profile, axis=0)
        sides = np.column_stack([-steps[:, 1], steps[:, 0]])
        sides /= np.maximum(np.linalg.norm(sides, axis=1, keepdims=True), 1e-9)
        normals = np.vstack([sides[:1], (sides[:-1] + sides[1:]) / 2, sides[-1:]])
    normals = np.asarray(normals, float)
    units = out / np.linalg.norm(out, axis=1, keepdims=True)
    directions_ = units[:, None] * normals[None, :, :1] + up * normals[None, :, 1:]
    directions_ /= np.maximum(np.linalg.norm(directions_, axis=2, keepdims=True), 1e-9)
    row, column = np.meshgrid(np.arange(count - 1), np.arange(wide - 1), indexing="ij")
    p = (row * wide + column).ravel()
    faces = np.concatenate([np.column_stack([p, p + 1, p + wide + 1]), np.column_stack([p, p + wide + 1, p + wide])])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(foot, axis=0), axis=1))])
    around = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(profile, axis=0), axis=1))])
    studs = look_info(look)[0]
    # The grain of wood runs along the band.
    uvs = np.stack(np.meshgrid(along, around, indexing="ij"), -1).reshape(-1, 2)[:, ::-1] / studs if studs else None
    if colors is not None:
        colors = np.tile(np.column_stack([colors, np.ones(wide)]), (count, 1))
    mesh = Mesh(look, vertices.reshape(-1, 3), faces, directions_.reshape(-1, 3), uvs, colors)
    a, b, c = (mesh.vertices[mesh.faces[:, i]] for i in range(3))
    front = np.einsum("ij,ij->i", np.cross(b - a, c - a), mesh.normals[mesh.faces].sum(axis=1))
    mesh.faces[front < 0] = mesh.faces[front < 0][:, ::-1]
    return mesh


# Shadows and seams ----------------------------------------------------------------------------------------------------


def _rail_lines(plan):
    lines = []
    for ring, kinds in zip(plan.rings, plan.kinds):
        for numbers, closed in stretches(kinds, [RAIL]):
            lines.append(LineString(ring[numbers + numbers[:1] if closed else numbers]))
    return lines


def _shadow_zone(plan):
    lines = _rail_lines(plan)
    return shapely.unary_union(lines).buffer(SHADOW, quad_segs=5) if lines else Polygon()


def _shadows(plan, floor):
    """A soft, dark band along the rails, made of the floor's own triangles so that it follows every hill."""
    lines = _rail_lines(plan)
    if not lines:
        return
    zone = shapely.unary_union(lines)
    shapely.prepare(zone)
    near = shapely.distance(shapely.points(floor.centres), zone) < SHADOW
    faces = floor.triangles[near]
    if not len(faces):
        return
    away = shapely.distance(shapely.points(floor.points), zone) / SHADOW
    uvs = np.column_stack([np.zeros(len(away)), np.clip(away, 0, 1)])[faces]
    mesh = _drape(plan.deck, "shade", floor, faces, uvs, lift=0.018)
    plan.deck.hole.scenery(f"{plan.deck.name}_shade", mesh)


def _seams(plan):
    """The stitches: a dashed line of thread just inside the edge, and around patches of other ground."""
    deck = plan.deck
    inner = outline.grow(plan.shape, -SEAM)
    lines = [LineString(loop.coords) for loop in outline.loops(inner)]
    for joint in deck.joints:
        lines = [line.difference(LineString(joint.ends).buffer(SEAM + 0.02)) for line in lines]
    for patch in deck.patches:
        around = outline.grow(patch.shape, 0.3).boundary
        lines.append(around.intersection(outline.grow(plan.shape, -SEAM - 0.35)))
    cup = _cup_here(deck)
    guard = [patch.shape.buffer(0.15) for patch in deck.patches]
    guard = shapely.unary_union([*guard, shapely.Point(cup).buffer(2.4)] if cup is not None else guard)
    dashes = []
    for line in lines:
        line = line.difference(guard)
        line = shapely.line_merge(line) if line.geom_type == "MultiLineString" else line
        for piece in getattr(line, "geoms", [line]):
            if piece.geom_type != "LineString" or piece.length < 0.8:
                continue
            count = max(1, round(piece.length / 0.95))
            pitch = piece.length / count
            start = (np.arange(count) + 0.22) * pitch
            ends = [shapely.line_interpolate_point(piece, start + t * pitch) for t in (0.0, 0.56)]
            dashes.append(np.stack([shapely.get_coordinates(e) for e in ends], axis=1))
    if dashes:
        deck.hole.scenery(f"{deck.name}_seam", _stitches(np.concatenate(dashes), deck.height, deck.thread))


def _stitches(dashes, height, color):
    """Small raised bars between pairs of points, (n, 2, 2)."""
    count = len(dashes)
    ends = np.empty((count, 2, 3))
    ends[..., 0], ends[..., 2] = dashes[..., 0], dashes[..., 1]
    ends[..., 1] = height(dashes.reshape(-1, 2)).reshape(count, 2)
    along = ends[:, 1] - ends[:, 0]
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, [0, 1, 0])
    # Half width, height and shortening of the foot and of the round top.
    rows = [(0.085, 0.0, 0.0), (0.07, 0.045, 0.03), (0.0, 0.07, 0.07)]
    vertices, normals = [], []
    for wide, tall, inset in rows:
        for sign in (-1, 1):
            for end, way in ((0, 1), (1, -1)):
                vertices.append(ends[:, end] + side * wide * sign + along * inset * way + [0, tall, 0])
                normals.append(side * sign * wide * 9 + np.array([0, 0.35 + tall * 9, 0]) - along * way * 0.3)
    vertices, normals = np.stack(vertices, 1), np.stack(normals, 1)
    normals /= np.linalg.norm(normals, axis=2, keepdims=True)
    # Numbers: row * 4 + side * 2 + end. The top row is a single edge; its two sides share places.
    quads = [(0, 4, 5, 1), (4, 8, 9, 5), (3, 7, 6, 2), (7, 11, 10, 6), (2, 6, 4, 0), (1, 5, 7, 3)]
    triangles = [t for a, b, c, d in quads for t in ((a, b, c), (a, c, d))] + [(6, 8, 4), (5, 9, 7)]
    faces = (np.array(triangles)[None] + np.arange(count)[:, None, None] * 12).reshape(-1, 3)
    low, high = shade(color, -0.1), shade(color, 0.02)
    colors = np.tile(np.vstack([np.tile(low, (4, 1)), np.tile(high, (8, 1))]), (count, 1))
    colors = np.column_stack([colors, np.ones(len(colors))])
    mesh = Mesh("painted", vertices.reshape(-1, 3), faces, normals.reshape(-1, 3), colors=colors)
    a, b, c = (mesh.vertices[mesh.faces[:, i]] for i in range(3))
    front = np.einsum("ij,ij->i", np.cross(b - a, c - a), mesh.normals[mesh.faces].sum(axis=1))
    mesh.faces[front < 0] = mesh.faces[front < 0][:, ::-1]
    return mesh


# Body -----------------------------------------------------------------------------------------------------------------


def _footprint(plan, runs):
    """What the body covers seen from above: the floor, the rails, and a small ledge around them."""
    deck = plan.deck
    shapes = [outline.grow(plan.shape, 0.02)]
    for run in runs:
        room = run.table[:, 10:11]
        foot = run.table[:, [0, 2]]
        out = run.table[:, [3, 5]]
        rim = foot + out * (room + OVERHANG)
        quads = [Polygon([foot[i], foot[i + 1], rim[i + 1], rim[i]]) for i in range(len(foot) - 1)]
        shapes += [q if q.is_valid else q.buffer(0) for q in quads]
        for end, kind in ((0, run.ends[0]), (-1, run.ends[1])):
            if not run.closed and kind == "round":
                middle = (foot[end] + rim[end]) / 2
                shapes.append(shapely.Point(middle).buffer(np.linalg.norm(rim[end] - foot[end]) / 2))
    joined = shapely.unary_union([s for s in shapes if not s.is_empty], grid_size=1e-4)
    joined = outline.grow(outline.grow(joined, 0.45), -0.45)
    for joint in deck.joints:
        joined = joined.difference(joint.beyond(0.0, 2.5))
    big = outline.polygons(joined)[0]
    return Polygon(big.exterior, [r for r in big.interiors if Polygon(r).area > 1.0])


def _edge_height(plan):
    """Height of the nearest place on the deck: the body stays level beside the floor, also in banked turns."""
    shape, deck = plan.shape, plan.deck
    rim = shape.boundary
    shapely.prepare(shape)

    def height(points):
        points = np.asarray(points, float).reshape(-1, 2)
        spots = shapely.points(points)
        outside = ~shapely.contains_xy(shape, points)
        nearest = points.copy()
        if outside.any():
            at = shapely.line_interpolate_point(rim, shapely.line_locate_point(rim, spots[outside])) \
                if rim.geom_type == "LineString" else shapely.get_point(
                    shapely.shortest_line(spots[outside], rim), 1)
            nearest[outside] = shapely.get_coordinates(at)
        return deck.height(nearest)

    return height


def _body(plan, runs):
    deck = plan.deck
    look, tint, color, material = deck.body
    shape = _footprint(plan, runs)
    height = _edge_height(plan)
    thick = deck.thickness
    # Distance inwards from the edge and depth below the floor, from the ledge down to the underside.
    curve = [(0.14, -LEDGE), (0.04, -LEDGE - 0.04), (0.0, -LEDGE - 0.14)]
    low = 0.32
    curve += [(low * (1 - math.cos(a)), -thick + low * (1 - math.sin(a))) for a in np.radians([0, 30, 60, 90])]
    tops, bottoms = [], []
    meshes = []
    joints = shapely.multilinestrings([joint.ends for joint in deck.joints]) if deck.joints else None
    for loop in outline.loops(shape):
        line = DenseLine(np.array(loop.coords), closed=True)
        at = outline.pick_points(line, height=height, turn=11, sag=0.05, level=0.05, gap=0.2)
        points = surface.rounded(line.point(at))
        if len(points) < 3:
            continue
        out = outline.outward(points)
        level = height(points)
        around = np.append(np.arange(len(points)), 0)
        foot = np.column_stack([points[:, 0], level, points[:, 1]])[around]
        away = np.column_stack([out[:, 0], np.zeros(len(out)), out[:, 1]])[around]
        meshes.append(_sweep(look, foot, away, [(-inset, y) for inset, y in curve]))
        tops.append(points - out * curve[0][0])
        bottoms.append(points - out * low)
    hidden = outline.grow(plan.shape, -0.3)
    cover = Polygon(tops[0], tops[1:]).buffer(0).difference(hidden)
    for piece in outline.polygons(cover):
        meshes.append(_plate(look, piece, height, -LEDGE, up=True))
    under = Polygon(bottoms[0], bottoms[1:])
    meshes.append(_plate(look, under if under.is_valid else under.buffer(0), height, -thick, up=False))
    parts = _body_parts(plan, shape, height, Paint(color, material), joints)
    for i, mesh in enumerate(meshes):
        deck.hole.scenery(f"{deck.name}_body", mesh, color=tint, parts=parts if i == 0 else ())


def _plate(look, shape, height, offset, up):
    """A flat cover that follows the floor, its front up or down."""
    if shape.geom_type != "Polygon":
        shape = outline.polygons(shape)[0]
    loops = [np.array(loop.coords)[:-1] for loop in (shape.exterior, *shape.interiors)]
    sheet = surface.triangulate(loops, [], [], height, level=0.12, bend=25, finest=1.5)
    normals = _normals(height, sheet.points) * (1 if up else -1)
    faces = sheet.triangles if up else sheet.triangles[:, ::-1]
    return Mesh(look, sheet.vertices + [0, offset, 0], faces, normals, sheet.points / look_info(look)[0])


def _body_parts(plan, shape, height, paint, joints):
    """Blocks along the edge of the body; the middle is hidden under the felt."""
    parts = []
    for loop in outline.loops(shape):
        line = DenseLine(np.array(loop.coords), closed=True)
        at = outline.pick_points(line, height=height, turn=22, sag=0.18, level=0.12, gap=0.8)
        points = line.point(at)
        solid = np.column_stack([points[:, 0], height(points), points[:, 1]])
        for i in range(len(points)):
            a, b = solid[i], solid[(i + 1) % len(points)]
            if np.linalg.norm(b - a) < 0.3:
                continue
            middle = shapely.Point((a + b)[[0, 2]] / 2)
            if joints is not None and joints.distance(middle) < 0.05:
                continue
            along = (b - a)[[0, 2]] / np.linalg.norm((b - a)[[0, 2]])
            out = np.array([along[1], 0.0, -along[0]])
            lift = 0.01 * (i % 3)
            parts.append(
                surface.beam_part(
                    a, b, out, (0, 1, 0), (-1.8, 0.0), (-plan.deck.thickness, -LEDGE - lift), paint
                )
            )
    return parts


def _pipes(plan):
    """The visible pipe under each hole of a funnel."""
    deck = plan.deck
    for mouth, drop in deck.pipes:
        x, z = mouth.centroid.coords[0]
        radius = math.sqrt(mouth.area / math.pi)
        top = float(deck.height([(x + radius, z)])[0])
        wall = 0.3
        profile = [(radius, -drop), (radius, -0.02), (radius + wall, -0.02), (radius + wall, 0.5 - drop)]
        profile += [(radius + wall + 0.2, 0.4 - drop), (radius + wall + 0.2, -drop), (radius, -drop)]
        color = deck.felt[1]
        mesh = rails.tinted(forms.lathe(profile, bevel=0.07, segments=28), shade(color, 0.12), dark=0.25)
        mesh.vertices = mesh.vertices + [x, top, z]
        parts, count = [], 10
        for k in range(count):
            a = 2 * math.pi * k / count
            out = np.array([math.cos(a), 0, math.sin(a)])
            side = np.array([-out[2], 0, out[0]])
            half = (radius + wall) * math.tan(math.pi / count)
            foot = np.array([x, top, z]) + out * radius
            parts.append(
                surface.beam_part(
                    foot - side * half, foot + side * half, out, (0, 1, 0), (0, wall), (-drop, -0.05),
                    Paint("4E9A3B" if deck.name == "" else rails.hex_of(shade(color, 0.05)), "SmoothPlastic"),
                )
            )
        deck.hole.scenery(f"{deck.name}_pipe", mesh, parts=parts)


# Part version of the floor --------------------------------------------------------------------------------------------

SLAB = 0.45  # thickness of the floor's parts
ROUGHLY = 0.08  # how far a part may be off the real floor


def _felt_parts(plan):
    """Blocks and wedges: one stripe after the other, each as big as it can be."""
    deck = plan.deck
    name = f"{deck.name}_felt"
    base = _simple_outline(plan)
    for patch in deck.patches:
        color, material = patch.paint
        deck.hole.scenery(name, parts=_patch_parts(deck, patch.shape, base, Paint(color, material)))
    cup = _cup_here(deck)
    if cup is not None:
        base = base.difference(Polygon(circle_points(*cup, CUP * 1.03, 10)))
    material = "Grass" if deck.surface == "Turf" else look_info(GROUNDS[deck.surface][0])[1]
    for area in reversed(deck.areas):
        # Where two shapes meet only decides which way the stripes run, so a rough line will do.
        zone = base if area is deck.areas[0] else base.intersection(area.shape.simplify(0.5))
        base = base.difference(zone)
        chart = Chart(deck, area)
        for piece in outline.polygons(zone):
            for tile in _split(piece, chart.stripes(reach=1.3)):
                along = chart([tile.representative_point().coords[0]])[0, 1]
                tone = int(np.floor(along / STRIPE)) % 2 if deck.stripes else 0
                paint = Paint(deck.felt[tone], material)
                deck.hole.scenery(name, parts=_tiles(deck.height, tile, chart.heading(along), paint))


def _simple_outline(plan):
    """The floor's edge with as few corners as possible: under a rail nobody sees where exactly it ends."""
    loops = []
    for ring, kinds in zip(plan.rings, plan.kinds):
        away = outline.outward(ring)
        runs = [(r, c, True) for r, c in stretches(kinds, [RAIL])] + [
            (r, c, False) for r, c in stretches(kinds, [OPEN, JOINT, PIPE])
        ]
        points = []
        for numbers, closed, hidden in sorted(runs):
            line = ring[numbers]
            if hidden:
                under = outline.outward(line, closed) if not closed else away[numbers]
                line = line + under * 0.5
            if closed:
                line = np.vstack([line, line[:1]])
            line = np.array(LineString(line).simplify(0.4 if hidden else 0.04).coords)
            points.extend(line[:-1] if closed else line)
        loops.append(points)
    shape = Polygon(loops[0]).buffer(0)
    for loop in loops[1:]:
        shape = shape.difference(Polygon(loop).buffer(0)) if len(loop) > 2 else shape
    return shape


def _patch_parts(deck, shape, base, paint):
    """Other ground lies on top of the felt as a thin sheet."""
    lift = 0.03
    x, z = shape.centroid.coords[0]
    radius = math.sqrt(shape.area / math.pi)
    around = deck.height(circle_points(x, z, radius * 0.95, 8) + 0.0)
    full = shapely.minimum_bounding_circle(shape).area
    if shape.area > 0.99 * full and base.contains(shape) and np.ptp(around) < 0.02:
        # The bunker's floor is lower, but its sand is heaped up to the felt.
        top = float(np.mean(deck.height(circle_points(x, z, radius * 1.02, 8)))) + lift
        return [Part(CYLINDER, (x, top - 0.1, z, 0, 0, 90), (0.2, 2 * radius, 2 * radius), paint)]
    depth = max((p.depth for p in deck.patches if p.shape is shape), default=0.0)
    found = shape.simplify(0.12).intersection(base)
    return [
        part
        for piece in outline.polygons(found)
        for part in _tiles(lambda q: deck.height(q) + depth + lift, piece, 0.0, paint, 0.2)
    ]


def _split(polygon, lines):
    """Cuts a polygon along lines."""
    lines = [line for line in lines if line.intersects(polygon)]
    if not lines:
        return [polygon]
    edges = shapely.unary_union([polygon.boundary, *lines])
    pieces = shapely.get_parts(shapely.polygonize([*getattr(edges, "geoms", [edges])]))
    return [p for p in pieces if p.area > 0.05 and polygon.contains(p.representative_point())]


def _plane(height, piece):
    """The plane that fits the floor under a polygon best, and how far it is off."""
    points = np.array(piece.exterior.coords)[:-1]
    inside = points * 0.5 + np.array(piece.centroid.coords[0]) * 0.5
    probe = np.vstack([points, (points + np.roll(points, 1, 0)) / 2, inside, [piece.centroid.coords[0]]])
    y = height(probe)
    matrix = np.column_stack([probe, np.ones(len(probe))])
    fit = np.linalg.lstsq(matrix, y, rcond=None)[0]
    middle = np.abs(matrix @ fit - y)
    return fit, float(middle.max())


def _tiles(height, shape, heading, paint, thick=SLAB, depth=0):
    """Plates for a piece of floor. Where it is not flat enough it is cut in half, the way that helps more."""
    parts = []
    for piece in outline.polygons(shape):
        if piece.area < 0.05:
            continue
        fit, error = _plane(height, piece)
        if piece.interiors:
            spots = [Polygon(ring).centroid.coords[0] for ring in piece.interiors]
            for half in _split(piece, [_cut_line(np.array(spot), heading) for spot in spots]):
                parts += _tiles(height, half, heading, paint, thick, depth)
        elif error < ROUGHLY or depth >= 4 or piece.area < 1.2:
            parts += surface.plate_parts(piece, float(heading), lambda p: p @ fit[:2] + fit[2], thick, paint)
        else:
            middle = np.array(piece.centroid.coords[0])
            ways = [_split(piece, [_cut_line(middle, heading + turn)]) for turn in (0, math.pi / 2)]
            best = min(ways, key=lambda halves: max(_plane(height, half)[1] for half in halves))
            for half in best:
                parts += _tiles(height, half, heading, paint, thick, depth + 1)
    return parts


def _cut_line(middle, heading):
    """A line across the direction of the lane."""
    _, right = directions(heading)
    return LineString([middle - right * 200, middle + right * 200])
