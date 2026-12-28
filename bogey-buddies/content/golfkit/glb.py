"""Art files: every mesh, material and picture as .glb files for Studio's Import 3D, and the index that says what is where.

    write_art(meshes)       meshes of all props and holes; writes assets/art/bogey_<file>.glb and index/<file>.json

Studio may turn, move and scale what it imports. Four little cubes at known places in each file let the game work out
what happened, so nothing here has to know how Studio does it. The format is described in docs/CONTENT_FORMAT.md.
"""

import fcntl
import io
import json
import os
import struct
from dataclasses import replace

import numpy as np
from PIL import Image

from . import forms, frames
from .hole import ASSETS
from .mesh import Mesh
from .shading import rgb

PROBES = {"o": (0, 0, 0), "x": (10, 0, 0), "y": (0, 5, 0), "z": (0, 0, 20)}
PROBE_PAINT = "804020"  # colour of the cubes: the game looks at what Studio made of it
LARGEST_FILE = 20 * 1024 * 1024  # Studio's limit for one import
FULL_FILE = 15_000_000  # bytes; a world with more meshes than that is spread over several files
LARGEST_MESH = 10_000  # triangles; Roblox takes 20,000, but nothing in a toy box needs that many

# Roblox wants every mesh to have some volume. A flat sheet gets a foot of this width and depth, hidden in what it lies on.
_FLAT, _FOOT_WIDE, _FOOT_DEEP = 0.01, 0.1, 0.06
# Where the shelf of meshes begins and how it is laid out, in studs.
_SHELF_START, _SHELF_WIDTH, _SHELF_GAP = 30.0, 320.0, 3.0


def write_art(meshes, folder=ASSETS / "art"):
    """Writes the art file and the index of every world that has a mesh in the list; the others stay as they are.

    An art file is written whole, so the list has to hold all meshes of its world. `core` always gets the materials and
    pictures as well. A big world is spread over "cove", "cove_2" and so on. Several builds may run at once: they take turns.
    """
    (folder / "index").mkdir(parents=True, exist_ok=True)
    files = {}
    for mesh in meshes:
        files.setdefault(mesh.file, []).append(mesh)
    # The folder itself is the lock, so nothing is left behind.
    with _Turn(folder):
        for world, own in sorted(files.items()):
            groups = _groups(world, own)
            for number, group in enumerate(groups, 1):
                file = world if number == 1 else f"{world}_{number}"
                index = {"format": 1, "files": {}, "meshes": {}, "looks": {}, "images": {}}
                size = _write_file(folder, file, group, index)
                index["meshes"] = dict(sorted(index["meshes"].items()))
                _replace(folder / "index" / f"{file}.json", (json.dumps(index, separators=(",", ":")) + "\n").encode())
                triangles = sum(len(m.faces) for m in group)
                print(f"bogey_{file}.glb: {len(group)} meshes, {triangles} triangles, {size / 1e6:.1f} MB")
            _forget_after(folder, world, len(groups))


def _groups(world, meshes):
    """The meshes of a world, spread over as many files as they need."""
    names = [mesh.name for mesh in meshes]
    twice = {name for name in names if names.count(name) > 1}
    if twice:
        raise ValueError(f"these meshes have the same name: {', '.join(sorted(twice))}")
    pictures = sum(path.stat().st_size for kind in ("textures", "images") for path in (ASSETS / kind).glob("*.*"))
    size = pictures if world == "core" else 0
    groups = [[]]
    for mesh in meshes:
        more = [part for part in (mesh.vertices, mesh.normals, mesh.uvs) if part is not None]
        weight = len(mesh.vertices) * (sum(4 * part.shape[1] for part in more) + 8) + len(mesh.faces) * 6
        if size + weight > FULL_FILE and groups[-1]:
            groups.append([])
            size = 0
        groups[-1].append(mesh)
        size += weight
    return groups


def _forget_after(folder, world, count):
    """Removes files with higher numbers from a time when the world had more meshes."""
    while (folder / "index" / f"{world}_{count + 1}.json").exists():
        count += 1
        (folder / "index" / f"{world}_{count}.json").unlink()
        (folder / f"bogey_{world}_{count}.glb").unlink(missing_ok=True)


class _Turn:
    """Waits until no other build is writing art files."""

    def __init__(self, folder):
        self.folder = folder

    def __enter__(self):
        self.handle = os.open(self.folder, os.O_RDONLY)
        fcntl.flock(self.handle, fcntl.LOCK_EX)

    def __exit__(self, *_):
        os.close(self.handle)


def _replace(path, data):
    """Writes a file in one go, so nobody ever reads half of it."""
    fresh = path.with_name(path.name + ".new")
    fresh.write_bytes(data)
    fresh.replace(path)


def _write_file(folder, file, meshes, index):
    """Writes one .glb, notes in the index what it contains and returns its size in bytes."""
    glb = Glb()
    paint = glb.material("paint", roughness=0.6)
    cube = forms.box((1, 1, 1), 0.06)
    cube.colors = np.tile([*rgb(PROBE_PAINT), 1.0], (len(cube.vertices), 1))
    for letter, place in PROBES.items():
        glb.mesh(f"probe_{letter}", cube, place, paint)

    meshes = [_with_volume(mesh) for mesh in meshes]
    spots = _shelf([mesh.bounds for mesh in meshes])
    for mesh, at in zip(meshes, spots):
        if len(mesh.faces) > LARGEST_MESH:
            raise ValueError(f"{mesh.name} has {len(mesh.faces)} triangles, at most {LARGEST_MESH} are allowed")
        glb.mesh(mesh.name, mesh, at, paint)
        low, high = mesh.bounds
        index["meshes"][mesh.name] = {
            "file": file,
            "at": frames.rounded(at),
            "center": frames.rounded((low + high) / 2),
            "size": frames.rounded(high - low),
            "tris": len(mesh.faces),
        }
    if file == "core":
        _add_carriers(glb, index)

    probes = {letter: list(place) for letter, place in PROBES.items()}
    index["files"][file] = {"root": f"bogey_{file}", "probes": probes, "paint": PROBE_PAINT}
    data = glb.to_bytes()
    if len(data) > LARGEST_FILE:
        raise ValueError(f"bogey_{file}.glb is {len(data) / 1e6:.1f} MB, Studio takes at most 20 MB")
    _replace(folder / f"bogey_{file}.glb", data)
    return len(data)


def _with_volume(mesh):
    """A flat sheet with a tiny foot under its largest triangle; every other mesh as it is."""
    low, high = mesh.bounds
    if (high - low).min() > _FLAT:
        return mesh
    corners = mesh.vertices[mesh.faces]
    outward = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    size = np.linalg.norm(outward, axis=1)
    largest = int(np.argmax(size))
    down, own = -outward[largest] / size[largest], mesh.faces[largest]

    def foot(values):
        """The three corners of the triangle drawn together, and its middle."""
        middle = values[own].mean(axis=0)
        return np.vstack([middle + (values[own] - middle) * near, middle])

    reach = np.linalg.norm(corners[largest] - corners[largest].mean(axis=0), axis=1).max()
    near = min(_FOOT_WIDE / reach, 1)
    first = len(mesh.vertices)
    more = {
        "vertices": foot(mesh.vertices) + down * np.array([[0.01], [0.01], [0.01], [_FOOT_DEEP]]),
        "normals": None if mesh.normals is None else np.array([-down, -down, -down, down]),
        "uvs": None if mesh.uvs is None else foot(np.asarray(mesh.uvs)),
        "colors": None if mesh.colors is None else foot(np.asarray(mesh.colors)),
    }
    fields = {k: None if v is None else np.concatenate([getattr(mesh, k), v]) for k, v in more.items()}
    faces = np.array([[0, 1, 2], [1, 0, 3], [2, 1, 3], [0, 2, 3]]) + first
    return replace(mesh, faces=np.concatenate([mesh.faces, faces]), **fields)


def _shelf(bounds):
    """Places for the origins of all meshes: side by side in rows, standing on the ground, tallest rows at the back."""
    order = sorted(range(len(bounds)), key=lambda i: (-round(float(bounds[i][1][1] - bounds[i][0][1]), 3), i))
    spots, x, z, depth = [None] * len(bounds), 0.0, 0.0, 0.0
    for i in order:
        low, high = bounds[i]
        width = float(high[0] - low[0])
        if x and x + width > _SHELF_WIDTH:
            x, z, depth = 0.0, z + depth + _SHELF_GAP, 0.0
        spots[i] = tuple(round(float(v), 3) for v in (_SHELF_START + x - low[0], -low[1], z - low[2]))
        x += width + _SHELF_GAP
        depth = max(depth, float(high[2] - low[2]))
    return spots


# Carriers ---------------------------------------------------------------------------------------------------------


def _add_carriers(glb, index):
    """Small tiles that carry materials and pictures into Studio, in front of the shelf."""
    looks = json.loads((ASSETS / "looks.json").read_text()) if (ASSETS / "looks.json").exists() else {}
    x = _SHELF_START
    for look, entry in sorted(looks.items()):
        maps = _texture_files(entry["texture"]) if "texture" in entry else {}
        if "color" not in maps:
            continue
        name = f"look_{look}"
        glb.mesh(name, _tile(), (x, 2, -20), glb.textured(name, maps))
        index["looks"][look] = {"file": "core", "mesh": name}
        x += 5
    x = _SHELF_START
    for path in sorted(p for p in (ASSETS / "images").glob("*.*") if p.suffix in (".png", ".jpg")):
        name = f"image_{path.stem}"
        glb.mesh(name, _tile(), (x, 2, -30), glb.textured(name, {"color": path}))
        index["images"][path.stem] = {"file": "core", "mesh": name}
        x += 5


def _texture_files(name):
    """The picture files of a texture: color, normal, rough, metal, emissive, only what exists."""
    found = {}
    for kind in ("color", "normal", "rough", "metal", "emissive"):
        for ending in ("png", "jpg"):
            path = ASSETS / "textures" / f"{name}_{kind}.{ending}"
            if path.exists():
                found[kind] = path
    plain = ASSETS / "textures" / f"{name}.png"
    if "color" not in found and plain.exists():
        found["color"] = plain
    return found


def _tile():
    """A plate of 4 x 4 studs that shows a whole picture on its front and back."""
    plate = forms.box((4, 4, 0.4), 0.05)
    plate.uvs = plate.vertices[:, :2] / 4 + 0.5
    # Seen from the front (-Z) +X is on the left.
    plate.uvs[plate.vertices[:, 2] < 0, 0] = 1 - plate.uvs[plate.vertices[:, 2] < 0, 0]
    plate.colors = None
    return plate


# The file format --------------------------------------------------------------------------------------------------

_FLOAT, _SHORT, _INT = 5126, 5123, 5125


class Glb:
    """A glTF 2.0 file in its binary form, with nothing in it that an importer could stumble over."""

    def __init__(self):
        self.binary = bytearray()
        self.doc = {
            "asset": {"version": "2.0", "generator": "Bogey Buddies content kit"},
            "scene": 0,
            "scenes": [{"nodes": []}],
            "nodes": [],
            "meshes": [],
            "materials": [],
            "accessors": [],
            "bufferViews": [],
        }

    def mesh(self, name, mesh: Mesh, at, material):
        """Adds a mesh as its own node. `at` is where its origin stands."""
        attributes = {"POSITION": self._numbers(mesh.vertices, _FLOAT, limits=True)}
        if mesh.normals is not None:
            attributes["NORMAL"] = self._numbers(_unit(mesh), _FLOAT)
        if mesh.uvs is not None:
            # Our pictures count from the bottom, glTF from the top.
            attributes["TEXCOORD_0"] = self._numbers(np.asarray(mesh.uvs) * [1, -1] + [0, 1], _FLOAT)
        if mesh.colors is not None:
            # glTF asks for linear numbers. Studio seems to take them as they are, so these are sRGB (docs/RESEARCH.md). The
            # game looks at the cubes and tells the owner if that was wrong; tools/paint.html turns the finished files round.
            attributes["COLOR_0"] = self._numbers(np.round(np.clip(mesh.colors, 0, 1) * 65535), _SHORT, normalized=True)
        kind = _SHORT if len(mesh.vertices) < 65535 else _INT
        indices = self._numbers(mesh.faces.reshape(-1, 1), kind, target=34963)
        nodes, meshes = self.doc["nodes"], self.doc["meshes"]
        self.doc["scenes"][0]["nodes"].append(len(nodes))
        nodes.append({"name": name, "mesh": len(meshes), "translation": [float(v) for v in at]})
        primitive = {"attributes": attributes, "indices": indices, "material": material, "mode": 4}
        meshes.append({"name": name, "primitives": [primitive]})

    def material(self, name, roughness):
        """A plain white material; vertex colours give the rest."""
        look = {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0, "roughnessFactor": roughness}
        self.doc["materials"].append({"name": name, "pbrMetallicRoughness": look})
        return len(self.doc["materials"]) - 1

    def textured(self, name, maps):
        """A material from picture files: color, and if there are any normal, rough, metal and emissive."""
        color = self._picture(f"{name}_color", maps["color"])
        look = {"baseColorTexture": color, "metallicFactor": 1 if "metal" in maps else 0, "roughnessFactor": 1}
        record = {"name": name, "pbrMetallicRoughness": look}
        if "rough" in maps or "metal" in maps:
            look["metallicRoughnessTexture"] = self._picture(f"{name}_orm", _packed(maps))
        if "normal" in maps:
            record["normalTexture"] = self._picture(f"{name}_normal", maps["normal"])
        if "emissive" in maps:
            record["emissiveTexture"] = self._picture(f"{name}_emissive", maps["emissive"])
            record["emissiveFactor"] = [1, 1, 1]
        if maps["color"].suffix == ".png" and Image.open(maps["color"]).mode in ("RGBA", "LA", "P"):
            record["alphaMode"] = "BLEND"
        self.doc["materials"].append(record)
        return len(self.doc["materials"]) - 1

    def to_bytes(self):
        """The finished file."""
        doc = {**self.doc, "buffers": [{"byteLength": len(self.binary)}]}
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        binary = bytes(self.binary)
        header = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(binary))
        return b"".join(
            [header, struct.pack("<I4s", len(text), b"JSON"), text, struct.pack("<I4s", len(binary), b"BIN\0"), binary]
        )

    def _numbers(self, values, kind, normalized=False, limits=False, target=34962):
        """Stores a table of numbers and returns the number of its accessor."""
        types = {_FLOAT: np.float32, _SHORT: np.uint16, _INT: np.uint32}
        table = np.ascontiguousarray(values, dtype=types[kind])
        width = table.shape[1]
        record = {
            "bufferView": self._view(table.tobytes(), target=target),
            "componentType": kind,
            "count": len(table),
            "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}[width],
        }
        if normalized:
            record["normalized"] = True
        if limits:
            record["min"], record["max"] = ([float(v) for v in side] for side in (table.min(axis=0), table.max(axis=0)))
        self.doc["accessors"].append(record)
        return len(self.doc["accessors"]) - 1

    def _view(self, data, **more):
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.binary), "byteLength": len(data), **more})
        self.binary += data + bytes(-len(data) % 4)
        return len(self.doc["bufferViews"]) - 1

    def _picture(self, name, source):
        """Embeds a picture (a file, or the bytes of a PNG) and returns a reference to it."""
        data = source if isinstance(source, bytes) else source.read_bytes()
        kind = "image/png" if data[:4] == b"\x89PNG" else "image/jpeg"
        for key, empty in (("images", []), ("textures", []), ("samplers", [{"wrapS": 10497, "wrapT": 10497}])):
            self.doc.setdefault(key, empty)
        self.doc["images"].append({"name": name, "mimeType": kind, "bufferView": self._view(data)})
        self.doc["textures"].append({"name": name, "sampler": 0, "source": len(self.doc["images"]) - 1})
        return {"index": len(self.doc["textures"]) - 1}


def _unit(mesh):
    """The normals of a mesh, each exactly one long: where faces cancel out they come out shorter, and importers mind."""
    normals = np.asarray(mesh.normals, float)
    long = np.linalg.norm(normals, axis=1)
    lost = np.flatnonzero(long < 1e-3)  # nothing left to stretch: take the direction of a triangle that touches it
    if len(lost):
        normals = normals.copy()
        corners = mesh.vertices[mesh.faces]
        faces = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
        size = np.linalg.norm(faces, axis=1)
        for i in lost:
            around = np.flatnonzero((mesh.faces == i).any(axis=1))
            best = around[np.argmax(size[around])] if len(around) else None
            normals[i] = faces[best] if best is not None and size[best] > 0 else (0, 1, 0)
        long = np.linalg.norm(normals, axis=1)
    return normals / long[:, None]


def _packed(maps):
    """glTF wants roughness in the green and metal in the blue channel of one picture."""
    grey = {kind: Image.open(maps[kind]).convert("L") for kind in ("rough", "metal") if kind in maps}
    size = max(picture.size for picture in grey.values())
    plain = {"rough": Image.new("L", size, 200), "metal": Image.new("L", size, 0)}
    rough, metal = (grey[kind].resize(size) if kind in grey else plain[kind] for kind in ("rough", "metal"))
    out = io.BytesIO()
    Image.merge("RGB", (Image.new("L", size, 255), rough, metal)).save(out, "PNG", optimize=True)
    return out.getvalue()
