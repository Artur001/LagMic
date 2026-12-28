"""What a hole works out by itself: the way from tee to cup, the place for the spectators, the flight of the camera."""

import math

import numpy as np
import shapely
from scipy.ndimage import gaussian_filter1d
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

from . import outline
from .deckplan import OPEN
from .lines import directions, heading_of
from .worlds import WORLDS

CELL = 1.0  # studs between the points that are tried as stepping stones
GALLERY = 16.0, 8.0  # width and depth
STEP = 4.0  # distance between the points of the path
CAMERA_BACK, CAMERA_UP = 13.3, 7.0  # where the player's camera is, seen from the ball

# The way to the cup ---------------------------------------------------------------------------------------------------


class _Stones:
    """Stepping stones on everything the ball can roll on, and the steps between them."""

    def __init__(self):
        self.points, self.owner, self.rows, self.columns, self.costs, self.count = [], [], [], [], [], 0

    def add(self, points, owner):
        numbers = np.arange(self.count, self.count + len(points))
        self.points.append(np.asarray(points, float).reshape(-1, 3))
        self.owner.append(np.full(len(points), owner))
        self.count += len(points)
        return numbers

    def steps(self, a, b, costs):
        self.rows.append(np.atleast_1d(a))
        self.columns.append(np.atleast_1d(b))
        self.costs.append(np.broadcast_to(np.asarray(costs, float), np.atleast_1d(a).shape))

    def table(self):
        rows, columns, costs = (np.concatenate(v) for v in (self.rows, self.columns, self.costs))
        order = np.lexsort((costs, columns, rows))
        rows, columns, costs = rows[order], columns[order], costs[order]
        # Of two steps between the same stones the cheaper one stays.
        first = np.concatenate([[True], (np.diff(rows) != 0) | (np.diff(columns) != 0)])
        return csr_matrix((costs[first], (rows[first], columns[first])), (self.count, self.count))

    def route(self, start, goal):
        """Numbers of the stones on the best way, or None."""
        distance, before = dijkstra(self.table(), indices=start, return_predecessors=True)
        if not np.isfinite(distance[goal]):
            return None
        way = [goal]
        while way[-1] != start:
            way.append(before[way[-1]])
        return way[::-1]


def find_path(hole):
    """The best way on the floor from tee to cup: down the middle of the lanes, a point every four studs."""
    stones = _Stones()
    floors = []
    for number, deck in enumerate(hole.decks):
        floors.append(_floor_stones(stones, deck, number))
    offset = 0
    for track in hole.tracks:
        line = np.asarray(track.line, float)
        numbers = stones.add(line, len(hole.decks) + offset)
        offset += 1
        lengths = np.linalg.norm(np.diff(line, axis=0), axis=1)
        stones.steps(numbers[:-1], numbers[1:], lengths)
        stones.steps(numbers[1:], numbers[:-1], lengths * 3)
    points = np.concatenate(stones.points)
    owner = np.concatenate(stones.owner)
    tree = cKDTree(points)

    _connect_neighbours(stones, points, owner, tree)
    for deck, numbers in zip(hole.decks, floors):
        _connect_drops(stones, points, owner, deck, numbers)
    for a, b in _leaps(hole, points):
        near = tree.query_ball_point(a, 2.5) or [tree.query(a)[1]]
        stones.steps(near, np.full(len(near), tree.query(b)[1]), 4.0)

    start, goal = tree.query(hole.tee)[1], tree.query(hole.cup)[1]
    way = stones.route(start, goal)
    if way is None:
        raise ValueError(_explain_gap(hole, stones, points, start))
    return _tidy(hole, points[way], owner[way])


def _floor_stones(stones, deck, number):
    shape = deck.finished.shape
    x0, z0, x1, z1 = shape.bounds
    nx, nz = int((x1 - x0) / CELL) + 1, int((z1 - z0) / CELL) + 1
    gx, gz = np.meshgrid(x0 + (np.arange(nx) + 0.5) * CELL, z0 + (np.arange(nz) + 0.5) * CELL)
    flat = np.column_stack([gx.ravel(), gz.ravel()])
    inside = shapely.contains_xy(shape, flat)
    room = np.zeros(len(flat))
    room[inside] = shapely.distance(shapely.points(flat[inside]), shape.boundary)
    good = room > 0.6
    numbers = np.full(len(flat), -1)
    y = deck.height(flat[good])
    numbers[good] = stones.add(np.column_stack([flat[good, 0], y, flat[good, 1]]), number)
    heights = np.zeros(len(flat))
    heights[good] = y
    # Near a rail every step counts more, so that the way stays in the middle.
    toll = 1 + 2.5 * np.clip(1 - room / 4, 0, 1) ** 2
    slow = np.zeros(len(flat), bool)
    for patch in deck.patches:
        if patch.surface in ("Sand", "Mud", "Rough"):
            slow |= shapely.contains_xy(patch.shape, flat)
    toll[slow] *= 1.8

    table = numbers.reshape(nz, nx)
    index = np.arange(len(flat)).reshape(nz, nx)
    for dz, dx in ((0, 1), (1, 0), (1, 1), (1, -1), (1, 2), (2, 1), (1, -2), (2, -1)):
        a = index[: nz - dz, max(0, -dx) : nx - max(0, dx)].ravel()
        b = index[dz:, max(0, dx) : nx - max(0, -dx)].ravel()
        both = (table.ravel()[a] >= 0) & (table.ravel()[b] >= 0)
        a, b = a[both], b[both]
        climb = np.abs(heights[a] - heights[b])
        cost = math.hypot(dz, dx) * CELL * (toll[a] + toll[b]) / 2 + climb
        stones.steps(numbers[a], numbers[b], cost)
        stones.steps(numbers[b], numbers[a], cost)
    return numbers[good]


def _connect_neighbours(stones, points, owner, tree):
    """Decks and tracks that meet at the same height."""
    pairs = tree.query_pairs(2.4, output_type="ndarray")
    if not len(pairs):
        return
    a, b = pairs[:, 0], pairs[:, 1]
    meet = (owner[a] != owner[b]) & (np.abs(points[a, 1] - points[b, 1]) < 0.9)
    a, b = a[meet], b[meet]
    costs = np.linalg.norm(points[a] - points[b], axis=1)
    stones.steps(a, b, costs)
    stones.steps(b, a, costs)


def _connect_drops(stones, points, owner, deck, numbers):
    """Open edges and pipes from which the ball falls onto something lower."""
    plan = deck.finished
    edges = []
    for ring, kinds in zip(plan.rings, plan.kinds):
        for i, kind in enumerate(kinds):
            if kind == OPEN:
                edges.append((ring[i], ring[(i + 1) % len(ring)]))
    flat = points[:, [0, 2]]
    others = np.flatnonzero(owner != owner[numbers[0]])
    if not len(others):
        return
    below = cKDTree(flat[others])
    spots, reach = [], []
    if edges:
        line = shapely.multilinestrings(shapely.linestrings(np.array(edges)))
        near = numbers[shapely.distance(shapely.points(flat[numbers]), line) < 1.6]
        spots, reach = list(near), [4.5] * len(near)
    for mouth, _ in deck.pipes:
        x, z = mouth.centroid.coords[0]
        near = numbers[np.hypot(flat[numbers, 0] - x, flat[numbers, 1] - z) < 4.0]
        spots, reach = spots + list(near), reach + [4.0] * len(near)
    for number, radius in zip(spots, reach):
        found = others[below.query_ball_point(flat[number], radius)] if len(others) else []
        drop = points[number, 1] - points[found, 1]
        found = found[(drop > 0.5) & (drop < 30)]
        if len(found):
            stones.steps(np.full(len(found), number), found, 5 + np.linalg.norm(flat[found] - flat[number], axis=1))


def _leaps(hole, points):
    """Places the ball vanishes at or is shot from, and where it comes down: portals, cannons, hole.connect()."""
    found = [(a, b) for a, b in hole.links]
    for zone in hole._zones:
        if zone["kind"] == "Portal" and zone.get("link"):
            found.append((zone["pos"], hole._zones[zone["link"] - 1]["pos"]))
        elif zone["kind"] == "Cannon":
            muzzle = hole._zones[zone["link"] - 1] if zone.get("link") else zone
            back = np.cross(muzzle["right"], muzzle["up"])
            landing = _landing(points, np.array(muzzle["pos"], float), -back * zone["power"], hole.gravity)
            if landing is not None:
                found.append((zone["pos"], landing))
    return found


def _landing(points, start, velocity, gravity):
    """The first stone near a flight through the air."""
    tree = cKDTree(points)
    for t in np.arange(0.15, 6, 0.02):
        spot = start + velocity * t + [0, -95 * gravity * t * t / 2, 0]
        falling = velocity[1] - 95 * gravity * t < 0
        away, number = tree.query(spot)
        if falling and away < 1.5:
            return points[number]
    return None


def _explain_gap(hole, stones, points, start):
    reached = np.isfinite(dijkstra(stones.table(), indices=start))
    here = points[reached]
    x, y, z = here[np.linalg.norm(here - np.asarray(hole.cup), axis=1).argmin()]
    return (
        f"there is no way from the tee to the cup: the ball gets as far as ({x:.0f}, {y:.0f}, {z:.0f}). Join decks by "
        "starting a lane at another lane's end(), place portals and cannons before hole.island(), or describe a jump "
        "with hole.connect(from_, to)"
    )


def _tidy(hole, points, owner):
    """Smooth stretches with evenly spaced points; where the ball leaps, the stretches stay apart."""
    points = np.vstack([hole.tee, points[1:-1], hole.cup])
    owner = owner.copy()
    gaps = np.linalg.norm(np.diff(points[:, [0, 2]], axis=0), axis=1) > 3.5
    drops = np.abs(np.diff(points[:, 1])) > 1.2
    pieces = np.split(np.arange(len(points)), np.flatnonzero(gaps | drops) + 1)
    path = []
    for piece in pieces:
        line = points[piece]
        if len(line) == 1:
            path.append(line)
            continue
        length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        fine = np.linspace(0, length[-1], max(3, int(length[-1] / 0.5) + 1))
        dense = np.column_stack([np.interp(fine, length, line[:, i]) for i in range(3)])
        smooth = dense.copy()
        if len(dense) > 12:
            smooth[:, [0, 2]] = _softened(dense[:, [0, 2]], 5.0)
        on = owner[piece][np.clip(np.searchsorted(length, fine), 0, len(piece) - 1)]
        for number, deck in enumerate(hole.decks):
            own = on == number
            if own.any():
                smooth[own, 1] = deck.height(smooth[own][:, [0, 2]])
        count = max(1, round(length[-1] / STEP))
        path.append(smooth[np.round(np.linspace(0, len(fine) - 1, count + 1)).astype(int)])
    path = np.concatenate(path)
    path[0], path[-1] = hole.tee, hole.cup
    return [tuple(float(v) for v in point) for point in path]


def _softened(line, sigma):
    """A smoother line with the same two ends."""
    before, after = 2 * line[0] - line[1:30][::-1], 2 * line[-1] - line[-30:-1][::-1]
    longer = gaussian_filter1d(np.vstack([before, line, after]), sigma, axis=0, mode="nearest")
    return longer[len(before) : len(before) + len(line)]


# Views ----------------------------------------------------------------------------------------------------------------


def path_frames(hole):
    """The path as points and unit directions (x, z), for everything that must not stand in the way."""
    points = np.array(hole.path, float)
    flat = points[:, [0, 2]]
    ahead = np.vstack([flat[1:] - flat[:-1], flat[-1:] - flat[-2:-1]])
    length = np.linalg.norm(ahead, axis=1, keepdims=True)
    ahead = ahead / np.maximum(length, 1e-6)
    look = np.array([hole.look[0], hole.look[2]])
    ahead[0] = look / max(np.linalg.norm(look), 1e-6)
    return points, ahead


def in_view(hole, spots, radius, tops):
    """Which of these upright things (x, z; radius; height of the top) would stand between the camera and the ball."""
    points, ahead = path_frames(hole)
    spots = np.asarray(spots, float).reshape(-1, 2)
    radius, tops = np.broadcast_to(radius, len(spots)), np.broadcast_to(tops, len(spots))
    away = spots[:, None] - points[None, :, [0, 2]]
    behind = -(away[..., 0] * ahead[None, :, 0] + away[..., 1] * ahead[None, :, 1])
    aside = np.abs(away[..., 0] * -ahead[None, :, 1] + away[..., 1] * ahead[None, :, 0])
    line = points[None, :, 1] + np.clip(behind, 0, None) * CAMERA_UP / CAMERA_BACK
    near = (behind > -1) & (behind < CAMERA_BACK + 4 + radius[:, None])
    return (near & (aside < 3 + radius[:, None]) & (tops[:, None] > line - 0.5)).any(axis=1)


# Gallery --------------------------------------------------------------------------------------------------------------


def place_gallery(hole):
    """A platform for the avatars beside the second half of the way: close, but never in the picture of a player."""
    points, ahead = path_frames(hole)
    floor = shapely.union_all(
        [outline.grow(d.finished.shape, 1.0) for d in hole.decks] + [t.shape for t in hole.tracks]
    )
    middle = np.array(floor.centroid.coords[0])
    cup = np.array(hole.cup)[[0, 2]]
    best = None
    for share in np.linspace(0.45, 1.0, 9):
        i = min(int(share * (len(points) - 1) + 0.5), len(points) - 1)
        here, right = points[i, [0, 2]], np.array([-ahead[i][1], ahead[i][0]])
        for angle in (90, 70, 110, 50, 130, 0) if i > len(points) - 3 else (90, 70, 110):
            for side in (-1, 1):
                a = math.radians(angle)
                out = right * side * math.sin(a) + ahead[i] * math.cos(a)
                for reach in np.arange(9.0, 26.0, 1.5):
                    spot = here + out * reach
                    facing = heading_of(*(here * 0.6 + cup * 0.4 - spot)) if share > 0.7 else heading_of(*(-out))
                    pad = outline.rect(*spot, GALLERY[0], GALLERY[1], facing)
                    room = pad.distance(floor)
                    if room < 1.2:
                        continue
                    corners = np.array(pad.exterior.coords[:-1])
                    samples = np.vstack([corners, (corners + np.roll(corners, -1, 0)) / 2, [spot]])
                    y = points[i, 1] + 1.6
                    hidden = in_view(hole, samples, 0.5, y + 7).any()
                    score = room * 1.0 + 0.12 * np.linalg.norm(spot - cup) + (40 if hidden else 0)
                    score += 6 if (spot - middle) @ out < (here - middle) @ out else 0
                    score += 5 * abs(share - 0.8)
                    if best is None or score < best[0] - 1e-9:
                        best = score, spot, y, facing
                    break
    if best is None:
        raise ValueError("no room for the gallery next to the lanes: set hole.gallery = (x, y, z, 0, turn, 0) yourself")
    _, (x, z), y, facing = best
    return x, y, z, 0.0, facing, 0.0


def stand_name(course):
    """The prop of the gallery: every world has its own, the clubhouse and the test holes use the plain one."""
    return f"gallery_{course}" if course in WORLDS else "gallery"


def gallery_pad(hole, margin=0.0):
    """The ground plan of the gallery and its steps."""
    x, _, z, _, turn, _ = hole.gallery[:6]
    forward, _ = directions(math.radians(turn))
    x, z = np.array([x, z]) - forward * 1.8  # the steps are at the back
    return outline.rect(x, z, GALLERY[0] + 2 * margin, GALLERY[1] + 3.6 + 2 * margin, turn)


# Camera flight --------------------------------------------------------------------------------------------------------


def plan_flyover(hole):
    """Three to six pictures: the cup, then back along the way, last the view of the player on the tee."""
    points, ahead = path_frames(hole)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    count = int(np.clip(round(length[-1] / 28) + 2, 3, 6))
    views = []
    towards = _flat(ahead[max(0, len(points) - 3)])
    cup = np.array(hole.cup, float)
    side = 1 if _open_side(hole, cup, towards) else -1
    aside = np.array([-towards[2], 0, towards[0]]) * side
    views.append((cup - towards * 11 + aside * 6 + [0, 7.5, 0], cup + [0, 0.5, 0]))
    for k in range(1, count - 1):
        at = length[-1] * (1 - k / (count - 1))
        here = np.array([np.interp(at, length, points[:, i]) for i in range(3)])
        goal = np.array([np.interp(min(at + 26, length[-1]), length, points[:, i]) for i in range(3)])
        way = _flat(goal[[0, 2]] - here[[0, 2]])
        aside = np.array([-way[2], 0, way[0]]) * side
        views.append((here - way * 10 + aside * 5 * (-1) ** k + [0, 13, 0], goal))
    tee, look = np.array(hole.tee, float), _flat(np.array(hole.look)[[0, 2]])
    views.append((tee - look * (CAMERA_BACK + 1.5) + [0, CAMERA_UP + 1.2, 0], tee + look * 4 + [0, 0.5, 0]))
    return [tuple(float(v) for v in (*_clear(hole, eye), *target)) for eye, target in views]


def _flat(direction):
    direction = np.asarray(direction, float)
    return np.array([direction[0], 0, direction[1]]) / max(np.linalg.norm(direction), 1e-6)


def _open_side(hole, cup, towards):
    """Whether the right side of the cup is freer than the left."""
    away = np.array([-towards[2], towards[0]])
    spots = np.array([p["at"][:3:2] for p in hole._props if p["prop"] not in ("cup", "flag")], float).reshape(-1, 2)
    spots = spots[np.linalg.norm(spots - cup[[0, 2]], axis=1) < 22] - cup[[0, 2]]
    return (spots @ away > 0).sum() <= (spots @ away < 0).sum()


def _clear(hole, eye):
    """Lifts a camera until it is outside of every prop and above the land."""
    eye = np.array(eye, float)
    boxes = [(np.array(p["at"][:3], float), np.array(size) * p.get("scale", 1)) for p, size in hole.prop_sizes()]
    for _ in range(40):
        blocked = any(
            np.hypot(*(eye - at)[[0, 2]]) < max(size[0], size[2]) / 2 + 1.5
            and at[1] - 1 < eye[1] < at[1] + size[1] + 1.5
            for at, size in boxes
        )
        low = hole.land is not None and eye[1] < hole.land.height_at(eye[0], eye[2]) + 3
        if not blocked and not low:
            break
        eye[1] += 1.0
    return eye
