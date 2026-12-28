"""What several holes of the nebula share: the colours of their felt, and craters."""

import math

import numpy as np

from golfkit import outline, surface
from golfkit.mesh import Mesh
from golfkit.parts import Paint
from golfkit.shading import shade

FELT = {"felt": ("6474DC", "7484EA")}  # lighter than usual, so that a lane is clear on a phone in the sun too
CYAN, PINK, LIME, ORANGE = "22E3FF", "FF4FD8", "B6FF4A", "FF9A3D"


def octagon(x, z, radius, sides=8):
    """Corners of an octagon whose sides are `radius` away from the middle, one side towards the tee."""
    a = 2 * math.pi * (np.arange(sides) + 0.5) / sides
    return np.column_stack([x + np.sin(a) * radius, z - np.cos(a) * radius] / np.cos(math.pi / sides))


def crater(h, deck, x, z, rings, floor=True, colors=("7484EA", "6474DC", "8F78E8"), name="crater"):
    """A hollow of eight flat sides in a deck, every side one plate. A round bowl needs hundreds of plain parts; this one
    about fifty. `rings` are (radius, height) from the rim inwards, `colors` those of the rings and the ground.
    With floor=False the ground is left open, for a deck of its own there (the one with the cup)."""
    rim = octagon(x, z, rings[0][0])
    deck.cut(outline.polygon(rim))
    deck.open(outline.polygon(octagon(x, z, rings[0][0] + 0.6)))
    crater_wall(h, x, z, rings, colors, name)
    loops, parts = [np.insert(octagon(x, z, r), 1, y, axis=1) for r, y in rings], []
    if floor:
        ground, y = loops[-1], rings[-1][1]
        _plate(h, name, ground, [(0, i, i + 1) for i in range(1, 7)], colors[2], 0)
        shape = outline.polygon(octagon(x, z, rings[-1][0]))
        parts += surface.plate_parts(shape, 0.0, lambda p: np.full(len(p), y), 0.45, Paint(colors[2], "Fabric"))
    h.scenery(name, parts=parts)


def crater_wall(h, x, z, rings, colors=("7484EA", "6474DC"), name="crater"):
    """The slopes of a crater around a deck: eight flat sides for each ring, `rings` are (radius, height) from the rim in."""
    parts = []
    loops = [np.insert(octagon(x, z, r), 1, y, axis=1) for r, y in rings]
    for k, (outer, inner) in enumerate(zip(loops, loops[1:])):
        for i in range(8):
            j = (i + 1) % 8
            a, b, c, d = outer[i], outer[j], inner[j], inner[i]
            _plate(h, name, [a, b, c, d], [(0, 1, 2), (0, 2, 3)], colors[k % 2], i % 2)
            if rings[k][0] - rings[k + 1][0] > 1:
                paint = Paint(shade_hex(colors[k % 2], 0.03 if i % 2 else -0.03), "Fabric")
                parts += surface.trapezoid_parts(a, b, d, c, 0.45, paint)
    h.scenery(name, parts=parts)


def shade_hex(color, light):
    return "".join(f"{round(255 * float(np.clip(v, 0, 1))):02X}" for v in shade(color, light)[:3])


def _plate(h, name, corners, faces, color, dark):
    corners = np.array(corners, float)
    faces = np.array(faces)
    a, b, c = corners[faces[0]]
    normal = np.cross(b - a, c - a)
    if normal[1] < 0:
        faces, normal = faces[:, ::-1], -normal
    normal /= np.linalg.norm(normal)
    h.triangles(corners, faces, "Turf")
    tint = shade_hex(color, -0.03 if dark else 0.03)
    h.scenery(name, Mesh("turf", corners, faces, np.tile(normal, (len(corners), 1)), corners[:, [0, 2]] / 8), color=tint)


# A glass tunnel for balls -----------------------------------------------------------------------------------------------

SIDE, TALL, SLANT = 2.35, 3.5, 1.2  # half the width inside, the height, and the size of the slanted upper corners


def tunnel(h, points, floor=FELT["felt"], neon=CYAN, hoops=1, solid_floor="Metal"):
    """A closed tunnel with a painted floor and glass around it, straight from point to point (x, y, z) of its floor.
    Six plates for each stretch, so that the ball inside is seen from everywhere. Joins lanes that are 5 wide."""
    points = np.array(points, float)
    steps = np.diff(points[:, [0, 2]], axis=0)
    ways = steps / np.linalg.norm(steps, axis=1)[:, None]
    ways = np.vstack([ways[:1], ways, ways[-1:]])
    # Across the tunnel at every corner: halfway between both directions, longer so that the width stays the same.
    middle = ways[:-1] + ways[1:]
    middle /= np.linalg.norm(middle, axis=1)[:, None]
    right = np.column_stack([-middle[:, 1], np.zeros(len(middle)), middle[:, 0]])
    right /= np.einsum("ij,ij->i", middle, ways[1:])[:, None]
    section = [(-SIDE, 0), (SIDE, 0), (SIDE, TALL - SLANT), (SIDE - SLANT, TALL), (SLANT - SIDE, TALL), (-SIDE, TALL - SLANT)]
    rings = np.array([[p + r * x + (0, y, 0) for x, y in section] for p, r in zip(points, right)])
    glass = Paint("9FE9FF", "Glass", 0.72)
    parts = []
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        for i in range(6):
            j = (i + 1) % 6
            corners = np.array([a[i], a[j], b[j], b[i]])
            inside = np.cross(corners[1] - corners[0], corners[3] - corners[0])
            inside *= np.sign(inside @ ((a + b).mean(axis=0) / 2 - corners.mean(axis=0)))
            inside /= np.linalg.norm(inside)
            faces = np.array([(0, 1, 2), (0, 2, 3)])
            if np.cross(corners[1] - corners[0], corners[2] - corners[0]) @ inside < 0:
                faces = faces[:, ::-1]
            h.triangles(corners, faces, solid_floor if i == 0 else "Wall")
            normals = np.tile(inside, (4, 1))
            if i == 0:
                look = "turf"
                h.scenery("tunnel_floor", Mesh(look, corners, faces, normals, corners[:, [0, 2]] / 8), color=floor[k % 2])
                under = corners - inside * 0.4
                tone = np.tile([*shade(floor[1], -0.12), 1.0], (4, 1))
                h.scenery("tunnel_under", Mesh("painted", under, faces[:, ::-1], -normals, None, tone))
            else:
                tone = np.tile([*shade("BFF6FF"), 0.22], (4, 1))
                out = corners - inside * 0.15
                h.scenery("tunnel_glass", Mesh("glass", out, faces[:, ::-1], -normals, None, tone))
            thick, paint = (0.45, Paint(floor[k % 2], "Fabric")) if i == 0 else (0.15, glass)
            parts += _slab(corners, inside, thick, paint, i == 0)
    h.scenery("tunnel_floor", parts=parts)
    for k, (p, r) in enumerate(zip(points, right)):
        if k and (k % hoops == 0 or k == len(points) - 1):
            r = r / np.linalg.norm(r)
            grown = [(x * 1.07, y * 1.045 - 0.08) for x, y in section]
            loop = [p + r * x + (0, y, 0) for x, y in grown[1:] + grown[:1]]
            for a, b in zip(loop, loop[1:]):
                _bar(h, "tunnel_hoop", a, b, 0.34, neon)
            _bar(h, "tunnel_foot", p - r * SIDE * 1.12 - (0, 0.3, 0), p + r * SIDE * 1.12 - (0, 0.3, 0), 0.5, "C9D2F0", "metallic")


def _slab(corners, up, thick, paint, exact):
    """Parts for a plate of a tunnel: cut to size for the floor, one block a little too long for the glass."""
    a, b, c, d = corners
    if exact:
        return surface.trapezoid_parts(a, d, b, c, thick, paint)
    half = np.linalg.norm(b - a) / 2
    more = abs(np.linalg.norm(c - b) - np.linalg.norm(d - a)) / 4
    return [surface.beam_part((a + b) / 2, (d + c) / 2, b - a, up, (-half, half), (-thick, 0), paint, more, more)]


def _bar(h, name, a, b, thick, color, look="neon"):
    """A straight bar from a to b, square with soft edges."""
    a, b = np.array(a, float), np.array(b, float)
    along = (b - a) / np.linalg.norm(b - a)
    side = np.cross(along, (0, 1, 0) if abs(along[1]) < 0.9 else (1, 0, 0))
    side /= np.linalg.norm(side)
    up = np.cross(side, along)
    half = thick / 2
    material = {"neon": "Neon", "metallic": "Metal"}.get(look, "SmoothPlastic")
    part = surface.beam_part(a, b, side, up, (-half, half), (-half, half), Paint(color, material), half * 0.6, half * 0.6)
    ends = [np.array([p + (side * math.cos(t) + up * math.sin(t)) * half * 1.1 for t in np.radians(range(0, 360, 60))])
            for p in (a - along * half * 0.6, b + along * half * 0.6)]
    vertices, faces, normals = [], [], []
    for i in range(6):
        t = math.radians(60 * i + 30)
        n = side * math.cos(t) + up * math.sin(t)
        quad = [ends[0][i], ends[0][(i + 1) % 6], ends[1][(i + 1) % 6], ends[1][i]]
        if np.cross(quad[1] - quad[0], quad[2] - quad[0]) @ n < 0:
            quad = quad[::-1]
        base = len(vertices)
        vertices += quad
        normals += [n] * 4
        faces += [(base, base + 1, base + 2), (base, base + 2, base + 3)]
    tone = np.tile([*shade(color), 1.0], (len(vertices), 1))
    h.scenery(name, Mesh(look, np.array(vertices), np.array(faces), np.array(normals), None, tone), parts=[part])


def neon_line(h, points, color, thick=0.3, closed=False, name="neon"):
    """A glowing tube through points in space."""
    points = [np.array(p, float) for p in points]
    for a, b in zip(points, points[1:] + points[:1] if closed else points[1:]):
        _bar(h, name, a, b, thick, color)


def bar(h, a, b, thick, color, look="metallic", name="bars"):
    """A strut from a to b, for scaffolds that have to fit a hole exactly."""
    _bar(h, name, a, b, thick, color, look)


def glass_wall(h, points, tall, closed=False, neon=PINK, low=0.6, posts=True):
    """Panes of glass that stand on the ground points (x, y, z) and send every ball back, however high it floats: in low
    gravity a rail is not enough. They begin `low` above the points, behind the rail, and carry a neon tube."""
    points = [np.array(p, float) for p in points]
    middle = np.mean(points, axis=0)
    glass = Paint("9FE9FF", "Glass", 0.82)
    for a, b in zip(points, points[1:] + points[:1] if closed else points[1:]):
        corners = np.array([a + (0, low, 0), b + (0, low, 0), b + (0, tall, 0), a + (0, tall, 0)])
        normal = np.cross(corners[1] - corners[0], corners[3] - corners[0])
        normal /= np.linalg.norm(normal)
        if normal @ (middle - a) < 0:
            normal = -normal
        faces = np.array([(0, 1, 2), (0, 2, 3)])
        if np.cross(corners[1] - corners[0], corners[2] - corners[0]) @ normal < 0:
            faces = faces[:, ::-1]
        h.triangles(corners, faces, "Wall")
        h.triangles(corners - normal * 0.3, faces[:, ::-1], "Wall")
        tone = np.tile([*shade("BFF6FF"), 0.16], (4, 1))
        h.scenery("pane", Mesh("glass", corners, faces, np.tile(normal, (4, 1)), None, tone))
        back = Mesh("glass", corners - normal * 0.3, faces[:, ::-1], np.tile(-normal, (4, 1)), None, tone)
        flat = np.linalg.norm((b - a)[[0, 2]])
        half = (tall - low) / 2
        lift = np.array([0, (tall + low) / 2, 0])
        part = surface.beam_part(a + lift, b + lift, normal, (0, 1, 0), (-0.3, 0), (-half, half), glass)
        h.scenery("pane", back, parts=[part] if flat > 0.1 else [])
        _bar(h, "pane_top", a + (0, tall, 0), b + (0, tall, 0), 0.4, neon)
        if posts:
            _bar(h, "pane_post", a - normal * 0.15, a - normal * 0.15 + (0, tall, 0), 0.4, "C9D2F0", "metallic")


def ring(x, z, radius, y, first, last, count):
    """Points on a circle for glass_wall(): angles from the way ahead (-Z), positive to the right."""
    turns = np.radians(np.linspace(first, last, count + 1))
    return [(x + radius * math.sin(a), y, z - radius * math.cos(a)) for a in turns]
