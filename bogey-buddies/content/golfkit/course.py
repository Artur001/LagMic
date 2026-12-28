"""Courses and the list of all holes.

A hole is a function that draws it, marked with @hole. It lives in content/courses/<course>.py, or in any file of the
package content/courses/<course>/ when a course is too big for one file:

    from golfkit.course import hole

    @hole("clover_1", "Warm Welcome", par=2, hint="Bank it off the left rail.")
    def warm_welcome(h):
        lane = h.deck().lane().straight(30)
        ...

build.py calls it with an empty Hole and finishes the hole afterwards. Light, colours and names of the five worlds are
below; a course changes them from its own file with tune("clover", tagline="...", Lighting={"ClockTime": 15}).
"""

import importlib
import json
import pkgutil
from copy import deepcopy
from dataclasses import dataclass

from .hole import ASSETS, Hole

HOLES_PER_COURSE = 9
WORKSHOP = ("lab", "sample")  # holes for testing the kit and the example of the README; they never get into the game

AIR = ("pollen", "snow", "spray", "fireflies", "stardust")

COURSES = {
    # A sunny afternoon on a play mat: high warm sun, fluffy clouds, clear air.
    "clover": {
        "name": "Clover Hills",
        "tagline": "The farm that winds itself up",
        "difficulty": 1,
        "ambience": "meadow",
        "air": "pollen",
        "flag": "E4572E",
        "accent": "FFCA3A",
        "titleFont": "FredokaOne",
        "lighting": {
            "Lighting": {
                "ClockTime": 14.5, "GeographicLatitude": 12, "Brightness": 3, "ExposureCompensation": 0.1,
                "Ambient": "4A505E", "OutdoorAmbient": "5C6878", "ColorShift_Top": "1E1400",
                "EnvironmentDiffuseScale": 1, "EnvironmentSpecularScale": 0.5, "ShadowSoftness": 0.25,
            },
            "Atmosphere": {"Density": 0.22, "Offset": 0.2, "Color": "BFE0F6", "Decay": "7FB0D8", "Glare": 0.15,
                           "Haze": 0.5},
            "Clouds": {"Cover": 0.52, "Density": 0.6, "Color": "FFFFFF"},
            "Bloom": {"Intensity": 0.5, "Size": 24, "Threshold": 1.7},
            "ColorCorrection": {"Brightness": 0.02, "Contrast": 0.08, "Saturation": 0.16, "TintColor": "FFFBF0"},
            "SunRays": {"Intensity": 0.05, "Spread": 0.35},
            "Sky": {"SunAngularSize": 14},
            "Terrain": {"WaterColor": "3AA0C8", "WaterTransparency": 0.45, "WaterReflectance": 0.5,
                        "WaterWaveSize": 0.08,
                        "WaterWaveSpeed": 7},
            "Workspace": {"GlobalWind": [6, 0, 3]},
        },
        "terrainColors": {"Grass": "4C9040", "LeafyGrass": "3E8236", "Ground": "B27C48", "Rock": "BE9160"},
    },
    # Early morning in a snow globe: a low cool sun from the side, long blue shadows, warm windows.
    "frost": {
        "name": "Frosty Hollow",
        "tagline": "Breakfast time in a snow globe",
        "difficulty": 2,
        "ambience": "snow",
        "air": "snow",
        "flag": "E8465A",
        "accent": "E8465A",
        "titleFont": "FredokaOne",
        "lighting": {
            "Lighting": {
                "ClockTime": 8.6, "GeographicLatitude": 24, "Brightness": 2.3, "ExposureCompensation": -0.12,
                "Ambient": "4F5F80", "OutdoorAmbient": "6A80A6", "ColorShift_Top": "1C0E00",
                "ColorShift_Bottom": "000A1C",
                "EnvironmentDiffuseScale": 1, "EnvironmentSpecularScale": 0.8, "ShadowSoftness": 0.35,
            },
            "Atmosphere": {"Density": 0.28, "Offset": 0.1, "Color": "CFE4FA", "Decay": "F6C6AC", "Glare": 0.4,
                           "Haze": 1.1},
            "Clouds": {"Cover": 0.66, "Density": 0.5, "Color": "F2F0FF"},
            "Bloom": {"Intensity": 0.55, "Size": 26, "Threshold": 1.8},
            "ColorCorrection": {"Brightness": 0, "Contrast": 0.1, "Saturation": 0.1, "TintColor": "F2F7FF"},
            "SunRays": {"Intensity": 0.05, "Spread": 0.4},
            "Sky": {"SunAngularSize": 16},
            "Terrain": {"WaterColor": "2A6E92", "WaterTransparency": 0.25, "WaterReflectance": 0.9,
                        "WaterWaveSize": 0.03,
                        "WaterWaveSpeed": 4},
            "Workspace": {"GlobalWind": [12, 0, 4]},
        },
        "terrainColors": {"Snow": "EAF2FF", "Glacier": "A9DDF5", "Rock": "7C86A6", "Ground": "8C5F41"},
    },
    # A golden late afternoon at sea: low sun, orange haze over turquoise water.
    "cove": {
        "name": "Cannonball Cove",
        "tagline": "Somebody left the tap running",
        "difficulty": 3,
        "ambience": "bay",
        "air": "spray",
        "flag": "FF6B5A",
        "accent": "FFC83D",
        "titleFont": "LuckiestGuy",
        "lighting": {
            "Lighting": {
                "ClockTime": 16.3, "GeographicLatitude": 14, "Brightness": 2.7, "ExposureCompensation": 0.12,
                "Ambient": "5E5266", "OutdoorAmbient": "82707C", "ColorShift_Top": "381A00",
                "EnvironmentDiffuseScale": 1, "EnvironmentSpecularScale": 1, "ShadowSoftness": 0.3,
            },
            "Atmosphere": {"Density": 0.26, "Offset": 0.05, "Color": "FFDDBB", "Decay": "EE9C78", "Glare": 0.6,
                           "Haze": 1.4},
            "Clouds": {"Cover": 0.46, "Density": 0.42, "Color": "FFD9C2"},
            "Bloom": {"Intensity": 0.7, "Size": 28, "Threshold": 1.5},
            "ColorCorrection": {"Brightness": 0.02, "Contrast": 0.1, "Saturation": 0.14, "TintColor": "FFF3E4"},
            "SunRays": {"Intensity": 0.09, "Spread": 0.55},
            "Sky": {"SunAngularSize": 22},
            "Terrain": {"WaterColor": "0FA8A2", "WaterTransparency": 0.25, "WaterReflectance": 0.18,
                        "WaterWaveSize": 0.2,
                        "WaterWaveSpeed": 11},
            "Workspace": {"GlobalWind": [10, 0, 6]},
        },
        "terrainColors": {"Sand": "F0D197", "Ground": "B9875A", "Rock": "C79A6B", "Grass": "6DA94A"},
    },
    # Midnight, but bright enough to play: violet moonlight, mint and candle orange do the rest.
    "manor": {
        "name": "Midnight Manor",
        "tagline": "The ghosts are more afraid than you",
        "difficulty": 4,
        "ambience": "manor",
        "air": "fireflies",
        "flag": "FF8B3D",
        "accent": "9FFFD0",
        "titleFont": "Creepster",
        "lighting": {
            "Lighting": {
                "ClockTime": 0.6, "GeographicLatitude": 28, "Brightness": 2.8, "ExposureCompensation": 0.75,
                "Ambient": "7A72A6", "OutdoorAmbient": "948CC4", "ColorShift_Top": "101C38",
                "EnvironmentDiffuseScale": 0.6, "EnvironmentSpecularScale": 0.5, "ShadowSoftness": 0.35,
            },
            "Atmosphere": {"Density": 0.36, "Offset": 0, "Color": "8A7FC8", "Decay": "4A3F86", "Glare": 0, "Haze": 1.9},
            "Clouds": {"Cover": 0.5, "Density": 0.4, "Color": "5A5488"},
            "Bloom": {"Intensity": 0.95, "Size": 30, "Threshold": 1.15},
            "ColorCorrection": {"Brightness": 0.01, "Contrast": 0.12, "Saturation": 0.06, "TintColor": "E2DEFF"},
            "SunRays": {"Intensity": 0, "Spread": 0},
            "Sky": {"StarCount": 1500, "SunAngularSize": 0, "MoonAngularSize": 22},
            "Terrain": {"WaterColor": "2F6B5A", "WaterTransparency": 0.15, "WaterReflectance": 0.6,
                        "WaterWaveSize": 0.02,
                        "WaterWaveSpeed": 3},
            "Workspace": {"GlobalWind": [3, 0, 2]},
        },
        "terrainColors": {"LeafyGrass": "4F8268", "Grass": "4F7D5C", "Ground": "7F78AC", "Rock": "4A4078"},
    },
    # A dark shelf full of glowing toys: no sun, no air, violet fill light, thousands of stars.
    "nebula": {
        "name": "Neon Nebula",
        "tagline": "Tin toys after lights out",
        "difficulty": 5,
        "ambience": "nebula",
        "air": "stardust",
        "flag": "FF4FD8",
        "accent": "22E3FF",
        "titleFont": "Michroma",
        "lighting": {
            "Lighting": {
                "ClockTime": 0, "GeographicLatitude": -18, "Brightness": 2.2, "ExposureCompensation": 0.7,
                "Ambient": "8480AC", "OutdoorAmbient": "908CB8", "ColorShift_Top": "1A0A30",
                "ColorShift_Bottom": "001A24",
                "EnvironmentDiffuseScale": 0.3, "EnvironmentSpecularScale": 1, "ShadowSoftness": 0.15,
            },
            "Atmosphere": {"Density": 0, "Offset": 0, "Color": "3C286E", "Decay": "140E32", "Glare": 0, "Haze": 0},
            "Clouds": {"Enabled": False, "Cover": 0, "Density": 0},
            "Bloom": {"Intensity": 1.1, "Size": 34, "Threshold": 1.05},
            "ColorCorrection": {"Brightness": 0, "Contrast": 0.1, "Saturation": 0.06, "TintColor": "F4F0FF"},
            "SunRays": {"Intensity": 0, "Spread": 0},
            "Sky": {"StarCount": 5000, "SunAngularSize": 0, "MoonAngularSize": 0},
            "Terrain": {"WaterColor": "7828A0", "WaterTransparency": 0.2, "WaterReflectance": 0.9,
                        "WaterWaveSize": 0.05,
                        "WaterWaveSpeed": 6},
            "Workspace": {"GlobalWind": [0, 0, 0]},
        },
        "terrainColors": {"Slate": "9C92D6", "Rock": "453C80", "Sand": "7A6CBC", "Basalt": "2C3168"},
    },
}  # fmt: skip


@dataclass(frozen=True)
class Entry:
    """A hole that somebody designed: what it is called and the function that draws it."""

    id: str
    name: str
    par: int
    hint: str | None
    world: str | None
    draw: object
    maker: type = Hole

    @property
    def course(self):
        return course_of(self.id)


_entries, _tuned, _loaded = {}, {}, set()


def hole(id, name, par, hint=None, world=None):
    """Marks a function that draws a hole. `id` is <course>_<number>; `world` borrows the looks of another course."""
    course, _, number = id.rpartition("_")
    if not course or not number.isdigit() or int(number) < 1:
        raise ValueError(f"a hole id looks like clover_3, not {id!r}")
    if not 1 <= par <= 7:
        raise ValueError(f"{id}: par is between 1 and 7, not {par}")

    def register(draw):
        known = _entries.get(id)
        if known and known.draw.__qualname__ != draw.__qualname__:
            raise ValueError(f"two holes are called {id}: {known.draw.__qualname__} and {draw.__qualname__}")
        _entries[id] = Entry(id, name, par, hint, world, draw)
        return draw

    return register


def course_of(id):
    """The course of a hole. A place that is no hole, such as the clubhouse, is alone in a course of its own name."""
    return id.rpartition("_")[0] or id


def place(id, name, maker):
    """Marks a function that draws a place where nobody plays. `maker` is its kind of Hole; it checks itself with a method
    check(doc, size)."""

    def register(draw):
        _entries[id] = Entry(id, name, 0, None, None, draw, maker)
        return draw

    return register


def tune(id, terrainColors=None, painted=None, **changes):
    """Changes the data of a course: tune("clover", name="...", flag="FF0000", Lighting={"ClockTime": 15}). Names with a
    capital letter are groups of light values; only the given values change. `painted` names the course's own sky and what
    else is different under it: painted={"sky": "clover", "Atmosphere": {"Haze": 0}}. Players who have no pictures yet see
    the usual sky and only the other values."""
    if id not in COURSES:
        raise ValueError(f"there is no course {id!r}; choose one of {', '.join(COURSES)}")
    data = _tuned.setdefault(id, deepcopy(COURSES[id]))
    data["terrainColors"].update(terrainColors or {})
    if painted:
        data["painted"] = painted
    for key, value in changes.items():
        if key in data["lighting"]:
            data["lighting"][key].update(value)
        elif key in data:
            data[key] = value
        else:
            raise ValueError(f"a course has no value {key!r}; it has {', '.join([*data, *data['lighting']])}")


def course_file(id, holes=None):
    """The contents of assets/courses/<id>.json. `holes` are the ones that exist so far, all nine by default."""
    data = deepcopy(_tuned.get(id, COURSES[id]))
    if data["air"] not in AIR:
        raise ValueError(f"course {id}: air is one of {', '.join(AIR)}, not {data['air']!r}")
    return {
        "format": 1,
        "id": id,
        "holes": holes or [f"{id}_{n}" for n in range(1, HOLES_PER_COURSE + 1)],
        "music": f"music_{id}",
        "cover": f"cover_{id}",
        **data,
    }


def write_course(id, holes=None, folder=ASSETS / "courses"):
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{id}.json"
    path.write_text(json.dumps(course_file(id, holes), indent="\t") + "\n")
    return path


# Finding holes --------------------------------------------------------------------------------------------------------


def available():
    """Names of the courses that have a file or a package in content/courses."""
    import courses

    return sorted(module.name for module in pkgutil.iter_modules(courses.__path__))


def entries(course):
    """The holes of a course, in order."""
    if course not in _loaded:
        module = importlib.import_module(f"courses.{course}")
        for part in pkgutil.iter_modules(getattr(module, "__path__", [])):
            importlib.import_module(f"courses.{course}.{part.name}")
        _loaded.add(course)
    found = [entry for entry in _entries.values() if entry.course == course]
    return sorted(found, key=lambda entry: (len(entry.id), entry.id))


def make(id):
    """Draws and finishes one hole."""
    found = [entry for entry in entries(course_of(id)) if entry.id == id]
    if not found:
        raise KeyError(f"there is no hole {id!r}")
    entry = found[0]
    new = entry.maker(entry.id, entry.name, entry.par, entry.hint, entry.world)
    entry.draw(new)
    new.finish()
    return new
