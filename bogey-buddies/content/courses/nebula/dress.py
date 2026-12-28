"""Dressing that several holes of Neon Nebula share: every hole is a moon of its own, with tracks in its dust."""

import numpy as np

from golfkit import footprints
from golfkit.shading import hex_of, rgb

# Colour of the dust and of its darker seas, how large its craters are drawn, and the terrain of the plain version.
MOONS = {
    "lilac": (("DAD6F6", "AFA6E4"), 1.0, ("Slate", "Basalt")),
    "mint": (("BFE6EE", "8FBBDD"), 1.35, ("Concrete", "Pavement")),
    "rose": (("F3C6E8", "CE97D6"), 0.8, ("Limestone", "Slate")),
    "peach": (("FAD6BC", "E3A8A2"), 1.25, ("Sandstone", "Limestone")),
    "steel": (("BAC8F2", "8C9BDC"), 0.7, ("Pavement", "Slate")),
    "cheese": (("EEF0B4", "C3D18E"), 1.5, ("Salt", "Concrete")),
    "ash": (("CFC6E2", "9A8FCB"), 0.85, ("Slate", "Pavement")),
    "coral": (("F6BFB8", "CC8CB0"), 1.1, ("Sandstone", "Slate")),
    "violet": (("BFA9F6", "8F78E0"), 1.3, ("Limestone", "Basalt")),
}


def moon(name, seas=1.0):
    """Options for hole.island(): the ground of one of the MOONS, with `seas` dark patches per 500 square studs."""
    tones, grain, ground = MOONS[name]
    return {"tones": tones, "grain": grain, "ground": ground, "patches": seas}


def dust(name):
    """The colour of the dust, as a tint for groups that stand in it."""
    return MOONS[name][0][0]


def tracks(h, name, *ways):
    """Tracks in the dust, each (kind, points): see footprints.walk(). The plain version has none, its ground is rough."""
    light, dark = (np.array(rgb(color)) for color in MOONS[name][0])
    # The picture of the ground makes it darker than its colour says; prints are plain paint.
    edge, hollow = hex_of(light * 0.78), hex_of(dark * 0.5)
    for kind, points in ways:
        footprints.walk(h, points, kind, color=hollow, edge=edge, plain=0, size=1.1)
