"""Rails: the beams along the edges of lanes and tracks, as collision, as sculpted meshes and as plain parts.

What a rail looks like is data: see STYLES at the end. To add one, copy an entry and change its profile, colours and
ornament. Profiles are drawn in the plane across the rail: x leads away from the lane (0 is the face the ball hits),
y goes up from the floor. Add TOP to a height to measure it from the rail's upper edge instead.
"""

import math
from collections.abc import Callable
from dataclasses import dataclass

import mapbox_earcut
import numpy as np

from . import forms, frames
from .mesh import Mesh
from .parts import BALL, CYLINDER, Paint, Part
from .shading import hex_of, rgb, shade
from .shapes import UNTEXTURED, look_info
from .surface import beam_part

TOP = 100.0
WIDTH = 1.0  # every rail takes this much room beside the lane
SOLID = 2.0  # islands up to this radius are filled by their rail completely
SINK = 0.25  # how far beams reach below the floor, so that no light shines through
DROP = 1.2  # how far the collision's outer face reaches below the floor
LEAN = 0.13  # the collision's top rises outwards by this much: a ball that lands there rolls back into the lane


@dataclass(frozen=True)
class Layer:
    """One material of a rail."""

    outline: tuple  # corners (x, y, radius of the rounding), in order around the profile
    look: str = "painted"
    color: str | None = None
    vary: float = 0.03  # how much the colour differs from beam to beam
    gap: float = 0.03  # studs it is shorter than its beam at each end
    soft: float = 0.0  # length over which its ends taper off, for cushions of snow
    wave: float = 0.0  # height of slow waves along the top


@dataclass(frozen=True)
class RailStyle:
    layers: tuple
    blocks: tuple  # the part version: (x from, x to, y from, y to, colour, Roblox material)
    ornament: Callable  # makes what sits on the joints between two beams
    height: float = 1.2
    beam: float = 7.5  # usual length of a beam


@dataclass
class Ornament:
    """Meshes and parts around the middle of the rail's upper edge: +X leads away from the lane, -Z along the rail."""

    meshes: list
    parts: list


class Run:
    """One stretch of rail without a break.

    foot   where the inner face meets the floor, (n, 3)
    out    direction away from the lane, (n, 3), a little longer than 1 in bends so that the rail keeps its width
    up     which way the rail stands, (n, 3)
    height above the floor, (n,)
    room   how wide it is, (n,): two rails that stand back to back share the space, a small island is all rail
    ends   "round" or "flat" at the start and the end; flat ends touch another rail
    pegs   whether flat ends get an ornament
    """

    def __init__(self, foot, out, up, height, room=None, closed=False, ends=("round", "round"), pegs=(True, True)):
        self.closed, self.ends, self.pegs = closed, ends, pegs
        count = len(foot)
        columns = [
            np.asarray(foot, float),
            np.broadcast_to(np.asarray(out, float), (count, 3)),
            np.broadcast_to(np.asarray(up, float), (count, 3)),
            np.broadcast_to(np.asarray(height, float), count)[:, None],
            np.full(count, WIDTH)[:, None] if room is None else np.asarray(room, float)[:, None],
        ]
        table = np.concatenate(columns, axis=1)
        self.table = np.vstack([table, table[:1]]) if closed else table
        self.at = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(self.table[:, :3], axis=0), axis=1))])
        self.length = self.at[-1]

    @property
    def foot(self):
        return self.table[:, :3]

    def sample(self, at):
        """Rows of (foot, out, up, height, room) at distances along the run."""
        return np.stack([np.interp(at, self.at, column) for column in self.table.T], axis=1)

    def slimness(self, at):
        """1 along the rail, going down to 0 at a round end, as a circle seen from above."""
        slim = np.ones(len(at))
        for end, away in ((0, at), (1, self.length - at)):
            if not self.closed and self.ends[end] == "round":
                radius = min(WIDTH / 2, self.length / 2)
                slim = np.minimum(slim, np.sqrt(np.clip(1 - (1 - np.clip(away / radius, 0, 1)) ** 2, 0, 1)))
        return slim

    def end_marks(self):
        """Distances that draw the round ends."""
        marks = []
        radius = min(WIDTH / 2, self.length / 2)
        for end in (0, 1):
            if not self.closed and self.ends[end] == "round":
                away = radius * (1 - np.cos(np.radians([0, 30, 60, 90])))
                marks.extend(away if end == 0 else self.length - away)
        return marks

    def turns(self):
        """How many degrees the run turns at each of its corners."""
        steps = np.diff(self.foot, axis=0)
        steps /= np.linalg.norm(steps, axis=1, keepdims=True)
        cos = np.clip(np.einsum("ij,ij->i", steps[:-1], steps[1:]), -1, 1)
        inner = np.degrees(np.arccos(cos))
        ends = np.degrees(np.arccos(np.clip(steps[-1] @ steps[0], -1, 1))) if self.closed else 0.0
        return np.concatenate([[ends], inner, [ends]])


# Collision ------------------------------------------------------------------------------------------------------------


def strip(first, second, towards):
    """Two triangles between each pair of neighbours of two lines of points, their front facing `towards`."""
    count = len(first)
    vertices = np.concatenate([first, second])
    i = np.arange(count - 1)
    faces = np.concatenate([np.stack([i, i + 1, i + 1 + count], 1), np.stack([i, i + 1 + count, i + count], 1)])
    a, b, c = (vertices[faces[:, k]] for k in range(3))
    normal = np.cross(b - a, c - a)
    front = np.tile((towards[:-1] + towards[1:]) / 2, (2, 1))
    back = np.einsum("ij,ij->i", normal, front) < 0
    faces[back] = faces[back][:, ::-1]
    return vertices, faces[np.linalg.norm(normal, axis=1) > 1e-7]


def collide(hole, run, surface="Wall"):
    """Adds the inner face, the top and the outer face of a run to the hole's collision mesh."""
    at = np.unique(np.round(np.concatenate([run.at, run.end_marks()]), 6))
    rows = run.sample(at)
    foot, out, up, height, room = rows[:, :3], rows[:, 3:6], rows[:, 6:9], rows[:, 9:10], rows[:, 10:11]
    slim = run.slimness(at)[:, None]
    inner = foot + out * room / 2 * (1 - slim)
    outer = foot + out * room / 2 * (1 + slim)
    top = inner + up * height
    rim = outer + up * (height + LEAN * slim)
    for first, second, towards in ((inner, top, -out), (top, rim, up)):
        hole.triangles(*strip(first, second, towards), surface)

    # Where two rails fill a gap completely nothing can hit their outer faces.
    exposed = np.abs(room[:, 0] - WIDTH) < 0.02
    start = 0
    for stop in range(1, len(at) + 1):
        if stop == len(at) or not (exposed[stop - 1] and exposed[stop]):
            if stop - start >= 2:
                part = slice(start, stop)
                hole.triangles(*strip(rim[part], outer[part] - up[part] * DROP, out[part]), surface)
            start = stop


# Beams ----------------------------------------------------------------------------------------------------------------


def profile_points(outline):
    """Points and normals around a profile whose corners are (x, y, radius). Sharp corners appear twice."""
    corners = np.array([c[:2] for c in outline], float)
    radii = [c[2] for c in outline]
    area = np.sum(corners[:, 0] * np.roll(corners[:, 1], -1) - np.roll(corners[:, 0], -1) * corners[:, 1])
    if area < 0:
        corners, radii = corners[::-1], radii[::-1]
    points, normals = [], []
    for i, corner in enumerate(corners):
        before, after = corner - corners[i - 1], corners[(i + 1) % len(corners)] - corner
        long_before, long_after = np.linalg.norm(before), np.linalg.norm(after)
        before, after = before / long_before, after / long_after
        n0, n1 = np.array([before[1], -before[0]]), np.array([after[1], -after[0]])
        turn = math.atan2(before[0] * after[1] - before[1] * after[0], before @ after)
        if abs(turn) < 0.02:
            points.append(corner)
            normals.append(n1)
        elif radii[i] <= 0:
            points += [corner, corner]
            normals += [n0, n1]
        else:
            cut = min(radii[i] * math.tan(abs(turn) / 2), long_before * 0.49, long_after * 0.49)
            radius = cut / math.tan(abs(turn) / 2)
            middle = corner - before * cut - n0 * math.copysign(radius, turn)
            for t in np.linspace(0, 1, max(2, math.ceil(abs(math.degrees(turn)) / 24)) + 1):
                n = n0 * math.sin((1 - t) * abs(turn)) + n1 * math.sin(t * abs(turn))
                n /= np.linalg.norm(n)
                points.append(middle + n * math.copysign(radius, turn))
                normals.append(n)
    return np.array(points), np.array(normals)


def beams(run, usual):
    """Cuts a run into beams. Joints sit where bends begin and end, in the middle of tight corners, and in between so
    that beams have about the usual length. Returns the distances of the joints."""
    turns = run.turns()
    marks = []
    i, count = 0, len(turns)
    while i < count:
        if turns[i] < 1.0:
            i += 1
            continue
        j = i
        while j + 1 < count and turns[j + 1] >= 1.0:
            j += 1
        if turns[i : j + 1].sum() > 20:
            a, b = run.at[i], run.at[j]
            marks.extend([(a + b) / 2] if b - a < 3.2 else [a, b])
        i = j + 1
    marks = sorted(marks)
    edge = 0.0 if run.closed else min(WIDTH / 2, run.length / 2)
    if run.closed:
        marks = sorted({round(m % run.length, 4) for m in marks}) or [0.0]
        spans = list(zip(marks, [*marks[1:], marks[0] + run.length]))
    else:
        first = edge if run.ends[0] == "round" else 0.0
        last = run.length - (edge if run.ends[1] == "round" else 0.0)
        marks = [first] + [m for m in marks if first + 1.5 < m < last - 1.5] + [last]
        spans = list(zip(marks, marks[1:]))
    joints = []
    for a, b in spans:
        pieces = max(1, round((b - a) / usual))
        # Not all the same length, but the same every time the hole is built.
        cuts = [0.06 * math.sin(7.3 * a + 2.1 * k) if 0 < k < pieces else 0.0 for k in range(pieces)]
        joints.extend(a + (b - a) * (k + cuts[k]) / pieces for k in range(pieces))
    if not run.closed:
        joints.append(spans[-1][1])
    return joints


def _beam_mesh(run, layer, a, b, seed):
    """One layer of one beam between two distances along the run."""
    points, normals = profile_points(layer.outline)
    open_start = run.closed or a > 1e-6 or run.ends[0] != "round"
    open_stop = run.closed or b < run.length - 1e-6 or run.ends[1] != "round"
    gap = min(layer.gap, (b - a) / 5)  # short beams keep most of their length
    a, b = a + (gap if open_start else 0), b - (gap if open_stop else 0)
    bevel = min(0.05, (b - a) / 4)
    marks = [a, a + bevel, b - bevel, b]
    if layer.soft:
        reach = min(layer.soft, (b - a) / 2)
        for t in (0.12, 0.35, 0.65, 1.0):
            marks += [a + reach * t, b - reach * t]
    if layer.wave:
        marks.extend(np.linspace(a, b, max(2, round((b - a) / 1.3)) + 1))
    marks.extend(run.end_marks())
    laps = np.concatenate([run.at, run.at + run.length]) if run.closed else run.at
    marks.extend(laps)
    marks = np.unique(np.round([m for m in marks if a - 1e-9 <= m <= b + 1e-9], 5))
    marks = marks[np.concatenate([[True], np.diff(marks) > 0.012])]

    place = np.mod(marks, run.length) if run.closed else marks
    rows = run.sample(place)
    foot, out, up, height, room = rows[:, :3], rows[:, 3:6], rows[:, 6:9], rows[:, 9], rows[:, 10]
    slim = run.slimness(place)
    x, y = points[:, 0], points[:, 1]
    upper = y > TOP / 2
    tall = np.where(upper[None], height[:, None] + y[None] - TOP, y[None])
    if layer.wave:
        slow = np.sin(marks * 1.7 + seed) * 0.6 + np.sin(marks * 3.1 + 2.3 * seed) * 0.4
        tall = tall + np.where(upper[None], slow[:, None] * layer.wave, 0)
    middle = room[:, None] / 2
    across = middle + (x[None] * room[:, None] / WIDTH - middle) * slim[:, None]

    inset = np.where((np.abs(marks - a) < 1e-6) | (np.abs(marks - b) < 1e-6), bevel, 0.0)[:, None]
    if layer.soft:
        inset[:] = 0
        away = np.minimum(marks - a, b - marks) / min(layer.soft, (b - a) / 2)
        plump = np.sqrt(np.clip(1 - (1 - np.clip(away, 0, 1)) ** 2, 0.02, 1))[:, None]
        base = tall.min(axis=1, keepdims=True)
        tall = base + (tall - base) * plump
        across = middle + (across - middle) * (0.45 + 0.55 * plump)
    across, tall = across - normals[None, :, 0] * inset, tall - normals[None, :, 1] * inset
    vertices = foot[:, None] + out[:, None] * across[..., None] + up[:, None] * tall[..., None]

    outward = out / np.linalg.norm(out, axis=1, keepdims=True)
    directions = outward[:, None] * normals[None, :, :1] + up[:, None] * normals[None, :, 1:]
    count, around = len(marks), len(points)
    ring = np.arange(around)
    following = np.roll(ring, -1)
    solid = np.linalg.norm(points[following] - points, axis=1) > 1e-6
    ring, following = ring[solid], following[solid]
    row = np.arange(count - 1)[:, None] * around
    p, q, r, s = row + ring, row + following, row + around + following, row + around + ring
    faces = np.concatenate([np.stack([p, q, r], -1).reshape(-1, 3), np.stack([p, r, s], -1).reshape(-1, 3)])
    vertices, directions = vertices.reshape(-1, 3), directions.reshape(-1, 3)

    tile, _, _ = look_info(layer.look)
    along_profile = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    uvs = np.stack([np.tile(along_profile, count), np.repeat(marks, around)], axis=1) / (tile or 1)
    level = np.tile(np.where(upper, 1.0, np.clip(y / max(height.mean(), 0.1), -0.2, 1)), count)

    # Ends: the profile itself, filled.
    cap = mapbox_earcut.triangulate_float64(points, np.array([around])).reshape(-1, 3)
    ways = foot[-1] - foot[-2], foot[0] - foot[1]
    for start, way in (((count - 1) * around, ways[0]), (0, ways[1])):
        offset = len(vertices)
        vertices = np.vstack([vertices, vertices[start : start + around]])
        directions = np.vstack([directions, np.tile(way / np.linalg.norm(way), (around, 1))])
        uvs = np.vstack([uvs, points / (tile or 1) % 100])
        level = np.concatenate([level, level[start : start + around]])
        faces = np.vstack([faces, cap + offset])

    mesh = Mesh(layer.look, vertices, faces, directions, uvs if tile else None)
    _face_outwards(mesh)
    if layer.soft or layer.wave:
        soften(mesh)
    if layer.look in UNTEXTURED:
        tone = layer.vary * math.sin(12.9898 * seed + 78.233)
        mesh.colors = _gradient(layer.color, level, tone)
    return mesh


def _face_outwards(mesh):
    a, b, c = (mesh.vertices[mesh.faces[:, i]] for i in range(3))
    normal = np.cross(b - a, c - a)
    wanted = mesh.normals[mesh.faces].sum(axis=1)
    back = np.einsum("ij,ij->i", normal, wanted) < 0
    mesh.faces[back] = mesh.faces[back][:, ::-1]
    mesh.faces = mesh.faces[np.linalg.norm(normal, axis=1) > 1e-9]


def soften(mesh):
    """Gives a mesh the normals of its real, uneven shape."""
    keys = np.round(mesh.vertices / 1e-4).astype(np.int64)
    _, number = np.unique(keys, axis=0, return_inverse=True)
    number = number.reshape(-1)
    a, b, c = (mesh.vertices[mesh.faces[:, i]] for i in range(3))
    normal = np.cross(b - a, c - a)
    total = np.zeros((number.max() + 1, 3))
    for i in range(3):
        np.add.at(total, number[mesh.faces[:, i]], normal)
    total /= np.maximum(np.linalg.norm(total, axis=1, keepdims=True), 1e-12)
    mesh.normals = total[number]


def _gradient(color, level, tone):
    """Painted wood: a little darker and cooler at the foot, lighter and warmer at the top. RGBA per point."""
    steps = np.linspace(-0.2, 1.0, 13)
    ramp = np.array([shade(color, tone + 0.02 - 0.13 * (1 - max(s, 0)) ** 2, 0.06 * s) for s in steps])
    colors = np.stack([np.interp(level, steps, ramp[:, i]) for i in range(3)], axis=1)
    return np.concatenate([colors, np.ones((len(colors), 1))], axis=1)


def build(hole, run, style):
    """Everything of one run: collision, meshes and parts."""
    look = STYLES[style]
    collide(hole, run)
    joints = beams(run, look.beam)
    ends = list(zip(joints, joints[1:]))
    if run.closed:
        ends.append((joints[-1], joints[0] + run.length))
    elif ends:
        # The first and last beam include the round ends.
        ends[0] = (0.0, ends[0][1])
        ends[-1] = (ends[-1][0], run.length)
    for k, (a, b) in enumerate(ends):
        seed = 1.37 * k + 0.61 * run.foot[0, 0] + 0.23 * run.foot[0, 2]
        for layer in look.layers:
            if b - a > 0.3:
                tint = None if layer.look in UNTEXTURED else layer.color
                hole.scenery("rail", _beam_mesh(run, layer, a, b, seed), color=tint)
    _parts(hole, run, look)
    _ornaments(hole, run, look, joints)


def _ornaments(hole, run, look, joints):
    island = _middle_of_island(run)
    if island is not None:
        m = np.eye(4)
        m[:3, 3] = island[0] + [0, run.table[:, 9].mean(), 0]
        _add_ornament(hole, look, m, 1.0)
        return
    if run.closed:
        spots = [j % run.length for j in joints]
    else:
        spots = [j for j in joints if (j > 0.01 or run.pegs[0]) and (j < run.length - 0.01 or run.pegs[1])]
    rows = run.sample(np.array(spots))
    for at, row in zip(spots, rows):
        foot, out, up, height, room = row[:3], row[3:6], row[6:9], row[9], row[10]
        ahead = run.sample(np.array([min(at + 0.05, run.length)]))[0, :3]
        behind = run.sample(np.array([max(at - 0.05, 0.0)]))[0, :3]
        back = behind - ahead
        back /= np.linalg.norm(back)
        m = np.eye(4)
        side = out - back * (out @ back)
        side /= np.linalg.norm(side)
        # Keep the frame right-handed; ornaments look the same from both ends of the rail.
        above = np.cross(back, side)
        if above @ up < 0:
            back, above = -back, -above
        m[:3, 0], m[:3, 1], m[:3, 2] = side, above, back
        m[:3, 3] = foot + out * room / 2 + up * height
        _add_ornament(hole, look, m, min(room, WIDTH) / WIDTH)


def _add_ornament(hole, look, matrix, squeeze):
    ornament = _ornament(look.ornament)
    for mesh, color in ornament.meshes:
        hole.scenery("rail", mesh.transformed(matrix @ np.diag([squeeze, 1, 1, 1])), color=color)
    hole.scenery("rail", parts=[_placed(part, matrix, squeeze) for part in ornament.parts])


def _placed(part, matrix, squeeze):
    local = frames.to_matrix(part.frame)
    local[0, 3] *= squeeze
    return Part(part.shape, frames.to_frame(matrix @ local), part.size, part.paint)


def coarse(run, turn=22.0, sag=0.12):
    """Numbers of the corners the part version keeps: fewer, so that bends do not cost hundreds of parts."""
    return thin_out(run.table[:, :3], turn, sag, run.table[:, 9])


def thin_out(points, turn, sag, heights=None, keep=()):
    """Drops points of a 3D line where the straight connection stays within `sag` studs and `turn` degrees."""
    keep = set(keep)
    chosen, start, count = [0], 0, len(points)
    while start < count - 1:
        best = start + 1
        for stop in range(start + 2, count):
            if stop - 1 in keep:
                break
            inner = points[start + 1 : stop] - points[start]
            along = points[stop] - points[start]
            length = np.linalg.norm(along)
            if length < 1e-6:
                break
            off = inner - np.outer(inner @ along / length**2, along)
            first, last = points[start + 1] - points[start], points[stop] - points[stop - 1]
            cos = first @ last / (np.linalg.norm(first) * np.linalg.norm(last))
            level = heights is None or _straight(points, heights, start, stop)
            bends = math.degrees(math.acos(np.clip(cos, -1, 1)))
            if np.linalg.norm(off, axis=1).max() > sag or bends > turn or not level:
                break
            best = stop
        chosen.append(best)
        start = best
    return chosen


def _straight(points, heights, start, stop):
    """Whether the height changes evenly between two points."""
    at = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points[start : stop + 1], axis=0), axis=1))])
    even = np.interp(at, at[[0, -1]], heights[[start, stop]])
    return np.abs(heights[start : stop + 1] - even).max() < 0.05


def _parts(hole, run, look):
    if run.closed and _stump(hole, run, look):
        return
    table = run.table[coarse(run)]
    count = len(table)
    parts = []
    for k in range(count - 1):
        a, b = table[k], table[k + 1]
        # The blocks hang from the rail's upper edge, so that their tops meet where the height changes.
        top_a, top_b = a[:3] + a[6:9] * a[9], b[:3] + b[6:9] * b[9]
        along = top_b - top_a
        length = np.linalg.norm(along)
        if length < 0.05:
            continue
        along /= length
        out, up = a[3:6] + b[3:6], (a[6:9] + b[6:9]) / 2
        out = out - along * (out @ along)
        out /= np.linalg.norm(out)
        room, height = min(a[10], b[10]), max(a[9], b[9])
        longer = []
        for other, sign in ((table[k - 1] if k or run.closed else None, -1), (_after(table, k, run.closed), 1)):
            here = a if sign < 0 else b
            beyond = None if other is None else other[:3] + other[6:9] * other[9]
            longer.append(_overlap(beyond, here[:3] + here[6:9] * here[9], along * sign, out, up, room, height))
        lift = 0.012 * (k % 2)  # neighbours overlap a little; tops at the same height would flicker
        for x0, x1, y0, y1, color, material in look.blocks:
            tall = tuple(y - TOP if y > TOP / 2 else y - height for y in (y0, y1))
            across = (x0 * room / WIDTH, x1 * room / WIDTH)
            paint = Paint(color, material)
            parts.append(beam_part(top_a, top_b, out, up, across, (tall[0], tall[1] + lift), paint, *longer))
    hole.scenery("rail", parts=parts)


def _middle_of_island(run):
    """Centre, radius and lowest foot of a rail that is a small round island; None for all other rails."""
    if not run.closed:
        return None
    foot = run.foot[:-1]
    middle = foot.mean(axis=0)
    away = np.linalg.norm((foot - middle)[:, [0, 2]], axis=1)
    if away.max() > SOLID or np.ptp(away) > 0.15 or run.table[0, 3:6] @ (middle - foot[0]) < 0:
        return None
    return middle, away.mean(), foot[:, 1].min() - middle[1]


def _stump(hole, run, look):
    """The parts of a small round island: one cylinder for each block of the rail. Returns whether it is one."""
    island = _middle_of_island(run)
    if island is None:
        return False
    middle, radius, foot = island
    height = run.table[:, 9].mean()
    parts = []
    for x0, _, y0, y1, color, material in look.blocks:
        low, high = (height + y - TOP if y > TOP / 2 else y + foot for y in (y0, y1))
        size = 2 * (radius - min(x0, 0.0))
        frame = (middle[0], middle[1] + (low + high) / 2, middle[2], 0, 0, 90)
        parts.append(Part(CYLINDER, frame, (high - low, size, size), Paint(color, material)))
    hole.scenery("rail", parts=parts)
    return True


def _after(table, k, closed):
    if k + 2 < len(table):
        return table[k + 2]
    return table[1] if closed else None


def _overlap(beyond, corner, along, out, up, room, height):
    """How much longer a block has to be so that no gap opens towards its neighbour."""
    if beyond is None:
        return 0.0
    ahead = beyond - corner
    size = np.linalg.norm(ahead)
    if size < 1e-6:
        return 0.0
    ahead /= size
    longer = 0.0
    # The far side of a corner opens when the neighbour turns towards the lane, the foot when it turns upwards.
    for bend, reach in ((-(ahead @ out), room), (ahead @ up, height + SINK)):
        if bend > 0.01:
            longer = max(longer, reach * math.tan(min(math.asin(min(bend, 1.0)), 1.2) / 2))
    return longer


# Ornaments ------------------------------------------------------------------------------------------------------------

_made = {}


def _ornament(maker):
    if maker not in _made:
        _made[maker] = maker()
    return _made[maker]


def tinted(mesh, color, look="painted", dark=0.12):
    """A form in one colour that gets a little darker towards its foot."""
    y = mesh.vertices[:, 1]
    share = (y - y.min()) / max(np.ptp(y), 1e-6)
    low, high = shade(color, -dark), shade(color, 0.02, 0.04)
    colors = low + (high - low) * np.sqrt(share)[:, None]
    mesh.colors = np.concatenate([colors, np.ones((len(colors), 1))], axis=1)
    mesh.look = look
    return mesh


def _moved(mesh, x=0.0, y=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0):
    return mesh.transformed(frames.to_matrix((x, y, z, rx, ry, rz)))


def _rod(radius, low, high, color, material="SmoothPlastic", x=0.0, z=0.0):
    """An upright cylinder part."""
    return Part(
        CYLINDER, (x, (low + high) / 2, z, 0, 0, 90), (high - low, radius * 2, radius * 2), Paint(color, material)
    )


def _orb(radius, x, y, z, color, material="SmoothPlastic"):
    return Part(BALL, (x, y, z, 0, 0, 0), (radius * 2,) * 3, Paint(color, material))


def red_peg():
    dowel = forms.lathe([(0.34, -0.12), (0.34, 0.13), (0.2, 0.24)], bevel=0.09, segments=18)
    return Ornament([(tinted(dowel, "E4572E"), None)], [_rod(0.33, -0.2, 0.17, "E4572E")])


def log_post():
    trunk = forms.lathe([(0.47, -1.35), (0.47, 0.28)], bevel=0.1, segments=12)
    cap = forms.lathe([(0.3, 0.2), (0.53, 0.24), (0.5, 0.44), (0.26, 0.6)], bevel=0.14, segments=12)
    button = _moved(forms.lathe([(0.2, 0), (0.2, 0.1)], bevel=0.05, segments=10), -0.46, -0.3, 0, rz=90)
    return Ornament(
        [
            (tinted(trunk, "A8713F", dark=0.16), None),
            (tinted(cap, "F4F8FF", dark=0.07), None),
            (tinted(button, "E8465A"), None),
        ],
        [_rod(0.46, -1.3, 0.28, "A8713F", "Wood"), _rod(0.5, 0.26, 0.5, "F4F8FF")],
    )


def rope_wrap():
    turns = []
    for k in range(3):
        half, low, high = 0.5, -1.3, 0.05
        square = [(-half, low), (half, low), (half, high), (-half, high)]
        loop = forms.round_corners(np.array(square), 0.24, 3, closed=True)
        path = np.column_stack([loop[:, 0], loop[:, 1], np.full(len(loop), (k - 1) * 0.2 + 0.03 * (k % 2))])
        turns.append((tinted(forms.tube(path, 0.105, closed=True, segments=7), "E7CF9A", dark=0.14), None))
    knot = _moved(forms.ball((0.2, 0.17, 0.24), detail=3), -0.05, 0.13, 0, ry=25)
    block = beam_part(
        (0, -1.35, 0.3), (0, -1.35, -0.3), (1, 0, 0), (0, 1, 0), (-0.56, 0.56), (0, 1.46), Paint("DDBF85", "Fabric")
    )
    return Ornament([*turns, (tinted(knot, "E7CF9A"), None)], [block])


def bone_end():
    meshes = [forms.lathe([(0.23, -0.2), (0.17, 0.12), (0.2, 0.3)], bevel=0.06, segments=12)]
    meshes += [_moved(forms.ball((0.25, 0.24, 0.23), detail=4), x, 0.38, 0) for x in (-0.18, 0.18)]
    parts = [_rod(0.18, -0.1, 0.3, "E9E2CF")] + [_orb(0.25, x, 0.38, 0, "E9E2CF") for x in (-0.18, 0.18)]
    return Ornament([(tinted(m, "E9E2CF"), None) for m in meshes], parts)


def tin_clamp():
    band = _moved(forms.box((1.14, 1.42, 0.5), bevel=0.1), 0, -0.62)
    knob = forms.lathe([(0.24, 0.05), (0.24, 0.2), (0.14, 0.27)], bevel=0.05, segments=16)
    block = beam_part(
        (0, -1.33, 0.25), (0, -1.33, -0.25), (1, 0, 0), (0, 1, 0), (-0.57, 0.57), (0, 1.42), Paint("2C3168", "Metal")
    )
    return Ornament(
        [(tinted(band, "3A4183", "metallic"), None), (tinted(knob, "FF4FD8", "neon", dark=0), None)],
        [block, _rod(0.24, 0.05, 0.26, "FF4FD8", "Neon")],
    )


# Styles ---------------------------------------------------------------------------------------------------------------


def beam_outline(x0, x1, y0, y1, radius, foot=0.06):
    """A rectangle with round upper edges; the extra corners give its shading a place to change near the floor."""
    return (
        (x0, y0, 0),
        (x1, y0, 0),
        (x1, y1 - 0.75, 0),
        (x1, y1, radius),
        (x0, y1, radius),
        (x0, 0.45, 0),
        (x0, foot, 0),
    )


STYLES = {
    # Clover Hills: cream paint, red pegs.
    "painted_wood": RailStyle(
        layers=(Layer(beam_outline(0, WIDTH, -SINK, TOP, 0.2), color="F4EBD9"),),
        blocks=((0, WIDTH, -SINK, TOP, "F4EBD9", "WoodPlanks"),),
        ornament=red_peg,
    ),
    # Frosty Hollow: logs with a cushion of snow.
    "timber_snow": RailStyle(
        layers=(
            Layer(((0, -SINK, 0), (0.98, -SINK, 0.1), (1.0, TOP - 0.12, 0.3), (0, TOP - 0.12, 0.2)), "timber"),
            Layer(
                ((0.02, TOP - 0.24, 0.05), (1.03, TOP - 0.3, 0.05), (1.04, TOP + 0.14, 0.2), (0.0, TOP + 0.14, 0.17)),
                color="F4F8FF",
                vary=0.0,
                gap=0.42,
                soft=0.4,
                wave=0.05,
            ),
        ),
        blocks=((0, WIDTH, -SINK, TOP - 0.14, "A8713F", "Wood"), (0.0, 1.04, TOP - 0.16, TOP + 0.1, "F4F8FF", "Snow")),
        ornament=log_post,
        height=1.25,
    ),
    # Cannonball Cove: planks tied together with rope.
    "rope_planks": RailStyle(
        layers=(Layer(beam_outline(0, WIDTH, -SINK, TOP, 0.13), "planks", "C98F4E"),),
        blocks=((0, WIDTH, -SINK, TOP, "C08848", "WoodPlanks"),),
        ornament=rope_wrap,
        beam=6.5,
    ),
    # Midnight Manor: pale stones, bones at the joints.
    "stone_bone": RailStyle(
        layers=(Layer(beam_outline(0, WIDTH, -SINK, TOP, 0.27), color="C9C4DC", vary=0.045, gap=0.05, wave=0.03),),
        blocks=((0, WIDTH, -SINK, TOP, "C9C4DC", "Slate"),),
        ornament=bone_end,
        beam=2.7,
    ),
    # Neon Nebula: a tin channel with a glowing tube on top.
    "neon_tin": RailStyle(
        layers=(
            Layer(beam_outline(0, WIDTH, -SINK, TOP - 0.05, 0.16), "metal", "C9D2F0"),
            Layer(
                tuple(
                    (0.5 + 0.15 * math.cos(a), TOP + 0.15 * math.sin(a), 0.12) for a in np.radians(range(0, 360, 60))
                ),
                "neon",
                "22E3FF",
                vary=0,
                gap=0.0,
            ),
        ),
        blocks=((0, WIDTH, -SINK, TOP - 0.05, "C9D2F0", "Metal"), (0.35, 0.65, TOP - 0.1, TOP + 0.1, "22E3FF", "Neon")),
        ornament=tin_clamp,
        beam=8.5,
    ),
}


def rail_color(style):
    """The main colour of a style, for things that should match the rails."""
    first = STYLES[style].layers[0]
    return hex_of(rgb(first.color or "A8713F"))
