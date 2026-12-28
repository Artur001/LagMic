"""Looks for mistakes in finished holes and props, and says where they are and how to mend them.

Errors would break the game: a floor with a hole in it, a cup on a slope, land above a lane, a limit exceeded. Warnings
are things that usually look or play badly. Every message names the place as (x, z) or (x, y, z).
"""

import json
import math
import re
import shutil
import subprocess
import tempfile
from functools import cache

import numpy as np
import shapely
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh

from . import frames, outline
from .deckplan import OPEN, RAIL
from .finish import gallery_pad, in_view
from .hole import ASSETS
from .props import get_prop
from .worlds import WORLDS

ROOT = ASSETS.parent
# The limit, and what a good hole stays under.
LIMITS = {
    "collision": (4000, 3500, "collision triangles"),
    "parts": (900, 700, "parts (props included)"),
    "drawn": (150_000, 130_000, "triangles drawn (props included)"),
    "placed": (160, 150, "props"),
    "kilobytes": (250, 200, "KB in the hole file"),
}
EXTRAS = {"lights": 8, "sounds": 4, "effects": 10}
EFFECTS = (
    "torch candle chimney_smoke steam sparks embers fireflies pollen leaves bubbles mist splash_idle snow_gust "
    "ice_glitter magic_dust portal wind cannon_fuse stardust ghost_wisp confetti_idle"
).split()
STANDS = ("gallery", *(f"gallery_{world}" for world in WORLDS))
FURNITURE = ("cup", "flag", "tee_marker", *STANDS)
MOST = 4  # messages of one kind


class Report:
    def __init__(self):
        self.errors, self.warnings, self._counts = [], [], {}

    def error(self, text, kind=None):
        self._add(self.errors, text, kind)

    def warn(self, text, kind=None):
        self._add(self.warnings, text, kind)

    def _add(self, where, text, kind):
        """Messages of the same kind stop after a few, and nothing is said twice."""
        if text in where:
            return
        self._counts[kind or text] = count = self._counts.get(kind or text, 0) + 1
        if count <= MOST:
            where.append(text)


def spot(*place):
    return "(" + ", ".join(f"{float(v):.1f}".removesuffix(".0") for v in place) + ")"


# Props ----------------------------------------------------------------------------------------------------------------


def prop_warnings(prop):
    report = Report()
    if prop.triangle_count > 6500:
        report.warn(
            f"{prop.triangle_count} triangles are many for one prop; hero props stay under 6,000, others under 1,500"
        )
    if prop.part_count > 50:
        report.warn(f"{prop.part_count} parts are many for one prop: give small details parts=False")
    if prop.part_count == 0 and any(len(m.faces) for m in prop.meshes):
        report.warn("this prop has no parts, so nobody sees it before the art files are uploaded")
    return report.warnings


# Holes ----------------------------------------------------------------------------------------------------------------


def check_hole(hole, doc, size, thorough=True):
    """Numbers, errors and warnings of a finished hole. `size` is the length of its file in bytes."""
    report = Report()
    numbers = _numbers(hole, doc, size)
    for key, (limit, good, what) in LIMITS.items():
        if numbers[key] > limit:
            report.error(f"{numbers[key]} {what}, at most {limit} are allowed")
        elif numbers[key] > good:
            report.warn(f"{numbers[key]} {what}: try to stay under {good}")
    solid = Solid(doc["physics"])
    _cup_and_tee(hole, doc, solid, report)
    _floors(hole, solid, report)
    _joints(hole, solid, report)
    _rails(hole, solid, report)
    _land(hole, doc, report)
    _names(hole, doc, report)
    _gallery(hole, doc, report)
    _scenery(hole, doc, report)
    if thorough and not report.errors:
        _rolls(hole, doc, report)
    return {**numbers, "errors": report.errors, "warnings": report.warnings}


def _numbers(hole, doc, size):
    art = doc["art"]
    props = [get_prop(record["prop"]) for record in art["props"]]
    return {
        "collision": len(doc["physics"]["tris"]) // 4,
        "parts": sum(len(p["parts"]) for p in art["pieces"]) + sum(prop.part_count for prop in props),
        "drawn": sum(len(m.faces) for m in hole.meshes) + sum(prop.triangle_count for prop in props),
        "placed": len(props),
        "kilobytes": round(size / 1024),
    }


class Solid:
    """The triangles of a hole as the physics sees them, for test rays."""

    def __init__(self, physics):
        vertices = np.array(physics["verts"], np.float32).reshape(-1, 3)
        faces = np.array(physics["tris"], int).reshape(-1, 4)
        self.scene = rtcore_scene.EmbreeScene()
        TriangleMesh(self.scene, vertices, (faces[:, :3] - 1).astype(np.int32))

    def cast(self, origins, directions):
        """Distance to the first triangle (inf if there is none) and the direction it faces, for each ray."""
        origins = np.asarray(origins, np.float32).reshape(-1, 3)
        directions = np.broadcast_to(np.asarray(directions, np.float32), origins.shape).copy()
        found = self.scene.run(origins, directions, output=1)
        normals = found["Ng"] / np.maximum(np.linalg.norm(found["Ng"], axis=1, keepdims=True), 1e-9)
        # The ray tracer's normals point the other way round from ours.
        side = -1 if _embree_turns() else 1
        return np.where(found["primID"] >= 0, found["tfar"], np.inf), normals * side

    def floor(self, points, heights, above=0.7):
        """Height of the floor below each (x, z) point, and how much it faces up."""
        points = np.asarray(points, float).reshape(-1, 2)
        start = np.column_stack([points[:, 0], np.broadcast_to(heights, len(points)) + above, points[:, 1]])
        away, normals = self.cast(start, (0, -1, 0))
        return start[:, 1] - away, normals[:, 1]


@cache
def _embree_turns():
    """Whether the ray tracer reports normals against the order of the corners."""
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, np.array([[0, 0, 0], [0, 0, 1], [1, 0, 0]], np.float32), np.array([[0, 1, 2]], np.int32))
    up = scene.run(np.array([[0.2, 1, 0.2]], np.float32), np.array([[0, -1, 0]], np.float32), output=1)["Ng"][0][1]
    return up < 0


# What the ball touches ------------------------------------------------------------------------------------------------


def _cup_and_tee(hole, doc, solid, report):
    for name, place, reach in (("cup", hole.cup, 2.3), ("tee", hole.tee, 1.6)):
        x, y, z = place
        turn = np.radians(np.arange(0, 360, 15))
        ring = [(x, z)] + [(x + r * math.cos(a), z + r * math.sin(a)) for r in (reach / 2, reach) for a in turn]
        floor, _ = solid.floor(ring, y)
        off = np.abs(floor - y)
        if off.max() > 0.04:
            a, b = ring[int(off.argmax())]
            report.error(
                f"the floor around the {name} is not level: at {spot(a, b)} it is off by {min(off.max(), 9):.2f}. Keep "
                f"hills, slopes and edges {reach:g} studs away from it"
            )
    x, y, z = hole.cup
    turn = np.radians(np.arange(0, 360, 10))
    ways = np.column_stack([np.cos(turn), np.zeros(len(turn)), np.sin(turn)])
    away, _ = solid.cast(np.tile([x, y + 0.45, z], (len(ways), 1)), ways)
    if away.min() < 2.4:
        side = ways[int(away.argmin())]
        report.error(f"the cup is {away.min():.1f} studs from a wall towards {spot(side[0], side[2])}; it needs 2.4")
    for s in doc["physics"]["solids"]:
        if not s.get("mover") and _box_distance(s, (x, y + 0.5, z)) < 2.3:
            report.error(
                f"a {s['surface']} {s['shape'].lower()} at {spot(*s['pos'])} stands within 2.3 studs of the cup"
            )


def _box_distance(s, point):
    """Distance from a point to the box around a solid."""
    right, up = np.array(s["right"]), np.array(s["up"])
    local = np.stack([right, up, np.cross(right, up)]) @ (np.asarray(point) - s["pos"])
    return float(np.linalg.norm(np.maximum(np.abs(local) - s["half"], 0)))


def _floors(hole, solid, report):
    """Rains rays on every deck: there has to be a floor, at the right height, facing up."""
    for deck in hole.decks:
        shape = deck.finished.shape.buffer(-0.12)
        points = _grid(shape, 0.8)
        wanted = deck.height(points)
        found, up = solid.floor(points, wanted)
        off = np.abs(found - wanted)
        for i in np.flatnonzero(off > 0.12)[:: max(1, int((off > 0.12).sum() // 3))]:
            what = "a hole in the floor" if found[i] < wanted[i] else "something above the floor"
            other = [
                d.name for d in hole.decks if d is not deck and d.finished.shape.contains(shapely.Point(points[i]))
            ]
            tip = f"; {deck.name} and {other[0]} overlap there: draw both on one deck" if other else ""
            report.error(f"{what} of {deck.name} at {spot(points[i][0], wanted[i], points[i][1])}{tip}", "floor")
        for i in np.flatnonzero((off <= 0.12) & (up < 0.3))[:2]:
            report.error(f"the floor of {deck.name} faces down or is as steep as a wall at {spot(*points[i])}", "floor")


def _grid(shape, step):
    x0, z0, x1, z1 = shape.bounds
    gx, gz = np.meshgrid(np.arange(x0 + step / 2, x1, step), np.arange(z0 + step / 2, z1, step))
    points = np.column_stack([gx.ravel(), gz.ravel()])
    return points[shapely.contains_xy(shape, points)]


def _joints(hole, solid, report):
    """Where a lane goes on in another deck or track the floor must continue without a step or a gap."""
    for deck in hole.decks:
        for joint in deck.joints:
            a, b = joint.ends
            here = shapely.Point(joint.x, joint.z)
            to_deck = any(d is not deck and d.finished.shape.distance(here) < 0.2 for d in hole.decks)
            # Pipes have a round floor that meets a lane in the middle only.
            across = np.linspace(0.12, 0.88, 9)[:, None] if to_deck else np.linspace(0.42, 0.58, 3)[:, None]
            line = a + (b - a) * across
            ahead = np.array([-math.sin(math.radians(joint.heading)), -math.cos(math.radians(joint.heading))])
            rows = [solid.floor(line + ahead * step, joint.y)[0] for step in (-0.15, 0.02, 0.15)]
            step = max(np.abs(rows[2] - rows[0]).max(), np.abs(rows[1] - rows[0]).max())
            if step > 0.12:
                size = "a gap" if step > 5 else f"a step of {step:.2f}"
                report.error(
                    f"{size} where {deck.name} meets the next piece at {spot(joint.x, joint.y, joint.z)}: start the "
                    "next lane at end() of this one, with the same width"
                )


def _rails(hole, solid, report):
    """Walks along every rail and feels for the wall, from half a ball's height."""
    for deck in hole.decks:
        plan = deck.finished
        for ring, kinds, heights in zip(plan.rings, plan.kinds, plan.heights):
            after = np.roll(ring, -1, axis=0)
            rail = np.flatnonzero((kinds == RAIL) & (np.linalg.norm(after - ring, axis=1) > 0.3))
            if not len(rail):
                continue
            middle = (ring[rail] + after[rail]) / 2
            along = after[rail] - ring[rail]
            out = np.column_stack([along[:, 1], -along[:, 0]]) / np.linalg.norm(along, axis=1, keepdims=True)
            if not shapely.contains_xy(plan.shape, middle - out * 0.05).mean() > 0.5:
                out = -out
            y = (heights[rail] + np.roll(heights, -1)[rail]) / 2
            start = middle - out * 0.4
            for up in (0.35, 0.8):
                origin = np.column_stack([start[:, 0], y + up, start[:, 1]])
                away, _ = solid.cast(origin, np.column_stack([out[:, 0], np.zeros(len(out)), out[:, 1]]))
                for i in np.flatnonzero(away > 1.3):
                    if not _another_floor(hole, deck, middle[i]):
                        report.error(
                            f"no wall behind the rail of {deck.name} at {spot(middle[i][0], y[i], middle[i][1])}",
                            "rail",
                        )


def _another_floor(hole, deck, point):
    return any(d is not deck and d.finished.shape.distance(shapely.Point(point)) < 1.5 for d in hole.decks) or any(
        t.shape is not None and t.shape.distance(shapely.Point(point)) < 1.5 for t in hole.tracks
    )


def _land(hole, doc, report):
    if hole.land is None:
        report.warn("this hole has no land: call h.island()")
        return
    terrain = doc["terrain"]
    top = np.array(terrain["top"], float) / 10
    x = terrain["x0"] + 4 * (np.arange(len(top)) % terrain["nx"])
    z = terrain["z0"] + 4 * (np.arange(len(top)) // terrain["nx"])
    water = terrain.get("water")
    for deck in hole.decks:
        near = deck.finished.shape.buffer(1.0)
        columns = shapely.contains_xy(near, x, z) & (top > -900)
        if columns.any():
            floor = deck.height(np.column_stack([x, z])[columns])
            over = top[columns] - floor
            i = int(over.argmax())
            if over[i] > -0.8:
                report.error(
                    f"the land comes within {-over[i]:.1f} studs of the floor at {spot(x[columns][i], z[columns][i])}"
                )
        points = _grid(deck.finished.shape, 1.6)
        floor = deck.height(points)
        over = hole.land.height(points) - floor
        if over.max() > -0.7:
            report.error(
                f"the land rises above {deck.name} at {spot(*points[int(over.argmax())])}: lower the hill there"
            )
        if water is not None and (floor - water).min() < 0.5:
            i = int((floor - water).argmin())
            report.error(
                f"the water ({water:g}) stands as high as {deck.name} at {spot(points[i][0], floor[i], points[i][1])}: "
                "give island() a lower water="
            )


# What it looks like ---------------------------------------------------------------------------------------------------


@cache
def _sound_names():
    path = ROOT / "audio" / "out" / "sfx_index.json"
    return set(json.loads(path.read_text())["sounds"]) if path.exists() else None


@cache
def _surface_names():
    text = (ROOT / "src" / "shared" / "Physics" / "Surfaces.luau").read_text()
    return set(re.findall(r"\b([A-Z][A-Za-z]+)\b", text))


def _names(hole, doc, report):
    art, physics = doc["art"], doc["physics"]
    for key, limit in EXTRAS.items():
        inside = sum(len(get_prop(record["prop"]).doc.get(key, ())) for record in art["props"])
        count = len(art[key]) + inside
        if count > limit * 3:
            report.error(f"{count} {key}, at most {limit * 3} are possible")
        elif len(art[key]) > limit:
            report.warn(f"{len(art[key])} {key}: at most {limit} per hole")
    for effect in art["effects"]:
        if effect["effect"] not in EFFECTS:
            report.error(f"there is no effect {effect['effect']!r}; choose one of {', '.join(EFFECTS)}")
    sounds = _sound_names()
    for sound in art["sounds"]:
        if sounds is not None and sound["sound"] not in sounds:
            report.error(f"there is no sound {sound['sound']!r}; see audio/out/sfx_index.json")
    for name in {s["surface"] for s in physics["solids"]} | set(physics["surfaces"]):
        if name not in _surface_names():
            report.error(f"there is no surface {name!r}; see src/shared/Physics/Surfaces.luau")
    for number, zone in enumerate(physics["zones"], 1):
        if zone["kind"] == "Portal" and not 1 <= zone.get("link", 0) <= len(physics["zones"]):
            report.error(f"portal {number} at {spot(*zone['pos'])} leads nowhere: h.link(portal, exit)")
    movers = [(physics["solids"], "mover", len(physics["movers"]))]
    movers += [
        (art[key], "mover", len(physics["movers"])) for key in ("pieces", "props", "lights", "effects", "sounds")
    ]
    movers += [(art[key], "decor", len(art["movers"])) for key in ("pieces", "props", "lights", "effects", "sounds")]
    for records, key, count in movers:
        if any(record.get(key, 0) > count for record in records):
            report.error(f"something rides on {key} {max(r.get(key, 0) for r in records)}, but there are only {count}")


def _gallery(hole, doc, report):
    x, y, z = hole.gallery[:3]
    pad = gallery_pad(hole, 0.3)
    for deck in hole.decks:
        shared = deck.finished.shape.buffer(0.8) & pad
        if shared.is_empty:
            continue
        floor = deck.height([shared.representative_point().coords[0]])[0]
        if y - 5 < floor < y + 9:
            report.error(f"the gallery at {spot(x, z)} stands in {deck.name}: set h.gallery = (x, y, z, 0, turn, 0)")
    corners = np.array(outline.rect(x, z, 16, 8, hole.gallery[4]).exterior.coords)[:-1]
    if in_view(hole, corners, 0.3, y + 7).any():
        report.warn("the gallery stands between the camera and the ball: set h.gallery = (x, y, z, 0, turn, 0)")
    for name, at in in_the_way(hole.gallery, doc["art"]["props"]):
        report.error(f"{name} at {spot(*at)} stands in the gallery, where the avatars are: move one of them")


def in_the_way(gallery, placements):
    """The props that reach into the room above the gallery: up to twelve avatars stand there, 6 high."""
    base, turn = np.array(gallery[:3]), frames.rotation(0, gallery[4], 0)
    found = []
    for record in placements:
        prop, scale, at = get_prop(record["prop"]), record.get("scale", 1.0), record["at"]
        if record["prop"] in STANDS or not prop.meshes or math.dist(at[:3], base) > math.hypot(*prop.size) * scale + 11:
            continue
        points = np.vstack([np.vstack([m.vertices, m.vertices[m.faces].mean(axis=1)]) for m in prop.meshes])
        points = ((points * scale) @ frames.rotation(*at[3:6]).T + at[:3] - base) @ turn
        inside = (np.abs(points[:, 0]) < 7.4) & (np.abs(points[:, 2]) < 3.4) & (points[:, 1] > 0.4) & (points[:, 1] < 6)
        if inside.sum() > 3:
            found.append((record["prop"], at[:3]))
    return found


def _scenery(hole, doc, report):
    """Props that stand in the way, in the picture or in the air."""
    for record in doc["art"]["props"]:
        name = record["prop"]
        if name in FURNITURE or record.get("mover") or record.get("decor"):
            continue
        prop, scale = get_prop(name), record.get("scale", 1.0)
        x, y, z = record["at"][:3]
        wide, tall = max(prop.size[0], prop.size[2]) * scale, prop.size[1] * scale
        narrow = min(prop.size[0], prop.size[2]) * scale / 2
        here = shapely.Point(x, z)
        on_deck = [d for d in hole.decks if d.finished.shape.contains(here)]
        level = min((abs(y - d.height([(x, z)])[0]) for d in on_deck), default=9)
        if on_deck and level < 1.5 and not prop.solids and tall > 0.4:
            report.warn(f"{name} at {spot(x, z)} stands on the lane but is not solid: balls roll through it", "in lane")
        elif not on_deck and not prop.solids and tall > 0.7:
            for deck in hole.decks:
                if deck.finished.shape.distance(here) < narrow * 0.7:
                    floor = deck.height([(x, z)])[0]
                    if y < floor + 1.5 and y + tall > floor + 1.6:
                        report.warn(f"{name} at {spot(x, z)} reaches into {deck.name}", "in lane")
        if hole.land is not None and hole.land.shape.contains(here) and not on_deck:
            gap = y - hole.land.height_at(x, z)
            if 0.35 < gap < 2.5 and wide < 14:
                report.warn(f"{name} at {spot(x, y, z)} floats {gap:.1f} above the ground: use h.stand()", "floating")
            elif gap < -0.45 * tall - 0.4:
                report.warn(f"{name} at {spot(x, y, z)} is sunk {-gap:.1f} into the ground", "floating")
        if tall > 3 and not prop.solids and in_view(hole, [(x, z)], narrow * 0.7, y + tall)[0]:
            report.warn(f"{name} at {spot(x, z)} hides the ball from the player's camera", "view")


# Rolling balls --------------------------------------------------------------------------------------------------------


def _rolls(hole, doc, report):
    """Hits balls from the tee and along the way with the physics of the game, and watches where they go."""
    rosim = shutil.which("rosim")
    if rosim is None:
        report.warn("rosim is not installed, so no balls were rolled")
        return
    path = np.array(hole.path, float)
    look = math.degrees(math.atan2(hole.look[2], hole.look[0]))
    starts = [(*hole.tee, look + turn, power) for turn in range(-60, 61, 10) for power in (0.5, 0.75, 1.0)]
    for a, b in zip(path[2:-2:3], path[3:-1:3]):
        if np.linalg.norm(b - a) < 8:
            way = math.degrees(math.atan2(b[2] - a[2], b[0] - a[0]))
            starts += [(*a, way + turn, power) for turn in (-35, 0, 35) for power in (0.4, 0.65)]
    starts = [[*map(float, s[:3]), math.cos(math.radians(s[3])), math.sin(math.radians(s[3])), s[4]] for s in starts]
    with tempfile.TemporaryDirectory() as folder:
        files = [f"{folder}/hole.json", f"{folder}/starts.json"]
        for name, data in zip(files, (doc, starts)):
            with open(name, "w") as out:
                json.dump(data, out)
        done = subprocess.run(
            [rosim, "content/golfkit/roll.luau", *files], cwd=ROOT, capture_output=True, text=True, timeout=120
        )
    if done.returncode:
        report.error(f"the physics cannot load this hole: {(done.stderr or done.stdout).strip()[-400:]}")
        return
    for start, line in zip(starts, done.stdout.splitlines()):
        _follow(hole, start, np.array(json.loads(line), float).reshape(-1, 3), report)


def _follow(hole, start, way, report):
    """A ball may leave a lane only through a place without a rail, and never through the floor."""
    if not len(way):
        return
    flat = way[:, [0, 2]]
    for deck in hole.decks:
        inside = shapely.contains_xy(deck.finished.shape.buffer(-0.3), flat)
        if not inside.any():
            continue
        inside &= np.linalg.norm(flat - np.array(hole.cup)[[0, 2]], axis=1) > 2.4  # it may well fall into the cup
        if not inside.any():
            continue
        depth = way[inside, 1] - 0.5 - deck.height(flat[inside])
        sunk = np.flatnonzero((depth < -0.25) & (depth > -deck.thickness))
        if len(sunk):
            x, y, z = way[np.flatnonzero(inside)[sunk[0]]]
            report.error(f"a ball got into the floor of {deck.name} at {spot(x, y, z)}", "through")
            return
    lanes = shapely.union_all(
        [d.finished.shape for d in hole.decks] + [t.shape for t in hole.tracks if t.shape is not None]
    )
    outside = np.flatnonzero(~shapely.contains_xy(lanes.buffer(1.0), flat))
    if not len(outside) or outside[0] == 0 or start[5] > 0.95:
        return
    if np.linalg.norm(flat[: outside[0]] - np.array(hole.cup)[[0, 2]], axis=1).min() < 3:
        return  # a fast ball hops off the far edge of the cup
    last = flat[outside[0] - 1]
    for deck in hole.decks:
        for ring, kinds in zip(deck.finished.rings, deck.finished.kinds):
            sides = shapely.linestrings(np.stack([ring, np.roll(ring, -1, axis=0)], axis=1))
            flight = shapely.LineString([last, flat[outside[0]]])
            cut = np.flatnonzero(shapely.intersects(sides, flight))
            if len(cut) and kinds[cut[0]] == RAIL and not (kinds[cut] == OPEN).any():
                x, z = shapely.intersection(sides[cut[0]], flight).centroid.coords[0]
                report.warn(
                    f"a ball hit with {start[5]:.0%} from {spot(start[0], start[2])} jumps over the rail of "
                    f"{deck.name} near {spot(x, z)}: make the rail higher there (deck.rail) or the "
                    "slope before it gentler",
                    "jump",
                )
                return
