"""Tracks: everything that leaves the plane of a deck. Bridges, helixes, half-pipes, wall rides, tubes, loops and jumps.

    from golfkit import track
    tube = track.tube(hole, lane.end(), down=6).straight(10).left(90, 8).straight(6)
    green = deck2.lane(tube.end())

A track starts at the end() of a lane or of another track (or at any frame) and is laid like a lane: straight(), left(),
right(), to(). Its end() starts the next lane; to(lane.start()) leads into a lane that is there already. The rails of
decks open by themselves where a track begins or ends. at(distance) gives frames for boosters and props.
"""

import math
from dataclasses import dataclass

import mapbox_earcut
import numpy as np
import shapely
from scipy.spatial import cKDTree
from shapely.geometry import Polygon

from . import forms, frames, rails, surface
from .deck import STRIPE
from .deckmesh import SEAM, SHADOW, stitch_bars
from .lines import Tip, Walk, directions, smooth
from .mesh import Mesh
from .parts import CYLINDER, Paint, Part
from .shading import shade
from .shapes import look_info
from .worlds import world_named

GRAVITY = 95.0
BALL = 0.5
PLATE = 0.35  # thickness of pipes and curved walls
DRIVE = 190.0  # what a booster at full power adds, studs/s^2


@dataclass(frozen=True)
class Colors:
    """The paint of tracks that are not felt: two tones of the running surface, outside, rims and hoops, glass."""

    tones: tuple
    shell: str
    rim: str
    glass: str
    material: str = "SmoothPlastic"


COLORS = {
    "clover": Colors(("FFCA3A", "FFD766"), "E4572E", "F4EBD9", "CDEBFF"),
    "frost": Colors(("E8465A", "F0687A"), "27496D", "F4F8FF", "D6F0FF"),
    "cove": Colors(("FF6B5A", "FF8878"), "1E3A5F", "FFC83D", "C6F4EE"),
    "manor": Colors(("6A489C", "7C59AF"), "2B2350", "E9E2CF", "BFFFE2"),
    "nebula": Colors(("FF9A3D", "FFB066"), "8A6BE0", "E3E8FA", "BFF6FF"),
}


class Stations:
    """Places along a track: distance, floor centre and the directions ahead, right and up at each of them."""

    def __init__(self, at, middle, ahead, right, up):
        self.at, self.middle, self.ahead, self.right, self.up = at, middle, ahead, right, up

    def __len__(self):
        return len(self.at)

    def __getitem__(self, pick):
        return Stations(self.at[pick], self.middle[pick], self.ahead[pick], self.right[pick], self.up[pick])

    def points(self, section):
        """The 3D points of a cross-section, (n, m, 2) or (m, 2) with (side, up), at every station: (n, m, 3)."""
        section = np.broadcast_to(section, (len(self), *np.shape(section)[-2:]))
        return self.middle[:, None] + self.right[:, None] * section[..., :1] + self.up[:, None] * section[..., 1:]

    def turned(self, vectors):
        vectors = np.broadcast_to(vectors, (len(self), *np.shape(vectors)[-2:]))
        return self.right[:, None] * vectors[..., :1] + self.up[:, None] * vectors[..., 1:]


class Track(Walk):
    """A track that lies on a route seen from above. The kinds below only differ in their cross-section."""

    surface = "Turf"

    def __init__(self, hole, start, width, heading=None, blend=6.0):
        super().__init__(start, heading, width, blend)
        self.hole, self.kind = hole, world_named(hole.world)
        self.colors = COLORS.get(hole.world, COLORS["clover"])
        self.joined = [False, False]  # whether something touches the start and the end
        self.first = True  # whether this track was there before what follows it
        self.supports = []
        if isinstance(start, Tip):
            start.owner.join(start, width)
            self.joined[0] = True
        hole.tracks.append(self)

    # Laying -----------------------------------------------------------------------------------------------------------

    def to(self, target, radius=None):
        """Leads into a lane.start() or to a point (x, y, z): one arc, a straight and one arc; heights are matched."""
        super().to(target, radius)
        if isinstance(target, Tip):
            target.owner.join(target, self.width)
            self.joined[1], self.first = True, False
        return self

    def turn(self, degrees, radius, rise=0.0, bank=0.0, width=None):
        least = self.width / 2 + 1.3
        if radius < least:
            raise ValueError(f"radius {radius:g} is too tight for this track: use at least {least:g}")
        return super().turn(degrees, radius, rise, bank, width)

    def legs(self, y, every=14.0, skip=()):
        """Columns that carry the track, from its underside down to height `y` (below the land's surface). Leaves out
        those within 6 studs of the distances in `skip`."""
        count = max(1, round(self.length / every))
        for s in (np.arange(count) + 0.5) * self.length / count:
            if all(abs(s - other) > 6 for other in skip):
                self.supports.append((float(s), y))
        return self

    def boost(self, distance, length=4, power=1.0):
        """Booster arrows on the track, seen from its start."""
        from . import gadgets

        gadgets.boost(self.hole, self.at(distance, lying=True), length, power)
        return self

    # Places -----------------------------------------------------------------------------------------------------------

    def end(self):
        """The end of the track, for something that goes on from here."""
        frame = self.at(self.length)
        tip = Tip(frame, self.width, self.offset + self.length)
        tip.owner, tip.outward = self, frame[4]
        return tip

    def join(self, tip, width):
        self.joined[1] = True

    def at(self, distance, side=0.0, up=0.0, turn=0.0, lying=False):
        """The frame of a place on the track's floor, facing along it; as for lanes."""
        st = self.stations(np.array([self.distance(distance)]))
        m = np.eye(4)
        if lying:
            m[:3, 0], m[:3, 1], m[:3, 2] = st.right[0], st.up[0], -st.ahead[0]
        else:
            flat = st.ahead[0] * [1, 0, 1]
            m = frames.to_matrix(frames.look_along((0, 0, 0), flat))
        m[:3, 3] = st.points(np.array([[side, 0.0]]))[0, 0] + st.up[0] * up
        return frames.to_frame(m @ frames.to_matrix((0, 0, 0, 0, turn, 0)))

    def _middle(self):
        """Stations close enough together to stand for the middle of the floor."""
        return self.stations(self._marks(np.linspace(0, self.length, max(2, round(self.length / 2) + 1))))

    @property
    def line(self):
        """The middle of the floor from start to end."""
        return self._middle().middle

    @property
    def shape(self):
        """What the track covers seen from above."""
        st = self._middle()
        middle, right = st.middle[:, [0, 2]], st.right[:, [0, 2]]
        half = self.width / 2 + 1
        a, b = middle - right * half, middle + right * half
        quads = [Polygon([a[i], b[i], b[i + 1], a[i + 1]]) for i in range(len(a) - 1)]
        return shapely.unary_union([q if q.is_valid else q.convex_hull for q in quads if q.area > 1e-6])

    # Geometry ---------------------------------------------------------------------------------------------------------

    def stations(self, at):
        route = self.route
        heading = route.heading(at)
        forward, right = directions(heading)
        slope = route.slope(np.clip(at, 2e-3, self.length - 2e-3))
        middle = np.column_stack([route.point(at)[:, 0], route.height(at), route.point(at)[:, 1]])
        ahead = np.column_stack([forward[:, 0], slope, forward[:, 1]])
        ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
        right = np.column_stack([right[:, 0], np.zeros(len(at)), right[:, 1]])
        above = np.cross(right, ahead)
        tilt = np.radians(route.tilt(at))[:, None]
        right = right * np.cos(tilt) + above * np.sin(tilt)
        return Stations(np.asarray(at, float), middle, ahead, right, np.cross(right, ahead))

    def _marks(self, more=(), turn=6.5):
        """Distances where the track needs a cross-section."""
        marks = [0.0, self.length, *more, *self.route.stations(turn=turn), *self._extra_marks()]
        for start, length, bend, *_ in self.route.pieces:
            pieces = max(1, math.ceil(math.degrees(abs(bend)) * length / turn - 0.01))
            marks.extend(start + length * np.arange(pieces + 1) / pieces)
        marks = np.unique(np.round(np.clip(marks, 0, self.length), 4))
        return (
            marks[np.concatenate([[True], np.diff(marks) > 0.05])]
            if marks[-1] - marks[-2] > 0.05
            else np.append(marks[:-2][np.concatenate([[True], np.diff(marks[:-2]) > 0.05])], marks[-1])
        )

    def _extra_marks(self):
        return ()

    def _stripes(self):
        """Distances between the light and dark bands."""
        first = math.floor(self.offset / STRIPE) + 1
        return np.arange(first * STRIPE - self.offset, self.length - 0.3, STRIPE)

    def _coarse_marks(self, turn=17.0, more=()):
        """The marks of the part version."""
        marks = self._marks(more, turn / 2)
        points = self.stations(marks)
        ends = np.concatenate([points.middle, points.middle + points.right * 2], axis=1)
        keep = set(np.flatnonzero(np.isin(np.round(marks, 3), np.round(np.array(more, float), 3))))
        return marks[_thin_out(ends, points.ahead, turn, keep)]

    def _legs(self):
        _, _, color, material = self.kind.body
        for s, y in self.supports:
            x, top, z = self.stations(np.array([s])).middle[0]
            top -= self.depth(s)
            tall = top - y
            if tall < 1:
                continue
            column = forms.lathe(
                [(0.95, 0), (0.95, 0.35), (0.5, 0.6), (0.45, tall - 0.8), (0.85, tall - 0.3), (0.85, tall + 0.15)],
                bevel=0.09,
                segments=14,
            )
            mesh = rails.tinted(column, color, dark=0.2)
            mesh.vertices = mesh.vertices + [x, y, z]
            paint = Paint(color, material)
            parts = [
                Part(CYLINDER, (x, y + tall / 2, z, 0, 0, 90), (tall + 0.2, 0.95, 0.95), paint),
                Part(CYLINDER, (x, top - 0.1, z, 0, 0, 90), (0.5, 1.7, 1.7), paint),
            ]
            self.hole.scenery("track_legs", mesh, parts=parts)

    def _outside(self, at, sign):
        """1 where this side (-1 left, 1 right) is the outer side of a turn, fading out before and after it."""
        found = np.zeros(len(at))
        for start, length, bend, *_ in self.route.pieces:
            if bend * sign > 1e-6:
                away = np.maximum(np.maximum(start - at, at - start - length), 0)
                found = np.maximum(found, smooth(1 - away / 4))
        return found

    def depth(self, distance):
        """How far the track reaches below its floor."""
        return PLATE


def _thin_out(points, ahead, turn, keep):
    """Numbers of the stations the part version keeps: as few as possible for a smooth bend."""
    chosen, start, count = [0], 0, len(points)
    while start < count - 1:
        best = start + 1
        for stop in range(start + 2, count):
            if stop - 1 in keep:
                break
            share = np.linspace(0, 1, stop - start + 1)[1:-1, None]
            at = np.linalg.norm(points[start : stop + 1, :3] - points[start, :3], axis=1)
            share = (at[1:-1] / max(at[-1], 1e-9))[:, None]
            off = points[start + 1 : stop] - (points[start] + (points[stop] - points[start]) * share)
            bend = math.degrees(math.acos(np.clip(ahead[start] @ ahead[stop], -1, 1)))
            if np.linalg.norm(off[:, :3], axis=1).max() > 0.12 or np.abs(off).max() > 0.2 or bend > turn:
                break
            best = stop
        chosen.append(best)
        start = best
    return chosen


def check_clearance(track):
    """Refuses a track that passes too low above or below another lane, or above itself."""
    marks = track._marks()
    st = track.stations(marks)
    half = track.width / 2 * 0.8
    points = st.points(np.array([(-half, 0.0), (0.0, 0.0), (half, 0.0)])).reshape(-1, 3)
    at = np.repeat(marks, 3)

    def refuse(gap, need, point, other):
        x, y, z = point
        raise ValueError(
            f"a {type(track).__name__.lower()} passes only {gap:.1f} studs from {other} near ({x:.0f}, {z:.0f}): "
            f"a ball needs {need:.1f} between two floors, so give it more rise or another way"
        )

    free = (at > track.width) & (at < track.length - track.width)  # its ends touch other lanes on purpose
    for deck in track.hole.decks:
        inside = shapely.contains_xy(deck.finished.shape, points[:, [0, 2]]) & free
        if inside.any():
            floor = deck.height(points[inside][:, [0, 2]])
            gap = points[inside, 1] - floor
            need = np.where(gap > 0, track.depth(0), deck.thickness) + 2 * BALL + 0.3
            worst = np.argmin(np.abs(gap) - need)
            if abs(gap[worst]) < need[worst]:
                refuse(abs(gap[worst]), need[worst], points[inside][worst], "a deck")
    for other in track.hole.tracks:
        way = other._middle()
        theirs, their_at = way.middle, way.at
        near = cKDTree(theirs[:, [0, 2]]).query_ball_point(points[:, [0, 2]], other.width / 2)
        for i, found in enumerate(near):
            for j in found:
                if other is track and abs(at[i] - their_at[j]) < 2.5 * track.width:
                    continue
                if other is not track and not free[i]:
                    continue
                gap = abs(points[i, 1] - theirs[j, 1])
                need = max(track.depth(0), other.depth(0)) + 2 * BALL + 0.3
                if gap < need and not isinstance(track, Loop) and not isinstance(other, Loop):
                    refuse(gap, need, points[i], "itself" if other is track else "another track")


# Sheets ---------------------------------------------------------------------------------------------------------------


def _inward(section):
    """Normals of a cross-section drawn from left to right: up from its floor, inwards from its walls."""
    section = np.asarray(section, float)
    steps = np.diff(section, axis=-2)
    n = np.stack([-steps[..., 1], steps[..., 0]], axis=-1)
    long = np.linalg.norm(n, axis=-1, keepdims=True)
    n = n / np.maximum(long, 1e-9)
    # Where points lie on top of each other (a crest that is not there), the next piece towards the middle counts.
    count = n.shape[-2]
    for k in range(count // 2 - 1, -1, -1):
        for here, inner in ((k, k + 1), (count - 1 - k, count - 2 - k)):
            n[..., here, :] = np.where(long[..., here, :] < 1e-5, n[..., inner, :], n[..., here, :])
    both = np.concatenate([n[..., :1, :], n[..., :-1, :] + n[..., 1:, :], n[..., -1:, :]], axis=-2)
    if np.allclose(section[..., 0, :], section[..., -1, :]):  # a closed pipe
        both[..., 0, :] = both[..., -1, :] = n[..., 0, :] + n[..., -1, :]
    return both / np.maximum(np.linalg.norm(both, axis=-1, keepdims=True), 1e-9)


def _sheet(look, points, normals, uvs=None, color=None, alpha=1.0):
    """A mesh from a grid of points (n, m, 3), its front on the side of the normals."""
    n, m = points.shape[:2]
    row, column = np.meshgrid(np.arange(n - 1), np.arange(m - 1), indexing="ij")
    p = (row * m + column).ravel()
    faces = np.concatenate([np.column_stack([p, p + 1, p + m + 1]), np.column_stack([p, p + m + 1, p + m])])
    vertices, normals = points.reshape(-1, 3), np.broadcast_to(normals, points.shape).reshape(-1, 3)
    a, b, c = (vertices[faces[:, i]] for i in range(3))
    cross = np.cross(b - a, c - a)
    back = np.einsum("ij,ij->i", cross, normals[faces].sum(axis=1)) < 0
    faces[back] = faces[back][:, ::-1]
    faces = faces[np.linalg.norm(cross, axis=1) > 1e-7]
    colors = None
    if color is not None:
        colors = np.column_stack([np.tile(shade(color, 0), (n * m, 1)), np.full(n * m, alpha)])
    return Mesh(look, vertices, faces, normals, None if uvs is None else uvs.reshape(-1, 2), colors)


def _flat_uvs(at, section, studs):
    """Texture positions of a sheet: around its cross-section and along the track."""
    section = np.broadcast_to(section, (len(at), *np.shape(section)[-2:]))
    around = np.concatenate(
        [np.zeros((len(at), 1)), np.cumsum(np.linalg.norm(np.diff(section, axis=1), axis=2), axis=1)], axis=1
    )
    return np.stack([around, np.broadcast_to(np.asarray(at)[:, None], around.shape)], axis=-1) / studs


def _solid_sheet(hole, points, normals, surface_name):
    """Adds a grid of points to the collision mesh."""
    mesh = _sheet("painted", points, normals)
    hole.triangles(mesh.vertices, mesh.faces, surface_name)


def _bands(track, more=()):
    """Stations of each stripe, and which of the two tones it has."""
    marks = track._marks([*track._stripes(), *more])
    cuts = [0.0, *track._stripes(), track.length]
    for a, b in zip(cuts, cuts[1:]):
        inside = marks[(marks > a + 0.03) & (marks < b - 0.03)]
        tone = int(math.floor(((a + b) / 2 + track.offset) / STRIPE)) % 2
        yield track.stations(np.concatenate([[a], inside, [b]])), tone


def _facet_parts(st, sections, paints, thick, loose=0.3):
    """Blocks for a cross-section swept along stations. `sections` is (n, m, 2); `paints(facet, piece)` colours them.
    Where a facet is twisted by more than `loose` it becomes two triangles."""
    corners = st.points(sections)
    parts = []
    for i in range(len(st) - 1):
        for k in range(corners.shape[1] - 1):
            paint = paints(k, i)
            if paint is None:
                continue
            a0, a1, b0, b1 = corners[i, k], corners[i, k + 1], corners[i + 1, k], corners[i + 1, k + 1]
            widths = np.linalg.norm(a1 - a0), np.linalg.norm(b1 - b0)
            start, stop = (a0 + a1) / 2, (b0 + b1) / 2
            if max(widths) < 0.05 or np.linalg.norm(stop - start) < 0.05:
                continue
            across = (a1 - a0) + (b1 - b0)
            across /= np.linalg.norm(across)
            ahead = st.ahead[i] + st.ahead[i + 1]
            normal = np.cross(across, ahead)
            normal /= np.linalg.norm(normal)
            twist = abs((b1 - b0) @ normal) + abs((a1 - a0) @ normal)
            if twist > loose or abs(widths[0] - widths[1]) > loose:
                for corner in ((a0, a1, b1), (a0, b1, b0)):
                    parts += surface.triangle_parts(*corner, thick, paint, normal)
                continue
            # Long enough that no gap opens on the outer side of a bend, a little wider than its facet.
            sides = np.linalg.norm(b0 - a0), np.linalg.norm(b1 - a1)
            bend = thick * math.sqrt(max(0.0, 1 - min(1.0, st.ahead[i] @ st.ahead[i + 1]) ** 2)) / 2
            longer = max((max(sides) - np.linalg.norm(stop - start)) / 2, 0.0) + bend + 0.04
            askew = across @ (stop - start) / np.linalg.norm(stop - start)  # on a loop, which drifts sideways
            half = max(widths) / 2 * math.sqrt(1 - askew * askew) + 0.05
            tall = (-thick, -0.012 * ((i + k) % 2))
            parts.append(surface.beam_part(start, stop, across, normal, (-half, half), tall, paint, longer, longer))
    return parts


def _hoop(points, radius, color, closed):
    points = np.asarray(points, float)
    points = points[np.concatenate([[True], np.linalg.norm(np.diff(points, axis=0), axis=1) > 0.02])]
    return rails.tinted(forms.tube(points, radius, closed=closed, segments=8), color, dark=0.12)


def _ring_parts(points, size, paint, closed):
    """Rods along a hoop."""
    path = np.vstack([points, points[:1]]) if closed else points
    parts = []
    for a, b in zip(path, path[1:]):
        length = np.linalg.norm(b - a)
        if length > 0.05:
            along = (b - a) / length
            side = np.cross(along, [0, 1, 0] if abs(along[1]) < 0.9 else [1, 0, 0])
            frame = frames.look_along((a + b) / 2, side, np.cross(side, along))
            parts.append(Part(CYLINDER, frame, (length + size * 0.4, size, size), paint))
    return parts


# Flat tracks: bridges and helixes -------------------------------------------------------------------------------------


class Bridge(Track):
    """A lane in the air: felt, rails and a body like a deck, but it may cross above other lanes and above itself."""

    thickness = 1.3

    def __init__(self, hole, start, width, rail_height=None, heading=None, blend=6.0, rails_=True):
        super().__init__(hole, start, width, heading, blend)
        style = self.kind.rails if rails_ is True else rails_
        self.rail_style = style
        self.rail_height = rail_height or (rails.STYLES[style].height if style else 0.0)

    def depth(self, distance):
        return self.thickness

    def _halves(self, at):
        return self.route.width(at) / 2

    def _floor(self, at):
        half = self._halves(at)
        return np.stack([np.column_stack([half * t, np.zeros(len(at))]) for t in (-1, 1)], axis=1)

    def build(self):
        hole = self.hole
        check_clearance(self)
        marks = self._marks()
        st = self.stations(marks)
        floor = self._floor(marks)
        _solid_sheet(hole, st.points(floor), st.up[:, None], self.surface)
        below = floor * [1, 0] + np.array([[-1.0, -self.thickness], [1.0, -self.thickness]])
        some = _every_second(len(st))
        _solid_sheet(hole, st[some].points(below[some]), -st.up[some][:, None], "Wall")
        runs = self._rails(st, floor)
        self._felt()
        self._body(runs)
        self._parts()
        self._legs()

    def _rails(self, st, floor):
        if not self.rail_style:
            return []
        points = st.points(floor)
        runs = []
        for k, sign in ((0, -1), (1, 1)):
            bend = _stretch(st) * (self.rail_width / rails.WIDTH)
            height = np.full(len(st), self.rail_height)
            tilt = np.degrees(np.arcsin(np.clip(st.right[:, 1], -1, 1))) * sign
            height = height + 0.5 * np.clip(tilt / 15, 0, 1) + self.outer * self._outside(st.at, sign)
            ends = tuple("flat" if joined else "round" for joined in self.joined)
            pegs = (not self.joined[0], self.first or not self.joined[1])
            run = rails.Run(
                points[:, k], st.right * sign * bend[:, None], self._rail_up(st), height, None, False, ends, pegs
            )
            rails.build(self.hole, run, self.rail_style)
            runs.append(run)
        return runs

    rail_width = rails.WIDTH
    outer = 0.0  # how much higher the outer rail of turns is

    def _marks(self, more=(), turn=8.0):
        return super()._marks(more, turn)

    def _rail_up(self, st):
        return np.array([0.0, 1.0, 0.0])

    def _felt(self):
        hole, felt = self.hole, self.kind.felt
        studs = look_info("turf")[0]
        for st, tone in _bands(self):
            half = self._halves(st.at)
            section = np.stack([np.column_stack([half * t, np.zeros(len(st))]) for t in (-1, 0, 1)], axis=1)
            uvs = (
                np.stack([section[..., 0], np.broadcast_to(st.at[:, None] + self.offset, section.shape[:2])], -1)
                / studs
            )
            hole.scenery("track_felt", _sheet("turf", st.points(section), st.up[:, None], uvs), color=felt[tone])
        st = self.stations(self._marks())
        half = self._halves(st.at)
        for sign in (-1, 1) if self.rail_style else ():
            section = np.stack(
                [
                    np.column_stack([sign * (half - inset), np.full(len(st), 0.018)])
                    for inset in (0, SHADOW * 0.35, SHADOW)
                ],
                axis=1,
            )
            fade = np.broadcast_to([0, 0.35, 1.0], section.shape[:2])
            uvs = np.stack([np.zeros_like(fade), fade], -1)
            hole.scenery("track_shade", _sheet("shade", st.points(section), st.up[:, None], uvs))
        count = max(1, round(self.length / 0.95))
        start = (np.arange(count) + 0.22) * self.length / count
        a, b = (self.stations(s) for s in (start, start + 0.53 * self.length / count))
        for sign in (-1, 1):
            ends = np.stack(
                [
                    s.points(np.stack([np.column_stack([sign * (self._halves(s.at) - SEAM), np.zeros(count)])], 1))[
                        :, 0
                    ]
                    for s in (a, b)
                ],
                axis=1,
            )
            hole.scenery("track_seam", stitch_bars(ends, a.up, self.kind.thread))

    def _body(self, runs):
        look, tint, _, _ = self.kind.body
        reach = (self.rail_width + 0.22) if self.rail_style else 0.02
        low, top = -self.thickness, -0.12
        st = self.stations(self._marks())
        sections, normals = [], None
        for half in self._halves(st.at):
            w = half + reach
            # Only a ledge beside the rails lies high; below the felt the body keeps its distance.
            deep, edge = -0.5, w - (0.6 if self.rail_style else 0.1)
            points, normals = rails.profile_points(
                (
                    (-w, top, 0.1),
                    (-edge, top, 0),
                    (-edge, deep, 0),
                    (edge, deep, 0),
                    (edge, top, 0),
                    (w, top, 0.1),
                    (w - 0.1, low, 0.4),
                    (-w + 0.1, low, 0.4),
                )
            )
            sections.append(np.vstack([points, points[:1]]))
        normals = np.vstack([normals, normals[:1]])
        sections = np.array(sections)
        grid = st.points(sections)
        uvs = _flat_uvs(st.at, sections, look_info(look)[0] or 1)
        self.hole.scenery("track_body", _sheet(look, grid, st.turned(normals), uvs), color=tint)
        for i, way in ((0, -1), (-1, 1)):
            self._cap(look, tint, grid[i, :-1], sections[i, :-1], st.ahead[i] * way)

    def _cap(self, look, tint, points, section, normal):
        """Closes the end of a body."""
        faces = mapbox_earcut.triangulate_float64(section, np.array([len(section)])).reshape(-1, 3)
        a, b, c = points[faces[0]]
        if np.cross(b - a, c - a) @ normal < 0:
            faces = faces[:, ::-1]
        studs = look_info(look)[0]
        mesh = Mesh(look, points, faces, np.tile(normal, (len(points), 1)), section / studs if studs else None)
        if not studs:
            mesh.colors = np.column_stack(
                [np.tile(shade(self.colors.shell, 0), (len(points), 1)), np.ones(len(points))]
            )
        self.hole.scenery("track_body", mesh, color=tint)

    def _parts(self):
        """Blocks: the body, a dark floor on it and the light stripes, everything cut at the same places."""
        _, _, color, material = self.kind.body
        reach = (self.rail_width + 0.22) if self.rail_style else 0.02
        marks = self._coarse_marks()
        st = self.stations(marks)
        half = self._halves(marks)
        under = np.stack([np.column_stack([t * (half + reach), np.full(len(st), -0.3)]) for t in (-1, 1)], axis=1)
        body = _facet_parts(st, under, lambda k, i: Paint(color, material), self.thickness - 0.3, loose=0.8)
        self.hole.scenery("track_body", parts=body)
        cover = 0.8 * self.rail_width if self.rail_style else 0.0
        dark, light = (Paint(c, "Grass") for c in self.floor_colors())
        plate = np.stack([np.column_stack([t * (half + cover), np.full(len(st), -0.025)]) for t in (-1, 1)], axis=1)
        parts = _facet_parts(st, plate, lambda k, i: dark, 0.4)
        stripes = self._stripes()
        marks = self._coarse_marks(more=stripes)
        st, half = self.stations(marks), self._halves(marks)
        tones = np.floor(((marks[:-1] + marks[1:]) / 2 + self.offset) / STRIPE).astype(int) % 2
        plate = np.stack([np.column_stack([t * (half + cover), np.zeros(len(st))]) for t in (-1, 1)], axis=1)
        parts += _wedge_free(st, plate, tones, light)
        self.hole.scenery("track_felt", parts=parts)

    def floor_colors(self):
        return self.kind.felt


def _stretch(st):
    """How much longer the direction away from the lane has to be in a bend, so that rails keep their width."""
    turn = np.zeros(len(st))
    cos = np.clip(np.einsum("ij,ij->i", st.ahead[:-1], st.ahead[1:]), -1, 1)
    bend = np.arccos(cos) / 2
    turn[:-1], turn[1:] = bend, np.maximum(turn[1:], bend)
    return 1 / np.cos(np.minimum(turn, 0.5))


def _wedge_free(st, plate, tones, paint):
    """The light stripes, exactly between their neighbours: blocks on straight pieces, with wedges in bends."""
    corners = st.points(plate)
    parts = []
    for i, tone in enumerate(tones):
        if tone:
            a0, a1, b0, b1 = corners[i, 0], corners[i, 1], corners[i + 1, 0], corners[i + 1, 1]
            # The long edges run along the lane; both are parallel to the piece's direction.
            parts += surface.trapezoid_parts(a0, b0, a1, b1, 0.12, paint)
    return parts


class Kick:
    """The height of a jump's ramp: level at first, then an arc that ends with the wanted slope."""

    def __init__(self, start, length, degrees, y):
        self.start, self.y = start, y
        self.length = length
        self.radius = length / math.sin(math.radians(degrees))
        steps = np.linspace(0, 1, max(3, math.ceil(degrees / 4.5) + 1))
        self.knots = np.column_stack([start + length * steps, steps])

    def __call__(self, distance):
        d = np.clip(np.asarray(distance, float) - self.start, 0, self.length)
        return self.y + self.radius - np.sqrt(self.radius**2 - d * d)

    @property
    def rise(self):
        return self.radius - math.sqrt(self.radius**2 - self.length**2)


class Jump(Bridge):
    """A ramp that throws the ball. See jump()."""

    def aim(self, degrees, speed):
        self.degrees, self.speed = degrees, speed
        return self

    def build(self):
        self._check_flight()
        super().build()

    def _check_flight(self):
        """Refuses a landing deck whose near rail stands in the way of a ball that leaves with the usual speed."""
        lip = self.stations(np.array([self.length]))
        angle = math.radians(self.degrees)
        t = np.linspace(0, 2, 400)[:, None]
        way = lip.middle[0] + lip.up[0] * BALL + t * lip.ahead[0] * self.speed
        way[:, 1] = lip.middle[0][1] + BALL * math.cos(angle) + self.speed * math.sin(angle) * t[:, 0]
        way[:, 1] -= GRAVITY * self.hole.gravity * t[:, 0] ** 2 / 2
        for deck in self.hole.decks:
            inside = shapely.contains_xy(deck.finished.shape, way[:, [0, 2]])
            enters = np.flatnonzero(inside[1:] & ~inside[:-1]) + 1
            if not len(enters) or not deck.rails:
                continue
            x, y, z = way[enters[0]]
            here = shapely.Point(x, z).buffer(0.3)
            if any(here.intersects(shape) for shape in deck.openings):
                continue
            tall = next(
                (h for shape, h in reversed(deck.heights) if here.intersects(shape)), rails.STYLES[deck.rails].height
            )
            floor = float(deck.height([(x, z)])[0])
            if floor - 3 < y - BALL < floor + tall + 0.15:
                raise ValueError(
                    f"the near rail of {deck.name} at ({x:.0f}, {z:.0f}) stands in the way of the jump: leave it out with "
                    f"deck.open(outline.circle({x:.0f}, {z:.0f}, 3)), begin the deck nearer to lands(), or jump steeper"
                )

    def lands(self, y=None, speed=None):
        """Where the ball touches down on a floor at height `y` (default: the height the ramp starts at) when it leaves
        the ramp with `speed` (default: the speed the jump is made for). A frame that looks along the flight."""
        drop = (self.route.nodes[0][1] if y is None else y) + BALL
        lip = self.stations(np.array([self.length]))
        x, high, z = lip.middle[0] + lip.up[0] * BALL
        usual = speed is None
        speed = speed or self.speed
        angle = math.radians(self.degrees)
        out, up = speed * math.cos(angle), speed * math.sin(angle)
        gravity = GRAVITY * self.hole.gravity
        under = up * up - 2 * gravity * (drop - high)
        if under < 0:
            raise ValueError(f"with {speed:g} studs/s the ball does not get as high as {drop - BALL:g}")
        reach = out * (up + math.sqrt(under)) / gravity
        forward, _ = directions(self.route.heading(np.array([self.length])))
        spot = (x + forward[0, 0] * reach, drop - BALL, z + forward[0, 1] * reach, 0.0, self.end()[4], 0.0)
        if usual:
            self.hole.connect(lip.middle[0], spot)
        return spot


# Curved tracks: half-pipes, wall rides and tubes ----------------------------------------------------------------------


def _trough(width, height, count, wall):
    """A flat floor with upright walls; `wall` of the `count` + 1 points on each side belong to the wall."""
    floor = count + 1 - 2 * wall
    left = [(-width / 2, height * (1 - k / wall)) for k in range(wall)]
    middle = [(-width / 2 + width * k / (floor - 1), 0.0) for k in range(floor)]
    return np.array(left + middle + [(-x, y) for x, y in reversed(left)])


class Pipe(Track):
    """A track with a curved cross-section that changes softly from the flat lane to its own shape and back."""

    collar = 5.0  # length of that change
    felt = True
    rims = True

    def section(self, at):
        """Cross-sections (n, m, 2) at the given distances, drawn from left to right."""
        at = np.asarray(at, float)
        near = np.minimum(np.where(self.joined[0], at, 1e9), np.where(self.joined[1], self.length - at, 1e9))
        share = smooth(near / self.collar)[:, None, None]
        section = self.mouth() * (1 - share) + self.shape_() * share
        return section if self.crest is None else self._crested(section, at, share[:, 0])

    crest = 1.5  # radius of the crest

    def _crested(self, section, at, share):
        """In a turn the outer wall curls over like a wave: fast balls climb it, and without a crest they would fly
        off its edge."""
        sides = []
        for sign, end in ((-1, section[:, 0]), (1, section[:, -1])):
            curl = np.radians(125) * (self._outside(at, sign) * share[:, 0])[:, None] * np.arange(1, 5) / 4
            x = end[:, :1] - sign * self.crest * (1 - np.cos(curl))
            sides.append(np.stack([x, end[:, 1:] + self.crest * np.sin(curl)], axis=-1))
        return np.concatenate([sides[0][:, ::-1], section, sides[1]], axis=1)

    def _extra_marks(self):
        steps = np.linspace(0, self.collar, 6)
        marks = [s for s in steps if s < self.length] if self.joined[0] else []
        marks += [self.length - s for s in steps if s < self.length] if self.joined[1] else []
        for start, length, bend, *_ in self.route.pieces if self.crest else ():
            if abs(bend) > 1e-6:
                marks += [
                    start - 4,
                    start - 2.7,
                    start - 1.3,
                    start + length + 1.3,
                    start + length + 2.7,
                    start + length + 4,
                ]
        return marks

    def depth(self, distance):
        return PLATE + 0.25

    def build(self):
        check_clearance(self)
        marks = self._marks()
        st, section = self.stations(marks), self.section(marks)
        _solid_sheet(self.hole, st.points(section), st.turned(_inward(section)), self.surface)
        self._looks()
        self._parts()
        self._legs()

    def _shell(self, st, section):
        """The outer side."""
        return section - _inward(section) * PLATE

    def _looks(self):
        hole = self.hole
        studs = look_info("turf")[0]
        tones = self.kind.felt if self.felt else self.colors.tones
        for st, tone in _bands(self):
            section = self.section(st.at)
            normals = st.turned(_inward(section))
            if self.felt:
                uvs = _flat_uvs(st.at + self.offset, section, studs)
                hole.scenery("track_felt", _sheet("turf", st.points(section), normals, uvs), color=tones[tone])
            else:
                hole.scenery("track_lane", _sheet("painted", st.points(section), normals, color=tones[tone]))
        st = self.stations(self._marks())
        section = self.section(st.at)
        outside = self._shell(st, section)
        shell = _sheet("painted", st.points(outside), -st.turned(_inward(section)), color=self.colors.shell)
        hole.scenery("track_shell", _lit(shell))
        for i, way in ((0, -1), (-1, 1)):
            rim = np.stack([st.points(section)[i], st.points(outside)[i]])
            hole.scenery(
                "track_shell",
                _sheet("painted", rim, np.tile(st.ahead[i] * way, (2, len(section[0]), 1)), color=self.colors.shell),
            )
        self._rims(st, section, outside)

    def _rims(self, st, section, outside):
        middle = (section + outside) / 2
        points = st.points(middle)
        for k in (0, -1):
            self.hole.scenery("track_rim", _hoop(points[:, k], 0.32, self.colors.rim, False))
        for s in self._hoops():
            one = self.stations(np.array([s]))
            path = one.points(self._shell(one, self.section(np.array([s]))))[0]
            self.hole.scenery("track_rim", _hoop(path, 0.2, self.colors.rim, False))

    def _hoops(self):
        free = [self.collar if self.joined[0] else 0.3, self.length - (self.collar if self.joined[1] else 0.3)]
        count = max(1, round((free[1] - free[0]) / 7))
        return np.linspace(free[0], free[1], count + 1) if free[1] - free[0] > 1 else [self.length / 2]

    def _plain_marks(self):
        """The part version crosses each collar in one piece."""
        marks = self._coarse_marks()
        first = self.collar if self.joined[0] and self.collar < self.length else 0.0
        last = self.length - self.collar if self.joined[1] and self.length - self.collar > first else self.length
        inner = marks[(marks > first + 0.5) & (marks < last - 0.5)]
        return np.unique(np.concatenate([[0.0, first], inner, [last, self.length]]))

    def _parts(self):
        hole, colors = self.hole, self.colors
        marks = self._plain_marks()
        st = self.stations(marks)
        section = self.section(marks)
        section = section[:, _every_second(section.shape[1])]
        tones = [
            Paint(c, "Grass" if self.felt else colors.material) for c in (self.kind.felt if self.felt else colors.tones)
        ]
        bands = np.floor(((marks[:-1] + marks[1:]) / 2 + self.offset) / STRIPE).astype(int) % 2
        hole.scenery("track_felt", parts=_facet_parts(st, section, lambda k, i: tones[bands[i]], 0.16))
        paint = Paint(colors.shell, colors.material)
        hole.scenery("track_shell", parts=_facet_parts(st, _wrapped(section), lambda k, i: paint, 0.24))
        rim = Paint(colors.rim, colors.material)
        for k in (0, -1):
            path = st.points(section[:, k][:, None])[:, 0]
            hole.scenery("track_rim", parts=_ring_parts(path, 0.6, rim, False))


def _every_second(count):
    """Numbers of the points the part version keeps: every second one, counted from both ends."""
    first = np.arange(0, count // 2, 2)
    return np.unique(np.concatenate([first, [count // 2] if count % 2 else [], count - 1 - first]).astype(int))


def _wrapped(section):
    """A coarser cross-section around `section`: every second point, moved out until it hides the ones between. The
    curl at the ends is too round for that and keeps all of its points."""
    count = section.shape[1]
    keep = np.unique([0, *range(1, count - 1, 2), count - 2, count - 1])
    corners, n = section[:, keep], _inward(section)[:, keep]
    away = np.zeros(corners.shape[:2])
    for i, (a, b) in enumerate(zip(keep, keep[1:])):
        across = corners[:, i + 1] - corners[:, i]
        out = np.stack([across[:, 1], -across[:, 0]], -1) / np.maximum(np.linalg.norm(across, axis=1), 1e-6)[:, None]
        for k in range(a + 1, b):
            sag = np.maximum(np.einsum("ij,ij->i", section[:, k] - corners[:, i], out), 0)
            away[:, i : i + 2] = np.maximum(away[:, i : i + 2], sag[:, None])
    away = away / 0.9 + 0.16  # the felt is as thick as that
    away[:, [0, -1]] = np.minimum(away[:, [0, -1]], 0.3)
    return corners - n * away[..., None]


def _lit(mesh, dark=0.12):
    """Darker towards the underside."""
    level = np.clip(mesh.normals[:, 1] * 0.5 + 0.5, 0, 1)[:, None]
    mesh.colors[:, :3] = mesh.colors[:, :3] * (1 - dark * 1.6 * (1 - level))
    return mesh


class HalfPipe(Pipe):
    """A U-shaped lane."""

    collar = 7.0

    def __init__(self, hole, start, radius, reach, heading=None):
        self.radius, self.reach = radius, reach
        tip = start.width if isinstance(start, Tip) else 2 * radius
        super().__init__(hole, start, min(tip, 2 * radius), heading)
        self.count = 14

    def mouth(self):
        return _trough(self.width, 1.2, self.count, 2)

    def shape_(self):
        a = np.radians(np.linspace(-self.reach, self.reach, self.count + 1))
        return np.column_stack([self.radius * np.sin(a), self.radius - self.radius * np.cos(a)])


class WallRide(Pipe):
    """A lane whose outer edge curls up into a wall."""

    collar = 8.0

    def __init__(self, hole, start, width, radius, reach, heading=None):
        self.curl, self.reach, self.side = radius, reach, 1
        super().__init__(hole, start, width, heading)

    def turn(self, degrees, radius, *args, **more):
        self.side = 1 if degrees > 0 else -1  # the wall stands on the outer side
        return super().turn(degrees, radius, *args, **more)

    def mouth(self):
        return _trough(self.width, 1.2, 14, 2)

    def shape_(self):
        """A wall inside, for balls that come down from the curl across the floor, the floor, and the curl outside.
        Drawn for a turn to the left."""
        w, r = self.width / 2, self.curl
        flat = w - r * 0.55
        a = np.radians(np.linspace(0, self.reach, 10))
        points = [(-w, 2.3), (-w, 1.1), (-w, 0.0), (-w * 0.3 + flat * 0.2, 0.0), (flat * 0.6, 0.0)]
        points = np.array(points + [(flat + r * math.sin(t), r - r * math.cos(t)) for t in a])
        return points if self.side > 0 else points[::-1] * [-1, 1]


class Tube(Pipe):
    """A closed pipe; its upper half is glass."""

    surface = "Metal"
    felt = False
    crest = None
    collar = 3.5
    count = 16
    solid = 67.5  # degrees from the bottom up to which it is painted, the rest is glass: the ball must be seen from the side

    def __init__(self, hole, start, radius, heading=None):
        self.radius = radius
        tip = start.width if isinstance(start, Tip) else 2 * radius
        if tip < 2 * radius - 0.5:
            raise ValueError(f"a tube of radius {radius:g} does not fit on a lane {tip:g} wide")
        super().__init__(hole, start, 2 * radius - 0.4, heading)

    def mouth(self):
        """An archway: flat floor, upright sides, round top. Drawn from the top round to the left, below, and back up."""
        r, w = self.radius, self.width / 2
        a = np.radians(np.linspace(-180, 180, self.count + 1))
        ring = np.column_stack([r * np.sin(a), r - r * np.cos(a)])
        lower = np.abs(np.degrees(a)) < 91
        ring[lower, 0] = np.clip(ring[lower, 0] * 1.3, -w, w)
        ring[lower & (np.abs(np.degrees(a)) < 68), 1] = 0.0
        ring[~lower, 0] = np.clip(ring[~lower, 0] * 1.05, -w, w)
        ring[~lower, 1] = ring[~lower, 1] * 1.04
        return ring

    def shape_(self):
        a = np.radians(np.linspace(-180, 180, self.count + 1))
        return np.column_stack([self.radius * np.sin(a), self.radius - self.radius * np.cos(a)])

    def _marks(self, more=(), turn=9.0):
        return super()._marks(more, turn)

    def _angles(self):
        return np.linspace(-180, 180, self.count + 1)

    def _looks(self):
        hole, colors = self.hole, self.colors
        painted = np.abs(self._angles()) <= self.solid + 0.5
        for st, tone in _bands(self):
            section = self.section(st.at)
            normals = _inward(section)
            hole.scenery(
                "track_lane",
                _sheet(
                    "painted", st.points(section[:, painted]), st.turned(normals[:, painted]), color=colors.tones[tone]
                ),
            )
        st = self.stations(self._marks())
        section = self.section(st.at)
        normals = _inward(section)
        outside = section - normals * PLATE
        shell = _sheet("painted", st.points(outside[:, painted]), -st.turned(normals[:, painted]), color=colors.shell)
        hole.scenery("track_shell", _lit(shell))
        glass = section - normals * 0.12
        for half in (self._angles() <= -self.solid + 0.5, self._angles() >= self.solid - 0.5):
            hole.scenery(
                "track_glass",
                _sheet(
                    "glass", st.points(glass[:, half]), -st.turned(normals[:, half]), color=colors.glass, alpha=0.35
                ),
            )
        middle = section - normals * PLATE / 2
        edges = np.flatnonzero(painted)[[0, -1]]
        for k in edges:
            hole.scenery("track_rim", _hoop(st.points(middle)[:, k], 0.24, colors.rim, False))
        for s in self._hoops():
            one = self.stations(np.array([s]))
            around = self.section(np.array([s]))
            path = one.points(around - _inward(around) * 0.24)[0]
            hole.scenery("track_rim", _hoop(path[:-1], 0.27, colors.rim, True))

    def _hoops(self):
        count = max(1, round(self.length / 7))
        return np.linspace(0.15, self.length - 0.15, count + 1)

    def _parts(self):
        hole, colors = self.hole, self.colors
        marks = self._plain_marks()
        st = self.stations(marks)
        section = self.section(marks)[:, ::2]
        angles = self._angles()[::2]
        solid = [max(abs(a), abs(b)) <= 136 for a, b in zip(angles, angles[1:])]
        tones = [Paint(c, colors.material) for c in colors.tones]
        clear = Paint(colors.glass, "Glass", 0.65)
        parts = _facet_parts(st, section, lambda k, i: tones[i % 2] if solid[k] else None, 0.14)
        hole.scenery("track_lane", parts=parts)
        shell = Paint(colors.shell, colors.material)
        outside = section - _inward(section) * 0.12
        hole.scenery("track_shell", parts=_facet_parts(st, outside, lambda k, i: shell if solid[k] else None, 0.24))
        hole.scenery("track_glass", parts=_facet_parts(st, section, lambda k, i: None if solid[k] else clear, 0.12))
        rim = Paint(colors.rim, colors.material)
        for s in self._hoops():
            one = self.stations(np.array([s]))
            around = self.section(np.array([s]))[:, ::2]
            path = one.points(around - _inward(around) * 0.24)[0]
            hole.scenery("track_rim", parts=_ring_parts(path[:-1], 0.5, rim, True))


# Loops ----------------------------------------------------------------------------------------------------------------


class Loop(Bridge):
    """A looping with a level run-up and run-out. Distances run along the track, up and over."""

    surface = "Metal"
    thickness = 0.7

    def __init__(self, hole, start, radius, width, side, run_up, run_out, heading=None):
        super().__init__(hole, start, width, heading=heading)
        self.radius, self.run_up, self.run_out = radius, run_up, run_out
        self.drift = (width + 2 * rails.WIDTH + 1.0) * (1 if side == "right" else -1)
        # The route is where the track would go without the loop; distances on it are mapped in stations().
        self.route.advance(run_up + run_out)
        self.around = 2 * math.pi * radius

    @property
    def length(self):
        return self.route.length + self.around if hasattr(self, "around") else self.route.length

    @property
    def shape(self):
        middle = self.line[:, [0, 2]]
        return shapely.MultiPoint(middle).convex_hull.buffer(self.width / 2 + 1, cap_style="square")

    def stations(self, at):
        at = np.atleast_1d(np.asarray(at, float))
        x, z, heading = self.route.pieces[0][3:6]
        y = self.route.nodes[0][1]
        forward, right = directions(heading)
        forward, right = np.array([forward[0], 0, forward[1]]), np.array([right[0], 0, right[1]])
        up = np.array([0.0, 1.0, 0.0])
        turned = np.clip((at - self.run_up) / self.radius, 0, 2 * math.pi)[:, None]
        straight = at[:, None] - turned * self.radius
        share = turned / (2 * math.pi)
        middle = np.array([x, y, z]) + forward * (straight + self.radius * np.sin(turned))
        middle = middle + up * self.radius * (1 - np.cos(turned)) + right * self.drift * smooth(share)
        ahead = forward * np.cos(turned) + up * np.sin(turned)
        above = up * np.cos(turned) - forward * np.sin(turned)
        # All cross-sections stay parallel, so the floor is a true cylinder although the lane drifts sideways.
        return Stations(at, middle, ahead, np.broadcast_to(right, middle.shape), above)

    def _marks(self, more=(), turn=6.0):
        pieces = math.ceil(360 / turn)
        marks = [0.0, *more, self.length, *(self.run_up + self.around * np.arange(pieces + 1) / pieces)]
        marks = np.unique(np.round(np.clip(marks, 0, self.length), 4))
        keep = np.concatenate([[True], np.diff(marks) > 0.05])
        keep[-1] = True
        return marks[keep]

    def _halves(self, at):
        return np.full(len(at), self.width / 2)

    def _rail_up(self, st):
        return st.up

    def floor_colors(self):
        return self.colors.tones

    def _felt(self):
        for st, tone in _bands(self):
            half = self.width / 2
            section = np.array([(-half, 0.0), (0.0, 0.0), (half, 0.0)])
            self.hole.scenery(
                "track_lane", _sheet("painted", st.points(section), st.up[:, None], color=self.colors.tones[tone])
            )

    def _body(self, runs):
        """A painted band behind the loop."""
        reach = self.width / 2 + rails.WIDTH + 0.15
        points, normals = rails.profile_points(
            (
                (-reach, -0.1, 0.1),
                (reach, -0.1, 0.1),
                (reach - 0.05, -self.thickness, 0.25),
                (-reach + 0.05, -self.thickness, 0.25),
            )
        )
        points, normals = np.vstack([points, points[:1]]), np.vstack([normals, normals[:1]])
        st = self.stations(self._marks())
        grid = st.points(points)
        self.hole.scenery("track_body", _lit(_sheet("painted", grid, st.turned(normals), color=self.colors.shell)))
        for i, way in ((0, -1), (-1, 1)):
            self._cap("painted", None, grid[i, :-1], points[:-1], st.ahead[i] * way)

    def _parts(self):
        reach = self.width / 2 + rails.WIDTH - 0.35
        pieces = 16
        marks = np.array([0.0, *(self.run_up + self.around * np.arange(pieces + 1) / pieces), self.length])
        st = self.stations(np.unique(np.round(marks, 4)))
        shell = Paint(self.colors.shell, self.colors.material)
        tones = [Paint(c, self.colors.material) for c in self.colors.tones]
        wide = np.array([(-reach, -0.2), (reach, -0.2)])
        # The pieces are parallelograms, because the loop drifts: always two triangles.
        body = _facet_parts(st, wide, lambda k, i: shell, 0.2, loose=-1)
        self.hole.scenery("track_body", parts=body)
        floor = np.array([(-self.width / 2 - 0.5, 0.0), (self.width / 2 + 0.5, 0.0)])
        self.hole.scenery("track_lane", parts=_facet_parts(st, floor, lambda k, i: tones[i % 2], 0.18, loose=-1))

    def speed_needed(self):
        """The speed a ball needs at the foot of the loop to get round, with friction and a little to spare."""
        metal_roll, metal_drag = 3.5, 0.28
        radius = self.radius - BALL
        speed = math.sqrt(GRAVITY * self.hole.gravity * radius)  # what it still needs at the top
        steps = 60
        for k in range(steps):  # back down to the foot
            a = math.pi * (1 - (k + 0.5) / steps)
            length = math.pi * radius / steps
            gain = 2 * GRAVITY * self.hole.gravity * math.sin(a) * length
            speed = math.sqrt(speed**2 + gain + 2 * (metal_roll + metal_drag * speed) * length)
        return speed * 1.06


# What course authors call ---------------------------------------------------------------------------------------------


def _width(start, width, usual=8.0):
    return width or (start.width if isinstance(start, Tip) else usual)


def bridge(hole, start, width=None, heading=None, rail_height=None, rails=True, blend=6.0):
    """A lane in the air that may cross above others: straight(length, rise), left(degrees, radius, rise, bank) ...
    Slopes over 25 degrees need a booster to climb."""
    return Bridge(hole, start, _width(start, width), rail_height, heading, blend, rails)


def helix(hole, start, turns=1.5, radius=9.0, drop=8.0, side="left", bank=8.0, width=None, heading=None):
    """A spiral lane. `drop` studs down in all (negative climbs); each full turn needs 4.5 studs of height."""
    if abs(drop) / turns < 4.4 and turns > 1:
        raise ValueError(
            f"the turns of a helix lie on top of each other: give it at least {4.5 * turns:.0f} studs of drop"
        )
    track = Bridge(hole, start, _width(start, width, 6.0), 1.5, heading)
    track.outer = 1.3 if drop > 0 else 0.6  # a fast ball lifts off where the floor falls away
    return track.turn(360 * turns * (1 if side == "left" else -1), radius, -drop, bank)


def halfpipe(hole, start, radius=4.0, reach=88.0, heading=None):
    """A U-shaped lane; in turns the outer wall curls over like a wave. `reach` is how far its walls go up, in degrees.
    After a turn give the next lane higher rails, as for wall_ride()."""
    return HalfPipe(hole, start, radius, reach, heading)


def wall_ride(hole, start, degrees, radius, width=None, curl=2.7, reach=88.0, rise=0.0, heading=None):
    """A turn whose outer edge curls up into a wall, for balls that come in fast. Positive degrees turn left. Fast balls
    leave it a little above the floor: give the lane behind it higher rails, deck.rail(lane.stretch(0, 16), 2.4)."""
    track = WallRide(hole, start, _width(start, width), curl, reach, heading)
    return track.turn(degrees, radius, rise)


def tube(hole, start, radius=1.9, heading=None, down=0.0):
    """A closed pipe with a glass roof. The lane's rails lead beside its mouth, so aim well. `down` lets its first
    pieces fall by that many studs in all; or use straight(length, rise=-4)."""
    track = Tube(hole, start, radius, heading)
    if down:
        track.straight(max(6.0, down * 1.6), rise=-down)
    return track


def loop(hole, start, radius=6.0, width=None, side="right", booster=True, run_up=9.0, run_out=5.0, heading=None):
    """A looping; it comes out one track's width to the `side`. The booster in its run-up is as strong as it has to be
    for a ball that arrives slowly."""
    if radius < 4:
        raise ValueError("a loop needs a radius of at least 4")
    from . import gadgets

    track = Loop(hole, start, radius, min(_width(start, width, 5.0), 6.0), side, run_up, run_out, heading)
    track.power = 0.0
    if booster:
        length = 4 * int((run_up - 0.5) // 4)
        if length < 4:
            raise ValueError("the booster of a loop needs a run_up of at least 4.5 studs")
        need = track.speed_needed()
        track.power = round(max(0.4, (need**2 - 12.0**2) / (2 * DRIVE * length)), 2)
        gadgets.boost(hole, track.at(run_up - 0.3 - length / 2, lying=True), length, track.power)
    return track


def jump(hole, start, angle=20.0, speed=45.0, booster=True, width=None, length=None, heading=None):
    """A ramp that throws the ball with `speed` at `angle` degrees. The booster in front brings slow balls up to that
    speed; fast ones fly further. Build the next deck around jump.lands(y)."""
    if not 5 <= angle <= 45:
        raise ValueError("the angle of a jump is between 5 and 45 degrees")
    from . import gadgets

    ramp = length or max(6.0, 0.42 * angle)
    track = Jump(hole, start, _width(start, width), 1.2, heading)
    pads = 0
    if booster:
        # The ramp eats a part of the speed again.
        climb = Kick(0, ramp, angle, 0).rise
        need = speed**2 + 2 * GRAVITY * hole.gravity * climb + 2 * (7 + 0.55 * speed) * ramp
        pads = 8 if need > 2400 else 4
        gadget_power = round(max(0.3, (need - 12.0**2) / (2 * DRIVE * pads)), 2)
    track.straight((pads + 1.0 if booster else 1.0) + ramp)
    track.route._profile = Kick(track.length - ramp, ramp, angle, track.route.nodes[0][1])
    if booster:
        track.power = gadget_power
        gadgets.boost(hole, track.at(0.5 + pads / 2, lying=True), pads, gadget_power)
    return track.aim(angle, speed)
