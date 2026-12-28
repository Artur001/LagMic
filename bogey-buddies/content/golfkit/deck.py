"""Decks: lanes, greens and everything flat enough to roll on, drawn as shapes on the ground plus hills.

A deck is one outline with one floor. Draw it with lanes, circles, rectangles and polygons that overlap: they melt into
one piece with rails all around. deckmesh.py turns the finished drawing into collision, meshes and parts.
"""

import math
from dataclasses import dataclass, field

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon
from shapely.geometry.polygon import orient

from . import frames, outline
from .lines import Tip, Walk, directions, pose, rounded_route, smooth
from .rails import STYLES

# Surface -> look, tint, how deep the ground lies below the lane, colour and Roblox material of the part version.
GROUNDS = {
    "Sand": ("sand", None, 0.15, "F2D49B", "Sand"),
    "Rough": ("rough", None, 0.0, None, "Grass"),
    "Mud": ("dirt", "8A6242", 0.1, "6E4B34", "Mud"),
    "Ice": ("ice", None, 0.0, "A9DDF5", "Ice"),
    "Wood": ("planks", "C98F4E", 0.0, "B5793E", "WoodPlanks"),
    "Stone": ("cobble", None, 0.0, "A39C92", "Cobblestone"),
    "Metal": ("panels", "C9D2F0", 0.0, "AEB8DA", "Metal"),
}
CUP_FLAT = 2.5  # studs around the cup that are always level
TEE_FLAT = 2.2
STRIPE = 4.0  # length of one stripe of the felt


@dataclass
class Feature:
    """Something that lifts or lowers the floor. `shape` is where it does so."""

    function: object  # (n, 2) points -> added height
    shape: object
    lines: list = field(default_factory=list)  # lines the triangles should follow
    seeds: object = ()  # extra corners for the triangles
    coarse: object = ()  # the same for the plain-parts version


@dataclass
class Area:
    """A circle, rectangle or polygon that belongs to a deck."""

    shape: object
    y: float | None = None  # None: takes the height of the lane next to it
    heading: float | None = None  # direction of the stripes; None: as the lane next to it
    blend: float = 4.0


@dataclass
class Patch:
    shape: object
    surface: str
    look: str
    color: str | None
    depth: float
    rim: float
    paint: tuple


@dataclass
class Joint:
    """A place where the rail is left out because something else goes on there."""

    x: float
    z: float
    y: float
    heading: float  # points away from the deck
    width: float
    first: bool = True  # False for the one of two decks that was added later

    @property
    def ends(self):
        """Left and right end of the line, seen in the direction away from the deck."""
        _, right = directions(math.radians(self.heading))
        middle = np.array([self.x, self.z])
        return middle - right * self.width / 2, middle + right * self.width / 2

    def beyond(self, from_, to, margin=0.0):
        """The rectangle that starts `from_` studs behind the line and goes on `to` studs."""
        forward, _ = directions(math.radians(self.heading))
        x, z = np.array([self.x, self.z]) + forward * (from_ + to) / 2
        return outline.rect(x, z, self.width + 2 * margin, to - from_, self.heading)


class Lane(Walk):
    """A lane laid like a train track: straight(), left(), right(), widen(). Distances count from its start; negative
    ones from its end. `side` is studs to the right of the middle."""

    def __init__(self, deck, start, heading, width, blend, ends):
        super().__init__(start, heading, width, blend, deck.y)
        self.deck, self.ends = deck, ends
        self._outline = None

    # Places on the lane -----------------------------------------------------------------------------------------------

    def xz(self, distance, side=0.0):
        """(x, z) of a place on the lane, for shapes: deck.circle(*lane.xz(-4), 8)."""
        s = self.distance(distance)
        _, right = directions(self.route.heading(s))
        x, z = self.route.point(s) + right * side
        return float(x), float(z)

    def heading(self, distance):
        """Direction of the lane in degrees, for shapes and turned props."""
        return math.degrees(float(self.route.heading(self.distance(distance))))

    def at(self, distance, side=0.0, up=0.0, turn=0.0, lying=False):
        """The frame of a place on the lane, for props and gadgets: it stands upright and faces along the lane, turned
        left by `turn` degrees. With lying=True it lies flat on a sloping floor (boosters, arrows)."""
        x, z = self.xz(distance, side)
        return self.deck.at(x, z, self.heading(distance) + turn, up, lying)

    def start(self):
        """The beginning of the lane, for something that should lead here: tube.to(lane.start())."""
        return self._tip(0.0, 180.0)

    def end(self):
        """The end of the lane, for something that goes on from here: track.tube(hole, lane.end())."""
        return self._tip(self.length, 0.0)

    def _tip(self, s, turn):
        x, z = self.route.point(s)
        heading = math.degrees(float(self.route.heading(s)))
        y = float(self.route.height(s))
        travelled = self.offset + s
        tip = Tip((float(x), y, float(z), 0.0, heading, 0.0), float(self.route.width(s)), travelled)
        tip.owner, tip.outward = self.deck, heading + turn
        return tip

    def tee(self, distance=3.0):
        """Puts the tee here, aiming along the lane."""
        self.deck.tee(*self.xz(distance), self.heading(distance))
        return self

    def cup(self, distance=-4.0, side=0.0, dish=0.0):
        self.deck.cup(*self.xz(distance, side), dish)
        return self

    def stretch(self, first, last, side=None):
        """The part of the lane between two distances, as a shape for deck.open(), deck.rail() and deck.patch().
        side="left" or "right" takes only that edge."""
        first, last = self.distance(first), self.distance(last)
        return self._band(first, last, *{None: (-1, 1), "left": (-1, -0.02), "right": (0.02, 1)}[side], reach=1.0)

    # Bumps across the whole lane --------------------------------------------------------------------------------------

    def hump(self, distance, length, height):
        """A soft hump (or dip, with a negative height) across the whole lane; `length` from foot to foot."""
        middle = self.distance(distance)

        def bump(s):
            t = np.clip(np.abs(np.asarray(s, float) - middle) / (length / 2), 0, 1)
            return height * (1 + np.cos(np.pi * t)) / 2

        self.route.bumps.append((bump, middle - length / 2, middle + length / 2))
        return self

    def waves(self, first, last, count, height):
        """`count` waves between two distances."""
        first, last = self.distance(first), self.distance(last)
        length = (last - first) / count
        for i in range(count):
            self.hump(first + (i + 0.5) * length, length, height)
        return self

    # Outline ----------------------------------------------------------------------------------------------------------

    def _band(self, first, last, low, high, reach=0.0):
        """The area between two distances and two sides (-1 left edge, 1 right edge)."""
        s = self.route.samples()
        s = np.concatenate([[first], s[(s > first + 1e-6) & (s < last - 1e-6)], [last]])
        half = self.route.width(s) / 2 + reach
        middle = self.route.point(s)
        _, right = directions(self.route.heading(s))
        a, b = middle + right * (half * low)[:, None], middle + right * (half * high)[:, None]
        # Piece by piece, because a lane may cross itself.
        quads = [Polygon([a[i], b[i], b[i + 1], a[i + 1]]) for i in range(len(s) - 1)]
        quads = [q if q.is_valid else q.buffer(0) for q in quads]
        return shapely.unary_union([orient(q) for q in quads if q.area > 1e-9], grid_size=1e-6)

    @property
    def shape(self):
        key = (self.length, tuple(self.route.width.values))
        if self._outline is None or self._outline[0] != key:
            shape = self._band(0.0, self.length, -1, 1)
            for s, rounded in ((0.0, self.ends[0]), (self.length, self.ends[1])):
                if rounded:
                    x, z = self.route.point(s)
                    shape |= outline.circle(x, z, float(self.route.width(s)) / 2 - 1e-3)
            self._outline = key, shape
        return self._outline[1]

    @property
    def narrowest(self):
        return min(self.route.width.values)


class Deck:
    def __init__(self, hole, name, y, look, rails, rail_height, surface, stripes, corner, blend, thickness):
        self.hole, self.name, self.y = hole, name, y
        self.felt, self.thread, self.body, self.rough = look.felt, look.thread, look.body, look.rough
        if rails is not None and rails not in STYLES:
            raise ValueError(f"there is no rail style {rails!r}; choose one of {', '.join(STYLES)}")
        self.rails = rails
        self.rail_height = rail_height or (STYLES[rails].height if rails else 0.0)
        self.surface, self.stripes = surface, stripes
        self.corner, self.blend, self.thickness = corner, blend, thickness
        self.areas, self.cuts, self.features = [], [], []
        self.patches, self.openings, self.heights, self.joints = [], [], [], []
        self.pipes = []  # holes in the floor the ball falls through: (circle, depth)
        self.flats = []  # x, z, radius that is level
        self.asked = []  # places whose height was used: x, z, height
        self.finished = None

    # Shapes -----------------------------------------------------------------------------------------------------------

    def lane(self, start=(0.0, 0.0), heading=None, width=8.0, ends="straight"):
        """Starts a lane at (x, z), at (x, y, z) or at the end() of another lane or track. ends="round" makes both ends
        half circles; ("straight", "round") sets them one by one."""
        self._still_open()
        ends = (ends, ends) if isinstance(ends, str) else tuple(ends)
        if not set(ends) <= {"straight", "round"}:
            raise ValueError(f"lane ends are 'straight' or 'round', not {ends}")
        if len(start) == 2 and self.areas:
            start = (start[0], float(self.height([start])[0]), start[1])
        lane = Lane(self, start, heading, width, self.blend, tuple(e == "round" for e in ends))
        self.areas.append(lane)
        if isinstance(start, Tip) and start.owner is not self:
            start.owner.join(start, width)
            self.joints.append(
                Joint(start[0], start[2], start[1], start.outward + 180, min(width, start.width), first=False)
            )
        return lane

    def path(self, points, width=8.0, radius=8.0, ends="straight"):
        """A lane through corner points (x, z) or (x, y, z); the corners become arcs of the given radius."""
        self._still_open()
        lane = self.lane(points[0], 0.0, width, ends)
        lane.route = rounded_route(points, width, radius, self.blend)
        lane.width = lane.route.width.values[-1]
        return lane

    def circle(self, x, z, radius, y=None, heading=None):
        """A round green. Without a height it lies level with the lane it touches. Returns the shape."""
        return self._area(outline.circle(x, z, radius), y, heading)

    def ellipse(self, x, z, width_radius, length_radius, heading=0.0, y=None):
        return self._area(outline.ellipse(x, z, width_radius, length_radius, heading), y, heading)

    def rect(self, x, z, width, length, heading=0.0, y=None):
        """A rectangle around its middle; `length` runs along the heading."""
        return self._area(outline.rect(x, z, width, length, heading), y, heading)

    def polygon(self, points, y=None, heading=None):
        return self._area(outline.polygon(points), y, heading)

    def blob(self, points, y=None, heading=None):
        """A soft shape through (x, z) points, for kidney-shaped greens."""
        return self._area(outline.blob(points), y, heading)

    def _area(self, shape, y, heading):
        self._still_open()
        self.areas.append(Area(shape, y, heading, self.blend))
        return shape

    def cut(self, shape):
        """Takes a shape out of the deck: an island in the lane, a bite out of its edge."""
        self._still_open()
        self.cuts.append(shape)
        return shape

    # Height -----------------------------------------------------------------------------------------------------------

    def hill(self, x, z, radius, height):
        """A round hill; a negative height makes a hollow. Easy to roll over up to height = radius / 6."""
        rings = np.arange(0.2, 1.01, 0.2)
        seeds = [(x, z)]
        for i, share in enumerate(rings):
            count = max(6, round(2 * math.pi * share * radius / max(0.2 * radius, 0.7)))
            a = 2 * math.pi * (np.arange(count) + 0.5 * (i % 2)) / count
            seeds.extend(np.column_stack([x + radius * share * np.cos(a), z + radius * share * np.sin(a)]))

        def lift(p):
            return height * _bell(np.hypot(p[:, 0] - x, p[:, 1] - z) / radius)

        coarse = _rings(x, z, (0.0, 0.36 * radius, 0.68 * radius, 0.99 * radius))
        self._feature(Feature(lift, outline.circle(x, z, radius), seeds=np.array(seeds), coarse=coarse))

    def bowl(self, x, z, radius, depth):
        """A round hollow that gathers balls at its middle."""
        self.hill(x, z, radius, -depth)

    def ridge(self, x0, z0, x1, z1, width, height):
        """A long hill between two points, `width` from foot to foot; negative heights make a valley."""
        line = LineString([(x0, z0), (x1, z1)])
        shapely.prepare(line)

        def lift(p):
            return height * _bell(shapely.distance(shapely.points(p), line) / (width / 2))

        self._feature(Feature(lift, line.buffer(width / 2), lines=[line]))

    def slope(self, heading, degrees, shape=None, about=None, blend=4.0):
        """Tilts the floor so that it climbs towards `heading`. `about` is the (x, z) that keeps its height (default:
        the middle of the shape). Without a shape the whole deck tilts. A resting ball starts to roll at 4 degrees."""
        forward, _ = directions(math.radians(heading))
        rise = math.tan(math.radians(degrees))
        if shape is None and about is None:
            raise ValueError("slope() needs a shape, or `about` when the whole deck should tilt")
        middle = np.array(about if about is not None else shape.centroid.coords[0])
        self._feature(Feature(self._inside(lambda p: (p - middle) @ forward * rise, shape, blend), shape))

    def terrace(self, x, z, heading, rise, over=3.0):
        """Everything beyond the line through (x, z) lies `rise` higher; the step is `over` studs long."""
        forward, right = directions(math.radians(heading))
        origin = np.array([x, z])

        def lift(p):
            return rise * smooth((p - origin) @ forward / over)

        lines = [
            LineString([origin + forward * over * t - right * 60, origin + forward * over * t + right * 60])
            for t in np.linspace(0, 1, 7)
        ]
        self._feature(Feature(lift, None, lines=lines))

    def waves(self, shape, heading, length, height):
        """Waves that run along `heading`, `length` from crest to crest, fading out at the edge of the shape."""
        forward, _ = directions(math.radians(heading))
        middle = np.array(shape.centroid.coords[0])

        def lift(p):
            return height / 2 * np.cos((p - middle) @ forward * 2 * math.pi / length)

        self._feature(Feature(self._inside(lift, shape, 3.0), shape))

    def raise_by(self, function, shape=None, blend=3.0):
        """Adds any height: function(x, z) gets arrays and returns studs. Only inside the shape, if there is one."""
        self._feature(Feature(self._inside(lambda p: function(p[:, 0], p[:, 1]), shape, blend), shape))

    @staticmethod
    def _inside(function, shape, blend):
        """Fades a height function out towards the edge of a shape."""
        if shape is None:
            return function
        edge = shape.boundary
        shapely.prepare(edge)
        shapely.prepare(shape)

        def faded(p):
            depth = np.where(shapely.contains_xy(shape, p), shapely.distance(shapely.points(p), edge), 0.0)
            return function(p) * smooth(depth / blend)

        return faded

    def _feature(self, feature):
        self._still_open()
        self.features.append(feature)

    # Ground and edges -------------------------------------------------------------------------------------------------

    def patch(self, shape, surface, depth=None, look=None, color=None, rim=0.9):
        """Different ground in a part of the deck: "Sand", "Rough", "Ice", "Mud", "Wood", "Stone", "Metal". Sand lies
        a little lower with a soft edge. Let the shape stick out over the rails to cover the whole width."""
        self._still_open()
        if surface not in GROUNDS:
            raise ValueError(f"no ground called {surface!r}; choose one of {', '.join(GROUNDS)}")
        usual, tint, sunk, paint, material = GROUNDS[surface]
        if surface == "Rough":
            tint = paint = self.rough
        depth = sunk if depth is None else depth
        self.patches.append(Patch(shape, surface, look or usual, color or tint, depth, rim, (color or paint, material)))
        return shape

    def open(self, shape):
        """Leaves out the rail wherever the deck's edge runs inside the shape. The ball can fall off there."""
        self._still_open()
        self.openings.append(shape)
        return shape

    def rail(self, shape, height):
        """Another rail height where the edge runs inside the shape, between 0.9 and 3."""
        self._still_open()
        if not 0.9 <= height <= 3:
            raise ValueError(f"rails are between 0.9 and 3 studs high, not {height:g}")
        self.heights.append((shape, height))
        return shape

    def funnel(self, x, z, radius, depth, hole=1.5, drop=6.0):
        """A coin funnel: a round bowl with a hole in the middle. The ball falls through a pipe of `drop` studs; build
        something below it to land on."""

        def lift(p):
            r = np.hypot(p[:, 0] - x, p[:, 1] - z)
            return -depth * np.clip((radius - r) / (radius - hole), 0, 1) ** 2

        a = np.radians(np.arange(0, 360, 12))
        seeds = [(x + r * np.cos(t), z + r * np.sin(t)) for r in np.linspace(hole + 0.7, radius, 7) for t in a]
        coarse = _rings(
            x, z, (hole + 0.02, hole + 0.3 * (radius - hole), hole + 0.62 * (radius - hole), radius * 0.99), 10
        )
        self._feature(Feature(lift, outline.circle(x, z, radius), seeds=np.array(seeds), coarse=coarse))
        mouth = outline.circle(x, z, hole)
        self.cuts.append(mouth)
        self.pipes.append((mouth, drop))

    def join(self, tip, width):
        """Something else starts or ends at this tip: no rail there."""
        self._still_open()
        self.joints.append(Joint(tip[0], tip[2], tip[1], tip.outward, min(width, tip.width)))

    # Tee and cup ------------------------------------------------------------------------------------------------------

    def tee(self, x, z, heading=0.0):
        """Where the ball starts, and the direction the camera looks at first. The floor there is made level."""
        self._still_open()
        self.flats.append((x, z, TEE_FLAT))
        self.hole.tee_spot = self, x, z, heading

    def cup(self, x, z, dish=0.0):
        """Where the ball has to go. The floor within 2.5 studs is made level; with dish=0.4 the ground further out
        rises by 0.4, so that near misses roll back."""
        self._still_open()
        if dish:

            def lift(p):
                return dish * (smooth((np.hypot(p[:, 0] - x, p[:, 1] - z) - CUP_FLAT) / 4.0) - 1.0)

            coarse = _rings(x, z, (CUP_FLAT, CUP_FLAT + 4))
            self._feature(Feature(lift, outline.circle(x, z, CUP_FLAT + 4), coarse=coarse))
        self.flats.append((x, z, CUP_FLAT))
        self.hole.cup_spot = self, x, z

    # Reading ----------------------------------------------------------------------------------------------------------

    @property
    def lanes(self):
        return [a for a in self.areas if isinstance(a, Lane) and a.length > 0]

    def height(self, points, without=(), patches=True):
        """Height of the floor at (x, z) points, with hills, bunkers and everything. The plain-parts version asks for the
        floor `without` some features and patches."""
        points = np.asarray(points, float).reshape(-1, 2)
        features = [f for f in self.features if not any(f is other for other in without)]
        y = self._level(points)
        for feature in features:
            y = y + feature.function(points)
        for x, z, radius in self.flats:
            here = np.array([[x, z]])
            level = self._level(here) + sum(f.function(here) for f in features)
            away = np.hypot(points[:, 0] - x, points[:, 1] - z)
            y = level + (y - level) * smooth((away - radius) / 2.5)
        for patch in self.patches if patches else ():
            if patch.depth:
                inside = shapely.contains_xy(patch.shape, points)
                depth = np.where(inside, shapely.distance(shapely.points(points), patch.shape.boundary), 0)
                y = y - patch.depth * smooth(depth / patch.rim)
        return y

    def _level(self, points):
        """Height of lanes and greens before hills."""
        lanes = self.lanes
        if lanes:
            total, weights = np.zeros(len(points)), np.zeros(len(points))
            for lane in lanes:
                along, side, away = lane.route.project(points)
                half = lane.route.width(along) / 2
                gap = np.maximum(away - half, 0)
                # Next to a lane its own height counts; between two lanes the floor leads from one to the other.
                weight = (0.5 / (gap**2 + 0.5)) ** 3
                total += weight * lane.route.surface(along, np.clip(side, -half - 1, half + 1))
                weights += weight
            y = total / weights
        else:
            y = np.full(len(points), float(self.y))
        for area in self.areas:
            if isinstance(area, Area) and area.y is not None:
                away = shapely.distance(shapely.points(points), area.shape)
                y = y + (area.y - y) * (1 - smooth(away / area.blend))
        return y

    def at(self, x, z, heading=0.0, up=0.0, lying=False):
        """The frame of a place on the floor. With lying=True it follows the slope."""
        reach = 0.05
        y, ahead, behind, right, left = self.height(
            [(x, z), (x, z - reach), (x, z + reach), (x + reach, z), (x - reach, z)]
        )
        self.asked.append((x, z, float(y)))
        normal = np.array([(left - right) / (2 * reach), 1.0, (ahead - behind) / (2 * reach)])
        normal = normal / np.linalg.norm(normal) if lying else np.array([0.0, 1.0, 0.0])
        forward, _ = directions(math.radians(heading))
        ahead = np.array([forward[0], 0.0, forward[1]])
        ahead = ahead - normal * (ahead @ normal)
        return frames.look_along(np.array([x, y, z]) + normal * up, ahead, normal)

    def _still_open(self):
        if self.finished is not None:
            raise RuntimeError(
                f"deck {self.name!r} is already built (by ground(), scatter() or finish()); draw all decks and tracks "
                "before you place things on the land"
            )


def _bell(t):
    """1 in the middle, 0 from 1 outwards, soft at both ends."""
    return (1 + np.cos(np.pi * np.clip(t, 0, 1))) / 2


def _rings(x, z, radii, count=8):
    """Corner points on circles, all at the same angles, so that the pieces between two circles are flat."""
    a = 2 * math.pi * np.arange(count) / count
    return np.concatenate(
        [np.column_stack([x + r * np.cos(a), z + r * np.sin(a)]) if r else np.array([[x, z]]) for r in radii]
    )


def spot(at, heading=None):
    """x, y, z and heading of a frame or point, for code that accepts both."""
    return pose(at, heading)
