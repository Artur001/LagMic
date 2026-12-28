"""A hole being built: collects collision, scenery and settings, and writes the hole file.

The first half of this class knows the file format (docs/CONTENT_FORMAT.md), the second half is what course authors
start from: hole.deck(), hole.island(), hole.stand(), hole.scatter(). README.md in this folder explains those.
"""

import math
from dataclasses import replace
from pathlib import Path

import numpy as np

from . import frames
from .mesh import merge
from .parts import PaintTable, part_row
from .props import get_prop
from .worlds import WORLDS, world_named

ASSETS = Path(__file__).resolve().parents[2] / "assets"

MOVER_KINDS = ("Spin", "Swing", "Slide", "Flow")
SOLID_SHAPES = ("Box", "Wedge", "Cylinder", "Ball")
MESH_LIMIT = 9500  # triangles in one mesh
ZONE_KINDS = ("Water", "Wind", "Portal", "PortalExit", "Cannon", "Magnet", "Gravity", "Out")


def mover_record(kind, pivot, axis, period, amount=0.0, phase=0.0, dwell=0.0):
    if kind not in MOVER_KINDS:
        raise ValueError(f"unknown mover {kind!r}")
    axis = np.asarray(axis, float)
    if kind in ("Spin", "Swing"):
        axis = axis / np.linalg.norm(axis)
    record = {"kind": kind, "pivot": frames.rounded(pivot), "axis": frames.rounded(axis), "period": round(period, 3)}
    for key, value in (("amount", amount), ("phase", phase), ("dwell", dwell)):
        if value:
            record[key] = round(float(value), 4)
    return record


class Hole:
    def __init__(self, id, name, par, hint=None, world=None):
        course, _, index = id.rpartition("_")
        self.id, self.course, self.index = id, course, int(index)
        self.name, self.par, self.hint = name, par, hint
        self.world = world or (course if course in WORLDS else "clover")
        self.gravity = 1.0
        self.tee, self.look = (0.0, 0.0, 0.0), (0.0, 0.0, -1.0)
        self.cup, self.cup_up = None, (0.0, 1.0, 0.0)
        self.path = []
        self.gallery = None
        self.flyover = []
        self.terrain = None
        self.kill_depth = 25.0  # how far below everything solid a ball is given up
        self.meshes = []  # all meshes of this hole, for the art files

        self._vertices, self._triangles, self._surfaces = [], [], []
        self._solids, self._movers, self._zones = [], [], []
        self._paints = PaintTable()
        self._decor, self._pieces, self._props = [], [], []
        self._lights, self._effects, self._sounds = [], [], []

        self.decks = []
        # Things that lead through the air (track.py). Each has `line`, the (n, 3) middle of its floor from tee to cup,
        # `shape`, what it covers on the ground, and build(), which adds its collision and looks to the hole.
        self.tracks = []
        self.links = []  # jumps the path cannot see by itself: (from, to)
        self.land = None
        self.tee_spot = self.cup_spot = None  # (deck, x, z, ...)
        self._groups = {}
        self._laid = False

    # What the ball can touch ------------------------------------------------------------------------------------------

    def triangles(self, vertices, faces, surface):
        """Adds floor or wall triangles; corners counter-clockwise seen from the side the ball is on."""
        if surface not in self._surfaces:
            self._surfaces.append(surface)
        offset = len(self._vertices)
        self._vertices.extend(np.asarray(vertices, float).reshape(-1, 3))
        number = self._surfaces.index(surface) + 1
        self._triangles.extend((*(np.asarray(face) + offset), number) for face in faces)

    def solid(self, shape, surface, frame, size, power=1.0, mover=0):
        """Adds a primitive. Needed for everything that moves or pushes; its front (-Z) is the direction of the push."""
        if shape not in SOLID_SHAPES:
            raise ValueError(f"unknown solid {shape!r}")
        m = frames.to_matrix(frame)
        self._solids.append(
            {
                "shape": shape,
                "surface": surface,
                "pos": frames.rounded(m[:3, 3]),
                "right": [round(float(v), 5) for v in m[:3, 0]],
                "up": [round(float(v), 5) for v in m[:3, 1]],
                "half": frames.rounded(np.asarray(size, float) / 2),
                **({"power": round(power, 3)} if power != 1 else {}),
                **({"mover": mover} if mover else {}),
            }
        )

    def mover(self, kind, pivot, axis, period, amount=0.0, phase=0.0, dwell=0.0):
        """Adds a motion obstacles can ride on and returns its number."""
        self._movers.append(mover_record(kind, pivot, axis, period, amount, phase, dwell))
        return len(self._movers)

    def zone(self, kind, frame, size, power=1.0, link=0):
        """Adds an invisible zone and returns its number. Portals and cannons are joined with link()."""
        if kind not in ZONE_KINDS:
            raise ValueError(f"unknown zone {kind!r}")
        m = frames.to_matrix(frame)
        self._zones.append(
            {
                "kind": kind,
                "pos": frames.rounded(m[:3, 3]),
                "right": [round(float(v), 5) for v in m[:3, 0]],
                "up": [round(float(v), 5) for v in m[:3, 1]],
                "half": frames.rounded(np.asarray(size, float) / 2),
                "power": round(power, 3),
                **({"link": link} if link else {}),
            }
        )
        return len(self._zones)

    def link(self, zone, target):
        self._zones[zone - 1]["link"] = target

    # What it looks like -----------------------------------------------------------------------------------------------

    def decor(self, kind, pivot, axis, period, amount=0.0, phase=0.0, dwell=0.0):
        """A motion for scenery only; returns its number."""
        self._decor.append(mover_record(kind, pivot, axis, period, amount, phase, dwell))
        return len(self._decor)

    def piece(self, name, mesh=None, parts=(), look=None, color=None, at=None, mover=0, decor=0):
        """One thing in its mesh version, its part version, or both."""
        record = {"name": name, "look": look or mesh.look}
        if mesh is not None:
            mesh.name, mesh.file = f"{self.id}_{name}", self.course
            self.meshes.append(mesh)
            record["mesh"] = mesh.name
        if color:
            record["color"] = color.lstrip("#").upper()
        if at is not None:
            record["at"] = frames.rounded(at)
        self._ride(record, mover, decor)
        record["parts"] = [part_row(part, self._paints) for part in parts]
        self._pieces.append(record)

    def scenery(self, name, mesh=None, color=None, parts=(), mover=0, decor=0):
        """Adds to the scenery called `name`. Meshes of the same look and colour become one piece in the end; the parts
        stand in for all meshes of that name together."""
        meshes, plain = self._groups.setdefault((name, mover, decor), ({}, []))
        if mesh is not None:
            meshes.setdefault((mesh.look, color), []).append(mesh)
        plain.extend(parts)

    def _settle(self):
        """Turns the collected scenery into pieces."""
        for (name, mover, decor), (meshes, parts) in self._groups.items():
            pieces = [(color, chunk) for (_, color), found in meshes.items() for chunk in _chunks(found)]
            if not pieces:
                self.piece(name, parts=parts, look="painted", mover=mover, decor=decor)
            for i, (color, mesh) in enumerate(pieces):
                title = f"{name}_{i + 1}" if i else name
                self.piece(title, mesh, parts if i == 0 else (), color=color, mover=mover, decor=decor)
        self._groups = {}

    def place(self, prop, at, scale=1.0, mover=0, decor=0, tint=None, solid=True, detail=False):
        """Puts a prop into the scene. With solid=True the ball collides with whatever the prop declares solid."""
        frame = tuple(at) + (0.0,) * (6 - len(at))
        record = {"prop": prop, "at": frames.rounded(frame)}
        if scale != 1:
            record["scale"] = round(scale, 3)
        self._ride(record, mover, decor)
        if tint:
            record["tint"] = tint.lstrip("#").upper()
        if detail:
            record["detail"] = True
        self._props.append(record)
        if solid:
            base = frames.to_matrix(frame)
            for s in get_prop(prop).solids:
                m = frames.to_matrix(s["frame"])
                m[:3, 3] *= scale
                size = np.asarray(s["size"], float) * scale
                self.solid(s["shape"], s["surface"], frames.to_frame(base @ m), size, s.get("power", 1.0), mover)

    def light(self, at, color="FFD9A0", range=16, brightness=1.0, mover=0, decor=0):
        record = {
            "at": frames.rounded(at),
            "color": color.lstrip("#").upper(),
            "range": range,
            "brightness": brightness,
        }
        self._lights.append(self._ride(record, mover, decor))

    def effect(self, name, at, scale=1.0, color=None, mover=0, decor=0):
        record = {"at": frames.rounded(tuple(at) + (0.0,) * (6 - len(at))), "effect": name}
        if scale != 1:
            record["scale"] = round(scale, 3)
        if color:
            record["color"] = color.lstrip("#").upper()
        self._effects.append(self._ride(record, mover, decor))

    def sound(self, name, at, range=40, mover=0, decor=0):
        self._sounds.append(self._ride({"at": frames.rounded(at), "sound": name, "range": range}, mover, decor))

    @staticmethod
    def _ride(record, mover, decor):
        if mover:
            record["mover"] = mover
        if decor:
            record["decor"] = decor
        return record

    # Building blocks --------------------------------------------------------------------------------------------------

    def deck(
        self,
        y=0.0,
        rails=True,
        rail_height=None,
        surface="Turf",
        stripes=True,
        corner=2.0,
        blend=5.0,
        thickness=1.6,
        world=None,
        **colors,
    ):
        """Starts a deck: a floor with rails for lanes and greens, `y` studs high unless its lanes say otherwise.

        rails      True for the rails of this world, the name of a style, or None for no rails at all
        surface    what the ball rolls on: "Turf", "Wood", "Ice" ...
        corner     radius of the corners; `blend` is the length over which slopes begin and end
        world      looks of another world; felt=("RRGGBB", "RRGGBB"), thread=, rough= and body= change single colours
        """
        from .deck import Deck  # deck.py needs this module

        look = replace(world_named(world or self.world), **colors)
        name = f"deck{len(self.decks) + 1}"
        style = look.rails if rails is True else rails
        deck = Deck(self, name, y, look, style, rail_height, surface, stripes, corner, blend, thickness)
        self.decks.append(deck)
        return deck

    def connect(self, from_, to):
        """Tells the path that the ball gets from one point (x, y, z) to another through the air. Portals, cannons and
        drops from an open edge are found without this."""
        self.links.append((tuple(from_[:3]), tuple(to[:3])))

    # Land and scenery -------------------------------------------------------------------------------------------------

    def island(self, style=None, margin=12.0, **options):
        """Puts land under everything drawn so far; from here on lanes are fixed and scenery can be placed. See land.py
        for the options (shape, ponds, hills, sea ...)."""
        from .land import Land

        self.lay_out()
        self.land = Land(self, style or world_named(self.world).land, margin, **options)
        return self.land

    def ground(self, x, z):
        """Height of the land at (x, z)."""
        if self.land is None:
            raise RuntimeError("call hole.island() before you ask for the height of the ground")
        return self.land.height_at(x, z)

    def stand(self, prop, x, z, turn=0.0, scale=1.0, up=0.0, **more):
        """Puts a prop on the land. `turn` is its heading in degrees: 0 looks towards -Z, 90 towards -X. The rest is as
        for place()."""
        self.place(prop, (x, self.ground(x, z) + up, z, 0.0, turn, 0.0), scale, **more)

    def scatter(self, props, count, **where):
        """Strews props over the land, clear of lanes and of the player's view. See Land.scatter for all options."""
        if self.land is None:
            raise RuntimeError("call hole.island() before hole.scatter()")
        return self.land.scatter(props, count, **where)

    def corner(self, prop, x, z, turn=180.0, scale=1.0, lie=False, up=0.0, **more):
        """Puts a small group beside the tee, by itself turned towards the players. What scatter() has strewn there
        before makes room, so the rest of the land stays as it was. With lie=True it leans with the slope: for cloths,
        tracks and other flat things."""
        size = get_prop(prop).size
        self.land.clear(x, z, max(size[0], size[2]) / 2 * scale)
        frame = self.land.lying(x, z, turn) if lie else (x, self.ground(x, z), z, 0.0, turn, 0.0)
        self.place(prop, (frame[0], frame[1] + up, *frame[2:]), scale, **{"solid": False, **more})

    def prop_sizes(self):
        """Every placed prop together with its size at scale 1."""
        return [(record, get_prop(record["prop"]).size) for record in self._props]

    # Finishing --------------------------------------------------------------------------------------------------------

    def lay_out(self):
        """Builds all decks and tracks, then finds the way to the cup and a place for the spectators."""
        if self._laid:
            return
        from . import deckmesh, finish
        from .deckplan import Plan

        if self.tee_spot is None or self.cup_spot is None:
            raise ValueError("a hole needs a tee and a cup: lane.tee() and lane.cup()")
        for deck in self.decks:
            if not deck.areas:
                raise ValueError(f"{deck.name} is empty: draw a lane or a green on it, or remove it")
            deck.finished = Plan(deck)
        for deck in self.decks:
            deck.finished.roof = any(_passes_below(other, deck) for other in self.decks if other is not deck)
            deckmesh.build(deck.finished)
        for track in self.tracks:
            track.build()
        deck, x, z, heading = self.tee_spot
        self.tee = (x, float(deck.height([(x, z)])[0]), z)
        self.look = (-math.sin(math.radians(heading)), 0.0, -math.cos(math.radians(heading)))
        deck, x, z = self.cup_spot
        self.cup = (x, float(deck.height([(x, z)])[0]), z)
        self._laid = True
        if not self.path:
            self.path = finish.find_path(self)
        self.gallery = tuple(self.gallery or finish.place_gallery(self))

    def finish(self):
        """Works out what the author did not say. build.py calls this after the hole's function."""
        from . import finish

        self.lay_out()
        if self.land is not None:
            self.land.build()
        self.place(finish.stand_name(self.course), self.gallery[:6], solid=False)
        self.gallery = (*self.gallery[:6], *finish.GALLERY)
        if not self.flyover:
            self.flyover = finish.plan_flyover(self)

    # Output -----------------------------------------------------------------------------------------------------------

    def _physics(self):
        numbers, verts = {}, []
        lookup = []
        for vertex in self._vertices:
            key = tuple(frames.rounded(vertex))
            if key not in numbers:
                numbers[key] = len(numbers) + 1
                verts.extend(key)
            lookup.append(numbers[key])
        tris = []
        for a, b, c, surface in self._triangles:
            corners = (lookup[a], lookup[b], lookup[c])
            if len(set(corners)) == 3:
                tris.extend((*corners, surface))

        points = [np.array(verts, float).reshape(-1, 3)]
        for s in self._solids:
            reach = float(np.linalg.norm(s["half"]))
            points.append(np.array([np.subtract(s["pos"], reach), np.add(s["pos"], reach)]))
        points = np.concatenate(points)
        low, high = points.min(axis=0), points.max(axis=0)
        return {
            **({"gravity": self.gravity} if self.gravity != 1 else {}),
            "tee": frames.rounded(self.tee),
            "look": frames.rounded(self.look),
            "cup": frames.rounded(self.cup),
            "cupUp": frames.rounded(self.cup_up),
            "killY": round(float(low[1]) - self.kill_depth, 1),
            "boundsMin": frames.rounded(low - [80, self.kill_depth + 30, 80]),
            "boundsMax": frames.rounded(high + [80, 160, 80]),
            "verts": verts,
            "tris": tris,
            "surfaces": self._surfaces,
            "solids": self._solids,
            "movers": self._movers,
            "zones": self._zones,
        }

    def to_dict(self):
        self._settle()
        doc = {
            "format": 1,
            "id": self.id,
            "course": self.course,
            "index": self.index,
            "name": self.name,
            "par": self.par,
        }
        if self.hint:
            doc["hint"] = self.hint
        doc["physics"] = self._physics()
        if self.terrain:
            doc["terrain"] = self.terrain
        doc["path"] = [frames.rounded(p) for p in self.path]
        doc["gallery"] = frames.rounded(self.gallery)
        doc["flyover"] = [frames.rounded(view) for view in self.flyover]
        doc["art"] = {
            "paints": self._paints.rows,
            "movers": self._decor,
            "pieces": self._pieces,
            "props": self._props,
            "lights": self._lights,
            "effects": self._effects,
            "sounds": self._sounds,
        }
        return doc


def _passes_below(low, high):
    """Whether part of one deck lies under another one."""
    shared = low.finished.shape.intersection(high.finished.shape)
    if shared.area < 1:
        return False
    spot = [shared.representative_point().coords[0]]
    return low.height(spot)[0] < high.height(spot)[0] - 1


def _chunks(meshes):
    """Joins meshes of one look, in several pieces if there are too many triangles for one."""
    pile, size = [], 0
    for mesh in meshes:
        if pile and size + len(mesh.faces) > MESH_LIMIT:
            yield merge(pile)
            pile, size = [], 0
        pile.append(mesh)
        size += len(mesh.faces)
    if pile:
        yield merge(pile)
