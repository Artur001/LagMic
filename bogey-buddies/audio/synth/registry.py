"""
The list of everything that gets built.

Files in sfx/ and ambience/ describe one sound per function and add it here with a decorator. The function gets a
random generator and the number of the variation (0, 1, 2 ...) and returns samples at any level: the build sets the
loudness. All other keywords are measured limits that the finished sound has to keep (see measure.py):

    @shot("bounce_wood", loudness=-20, variations=4, attack=(0, 1), decay=(30, 120), centroid=(500, 2500))
    def bounce_wood(generator, take):
        ...
"""

from collections.abc import Callable
from dataclasses import dataclass, field


@dataclass
class Sound:
    name: str
    kind: str  # "shot", "loop" or "ambience"
    render: Callable
    loudness: float  # dB as measure.hit_loudness (shots) or measure.loudness (loops, ambiences) reports it
    variations: int = 1
    limits: dict = field(default_factory=dict)


SOUNDS: dict[str, Sound] = {}


def _adder(kind):
    def named(name, loudness, variations=1, **limits):
        def add(render):
            assert name not in SOUNDS, f"two sounds are called {name}"
            SOUNDS[name] = Sound(name, kind, render, loudness, variations, limits)
            return render

        return add

    return named


shot = _adder("shot")
loop = _adder("loop")
ambience = _adder("ambience")
