"""Routes on the ground: straight pieces and true arcs, with a height, a width and a sideways tilt at every distance.

Headings are in degrees and work like the ry of a frame: 0 looks towards -Z, positive numbers turn left (90 looks
towards -X). Distances are measured along the middle of the route, `side` to the right of the walking direction.
"""

import math

import numpy as np

from . import frames

# Arcs are drawn with points this many degrees apart; everything that needs fewer points picks from them.
ARC_STEP = 2.0


def directions(heading):
    """Unit vectors (forward, right) in the X/Z plane for headings in radians."""
    s, c = np.sin(heading), np.cos(heading)
    return np.stack([-s, -c], axis=-1), np.stack([c, -s], axis=-1)


def heading_of(dx, dz):
    """Heading in degrees of a direction on the ground."""
    return math.degrees(math.atan2(-dx, -dz))


def smooth(t):
    """0 to 1 with soft ends."""
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Keys:
    """A number that changes softly between the distances it is given at."""

    def __init__(self, value):
        self.at, self.values = [0.0], [float(value)]

    def add(self, distance, value):
        self.at.append(max(float(distance), self.at[-1]))
        self.values.append(float(value))

    def __call__(self, distance):
        at, values = np.array(self.at), np.array(self.values)
        distance = np.asarray(distance, float)
        if len(at) == 1:
            return np.full(distance.shape, values[0])
        i = np.clip(np.searchsorted(at, distance, side="right") - 1, 0, len(at) - 2)
        t = smooth((distance - at[i]) / np.maximum(at[i + 1] - at[i], 1e-9))
        return values[i] + (values[i + 1] - values[i]) * t


class HeightProfile:
    """Height along a route from heights at given distances.

    Level stretches stay exactly level and the ends are always level: the soft changes of slope (each `blend` studs
    long) happen inside the sloping stretches, which get a little steeper in the middle to make up for it.
    """

    def __init__(self, nodes, blend):
        nodes = [n for i, n in enumerate(nodes) if i == 0 or n[0] - nodes[i - 1][0] > 1e-6]
        at = np.array([n[0] for n in nodes])
        y = np.array([n[1] for n in nodes])
        lengths, rises = np.diff(at), np.diff(y)
        sloped = np.abs(rises) > 1e-9
        count = len(lengths)

        # How much of each sloping stretch is used up by the blend at its start and end.
        head, tail, between = np.zeros(count), np.zeros(count), np.zeros(count + 1)
        for j in range(count):
            if not sloped[j]:
                continue
            for side, neighbour in ((0, j - 1), (1, j + 1)):
                if 0 <= neighbour < count and sloped[neighbour]:
                    between[j + side] = min(blend / 2, lengths[j] / 2, lengths[neighbour] / 2)
                elif side == 0:
                    head[j] = min(blend, lengths[j] / 2)
                else:
                    tail[j] = min(blend, lengths[j] / 2)
        slopes = np.where(sloped, rises / np.maximum(lengths - (head + tail) / 2, 1e-9), 0.0)

        # The slope is a chain of straight lines between these knots, the height its exact integral.
        knots = [(at[0], 0.0)]
        for j in range(count):
            if sloped[j]:
                knots.append((at[j] + head[j] + between[j], slopes[j]))
                knots.append((at[j + 1] - tail[j] - between[j + 1], slopes[j]))
            if not (sloped[j] and j + 1 < count and sloped[j + 1]):
                knots.append((at[j + 1], 0.0))
        self.knots = np.array(knots)
        self.start = y[0]
        s, g = self.knots[:, 0], self.knots[:, 1]
        self.heights = y[0] + np.concatenate([[0.0], np.cumsum((g[1:] + g[:-1]) / 2 * np.diff(s))])

    def _locate(self, distance):
        s = self.knots[:, 0]
        distance = np.clip(np.asarray(distance, float), s[0], s[-1])
        i = np.clip(np.searchsorted(s, distance, side="right") - 1, 0, max(len(s) - 2, 0))
        return i, distance - s[i]

    def slope(self, distance):
        if len(self.knots) < 2:
            return np.zeros(np.shape(distance))
        i, d = self._locate(distance)
        s, g = self.knots[:, 0], self.knots[:, 1]
        return g[i] + (g[i + 1] - g[i]) * d / np.maximum(s[i + 1] - s[i], 1e-9)

    def __call__(self, distance):
        if len(self.knots) < 2:
            return np.full(np.shape(distance), self.start)
        i, d = self._locate(distance)
        s, g = self.knots[:, 0], self.knots[:, 1]
        bend = (g[i + 1] - g[i]) / np.maximum(s[i + 1] - s[i], 1e-9)
        return self.heights[i] + g[i] * d + bend * d * d / 2


class Route:
    """The middle line of a lane or track, built piece by piece."""

    def __init__(self, x, z, y=0.0, heading=0.0, width=8.0, blend=5.0):
        self.pieces = []  # start distance, length, curvature (radians per stud, positive = left), x, z, heading
        self.length = 0.0
        self.nodes = [(0.0, float(y))]
        self.blend = blend
        self.width = Keys(width)
        self.tilts = []  # start, end, degrees; positive lifts the right-hand side
        self.bumps = []  # (function of the distance, first, last distance it touches)
        self._x, self._z, self._heading = float(x), float(z), math.radians(heading)
        self._table = self._profile = self._tilt = None

    # Building ---------------------------------------------------------------------------------------------------------

    def advance(self, length, turn=0.0, rise=0.0, bank=0.0, width=None):
        """Goes on for `length` studs, turning `turn` degrees (positive = left) and climbing `rise`."""
        if length <= 1e-6:
            return
        curvature = math.radians(turn) / length
        self.pieces.append((self.length, length, curvature, self._x, self._z, self._heading))
        if bank:
            tilt = bank if turn >= 0 else -bank
            self.tilts.append((self.length, self.length + length, tilt))
        if width is not None:
            self.width.add(self.length, self.width.values[-1])
            self.width.add(self.length + length, width)
        self.length += length
        self.nodes.append((self.length, self.nodes[-1][1] + rise))
        self._table = self._profile = self._tilt = None
        (self._x, self._z), self._heading = self.point(self.length), self.heading(self.length)

    @property
    def end(self):
        """x, z and heading in degrees where the route stops."""
        return self._x, self._z, math.degrees(self._heading)

    # Reading ----------------------------------------------------------------------------------------------------------

    @property
    def table(self):
        if self._table is None:
            self._table = np.array(self.pieces)
        return self._table

    def _piece(self, distance):
        table = self.table
        i = np.clip(np.searchsorted(table[:, 0], distance, side="right") - 1, 0, len(table) - 1)
        return table[i], distance - table[i][..., 0]

    def heading(self, distance):
        """Heading in radians."""
        if not self.pieces:
            return np.full(np.shape(distance), self._heading)
        row, d = self._piece(np.asarray(distance, float))
        return row[..., 5] + row[..., 2] * np.clip(d, 0, row[..., 1])

    def point(self, distance):
        """Points on the ground, (..., 2). Beyond the ends the route goes on straight."""
        distance = np.asarray(distance, float)
        if not self.pieces:
            forward, _ = directions(self._heading)
            return np.array([self._x, self._z]) + distance[..., None] * forward
        row, d = self._piece(distance)
        length, k, x, z, h = (row[..., i] for i in range(1, 6))
        inside = np.clip(d, 0, length)
        straight = np.abs(k) < 1e-9
        k_safe = np.where(straight, 1.0, k)
        turned = h + k * inside
        x = x + np.where(straight, -np.sin(h) * inside, (np.cos(turned) - np.cos(h)) / k_safe)
        z = z + np.where(straight, -np.cos(h) * inside, -(np.sin(turned) - np.sin(h)) / k_safe)
        beyond = d - inside
        return np.stack([x - np.sin(turned) * beyond, z - np.cos(turned) * beyond], axis=-1)

    def curvature(self, distance):
        if not self.pieces:
            return np.zeros(np.shape(distance))
        return self._piece(np.asarray(distance, float))[0][..., 2]

    @property
    def profile(self):
        if self._profile is None:
            self._profile = HeightProfile(self.nodes, self.blend)
        return self._profile

    def height(self, distance):
        """Height of the middle line."""
        distance = np.clip(np.asarray(distance, float), 0, self.length)
        y = self.profile(distance)
        for bump, _, _ in self.bumps:
            y = y + bump(distance)
        return y

    def slope(self, distance):
        """Rise per stud of the middle line."""
        reach = 1e-3
        distance = np.asarray(distance, float)
        return (self.height(distance + reach) - self.height(distance - reach)) / (2 * reach)

    def tilt(self, distance):
        """Sideways tilt in degrees, positive when the right-hand side is higher."""
        if self._tilt is None:
            keys = Keys(0.0)
            for i, (start, stop, tilt) in enumerate(self.tilts):
                ease = min(6.0, (stop - start) * 0.4)
                before = self.tilts[i - 1] if i else None
                after = self.tilts[i + 1] if i + 1 < len(self.tilts) else None
                joined = before is not None and start - before[1] < 1e-6 and before[2] * tilt > 0
                keys.add(start, (before[2] + tilt) / 2 if joined else 0.0)
                keys.add(start + ease, tilt)
                keys.add(stop - ease, tilt)
                if after is None or after[0] - stop > 1e-6 or after[2] * tilt <= 0:
                    keys.add(stop, 0.0)
            self._tilt = keys
        return self._tilt(distance)

    def surface(self, distance, side):
        """Height of the lane's floor at a sideways offset."""
        return self.height(distance) + side * np.tan(np.radians(self.tilt(distance)))

    def project(self, points):
        """Nearest place on the route for each point (n, 2): distance along it, offset to the right, and how far away."""
        points = np.asarray(points, float).reshape(-1, 2)
        best = np.full(len(points), np.inf)
        along, side = np.zeros(len(points)), np.zeros(len(points))
        for start, length, k, x, z, h in self.pieces:
            if abs(k) < 1e-9:
                forward, _ = directions(h)
                d = np.clip((points - (x, z)) @ forward, 0, length)
            else:
                centre = np.array([x - math.cos(h) / k, z + math.sin(h) / k])
                v = points - centre
                sign = math.copysign(1.0, k)
                turned = np.arctan2(-sign * v[:, 1], sign * v[:, 0]) - h
                turned = np.mod(turned * sign, 2 * math.pi)
                sweep = abs(k) * length
                past = turned > sweep
                nearer_end = turned - sweep < 2 * math.pi - turned
                turned = np.where(past, np.where(nearer_end, sweep, 0.0), turned)
                d = turned / abs(k)
            foot = self.point(start + np.minimum(d, length * (1 - 1e-12)))
            offset = points - foot
            away = np.hypot(offset[:, 0], offset[:, 1])
            _, right = directions(h + k * d)
            closer = away < best - 1e-9
            best = np.where(closer, away, best)
            along = np.where(closer, start + d, along)
            side = np.where(closer, np.einsum("ij,ij->i", offset, np.broadcast_to(right, offset.shape)), side)
        return along, side, best

    def samples(self, step=ARC_STEP):
        """Distances that draw the route and its edges precisely: ends of pieces, arcs in small steps, width changes."""
        marks = [0.0, self.length]
        for start, length, k, *_ in self.pieces:
            n = max(1, math.ceil(math.degrees(abs(k)) * length / step))
            marks.extend(start + length * np.arange(n + 1) / n)
        keys = self.width
        for a, b, va, vb in zip(keys.at, keys.at[1:], keys.values, keys.values[1:]):
            if va != vb:
                marks.extend(np.linspace(a, b, max(2, math.ceil((b - a) / 0.5) + 1)))
        marks = np.unique(np.round(np.clip(marks, 0, self.length), 9))
        return marks[np.concatenate([[True], np.diff(marks) > 1e-6])]

    def stations(self, bend=5.0, sag=0.012, turn=6.5):
        """Distances where the floor needs a line of corners across the lane: everywhere it is not flat.

        Between two neighbours the slope changes by at most `bend` degrees and the floor differs from a straight line by
        at most `sag` studs. Level stretches need none.
        """
        marks = {0.0, self.length}
        marks.update(p[0] for p in self.pieces)
        marks.update(float(s) for s in self.profile.knots[:, 0])
        for start, stop, _ in self.tilts:
            ease = min(6.0, (stop - start) * 0.4)
            marks.update((start, start + ease, stop - ease, stop))
        for _, first, last in self.bumps:
            marks.update((first, (first + last) / 2, last))
        marks = np.array(sorted(m for m in marks if -1e-9 <= m <= self.length + 1e-9))
        marks = marks[np.concatenate([[True], np.diff(marks) > 0.05])]

        half = self.width(self.length / 2) / 2
        found = []
        for a, b in zip(marks, marks[1:]):
            s = np.linspace(a, b, max(9, math.ceil((b - a) / 0.2) + 1))
            y, tilt = self.height(s), self.tilt(s)
            level = np.ptp(y) < 1e-6 and np.ptp(tilt) < 1e-6 and abs(tilt[0]) < 1e-6
            if level:
                continue
            pitch = np.degrees(np.arctan(np.gradient(y, s)))
            edge = y + half * np.tan(np.radians(tilt))
            edge_pitch = np.degrees(np.arctan(np.gradient(edge, s)))
            arc = math.degrees(np.ptp(self.heading(s)))
            pieces = max(
                1,
                math.ceil(np.abs(np.diff(pitch)).sum() / bend - 0.05),
                math.ceil(np.abs(np.diff(edge_pitch)).sum() / bend - 0.05),
                math.ceil(arc / turn - 0.01),
            )
            curve = max(np.abs(np.gradient(np.tan(np.radians(p)), s)).max() for p in (pitch, edge_pitch))
            pieces = max(pieces, math.ceil((b - a) / math.sqrt(8 * sag / max(curve, 1e-9))))
            found.extend(a + (b - a) * np.arange(pieces + 1) / pieces)
        return np.unique(np.round(found, 6))


class Tip(tuple):
    """A frame at the end of a lane or track. Start another lane or track here and the two are joined."""

    def __new__(cls, frame, width, travelled=0.0):
        tip = super().__new__(cls, frame)
        tip.width, tip.travelled = width, travelled
        return tip


def pose(start, heading=None):
    """x, y (None when not given), z and heading of a start written as (x, z), (x, y, z) or a frame."""
    if len(start) == 2:
        return start[0], None, start[1], heading or 0.0
    if len(start) == 3:
        return (*start, heading or 0.0)
    back = frames.rotation(*start[3:6])[:, 2]
    return start[0], start[1], start[2], heading_of(-back[0], -back[2]) if heading is None else heading


class Walk:
    """A turtle that lays a route: go straight, turn left, turn right. Every step returns the walk itself."""

    def __init__(self, start, heading, width, blend, ground=0.0):
        x, y, z, heading = pose(start, heading)
        self.width = width
        self.route = Route(x, z, ground if y is None else y, heading, width, blend)
        self.offset = getattr(start, "travelled", 0.0)

    @property
    def length(self):
        return self.route.length

    def straight(self, length, rise=0.0, width=None):
        """Goes straight on, climbing `rise` studs on the way."""
        self.route.advance(length, rise=rise, width=width)
        self.width = width or self.width
        return self

    def turn(self, degrees, radius, rise=0.0, bank=0.0, width=None):
        """An arc: positive degrees turn left, negative right. `radius` is measured to the middle of the lane; `bank`
        lifts the outer edge by that many degrees."""
        widest = max(self.width, width or 0)
        if radius < widest / 2 + 0.5:
            raise ValueError(
                f"a turn with radius {radius:g} is too tight for a lane {widest:g} wide: "
                f"use a radius of at least {widest / 2 + 0.5:g}"
            )
        self.route.advance(math.radians(abs(degrees)) * radius, degrees, rise, bank, width)
        self.width = width or self.width
        return self

    def left(self, degrees, radius, rise=0.0, bank=0.0, width=None):
        return self.turn(abs(degrees), radius, rise, bank, width)

    def right(self, degrees, radius, rise=0.0, bank=0.0, width=None):
        return self.turn(-abs(degrees), radius, rise, bank, width)

    def widen(self, to, over=6.0):
        """Goes on straight for `over` studs while the lane changes its width."""
        return self.straight(over, width=to)

    def to(self, target, radius=None):
        """Leads to another lane's tip() or start(), or to a point: one arc, a straight, one arc. Heights are matched."""
        x, y, z, heading = pose(target)
        radius = radius or max(self.width / 2 + 2, 6)
        here = self.route.end
        if len(target) < 6:
            heading = heading_of(x - here[0], z - here[1])
        pieces = connection(here, (x, z, heading), radius)
        climb = 0.0 if y is None else y - self.route.nodes[-1][1]
        total = sum(length for length, _ in pieces)
        for length, turn in pieces:
            self.route.advance(length, turn, climb * length / total)
        return self

    def distance(self, at):
        """Distances may be counted from the end with negative numbers."""
        return at + self.length if at < 0 else at


def rounded_route(points, width, radius, blend):
    """A route through corner points (x, z) or (x, y, z); corners become arcs of the given radius."""
    points = [np.asarray(p, float) for p in points]
    flat = np.array([p[[0, -1]] for p in points])
    heights = [p[1] if len(p) == 3 else None for p in points]
    legs = np.diff(flat, axis=0)
    lengths = np.hypot(legs[:, 0], legs[:, 1])
    if len(points) < 2 or lengths.min() < 1e-6:
        raise ValueError("a path needs at least two different points")
    headings = np.array([math.degrees(math.atan2(-dx, -dz)) for dx, dz in legs])
    turns = (np.diff(headings) + 180) % 360 - 180
    radii = np.broadcast_to(np.asarray(radius, float), len(turns)) if len(turns) else np.zeros(0)

    trims = np.array([r * math.tan(math.radians(abs(t)) / 2) for r, t in zip(radii, turns)])
    for i, trim in enumerate(trims):
        before = lengths[i] - (trims[i - 1] if i else 0)
        after = lengths[i + 1] - (trims[i + 1] if i + 1 < len(trims) else 0)
        if trim > min(before, after) + 1e-6:
            x, z = flat[i + 1]
            fits = min(before, after) / math.tan(math.radians(abs(turns[i])) / 2)
            raise ValueError(
                f"the corner at ({x:g}, {z:g}) has no room for a radius of {radii[i]:g}: "
                f"use {max(fits, 0):.1f} or less, or move the points further apart"
            )

    widths = np.broadcast_to(np.asarray(width, float), len(points))
    route = Route(*flat[0], heights[0] or 0.0, headings[0], widths[0], blend)
    corner_at = [0.0]
    for i, length in enumerate(lengths):
        start = trims[i - 1] if i else 0.0
        stop = trims[i] if i < len(trims) else 0.0
        route.advance(length - start - stop)
        if i < len(turns) and abs(turns[i]) > 1e-6:
            arc = math.radians(abs(turns[i])) * radii[i]
            corner_at.append(route.length + arc / 2)
            route.advance(arc, turn=turns[i])
        else:
            corner_at.append(route.length)
    corner_at[-1] = route.length
    route.nodes = [(at, y) for at, y in zip(corner_at, heights) if y is not None] or [(0.0, 0.0)]
    if route.nodes[-1][0] < route.length:
        route.nodes.append((route.length, route.nodes[-1][1]))
    if route.nodes[0][0] > 0:
        route.nodes.insert(0, (0.0, route.nodes[0][1]))
    route.width = Keys(widths[0])
    for at, w in zip(corner_at[1:], widths[1:]):
        route.width.add(at, w)
    route._profile = None
    return route


def connection(start, target, radius):
    """Shortest way from one pose (x, z, heading) to another with one arc, a straight and one arc.

    Returns three pieces (length, turn in degrees).
    """
    (x0, z0, h0), (x1, z1, h1) = start, target
    a0, a1 = math.radians(h0), math.radians(h1)
    best = None
    for s0 in (1, -1):  # first arc: 1 = left, -1 = right
        for s1 in (1, -1):
            c0 = np.array([x0 - s0 * radius * math.cos(a0), z0 + s0 * radius * math.sin(a0)])
            c1 = np.array([x1 - s1 * radius * math.cos(a1), z1 + s1 * radius * math.sin(a1)])
            d = c1 - c0
            gap = math.hypot(*d)
            if gap < 1e-9 and s0 == s1:
                middle, straight = a0, 0.0
            else:
                line = math.atan2(-d[0], -d[1])
                if s0 == s1:
                    middle, straight = line, gap
                else:
                    if gap < 2 * radius:
                        continue
                    middle = line + s0 * math.asin(2 * radius / gap)
                    straight = math.sqrt(gap * gap - 4 * radius * radius)
            first = (s0 * (middle - a0)) % (2 * math.pi)
            last = (s1 * (a1 - middle)) % (2 * math.pi)
            first, last = (0.0 if v > 2 * math.pi - 1e-6 else v for v in (first, last))
            total = (first + last) * radius + straight
            if best is None or total < best[0] - 1e-9:
                pieces = [(first * radius, s0 * math.degrees(first)), (straight, 0.0)]
                pieces.append((last * radius, s1 * math.degrees(last)))
                best = (total, pieces)
    return [piece for piece in best[1] if piece[0] > 1e-6]
