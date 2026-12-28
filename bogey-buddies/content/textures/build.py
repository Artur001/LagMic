"""Paints textures and pictures into assets/.

    python -m textures.build                 everything
    python -m textures.build turf icons      only these
    python -m textures.build --list          the names
"""

import argparse
import json
import time

from . import ground, made  # noqa: F401  (importing registers the materials)
from .material import ASSETS, MATERIALS, save

# Looks without a texture show the colours painted onto the mesh itself.
PLAIN_LOOKS = {
    "painted": {"material": "SmoothPlastic"},
    "gloss": {"material": "Plastic", "reflectance": 0.06},
    "metallic": {"material": "Metal", "reflectance": 0.12},
    "neon": {"material": "Neon"},
    "glass": {"material": "Glass", "transparency": 0.45, "reflectance": 0.08},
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
    return table


def write_looks():
    rows = [f'  "{name}": {json.dumps(look)}' for name, look in looks().items()]
    (ASSETS / "looks.json").write_text("{\n" + ",\n".join(rows) + "\n}\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--list", action="store_true")
    options = parser.parse_args()
    if options.list:
        print(*MATERIALS)
        return
    write_looks()
    for name in options.names or MATERIALS:
        start = time.perf_counter()
        maps, size = save(MATERIALS[name])
        average = maps["color"].mean() / 255
        print(f"{name:12} {size / 1024:7.0f} KB  brightness {average:.2f}  {time.perf_counter() - start:.1f} s")


if __name__ == "__main__":
    main()
