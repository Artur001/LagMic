"""Collages that look like real cloth: felt, thread, buttons and golf balls, lit softly from the upper left.

A Relief keeps a height for every pixel, like a map with hills. Light and shadows are computed from it, so whatever is
put on top of something else throws a shadow on it. Lengths are board units as in ink.py, the picture is 100 wide.
"""

import functools

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
from shapely.geometry import LineString

from .fields import mix, rgb, smoothstep
from .ink import BOARD, INK, arc, disc, ellipse, mask, move, scale, turn

_LIGHT = np.array([-0.50, 0.62, 0.70])
_LIGHT /= np.linalg.norm(_LIGHT)
THREAD = "FFF3DC"


@functools.lru_cache(maxsize=2)
def fibres(rows, columns, seed=7, length=17, directions=14):
    """Short straight hairs in all directions, 0 to 1: the surface of felt."""
    rng = np.random.default_rng(seed)
    total = np.zeros((rows, columns), np.float32)
    up, across = np.fft.fftfreq(rows)[:, None], np.fft.rfftfreq(columns)[None, :]
    for i in range(directions):
        angle = np.pi * (i + rng.uniform(0, 1)) / directions
        roots = (rng.random((rows, columns)) < 0.008) * rng.uniform(0.4, 1, (rows, columns))
        # A hair is a point smeared out along its direction, and a little across.
        along = np.cos(angle) * across + np.sin(angle) * up
        side = np.cos(angle) * up - np.sin(angle) * across
        smear = np.sinc(along * length) * np.exp(-2 * (np.pi * side * 0.8) ** 2)
        hairs = np.fft.irfft2(np.fft.rfft2(roots) * smear, s=total.shape)
        total = np.maximum(total, hairs / np.percentile(hairs, 99.8))
    return np.clip(total, 0, 1).astype(np.float32)


class Relief:
    def __init__(self, columns, rows, seed=1):
        self.columns, self.rows, self.unit = columns, rows, columns / BOARD
        self.rng = np.random.default_rng(seed)
        self.height = np.zeros((rows, columns), np.float32)
        self.alpha = np.zeros((rows, columns), np.float32)
        self.gloss = np.zeros((rows, columns), np.float32)
        self.color = np.ones((rows, columns, 3), np.float32) * 0.5
        self.x, self.y = np.meshgrid(
            ((np.arange(columns) + 0.5 - columns / 2) / self.unit).astype(np.float32),
            ((rows / 2 - np.arange(rows) - 0.5) / self.unit).astype(np.float32),
        )

    def _window(self, x, y, reach):
        """The pixels within `reach` of a place, cut off at the edge of the picture."""
        column, row = x * self.unit + self.columns / 2, self.rows / 2 - y * self.unit
        r = reach * self.unit
        rows = slice(max(0, int(row - r)), max(0, int(row + r) + 2))
        return rows, slice(max(0, int(column - r)), max(0, int(column + r) + 2))

    # Materials --------------------------------------------------------------------------------------------------------

    def felt(self, shape, color, level, thick=1.3, edge=1.1, puff=0.0, fuzz=1.0):
        """A piece of felt lying at a height of `level`. `puff` stuffs it like a cushion."""
        cover = mask(shape, self.columns, self.rows)
        inland = ndimage.distance_transform_edt(cover > 0.5).astype(np.float32) / self.unit
        hairs = fibres(self.rows, self.columns) - 0.35
        rise = thick * np.sqrt(np.clip(1 - (1 - np.clip(inland / edge, 0, 1)) ** 2, 0, 1))
        if puff:
            rise = rise + ndimage.gaussian_filter(puff * (1 - np.exp(-inland / 4.5)), 0.6 * self.unit)
        self.height = np.where(cover > 0.5, level + rise + 0.10 * fuzz * hairs, self.height)
        cloth = rgb(color) * (1 + 0.13 * fuzz * hairs)[..., None]
        self.color = mix(self.color, np.clip(cloth, 0, 1), cover[..., None])
        self.gloss = self.gloss * (1 - cover)
        self.alpha = np.maximum(self.alpha, cover)

    def paint(self, shape, color, gloss=None):
        """Colour only; the shape below stays as it is."""
        cover = mask(shape, self.columns, self.rows) * (self.alpha > 0)
        self.color = mix(self.color, rgb(color), cover[..., None])
        if gloss is not None:
            self.gloss = mix(self.gloss, gloss, cover)

    def stitch(self, start, end, width=1.5, color=THREAD):
        """One stitch: a short twisted thread that comes out of the cloth and dives in again, pulling the cloth down."""
        start, end = np.asarray(start, float), np.asarray(end, float)
        length, radius = np.linalg.norm(end - start), width / 2
        direction = (end - start) / length
        index = self._window(*(start + end) / 2, length / 2 + 3 * width)
        dx, dy = self.x[index] - start[0], self.y[index] - start[1]
        along, across = dx * direction[0] + dy * direction[1], dy * direction[0] - dx * direction[1]
        inside = np.clip(along, 0, length)
        away = np.hypot(along - inside, across)
        ends = np.exp(-(((along - inside) ** 2 + across**2 + (np.minimum(inside, length - inside)) ** 2) / width**2))
        ground = self.height[index] - 0.55 * width * ends - 0.22 * width * np.exp(-((away / width) ** 2))
        arch = np.sqrt(np.clip(np.sin(np.pi * np.clip((along + radius) / (length + width), 0, 1)), 0, 1))
        body = np.sqrt(np.clip(1 - (away / radius) ** 2, 0, 1))
        thread = np.median(self.height[index]) - 0.3 * width + width * (0.55 * arch + 0.55 * body)
        twist = np.sin(2 * np.pi * (along / (0.75 * width) + 0.5 * across / width))
        cover = smoothstep(radius + 0.5 / self.unit, radius - 0.5 / self.unit, away)
        self.height[index] = np.where(cover > 0.5, thread + 0.05 * width * twist, ground)
        strand = np.clip(rgb(color) * (0.95 + 0.06 * twist)[..., None], 0, 1)
        self.color[index] = mix(self.color[index], strand, cover[..., None])
        self.gloss[index] = mix(self.gloss[index], 0.12, cover)

    def seam(self, path, length=3.4, gap=2.3, width=1.5, color=THREAD):
        """Stitches along a line (or several)."""
        for piece in getattr(path, "geoms", [path]):
            if piece.length < length * 1.5:
                continue
            count = max(1, round(piece.length / (length + gap)))
            pitch = piece.length / count
            for i in range(count):
                middle = (i + 0.5) * pitch + self.rng.normal(0, 0.12)
                a, b = (piece.interpolate(middle + s * length / 2 * pitch / (length + gap)) for s in (-1, 1))
                wobble = self.rng.normal(0, 0.1, 4)
                self.stitch((a.x + wobble[0], a.y + wobble[1]), (b.x + wobble[2], b.y + wobble[3]), width, color)

    def hem(self, shape, inset=2.2, inside=None, **thread):
        """A seam along the edge of a shape; `inside` limits it to a region."""
        for piece in getattr(shape.buffer(-inset, 16), "geoms", [shape.buffer(-inset, 16)]):
            for loop in (piece.exterior, *piece.interiors):
                self.seam(LineString(loop.coords) if inside is None else loop.intersection(inside), **thread)

    def rope(self, radius, width, color, level, strands=132, stripe=None):
        """The thick thread border of a stitched badge, with a second colour wound in if `stripe` is given."""
        away, angle = np.hypot(self.x, self.y), np.arctan2(self.y, self.x)
        across = (away - radius) / (width / 2)
        cover = smoothstep(1 + 1 / (self.unit * width), 1 - 1 / (self.unit * width), np.abs(across))
        groove = np.abs(np.sin(strands / 2 * angle + 0.9 * across)) ** 0.7
        body = np.sqrt(np.clip(1 - across**2, 0, 1))
        self.height = np.where(cover > 0.5, level + width * (0.5 * body + 0.09 * groove), self.height)
        thread = rgb(color)
        if stripe:
            wound = np.sin(strands / 12 * angle + 0.15 * across)
            thread = np.where((wound > 0)[..., None], thread, rgb(stripe))
        self.color = mix(self.color, thread * (0.8 + 0.2 * groove)[..., None], cover[..., None])
        self.gloss = mix(self.gloss, 0.16, cover)
        self.alpha = np.maximum(self.alpha, cover)

    def button(self, x, y, radius, color, level):
        """A round button with four holes, sewn on with two crossed stitches."""
        away = np.hypot(self.x - x, self.y - y) / radius
        cover = smoothstep(1 + 0.7 / (self.unit * radius), 1 - 0.7 / (self.unit * radius), away)
        rim = np.exp(-(((away - 0.82) / 0.13) ** 2))
        lift = level + radius * (0.2 * np.sqrt(np.clip(1 - np.clip((away - 0.75) / 0.25, 0, 1) ** 2, 0, 1)) + 0.1 * rim)
        for angle in np.radians((45, 135, 225, 315)):
            hole = np.hypot(self.x - x - 0.3 * radius * np.cos(angle), self.y - y - 0.3 * radius * np.sin(angle))
            lift = lift - 0.2 * radius * smoothstep(0.15, 0.1, hole / radius)
        self.height = np.where(cover > 0.5, lift, self.height)
        self.color = mix(self.color, rgb(color), cover[..., None])
        self.gloss = mix(self.gloss, 0.45, cover)
        self.alpha = np.maximum(self.alpha, cover)
        for angle in np.radians((45, 135)):
            step = 0.3 * radius * np.array([np.cos(angle), np.sin(angle)])
            self.stitch((x, y) - step, (x, y) + step, 0.17 * radius)

    def golf_ball(self, x, y, radius, level, tilt=0.0, face=True, flat=0.62):
        """A golf ball buddy: glossy, with dimples that stop where the face is."""
        dx, dy = (self.x - x) / radius, (self.y - y) / radius
        away = np.hypot(dx, dy)
        cover = smoothstep(1 + 0.7 / (self.unit * radius), 1 - 0.7 / (self.unit * radius), away)
        dome = np.sqrt(np.clip(1 - away**2, 0, 1))
        count = 190
        z = 1 - 2 * (np.arange(count) + 0.5) / count
        spin = np.arange(count) * np.pi * (3 - np.sqrt(5))
        spots = np.stack([np.sqrt(1 - z**2) * np.cos(spin), np.sqrt(1 - z**2) * np.sin(spin), z], axis=1)
        here = cover > 0
        gap = cKDTree(spots).query(np.stack([dx[here], dy[here], dome[here]], axis=1))[0]
        dent = np.zeros_like(away)
        dent[here] = np.clip(1 - (gap / 0.115) ** 2, 0, 1) ** 1.2
        if face:
            c, s = np.cos(tilt), np.sin(tilt)
            fx, fy = dx * c + dy * s, dy * c - dx * s
            dent *= smoothstep(0.62, 0.86, np.hypot(fx, (fy - 0.0) * 1.05))
        self.height = np.where(cover > 0.5, level + radius * (flat * dome - 0.03 * dent), self.height)
        white = rgb("FFFDF7") * (1 - 0.07 * dent)[..., None]
        self.color = mix(self.color, white, cover[..., None])
        self.gloss = mix(self.gloss, 0.5, cover)
        self.alpha = np.maximum(self.alpha, cover)
        if face:
            self.face(x, y, radius, tilt)

    def face(self, x, y, size, tilt=0.0):
        """Two bright eyes, rosy cheeks and a smile, painted on whatever is there."""

        def place(shape):
            return move(turn(scale(shape, size), np.degrees(tilt)), x, y)

        for side in (-1, 1):
            self.blush(*np.asarray(place(disc(0.52 * side, -0.2, 0.01)).centroid.coords[0]), 0.19 * size, "FF9AA5")
            self.paint(place(ellipse(0.27 * side, 0.13, 0.125, 0.2)), INK, 0.8)
            self.paint(place(disc(0.27 * side - 0.035, 0.21, 0.05)), "FFFFFF")
        self.paint(place(arc(0, -0.06, 0.29, 0.085, 208, 332)), INK, 0.6)

    def blush(self, x, y, radius, color):
        glow = np.exp(-((np.hypot(self.x - x, self.y - y) / radius) ** 2) * 1.6) * (self.alpha > 0)
        self.color = mix(self.color, rgb(color), (0.75 * glow)[..., None])

    # Light ------------------------------------------------------------------------------------------------------------

    def _shadow(self, height):
        """How much of the key light reaches each pixel, 0 to 1, with softer edges further away."""
        lit = np.ones_like(height)
        level = np.hypot(_LIGHT[0], _LIGHT[1])
        for i in range(1, 17):
            far = (i / 16) ** 1.7 * 9.0 * self.unit
            rows, columns = int(round(_LIGHT[1] / level * far)), int(round(-_LIGHT[0] / level * far))
            above = np.roll(height, (rows, columns), axis=(0, 1)) - height - far * _LIGHT[2] / level
            lit = np.minimum(lit, 1 - np.clip(above / (0.35 * far + 1.0), 0, 1))
        return lit

    def lit(self):
        """(alpha, colour) of the finished picture."""
        height = self.height * self.unit
        slope_y, slope_x = np.gradient(height)
        normal = np.stack([-slope_x, slope_y, np.ones_like(height)], axis=-1)
        normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        shadow = ndimage.gaussian_filter(self._shadow(height), 0.1 * self.unit)
        hollow = np.zeros_like(height)
        for reach, weight in ((0.5, 0.35), (1.6, 0.4), (4.5, 0.35)):
            depth = ndimage.gaussian_filter(height, reach * self.unit) - height
            hollow += weight * np.clip(depth / (reach * self.unit), 0, 1)
        open_sky = (1 - 0.85 * np.clip(hollow, 0, 1)) * (1 + 0.12 * normal[..., 1])
        key = np.clip(normal @ _LIGHT, 0, None) / _LIGHT[2] * shadow
        warm, cool = np.array([1.03, 1.0, 0.95]), np.array([0.97, 0.99, 1.06])
        light = 0.44 * open_sky[..., None] * cool + 0.56 * key[..., None] * warm
        half = _LIGHT + (0, 0, 1)
        half /= np.linalg.norm(half)
        shine = self.gloss * np.clip(normal @ half, 0, 1) ** 60 * shadow
        linear = np.clip(self.color, 0, 1) ** 2.2 * light + (0.75 * shine)[..., None]
        return self.alpha, np.clip(linear, 0, 1) ** (1 / 2.2)
