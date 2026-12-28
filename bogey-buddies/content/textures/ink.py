"""Drawing with scissors: shapes are cut out of paper and stuck on top of each other.

Shapes are shapely geometries on a board from -50 to 50, y upwards, combined with | (join), - (cut off) and & (overlap).
A Picture is a pile of them. It can be painted white with soft grey shades, ready to be tinted, or in colour.
"""

from dataclasses import dataclass

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy import ndimage
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon

from .fields import mix, rgb

BOARD = 100.0
INK = "35294A"
_SHARP = 4  # masks are drawn this many times larger and averaged, which gives clean edges


# Shapes -----------------------------------------------------------------------------------------------------------


def disc(x, y, radius):
    return Point(x, y).buffer(radius, 32)


def ellipse(x, y, half_width, half_height, turn=0):
    return affinity.rotate(affinity.scale(disc(x, y, 1), half_width, half_height), turn)


def box(x, y, width, height, corner=0, turn=0):
    """A rectangle around (x, y)."""
    shape = shapely.box(x - width / 2, y - height / 2, x + width / 2, y + height / 2)
    return affinity.rotate(soften(shape, corner), turn)


def polygon(*points, corner=0):
    return soften(Polygon(points), corner)


def line(*points, width):
    """A stroke with round ends."""
    return LineString(points).buffer(width / 2, 16)


def smooth(points, steps=14):
    """More points along a soft curve through the given ones."""
    p = np.asarray(points, float)
    p = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    t = np.linspace(0, 1, steps, endpoint=False)[:, None]
    pieces = [
        0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3)
        for a, b, c, d in zip(p, p[1:], p[2:], p[3:])
    ]
    return np.concatenate([*pieces, p[-2:-1]])


def curve(*points, width):
    """A stroke along a soft curve. `width` may be a pair: at the start and at the end."""
    path = smooth(points)
    if not isinstance(width, tuple):
        return LineString(path).buffer(width / 2, 16)
    sizes = np.linspace(width[0], width[1], len(path)) / 2
    dots = [Point(p).buffer(max(r, 0.05), 12) for p, r in zip(path, sizes)]
    return shapely.union_all([(a | b).convex_hull for a, b in zip(dots, dots[1:])])


def arc(x, y, radius, width, start, end):
    """A stroke along a circle, from one angle to another: degrees, counter-clockwise from the right."""
    angles = np.radians(np.linspace(start, end, max(8, int(abs(end - start) / 4))))
    return line(*zip(x + radius * np.cos(angles), y + radius * np.sin(angles)), width=width)


def ring(x, y, radius, width):
    return disc(x, y, radius + width / 2) - disc(x, y, radius - width / 2)


def star(x, y, outer, inner, tips=5, turn=0, corner=0):
    angles = np.radians(90 + turn + np.arange(2 * tips) * 180 / tips)
    reach = np.where(np.arange(2 * tips) % 2 == 0, outer, inner)
    return polygon(*zip(x + reach * np.cos(angles), y + reach * np.sin(angles)), corner=corner)


def soften(shape, radius):
    """Rounds every corner, inside and outside ones."""
    if not radius:
        return shape
    return shape.buffer(-radius, 16).buffer(2 * radius, 16).buffer(-radius, 16)


def move(shape, dx, dy):
    return affinity.translate(shape, dx, dy)


def turn(shape, degrees, about=(0, 0)):
    return affinity.rotate(shape, degrees, origin=about)


def scale(shape, across, up=None, about=(0, 0)):
    return affinity.scale(shape, across, across if up is None else up, origin=about)


def around(shape, count, start=0):
    """Copies of a shape in a circle."""
    return shapely.union_all([turn(shape, start + 360 * i / count) for i in range(count)])


def mask(shape, pixels, height=None):
    """How much of each pixel the shape covers, 0 to 1. The board fills the width; `height` is for wide pictures."""
    rows = height or pixels
    canvas = Image.new("L", (pixels * _SHARP, rows * _SHARP))
    draw, unit = ImageDraw.Draw(canvas), pixels * _SHARP / BOARD
    middle = np.array([pixels, rows]) * _SHARP / 2

    def corners(loop):
        return [tuple(p) for p in np.asarray(loop.coords) * (unit, -unit) + middle - 0.5]

    for piece in getattr(shape, "geoms", [shape]):
        if isinstance(piece, Polygon) and not piece.is_empty:
            draw.polygon(corners(piece.exterior), fill=255)
            for hole in piece.interiors:
                draw.polygon(corners(hole), fill=0)
    return np.asarray(canvas.reduce(_SHARP), np.float32) / 255


# Pictures ---------------------------------------------------------------------------------------------------------


@dataclass
class Layer:
    kind: str  # "sheet": own piece of paper, "mark": printed on what is below, "cut": a hole, "glass": clear film
    shape: object
    color: str
    tone: float


class Picture:
    def __init__(self):
        self.layers = []

    def add(self, shape, color, tone=1.0):
        """A piece of paper. In the white version a gap separates it from what lies below, so it reads in any tint."""
        self.layers.append(Layer("sheet", shape, color, tone))

    def mark(self, shape, color, tone=0.72):
        """Printed on the paper below, for things that are nice to see but not needed."""
        self.layers.append(Layer("mark", shape, color, tone))

    def cut(self, shape, color=INK):
        """A hole in the white version, a colour in the other."""
        self.layers.append(Layer("cut", shape, color, 0.0))

    def glass(self, shape, color, solid=0.28):
        """Clear film; `solid` says how much of it is visible."""
        self.layers.append(Layer("glass", shape, color, solid))

    def fit(self, reach):
        """Shrinks and moves the picture as little as needed to stay within `reach` of the middle on all sides."""
        whole = shapely.union_all([layer.shape for layer in self.layers])
        left, low, right, high = whole.bounds
        middle, factor = ((left + right) / 2, (low + high) / 2), min(1, 2 * reach / max(right - left, high - low))
        half = np.array([right - left, high - low]) * factor / 2
        shift = np.clip(middle, half - reach, reach - half) - middle
        for layer in self.layers:
            layer.shape = move(scale(layer.shape, factor, about=middle), *shift)
        return self


def _shifted(field, rows):
    """Moves a mask down by some rows (up if negative)."""
    return ndimage.shift(field, (rows, 0), order=1, mode="constant")


def _lower_edge(cover, unit):
    """The strip along the lower edges of a piece, where a thick sheet of paper is in its own shade."""
    raised = ndimage.gaussian_filter(_shifted(cover, -6.5 * unit), 1.6 * unit)
    return cover * (1 - np.clip(raised * 1.15, 0, 1))


def _cover(alpha, color, new_alpha, new_color):
    """Puts something on top; colours are not multiplied with alpha."""
    out = new_alpha + alpha * (1 - new_alpha)
    safe = np.maximum(out, 1e-6)[..., None]
    return out, (new_color * new_alpha[..., None] + color * (alpha * (1 - new_alpha))[..., None]) / safe


def paint_white(picture, pixels, gap=5.0):
    """(alpha, value) of a picture in white and soft greys, ready to be tinted."""
    unit = pixels / BOARD
    alpha, value = np.zeros((pixels, pixels), np.float32), np.ones((pixels, pixels), np.float32)
    height = np.linspace(1, 0, pixels, dtype=np.float32)[:, None]
    for layer in picture.layers:
        cover = mask(layer.shape, pixels)
        if layer.kind == "cut":
            alpha = alpha * (1 - cover)
        elif layer.kind == "mark":
            value = mix(value, layer.tone, cover)
        elif layer.kind == "glass":
            alpha = np.maximum(alpha, layer.tone * cover)
        else:
            alpha = alpha * (1 - mask(layer.shape.buffer(gap, 16), pixels))
            shade = layer.tone * (0.95 + 0.05 * height) * (1 - 0.24 * _lower_edge(cover, unit))
            value = np.where(cover > 0, shade, value)
            alpha = np.maximum(alpha, cover)
    return alpha, value


def deeper(color, amount=0.5):
    """A darker colour that stays lively: towards the ink, not towards grey."""
    color = np.asarray(color, np.float32)
    return mix(color, color * (0.45, 0.33, 0.52) + rgb(INK) * 0.12, amount)


def paint_color(picture, pixels, rim=4.6):
    """(alpha, colour) of a picture in its own colours, every piece with a darker rim and a thick lower edge."""
    unit = pixels / BOARD
    alpha, color = np.zeros((pixels, pixels), np.float32), np.ones((pixels, pixels, 3), np.float32)
    height = np.linspace(1, 0, pixels, dtype=np.float32)[:, None, None]
    for layer in picture.layers:
        cover, own = mask(layer.shape, pixels), rgb(layer.color)
        if layer.kind == "sheet":
            alpha, color = _cover(alpha, color, mask(layer.shape.buffer(rim, 16), pixels), deeper(own))
            sheen = cover * np.clip(ndimage.gaussian_filter(1 - _shifted(cover, 4.5 * unit), 1.2 * unit), 0, 1)
            paper = np.clip(own * (0.97 + 0.07 * height) + 0.13 * sheen[..., None], 0, 1)
            paper = mix(paper, deeper(own, 0.36), _lower_edge(cover, unit)[..., None])
            alpha, color = _cover(alpha, color, cover, paper)
        elif layer.kind == "glass":
            alpha, color = _cover(alpha, color, layer.tone * cover, own)
        else:
            color = mix(color, own, (cover * (alpha > 0))[..., None])
    return alpha, color


def shrink_picture(alpha, color, factor):
    """Averages blocks of pixels, weighted by how solid they are, so that edges keep their colour."""
    n, m = alpha.shape[0] // factor, alpha.shape[1] // factor
    weight = alpha.reshape(n, factor, m, factor).sum(axis=(1, 3))
    color = np.broadcast_to(color if color.ndim == 3 else color[..., None], (*alpha.shape, 3))
    total = (color * alpha[..., None]).reshape(n, factor, m, factor, 3).sum(axis=(1, 3))
    return weight / factor**2, total / np.maximum(weight, 1e-6)[..., None]


def bleed(alpha, color):
    """Gives invisible pixels the colour of the nearest visible one. Otherwise scaling a picture makes dark fringes."""
    empty = alpha < 1 / 255
    if empty.all() or not empty.any():
        return color
    rows, columns = ndimage.distance_transform_edt(empty, return_distances=False, return_indices=True)
    return color[rows, columns]


def to_image(alpha, color):
    """An RGBA image from fields between 0 and 1."""
    pixels = np.concatenate([bleed(alpha, color), alpha[..., None]], axis=-1)
    return Image.fromarray(np.round(np.clip(pixels, 0, 1) * 255).astype(np.uint8), "RGBA")
