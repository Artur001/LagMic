"""What a material is, and how it becomes the picture files the game uses.

A material is a function that gets a Tile and returns a Surface: a height in studs, a colour, a roughness. Everything
is painted at twice the final size and then scaled down, which keeps edges soft. The normal map is computed from the
height, so light always fits the shape, at the material's real size in the world.
"""

from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image

from .fields import Tile

ASSETS = Path(__file__).resolve().parents[2] / "assets"
OVERSAMPLING = 2
MATERIALS = {}


@dataclass
class Surface:
    """Fields of one tile: height in studs, the rest 0..1. Colours are sRGB, (rows, columns, 3)."""

    height: np.ndarray
    color: np.ndarray
    rough: np.ndarray | float
    metal: np.ndarray | float | None = None
    emissive: np.ndarray | None = None  # brightness of the glow; the colour map gives its colour


@dataclass
class Material:
    name: str
    studs: float
    pixels: int
    tint: bool  # nearly white, gets its colour from the tint
    build: object


def material(name, studs, pixels=512, tint=False):
    """Decorator: registers a function that paints one material."""

    def register(build):
        MATERIALS[name] = Material(name, studs, pixels, tint, build)
        return build

    return register


def shrink(field, factor):
    """Averages blocks of pixels."""
    if factor == 1:
        return field
    n = field.shape[0] // factor
    return field.reshape(n, factor, n, factor, *field.shape[2:]).mean(axis=(1, 3))


def normal_map(height, step):
    """OpenGL normal map (red: to the right, green: up in the picture) of a height field; `step` is studs per pixel."""
    across = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * step)
    up = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) / (2 * step)
    normal = np.stack([-across, -up, np.ones_like(height)], axis=-1)
    return normal / np.linalg.norm(normal, axis=-1, keepdims=True)


def paint(item):
    """Runs a material and returns its finished maps as 8 bit arrays, by name."""
    surface = item.build(Tile(item.studs, item.pixels * OVERSAMPLING))
    shape = (item.pixels * OVERSAMPLING,) * 2

    def finished(field):
        return shrink(np.broadcast_to(np.asarray(field, np.float32), (*shape, *np.shape(field)[2:])), OVERSAMPLING)

    linear = np.clip(surface.color, 0, 1) ** 2.2
    maps = {
        "color": to_bytes(finished(linear) ** (1 / 2.2)),
        "normal": to_bytes(normal_map(finished(surface.height), item.studs / item.pixels) * 0.498 + 0.498),
        "rough": to_bytes(finished(surface.rough)),
    }
    if surface.metal is not None:
        maps["metal"] = to_bytes(finished(surface.metal))
    if surface.emissive is not None:
        maps["emissive"] = to_bytes(finished(surface.emissive))
    return maps


def to_bytes(field):
    return np.round(np.clip(field, 0, 1) * 255).astype(np.uint8)


JPEG_QUALITY = {"color": 88, "normal": 90, "rough": 82, "metal": 82, "emissive": 85}


def save(item, folder=ASSETS / "textures"):
    """Paints a material and writes its files. Returns the maps and the number of bytes."""
    folder.mkdir(parents=True, exist_ok=True)
    maps, size = paint(item), 0
    for kind, pixels in maps.items():
        path = folder / f"{item.name}_{kind}.jpg"
        Image.fromarray(pixels).save(path, quality=JPEG_QUALITY[kind], subsampling=0, optimize=True)
        size += path.stat().st_size
    return maps, size
