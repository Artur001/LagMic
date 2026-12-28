"""The worlds of the game as data: which felt, rails, wood and land each of them uses.

A hole takes its world from its course. Every value can be overridden for a single deck; see README.md.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class World:
    felt: tuple  # two colours: the lane and its lighter stripes
    thread: str  # the stitched seam
    rails: str  # a style from rails.py
    body: tuple  # what lanes rest on: look, tint, colour and Roblox material of the part version
    rough: str  # tint of longer grass
    land: str  # a style from land.py


WORLDS = {
    "clover": World(
        felt=("63B24B", "74C259"),
        thread="F4EBD9",
        rails="painted_wood",
        body=("timber", None, "B27C48", "Wood"),
        rough="4E9A3B",
        land="meadow",
    ),
    "frost": World(
        felt=("2E8296", "3A93A7"),
        thread="F4F8FF",
        rails="timber_snow",
        body=("planks", "8C5F41", "7A5238", "WoodPlanks"),
        rough="2F6B4F",
        land="snow",
    ),
    "cove": World(
        felt=("2E8F74", "3A9F83"),
        thread="F2D49B",
        rails="rope_planks",
        body=("timber", None, "8A5C35", "Wood"),
        rough="4E9A3B",
        land="beach",
    ),
    "manor": World(
        felt=("4E7F63", "5A8E70"),
        thread="9FFFD0",
        rails="stone_bone",
        body=("stone", "8E84B8", "5F5788", "Cobblestone"),
        rough="4F7D5C",
        land="graveyard",
    ),
    "nebula": World(
        felt=("343B7D", "3E4690"),
        thread="22E3FF",
        rails="neon_tin",
        body=("panels", "5A63A8", "2C3168", "Metal"),
        rough="5B3A8C",
        land="moon",
    ),
}


def world_named(name):
    if name not in WORLDS:
        raise ValueError(f"there is no world called {name!r}; choose one of {', '.join(WORLDS)}")
    return WORLDS[name]
