"""The solid things in the painted skies: cotton clouds, far hills, tiny houses, a bathroom wall.

They are built like the rest of the toy world and lit with the sun of their course, so that light and shadow in the sky
agree with those on the course. The eye stands at the origin and looks along the six sides of a skybox. Y is up and all
sizes are in studs, but only angles count: a cloud 100 wide and 1000 away looks like one 50 wide and 500 away.

render() returns light without air. skies.py adds haze by distance and the colours of the sky behind; that takes
seconds, the light takes minutes, so it is kept in build/skies/ until something here changes.
"""

import hashlib
import inspect
import itertools
import math
from pathlib import Path

import numpy as np

KEPT = Path(__file__).resolve().parents[2] / "build" / "skies"
THREADS = 2
SPARE = 1.05  # every side is drawn a little too wide and cut, so that the smoothing of the light knows what comes next


def linear(color):
    c = np.array([int(color[i : i + 2], 16) / 255 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def place(turn, rise, away):
    """A point `turn` degrees to the right of the front (-Z) and `rise` above the horizon, `away` on the map."""
    a = math.radians(turn)
    return np.array([math.sin(a) * away, math.tan(math.radians(rise)) * away, -math.cos(a) * away])


# Shapes: (points, faces as lists of corners, colour of each face) -----------------------------------------------------


def join(*shapes):
    points, faces, colors, start = [], [], [], 0
    for p, f, c in shapes:
        points.append(p)
        faces += [[i + start for i in face] for face in f]
        colors += c
        start += len(p)
    return np.concatenate(points), faces, colors


def moved(shape, at=(0, 0, 0), scale=1.0, turn=0.0, lean=0.0):
    """Leans sideways (around Z), then turns around Y (degrees), then moves."""
    p, f, c = shape
    p = p * scale
    a, b = math.radians(turn), math.radians(lean)
    p = np.stack(
        [p[:, 0] * math.cos(b) - p[:, 1] * math.sin(b), p[:, 0] * math.sin(b) + p[:, 1] * math.cos(b), p[:, 2]], 1
    )
    p = np.stack(
        [p[:, 0] * math.cos(a) + p[:, 2] * math.sin(a), p[:, 1], p[:, 2] * math.cos(a) - p[:, 0] * math.sin(a)], 1
    )
    return p + np.asarray(at, float), f, c


def turned(profile, color, sides=20):
    """A round thing from its outline: [(radius, height), ...] from the bottom to the top."""
    angle = np.arange(sides) / sides * 2 * np.pi
    rings = [np.stack([r * np.cos(angle), np.full(sides, y), -r * np.sin(angle)], 1) for r, y in profile]
    faces = [
        [i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k]
        for i in range(len(profile) - 1)
        for k in range(sides)
    ]
    faces += [list(range(sides))[::-1], list(range((len(profile) - 1) * sides, len(profile) * sides))]
    return np.concatenate(rings), faces, [color] * len(faces)


def ball(radius, color, flat=1.0, sides=20):
    angle = np.linspace(-np.pi / 2, np.pi / 2, sides // 2 + 1)[1:-1]
    return turned([(radius * math.cos(a), radius * flat * math.sin(a)) for a in angle], color, sides)


def box(size, color, at=(0, 0, 0)):
    x, y, z = (s / 2 for s in size)
    p = np.array([[sx * x, sy * y, sz * z] for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]) + np.asarray(
        at, float
    )
    f = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
    return p, f, [color] * 6


def roof(size, color, at=(0, 0, 0)):
    """A tent with its ridge along X."""
    x, y, z = size[0] / 2, size[1], size[2] / 2
    p = np.array([[-x, 0, -z], [x, 0, -z], [x, 0, z], [-x, 0, z], [-x, y, 0], [x, y, 0]]) + np.asarray(at, float)
    return p, [[0, 1, 2, 3], [0, 4, 5, 1], [2, 5, 4, 3], [0, 3, 4], [1, 5, 2]], [color] * 5


# The stage ------------------------------------------------------------------------------------------------------------


class Stage:
    """Everything that stands in one sky. `sun` is the way to the sun, `sunlight` and `skylight` (from above and from
    below) are colours with their strength: ("FFF3DC", 3)."""

    def __init__(self, sun, sunlight, above, below, soft=6.0):
        import bpy

        self.bpy = bpy
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.scene = bpy.context.scene
        self.materials, self.meshes = {}, {}
        lamp = bpy.data.lights.new("sun", "SUN")
        lamp.color, lamp.energy, lamp.angle = linear(sunlight[0]), sunlight[1], math.radians(soft)
        thing = self._add("sun", lamp)
        thing.rotation_mode = "QUATERNION"
        from mathutils import Vector

        thing.rotation_quaternion = Vector(self._swap(np.asarray(sun, float))).to_track_quat("Z", "Y")
        self._light_from_all_sides(above, below)

    @staticmethod
    def _swap(p):
        p = np.asarray(p, float)
        return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)

    def _add(self, name, data):
        thing = self.bpy.data.objects.new(name, data)
        self.scene.collection.objects.link(thing)
        return thing

    def _light_from_all_sides(self, above, below):
        world = self.bpy.data.worlds.new("sky")
        self.scene.world = world
        world.use_nodes = True
        nodes, links = world.node_tree.nodes, world.node_tree.links
        nodes.clear()
        where, split = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeSeparateXYZ")
        spread, light = nodes.new("ShaderNodeValToRGB"), nodes.new("ShaderNodeBackground")
        low, high = spread.color_ramp.elements
        low.position, high.position = 0.35, 0.8
        low.color = (*(linear(below[0]) * below[1]), 1)
        high.color = (*(linear(above[0]) * above[1]), 1)
        shift = nodes.new("ShaderNodeMath")
        shift.operation = "MULTIPLY_ADD"
        shift.inputs[1].default_value = shift.inputs[2].default_value = 0.5
        links.new(where.outputs["Generated"], split.inputs[0])
        links.new(split.outputs[2], shift.inputs[0])
        links.new(shift.outputs[0], spread.inputs[0])
        links.new(spread.outputs[0], light.inputs[0])
        links.new(light.outputs[0], nodes.new("ShaderNodeOutputWorld").inputs[0])

    def material(self, color, glow=0.0):
        key = (color, glow)
        if key not in self.materials:
            material = self.bpy.data.materials.new(f"{color} {glow}")
            material.use_nodes = True
            nodes = material.node_tree.nodes
            nodes.clear()
            kind = nodes.new("ShaderNodeEmission" if glow else "ShaderNodeBsdfDiffuse")
            kind.inputs[0].default_value = (*linear(color), 1)
            if glow:
                kind.inputs[1].default_value = glow
            material.node_tree.links.new(kind.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
            self.materials[key] = material
        return self.materials[key]

    def solid(self, shape, glow=None, smooth=True):
        """Adds a shape. `glow` names colours that shine by themselves: {"FFC66B": 3}."""
        points, faces, colors = shape
        mesh = self.bpy.data.meshes.new("solid")
        mesh.from_pydata(self._swap(points).tolist(), [], faces)
        names = sorted(set(colors))
        for color in names:
            mesh.materials.append(self.material(color, (glow or {}).get(color, 0.0)))
        mesh.polygons.foreach_set("material_index", [names.index(color) for color in colors])
        mesh.polygons.foreach_set("use_smooth", [smooth and len(face) == 4 for face in faces])
        mesh.update()
        return self._add("solid", mesh)

    # Clouds -----------------------------------------------------------------------------------------------------------

    def cotton(self, kind, seed, color):
        """Cotton pressed together from balls; its flat side is at height 0. "cloud": about 2 wide, 1 high and 1 deep.
        "heap": round on the map, about 2 wide and 0.8 high."""
        key = (kind, seed, color)
        if key in self.meshes:
            return self.meshes[key]
        rng = np.random.default_rng([seed, 77])
        balls = []
        if kind == "cloud":
            count = 5
            for i in range(count):  # a row at the bottom, large in the middle
                x = (i + 0.5) / count * 2 - 1
                size = (0.44 - 0.24 * abs(x) ** 1.5) * rng.uniform(0.9, 1.15)
                balls.append((x * 0.82, size * 0.55, rng.uniform(-0.12, 0.12), size))
            for x in (rng.uniform(-0.45, -0.15), rng.uniform(0.1, 0.42)):  # two heads
                size = rng.uniform(0.3, 0.42)
                balls.append((x, 0.42 + 0.35 * size, rng.uniform(-0.1, 0.1), size))
            for _ in range(5):  # small ones in front and behind
                size = rng.uniform(0.17, 0.26)
                balls.append((rng.uniform(-0.8, 0.8), size * 0.7, rng.choice([-1, 1]) * rng.uniform(0.25, 0.38), size))
        else:
            for ring, count, size in ((0.0, 1, 0.52), (0.44, 5, 0.40), (0.78, 9, 0.25)):
                for i in range(count):
                    a = (i + rng.uniform(-0.25, 0.25)) / count * 2 * math.pi
                    r = ring * rng.uniform(0.9, 1.1)
                    ball_size = size * rng.uniform(0.8, 1.15)
                    balls.append((r * math.cos(a), ball_size * 0.45 + 0.12 * (1 - ring), r * math.sin(a), ball_size))
        shape = join(*(moved(ball(size, color, sides=24), (x, y, z)) for x, y, z, size in balls))
        thing = self.solid(shape)
        remesh = thing.modifiers.new("one piece", "REMESH")
        remesh.mode, remesh.voxel_size, remesh.use_smooth_shade = "VOXEL", 0.03, True
        soft = thing.modifiers.new("soft", "SMOOTH")
        soft.factor, soft.iterations = 0.5, 5
        mesh = self.bpy.data.meshes.new_from_object(thing.evaluated_get(self.bpy.context.evaluated_depsgraph_get()))
        self.bpy.data.objects.remove(thing)
        points = np.empty(len(mesh.vertices) * 3, np.float32)
        mesh.vertices.foreach_get("co", points)
        points = points.reshape(-1, 3)
        points[:, 2] = np.where(points[:, 2] > 0.1, points[:, 2], 0.1 + (points[:, 2] - 0.1) * 0.35)
        mesh.vertices.foreach_set("co", points.ravel())
        mesh.update()
        self.meshes[key] = mesh
        return mesh

    def cloud(self, at, width, seed, turn=0.0, color="FFFFFF", flat=1.0, deep=1.0, kind="cloud"):
        """`at` is the middle of its flat side, `turn` its turn on the map; `flat` squeezes it from above, `deep`
        from front to back."""
        thing = self._add("cloud", self.cotton(kind, seed % 7, color))
        thing.location = self._swap(at)
        thing.scale = (width / 2, width / 2 * deep, width / 2 * flat)
        thing.rotation_euler = (0, 0, math.radians(turn))

    def sea_of_clouds(
        self, depth, seed, gaps=0.35, far=1300.0, color="FFFFFF", least=62.0, growth=0.2, top=-3.0, flat=0.85
    ):
        """Heaps of cotton all around, `depth` below the eye, with wide openings except at the far end; `gaps` is the
        open share. Far ones are larger, so that no tiny pattern runs along the horizon, and flatter: they stay below
        `top` degrees."""
        rng = np.random.default_rng([seed, 5])
        waves = rng.uniform(0, 2 * np.pi, (6, 2))
        pace = rng.uniform(1.6, 3.4, 6)

        def open_here(x, z):
            spread = 1.4 * depth + 0.5 * math.hypot(x, z)
            p = np.sin((x * np.cos(waves[:, 0]) + z * np.sin(waves[:, 0])) / spread * pace + waves[:, 1])
            return 0.5 + 0.29 * p.sum() < gaps and math.hypot(x, z) < 0.68 * far

        away = 0.0
        while away < far:
            width = least + growth * away
            count = max(1, round(2 * math.pi * away / (width * 0.8)))
            for i in range(count):
                angle = (i + rng.uniform(-0.3, 0.3)) / count * 2 * math.pi
                r, wide = away + rng.uniform(-0.2, 0.2) * width, width * rng.uniform(0.8, 1.45)
                if open_here(r * math.sin(angle), r * math.cos(angle)):
                    continue
                foot = -depth + rng.uniform(-0.1, 0.1) * least
                room = (math.tan(math.radians(top)) * max(r, 1) - foot) / (0.5 * wide)
                at = (r * math.sin(angle), foot, -r * math.cos(angle))
                self.cloud(
                    at,
                    wide,
                    int(rng.integers(0, 7)),
                    rng.uniform(0, 360),
                    color,
                    max(0.15, min(flat, room)),
                    kind="heap",
                )
            away += width * 0.66

    # Land -------------------------------------------------------------------------------------------------------------

    def ridge(self, away, width, foot, crest, colors, seed, patch=60.0, bumps=26, flat=0.35):
        """A chain of round hills all around the eye, `away` studs off. `foot` is where it starts (height), `crest` how
        high the hills are (low, high) in degrees above the horizon. Its cover is sewn from patches in `colors`.
        Returns at(turn, sink): the point on the crest in that direction."""
        from scipy.spatial import cKDTree

        rng = np.random.default_rng([seed, 9])
        count, steps = 1440, 26
        angle = np.arange(count) / count * 2 * np.pi
        middle = (np.arange(bumps) + rng.uniform(-0.3, 0.3, bumps)) / bumps * 2 * np.pi
        size, wide = rng.uniform(flat, 1, bumps), rng.uniform(0.75, 1.35, bumps) * np.pi / bumps * 1.15
        off = (angle[:, None] - middle + np.pi) % (2 * np.pi) - np.pi
        height = np.sum((size * np.exp(-((off / wide) ** 2))) ** 3, 1) ** (1 / 3)
        swell = height / height.max()
        low, high = (math.tan(math.radians(c)) for c in crest)
        height = low + height * (high - low)
        top = height * away
        t = np.linspace(0, np.pi, steps)
        r = away - width * np.cos(t)[None] * (0.8 + 0.2 * swell[:, None])
        y = foot + (top[:, None] - foot) * np.sin(t)[None] ** 0.8
        points = np.stack([np.sin(angle)[:, None] * r, y, -np.cos(angle)[:, None] * r], -1).reshape(-1, 3)
        a, b = np.meshgrid(np.arange(count), np.arange(steps - 1), indexing="ij")
        ring = (a + 1) % count
        faces = np.stack([a * steps + b, ring * steps + b, ring * steps + b + 1, a * steps + b + 1], -1).reshape(-1, 4)
        center = points[faces].mean(1)
        n = int(2 * np.pi * away * 2 * width / patch**2)
        turn, out = rng.uniform(0, 2 * np.pi, n), rng.uniform(away - width, away + width, n)
        owner = cKDTree(np.stack([np.sin(turn) * out, -np.cos(turn) * out], 1)).query(center[:, [0, 2]])[1]
        picks = rng.integers(0, len(colors), n)[owner]
        self.solid((points, faces.tolist(), [colors[i] for i in picks]))

        def at(where, sink=0.0):
            i = where / 360 * count % count
            low = int(i)
            h = top[low] + (top[(low + 1) % count] - top[low]) * (i - low)
            a = math.radians(where)
            return np.array([math.sin(a) * away, h - sink, -math.cos(a) * away])

        return at

    # Light ------------------------------------------------------------------------------------------------------------

    def look(self, sides, pixels, samples):
        """{side: (light, cover, distance)}: linear colours multiplied by the cover, as float arrays."""
        from mathutils import Matrix

        scene, cycles = self.scene, self.scene.cycles
        scene.render.engine = "CYCLES"
        cycles.device, cycles.seed = "CPU", 1
        cycles.use_adaptive_sampling = False
        cycles.max_bounces = cycles.diffuse_bounces = 5
        cycles.denoiser = "OPENIMAGEDENOISE"
        cycles.pixel_filter_type, cycles.filter_width = "BLACKMAN_HARRIS", 1.5
        scene.render.threads_mode, scene.render.threads = "FIXED", THREADS
        scene.render.film_transparent = True
        scene.render.use_persistent_data = True
        spare = round(pixels * (SPARE - 1) / 2)
        whole = pixels + 2 * spare
        scene.render.resolution_x = scene.render.resolution_y = whole
        scene.render.resolution_percentage = 100
        layer = scene.view_layers[0]
        camera = self._add("eye", self.bpy.data.cameras.new("eye"))
        camera.data.angle = 2 * math.atan(whole / pixels)
        camera.data.clip_end = 1e5
        scene.camera = camera
        KEPT.mkdir(parents=True, exist_ok=True)
        picture = scene.render.image_settings
        picture.file_format, picture.color_depth, picture.color_mode = "OPEN_EXR", "32", "RGBA"
        ruler = self._ruler()
        found = {name: [] for name in sides}
        for kind, name in itertools.product(("light", "distance"), sides):
            middle, right, down = sides[name]
            layer.material_override = ruler if kind == "distance" else None
            axes = [self._swap(np.array(v, float)) for v in (right, [-c for c in down], [-c for c in middle])]
            camera.matrix_world = Matrix(
                np.block([[np.array(axes).T, np.zeros((3, 1))], [np.zeros((1, 3)), 1]]).tolist()
            )
            table = self._picture(8 if kind == "distance" else samples, whole, spare)
            if kind == "light":
                found[name] += [table[..., :3], np.clip(table[..., 3], 0, 1)]
            else:
                found[name].append(table[..., 0] / np.maximum(table[..., 3], 1e-3) * 1000)
        return found

    def _ruler(self):
        """A material that shines as brightly as it is far away."""
        ruler = self.bpy.data.materials.new("ruler")
        ruler.use_nodes = True
        nodes, links = ruler.node_tree.nodes, ruler.node_tree.links
        nodes.clear()
        shine, scale = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeMath")
        scale.operation = "MULTIPLY"
        scale.inputs[1].default_value = 0.001
        links.new(nodes.new("ShaderNodeCameraData").outputs["View Distance"], scale.inputs[0])
        links.new(scale.outputs[0], shine.inputs[1])
        links.new(shine.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
        return ruler

    def _picture(self, samples, whole, spare):
        file = KEPT / "side.exr"
        cycles = self.scene.cycles
        cycles.samples, cycles.use_denoising = samples, samples > 8
        self.scene.render.filepath = str(file)
        self.bpy.ops.render.render(write_still=True)
        image = self.bpy.data.images.load(str(file))
        table = np.empty(whole * whole * 4, np.float32)
        image.pixels.foreach_get(table)
        self.bpy.data.images.remove(image)
        file.unlink()
        cut = slice(spare, whole - spare)
        return table.reshape(whole, whole, 4)[::-1][cut, cut].copy()


def render(name, build, sides, pixels, samples):
    """The light on the stage that `build` sets up, from build/skies/ if nothing changed since."""
    code = Path(__file__).read_text() + inspect.getsource(inspect.getmodule(build)) + f"{pixels} {samples}"
    mark = hashlib.sha1(code.encode()).hexdigest()[:12]
    file = KEPT / f"{name}_{pixels}_{mark}.npz"
    if not file.exists():
        found = build().look(sides, pixels, samples)
        for old in KEPT.glob(f"{name}_{pixels}_*.npz"):
            old.unlink()
        np.savez(file, **{f"{side}_{i}": part.astype(np.float16 if i < 2 else np.float32)
                          for side, parts in found.items() for i, part in enumerate(parts)})  # fmt: skip
    with np.load(file) as kept:
        return {side: tuple(kept[f"{side}_{i}"].astype(np.float32) for i in range(3)) for side in sides}
