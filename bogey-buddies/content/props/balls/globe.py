"""Sculpts and paints a ball: a sphere whose triangles follow the drawing on it.

Everything on a ball is described by functions of the direction from its middle: a "field" is negative inside a figure,
positive outside, and measured in radians (1 radian is half a stud on the surface). A Globe collects the lines of such
fields, puts corners along them and fills the rest evenly, so that a pattern has crisp edges with few triangles. Height
and colour are then two more functions.
"""

import math
from contextlib import contextmanager
from functools import lru_cache

import numpy as np
import shapely
import shapely.ops
from golfkit import forms, frames, shading
from golfkit.mesh import Mesh
from golfkit.shapes import orb, rod
from scipy.spatial import ConvexHull, cKDTree

R = 0.5


def unit(vectors):
    vectors = np.asarray(vectors, float)
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-12)


# Fields -----------------------------------------------------------------------------------------------------------


def away(d, centre):
    """Angle between directions and a centre."""
    return np.arccos(np.clip(d @ unit(centre), -1, 1))


def spots(d, centres, radii):
    """Round spots: distance to the nearest edge, and which spot that is."""
    off = np.arccos(np.clip(d @ unit(centres).T, -1, 1)) - np.broadcast_to(radii, len(centres))
    return off.min(axis=1), off.argmin(axis=1)


def latitude(d):
    return np.arcsin(np.clip(d[:, 1], -1, 1))


def longitude(d):
    return np.arctan2(d[:, 2], d[:, 0])


def ramp(value, start, end):
    """0 at `start`, 1 at `end`, soft at both."""
    share = np.clip((value - start) / (end - start), 0, 1)
    return share * share * (3 - 2 * share)


def paint(count, color):
    return np.tile(shading.rgb(color), (count, 1))


def mix(a, b, share):
    share = np.asarray(share, float)[:, None]
    return np.asarray(a) * (1 - share) + np.asarray(b) * share


def around_axis(axis, angle, count, start=0.0):
    """`count` directions in a circle, `angle` away from the axis."""
    side, front = _basis(axis)
    turns = start + np.arange(count) * 2 * math.pi / count
    return math.cos(angle) * unit(axis) + math.sin(angle) * (np.cos(turns)[:, None] * side + np.sin(turns)[:, None] * front)


def _basis(axis):
    axis = unit(axis)
    side = unit(np.cross([0, 1, 0] if abs(axis[1]) < 0.9 else [0, 0, -1], axis))
    return side, np.cross(axis, side)


class Stamp:
    """A flat drawing laid on the ball: `centre` is where its origin goes, `up` where its top points."""

    def __init__(self, centre, up=(0, 1, 0), size=1.0):
        self.centre = unit(centre)
        up = np.asarray(up, float)
        if abs(unit(up) @ self.centre) > 0.98:
            up = np.array([0, 0, -1.0]) if abs(self.centre[2]) < 0.9 else np.array([0, 1.0, 0])
        self.right = unit(np.cross(up, self.centre))
        self.up = np.cross(self.centre, self.right)
        self.size = size

    def flat(self, d):
        """(x, y) in the drawing; far corners of the ball are far away in it."""
        x, y = d @ self.right, d @ self.up
        reach = np.hypot(x, y)
        scale = away(d, self.centre) / np.maximum(reach, 1e-9) / self.size
        return np.column_stack([x * scale, y * scale])

    def out(self, points):
        """Directions of points (x, y) of the drawing."""
        points = np.atleast_2d(np.asarray(points, float)) * self.size
        angle = np.linalg.norm(points, axis=1)
        way = points / np.maximum(angle, 1e-9)[:, None]
        return np.cos(angle)[:, None] * self.centre + np.sin(angle)[:, None] * (way[:, :1] * self.right + way[:, 1:] * self.up)

    def inside(self, shape):
        """The field of a shapely shape, or of a list of corners."""
        shape = shape if isinstance(shape, shapely.Geometry) else shapely.Polygon(shape)
        shapely.prepare(shape)
        border = shape.boundary

        def field(d):
            points = shapely.points(self.flat(d))
            return np.where(shapely.contains(shape, points), -1, 1) * shapely.distance(border, points) * self.size

        return field

    def line(self, points, width, smooth=True):
        """The field of a brush stroke."""
        points = np.asarray(points, float)
        if smooth and len(points) > 2:
            points = forms.spline(np.column_stack([points, np.zeros(len(points))]))[:, :2]
        return self.inside(shapely.LineString(points).buffer(width / 2, quad_segs=4))


def either(*fields):
    return lambda d: np.min([field(d) for field in fields], axis=0)


# The ball ---------------------------------------------------------------------------------------------------------


@lru_cache(maxsize=4)
def _even(detail):
    """An evenly divided sphere: directions and triangles."""
    mesh = forms.ball(1.0, detail=detail)
    _, first, numbers = np.unique(np.round(mesh.vertices, 6), axis=0, return_index=True, return_inverse=True)
    return unit(mesh.vertices[first]), numbers.reshape(-1)[mesh.faces]


class Globe:
    """`gap` is the size of the triangles where nothing is drawn, in radians."""

    def __init__(self, gap=0.2):
        self.gap = gap
        self._points, self._chains = [], []
        self._faces = None

    def dots(self, directions):
        self._points.append(unit(np.atleast_2d(directions)))
        return self

    def line(self, field, *levels, step=0.12, tolerance=0.008):
        """Corners along the places where the field has these values (0 when none is given), at least one every
        `step`, and enough to stay within `tolerance` of the line."""
        d, faces = _even(26)
        values = field(d)
        for level in levels or (0.0,):
            for chain in _contours(d, faces, values - level, lambda q, level=level: field(q) - level):
                keep = _resampled(chain, step, tolerance)
                self._chains.append((chain, keep))
                self._points.append(chain[keep])
        return self

    def _corners(self):
        """All corners: lines first, then what fills the space between them."""
        kept = np.zeros((0, 3))
        for points in self._points:
            points = points[_thinned(points, self.gap * 0.1)]
            if len(kept):
                points = points[cKDTree(kept).query(points)[0] > self.gap * 0.12]
            kept = np.concatenate([kept, points])
        fill = _even(max(2, round(1.107 / self.gap)))[0]
        # Turned a little, so that no corner of the filling sits exactly on a line of a symmetrical pattern.
        fill = fill @ frames.rotation(11, 23, 7)
        if len(kept):
            fill = fill[cKDTree(kept).query(fill)[0] > self.gap * 0.62]
        return np.concatenate([kept, fill])

    def triangles(self):
        if self._faces is None:
            d = self._corners()
            chains = [(chain, list(keep)) for chain, keep in self._chains]
            for _ in range(7):  # a piece of a line that is no side of a triangle gets another corner in its middle
                faces, tree, fresh = _hull(d), cKDTree(d), []
                sides = {tuple(side) for i, j in ((0, 1), (1, 2), (2, 0)) for side in np.sort(faces[:, [i, j]], axis=1).tolist()}
                for number, (chain, keep) in enumerate(chains):
                    ends, longer = tree.query(chain[keep])[1], [keep[0]]
                    for i in range(1, len(keep)):
                        one, two = sorted((int(ends[i - 1]), int(ends[i])))
                        if one != two and (one, two) not in sides and keep[i] - keep[i - 1] > 1:
                            middle = (keep[i] + keep[i - 1]) // 2
                            longer.append(middle)
                            fresh.append(chain[middle])
                        longer.append(keep[i])
                    chains[number] = chain, longer
                if not fresh:
                    break
                fresh = np.array(fresh)
                fresh = fresh[_thinned(fresh, 0.014)]
                fresh = fresh[tree.query(fresh)[0] > 0.014]
                if not len(fresh):
                    break
                d = np.concatenate([d, fresh])
            self._d, self._faces = d, _hull(d)
        return self._d, self._faces

    def mesh(self, height=None, color="FFFFFF", where=None, crease=38, base=R):
        """The finished surface. `height` gives studs above the ball, `color` a colour for every direction, `where` is
        a field: only the part inside it is made. Edges sharper than `crease` degrees stay sharp."""
        d, faces = self.triangles()
        if where is not None:
            faces = faces[where(unit(d[faces].mean(axis=1))) < 0]
        lift = np.zeros(len(d)) if height is None else height(d)
        points = d * (base + lift)[:, None]
        flat = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
        normals = _soft_normals(faces, flat, crease)
        if callable(color):
            middles = unit(d[faces].mean(axis=1))
            tones = np.empty((len(faces), 3, 3))
            for corner in range(3):
                tones[:, corner] = color(unit(d[faces[:, corner]] * 0.6 + middles * 0.4))
            tones = _settled(faces, tones, len(d))
        else:
            tones = np.tile(shading.rgb(color), (len(faces), 3, 1))
        return welded(points[faces].reshape(-1, 3), normals.reshape(-1, 3), tones.reshape(-1, 3))


def welded(points, normals, tones):
    """A mesh from loose triangles; corners that agree in everything are shared."""
    keys = np.round(np.column_stack([points * 2e4, normals * 40, tones * 90])).astype(np.int64)
    _, first, numbers = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    colors = np.column_stack([np.clip(tones[first], 0, 1), np.ones(len(first))])
    return Mesh("painted", points[first], numbers.reshape(-1, 3), unit(normals[first]), None, colors)


def _hull(d):
    faces = ConvexHull(d).simplices
    a, b, c = d[faces[:, 0]], d[faces[:, 1]], d[faces[:, 2]]
    inward = np.einsum("ij,ij->i", np.cross(b - a, c - a), a) < 0
    faces[inward] = faces[inward][:, ::-1]
    return faces


def _roots(a, b, at_a, at_b, field):
    low, high, at_low = a, b, at_a
    share = at_a / (at_a - at_b)
    for _ in range(4):
        middle = unit(low * (1 - share)[:, None] + high * share[:, None])
        value = field(middle)
        same = value * at_low > 0
        low = np.where(same[:, None], middle, low)
        high = np.where(same[:, None], high, middle)
        at_low = np.where(same, value, at_low)
        share = np.full(len(a), 0.5)
    return middle


def _contours(d, faces, values, field):
    """Chains of directions along which the field is zero."""
    values = np.where(np.abs(values) < 1e-9, 1e-9, values)
    sides = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    pairs, numbers = np.unique(np.sort(sides, axis=1), axis=0, return_inverse=True)
    numbers = numbers.reshape(3, -1).T
    a, b = pairs.T
    crossed = (values[a] * values[b] < 0) & (np.abs(values[a] - values[b]) < 0.9)  # a jump is no line
    spots_ = np.full((len(pairs), 3), np.nan)
    if not crossed.any():
        return []
    spots_[crossed] = _roots(d[a[crossed]], d[b[crossed]], values[a[crossed]], values[b[crossed]], field)
    links = {}
    for row in numbers[crossed[numbers].sum(axis=1) == 2]:
        one, two = row[crossed[row]]
        links.setdefault(one, []).append(two)
        links.setdefault(two, []).append(one)
    chains = []
    ends = [n for n, near in links.items() if len(near) == 1]
    seen = set()
    for start in ends + list(links):
        if start in seen:
            continue
        chain, now = [start], start
        seen.add(start)
        while True:
            onward = [n for n in links[now] if n not in seen]
            if not onward:
                break
            now = onward[0]
            seen.add(now)
            chain.append(now)
        if len(chain) > 2 and chain[0] in links[now]:
            chain.append(chain[0])
        chains.append(spots_[chain])
    return chains


def _resampled(chain, step, tolerance):
    """Numbers of the corners that are enough: the bends of a chain, and at least one every `step`."""
    keep, work = {0, len(chain) - 1}, [(0, len(chain) - 1)]
    if len(chain) > 6 and np.allclose(chain[0], chain[-1]):
        third = len(chain) // 3
        keep |= {third, third * 2}
        work = [(0, third), (third, third * 2), (third * 2, len(chain) - 1)]
    while work:
        a, b = work.pop()
        if b - a < 2:
            continue
        way = chain[b] - chain[a]
        inner = chain[a + 1 : b] - chain[a]
        # The bend of the ball itself does not count, only bends along its surface.
        share = np.clip(inner @ way / max(way @ way, 1e-12), 0, 1)
        off = unit(chain[a] + share[:, None] * way) - chain[a + 1 : b]
        off = np.linalg.norm(off, axis=1)
        worst = int(np.argmax(off))
        if off[worst] > tolerance or np.linalg.norm(way) > step:
            middle = a + 1 + (worst if off[worst] > tolerance else (b - a - 1) // 2)
            keep.add(middle)
            work += [(a, middle), (middle, b)]
    return sorted(keep)


def _thinned(points, gap):
    """Numbers of points that keep at least `gap` from each other; earlier ones win."""
    keep = np.ones(len(points), bool)
    for a, b in sorted(cKDTree(points).query_pairs(gap)):
        if keep[a] and keep[b]:
            keep[b] = False
    return np.nonzero(keep)[0]


def _soft_normals(faces, flat, crease):
    """A normal for every corner of every triangle: the average of the neighbours that are not too different."""
    size = np.linalg.norm(flat, axis=1)
    flat = flat / np.maximum(size, 1e-12)[:, None]
    limit = math.cos(math.radians(crease))
    corner_faces = np.tile(np.arange(len(faces))[:, None], (1, 3)).reshape(-1)
    order = np.argsort(faces.reshape(-1), kind="stable")
    starts = np.searchsorted(faces.reshape(-1)[order], np.arange(faces.max() + 2))
    result = np.empty((len(faces) * 3, 3))
    weight = np.sqrt(np.maximum(size, 1e-9))
    for vertex in range(faces.max() + 1):
        here = order[starts[vertex] : starts[vertex + 1]]
        if len(here):
            near = corner_faces[here]
            agree = (flat[near] @ flat[near].T > limit) * weight[near]
            result[here] = agree @ flat[near]
    return unit(result).reshape(-1, 3, 3)


def _settled(faces, tones, count):
    """Gives corners that meet in one place the same colour, unless a line of the drawing runs through it."""
    flat, where = tones.reshape(-1, 3), faces.reshape(-1)
    for _ in range(2):
        number = np.maximum(np.bincount(where, minlength=count), 1)
        mean = np.stack([np.bincount(where, flat[:, i], count) for i in range(3)], axis=1) / number[:, None]
        far = np.zeros(count)
        np.maximum.at(far, where, np.abs(flat - mean[where]).max(axis=1))
        flat = np.where((far[where] < 0.07)[:, None], mean[where], flat)
    return flat.reshape(tones.shape)


# Things on the ball -----------------------------------------------------------------------------------------------


def frame_at(direction, up=(0, 1, 0), lift=0.0):
    """Place and angles for something that stands on the ball there: its Y points outwards, its front (-Z) to `up`."""
    stamp = Stamp(direction, up)
    turn = np.column_stack([stamp.right, stamp.centre, -stamp.up])
    return tuple(stamp.centre * (R + lift)), frames.angles(turn)


@contextmanager
def on(p, direction, up=(0, 1, 0), lift=0.0, turn=0.0, **style):
    at, rot = frame_at(direction, up, lift)
    with p.group(at=at, rot=rot, **style), p.group(rot=(0, turn, 0)):
        yield p


def put(p, mesh, parts=False, **style):
    """Adds a finished mesh to the prop; `parts` is what stands in for it."""
    p._add(mesh, [], [], (0, 0, 0), (0, 0, 0), p._styled({"parts": parts, **style}))


def arc(points, step=0.16, closed=False):
    """A smooth curve on the ball through these directions."""
    points = unit(points)
    if len(points) > 2:
        points = forms.spline(points, closed=closed, max_turn=16)
    ring = np.concatenate([points, points[:1]]) if closed else points
    line = [ring[0]]
    for a, b in zip(ring, ring[1:]):
        pieces = max(1, math.ceil(np.linalg.norm(b - a) / step))
        line += [unit(a + (b - a) * i / pieces) for i in range(1, pieces + 1)]
    return np.array(line[:-1] if closed else line)


def strand(path, radius, sides=6, ends=True, closed=False):
    """A string or wire with as few triangles as possible. `radius` is one number or one for every point."""
    path = np.asarray(path, float)
    count = len(path)
    radii = np.broadcast_to(np.asarray(radius, float), count)
    way = unit(np.roll(path, -1, axis=0) - np.roll(path, 1, axis=0)) if closed else unit(np.gradient(path, axis=0))
    side = np.cross(way[0], [0, 1, 0] if abs(way[0][1]) < 0.9 else [1, 0, 0])
    frame = []
    for one in way:  # carried along without twisting
        side = unit(side - one * (side @ one))
        frame.append(side)
    frame = np.array(frame)
    turns = np.linspace(0, 2 * math.pi, sides + 1)[:-1]
    if closed:  # share out what is missing when the ring meets its start
        off = math.atan2(np.cross(frame[-1], frame[0]) @ way[0], frame[-1] @ frame[0])
        turns = turns[None] + (off * np.arange(count) / count)[:, None]
    else:
        turns = np.tile(turns, (count, 1))
    rings = np.cos(turns)[..., None] * frame[:, None] + np.sin(turns)[..., None] * np.cross(way, frame)[:, None]
    points = (path[:, None] + rings * radii[:, None, None]).reshape(-1, 3)
    normals = rings.reshape(-1, 3)
    faces = []
    for i in range(count if closed else count - 1):
        n = (i + 1) % count
        for j in range(sides):
            k = (j + 1) % sides
            faces += [[i * sides + j, n * sides + j, i * sides + k], [i * sides + k, n * sides + j, n * sides + k]]
    if ends and not closed:
        for i, out in ((0, -1), (count - 1, 1)):
            points = np.concatenate([points, [path[i] + way[i] * out * radii[i] * 0.7]])
            normals = np.concatenate([normals, [way[i] * out]])
            faces += [[i * sides + j, i * sides + (j + 1) % sides, len(points) - 1] for j in range(sides)]
    return forms._build(points, faces, normals)


def cord(p, points, radius, lift=0.0, sides=6, closed=False, step=0.16, parts=False, **style):
    """A string that lies on the ball. `radius` may change along the way: one for every point of the finished curve."""
    line = arc(points, step, closed)
    mesh = strand(line * (R + lift), radius, sides, closed=closed)
    put(p, mesh, parts, **style)


def stitch(p, a, b, radius=0.016, lift=0.0, sides=5, parts=False, **style):
    """One stitch of thick thread from one direction to another; it dives into the ball at both ends."""
    a, b = unit(a), unit(b)
    middle = unit(a + b)
    low, high = R + lift - radius * 1.2, R + lift + radius * 0.6
    path = np.array([a * low, unit(a + middle * 0.8) * high, unit(b + middle * 0.8) * high, b * low])
    put(p, strand(path, radius, sides, ends=False), parts, **style)


def cross_stitch(p, direction, size, turn=45, radius=0.014, lift=0.0, up=(0, 1, 0), **style):
    stamp = Stamp(direction, up, size)
    for angle in (turn, turn + 90):
        way = np.array([math.cos(math.radians(angle)), math.sin(math.radians(angle))]) / 2
        stitch(p, stamp.out(way)[0], stamp.out(-way)[0], radius, lift + (0.004 if angle == turn else 0), **style)


def along(field, count, start=0.0):
    """`count` even places on the longest line of a field: directions, and the way the line runs there."""
    d, faces = _even(26)
    chain = max(_contours(d, faces, field(d), field), key=len)
    steps = np.linalg.norm(np.diff(chain, axis=0), axis=1)
    travelled = np.concatenate([[0], np.cumsum(steps)])
    closed = np.allclose(chain[0], chain[-1])
    wanted = (np.arange(count) + start) / (count if closed else count - 1) * travelled[-1]

    def place(distance):
        distance = distance % travelled[-1] if closed else np.clip(distance, 0, travelled[-1])
        return unit(np.stack([np.interp(distance, travelled, chain[:, i]) for i in range(3)], axis=1))

    here = place(wanted)
    return here, unit(place(wanted + 0.05) - place(wanted - 0.05))


def crossing(p, field, count, reach, radius=0.018, start=0.0, crooked=None, **style):
    """Stitches across a line, `reach` radians to both sides. `crooked` is the number of the one that went wrong."""
    places, ways = along(field, count, start)
    for number, (place, way) in enumerate(zip(places, ways)):
        side = np.cross(place, way)
        slant = way * reach * (0.75 if number == crooked else 0.12)
        stitch(p, place + side * reach + slant, place - side * reach - slant, radius, **style)


# Stand-ins made of plain parts ------------------------------------------------------------------------------------


def plain(p, *stands, **style):
    """What the ball looks like without its mesh. The style must be one that a mesh of the prop has too."""
    put(p, None, [one for stand in stands for one in (stand if isinstance(stand, list) else [stand])], **style)


def dome(direction, radius, color, proud=0.012, material=None, wide=1.0):
    """A spot, `radius` studs to each side: a flat egg that looks out of the ball. `wide` stretches it sideways."""
    edge = math.sqrt(R * R - radius * radius)
    at, rot = frame_at(direction, lift=edge - R)
    return orb((radius * wide, R + proud - edge, radius), at, rot, color=color, material=material)


def hoop(axis, half, color, proud=0.006, at=0.0, material=None):
    """A band around the ball: a disc that looks out all around."""
    radius = math.sqrt(max(R * R - max(abs(at) - half, 0) ** 2, 0)) + proud
    _, rot = frame_at(axis, (0, 0, -1) if abs(unit(axis)[1]) > 0.9 else (0, 1, 0))
    return rod(radius, half * 2, tuple(unit(axis) * at), rot, color=color, material=material)


# Small solids with few triangles ----------------------------------------------------------------------------------


def turned(
    p,
    profile,
    columns,
    color,
    radius=None,
    lift=None,
    twist=0.0,
    crease=35,
    at=(0, 0, 0),
    rot=(0, 0, 0),
    warp=None,
    smooth=False,
    parts=False,
    **style,
):
    """Something turned on a lathe whose fields have colours of their own: stripes, zigzags, panels.

    `profile` is a list of (radius, height). `color(row, column, half)` paints the two triangles of every field.
    `radius(row, turn)` is a factor and `lift(row, turn)` a height to add, `twist` turns every row on by that many columns. With
    `smooth` the colours belong to the rows of corners instead and flow into each other: `color(row, column)`.
    """
    rows = len(profile)
    points = []
    for i, (reach, high) in enumerate(profile):
        for j in range(columns):
            turn = 2 * math.pi * (j + twist * i) / columns
            r = reach * (radius(i, turn) if radius else 1)
            points.append((math.cos(turn) * r, high + (lift(i, turn) if lift else 0), math.sin(turn) * r))
    points = np.array(points)
    if warp:
        points = warp(points)
    faces, tones = [], []
    for i in range(rows - 1):
        for j in range(columns):
            k = (j + 1) % columns
            a, b, c, d = i * columns + j, i * columns + k, (i + 1) * columns + j, (i + 1) * columns + k
            for half, face in enumerate(((a, c, b), (b, c, d))):
                one, two, three = points[list(face)]
                if np.linalg.norm(np.cross(two - one, three - one)) > 1e-7:
                    faces.append(face)
                    if smooth:
                        tones.append([shading.rgb(color(corner // columns, corner % columns)) for corner in face])
                    else:
                        tones.append([shading.rgb(color(i, j, half) if callable(color) else color)] * 3)
    # Corners in the middle of the lathe are the same corner.
    _, first, same = np.unique(np.round(points, 6), axis=0, return_index=True, return_inverse=True)
    points, faces = points[first], same.reshape(-1)[np.array(faces)]
    flat = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    normals = _soft_normals(faces, flat, crease)
    mesh = welded(points[faces].reshape(-1, 3), normals.reshape(-1, 3), np.array(tones).reshape(-1, 3))
    p._add(mesh, [], [], at, rot, p._styled({"parts": parts, **style}))


def plate(p, outline, depth, at=(0, 0, 0), rot=(0, 0, 0), chamfer=0.25, warp=None, parts=False, **style):
    """A flat outline that lies on something, top up (drawn as seen from above, its top towards the front): cog wheels,
    stars, cards. It has no underside. `chamfer` is the share of the depth that the edge is sloped."""
    polygon = forms.as_polygon(outline)
    ring = np.array(polygon.exterior.coords)[:-1]
    inner = polygon.buffer(-depth * chamfer * 0.7, join_style="mitre")
    middle = np.array(polygon.centroid.coords[0])
    top = (
        np.array([shapely.ops.nearest_points(inner, shapely.Point(q))[0].coords[0] for q in ring])
        if not inner.is_empty
        else middle + (ring - middle) * 0.85
    )
    filled, triangles = forms._fill(polygon)
    index = [int(np.argmin(np.linalg.norm(ring - q, axis=1))) for q in filled]
    count = len(ring)
    heights = [0, depth * (1 - chamfer), depth]
    layers = np.concatenate(
        [np.column_stack([-q[:, 0], np.full(count, h), -q[:, 1]]) for q, h in zip((ring, ring, top), heights)]
    )
    faces = []
    for layer in range(2):
        for i in range(count):
            k = (i + 1) % count
            a, b, c, d = layer * count + i, layer * count + k, (layer + 1) * count + i, (layer + 1) * count + k
            faces += [(a, b, c), (b, d, c)]
    faces += [tuple(2 * count + index[v] for v in triangle) for triangle in triangles]
    faces = np.array(faces)
    flat = np.cross(layers[faces[:, 1]] - layers[faces[:, 0]], layers[faces[:, 2]] - layers[faces[:, 0]])
    normals = _soft_normals(faces, flat, 30)
    up = np.zeros(len(faces), bool)
    up[-len(triangles) :] = True
    wrong = up & (flat[:, 1] < 0)
    if (
        wrong.any()
        or (np.einsum("ij,ij->i", flat, layers[faces].mean(axis=1) - [-middle[0], depth / 2, -middle[1]]) < 0).mean() > 0.5
    ):
        faces[~up] = faces[~up][:, ::-1]
        faces[wrong] = faces[wrong][:, ::-1]
        flat = np.cross(layers[faces[:, 1]] - layers[faces[:, 0]], layers[faces[:, 2]] - layers[faces[:, 0]])
        normals = _soft_normals(faces, flat, 30)
    if warp:
        layers = warp(layers)
    points = layers[faces].reshape(-1, 3)
    mesh = forms._build(points, np.arange(len(points)).reshape(-1, 3), normals.reshape(-1, 3))
    p._add(mesh, [], [], at, rot, p._styled({"parts": parts, **style}))
