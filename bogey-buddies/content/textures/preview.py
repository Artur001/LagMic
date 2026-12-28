"""Shows materials on a ball, a bevelled box and a 40 x 40 stud floor in the same soft daylight, rendered with Cycles.

    python -m textures.preview turf planks --out ../build/textures

Left picture: close up. Right picture: the whole floor from the usual camera height, to spot seams and repetition.
Tintable materials get a typical tint, `--tint FFFFFF` shows them as they are.
"""

import argparse
import json
import math
from pathlib import Path

import bpy  # first: it makes bmesh available
import bmesh  # isort: skip

from .fields import rgb
from .material import ASSETS

TINTS = {
    "turf": "63B24B",
    "rough": "4E9A3B",
    "planks": "F4EBD9",
    "fabric": "FF6B5A",
    "shingles": "E4572E",
    "panels": "C9D2F0",
    "tiles": "2E8296",
    "metal": "D9DDE6",
}
EXPOSURE = 0.0


def linear(hex_color):
    return tuple(float(c) ** 2.2 for c in rgb(hex_color))


def new_object(name, mesh, location=(0, 0, 0)):
    thing = bpy.data.objects.new(name, mesh)
    thing.location = location
    bpy.context.collection.objects.link(thing)
    return thing


def box_mesh(size, bevel, studs):
    """A rounded box whose texture is projected along the main direction of each face, as props do it."""
    shape = bmesh.new()
    bmesh.ops.create_cube(shape, size=size)
    bmesh.ops.bevel(shape, geom=shape.edges[:], offset=bevel, segments=6, profile=0.5, affect="EDGES")
    uv = shape.loops.layers.uv.new()
    for face in shape.faces:
        face.smooth = True
        n = face.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        for loop in face.loops:
            x, y, z = loop.vert.co
            if axis == 2:
                u, v = x, y
            elif axis == 1:
                u, v = (x if n[1] < 0 else -x), z
            else:
                u, v = (y if n[0] > 0 else -y), z
            loop[uv].uv = (u / studs, v / studs)
    mesh = bpy.data.meshes.new("box")
    shape.to_mesh(mesh)
    return mesh


def ball_mesh(radius, studs):
    shape = bmesh.new()
    layer = shape.loops.layers.uv.new()
    bmesh.ops.create_uvsphere(shape, u_segments=96, v_segments=48, radius=radius, calc_uvs=True)
    around, high = max(1, round(2 * math.pi * radius / studs)), max(1, round(math.pi * radius / studs))
    for face in shape.faces:
        face.smooth = True
        for loop in face.loops:
            u, v = loop[layer].uv
            loop[layer].uv = (u * around, v * high)
    mesh = bpy.data.meshes.new("ball")
    shape.to_mesh(mesh)
    return mesh


def floor_mesh(size, studs):
    half = size / 2
    mesh = bpy.data.meshes.new("floor")
    corners = [(-half, -half, 0), (half, -half, 0), (half, half, 0), (-half, half, 0)]
    mesh.from_pydata(corners, [], [(0, 1, 2, 3)])
    layer = mesh.uv_layers.new()
    for i, (x, y, _) in enumerate(corners):
        layer.data[i].uv = (x / studs, y / studs)
    return mesh


def shader(name, tint, folder):
    """A Principled material with all maps that exist for this texture."""
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    nodes, links = result.node_tree.nodes, result.node_tree.links
    principled = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def picture(kind, is_color):
        for ending in ("jpg", "png"):
            path = folder / f"{name}_{kind}.{ending}"
            if path.exists():
                node = nodes.new("ShaderNodeTexImage")
                node.image = bpy.data.images.load(str(path))
                node.image.colorspace_settings.name = "sRGB" if is_color else "Non-Color"
                return node
        return None

    color = picture("color", True)
    tinted = nodes.new("ShaderNodeMix")
    tinted.data_type, tinted.blend_type = "RGBA", "MULTIPLY"
    tinted.inputs["Factor"].default_value = 1.0
    a, b = [s for s in tinted.inputs if s.type == "RGBA"]
    out = next(s for s in tinted.outputs if s.type == "RGBA")
    links.new(color.outputs["Color"], a)
    b.default_value = (*linear(tint), 1)
    links.new(out, principled.inputs["Base Color"])
    if normal := picture("normal", False):
        bump = nodes.new("ShaderNodeNormalMap")
        links.new(normal.outputs["Color"], bump.inputs["Color"])
        links.new(bump.outputs["Normal"], principled.inputs["Normal"])
    if rough := picture("rough", False):
        links.new(rough.outputs["Color"], principled.inputs["Roughness"])
    if metal := picture("metal", False):
        links.new(metal.outputs["Color"], principled.inputs["Metallic"])
    if glow := picture("emissive", False):  # as in Roblox: the mask lets the surface's own colour shine
        glowing = nodes.new("ShaderNodeMix")
        glowing.data_type, glowing.blend_type = "RGBA", "MULTIPLY"
        glowing.inputs["Factor"].default_value = 1.0
        a, b = [s for s in glowing.inputs if s.type == "RGBA"]
        links.new(color.outputs["Color"], a)
        links.new(glow.outputs["Color"], b)
        links.new(next(s for s in glowing.outputs if s.type == "RGBA"), principled.inputs["Emission Color"])
        principled.inputs["Emission Strength"].default_value = 3.0
    return result


def daylight():
    """A soft sun and a sky that is bright at the horizon; its white bands give shiny things something to reflect."""
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle, sun.color = 2.7, math.radians(6), (1.0, 0.95, 0.86)
    lamp = bpy.data.objects.new("sun", sun)
    lamp.rotation_euler = (math.radians(48), 0, math.radians(38))
    bpy.context.collection.objects.link(lamp)

    world = bpy.data.worlds.new("sky")
    bpy.context.scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    background = next(n for n in nodes if n.type == "BACKGROUND")
    where, split = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeSeparateXYZ")
    colors = nodes.new("ShaderNodeValToRGB")
    links.new(where.outputs["Generated"], split.inputs["Vector"])
    links.new(split.outputs["Z"], colors.inputs["Fac"])
    links.new(colors.outputs["Color"], background.inputs["Color"])
    stops = [(0.0, "B9C4C8"), (0.02, "F7F4EA"), (0.18, "CFE6FA"), (0.45, "8CC3F2"), (1.0, "5C9BE0")]
    while len(colors.color_ramp.elements) < len(stops):
        colors.color_ramp.elements.new(0.5)
    for element, (position, color) in zip(colors.color_ramp.elements, stops):
        element.position, element.color = position, (*linear(color), 1)
    background.inputs["Strength"].default_value = 0.6


def camera(location, target, lens):
    data = bpy.data.cameras.new("camera")
    data.lens = lens
    thing = bpy.data.objects.new("camera", data)
    thing.location = location
    direction = [t - p for t, p in zip(target, location)]
    yaw = math.atan2(direction[1], direction[0]) - math.pi / 2
    pitch = math.atan2(direction[2], math.hypot(direction[0], direction[1])) + math.pi / 2
    thing.rotation_euler = (pitch, 0, yaw)
    bpy.context.collection.objects.link(thing)
    return thing


def render(name, tint, folder, out, width, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    looks = json.loads((ASSETS / "looks.json").read_text())
    studs = looks[name]["studs"]
    paint = shader(name, tint, folder)
    things = [
        new_object("floor", floor_mesh(40, studs)),
        new_object("ball", ball_mesh(3.2, studs), (-3.9, 0, 3.2)),
        new_object("box", box_mesh(6, 0.55, studs), (4.0, 0.6, 3.0)),
    ]
    things[2].rotation_euler = (0, 0, math.radians(-28))
    for thing in things:
        thing.data.materials.append(paint)
    daylight()

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising = "CPU", samples, True
    scene.cycles.max_bounces, scene.cycles.seed = 4, 1
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.render.resolution_x, scene.render.resolution_y = width, round(width * 0.66)
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = EXPOSURE
    scene.render.image_settings.file_format = "PNG"
    views = {
        "near": camera((-1.5, -14.5, 7.2), (0.2, 0, 2.4), 32),
        "far": camera((0, -34, 19), (0, -1.5, 0), 34),
    }
    files = []
    for view, eye in views.items():
        scene.camera = eye
        path = out / f"{name}_{view}.png"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        files.append(path)
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("names", nargs="+")
    parser.add_argument("--out", type=Path, default=ASSETS.parent / "build" / "textures")
    parser.add_argument("--textures", type=Path, default=ASSETS / "textures")
    parser.add_argument("--tint")
    parser.add_argument("--width", type=int, default=640)
    parser.add_argument("--samples", type=int, default=32)
    options = parser.parse_args()
    options.out.mkdir(parents=True, exist_ok=True)
    for name in options.names:
        tint = options.tint or TINTS.get(name, "FFFFFF")
        render(name, tint, options.textures.resolve(), options.out.resolve(), options.width, options.samples)


if __name__ == "__main__":
    main()
