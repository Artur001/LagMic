"""A film set for our own content: puts holes and props into Blender and renders them with Cycles.

Used by cycles_covers.py and cycles_promo.py; run those with a Python that has `bpy`, numpy and Pillow. Everything is
read from assets/ (docs/CONTENT_FORMAT.md), always in the sculpted version.

All positions are the game's: studs, Y up, holes run towards -Z. Objects keep these coordinates; only their matrices turn
them into Blender's Z-up world.
"""

import json
import math
import struct
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets"
sys.path.insert(0, str(ROOT / "content"))

from golfkit import frames  # noqa: E402  (needs the path above)
from textures.skies import SIDES  # noqa: E402

THREADS = 2
TO_BLENDER = np.array([[1, 0, 0, 0], [0, 0, -1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], float)

# Contact shadows for Roblox; here the light makes real ones.
FAKE_SHADOWS = {"shade", "blob"}


def linear(color):
    """Linear RGB of an "RRGGBB" colour."""
    channels = np.array([int(color[i : i + 2], 16) for i in (0, 2, 4)]) / 255
    return tuple(float(c) for c in np.where(channels <= 0.04045, channels / 12.92, ((channels + 0.055) / 1.055) ** 2.4))


def read_json(relative):
    path = ASSETS / relative
    return json.loads(path.read_text()) if path.exists() else None


# Art files --------------------------------------------------------------------------------------------------------

_KINDS = {5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class ArtFile:
    """The meshes of one of our .glb files. Reads only what golfkit/glb.py writes."""

    def __init__(self, path):
        data = path.read_bytes()
        size = struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20 : 20 + size])
        self.data, self.start = data, 28 + size
        self.nodes = {node["name"]: node["mesh"] for node in self.doc["nodes"] if "mesh" in node}

    def _numbers(self, index):
        record = self.doc["accessors"][index]
        kind, width = _KINDS[record["componentType"]], _WIDTHS[record["type"]]
        offset = self.start + self.doc["bufferViews"][record["bufferView"]]["byteOffset"]
        table = np.frombuffer(self.data, kind, record["count"] * width, offset).reshape(-1, width)
        return table / 65535 if record.get("normalized") else table

    def mesh(self, name):
        """(vertices, normals, uvs, linear colours, triangles); what a mesh does not have is None."""
        primitive = self.doc["meshes"][self.nodes[name]]["primitives"][0]
        found = primitive["attributes"]
        fields = [self._numbers(found[k]) if k in found else None for k in ("POSITION", "NORMAL", "TEXCOORD_0", "COLOR_0")]
        return (*fields, self._numbers(primitive["indices"]).reshape(-1, 3))


class Art:
    """All art files, opened when something in them is needed."""

    def __init__(self):
        self.where, self.files = {}, {}
        for index in sorted((ASSETS / "art" / "index").glob("*.json")):
            self.where.update({name: entry["file"] for name, entry in json.loads(index.read_text())["meshes"].items()})

    def mesh(self, name):
        file = self.where[name]
        if file not in self.files:
            self.files[file] = ArtFile(ASSETS / "art" / f"bogey_{file}.glb")
        return self.files[file].mesh(name)


# Materials --------------------------------------------------------------------------------------------------------


class Nodes:
    """Shorthand for building a node tree."""

    def __init__(self, owner):
        owner.use_nodes = True
        self.tree = owner.node_tree
        self.tree.nodes.clear()

    def add(self, kind, **settings):
        node = self.tree.nodes.new(kind)
        for name, value in settings.items():
            setattr(node, name, value)
        return node

    def link(self, out, into):
        self.tree.links.new(out, into)

    def mix(self, a, b, share, blend="MIX"):
        """Mixes two colours; each argument is a socket or a plain value. Returns the output socket."""
        node = self.add("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        sockets = [node.inputs["Factor"], *(s for s in node.inputs if s.type == "RGBA")]
        for socket, value in zip(sockets, (share, a, b)):
            self.put(value, socket)
        return next(s for s in node.outputs if s.type == "RGBA")

    def math(self, operation, a, b=0.0, clamp=False):
        node = self.add("ShaderNodeMath", operation=operation, use_clamp=clamp)
        self.put(a, node.inputs[0])
        self.put(b, node.inputs[1])
        return node.outputs[0]

    def put(self, value, socket):
        if isinstance(value, bpy.types.NodeSocket):
            self.link(value, socket)
        elif socket.type == "RGBA" and len(value) == 3:
            socket.default_value = (*value, 1)
        else:
            socket.default_value = value

    def principled(self, color, **settings):
        node = self.add("ShaderNodeBsdfPrincipled")
        self.put(color, node.inputs["Base Color"])
        for name, value in settings.items():
            self.put(value, node.inputs[name.replace("_", " ").replace("0", "")])
        return node

    def finish(self, shader):
        self.link(shader, self.add("ShaderNodeOutputMaterial").inputs["Surface"])


# Roughness, metalness and clear coat of the looks without pictures.
_PLAIN = {
    "painted": {"Roughness": 0.42, "Coat_Weight": 0.12, "Coat_Roughness": 0.25},
    "gloss": {"Roughness": 0.2, "Coat_Weight": 0.6, "Coat_Roughness": 0.06},
    "metallic": {"Roughness": 0.27, "Metallic": 0.85},
}
_CLEARNESS = {"glass": 0.72, "clear": 0.88}
# Cloth and grass get the soft bright edge that felt has.
_SHEEN = {"turf": 0.25, "rough": 0.3, "fabric": 0.35, "snow": 0.25}


class Paintbox:
    """Makes a material for every look and tint, once."""

    def __init__(self, glow=2.5):
        self.looks = read_json("looks.json")
        self.glow = glow  # strength of neon
        self.made, self.pictures = {}, {}

    def material(self, look, color):
        key = (look, color)
        if key not in self.made:
            result = bpy.data.materials.new(f"{look}_{color}")
            nodes = Nodes(result)
            if "texture" in self.looks[look]:
                nodes.finish(self._textured(nodes, look, color))
            else:
                nodes.finish(self._plain(nodes, look, color))
            self.made[key] = result
        return self.made[key]

    def _plain(self, nodes, look, color):
        paint = nodes.add("ShaderNodeVertexColor", layer_name="paint").outputs["Color"]
        if color != "FFFFFF":
            paint = nodes.mix(paint, linear(color), 1.0, "MULTIPLY")
        if look == "neon":
            light = nodes.add("ShaderNodeEmission")
            nodes.link(paint, light.inputs["Color"])
            light.inputs["Strength"].default_value = self.glow
            return light.outputs[0]
        if look in _CLEARNESS:
            through, solid, both = nodes.add("ShaderNodeBsdfTransparent"), None, nodes.add("ShaderNodeMixShader")
            nodes.link(nodes.mix((1, 1, 1), paint, 0.35), through.inputs["Color"])
            solid = nodes.principled(paint, Roughness=0.05, Coat_Weight=1.0, Coat_Roughness=0.03)
            edge = nodes.add("ShaderNodeLayerWeight")
            edge.inputs["Blend"].default_value = 0.25
            clear = _CLEARNESS[look]
            nodes.link(nodes.math("MULTIPLY_ADD", edge.outputs["Facing"], 0.7, True), both.inputs[0])
            both.inputs[0].links[0].from_node.inputs[2].default_value = 1 - clear
            nodes.link(through.outputs[0], both.inputs[1])
            nodes.link(solid.outputs[0], both.inputs[2])
            return both.outputs[0]
        return nodes.principled(paint, **_PLAIN[look]).outputs[0]

    def _textured(self, nodes, look, color):
        texture = self.looks[look]["texture"]
        paint = self._picture(nodes, texture, "color")
        if color != "FFFFFF":
            paint = nodes.mix(paint, linear(color), 1.0, "MULTIPLY")
        surface = nodes.principled(paint, Sheen_Weight=_SHEEN.get(look, 0.0), Sheen_Roughness=0.4)
        if rough := self._picture(nodes, texture, "rough"):
            nodes.link(rough, surface.inputs["Roughness"])
        if metal := self._picture(nodes, texture, "metal"):
            nodes.link(metal, surface.inputs["Metallic"])
        if relief := self._picture(nodes, texture, "normal"):
            bump = nodes.add("ShaderNodeNormalMap")
            nodes.link(relief, bump.inputs["Color"])
            nodes.link(bump.outputs[0], surface.inputs["Normal"])
        if mask := self._picture(nodes, texture, "emissive"):
            nodes.link(nodes.mix(paint, mask, 1.0, "MULTIPLY"), surface.inputs["Emission Color"])
            surface.inputs["Emission Strength"].default_value = self.glow
        return surface.outputs[0]

    def _picture(self, nodes, texture, kind):
        for ending in ("jpg", "png"):
            path = ASSETS / "textures" / f"{texture}_{kind}.{ending}"
            if path.exists():
                if path not in self.pictures:
                    self.pictures[path] = bpy.data.images.load(str(path))
                    self.pictures[path].colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
                return nodes.add("ShaderNodeTexImage", image=self.pictures[path]).outputs["Color"]
        return None


# Things that move -------------------------------------------------------------------------------------------------


def pose_at(mover, time):
    """The matrix that carries something from its rest position to where it is at `time`; as in Physics/Motion.luau."""
    cycle = (time / mover["period"] + mover.get("phase", 0)) % 1
    axis, amount, kind = np.array(mover["axis"], float), mover.get("amount", 0), mover["kind"]
    offset, angle = np.zeros(3), 0.0
    if kind == "Spin":
        angle = cycle * math.tau
    elif kind == "Swing":
        angle = amount * math.sin(cycle * math.tau)
    elif kind == "Flow":
        offset = axis * cycle
    else:  # Slide: waits at both ends
        wait = mover.get("dwell", 0) * 0.5
        turns = cycle % 0.5
        share = 0.0 if turns < wait else 0.5 - 0.5 * math.cos(math.pi * (turns - wait) / (0.5 - wait))
        offset = axis * (share if cycle < 0.5 else 1 - share)
    return shift(np.add(mover["pivot"], offset)) @ spin(axis, angle) @ shift(np.negative(mover["pivot"]))


def shift(offset):
    matrix = np.eye(4)
    matrix[:3, 3] = offset
    return matrix


def grow(factor):
    return np.diag([*np.broadcast_to(factor, 3), 1.0]).astype(float)


def spin(axis, angle):
    """Turns around an axis through the origin, angle in radians."""
    matrix = np.eye(4)
    if angle:
        x, y, z = np.asarray(axis, float) / np.linalg.norm(axis)
        cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
        matrix[:3, :3] = np.eye(3) + math.sin(angle) * cross + (1 - math.cos(angle)) * cross @ cross
    return matrix


def standing(position, up=(0, 1, 0), forward=(0, 0, -1)):
    """Frame at a point whose up is `up` and whose front points as well as possible along `forward`."""
    up = np.asarray(up, float) / np.linalg.norm(up)
    right = np.cross(forward, up)
    right /= np.linalg.norm(right)
    matrix = np.eye(4)
    matrix[:3, 0], matrix[:3, 1], matrix[:3, 2], matrix[:3, 3] = right, up, np.cross(right, up), position
    return matrix


# The set ----------------------------------------------------------------------------------------------------------


class Stage:
    """An empty scene to put things into.

    `glow` is the strength of neon, `lamps` the strength of the lamps that belong to holes and props (0: leave them out).
    """

    def __init__(self, glow=2.5, lamps=0.0):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.scene = bpy.context.scene
        self.art, self.paintbox, self.lamps = Art(), Paintbox(glow), lamps
        self.meshes, self.props = {}, {}

    # Our own content

    def hole(self, name, time=0.0, flag=None, without=(), change=None, furniture=True):
        """A whole hole with cup, flag and tee marker, its machines as they stand at `time`.

        `without` leaves out props by name, `change(placement)` may move one or return None to drop it.
        """
        hole = read_json(f"holes/{name}.json")
        course, art = read_json(f"courses/{hole['course']}.json"), hole["art"]
        movers = [pose_at(m, time) for m in hole["physics"].get("movers", [])]
        decor = [pose_at(m, time) for m in art.get("movers", [])]

        def ridden(record):
            first = movers[record["mover"] - 1] if record.get("mover") else np.eye(4)
            return first @ (decor[record["decor"] - 1] if record.get("decor") else np.eye(4))

        for piece in art["pieces"]:
            self.piece(piece, ridden(piece))
        for placement in art["props"]:
            if placement["prop"] in without or (change and (placement := change(dict(placement))) is None):
                continue
            base = ridden(placement) @ frames.to_matrix(placement["at"])
            self.prop(placement["prop"], base, placement.get("scale", 1), placement.get("tint"), time)
        for light in art.get("lights", []):
            self.lamp(frames.apply(ridden(light), [light["at"]])[0], light)
        if furniture:
            physics = hole["physics"]
            cup = standing(physics["cup"], physics.get("cupUp", (0, 1, 0)))
            self.prop("cup", cup)
            self.prop("flag", cup @ frames.to_matrix((0, 0, 0, 0, flag or 0, 0)), tint=course["flag"])
            self.prop("tee_marker", standing(physics["tee"], forward=physics.get("look", (0, 0, -1))), tint=course["accent"])
        return hole

    def prop(self, name, base=(0, 0, 0), scale=1.0, tint=None, time=0.0):
        """A prop at a frame or matrix."""
        if name not in self.props:
            self.props[name] = read_json(f"props/{name}.json")
        base = np.asarray(base, float)
        base = (base if base.shape == (4, 4) else frames.to_matrix(base)) @ grow(scale)
        doc = self.props[name]
        decor = [pose_at(m, time) for m in doc.get("movers", [])]
        for piece in doc["pieces"]:
            self.piece(piece, base @ (decor[piece["decor"] - 1] if piece.get("decor") else np.eye(4)), tint)
        for light in doc.get("lights") or []:
            self.lamp(frames.apply(base, [light["at"]])[0], light)

    def piece(self, piece, base, tint=None):
        if not piece.get("mesh") or piece["look"] in FAKE_SHADOWS:
            return
        color = (tint if piece.get("tint") else None) or piece.get("color", "FFFFFF")
        at = base @ frames.to_matrix(piece["at"]) if piece.get("at") else base
        if piece["mesh"] not in self.meshes:
            self.meshes[piece["mesh"]] = new_mesh(piece["mesh"], *self.art.mesh(piece["mesh"]))
        self.show(self.meshes[piece["mesh"]], at, self.paintbox.material(piece["look"], color))

    def built(self, prop, base=(0, 0, 0), scale=1.0):
        """A prop made on the spot with golfkit's PropBuilder; not part of the game."""
        base = np.asarray(base, float)
        base = (base if base.shape == (4, 4) else frames.to_matrix(base)) @ grow(scale)
        meshes = {mesh.name: mesh for mesh in prop.meshes}
        for piece in prop.doc["pieces"]:
            if piece["mesh"] not in self.meshes:
                mesh = meshes[piece["mesh"]]
                colors = None
                if mesh.colors is not None:
                    colors = np.array(mesh.colors, float)
                    low = colors[:, :3] <= 0.04045
                    colors[:, :3] = np.where(low, colors[:, :3] / 12.92, ((colors[:, :3] + 0.055) / 1.055) ** 2.4)
                uvs = None if mesh.uvs is None else np.asarray(mesh.uvs) * [1, -1] + [0, 1]
                self.meshes[mesh.name] = new_mesh(mesh.name, mesh.vertices, mesh.normals, uvs, colors, mesh.faces)
            look = self.paintbox.material(piece["look"], piece.get("color", "FFFFFF"))
            self.show(self.meshes[piece["mesh"]], base, look)

    def show(self, mesh, at, material, shadow=True):
        """Puts a Blender mesh into the scene. One mesh may be shown often, each time with its own material."""
        thing = bpy.data.objects.new(mesh.name, mesh)
        self.scene.collection.objects.link(thing)
        thing.matrix_world = (TO_BLENDER @ at).T.tolist()
        if not mesh.materials:
            mesh.materials.append(None)
        thing.material_slots[0].link = "OBJECT"
        thing.material_slots[0].material = material
        thing.visible_shadow = shadow
        return thing

    # Light and camera

    def sun(self, towards, strength, color="FFF1D6", softness=3.0):
        """A sun that stands in the direction `towards`; softness is its width in degrees."""
        light = bpy.data.lights.new("sun", "SUN")
        light.energy, light.angle, light.color = strength, math.radians(softness), linear(color)
        self._light(light, standing((0, 0, 0), towards, (0.013, 0, -1)))

    def softbox(self, at, target, size, strength, color="FFFFFF", seen=False):
        """A square lamp that points at a target; strength in watts per square stud."""
        light = bpy.data.lights.new("softbox", "AREA")
        light.size, light.energy, light.color = size, strength * size * size, linear(color)
        thing = self._light(light, standing(at, np.subtract(at, target), (0.013, 0, -1)))
        thing.visible_glossy = seen

    def lamp(self, at, light, strength=None):
        """A small round lamp; `light` is an entry of a hole's or prop's lights."""
        strength = self.lamps if strength is None else strength
        if strength <= 0:
            return
        bulb = bpy.data.lights.new("lamp", "POINT")
        bulb.color, bulb.shadow_soft_size = linear(light["color"]), 0.6
        bulb.energy = strength * light["brightness"] * light["range"] ** 2
        self._light(bulb, shift(at))

    def _light(self, light, matrix):
        # Blender's lamps shine along their own -Z, which is our "down".
        thing = bpy.data.objects.new(light.name, light)
        self.scene.collection.objects.link(thing)
        thing.matrix_world = (TO_BLENDER @ matrix @ np.linalg.inv(TO_BLENDER)).T.tolist()
        return thing

    def sky(self, stops, light=1.0, seen=1.0):
        """A sky of colour bands: [(height, "RRGGBB"), ...], height from -1 (below) to 1 (above).

        `light` is how strongly it lights the scene, `seen` how bright the camera sees it.
        """
        nodes = self._world()
        where, split = nodes.add("ShaderNodeTexCoord"), nodes.add("ShaderNodeSeparateXYZ")
        nodes.link(where.outputs["Generated"], split.inputs[0])
        ramp = nodes.add("ShaderNodeValToRGB")
        nodes.link(nodes.math("MULTIPLY_ADD", split.outputs["Z"], 0.5), ramp.inputs[0])
        ramp.inputs[0].links[0].from_node.inputs[2].default_value = 0.5
        elements = ramp.color_ramp.elements
        while len(elements) < len(stops):
            elements.new(0.5)
        for element, (height, color) in zip(elements, stops):
            element.position, element.color = height * 0.5 + 0.5, (*linear(color), 1)
        self._backdrop(nodes, ramp.outputs["Color"], light, seen)

    def painted_sky(self, name, light=1.0, seen=1.0, turn=0.0):
        """One of our skyboxes, turned by some degrees."""
        picture = bpy.data.images.new(name, 2048, 1024, float_buffer=True)
        table = _around(name)
        picture.pixels.foreach_set(np.dstack([table, np.ones(table.shape[:2])]).astype(np.float32).ravel())
        nodes = self._world()
        where, turned = nodes.add("ShaderNodeTexCoord"), nodes.add("ShaderNodeMapping")
        turned.inputs["Rotation"].default_value = (0, 0, math.radians(turn))
        nodes.link(where.outputs["Generated"], turned.inputs["Vector"])
        texture = nodes.add("ShaderNodeTexEnvironment", image=picture)
        nodes.link(turned.outputs[0], texture.inputs[0])
        self._backdrop(nodes, texture.outputs["Color"], light, seen)

    def _world(self):
        self.scene.world = bpy.data.worlds.new("sky")
        return Nodes(self.scene.world)

    def _backdrop(self, nodes, color, light, seen):
        path, ends = nodes.add("ShaderNodeLightPath"), []
        for strength in (light, seen):
            end = nodes.add("ShaderNodeBackground")
            nodes.link(color, end.inputs["Color"])
            end.inputs["Strength"].default_value = strength
            ends.append(end)
        both, out = nodes.add("ShaderNodeMixShader"), nodes.add("ShaderNodeOutputWorld")
        nodes.link(path.outputs["Is Camera Ray"], both.inputs[0])
        for end, into in zip(ends, both.inputs[1:]):
            nodes.link(end.outputs[0], into)
        nodes.link(both.outputs[0], out.inputs["Surface"])

    def camera(self, eye, target, fov=40, focus=None, blur=0.0, roll=0.0):
        """`fov` is the height of the picture in degrees. `blur` makes what is not at `focus` soft: about 0.1 to 1."""
        data = bpy.data.cameras.new("camera")
        data.sensor_fit, data.angle, data.clip_end = "VERTICAL", math.radians(fov), 5000
        if blur:
            data.dof.use_dof = True
            data.dof.focus_distance = float(np.linalg.norm(np.subtract(focus if focus is not None else target, eye)))
            # The lens opening in studs, written as the f-number Blender wants.
            data.dof.aperture_fstop = data.lens / 1000 / blur
        thing = bpy.data.objects.new("camera", data)
        self.scene.collection.objects.link(thing)
        back = np.subtract(eye, target).astype(float)
        back /= np.linalg.norm(back)
        right = np.cross((0, 1, 0), back)
        right /= np.linalg.norm(right)
        view = np.eye(4)
        view[:3, 0], view[:3, 1], view[:3, 2], view[:3, 3] = right, np.cross(back, right), back, eye
        thing.matrix_world = (TO_BLENDER @ view @ spin((0, 0, 1), math.radians(roll))).T.tolist()
        self.scene.camera = thing

    # Nature

    def sea(self, hole, colors=("8FF0DC", "2BB9B4", "12809F", "0E5F8E"), reach=900):
        """The water of a hole: clear and pale over shallow ground, with a line of foam where it meets the land."""
        land = hole["terrain"]
        level, cell = land["water"], 1.0
        columns, rows = land["nx"], land["nz"]
        ground = np.array(land["top"], float).reshape(rows, columns) / 10
        ground[ground < -900] = level - 40
        across = np.unique(np.concatenate([[-reach], np.arange(-150, 150.1, cell), [reach]]))
        middle = land["z0"] + rows * 2
        along = np.unique(np.concatenate([[-reach], middle + np.arange(-150, 150.1, cell), [reach]]))
        x, z = np.meshgrid(across, along)
        u, v = np.clip((x - land["x0"]) / 4, 0, columns - 1.001), np.clip((z - land["z0"]) / 4, 0, rows - 1.001)
        i, j, s, t = u.astype(int), v.astype(int), u % 1, v % 1
        height = (ground[j, i] * (1 - s) + ground[j, i + 1] * s) * (1 - t) + (ground[j + 1, i] * (1 - s) + ground[j + 1, i + 1] * s) * t
        depth = np.clip((level - height) / 12, 0, 1)
        points = np.column_stack([x.ravel(), np.full(x.size, level), z.ravel()])
        first = (np.arange(len(along) - 1)[:, None] * len(across) + np.arange(len(across) - 1)).ravel()
        faces = np.concatenate([
            np.column_stack([first, first + len(across), first + 1]),
            np.column_stack([first + 1, first + len(across), first + len(across) + 1]),
        ])
        tones = np.column_stack([np.repeat(depth.ravel()[:, None], 3, 1), np.ones(x.size)])
        mesh = new_mesh("sea", points, None, None, tones, faces)
        self.show(mesh, np.eye(4), _water(colors), shadow=False)

    # The picture

    def render(self, path, size, samples=64, exposure=0.0, bloom=0.0, bloom_from=1.0, vignette=0.0, contrast=0.0, saturation=1.0, transparent=False):
        """Renders to a PNG. The finishing (glow around bright things, darker corners) happens in linear light."""
        scene = self.scene
        scene.render.engine = "CYCLES"
        cycles = scene.cycles
        cycles.device, cycles.samples, cycles.seed = "CPU", samples, 1
        cycles.use_adaptive_sampling, cycles.adaptive_threshold = True, 0.02
        cycles.use_denoising, cycles.denoiser = True, "OPENIMAGEDENOISE"
        cycles.max_bounces, cycles.diffuse_bounces, cycles.glossy_bounces = 8, 3, 3
        cycles.transparent_max_bounces, cycles.sample_clamp_indirect = 16, 4.0
        cycles.caustics_reflective = cycles.caustics_refractive = False
        scene.render.threads_mode, scene.render.threads = "FIXED", THREADS
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.render.use_persistent_data = True  # a second camera costs only its own rays
        scene.render.resolution_percentage = 100
        scene.render.film_transparent = transparent
        scene.view_settings.view_transform = "Khronos PBR Neutral"
        scene.render.image_settings.file_format = "OPEN_EXR"
        scene.render.image_settings.color_depth = "32"
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        raw = path.with_suffix(".exr")
        scene.render.filepath = str(raw)
        bpy.ops.render.render(write_still=True)
        develop(raw, path, exposure, bloom, bloom_from, vignette, contrast, saturation)
        return path


def new_mesh(name, vertices, normals, uvs, colors, triangles):
    """A Blender mesh from tables. `uvs` count from the top as in glTF, `colors` are linear."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.asarray(vertices, float).tolist(), [], np.asarray(triangles).tolist(), shade_flat=False)
    corners = np.empty(len(mesh.loops), np.int64)
    mesh.loops.foreach_get("vertex_index", corners)
    if uvs is not None:
        table = np.asarray(uvs, np.float32) * [1, -1] + [0, 1]
        mesh.uv_layers.new(name="uv").data.foreach_set("uv", table[corners].astype(np.float32).ravel())
    if colors is not None:
        mesh.color_attributes.new("paint", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.asarray(colors, np.float32).ravel())
    if normals is not None:
        mesh.normals_split_custom_set_from_vertices(np.asarray(normals, float).tolist())
    return mesh


def _water(colors):
    material = bpy.data.materials.new("water")
    nodes = Nodes(material)
    depth = nodes.add("ShaderNodeVertexColor", layer_name="paint").outputs["Color"]
    ramp = nodes.add("ShaderNodeValToRGB")
    nodes.link(depth, ramp.inputs[0])
    while len(ramp.color_ramp.elements) < 4:
        ramp.color_ramp.elements.new(0.5)
    for element, place, color in zip(ramp.color_ramp.elements, (0.0, 0.16, 0.5, 1.0), colors):
        element.position, element.color = place, (*linear(color), 1)
    where = nodes.add("ShaderNodeTexCoord").outputs["Object"]
    big = nodes.add("ShaderNodeTexNoise")
    small = nodes.add("ShaderNodeTexNoise")
    for noise, scale in ((big, 0.09), (small, 0.42)):
        nodes.link(where, noise.inputs["Vector"])
        noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = scale, 1.0
    waves = nodes.math("ADD", nodes.math("MULTIPLY", big.outputs[0], 2.2), nodes.math("MULTIPLY", small.outputs[0], 0.55))
    bump = nodes.add("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.55, 1.0
    nodes.link(waves, bump.inputs["Height"])
    # Foam: a wavy band where the ground is hardly under water
    edge = nodes.math("ADD", depth, nodes.math("MULTIPLY", nodes.math("SUBTRACT", small.outputs[0], 0.5), 0.05))
    foam = nodes.math("LESS_THAN", edge, 0.022)
    body = nodes.principled(nodes.mix(ramp.outputs["Color"], (0.95, 0.98, 1.0), foam), Roughness=0.1)
    nodes.link(bump.outputs[0], body.inputs["Normal"])
    clear, both = nodes.add("ShaderNodeBsdfTransparent"), nodes.add("ShaderNodeMixShader")
    thick = nodes.math("ADD", nodes.math("MULTIPLY", depth, 3.0), 0.35, True)
    nodes.link(nodes.math("MAXIMUM", thick, foam), both.inputs[0])
    nodes.link(clear.outputs[0], both.inputs[1])
    nodes.link(body.outputs[0], both.inputs[2])
    nodes.finish(both.outputs[0])
    return material


# Skyboxes ---------------------------------------------------------------------------------------------------------


def _around(name, width=2048):
    """The six pictures of a skybox as one picture all around, linear, bottom row first, as Blender wants it."""
    high = width // 2
    longitude = (np.arange(width) + 0.5) / width * math.tau - math.pi
    latitude = (np.arange(high) + 0.5) / high * math.pi - math.pi / 2
    # Blender: the middle of the picture looks along its +X, the right half shows its -Y, which is our +Z
    a, b = np.meshgrid(longitude, latitude)
    bx, by, bz = np.cos(a) * np.cos(b), -np.sin(a) * np.cos(b), np.sin(b)
    out = np.zeros((high, width, 3))
    towards = np.stack([bx, bz, -by], axis=-1)
    for side, vectors in SIDES.items():
        middle, right, down = (np.array(v, float) for v in vectors)
        ahead = towards @ middle
        here = ahead >= abs(towards).max(axis=-1) - 1e-9
        picture = np.asarray(Image.open(ASSETS / "images" / f"{name}_{side}.jpg").convert("RGB"), float) / 255
        # Between two pixels of the picture, so that enlarged stars stay round
        n = len(picture)
        column, row = (np.clip((towards[here] @ v / ahead[here] + 1) / 2 * n - 0.5, 0, n - 1.001) for v in (right, down))
        i, j = column.astype(int), row.astype(int)
        s, t = (column - i)[:, None], (row - j)[:, None]
        upper = picture[j, i] * (1 - s) + picture[j, i + 1] * s
        lower = picture[j + 1, i] * (1 - s) + picture[j + 1, i + 1] * s
        out[here] = upper * (1 - t) + lower * t
    return np.where(out <= 0.04045, out / 12.92, ((out + 0.055) / 1.055) ** 2.4)


# Finishing --------------------------------------------------------------------------------------------------------


def _soft(table, radius):
    """Three quick box blurs, close to a Gaussian of this radius in pixels."""
    size = max(int(radius) | 1, 3)
    for axis in (0, 1) * 3:
        pad = [(0, 0)] * 3
        pad[axis] = (size // 2 + 1, size // 2)
        total = np.cumsum(np.pad(table, pad, "edge"), axis=axis, dtype=np.float64)
        table = np.take(total, range(size, total.shape[axis]), axis) - np.take(total, range(0, total.shape[axis] - size), axis)
        table /= size
    return table


def develop(raw, path, exposure=0.0, bloom=0.0, bloom_from=1.0, vignette=0.0, contrast=0.0, saturation=1.0):
    """Turns a rendered .exr into the finished PNG; may be done again with other settings without a new render."""
    picture = bpy.data.images.load(str(raw), check_existing=False)
    width, height = picture.size
    table = np.empty(width * height * 4, np.float32)
    picture.pixels.foreach_get(table)
    table = table.reshape(height, width, 4)
    light = table[..., :3].astype(np.float64) * 2**exposure
    if bloom:
        bright = np.clip(light, 0, 12)
        most = bright.max(axis=2, keepdims=True)
        bright *= np.clip(most - bloom_from, 0, None) / np.maximum(most, 1e-6)
        light += bloom * sum(_soft(bright, height * share) * weight for share, weight in ((0.012, 0.5), (0.04, 0.3), (0.12, 0.2)))
    if vignette:
        y, x = np.mgrid[-1 : 1 : height * 1j, -1 : 1 : width * 1j]
        light *= (1 - vignette * np.clip((x * x + y * y) / 2, 0, 1) ** 1.5)[..., None]
    if contrast:  # around middle grey, so that the picture does not get brighter or darker as a whole
        light = 0.18 * (np.clip(light, 0, None) / 0.18) ** (1 + contrast)
    if saturation != 1:
        grey = (light @ [0.2126, 0.7152, 0.0722])[..., None]
        light = np.clip(grey + (light - grey) * saturation, 0, None)
    table[..., :3] = light
    done = bpy.data.images.new("done", width, height, float_buffer=True, alpha=True)
    done.colorspace_settings.name = "Linear Rec.709"
    done.pixels.foreach_set(table.ravel())
    settings = bpy.context.scene.render.image_settings
    settings.file_format, settings.color_mode, settings.color_depth, settings.compression = "PNG", "RGB", "8", 90
    bpy.context.scene.view_settings.view_transform = "Khronos PBR Neutral"
    done.save_render(str(path))
