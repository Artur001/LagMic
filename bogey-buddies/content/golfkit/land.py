"""The land around a hole: floating toy landscapes, islands in the sea, ponds, and what grows on them.

hole.island() makes a Land. It first works out a height map that hugs the lanes (about a stud below the floor, never
above it) and rolls gently further away; everything else follows from that map: the terrain for Roblox, the sculpted
version of the same land, and the height props stand on. The sculpted version looks as if cut from a model railway: a
cover of felt, snow or sand that hangs over the edge, a thin bright line, then thick layers of cork, wood or rock.
"""

import math
from dataclasses import dataclass, replace

import mapbox_earcut
import numpy as np
import shapely
import triangle
from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d, map_coordinates
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree
from shapely.geometry import Polygon

from . import forms, outline
from .deckmesh import _stitches as stitches
from .finish import gallery_pad, in_view
from .forms import Noise
from .lines import smooth
from .mesh import Mesh
from .parts import CYLINDER, Paint, Part
from .props import get_prop
from .rails import tinted
from .shading import rgb
from .shapes import look_info
from .surface import plate_parts
from .worlds import world_named

CELL = 1.0  # studs between two points of the height map
COLUMN = 4  # studs between two columns of Roblox terrain
SPACING = 1.9  # size of the triangles of the cover
POSTS = 13.0  # studs between two posts under a high lane
LIP = 0.8  # the cover starts to bend down this far from the edge
NOTHING = -9999


@dataclass(frozen=True)
class Layer:
    """One plate of the base. `inset` is how far its side lies inside the edge of the land, `rough` how wavy it is."""

    height: float
    inset: float
    look: str
    tint: str | None
    paint: tuple | None  # colour and Roblox material of the part version; None: the next plate stands in for it
    rough: float = 0.25


@dataclass(frozen=True)
class Style:
    cover: str  # look of the ground
    tones: tuple  # its colour, and the colour of the patches sewn onto it
    layers: tuple  # from top to bottom; the first one is the thin line
    ground: tuple  # Roblox terrain materials: ground, patches
    hills: float = 2.2  # height of the random hills far away from the lanes
    wave: float = 26.0  # their distance
    gap: float = 1.15  # how far below the floor of a lane the land lies
    thread: str | None = None  # colour of the stitches along edge and patches
    patches: float = 1.0  # patches per 500 square studs
    hem: float = 0.35  # how wavy the hanging edge of the cover is
    craters: float = 0.0  # craters per 1000 square studs
    grain: float = 1.0  # how large the picture of the ground is drawn
    sea: bool = False


STYLES = {
    "meadow": Style(
        cover="turf",
        tones=("3E8B3F", "2F7838"),
        thread="B9D99A",
        ground=("Grass", "LeafyGrass"),
        layers=(
            Layer(0.5, 0.35, "painted", "F4EBD9", ("F4EBD9", "SmoothPlastic"), 0.0),
            Layer(3.6, 0.6, "dirt", "F3E2CB", ("C08E58", "Cardboard"), 0.35),
            Layer(0.6, 1.0, "painted", "E4572E", ("E4572E", "SmoothPlastic"), 0.1),
            Layer(4.0, 2.6, "dirt", "D9BFA2", ("A97948", "Cardboard"), 0.9),
            Layer(3.2, 6.5, "dirt", "BFA189", ("8F643C", "Cardboard"), 1.2),
        ),
    ),
    "snow": Style(
        cover="snow",
        tones=("FFFFFF", "DCEBFA"),
        ground=("Snow", "Glacier"),
        hills=2.8,
        wave=22.0,
        hem=0.75,
        layers=(
            Layer(0.5, 0.45, "painted", "A9DDF5", ("A9DDF5", "SmoothPlastic"), 0.0),
            Layer(3.6, 0.7, "rock", "B9C4E6", ("8B96BC", "Slate"), 0.5),
            Layer(3.6, 2.8, "rock", "98A5D2", ("717CA6", "Slate"), 1.1),
            Layer(3.6, 6.5, "rock", "7886BA", ("566191", "Slate"), 1.4),
        ),
    ),
    "beach": Style(
        cover="sand",
        tones=("FFF6E6", "FFFFFF"),
        ground=("Sand", "Sand"),
        hills=1.8,
        wave=24.0,
        patches=0.0,
        sea=True,
        layers=(
            Layer(0.6, 0.3, "painted", "FFF3D6", ("FFF3D6", "SmoothPlastic"), 0.0),
            Layer(3.6, 0.6, "rock", "EBC79C", ("C9995F", "Sandstone"), 0.6),
            Layer(4.0, 3.0, "rock", "C99F78", ("A97B4C", "Sandstone"), 1.1),
        ),
    ),
    # A pop-up book: moss on midnight-blue card, on a stack of pages, on the cover of the book.
    "graveyard": Style(
        cover="turf",
        tones=("7A749E", "5C9270"),
        thread="B4F5D8",
        ground=("Ground", "LeafyGrass"),
        hills=2.6,
        wave=24.0,
        patches=1.2,
        layers=(
            Layer(0.5, 0.35, "painted", "3A2F6B", ("3A2F6B", "SmoothPlastic"), 0.0),
            Layer(1.0, 0.8, "painted", "E9E2CF", None, 0.08),
            Layer(1.0, 0.55, "painted", "D5CBB4", ("DDD4BE", "SmoothPlastic"), 0.08),
            Layer(1.0, 0.95, "painted", "EFE9D8", None, 0.08),
            Layer(1.0, 0.6, "painted", "CFC4AB", None, 0.08),
            Layer(1.0, 0.9, "painted", "E3DAC4", ("EFE9D8", "SmoothPlastic"), 0.08),
            Layer(1.3, -0.5, "painted", "5B3A8C", ("5B3A8C", "Fabric"), 0.0),
        ),
    ),
    "moon": Style(
        cover="moon",
        tones=("DAD6F6", "B4ACE6"),
        ground=("Slate", "Basalt"),
        hills=2.4,
        wave=20.0,
        patches=0.0,
        craters=1.6,
        hem=0.3,
        layers=(
            Layer(0.5, 0.4, "neon", "FF4FD8", ("FF4FD8", "Neon"), 0.0),
            Layer(3.4, 0.7, "rock", "9C8FE0", ("5F549F", "Slate"), 0.6),
            Layer(0.6, 0.9, "metallic", "C9D2F0", ("C9D2F0", "Metal"), 0.0),
            Layer(3.6, 2.8, "rock", "7568BE", ("463C80", "Slate"), 1.2),
            Layer(3.6, 6.5, "rock", "574B9C", ("332B63", "Slate"), 1.5),
        ),
    ),
}


class Field:
    """A height map that can be asked at any place."""

    def __init__(self, x0, z0, values):
        self.x0, self.z0, self.values = x0, z0, values

    def __call__(self, points):
        points = np.asarray(points, float).reshape(-1, 2)
        rows = [(points[:, 1] - self.z0) / CELL, (points[:, 0] - self.x0) / CELL]
        return map_coordinates(self.values, rows, order=1, mode="nearest")


class Land:
    def __init__(
        self,
        hole,
        style,
        margin=12.0,
        around=None,
        shape=None,
        ponds=(),
        hills=(),
        wild=1.0,
        water=None,
        sea=None,
        seed=1,
        **changes,
    ):
        """
        style    "meadow", "snow", "beach", "graveyard" or "moon"; single values of it can be changed by name
        margin   how far the land goes beyond the lanes
        around   the decks that stand on land (default: all); the others are bridges, piers and flying lanes above it
        shape    more land: a shape, or a list of them
        ponds    shapes that are filled with water; all of them have the same water level
        hills    (x, z, radius, height) of hills you want, for a windmill or a castle; negative heights make hollows
        wild     how high the random hills are: 0 none, 1 usual, 2 twice as high
        water    height of the water; found by itself if left out
        sea      water on all sides up to the horizon
        seed     another number gives another coast and other hills
        """
        if style not in STYLES:
            raise ValueError(f"there is no land called {style!r}; choose one of {', '.join(STYLES)}")
        self.hole, self.margin = hole, margin
        self.style = replace(STYLES[style], **changes)
        self.sea = self.style.sea if sea is None else sea
        self.random = np.random.default_rng([seed, *hole.id.encode()])
        self.ponds = outline.shapely.unary_union(list(ponds)) if len(ponds) else None
        self.water = water
        self.taken = []  # (x, z, radius) of everything standing on the land
        self.strewn = []  # (record in hole._props, radius) of what scatter() has placed
        self._around = [d for d in hole.decks if around is None or d in around]
        self._more = [shape] if shape is not None and not isinstance(shape, (list, tuple)) else list(shape or ())
        self._wishes = list(hills)
        self._wave = Noise(self.random, self.style.wave)
        self._wild = wild
        self._shapes = [d.finished.shape for d in hole.decks] + [t.shape for t in hole.tracks if t.shape is not None]
        self.lanes = shapely.union_all(self._shapes)
        self.coast = self._coastline()
        self.height = self._height_map()
        self.sewn = self._patches()

    # Outline ----------------------------------------------------------------------------------------------------------

    def _coastline(self):
        """The edge of the land, with bays and capes: a list of polygons with a corner about every 1.6 studs."""
        pad = gallery_pad(self.hole, 1.0)
        core = shapely.union_all([d.finished.shape for d in self._around] + self._more)
        if self.ponds is not None:
            core = core | outline.grow(self.ponds, 1)
        near = core.distance(pad) < self.margin + 8
        least = outline.grow(core, 4.5) | (outline.grow(pad, 2.5) if near else Polygon())
        wide = outline.grow(core, self.margin) | (outline.grow(pad, self.margin * 0.4) if near else Polygon())
        wide = outline.grow(outline.grow(wide, 9), -9)
        wide = outline.grow(outline.grow(wide, -5), 5) | least
        coast = []
        amount = min(self.margin * 0.3, 4.5)
        noise = Noise(self.random, 20.0)
        for piece in outline.polygons(wide):
            ring = _ring(Polygon(piece.exterior), 1.0)
            away = outline.outward(ring)
            swing = noise(np.column_stack([ring[:, 0], np.zeros(len(ring)), ring[:, 1]]))[:, 0]
            moved = Polygon(ring + away * (amount * swing)[:, None]).buffer(0) | least.intersection(piece.buffer(1))
            moved = max(outline.polygons(moved), key=lambda p: p.area)
            soft = _ring(Polygon(moved.exterior), 1.0)
            soft = Polygon(gaussian_filter1d(soft, 3.0, axis=0, mode="wrap")).buffer(0)
            soft = outline.grow(outline.grow(soft | least.intersection(piece.buffer(1)), -3.5), 3.5)
            soft = max(outline.polygons(outline.grow(outline.grow(soft, 4), -4)), key=lambda p: p.area)
            coast.append(Polygon(_ring(Polygon(soft.exterior), 1.6)))
        joined = [Polygon(p.exterior) for p in outline.polygons(shapely.union_all(coast))]
        return [Polygon(_ring(p, 1.6)) for p in joined]

    @property
    def shape(self):
        return shapely.union_all(self.coast)

    # Height -----------------------------------------------------------------------------------------------------------

    def _height_map(self):
        shape = self.shape
        x0, z0, x1, z1 = shapely.union_all([shape, self.lanes]).bounds
        x0, z0 = math.floor(x0) - 6.0, math.floor(z0) - 6.0
        nx, nz = int((x1 + 6 - x0) / CELL) + 1, int((z1 + 6 - z0) / CELL) + 1
        gx, gz = np.meshgrid(x0 + np.arange(nx) * CELL, z0 + np.arange(nz) * CELL)
        self._cells = np.column_stack([gx.ravel(), gz.ravel()])
        self._size = nz, nx
        inside = self._mask(shape)

        # Below every lane the land is fixed; no other place may rise above a cone that starts at the lane's edge.
        ceiling, target = np.full((nz, nx), np.inf), np.full((nz, nx), np.nan)
        for deck in self.hole.decks:
            under = self._mask(outline.grow(deck.finished.shape, 1.2))
            floor = np.full((nz, nx), np.nan)
            floor[under] = deck.height(self._cells[under.ravel()]) - self.style.gap
            ceiling = np.minimum(ceiling, _cone(floor, under, 0.5))
            if deck in self._around:
                target = np.fmin(target, floor)
        for track in self.hole.tracks:
            line = np.asarray(track.line, float)
            away, number = cKDTree(line[:, [0, 2]]).query(self._cells)
            half = getattr(track, "width", 6.0) / 2 + 1
            low = line[number, 1] - self.style.gap - 0.8 + 0.5 * np.maximum(away - half, 0)
            ceiling = np.minimum(ceiling, low.reshape(nz, nx))
        self.ceiling = Field(x0, z0, ceiling)
        for part in self._more:  # land without a lane lies as high as the nearest lane
            if np.isnan(target).all():
                target[self._mask(part)] = self.hole.tee[1] - self.style.gap
        if np.isnan(target).all():
            raise ValueError("an island needs a deck to stand around, or a shape")
        target = np.minimum(target, ceiling)

        lanes_away = distance_transform_edt(np.isnan(target)) * CELL
        coast_in = distance_transform_edt(inside) * CELL
        y = _membrane(target)
        lowest = float(np.nanmin(target))
        rim = self._mask(shapely.union_all([ring.boundary.buffer(1.0) for ring in self.coast]))
        calm = target.copy()
        calm[rim & np.isnan(target)] = (lowest + 0.45 * (y - lowest) - 0.5)[rim & np.isnan(target)]
        y = _membrane(calm)

        swell = self._wave(np.column_stack([self._cells[:, 0], np.zeros(len(self._cells)), self._cells[:, 1]]))
        swell = (swell[:, 0] * 0.65 + 0.35).reshape(nz, nx) * self.style.hills * self._wild
        y = y + swell * smooth((lanes_away - 2.5) / 9) * smooth((coast_in - 1) / 8)
        for x, z, radius, height in self._wishes:
            t = np.clip(np.hypot(gx - x, gz - z) / radius, 0, 1)
            y = y + height * smooth((1 - t) * 1.4)
        y = y + self._craters(gx, gz, lanes_away, coast_in)
        y = np.minimum(gaussian_filter(np.minimum(y, ceiling), 1.4), ceiling)

        if self.sea:
            if self.water is None:
                self.water = round(lowest - 1.6, 1)
            shore = np.clip(coast_in / min(9.0, self.margin * 0.8), 0, 1)
            bed = self.water - 5.5
            y = np.minimum(bed + (np.maximum(y, self.water + 0.8) - bed) * np.sqrt(smooth(shore)), ceiling)
        elif self.ponds is not None:
            y = self._dig_ponds(y, ceiling)
        elif self.water is not None:
            raise ValueError("`water` needs ponds or sea=True")
        return Field(x0, z0, y)

    def _mask(self, shape):
        shapely.prepare(shape)
        return shapely.contains_xy(shape, self._cells).reshape(self._size)

    def _dig_ponds(self, y, ceiling):
        """One level for all ponds, a little below the lowest shore; banks that hold the water; round hollows."""
        wet = self._mask(self.ponds)
        away = distance_transform_edt(~wet) * CELL
        shore = (away > 0) & (away < 4)
        if self.water is None:
            # Water fills everything below its level, so no lane's land may lie lower.
            lowest = min(
                np.percentile(y[shore], 10), ceiling[shore].min() - 0.7, ceiling[self._mask(self.shape)].min() - 0.1
            )
            self.water = math.floor((float(lowest) - 0.4) * 10) / 10
        depth = distance_transform_edt(wet) * CELL
        bank = self.water + 0.5
        dry = bank + (y - bank) * smooth((away - 1) / 7)
        dry = np.minimum(np.maximum(dry, bank), np.maximum(ceiling, bank))
        floor = self.water + 0.3 - 3.2 * smooth(depth / 4.5)
        out = gaussian_filter(np.where(wet, np.minimum(floor, ceiling), dry), 0.8)
        return np.where(wet, np.minimum(out, self.water + 0.3), np.maximum(out, self.water + 0.4))

    def _craters(self, gx, gz, lanes_away, coast_in):
        """Round hollows with a raised rim, where there is room for them."""
        out = np.zeros(gx.shape)
        self.pits = []
        for _ in range(round(self.style.craters * self.shape.area / 1000) * 6):
            if len(self.pits) >= round(self.style.craters * self.shape.area / 1000):
                break
            row, column = self.random.integers(0, gx.shape[0]), self.random.integers(0, gx.shape[1])
            radius = self.random.uniform(2.2, 4.6)
            x, z = gx[row, column], gz[row, column]
            if min(lanes_away[row, column], coast_in[row, column]) < radius * 1.4 + 1.5:
                continue
            if any(math.hypot(x - a, z - b) < (radius + r) * 1.5 for a, b, r in self.pits):
                continue
            self.pits.append((x, z, radius))
            t = np.hypot(gx - x, gz - z) / radius
            hollow = np.where(t < 1, -0.32 * radius * (1 - t**2) + 0.16 * radius, 0)
            out += hollow + np.where(t >= 1, 0.16 * radius * np.clip(1 - (t - 1) / 0.6, 0, 1) ** 2, 0)
        return out

    def height_at(self, x, z):
        return float(self.height([(x, z)])[0])

    def lying(self, x, z, turn=0.0, reach=2.0):
        """The frame of something flat that lies on the slope at (x, z), `reach` studs to each side."""
        east, west = self.height_at(x + reach, z), self.height_at(x - reach, z)
        south, north = self.height_at(x, z + reach), self.height_at(x, z - reach)
        up = np.array([west - east, 2 * reach, north - south]) / math.hypot(west - east, 2 * reach, north - south)
        a = math.radians(turn)
        side = up[0] * math.cos(a) - up[2] * math.sin(a)
        back = up[0] * math.sin(a) + up[2] * math.cos(a)
        middle = (east + west + north + south) / 4
        return x, middle, z, math.degrees(math.atan2(back, up[1])), turn, math.degrees(-math.asin(side))

    # Scenery ----------------------------------------------------------------------------------------------------------

    def scatter(
        self,
        names,
        count,
        region=None,
        clumps=0,
        scale=(0.85, 1.2),
        space=1.0,
        keep_off=2.0,
        tilt=0.0,
        sink=0.1,
        seed=1,
        detail=None,
        turn=None,
        anywhere=False,
        tint=None,
    ):
        """
        names     one prop or a list; every place gets one of them at random
        count     how many at most; it stops earlier when there is no more room
        region    a shape they stay in (default: all land)
        clumps    number of groups they gather in; 0 spreads them evenly
        scale     smallest and biggest size
        space     free studs between two things
        keep_off  free studs between a thing and a lane
        tilt      degrees they may lean at random
        detail    True for small extras that slow devices leave out (default: everything lower than 2 studs)
        turn      heading in degrees (default: random)
        anywhere  True also takes places in front of the player's camera; only for flat things
        tint      a colour, or a list to choose from
        Returns the frames of what was placed.
        """
        if count < 1:
            return []
        names = [names] if isinstance(names, str) else list(names)
        random = np.random.default_rng([seed, *self.hole.id.encode(), *"".join(names).encode()])
        region = self.shape if region is None else region & self.shape
        dry = region.difference(self.ponds) if self.ponds is not None else region
        if dry.is_empty:
            raise ValueError("scatter(): this region has no dry land")
        spots = _sprinkle(dry, max(count * 25, 400), clumps, random)
        sizes = {name: np.asarray(get_prop(name).size, float) for name in names}
        placed = []
        pick, factor = random.integers(0, len(names), len(spots)), random.uniform(*scale, len(spots))
        radius = np.array([max(sizes[names[i]][0], sizes[names[i]][2]) / 2 for i in pick]) * factor
        tall = np.array([sizes[names[i]][1] for i in pick]) * factor
        y = self.height(spots)
        points = shapely.points(spots)
        good = shapely.distance(points, self.lanes) > radius + keep_off
        good &= shapely.distance(points, self.shape.boundary) > np.minimum(radius * 0.6 + 1.6, 5)
        good &= shapely.distance(points, gallery_pad(self.hole)) > radius + 0.5
        if self.water is not None:
            good &= y > self.water + 0.25
        if not anywhere:
            good &= ~in_view(self.hole, spots, radius * 0.8, y + tall)
        for i in np.flatnonzero(good):
            x, z = spots[i]
            if any((x - a) ** 2 + (z - b) ** 2 < (radius[i] + r + space) ** 2 for a, b, r in self.taken):
                continue
            lean = random.uniform(-tilt, tilt, 2) if tilt else (0.0, 0.0)
            heading = random.uniform(-180, 180) if turn is None else turn
            frame = (float(x), float(y[i]) - sink * factor[i], float(z), float(lean[0]), heading, float(lean[1]))
            color = tint if tint is None or isinstance(tint, str) else tint[random.integers(len(tint))]
            small = tall[i] < 2 if detail is None else detail
            self.hole.place(
                names[pick[i]], frame, round(float(factor[i]), 2), tint=color, solid=False, detail=bool(small)
            )
            self.taken.append((x, z, radius[i]))
            self.strewn.append((self.hole._props[-1], radius[i]))
            placed.append(frame)
            if len(placed) == count:
                break
        return placed

    def clear(self, x, z, radius):
        """Takes away what scatter() has placed within this circle."""
        gone = [record for record, own in self.strewn if math.dist((x, z), record["at"][:3:2]) < radius + own]
        self.hole._props = [record for record in self.hole._props if not any(record is other for other in gone)]
        self.strewn = [(record, own) for record, own in self.strewn if not any(record is other for other in gone)]
        self.taken.append((x, z, radius))

    # Output -----------------------------------------------------------------------------------------------------------

    def build(self):
        """Adds the terrain and the sculpted land to the hole."""
        self.hole.terrain = self._terrain()
        self._cover()
        self._columns()
        if not self.sea:
            for number, ring in enumerate(self.coast):
                self._base(ring, number)

    def _columns(self):
        """Posts below lanes and tracks that hang high above the land or the sea, so that they look built."""
        land = self.shape
        for deck in self.hole.decks:
            room = deck.finished.shape.buffer(-1.7)
            spots = [(x, z) for part in outline.polygons(room) for x, z in _ring(Polygon(part.exterior), 1.0)]
            self._posts(land, spots, deck.height(spots) - deck.thickness if spots else [], deck.finished.shape)
        for track in self.hole.tracks:
            if track.shape is None or track.supports:
                continue
            along = np.arange(POSTS / 2, track.length, 1.5)
            floor = np.array([track.at(float(s))[:3] for s in along]).reshape(-1, 3)
            under = [track.depth(float(s)) for s in along]
            self._posts(land, floor[:, [0, 2]], floor[:, 1] - under, track.shape)

    def _posts(self, land, spots, tops, own):
        """Places posts at some of the spots, well apart, where nothing else is in the way below."""
        _, _, color, material = world_named(self.hole.world).body
        chosen = []
        for (x, z), top in zip(spots, tops):
            here = shapely.Point(x, z)
            if land.contains(here):
                foot = self.height_at(x, z) - 0.6
            elif self.sea:
                foot = self.water - 5.0
            else:
                continue
            if top - foot < 4 or any(math.dist((x, z), other) < POSTS for other in chosen):
                continue
            if any(shape.distance(here) < 1.6 for shape in self._shapes if not shape.equals(own)):
                continue
            chosen.append((float(x), float(z)))
            tall = top - foot
            post = forms.lathe(
                [(0.95, 0), (0.95, 0.9), (0.5, 1.2), (0.45, tall - 0.8), (0.85, tall - 0.3), (0.85, tall + 0.15)],
                bevel=0.09,
                segments=14,
            )
            mesh = tinted(post, color, dark=0.2)
            mesh.vertices = mesh.vertices + [x, foot, z]
            paint = Paint(color, material)
            parts = [
                Part(CYLINDER, (x, foot + tall / 2, z, 0, 0, 90), (tall + 0.2, 0.95, 0.95), paint),
                Part(CYLINDER, (x, top - 0.1, z, 0, 0, 90), (0.5, 1.7, 1.7), paint),
            ]
            self.hole.scenery("posts", mesh, parts=parts)

    def _patches(self):
        """Pieces of a second colour sewn onto the cover: soft shapes away from the edge."""
        room = self.shape.buffer(-2.2)
        if self.ponds is not None:
            room = room.difference(self.ponds.buffer(1.5))
        found = []
        for _ in range(round(self.style.patches * self.shape.area / 500)):
            if room.is_empty:
                break
            x, z = _sprinkle(room, 1, 0, self.random)[0]
            corners = np.radians(np.arange(0, 360, 60) + self.random.uniform(-14, 14, 6))
            reach = self.random.uniform(3.5, 9.0) * self.random.uniform(0.7, 1.15, 6)
            blob = outline.blob(np.column_stack([x + reach * np.cos(corners) * 1.3, z + reach * np.sin(corners)]))
            if all(blob.distance(other) > 2 for other in found):
                found.append(blob)
        joined = shapely.union_all(found) & room if found else Polygon()
        rounded = outline.grow(outline.grow(joined, -0.8), 0.8)
        return [p for p in outline.polygons(rounded) if p.area > 6]

    def _cover(self):
        """The ground itself, bent down at the edge, in the colours of the cover and its patches."""
        style, hole = self.style, self.hole
        studs = look_info(style.cover)[0] * style.grain
        hidden = shapely.union_all([d.finished.shape.buffer(-1.0) for d in self._around])
        base = [[], []]
        for ring in self.coast:
            edge = np.array(ring.exterior.coords)[:-1]
            away = outline.outward(edge)
            start = edge - away * LIP
            y = self.height(start)
            if self.sea:
                start, points = edge, None
            else:
                points = self._hem(edge, away, y)
            inner = Polygon(start)
            holes = [p for p in outline.polygons(hidden & inner.buffer(-1.2)) if p.area > 12]
            lines = [loop for patch in self.sewn for loop in outline.loops(patch & inner.buffer(-0.5))]
            flat, faces = _fill(start, holes, lines, SPACING)
            middles = flat[faces].mean(axis=1)
            sewn = np.zeros(len(faces), bool)
            for patch in self.sewn:
                sewn |= shapely.contains_xy(patch, middles)
            for tone, own in enumerate((~sewn, sewn)):
                if own.any():
                    base[tone].append(self._drape(flat, faces[own], studs))
            if points is not None:
                base[0].append(_ribbon(style.cover, points, studs, light=(1.0, 1.0, 1.0, 0.97, 0.85, 0.72, 0.5)))
        for tone, meshes in enumerate(base):
            for mesh in meshes:
                hole.scenery("land" if tone == 0 else "land_patch", mesh, color=style.tones[tone])
        if style.thread:
            self._sew()

    def _hem(self, edge, away, y):
        """Rows of points where the cover rolls over the edge and hangs down in soft waves."""
        length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(edge, axis=0), axis=1))])
        around = length[-1] + np.linalg.norm(edge[0] - edge[-1])
        waves = max(3, round(around / 5.5))
        phase = 2 * math.pi * length / around
        drop = np.sin(phase * waves + 1.7 * np.sin(phase * 3)) * 0.5 + np.sin(phase * round(waves * 0.43) + 1) * 0.5
        drop = 1.05 + self.style.hem * drop
        rows = [(LIP, 0.0), (0.45, 0.05), (0.18, 0.2), (0.03, 0.45), (0.0, 0.0), (0.12, 0.0), (0.6, 0.0)]
        out = []
        for i, (inset, down) in enumerate(rows):
            spot = edge - away * inset
            depth = down if i < 4 else drop + (0.0, 0.14, 0.05)[i - 4] - (0.12 if i == 4 else 0)
            out.append(np.column_stack([spot[:, 0], y - depth, spot[:, 1]]))
        return np.stack(out)

    def _drape(self, flat, faces, studs):
        used, faces = np.unique(faces, return_inverse=True)
        points = flat[used]
        y = self.height(points)
        reach = 0.7
        sx = (self.height(points + [reach, 0]) - self.height(points - [reach, 0])) / (2 * reach)
        sz = (self.height(points + [0, reach]) - self.height(points - [0, reach])) / (2 * reach)
        normals = np.column_stack([-sx, np.ones(len(points)), -sz])
        normals /= np.linalg.norm(normals, axis=1, keepdims=True)
        # Dark next to lanes and in hollows, light on top of hills.
        away = shapely.distance(shapely.points(points), self.lanes)
        light = 0.62 + 0.38 * smooth((away + 0.4) / 3.2)
        around = self._mean(points)
        light = light * np.clip(0.93 + 0.09 * (y - around), 0.72, 1.0)
        if self.water is not None:
            light = light * (0.7 + 0.3 * smooth((y - self.water + 0.1) / 0.7))
        colors = np.column_stack([light, light, light, np.ones(len(light))])
        if self.sea:  # sand that fades into deep water
            deep = smooth((self.water - y) / 4.5)[:, None]
            colors[:, :3] *= 1 - deep * (1 - np.array([0.3, 0.62, 0.62]))
        vertices = np.column_stack([points[:, 0], y, points[:, 1]])
        return Mesh(self.style.cover, vertices, faces.reshape(-1, 3), normals, points * [1, -1] / studs, colors)

    def _mean(self, points):
        """The usual height around each point."""
        if not hasattr(self, "_soft"):
            self._soft = Field(self.height.x0, self.height.z0, gaussian_filter(self.height.values, 7))
        return self._soft(points)

    def _sew(self):
        """Thread along the edge and around the patches."""
        lines = [Polygon(ring).buffer(-LIP - 0.5).exterior for ring in self.coast]
        lines += [
            p.buffer(-0.35).exterior
            for p in self.sewn
            if not p.buffer(-0.35).is_empty and p.buffer(-0.35).geom_type == "Polygon"
        ]
        free = outline.grow(self.lanes, 0.6)
        dashes = []
        for line in lines:
            line = line.difference(free)
            line = shapely.line_merge(line) if line.geom_type == "MultiLineString" else line
            for piece in getattr(line, "geoms", [line]):
                if piece.length < 2:
                    continue
                count = round(piece.length / 1.7)
                at = (np.arange(count) + 0.2) / count
                ends = [shapely.line_interpolate_point(piece, at + t / count, normalized=True) for t in (0, 0.6)]
                dashes.append(np.stack([shapely.get_coordinates(e) for e in ends], axis=1))
        if dashes:
            dashes = np.concatenate(dashes)
            mesh = stitches(dashes, lambda p: self.height(p) + 0.01, self.style.thread)
            self.hole.scenery("land_thread", mesh)

    def _base(self, ring, number):
        """The plates below the cover, each a little smaller than the one above."""
        low, deep = self._depths()
        deepest = shapely.length(shapely.maximum_inscribed_circle(ring))
        noise = Noise(self.random, 9.0)
        top = None
        y = low - 0.8
        plate = self._table()  # upper side of the next plate of the part version
        for k, layer in enumerate(self.style.layers):
            inset = min(layer.inset, deepest * (0.12 + 0.11 * k))
            shape = outline.grow(ring, -inset) if inset else ring
            bottom = y - layer.height if k != 1 else min(y - layer.height, deep - 0.6)
            for piece in outline.polygons(shape):
                if piece.area < 20:
                    continue
                line = _ring(Polygon(piece.exterior), 1.6)
                away = outline.outward(line)
                rough = noise(np.column_stack([line[:, 0], np.full(len(line), k * 7.0), line[:, 1]]))[:, 0]
                line = _calm_ring(line + away * (rough * layer.rough)[:, None], 2.4)
                away = outline.outward(line)
                up = self.height(line) - 0.75 if top is None or k == 1 else np.full(len(line), y)
                down = up - layer.height if k == 0 else np.full(len(line), bottom)
                self._plate(layer, line, away, up, down, k, number)
                if k and layer.paint:
                    self._plain_plate(layer, line, plate, bottom, f"land{number + 1}_base{k + 1}")
            top = y
            y = bottom
            plate = bottom if layer.paint and k else plate

    def _depths(self):
        """The lowest place of the edge, and the lowest place of all."""
        low = min(float(self.height(np.array(ring.exterior.coords)).min()) for ring in self.coast)
        return low, min(low, float(self.height.values[self._mask(self.shape)].min()))

    def _table(self):
        """The upper side of the plates in the part version, on which the terrain lies."""
        low, deep = self._depths()
        return min(low - 1.8, deep - 0.3)

    def _plate(self, layer, line, away, up, down, k, number):
        bevel = min(0.22, layer.height * 0.3)
        lean = 0.0 if layer.height < 1.5 else 0.12 * layer.height
        rows = [(bevel, up), (bevel * 0.3, up - bevel * 0.3), (0.0, up - bevel)]
        rows += [(lean, down + bevel), (lean + bevel * 0.3, down + bevel * 0.3), (lean + bevel, down)]
        points = np.stack(
            [np.column_stack([line[:, 0] - away[:, 0] * i, y, line[:, 1] - away[:, 1] * i]) for i, y in rows]
        )
        tile = look_info(layer.look)[0]
        studs = tile or 8.0
        shade_ = np.array([1.0, 1.0, 0.98, 0.84, 0.76, 0.6])
        meshes = [_ribbon(layer.look, points, studs, light=shade_, upright=True)]
        # The first two plates follow the edge of the cover, which hides their upper side.
        for row, turn, light in ((0, 1, 0.9), (-1, -1, 0.5))[k < 2 :]:
            flat = points[row][:, [0, 2]]
            faces = mapbox_earcut.triangulate_float64(flat, np.array([len(flat)])).reshape(-1, 3)
            a, b, c = flat[faces[0]]
            faces = faces if (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) < 0 else faces[:, ::-1]
            normals = np.tile([0.0, turn, 0.0], (len(flat), 1))
            colors = np.column_stack([np.full((len(flat), 3), light), np.ones(len(flat))])
            meshes.append(Mesh(layer.look, points[row], faces[:, ::turn], normals, flat / studs, colors))
        for mesh in meshes:
            if tile is None:
                mesh.colors[:, :3] *= rgb(layer.tint)
                mesh.uvs = None
        name = f"land{number + 1}_base{k + 1}"
        for mesh in meshes:
            self.hole.scenery(name, mesh, color=layer.tint if tile else None)

    def _plain_plate(self, layer, line, level, bottom, name):
        """The same plate as a few blocks and wedges."""
        whole = Polygon(line).buffer(0)
        # The fewest corners that still follow the edge well enough.
        for tolerance in (1.4, 1.8, 2.3, 2.8):
            inner = outline.grow(whole, -tolerance)  # terrain has a ragged edge: nothing may look out below it
            simple = max(
                outline.polygons((inner if inner.area > whole.area / 3 else whole).simplify(tolerance)), key=_area
            )
            flat = plate_parts(simple, 0.0, lambda p: np.full(len(p), level), level - bottom, Paint(*layer.paint))
            if len(flat) <= 24:
                break
        self.hole.scenery(name, parts=flat)

    def _terrain(self):
        """The height map for Roblox: a column every four studs, a little lower than the sculpted land at the lanes."""
        style = self.style
        x0, z0, x1, z1 = self.shape.bounds
        x0, z0 = (COLUMN * math.floor(v / COLUMN) - COLUMN / 2 for v in (x0, z0))
        nx, nz = (int(math.ceil((v1 - v0) / COLUMN)) + 1 for v0, v1 in ((x0, x1), (z0, z1)))
        gx, gz = np.meshgrid(x0 + np.arange(nx) * COLUMN, z0 + np.arange(nz) * COLUMN)
        centres = np.column_stack([gx.ravel(), gz.ravel()])
        land = shapely.contains_xy(self.shape.buffer(0.4), centres)
        top = self.height(centres)
        for dx in (-3, 0, 3):
            for dz in (-3, 0, 3):
                top = np.minimum(top, self.ceiling(centres + (dx, dz)) - 0.1)
        tops = np.where(land, np.round(top * 10), NOTHING).astype(int)
        mats = [style.ground[0]] + ([style.ground[1]] if style.ground[1] != style.ground[0] else [])
        mat = np.ones(len(centres), int)
        for patch in self.sewn if len(mats) > 1 else ():
            mat[shapely.contains_xy(patch, centres)] = 2
        doc = {"x0": int(x0), "z0": int(z0), "nx": nx, "nz": nz, "top": tops.tolist()}
        if not self.sea:
            under = np.minimum(top - 4.6, self._table() - 0.6)
            doc["under"] = np.where(land, np.round(under * 10), NOTHING).astype(int).tolist()
        doc["mats"], doc["mat"] = mats, mat.tolist()
        if self.water is not None:
            doc["water"] = self.water
        if self.sea:
            doc["sea"] = True
        return doc


# Helpers --------------------------------------------------------------------------------------------------------------


def _area(shape):
    return shape.area


def _ring(polygon, step):
    """The outer edge as evenly spaced corners, counter-clockwise in the sense of outline.py."""
    ring = outline.orient(polygon).exterior
    count = max(12, round(ring.length / step))
    return shapely.get_coordinates(shapely.line_interpolate_point(ring, np.arange(count) / count, normalized=True))


def _calm_ring(points, step):
    """A smooth ring without crossings from one that was pushed about."""
    soft = Polygon(gaussian_filter1d(points, 0.8, axis=0, mode="wrap")).buffer(0)
    soft = max(outline.polygons(soft.buffer(-0.9).buffer(0.9)) or outline.polygons(soft), key=lambda p: p.area)
    return _ring(Polygon(soft.exterior), step)


def _cone(floor, under, slope):
    """The height of the nearest lane, rising with the distance from it."""
    away, (row, column) = distance_transform_edt(~under, return_indices=True)
    return floor[row, column] + np.maximum(away * CELL - 1.0, 0) * slope


def _membrane(target):
    """Fills the unknown places of a height map like a rubber skin that is held at the known ones."""
    nz, nx = target.shape
    number = np.arange(nz * nx).reshape(nz, nx)
    known = ~np.isnan(target)
    rows, columns, values = [], [], []
    degree = np.zeros((nz, nx))
    for a, b in ((number[:, :-1], number[:, 1:]), (number[:-1], number[1:])):
        for p, q in ((a, b), (b, a)):
            free = ~known.ravel()[p.ravel()]
            rows.append(p.ravel()[free])
            columns.append(q.ravel()[free])
            values.append(np.full(free.sum(), -1.0))
            np.add.at(degree.reshape(-1), p.ravel(), 1)
    diagonal = np.where(known, 1.0, degree).ravel()
    rows, columns = np.concatenate([*rows, number.ravel()]), np.concatenate([*columns, number.ravel()])
    table = coo_matrix((np.concatenate([*values, diagonal]), (rows, columns)), (nz * nx, nz * nx)).tocsc()
    return spsolve(table, np.where(known, np.nan_to_num(target), 0).ravel()).reshape(nz, nx)


def _sprinkle(region, count, clumps, random):
    """Random points in a region, evenly or gathered in groups."""
    x0, z0, x1, z1 = region.bounds
    shapely.prepare(region)
    centres = _sprinkle(region, clumps, 0, random) if clumps else None
    found = np.empty((0, 2))
    for _ in range(60):
        if clumps:
            spread = 0.12 * math.sqrt(region.area) + 1.5
            points = centres[random.integers(0, len(centres), count * 2)] + random.normal(0, spread, (count * 2, 2))
        else:
            points = random.uniform((x0, z0), (x1, z1), (max(count * 2, 60), 2))
        found = np.vstack([found, points[shapely.contains_xy(region, points)]])
        if len(found) >= count:
            break
    if not len(found):
        found = shapely.get_coordinates(region.representative_point())
    return found[:count]


def _fill(ring, holes, lines, spacing):
    """Triangles between an edge and holes, with corners about `spacing` apart. The corners of the edge come first."""
    chunks, closed = [np.asarray(ring)], [True]
    for shape in [*holes]:
        chunks.append(_ring(Polygon(shape.exterior), spacing or 2.0))
        closed.append(True)
    for line in lines:
        chunks.append(_ring(Polygon(line), spacing or 2.0))
        closed.append(True)
    points = np.concatenate(chunks)
    segments, offset = [], 0
    for chunk in chunks:
        n = np.arange(len(chunk)) + offset
        segments.append(np.column_stack([n, np.roll(n, -1)]))
        offset += len(chunk)
    segments = np.concatenate(segments)
    if spacing:
        x0, z0, x1, z1 = Polygon(ring).bounds
        rows = np.arange(z0, z1, spacing * 0.87)
        inner = np.concatenate(
            [
                np.column_stack(
                    [
                        np.arange(x0 + (i % 2) * spacing / 2, x1, spacing),
                        np.full(len(np.arange(x0 + (i % 2) * spacing / 2, x1, spacing)), z),
                    ]
                )
                for i, z in enumerate(rows)
            ]
        )
        area = Polygon(ring).buffer(-spacing * 0.6)
        edges = shapely.multilinestrings(shapely.linestrings(points[segments]))
        inner = inner[shapely.contains_xy(area, inner)]
        inner = inner[shapely.distance(shapely.points(inner), edges) > spacing * 0.55]
        points = np.vstack([points, inner])
    mesh = {"vertices": points, "segments": segments}
    if holes:
        mesh["holes"] = [Polygon(h.exterior).representative_point().coords[0] for h in holes]
    mesh = triangle.triangulate(mesh, "p")
    return mesh["vertices"], mesh["triangles"][:, ::-1]


def _ribbon(look, points, studs, light, upright=False):
    """A closed band through rows of points (rows, n, 3), from its upper edge to its lower one, front side out."""
    rows, n = points.shape[:2]
    points = np.concatenate([points, points[:, :1]], axis=1)
    around = np.gradient(points, axis=1)
    around[:, 0] = around[:, -1] = points[:, 1] - points[:, -2]
    down = np.gradient(points, axis=0)
    normals = np.cross(around, down)  # rings run so that this points away from the land
    normals /= np.maximum(np.linalg.norm(normals, axis=2, keepdims=True), 1e-9)
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points[0], axis=0), axis=1))])
    tiles = max(1, round(along[-1] / studs))
    u = np.tile(along / along[-1] * tiles, (rows, 1))
    if upright:
        v = points[..., 1] / studs
    else:
        steps = np.linalg.norm(np.diff(points, axis=0), axis=2)
        v = -np.concatenate([np.zeros((1, n + 1)), np.cumsum(steps, axis=0)]) / studs
    k = np.arange(rows - 1)[:, None] * (n + 1) + np.arange(n)[None]
    a, b, c, d = k, k + 1, k + n + 1, k + n + 2
    faces = np.concatenate([np.stack([a, c, d], -1).reshape(-1, 3), np.stack([a, d, b], -1).reshape(-1, 3)])
    corners = points.reshape(-1, 3)
    front = np.cross(corners[faces[:, 1]] - corners[faces[:, 0]], corners[faces[:, 2]] - corners[faces[:, 0]])
    if np.einsum("ij,ij->i", front, normals.reshape(-1, 3)[faces[:, 0]]).sum() < 0:
        faces = faces[:, ::-1]
    light = np.repeat(np.asarray(light, float), n + 1)
    colors = np.column_stack([light, light, light, np.ones(len(light))])
    return Mesh(look, corners, faces, normals.reshape(-1, 3), np.column_stack([u.ravel(), v.ravel()]), colors)
