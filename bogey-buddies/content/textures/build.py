"""Paints textures and pictures into assets/.

python -m textures.build                 everything
python -m textures.build turf icons      only these (a word like "emblem" takes everything that starts with it)
python -m textures.build --list          the names
"""

import argparse
import json
import time

import numpy as np
from PIL import Image

from . import emblems, ground, icons, logo, made, skies, sprites  # noqa: F401  (ground and made register materials)
from .fields import smoothstep
from .ink import to_image
from .material import ASSETS, MATERIALS, save

# Looks without a texture show the colours painted onto the mesh itself.
PLAIN_LOOKS = {
    "painted": {"material": "SmoothPlastic"},
    "gloss": {"material": "Plastic", "reflectance": 0.06},
    "metallic": {"material": "Metal", "reflectance": 0.12},
    "neon": {"material": "Neon"},
    "glass": {"material": "Glass", "transparency": 0.45, "reflectance": 0.08},
    "clear": {"material": "SmoothPlastic", "transparency": 0.72, "reflectance": 0.1},
}
# The Roblox material that comes closest, for parts and for meshes whose texture is missing.
ROBLOX = {
    "turf": "Grass",
    "rough": "LeafyGrass",
    "sand": "Sand",
    "snow": "Snow",
    "ice": "Ice",
    "dirt": "Ground",
    "moon": "Sand",
    "lava": "CrackedLava",
    "water": "Glass",
    "planks": "WoodPlanks",
    "timber": "Wood",
    "bark": "Wood",
    "hay": "Grass",
    "stone": "Cobblestone",
    "cobble": "Pebble",
    "brick": "Brick",
    "rock": "Rock",
    "fabric": "Fabric",
    "shingles": "RoofShingles",
    "panels": "Metal",
    "tiles": "CeramicTiles",
    "metal": "Metal",
}
# Black with alpha. Exactly 0 would make Roblox draw them with hard edges.
SHADOWS = {
    name: {"texture": name, "material": "SmoothPlastic", "studs": 1, "transparency": 0.02, "reflectance": 0}
    for name in ("shade", "blob")
}


def looks():
    table = {}
    for name, look in PLAIN_LOOKS.items():
        table[name] = {"studs": 8, "transparency": 0, "reflectance": 0, **look}
    for name, item in MATERIALS.items():
        table[name] = {
            "texture": name,
            "material": ROBLOX[name],
            "studs": item.studs,
            "transparency": 0,
            "reflectance": 0,
        }
    return table | SHADOWS


def write_looks():
    rows = [f'  "{name}": {json.dumps(look)}' for name, look in looks().items()]
    (ASSETS / "looks.json").write_text("{\n" + ",\n".join(rows) + "\n}\n")


def write_picture(name, image):
    folder = ASSETS / "images"
    folder.mkdir(parents=True, exist_ok=True)
    if image.mode == "RGB":  # skies: large, solid, no sharp edges
        path = folder / f"{name}.jpg"
        image.save(path, quality=90, subsampling=0, optimize=True)
    else:
        path = folder / f"{name}.png"
        image.save(path, optimize=True)
    return path.stat().st_size


def paint_icons(which):
    rows = [f'  "{name}": {json.dumps(cell)}' for name, cell in icons.cells().items()]
    (ASSETS / "images").mkdir(parents=True, exist_ok=True)
    (ASSETS / "images" / "icons.json").write_text("{\n" + ",\n".join(rows) + "\n}\n")
    return to_image(*icons.sheets()[which])


def paint_sky(name, side):
    """With a little noise, below one step of brightness, so that wide soft colours show no bands."""
    color = skies.paint(name, side) * 255
    noise = np.random.default_rng(list(f"{name} {side}".encode())).random((2, *color.shape), np.float32)
    return Image.fromarray(np.clip(np.round(color + noise[0] - noise[1]), 0, 255).astype(np.uint8))


def write_shade(name):
    """Soft contact shadows: black, only alpha changes."""
    if name == "shade":
        v = 1 - (np.arange(256) + 0.5) / 256
        # Clear again in the last rows at the wall: textures repeat, and the outer edge must not pick up a dark line.
        alpha = np.repeat((0.62 * (1 - v) ** 2.2 * smoothstep(0.0, 0.05, v - 0.01))[:, None], 64, axis=1)
    else:
        line = (np.arange(256) + 0.5) / 128 - 1
        alpha = 0.6 * smoothstep(1, 0, np.hypot(line[None], line[:, None])) ** 1.3
    pixels = np.zeros((*alpha.shape, 4), np.uint8)
    pixels[..., 3] = np.round(alpha * 255)
    path = ASSETS / "textures" / f"{name}_color.png"
    Image.fromarray(pixels, "RGBA").save(path, optimize=True)
    return path.stat().st_size


def pictures():
    """Name → function that paints it."""
    table = {"icons": lambda: paint_icons(0), "icons_color": lambda: paint_icons(1)}
    for name in sprites.SPRITES:
        table[name] = lambda name=name: to_image(*sprites.paint_sprite(name))
    for name in emblems.EMBLEMS:
        table[f"emblem_{name}"] = lambda name=name: to_image(*emblems.draw(name))
    table["logo"] = lambda: to_image(*logo.draw())
    for name in skies.SKIES:
        for side in skies.SIDES:
            table[f"sky_{name}_{side}"] = lambda name=name, side=side: paint_sky(name, side)
    return table


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--list", action="store_true")
    options = parser.parse_args()
    jobs = {name: lambda name=name: save(MATERIALS[name])[1] for name in MATERIALS}
    jobs |= {name: lambda name=name: write_shade(name) for name in SHADOWS}
    jobs |= {name: lambda name=name, paint=paint: write_picture(name, paint()) for name, paint in pictures().items()}
    if options.list:
        print(*jobs)
        return
    wanted = options.names or [""]
    chosen = [name for name in jobs if any(name == word or name.startswith(f"{word}_") or not word for word in wanted)]
    write_looks()
    for name in chosen:
        start = time.perf_counter()
        size = jobs[name]()
        print(f"{name:20} {size / 1024:7.0f} KB  {time.perf_counter() - start:.1f} s")


if __name__ == "__main__":
    main()
