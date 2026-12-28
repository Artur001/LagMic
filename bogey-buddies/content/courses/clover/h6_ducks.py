"""Hole 6: a breather. The lane runs into the edge of a big plate, and the ball spirals down between three ducks that swim
rounds. The bottom of the plate is level, so that the last little putt is up to the player."""

import itertools
import math

import numpy as np
from shapely.geometry import LineString

from golfkit import outline
from golfkit.course import hole
from golfkit.deck import Feature

from . import farm


def _plate(deck, x, z, rings, corners=10):
    """A deep plate with flat facets, folded like paper: the plain version gets by with few parts. `rings` are
    (radius, height above the bottom) from the inside out; the first ring is the level bottom."""
    angles = 2 * math.pi * np.arange(corners) / corners
    sides = np.column_stack([np.cos(angles), np.sin(angles)])
    folds = [
        [(x + r * math.cos(a), z + r * math.sin(a)) for a in angles + math.pi / corners]
        for r in (radius / math.cos(math.pi / corners) for radius, _ in rings)
    ]
    radii, heights = zip(*rings, strict=True)

    def height(points):
        out = ((np.asarray(points) - (x, z)) @ sides.T).max(axis=1)
        return np.interp(out, radii, heights) - heights[-1]

    lines = [LineString([ring[i - 1], ring[i]]) for ring in folds for i in range(corners)]
    lines += [LineString([a[i], b[i]]) for a, b in itertools.pairwise(folds) for i in range(corners)]
    places = np.array([point for ring in folds for point in ring])
    deck._feature(Feature(height, outline.polygon(folds[-1]), lines=lines, seeds=places, coarse=places))


@hole("clover_6", "Duck Pond", par=2, hint="Round and round, past the ducks, into the middle!")
def duck_pond(h):
    deck = h.deck()
    lane = deck.lane(width=7).straight(33)
    x, z, radius = -9, -33, 12.5
    deck.circle(x, z, radius)
    _plate(deck, x, z, ((3.8, 0.0), (8.0, 0.65), (11.6, 2.1)))
    deck.rail(outline.circle(x, z, radius + 1.5), 3)
    lane.tee(3)
    deck.cup(x, z)
    swim = h.mover("Spin", (x, 0, z), (0, 1, 0), 15)
    for turn in (0, 120, 240):
        a = math.radians(turn)
        spot = deck.at(x + 7.4 * math.cos(a), z - 7.4 * math.sin(a), turn)
        h.place("duck_swimmer", spot, mover=swim)
    pond = outline.circle(x, z, 25.5) - outline.circle(x, z, 15.2) - outline.rect(4, -5, 46, 24)
    a = math.radians(160)
    h.gallery = (x + 26.4 * math.cos(a), 3.6, z + 26.4 * math.sin(a), 0, math.degrees(math.atan2(math.cos(a), math.sin(a))), 0)
    farm.island(h, ponds=[pond], shape=outline.circle(x, z, 33))
    # Ducks go round on the pond as the ball does on the plate; the captain leads, the sheep takes it easy.
    water = h.land.water
    ride = h.decor("Spin", (x, water, z), (0, 1, 0), 60)
    for turn, name, size in (
        (-10, "duck_captain", 1.1),
        (12, "duck", 0.95),
        (24, "duck", 0.8),
        (34, "duck", 0.65),
        (150, "duck", 1.1),
        (235, "sheep_ring", 0.9),
    ):
        a = math.radians(turn)
        r = 17.9
        h.place(name, (x + r * math.cos(a), water - 0.25, z + r * math.sin(a), 0, -turn + 180, 0), size, decor=ride)
    # Their mother has come to watch: she is as big as a house.
    h.place("duck_captain", (x + 6, water - 0.9, z - 25.5, 0, 200, 0), 3.4)
    for a, s in ((52, 1.0), (112, 1.2), (135, 0.9)):
        h.stand("reeds", x + 26.5 * math.cos(math.radians(a)), z - 26.5 * math.sin(math.radians(a)), a * 3, s)
    h.stand("number_sign_6", 7, -8, 200)
    h.stand("sunflowers", 13, -12, 160)
    farm.grow(h, 21, trees=5, bushes=4, flowers=5)
    h.corner("corner_letter", -11.2, -2.2, 200)
    h.corner("corner_garden", 11.7, -1.2, 150, lie=True)
    farm.sky(h, ("a", -40, 9, -84, 15, 1.1), ("b", 34, 6, -56, 0, 1.2), ("c", 4, 12, -96, 5, 1.0))
    h.sound("water_flow", (x, 0, z), range=45)
