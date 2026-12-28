"""The modelling language for props: every call adds a solid twice, as a sculpted mesh and as ordinary Roblox parts.

    @prop("milk_stool")
    def milk_stool(p):
        p.cylinder(1.2, 0.4, at=(0, 1.8, 0), color="B27C48", material="Wood", solid="Wood")
        for _ in p.repeat_circle(3, radius=0.7):
            p.cylinder(0.18, 1.7, foot=(0, 0, 0), color="F4EBD9")

Positions are studs in the prop's own space: origin on the ground in the middle, Y up, front towards -Z. All functions and
the list of style words are explained with pictures in PROPS.md.
"""

import json
import math
import zlib
from collections.abc import Callable
from contextlib import contextmanager
from dataclasses import dataclass, field, fields, replace

import numpy as np
import shapely
import shapely.affinity

from . import forms, frames, glyphs, shading
from .forms import Lump
from .hole import ASSETS, SOLID_SHAPES, mover_record
from .mesh import Mesh, merge
from .parts import BALL, BLOCK, CYLINDER, WEDGE, Paint, PaintTable, Part, part_row

# Size of a texture tile, Roblox material and, for textures that bring their own colour, that colour.
# assets/looks.json has the last word on size and material.
LOOKS = {
    "painted": (None, "SmoothPlastic", None),
    "gloss": (None, "Plastic", None),
    "metallic": (None, "Metal", None),
    "neon": (None, "Neon", None),
    "glass": (None, "Glass", None),
    "clear": (None, "SmoothPlastic", None),  # much more to see through than glass: bubbles, ice around a ball
    "turf": (8, "Grass", None),
    "rough": (8, "LeafyGrass", None),
    "planks": (8, "WoodPlanks", None),
    "fabric": (4, "Fabric", None),
    "shingles": (6, "RoofShingles", None),
    "panels": (8, "Metal", None),
    "tiles": (8, "CeramicTiles", None),
    "metal": (4, "Metal", None),
    "timber": (6, "Wood", "B27C48"),
    "bark": (4, "Wood", "6E4B34"),
    "hay": (4, "Sand", "E3BE62"),
    "stone": (8, "Slate", "A9A79E"),
    "cobble": (8, "Cobblestone", "A39C92"),
    "brick": (8, "Brick", "B4614A"),
    "rock": (12, "Rock", "8F8A84"),
    "dirt": (8, "Ground", "A67B52"),
    "moon": (12, "Sandstone", "8A8FB5"),
    "sand": (8, "Sand", "F2D49B"),
    "snow": (8, "Snow", "F4F8FF"),
    "ice": (8, "Ice", "A9DDF5"),
    "lava": (8, "CrackedLava", "FF7A2E"),
    "water": (12, "Glass", "1FA6A0"),
}
UNTEXTURED = ("painted", "gloss", "metallic", "neon", "glass", "clear")
# Looks that neither throw a shadow nor hide what is inside them.
_CLEAR = ("neon", "glass", "clear")
# How much one sees through their parts; the meshes have it from assets/looks.json.
_SEE_THROUGH = {"glass": 0.35, "clear": 0.7}
# Every solid with one of these looks shows another spot of the texture, as if sawn from a different place.
_CUT_FROM_STOCK = ("timber", "bark", "hay", "stone", "rock", "dirt", "fabric", "metal")


def look_info(look):
    """(tile size in studs or None, Roblox material, own colour or None) of a look."""
    if look not in LOOKS:
        raise ValueError(f"there is no look called {look!r}; choose one of {', '.join(LOOKS)}")
    tile, material, own = LOOKS[look]
    path = ASSETS / "looks.json"
    if path.exists():
        entry = _looks_file(path, path.stat().st_mtime_ns).get(look, {})
        material = entry.get("material", material)
        tile = entry.get("studs", tile) if tile else None
    return tile, material, own


_looks_cache = {}


def _looks_file(path, stamp):
    if stamp not in _looks_cache:
        _looks_cache.clear()
        _looks_cache[stamp] = json.loads(path.read_text())
    return _looks_cache[stamp]


@dataclass(frozen=True)
class Style:
    """How a solid looks and behaves. Every word may be given to a solid, or to a group for everything in it."""

    color: str | None = None  # cream, or no tint at all for textures that bring their own colour
    gradient: tuple | None = None  # (bottom, top) colours; without it a gentle one is made from `color`
    look: str = "painted"
    material: str | None = None  # Roblox material of the part version, if not the usual one of the look
    parts: bool | list = True  # False: mesh only. A list of block(), rod() ...: these instead of the automatic ones
    mesh: bool = True  # False: part version only
    solid: str | None = None  # surface name: the ball collides with it
    power: float = 1.0  # strength of a solid that pushes
    tint: bool | float = False  # takes the tint of the placement; `color` is what it has without one. 0.4: that much of it
    decor: int = 0  # moves with a motion from decor()
    piece: str = ""  # own name for the piece in the prop file
    wobble: float = 0.0  # share by which size, angle and surface are off, 0.01 to 0.03 looks handmade
    vary: float = 0.0  # how much the colour differs from its neighbours, 0.02 to 0.05
    warp: Callable | None = None  # bends the mesh by hand: points in the solid's own space -> points
    tile: float | None = None  # studs per texture tile, if not the usual one of the look
    grain: str = "y"  # axis along which the pattern of a texture runs

    @property
    def paint(self):
        return self.color or ("FFFFFF" if look_info(self.look)[2] else "F4EBD9")

    @property
    def separate(self):
        """The colour, if it belongs to the whole piece instead of its corners: tints and textures."""
        return self.paint if self.tint or self.look not in UNTEXTURED else None


_STYLE_WORDS = {f.name for f in fields(Style)}


# Own part versions ------------------------------------------------------------------------------------------------


@dataclass(frozen=True)
class Stand:
    """One Roblox part of an own part version, relative to the solid it stands in for."""

    shape: str
    size: tuple
    matrix: np.ndarray
    color: object = None
    material: str | None = None


def _place(at=(0, 0, 0), rot=(0, 0, 0)):
    return frames.to_matrix((*at, *rot))


def block(size, at=(0, 0, 0), rot=(0, 0, 0), color=None, material=None):
    return Stand(BLOCK, tuple(size), _place(at, rot), color, material)


def wedge(size, at=(0, 0, 0), rot=(0, 0, 0), color=None, material=None):
    """Tall at its back (+Z), slopes down to its front."""
    return Stand(WEDGE, tuple(size), _place(at, rot), color, material)


def orb(radius, at=(0, 0, 0), rot=(0, 0, 0), color=None, material=None):
    """A ball, or an egg with three radii."""
    size = tuple(float(r) * 2 for r in np.broadcast_to(radius, 3))
    return Stand(BALL, size, _place(at, rot), color, material)


def rod(radius, height, at=(0, 0, 0), rot=(0, 0, 0), color=None, material=None):
    """An upright cylinder."""
    return Stand(CYLINDER, (height, radius * 2, radius * 2), _place(at, rot) @ _UPRIGHT, color, material)


def triangle(corners, depth, color=None, material=None):
    """A flat triangle from three (x, y) corners, `depth` thick, made of one or two wedges. Returns a list."""
    return [replace(one, color=color, material=material) for one in _triangle_wedges(np.asarray(corners, float), depth)]


# Turns the X axis up: a Roblox cylinder lies on its side.
_UPRIGHT = frames.to_matrix((0, 0, 0, 0, 0, 90))
# Turns the Y axis of a solid to another axis.
_AXES = {"x": (0, 0, -90), "y": (0, 0, 0), "z": (90, 0, 0)}


@dataclass
class Item:
    """One finished solid in the prop's space."""

    mesh: Mesh | None
    parts: list
    style: Style


@dataclass
class Prop:
    """A finished prop, as holes and the art files need it."""

    name: str
    file: str
    size: tuple
    solids: list  # {shape, surface, frame, size, power}, relative to the prop
    meshes: list
    doc: dict = field(repr=False)

    def to_dict(self):
        return self.doc

    @property
    def part_count(self):
        return sum(len(piece["parts"]) for piece in self.doc["pieces"])

    @property
    def triangle_count(self):
        return sum(len(mesh.faces) for mesh in self.meshes)

    def write(self, folder=ASSETS / "props"):
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / f"{self.name}.json"
        path.write_text(json.dumps(self.doc, separators=(",", ":")) + "\n")
        return path


class PropBuilder:
    """See the top of this file and PROPS.md."""

    def __init__(self, name, file="core"):
        self.name, self.file = name, file
        self.random = np.random.default_rng(zlib.crc32(name.encode()))
        # The whole mesh is pushed out of true by this share of its size. Set to 0 where the ball touches it.
        self.handmade = 0.006
        # For a round room that is open to the front: middle and radii of its wall, ((x, y, z), (x, y, z)).
        self.cave = None
        self.solids = []
        self._items, self._decor = [], []
        self._lights, self._effects, self._sounds = [], [], []
        self._matrix, self._style = np.eye(4), Style()

    # Grouping -----------------------------------------------------------------------------------------------------

    @contextmanager
    def group(self, at=(0, 0, 0), rot=(0, 0, 0), scale=1.0, **style):
        """Everything inside is placed relative to this frame and starts from these style words."""
        before = self._matrix, self._style
        self._matrix = self._matrix @ _place(at, rot) @ np.diag([scale, scale, scale, 1.0])
        self._style = self._styled(style)
        try:
            yield self
        finally:
            self._matrix, self._style = before

    def mesh_only(self):
        """A section that exists in the sculpted version only."""
        return self.group(parts=False)

    def parts_only(self):
        """A section that exists in the part version only."""
        return self.group(mesh=False)

    def array(self, count, step):
        """Runs the loop body `count` times in a row, `step` apart, the row centred on the origin."""
        step = np.asarray(step, float)
        for i in range(count):
            with self.group(at=step * (i - (count - 1) / 2)):
                yield i

    def repeat_circle(self, count, radius=0.0, axis="y", start=0.0, sweep=360.0):
        """Runs the loop body `count` times, turned around an axis; `radius` moves it outwards.

        Around "y" outwards is the front (-Z), around "z" it is up, around "x" it is up as well.
        """
        out = {"y": (0, 0, -1), "z": (0, 1, 0), "x": (0, 1, 0)}[axis]
        step = sweep / count if abs(sweep) >= 360 else sweep / max(count - 1, 1)
        for i in range(count):
            turn = start + step * i
            with self.group(rot={"x": (turn, 0, 0), "y": (0, turn, 0), "z": (0, 0, turn)}[axis]):
                with self.group(at=np.multiply(out, radius)):
                    yield i

    def mirror(self, axis="x"):
        """Runs the loop body twice: as written, then mirrored. The loop variable is 1, then -1."""
        flip = np.eye(4)
        flip["xyz".index(axis), "xyz".index(axis)] = -1
        for side in (1, -1):
            before = self._matrix
            self._matrix = before if side > 0 else before @ flip
            try:
                yield side
            finally:
                self._matrix = before

    # Solids -------------------------------------------------------------------------------------------------------

    def box(self, size, at=(0, 0, 0), rot=(0, 0, 0), foot=None, bevel=None, taper=None, bend=None, twist=None, **style):
        """A block with rounded edges.

        `foot` places it by the middle of its underside instead of its centre. `taper` is the size of the top as a share
        of the bottom (one number or one for x and one for z), `bend` rolls it up along its longest side in degrees, or
        (degrees, "x", "y") to say along which axis and towards which one, `twist` turns the top.
        """
        size = tuple(float(s) for s in size)
        style = self._styled(style)
        if bevel is None:
            bevel = min(max(min(size) * 0.12, 0.06), 0.35)
        cells, changes, stands = [1, 1, 1], [], [Stand(BLOCK, size, np.eye(4))]
        if taper is not None:
            scale = np.broadcast_to(np.asarray(taper, float), 2)
            changes.append(lambda q: forms.taper(q, 1, -size[1] / 2, size[1] / 2, scale))
            stands = _tapered_blocks(size, scale)
        if twist:
            cells[1] = max(cells[1], math.ceil(abs(twist) / 12))
            changes.append(lambda q: forms.twist(q, 1, twist, size[1]))
        if bend:
            degrees, axis, towards = self._bend_axes(bend, size)
            length = size[axis]
            cells[axis] = max(cells[axis], math.ceil(abs(degrees) / 10))
            changes.append(lambda q: forms.bend(q, axis, towards, degrees, length))
            stands = _bent_blocks(size, axis, towards, degrees)
        tile, grain = self._texture(style)
        mesh = forms.box(size, bevel, cells=cells, tile=tile, grain=grain) if style.mesh else None
        for change in changes:
            mesh = mesh and forms.deform(mesh, change)
        solid = [("Box", size, np.eye(4))]
        self._add(
            mesh, stands, solid, at if foot is None else foot, rot, style, lift=0 if foot is None else size[1] / 2
        )

    @staticmethod
    def _bend_axes(bend, size):
        if isinstance(bend, tuple):
            return bend[0], "xyz".index(bend[1]), "xyz".index(bend[2])
        axis = int(np.argmax(size))
        return bend, axis, 2 if axis == 1 else 1

    def cylinder(
        self, radius, height, at=(0, 0, 0), rot=(0, 0, 0), foot=None, axis="y", bevel=None, segments=None, **style
    ):
        """A rod or disc with rounded rims, standing up unless `axis` says "x" or "z"."""
        self.frustum(radius, radius, height, at, rot, foot, axis, bevel, segments, **style)

    def cone(self, radius, height, at=(0, 0, 0), rot=(0, 0, 0), foot=None, axis="y", bevel=None, **style):
        """A cone with a slightly blunt tip."""
        self.frustum(radius, max(0.06, radius * 0.06), height, at, rot, foot, axis, bevel, **style)

    def frustum(
        self, bottom, top, height, at=(0, 0, 0), rot=(0, 0, 0), foot=None, axis="y", bevel=None, segments=None, **style
    ):
        """A round body that is wider at one end."""
        style = self._styled(style)
        if bevel is None:
            bevel = min(max(min(bottom * 2, top * 2, height) * 0.12, 0.06), 0.35)
        bevel = min(bevel, height * 0.48, max(bottom, top) * 0.9)
        half = height / 2
        tile, _ = self._texture(style)
        mesh = forms.lathe([(bottom, -half), (top, half)], bevel, segments, tile=tile) if style.mesh else None
        count = 1 if abs(bottom - top) < 0.12 else min(5, math.ceil(abs(bottom - top) / 0.4) + 1)
        stands = []
        for i in range(count):
            size = bottom + (top - bottom) * (i + 0.5) / count
            stands.append(rod(size, height / count, at=(0, -half + height * (i + 0.5) / count, 0)))
        solid = [("Cylinder", (height, bottom + top, bottom + top), _UPRIGHT)]
        turn = self._turned(rot, axis)
        self._add(mesh, stands, solid, at if foot is None else foot, turn, style, lift=0 if foot is None else half)

    def ball(self, radius, at=(0, 0, 0), rot=(0, 0, 0), foot=None, detail=None, **style):
        """A ball, or an egg with three radii (x, y, z)."""
        style = self._styled(style)
        radii = tuple(float(r) for r in np.broadcast_to(radius, 3))
        tile, _ = self._texture(style)
        mesh = forms.ball(radii, detail, tile) if style.mesh else None
        solid = [("Ball", tuple(r * 2 for r in radii), np.eye(4))]
        self._add(
            mesh, [orb(radii)], solid, at if foot is None else foot, rot, style, lift=0 if foot is None else radii[1]
        )

    def capsule(self, radius, length, at=(0, 0, 0), rot=(0, 0, 0), foot=None, axis="y", **style):
        """A rod with round ends; `length` includes them."""
        style = self._styled(style)
        tile, _ = self._texture(style)
        mesh = forms.capsule(radius, length, tile=tile) if style.mesh else None
        straight = max(length - 2 * radius, 0.05)
        ends = [(0, straight / 2, 0), (0, -straight / 2, 0)]
        stands = [rod(radius, straight), orb(radius, ends[0]), orb(radius, ends[1])]
        solid = [("Cylinder", (straight, radius * 2, radius * 2), _UPRIGHT)]
        solid += [("Ball", (radius * 2,) * 3, _place(end)) for end in ends]
        turn = self._turned(rot, axis)
        self._add(
            mesh, stands, solid, at if foot is None else foot, turn, style, lift=0 if foot is None else length / 2
        )

    def torus(self, radius, thickness, at=(0, 0, 0), rot=(0, 0, 0), axis="y", segments=None, **style):
        """A ring; `thickness` is the radius of its own round body, `axis` the direction one looks through it."""
        style = self._styled(style)
        tile, _ = self._texture(style)
        mesh = forms.torus(radius, thickness, segments, tile) if style.mesh else None
        count = 6 if radius < 0.6 else 8 if radius < 1.5 else 12
        side = 2 * (radius + thickness * 0.4) * math.tan(math.pi / count)
        stands = []
        for i in range(count):
            turn = _place(rot=(0, 360 * i / count, 0)) @ _place((0, 0, -radius))
            stands.append(Stand(CYLINDER, (side, thickness * 2, thickness * 2), turn))
        solid = [("Cylinder", (side, thickness * 2, thickness * 2), stand.matrix) for stand in stands]
        self._add(mesh, stands, solid, at, self._turned(rot, axis), style)

    def lathe(self, profile, at=(0, 0, 0), rot=(0, 0, 0), axis="y", bevel=0.08, smooth=False, segments=None, **style):
        """Turns a profile, a list of (radius, height) from bottom to top along the outside, around the upright axis.

        `smooth` draws a soft curve through the points instead of straight sides. A list that ends where it began is a
        ring or a bowl.
        """
        style = self._styled(style)
        points = np.asarray(profile, float)
        if smooth:
            ring = np.allclose(points[0], points[-1])
            points = forms.spline(points[:-1], closed=True) if ring else forms.spline(points)
            points = np.concatenate([points, points[:1]]) if ring else points
            points[:, 0] = np.maximum(points[:, 0], 0)
        tile, _ = self._texture(style)
        mesh = forms.lathe(points, bevel, segments, tile=tile) if style.mesh else None
        stands = _stacked_rods(points)
        low, high, widest = points[:, 1].min(), points[:, 1].max(), points[:, 0].max()
        solid = [("Cylinder", (high - low, widest * 2, widest * 2), _place((0, (low + high) / 2, 0)) @ _UPRIGHT)]
        self._add(mesh, stands, solid, at, self._turned(rot, axis), style)

    def prism(self, outline, depth, at=(0, 0, 0), rot=(0, 0, 0), axis="z", bevel=None, **style):
        """An outline with thickness and rounded edges: signs, gears, stars, planks with a special shape.

        The outline is a list of corners or a shapely polygon (holes allowed), in (x, y); it is `depth` thick along Z,
        centred. With axis="y" it lies on the floor, drawn as seen from above with the front (-Z) at the top. With
        axis="x" its coordinates are (z, y).
        """
        style = self._styled(style)
        polygon = forms.as_polygon(outline)
        if bevel is None:
            bevel = min(max(depth * 0.12, 0.06), 0.3)
        tile, grain = self._texture(style)
        mesh = forms.prism(polygon, depth, bevel, tile=tile, grain=grain) if style.mesh else None
        stands = _prism_parts(polygon, depth)
        solid = [
            ({BLOCK: "Box", WEDGE: "Wedge", CYLINDER: "Cylinder"}[stand.shape], stand.size, stand.matrix)
            for stand in stands
        ]
        self._add(mesh, stands, solid, at, self._flat(rot, axis), style)

    def facets(self, points, faces=None, at=(0, 0, 0), rot=(0, 0, 0), **style):
        """Flat faces with sharp creases: folded paper, crystals, cut stones.

        `points` are the corners. Without `faces` (corner numbers from 0, counter-clockwise seen from outside) they get the
        tightest skin around them. Give it an own part version; the automatic one is a single block.
        """
        style = self._styled(style)
        points = np.asarray(points, float)
        tile, grain = self._texture(style)
        mesh = forms.facets(points, faces, tile, grain) if style.mesh else None
        size, middle = np.ptp(points, axis=0), (points.min(axis=0) + points.max(axis=0)) / 2
        solid = [("Box", tuple(size), _place(middle))]
        self._add(mesh, [block(size, middle)], solid, at, rot, style)

    def tube(self, path, radius, at=(0, 0, 0), rot=(0, 0, 0), smooth=True, closed=False, flat_ends=False, **style):
        """A rope, pipe, stem or arm along a list of points.

        `radius` is one number or one for every point. The path is a soft curve through the points; with smooth=False it
        is straight between them with rounded corners.
        """
        style = self._styled(style)
        points = np.asarray(path, float)
        sizes = np.broadcast_to(np.asarray(radius, float), len(points)).astype(float)
        line = np.column_stack([points, sizes])
        if smooth:
            # A bend in something thin may have fewer steps than one in a thick pipe.
            thick = float(sizes.max())
            line = forms.spline(line, closed, max_turn=12 if thick > 0.35 else 18 if thick > 0.2 else 24)
        else:
            line = forms.round_corners(line, float(sizes.max()) * 2, closed=closed)
        tile, _ = self._texture(style)
        mesh = forms.tube(line[:, :3], line[:, 3], closed, flat_ends=flat_ends, tile=tile) if style.mesh else None
        stands = _path_rods(line, closed)
        solid = [("Cylinder", stand.size, stand.matrix) for stand in stands]
        self._add(mesh, stands, solid, at, rot, style)

    def sheet(
        self,
        outline,
        thickness=0.08,
        at=(0, 0, 0),
        rot=(0, 0, 0),
        axis="z",
        curl=0.0,
        wave=None,
        warp=None,
        cell=None,
        **style,
    ):
        """Something thin and soft: cloth, a flag, a leaf, paper.

        The outline works as in prism(). `curl` rolls it up along x by so many degrees (flat at x = 0), `wave` is
        (height, how many waves over the width), growing from x = 0 outwards, `warp` a function points -> points.
        """
        style = self._styled(style)
        polygon = forms.as_polygon(outline)
        left, bottom, right, top = polygon.bounds
        width = right - left

        def shaped(q):
            if wave:
                share = np.abs(q[:, 0]) / width
                q = q + np.outer(wave[0] * share * np.sin(2 * math.pi * wave[1] * q[:, 0] / width), [0, 0, 1])
            if curl:
                q = forms.bend(q, 0, 2, curl, width)
            return warp(q) if warp else q

        mesh = None
        if style.mesh:
            tile, grain = self._texture(style)
            cell = cell or max(min(width, top - bottom) / 5, 0.2)
            mesh = forms.prism(polygon, thickness, thickness * 0.4, steps=1, cell=cell, tile=tile, grain=grain)
            mesh = forms.deform(mesh, shaped)
        stands = _sheet_blocks(polygon, max(thickness, 0.1), shaped)
        self._add(mesh, stands, [], at, self._flat(rot, axis), style)

    def blob(self, lumps, at=(0, 0, 0), rot=(0, 0, 0), melt=0.4, triangles=900, floor=None, bumpy=0.0, **style):
        """Balls, eggs and limbs melted into one soft body: leaves, clouds, snow, clay animals.

        `lumps` are lump() and limb() entries or plain (x, y, z, radius). `melt` says from how many studs away they flow
        into each other, `floor` cuts the underside flat at that height, `bumpy` adds soft dents of that depth.
        """
        style = self._styled(style)
        lumps = [item if isinstance(item, Lump) else Lump(item[:3], item[3]) for item in lumps]
        mesh = None
        if style.mesh:
            bumps = None
            if bumpy:
                noise = forms.Noise(self.random, 6 * float(np.median([lump.radii.mean() for lump in lumps])))
                bumps = lambda q: noise(q)[:, 0] * bumpy
            tile, _ = self._texture(style)
            mesh = forms.blob(lumps, melt, triangles, floor, bumps, tile)
            if any(lump.color for lump in lumps):
                mesh.colors = _lump_colors(lumps, mesh.vertices, style.paint, melt)
        stands, solid = [], []
        for lump in sorted(lumps, key=lambda one: -float(np.prod(one.radii))):
            if lump.to is None:
                stands.append(Stand(BALL, tuple(lump.radii * 2), _place(lump.at, lump.rot), lump.color))
                solid.append(("Ball", tuple(lump.radii * 2), _place(lump.at)))
            else:
                size = (lump.radii[0] + lump.to_radius) / 2
                middle = frames.look_along((lump.at + lump.to) / 2, lump.to - lump.at, _any_up(lump.to - lump.at))
                length = np.linalg.norm(lump.to - lump.at) + size * 2
                stands.append(Stand(BALL, (size * 2.1, size * 2.1, length), frames.to_matrix(middle), lump.color))
        self._add(mesh, stands, solid, at, rot, style)

    # Handy combinations -------------------------------------------------------------------------------------------

    def planks(
        self, size, count, run="x", across="z", at=(0, 0, 0), rot=(0, 0, 0), gap=0.04, uneven=0.0, blocks=3, **style
    ):
        """Boards side by side that together fill a box of this size, each a little different.

        They run along the axis `run` and lie next to each other along `across`. `uneven` lets their ends differ by up to so
        many studs. The part version has only `blocks` of them.
        """
        style = self._styled({"wobble": 0.008, "vary": 0.035, "grain": run, **style})
        with self.group(at, rot, **_words(style)):
            if style.solid:
                self.solid("Box", style.solid, size, power=style.power)
            if style.mesh:
                for board, spot in self._boards(size, count, run, across, gap, uneven):
                    self.box(board, spot, bevel=min(min(board) * 0.22, 0.09), parts=False, solid=None)
            if style.parts:
                for board, spot in self._boards(size, min(count, blocks), run, across, 0, uneven / 2):
                    self.box(board, spot, mesh=False, solid=None, wobble=0)

    def _boards(self, size, count, run, across, gap, uneven):
        """(size, centre) of every board."""
        run, across = "xyz".index(run), "xyz".index(across)
        for i in range(count):
            board, spot = list(size), [0.0, 0.0, 0.0]
            board[across] = (size[across] - gap * (count - 1)) / count
            board[run] = size[run] - uneven * self.random.random()
            spot[across] = (i + 0.5) * (size[across] + gap) / count - (size[across] + gap) / 2
            spot[run] = uneven * self.random.uniform(-0.25, 0.25)
            yield board, spot

    def shingles(self, width, height, rows, count, at=(0, 0, 0), rot=(0, 0, 0), thickness=0.14, taper=1.0, **style):
        """Overlapping rows of rounded shingles on a sloping plane.

        The plane is X/Y with the outside towards +Z and its lower edge at y = 0; `taper` is the width at the top as a share
        of the width at the bottom. The part version is one slightly tilted board per row.
        """
        style = self._styled({"vary": 0.045, **style})
        step = height / rows
        tilt = math.degrees(math.atan2(thickness * 0.9, step))
        with self.group(at, rot, **_words(style)):
            for row in range(rows):
                row_width = width * (1 + (taper - 1) * (row + 0.45) / rows)
                y, z = step * (row + 0.5), thickness * 0.55
                if style.parts:
                    self.box((row_width, step * 1.12, thickness), (0, y, z), (tilt, 0, 0), mesh=False)
                if not style.mesh:
                    continue
                # Every other row starts with half a shingle, so the joints do not line up.
                number = max(1, round(count * row_width / width))
                edges = (np.arange(-1, number + 1) + 0.5 * (row % 2)) * row_width / number - row_width / 2
                edges = np.unique(np.clip(edges.round(4), -row_width / 2, row_width / 2))
                for left, right in zip(edges, edges[1:]):
                    size = (right - left - 0.03, step * self.random.uniform(1.2, 1.28), thickness)
                    spot = ((left + right) / 2, y + self.random.uniform(-0.02, 0.02), z)
                    self.box(size, spot, (tilt, 0, 0), bevel=thickness * 0.42, parts=False)

    def stitches(self, path, pitch=0.72, length=0.44, width=0.13, up=(0, 1, 0), closed=False, color="F4EBD9", **style):
        """A dashed line of thick thread along a path. Mesh only, it would be too small as parts."""
        style = self._styled({"color": color, "parts": False, "vary": 0.02, **style})
        points = np.asarray(path, float)
        if closed:
            points = np.concatenate([points, points[:1]])
        reach = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
        count = max(1, round(reach[-1] / pitch))
        for i in range(count):
            middle = (i + 0.5) * reach[-1] / count
            ends = [
                np.array([np.interp(middle + way * length / 2, reach, points[:, k]) for k in range(3)])
                for way in (-1, 1)
            ]
            frame = frames.look_along((ends[0] + ends[1]) / 2, ends[1] - ends[0], up)
            turn = (frame[3], frame[4] + self.random.uniform(-4, 4), frame[5])
            size = (width, width * 0.7, float(np.linalg.norm(ends[1] - ends[0])))
            self.box(size, frame[:3], turn, bevel=width * 0.32, **_words(style))

    def button(self, radius, at=(0, 0, 0), rot=(0, 0, 0), holes=4, thread="F4EBD9", thickness=None, **style):
        """A sewn-on button lying flat, face up; `at` is the middle of its underside."""
        style = self._styled(style)
        high = thickness or radius * 0.34
        dark = shading.hex_of(shading.shade(style.paint, -0.24))
        small = {"solid": None, "parts": False, "look": "painted", "tint": False}
        with self.group(at, rot, **_words(style)):
            rim = [(radius * 0.94, 0), (radius, high * 0.5), (radius * 0.93, high), (radius * 0.78, high)]
            soft, sides = high * 0.12, None
            if radius < 0.6:
                rim, soft, sides = [(radius, 0), (radius * 0.98, high * 0.8), (radius * 0.84, high)], high * 0.2, 12
            stand = [rod(radius, high, (0, high / 2, 0))]
            self.lathe([*rim, (radius * 0.68, high * 0.55), (0, high * 0.62)], bevel=soft, segments=sides, parts=stand)
            spots = [(0.3 * radius * math.cos(a), 0.3 * radius * math.sin(a)) for a in np.arange(holes) * 2 * math.pi / holes + math.pi / 4]
            for x, z in spots:
                self.cylinder(radius * 0.13, high * 0.1, (x, high * 0.62, z), segments=8, bevel=0, color=dark, **small)
            for a, b in ((0, 2), (1, 3)) if holes == 4 else ((0, 1),):
                (ax, az), (bx, bz) = spots[a], spots[b]
                turn = math.degrees(math.atan2(-(bz - az), bx - ax))
                size = (math.dist(spots[a], spots[b]), high * 0.3, radius * 0.14)
                self.box(size, (0, high * 0.72, 0), (0, turn, 0), bevel=high * 0.12, color=thread, **small)

    def peg(self, radius, at=(0, 0, 0), rot=(0, 0, 0), height=None, axis="y", **style):
        """A round-headed wooden peg that sticks out of a surface."""
        height = height or radius * 1.1
        if radius < 0.16:  # nobody sees more of it than a dot
            dot = {"parts": [rod(radius, height, (0, height * 0.5, 0))], **style}
            self.ball((radius, height, radius), at, self._turned(rot, axis), detail=2, **dot)
            return
        self.lathe(
            [(radius * 0.92, -height * 0.5), (radius, height * 0.35), (radius * 0.82, height * 0.78), (radius * 0.4, height), (0, height * 1.04)],
            at, rot, axis, bevel=radius * 0.2, **{"parts": [rod(radius, height, (0, height * 0.5, 0))], **style},
        )  # fmt: skip

    def key(self, size, at=(0, 0, 0), rot=(0, 0, 0), color="E8B23A", **style):
        """A wind-up key, `size` wide, that points along -Z out of the thing it winds up."""
        style = self._styled({"color": color, "look": "metallic", **style})
        half, thick = size / 2, size * 0.13
        wings = shapely.union(
            shapely.Point(-half * 0.52, 0).buffer(half * 0.48, quad_segs=8),
            shapely.Point(half * 0.52, 0).buffer(half * 0.48, quad_segs=8),
        )
        wings = wings.union(shapely.box(-half * 0.5, -half * 0.26, half * 0.5, half * 0.26))
        wings = wings.buffer(half * 0.16, quad_segs=6).buffer(-half * 0.16, quad_segs=6)
        for side in (-1, 1):
            wings = wings.difference(shapely.Point(side * half * 0.56, 0).buffer(half * 0.2, quad_segs=4))
        wings = shapely.simplify(wings, size * 0.004)
        with self.group(at, rot, **_words(style)):
            self.prism(
                wings, thick, at=(0, 0, -size * 0.52),
                parts=[rod(half * 0.47, thick, (side * half * 0.52, 0, 0), (90, 0, 0)) for side in (-1, 1)] + [block((half, half * 0.5, thick * 0.96))],
            )  # fmt: skip
            self.cylinder(size * 0.085, size * 0.56, (0, 0, -size * 0.28), axis="z", segments=10)
            self.lathe(
                [(size * 0.17, 0), (size * 0.17, size * 0.07), (size * 0.1, size * 0.13)],
                rot=(-90, 0, 0),
                bevel=size * 0.025,
                segments=14,
            )

    def text3d(self, text, size, depth=0.2, at=(0, 0, 0), rot=(0, 0, 0), pen=glyphs.PEN, bevel=None, **style):
        """Chunky letters and digits, `size` high, standing on `at` and readable from the front (-Z)."""
        style = self._styled(style)
        with self.group(at, rot, **_words(style)):
            # Seen from the front +X is on the left, so the text is drawn turned around.
            with self.group(rot=(0, 180, 0)):
                bevel = bevel or min(depth * 0.3, size * 0.045)
                if style.mesh:
                    for outline in glyphs.outlines(text, size, pen):
                        self.prism(outline, depth, bevel=bevel, parts=False)
                if style.parts:
                    self._add(
                        None, _stroke_blocks(*glyphs.layout(text, size, pen), depth), [], (0, 0, 0), (0, 0, 0), style
                    )

    # What is not a visible solid ----------------------------------------------------------------------------------

    def solid(self, shape, surface, size, at=(0, 0, 0), rot=(0, 0, 0), power=1.0):
        """An invisible solid the ball collides with. A cylinder's axis is its X; the front (-Z) is where a push goes."""
        if shape not in SOLID_SHAPES:
            raise ValueError(f"unknown solid {shape!r}, choose one of {', '.join(SOLID_SHAPES)}")
        self._solid(shape, surface, size, self._matrix @ _place(at, rot), power)

    def decor(self, kind, pivot, axis, period, amount=0.0, phase=0.0, dwell=0.0):
        """A motion that only moves looks: "Spin", "Swing", "Slide" or "Flow" (see CONTENT_FORMAT.md, Movers).

        Returns a number for the style word `decor`.
        """
        turn = self._matrix[:3, :3]
        axis = turn @ np.asarray(axis, float)
        if kind in ("Spin", "Swing") and np.linalg.det(turn) < 0:
            axis = -axis
        self._decor.append(
            mover_record(kind, frames.apply(self._matrix, [pivot])[0], axis, period, amount, phase, dwell)
        )
        return len(self._decor)

    def light(self, at, color="FFD9A0", range=16, brightness=1.0, decor=0):
        record = {"at": self._point(at), "color": color.lstrip("#").upper(), "range": range, "brightness": brightness}
        self._lights.append({**record, **({"decor": decor} if decor else {})})

    def effect(self, name, at=(0, 0, 0), rot=(0, 0, 0), scale=1.0, color=None, decor=0):
        """A particle effect or shimmer by name; the list is in CONTENT_FORMAT.md."""
        record = {"at": frames.rounded(_rigid_frame(self._matrix @ _place(at, rot))[0]), "effect": name}
        if scale != 1:
            record["scale"] = round(scale, 3)
        if color:
            record["color"] = color.lstrip("#").upper()
        self._effects.append({**record, **({"decor": decor} if decor else {})})

    def sound(self, name, at=(0, 0, 0), range=40, decor=0):
        self._sounds.append(
            {"at": self._point(at), "sound": name, "range": range, **({"decor": decor} if decor else {})}
        )

    # Inner workings -----------------------------------------------------------------------------------------------

    def _styled(self, words):
        unknown = set(words) - _STYLE_WORDS
        if unknown:
            raise TypeError(
                f"prop {self.name!r}: unknown style word {', '.join(sorted(unknown))}; there are {', '.join(sorted(_STYLE_WORDS))}"
            )
        return replace(self._style, **words)

    @staticmethod
    def _turned(rot, axis):
        """Angles for a solid whose upright axis should point along `axis` before `rot` turns it."""
        return frames.angles(frames.rotation(*rot) @ frames.rotation(*_AXES[axis]))

    @staticmethod
    def _flat(rot, axis):
        """Angles for an outline drawn as (x, y), or as (x, -z) for axis "y", or as (z, y) for axis "x"."""
        plane = {
            "z": np.eye(3),
            "y": np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float),
            "x": np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float),
        }
        return frames.angles(frames.rotation(*rot) @ plane[axis])

    @staticmethod
    def _texture(style):
        tile, _, _ = look_info(style.look)
        return (style.tile or tile) if tile else None, style.grain

    def _point(self, at):
        return frames.rounded(frames.apply(self._matrix, [at])[0])

    def _solid(self, shape, surface, size, matrix, power):
        frame, scale = _rigid_frame(matrix)
        self.solids.append(
            {
                "shape": shape,
                "surface": surface,
                "frame": frame,
                "size": tuple(float(s) * scale for s in size),
                "power": power,
            }
        )

    def mesh(self, mesh, at=(0, 0, 0), rot=(0, 0, 0), parts=(), **style):
        """A mesh made elsewhere (forms.Mesh, or None for parts alone), with the parts that stand for it: orb(), rod(), block()."""
        self._add(mesh, [], [], at, rot, self._styled({"parts": parts, **style}))

    def _add(self, mesh, stands, solids, at, rot, style, lift=0.0):
        """Files a solid under its style: mesh in the prop's space, parts, collision."""
        place = _place(at, rot) @ _place((0, lift, 0))
        if style.wobble:
            turn = self.random.normal(0, style.wobble * 45, 3)
            place = place @ _place(rot=turn) @ np.diag([*(1 + self.random.normal(0, style.wobble * 0.7, 3)), 1])
        matrix = self._matrix @ place
        color = shading.rgb(style.paint) * float(style.tint or 1)
        if style.vary:
            color = shading.shade(color, self.random.normal(0, style.vary * 0.7), self.random.normal(0, style.vary))

        shown = None
        if style.mesh and mesh is not None:
            if style.warp:
                mesh = forms.deform(mesh, style.warp)
            if style.wobble:
                size = np.ptp(mesh.vertices, axis=0)
                noise = forms.Noise(self.random, float(size.max()) * 0.9)
                strength = np.minimum(size * style.wobble, float(size.max()) * style.wobble * 0.6)
                mesh = forms.deform(mesh, lambda q: q + noise(q) * strength)
            painted = mesh.colors
            shown = mesh.transformed(matrix)
            shown.look = style.look
            if style.look in _CUT_FROM_STOCK:
                shown.uvs = shown.uvs + self.random.random(2)
            if style.look in UNTEXTURED:
                shown.colors = self._painted(shown, style, color, painted)

        rows = []
        if style.parts:
            _, material, own = look_info(style.look)
            for stand in stands if style.parts is True else style.parts:
                frame, scale = _rigid_frame(matrix @ stand.matrix)
                size = tuple(max(float(s) * scale, 0.05) for s in stand.size)
                if stand.color is not None:
                    tone = shading.rgb(stand.color)
                elif style.gradient:
                    tone = shading.blend(*style.gradient, 0.55)
                else:
                    tone = color * shading.rgb(own) if own else color
                clear = _SEE_THROUGH.get(style.look, 0.0)
                rows.append(
                    Part(
                        stand.shape,
                        frame,
                        size,
                        Paint(shading.hex_of(tone), stand.material or style.material or material, clear),
                    )
                )
        if style.solid:
            for shape, size, local in solids:
                self._solid(shape, style.solid, size, matrix @ local, style.power)
        if shown is not None or rows:
            self._items.append(Item(shown, rows, style))

    @staticmethod
    def _painted(mesh, style, color, painted):
        """Vertex colours: the solid's own gradient, from its lowest to its highest point."""
        if style.tint:
            color = np.full(3, float(style.tint))  # the tint gives the colour, the mesh only the shading
        height = mesh.vertices[:, 1]
        low, high = height.min(), height.max()
        share = ((height - low) / max(high - low, 1e-6))[:, None]
        if style.look in _CLEAR:
            tones = np.tile(color, (len(height), 1)) if painted is None else painted[:, :3]
        elif painted is not None:
            tones = painted[:, :3] * (0.93 + 0.1 * share)
        else:
            if style.gradient and not style.tint:
                bottom, top = shading.rgb(style.gradient[0]), shading.rgb(style.gradient[1])
            else:
                bottom, top = shading.shade(color, -0.055, -0.03), shading.shade(color, 0.03, 0.02)
            tones = bottom + (top - bottom) * share
        return np.column_stack([np.clip(tones, 0, 1), np.ones(len(tones))])

    def finish(self):
        if not self._items:
            raise ValueError(f"prop {self.name!r} is empty")
        shown = [item for item in self._items if item.mesh is not None]
        everything = (
            np.concatenate([item.mesh.vertices for item in shown])
            if shown
            else np.array([p.frame[:3] for i in self._items for p in i.parts])
        )
        low, high = everything.min(axis=0), everything.max(axis=0)
        size = high - low
        reach = float(size.max())
        ground = float(low[1]) if abs(low[1]) < 0.3 else None

        if self.handmade and shown:
            noise = forms.Noise(self.random, reach * 0.9)
            strength = reach * self.handmade

            def nudge(q):
                rise = (
                    np.clip((q[:, 1] - low[1]) / max(size[1] * 0.2, 0.2), 0, 1)
                    if ground is not None
                    else np.ones(len(q))
                )
                return q + noise(q) * strength * np.column_stack([np.ones(len(q)), rise, np.ones(len(q))])

            for item in shown:
                item.mesh = forms.deform(item.mesh, nudge)

        paints, pieces, meshes = PaintTable(), [], []
        surroundings = {}
        for number in {item.style.decor for item in shown}:
            solid = [item.mesh for item in shown if item.style.decor == number and item.style.look not in _CLEAR]
            if solid:
                surroundings[number] = shading.Surroundings(
                    solid, min(max(reach * 0.3, 0.45), 2.6), ground if number == 0 else None
                )

        for name, items in self._pieces():
            style = items[0].style
            record = {"name": name, "look": style.look}
            bodies = [item.mesh for item in items if item.mesh is not None]
            if bodies:
                mesh = merge(bodies)
                around = surroundings.get(style.decor)
                if around and style.look in _CLEAR:
                    pass
                elif around and style.look in UNTEXTURED:
                    mesh = shading.bake(mesh, around, finest=min(max(reach / 30, 0.12), 0.4))
                elif around:
                    mesh = shading.drop_buried(mesh, around)
                mesh.name, mesh.file = f"{self.name}_{name}", self.file
                if len(mesh.faces) > 10000:
                    raise ValueError(
                        f"{mesh.name} has {len(mesh.faces)} triangles, at most 10,000 are allowed in one piece"
                    )
                meshes.append(mesh)
                record["mesh"] = mesh.name
            if style.separate and style.separate != "FFFFFF":
                record["color"] = shading.hex_of(style.separate)
            if style.decor:
                record["decor"] = style.decor
            if style.tint:
                record["tint"] = True
            record["parts"] = [part_row(part, paints) for item in items for part in item.parts]
            pieces.append(record)

        doc = {
            "format": 1,
            "name": self.name,
            "size": frames.rounded(size),
            "paints": paints.rows,
            "movers": self._decor,
            "pieces": pieces,
            "lights": self._lights,
            "effects": self._effects,
            "sounds": self._sounds,
        }
        if self.cave:
            doc["cave"] = frames.rounded([value for row in self.cave for value in row])
        return Prop(self.name, self.file, tuple(float(s) for s in size), self.solids, meshes, doc)

    def _pieces(self):
        """Sorts the solids into pieces: whatever has the same material and moves together is one mesh."""
        groups, names = {}, {}
        for item in self._items:
            style = item.style
            key = (style.piece, style.look, bool(style.tint), style.decor, style.separate)
            groups.setdefault(key, []).append(item)
        for key in groups:
            piece, look, tint, _, _ = key
            base = piece or ("tint" if tint else "body" if look == "painted" else look)
            count = sum(1 for name in names.values() if name == base or name.startswith(f"{base}_"))
            names[key] = base if count == 0 else f"{base}_{count + 1}"
        return [(names[key], items) for key, items in groups.items()]


def lump(at, radius, rot=(0, 0, 0), color=None):
    """A ball (one radius) or an egg (three) for blob()."""
    return Lump(at, radius, rot, color=color)


def limb(start, end, radius, end_radius=None, color=None):
    """An arm, leg, neck or tail for blob(), from one point to another."""
    return Lump(start, radius, to=end, to_radius=end_radius, color=color)


# Outlines for prism() and sheet(), centred, pointing up -----------------------------------------------------------


def star(radius, inner=0.56, points=5, soft=0.1):
    """A star with rounded tips."""
    turns = [math.pi / 2 + math.pi * i / points for i in range(points * 2)]
    reach = [radius * (1.06 if i % 2 == 0 else inner) for i in range(points * 2)]
    return softened([(r * math.cos(a), r * math.sin(a)) for r, a in zip(reach, turns)], radius * soft)


def chevron(width, depth, thickness, soft=0.06):
    """An arrow head without a shaft: `depth` from its tip to its ends, `thickness` along the way it points."""
    w, h = width / 2, depth / 2
    tip, inner = h, h - thickness
    return softened([(0, tip), (w, thickness - h), (w, -h), (0, inner), (-w, -h), (-w, thickness - h)], soft)


def rounded(width, height, radius):
    """A rectangle with round corners."""
    w, h = width / 2 - radius, height / 2 - radius
    return shapely.box(-w, -h, w, h).buffer(radius, quad_segs=max(3, forms.segments_for(radius) // 4))


def gear(radius, teeth, depth=0.18, hole=0.3):
    """A cog wheel; `depth` and `hole` are shares of the radius."""
    corners = []
    for i in range(teeth):
        for share, reach in ((0.0, 1 - depth), (0.28, 1 - depth), (0.38, 1), (0.9, 1)):
            turn = 2 * math.pi * (i + share) / teeth
            corners.append((radius * reach * math.cos(turn), radius * reach * math.sin(turn)))
    wheel = softened(corners, radius * 0.03)
    return wheel.difference(shapely.Point(0, 0).buffer(radius * hole, quad_segs=6)) if hole else wheel


def heart(radius):
    turns = np.linspace(0, 2 * math.pi, 41)[:-1]
    x, y = 16 * np.sin(turns) ** 3, 13 * np.cos(turns) - 5 * np.cos(2 * turns) - 2 * np.cos(3 * turns) - np.cos(4 * turns)
    return softened(np.column_stack([x, y + 2]) * radius / 16, radius * 0.08)


def softened(corners, radius):
    """An outline from (x, y) corners, with the outer and inner ones rounded."""
    shape, steps = shapely.Polygon(corners), 2 if radius < 0.09 else 3
    shape = shape.buffer(-radius, steps).buffer(radius * 1.6, steps).buffer(-radius * 0.6, steps)
    return shapely.simplify(shape, radius * 0.06)


# Part versions ----------------------------------------------------------------------------------------------------


def _words(style):
    return {f.name: getattr(style, f.name) for f in fields(Style)}


def _rigid_frame(matrix):
    """(frame, scale) of a matrix that turns, moves, scales evenly and perhaps mirrors.

    All shapes look the same mirrored along their own X axis, so a mirrored part is a turned one.
    """
    turn = matrix[:3, :3]
    scale = abs(float(np.linalg.det(turn))) ** (1 / 3)
    rigid = np.eye(4)
    # Wobble scales a little unevenly; only the directions matter here.
    turn = turn / np.linalg.norm(turn, axis=0)
    if np.linalg.det(turn) < 0:
        turn = turn * [-1, 1, 1]
    left, _, right = np.linalg.svd(turn)
    rigid[:3, :3], rigid[:3, 3] = left @ right, matrix[:3, 3]
    return frames.to_frame(rigid), scale


def _any_up(direction):
    return (1.0, 0.0, 0.0) if abs(direction[1]) > 0.95 * np.linalg.norm(direction) else (0.0, 1.0, 0.0)


def _tapered_blocks(size, scale):
    """Exact with a block and two wedges when only one side slopes, otherwise a small stack."""
    w, h, d = size
    sloping = [i for i in (0, 1) if abs(scale[i] - 1) > 0.02]
    if not sloping:
        return [block(size)]
    if len(sloping) == 1:
        across = sloping[0]
        ends = sorted((size[across * 2], size[across * 2] * scale[across]))
        slope, other = (ends[1] - ends[0]) / 2, w if across else d
        stands = [block((w, h, ends[0]) if across else (ends[0], h, d))] if ends[0] > 0.05 else []
        for side in (-1, 1):
            reach = side * (ends[0] + slope) / 2
            spot, turn = ((0, 0, reach), 90 + 90 * side) if across else ((reach, 0, 0), -90 * side)
            upside_down = 180 if scale[across] > 1 else 0
            stands.append(Stand(WEDGE, (other, h, slope), _place(spot, (0, turn, 0)) @ _place(rot=(0, 0, upside_down))))
        return stands
    count = 2 if scale.min() > 0.72 else 3 if scale.min() > 0.45 else 4
    stands = []
    for i in range(count):
        share = (i + 0.5) / count
        now = 1 + (scale - 1) * share
        stands.append(block((w * now[0], h / count, d * now[1]), (0, h * (share - 0.5), 0)))
    return stands


def _bent_blocks(size, axis, towards, degrees):
    count = min(5, max(2, math.ceil(abs(degrees) / 24)))
    length = size[axis]
    stands = []
    for i in range(count):
        middle = np.zeros((3, 3))
        middle[:, axis] = (np.array([-0.5, 0, 0.5]) + i - (count - 1) / 2) * length / count
        curved = forms.bend(middle, axis, towards, degrees, length)
        piece = list(size)
        along = curved[2] - curved[0]
        piece[axis] = float(np.linalg.norm(along)) * 1.03 + size[towards] * math.sin(
            math.radians(abs(degrees)) / count / 2
        )
        columns = np.eye(3)
        columns[:, axis] = along / np.linalg.norm(along)
        side = 3 - axis - towards
        columns[:, towards] = np.cross(columns[:, side], columns[:, axis]) * (1 if (axis - side) % 3 == 1 else -1)
        matrix = np.eye(4)
        matrix[:3, :3], matrix[:3, 3] = columns, curved[1]
        stands.append(Stand(BLOCK, tuple(piece), matrix))
    return stands


def _stacked_rods(profile, most=5):
    """Cylinders that follow the outside of a profile as well as a few can."""
    heights = np.linspace(profile[:, 1].min(), profile[:, 1].max(), 41)
    middles = (heights[1:] + heights[:-1]) / 2
    line = shapely.LineString(np.concatenate([[[0, profile[0, 1]]], profile, [[0, profile[-1, 1]]]]))
    widths = np.empty(len(middles))
    for i, height in enumerate(middles):
        cut = line.intersection(shapely.LineString([(-1, height), (profile[:, 0].max() + 1, height)]))
        widths[i] = max((point.bounds[2] for point in getattr(cut, "geoms", [cut]) if not point.is_empty), default=0)
    count = len(middles)

    def misfit(i, j):
        return float(np.abs(widths[i:j] - widths[i:j].mean()).sum())

    # Best way to cut the profile into 1, 2, 3 ... slabs.
    best = {(0, 0): (0.0, None)}
    for slabs in range(1, most + 1):
        for j in range(slabs, count + 1):
            options = [(best[slabs - 1, i][0] + misfit(i, j), i) for i in range(slabs - 1, j) if (slabs - 1, i) in best]
            best[slabs, j] = min(options)
    good_enough = widths.mean() * count * 0.035
    slabs = next((n for n in range(1, most + 1) if best[n, count][0] < good_enough), most)
    stands, end = [], count
    while slabs:
        start = best[slabs, end][1]
        radius = float(widths[start:end].mean())
        if radius > 0.03:
            low, high = heights[start], heights[end]
            stands.append(rod(radius, high - low, (0, (low + high) / 2, 0)))
        slabs, end = slabs - 1, start
    return stands[::-1]


def _prism_parts(polygon, depth, most=16):
    """A block for a rectangle, a disc for a circle, otherwise pairs of wedges."""
    area, box = polygon.area, polygon.minimum_rotated_rectangle
    if area > box.area * 0.97:
        corners = np.asarray(box.exterior.coords)
        sides = corners[1] - corners[0], corners[2] - corners[1]
        turn = math.degrees(math.atan2(sides[0][1], sides[0][0]))
        middle = box.centroid
        return [
            block((np.linalg.norm(sides[0]), np.linalg.norm(sides[1]), depth), (middle.x, middle.y, 0), (0, 0, turn))
        ]
    radius = math.sqrt(area / math.pi)
    if not polygon.interiors and polygon.hausdorff_distance(polygon.centroid.buffer(radius)) < radius * 0.08:
        return [rod(radius, depth, (polygon.centroid.x, polygon.centroid.y, 0), (90, 0, 0))]
    tolerance = math.sqrt(area) * 0.02
    while True:
        simple = forms.as_polygon(shapely.simplify(polygon, tolerance))
        points, triangles = forms._fill(simple)
        stands = [stand for corners in points[triangles] for stand in _triangle_wedges(corners, depth)]
        if len(stands) <= most or tolerance > math.sqrt(area) * 0.2:
            return stands
        tolerance *= 1.35


def _triangle_wedges(corners, depth):
    """One or two wedges that exactly fill a flat triangle."""
    lengths = [np.linalg.norm(corners[(i + 1) % 3] - corners[(i + 2) % 3]) for i in range(3)]
    tip = int(np.argmax(lengths))  # opposite the longest side
    a, b, c = corners[(tip + 1) % 3], corners[(tip + 2) % 3], corners[tip]
    along = (b - a) / np.linalg.norm(b - a)
    foot = a + along * ((c - a) @ along)
    height = np.linalg.norm(c - foot)
    stands = []
    for end in (a, b):
        reach = np.linalg.norm(end - foot)
        if reach < 0.02 or height < 0.02:
            continue
        up, back = np.append((c - foot) / height, 0), np.append((foot - end) / reach, 0)
        matrix = np.eye(4)
        matrix[:3, 0], matrix[:3, 1], matrix[:3, 2] = np.cross(up, back), up, back
        matrix[:2, 3] = (end + c) / 2
        stands.append(Stand(WEDGE, (depth, height, reach), matrix))
    return stands


def _path_rods(line, closed, most=7):
    """Straight cylinders along a curved rod."""
    if closed:
        line = np.concatenate([line, line[:1]])
    points, sizes = line[:, :3], line[:, 3]
    tolerance = float(sizes.max()) * 0.35
    keep = _keep_points(points, tolerance)
    while len(keep) - 1 > most:
        tolerance *= 1.3
        keep = _keep_points(points, tolerance)
    stands = []
    for a, b in zip(keep, keep[1:]):
        way = points[b] - points[a]
        length = float(np.linalg.norm(way))
        if length < 0.02:
            continue
        size = float(sizes[a : b + 1].mean())
        frame = frames.to_matrix(frames.look_along((points[a] + points[b]) / 2, way, _any_up(way)))
        stands.append(
            Stand(
                CYLINDER,
                (length + size * (0.5 if len(keep) > 2 else 0), size * 2, size * 2),
                frame @ _place(rot=(0, 90, 0)),
            )
        )
    return stands


def _keep_points(points, tolerance):
    """Numbers of the points a line in 3D needs to stay within `tolerance` of its original (Douglas-Peucker)."""
    keep, work = {0, len(points) - 1}, [(0, len(points) - 1)]
    while work:
        a, b = work.pop()
        if b - a < 2:
            continue
        way = points[b] - points[a]
        inner = points[a + 1 : b] - points[a]
        share = np.clip(inner @ way / max(way @ way, 1e-12), 0, 1)
        off = np.linalg.norm(inner - share[:, None] * way, axis=1)
        worst = int(np.argmax(off))
        if off[worst] > tolerance:
            middle = a + 1 + worst
            keep.add(middle)
            work += [(a, middle), (middle, b)]
    return sorted(keep)


def _sheet_blocks(polygon, thickness, shaped, most=3):
    """A thin outline cut into strips across its width, each strip turned the way the cloth bends there."""
    left, bottom, right, top = polygon.bounds
    middle = (bottom + top) / 2
    probe = shaped(np.array([[left, middle, 0], [(left + right) / 2, middle, 0], [right, middle, 0]], float))
    sag = np.linalg.norm(probe[1] - (probe[0] + probe[2]) / 2)
    count = most if sag > (right - left) * 0.05 else 1
    stands = []
    for i in range(count):
        a, b = left + (right - left) * i / count, left + (right - left) * (i + 1) / count
        strip = polygon.intersection(shapely.box(a, bottom - 1, b, top + 1))
        if strip.is_empty or strip.geom_type != "Polygon":
            continue
        ends = shaped(np.array([[a, middle, 0], [b, middle, 0]], float))
        way = ends[1] - ends[0]
        matrix = np.eye(4)
        matrix[:3, 0] = way / np.linalg.norm(way)
        matrix[:3, 2] = np.cross(matrix[:3, 0], [0, 1, 0])
        matrix[:3, 2] /= np.linalg.norm(matrix[:3, 2])
        matrix[:3, 1] = np.cross(matrix[:3, 2], matrix[:3, 0])
        matrix[:3, 3] = (ends[0] + ends[1]) / 2
        centred = shapely.affinity.translate(strip, -(a + b) / 2, -middle)
        stretch = np.linalg.norm(way) / (b - a)
        centred = shapely.affinity.scale(centred, stretch * 1.02, 1, origin=(0, 0))
        stands += [replace(stand, matrix=matrix @ stand.matrix) for stand in _prism_parts(centred, thickness, most=6)]
    return stands


def _stroke_blocks(strokes, width, depth):
    """Letters as blocks along the pen's way, with fewer pieces in the curves than the mesh has."""
    stands = []
    for line in strokes:
        points = np.array(line, float)
        points = points[_keep_points(np.column_stack([points, np.zeros(len(points))]), width * 0.2)]
        ways = np.diff(points, axis=0)
        lengths = np.maximum(np.linalg.norm(ways, axis=1), 0.01)
        turns = np.degrees(np.arctan2(ways[:, 1], ways[:, 0]))
        # Blocks reach as far beyond a corner as they need to close it on the outside.
        corners = np.abs((np.diff(turns) + 180) % 360 - 180)
        closed = np.allclose(points[0], points[-1]) and len(points) > 2
        ends = [abs((turns[0] - turns[-1] + 180) % 360 - 180)] * 2 if closed else [80, 80]
        corners = np.concatenate([ends[:1], corners, ends[1:]])
        reach = width / 2 * np.tan(np.radians(np.minimum(corners, 95)) / 2)
        for i in range(len(ways)):
            along = ways[i] / lengths[i]
            middle = (points[i] - along * reach[i] + points[i + 1] + along * reach[i + 1]) / 2
            size = (lengths[i] + reach[i] + reach[i + 1], width, depth)
            stands.append(block(size, (*middle, 0), (0, 0, turns[i])))
    return stands


def _lump_colors(lumps, points, color, melt):
    """Every point takes the colour of the lump it belongs to, with a soft change where two meet."""
    distances = np.stack([one.distance(points) for one in lumps])
    weights = np.exp(-(distances - distances.min(axis=0)) / max(melt * 0.16, 0.02))
    tones = np.stack([shading.rgb(one.color or color) for one in lumps])
    mixed = np.einsum("ij,ik->jk", weights, tones) / weights.sum(axis=0)[:, None]
    return np.column_stack([mixed, np.ones(len(mixed))])
