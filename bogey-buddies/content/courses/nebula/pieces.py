"""What several holes of the nebula share: colours, craters, glass, tunnels, neon and lines painted on the felt."""

import math

import numpy as np

from golfkit import frames, outline, surface
from golfkit.mesh import Mesh
from golfkit.parts import Paint
from golfkit.shading import shade

FELT = {"felt": ("6474DC", "7484EA")}  # lighter than usual, so that a lane is clear on a phone in the sun too
CYAN, PINK, LIME, ORANGE = "22E3FF", "FF4FD8", "B6FF4A", "FF9A3D"


def octagon(x, z, radius, sides=8):
    """Corners of an octagon whose sides are `radius` away from the middle, one side towards the tee."""
    a = 2 * math.pi * (np.arange(sides) + 0.5) / sides
    corner = radius / math.cos(math.pi / sides)
    return np.column_stack([x + np.sin(a) * corner, z - np.cos(a) * corner])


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
    h.scenery(
        name, Mesh("turf", corners, faces, np.tile(normal, (len(corners), 1)), corners[:, [0, 2]] / 8), color=tint
    )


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
    section = [
        (-SIDE, 0),
        (SIDE, 0),
        (SIDE, TALL - SLANT),
        (SIDE - SLANT, TALL),
        (SLANT - SIDE, TALL),
        (-SIDE, TALL - SLANT),
    ]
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
                sunk = corners - (0, 0.03, 0)  # where it runs into a deck, only one of the two floors may be seen
                h.scenery(
                    "tunnel_floor", Mesh(look, sunk, faces, normals, corners[:, [0, 2]] / 8), color=floor[k % 2]
                )
                under = corners - inside * 0.4
                tone = np.tile([*shade(floor[1], -0.12), 1.0], (4, 1))
                h.scenery("tunnel_under", Mesh("painted", under, faces[:, ::-1], -normals, None, tone))
            else:
                tone = np.tile([*shade("BFF6FF"), 0.22], (4, 1))
                out = corners - inside * 0.15
                h.scenery("tunnel_glass", Mesh("glass", out, faces[:, ::-1], -normals, None, tone))
            if i == 0:
                parts += _slab(sunk, inside, 0.45, Paint(floor[k % 2], "Fabric"), True)
        # The version made of parts has upright walls and a flat roof: three panes instead of five.
        square = [(-SIDE, 0), (SIDE, 0), (SIDE, TALL), (-SIDE, TALL)]
        low, high = ([points[n] + right[n] * x + (0, y, 0) for x, y in square] for n in (k, k + 1))
        for i in (1, 2, 3):
            j = (i + 1) % 4
            corners = np.array([low[i], low[j], high[j], high[i]])
            inside = np.cross(corners[1] - corners[0], corners[3] - corners[0])
            inside *= np.sign(inside @ ((a + b).mean(axis=0) / 2 - corners.mean(axis=0)))
            parts += _slab(corners, inside / np.linalg.norm(inside), 0.15, glass, False)
    h.scenery("tunnel_floor", parts=parts)
    for k, (p, r) in enumerate(zip(points, right)):
        if k and (k % hoops == 0 or k == len(points) - 1):
            r = r / np.linalg.norm(r)
            grown = [(x * 1.07, y * 1.045 - 0.08) for x, y in section]
            loop = [p + r * x + (0, y, 0) for x, y in grown[1:] + grown[:1]]
            for a, b in zip(loop, loop[1:]):
                _bar(h, "tunnel_hoop", a, b, 0.34, neon)
            _bar(
                h,
                "tunnel_foot",
                p - r * SIDE * 1.12 - (0, 0.3, 0),
                p + r * SIDE * 1.12 - (0, 0.3, 0),
                0.5,
                "C9D2F0",
                "metallic",
            )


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
    part = surface.beam_part(
        a, b, side, up, (-half, half), (-half, half), Paint(color, material), half * 0.6, half * 0.6
    )
    ends = [
        np.array([p + (side * math.cos(t) + up * math.sin(t)) * half * 1.1 for t in np.radians(range(0, 360, 60))])
        for p in (a - along * half * 0.6, b + along * half * 0.6)
    ]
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


def inlay(h, points, color, width=0.35, closed=False, up=0.05, look="neon", name="inlay"):
    """A line let into the floor through points (x, y, z): it shows the way or a shape, and the ball rolls over it. Lines
    that cross need different `up`, or they flicker."""
    points = [np.array(p, float) for p in points]
    material = "Neon" if look == "neon" else "SmoothPlastic"
    for a, b in zip(points, points[1:] + points[:1] if closed else points[1:]):
        along = (b - a) / np.linalg.norm(b - a)
        side = np.cross(along, (0, 1, 0))
        side /= np.linalg.norm(side)
        normal = np.cross(side, along)
        half = width / 2
        part = surface.beam_part(
            a, b, side, normal, (-half, half), (up - 0.2, up), Paint(color, material), half * 0.8, half * 0.8
        )
        a, b = a - along * half * 0.8 + normal * up, b + along * half * 0.8 + normal * up
        corners = np.array([a - side * half, a + side * half, b + side * half, b - side * half])
        tone = np.tile([*shade(color), 1.0], (4, 1))
        flat = Mesh(look, corners, np.array([(0, 1, 2), (0, 2, 3)]), np.tile(normal, (4, 1)), None, tone)
        h.scenery(name, flat, parts=[part])


def wide_boost(h, at, length, power):
    """Boosters are 4 wide. In a lane 6 wide this catches the balls that hug a rail as well: nobody understands why the
    arrows should not work for them."""
    base = frames.to_matrix(tuple(at))
    for side in (-2.55, 2.55):
        spot = base @ frames.to_matrix((side, -0.22, 0, 0, 0, 0))
        h.solid("Box", "Boost", frames.to_frame(spot), (1.1, 0.5, length), power=power)


def loop_boost(h, loop):
    """The same for the booster in front of a loop."""
    wide_boost(h, loop.at(loop.run_up - 4.3, lying=True), 8, loop.power)


def bar(h, a, b, thick, color, look="metallic", name="bars"):
    """A strut from a to b, for scaffolds that have to fit a hole exactly."""
    _bar(h, name, a, b, thick, color, look)


def glass_wall(h, points, tall, closed=False, neon=PINK, low=0.6, posts=True, lap=0.0, tube=0.4):
    """Panes of glass that stand on the ground points (x, y, z) and send every ball back, however high it floats: in low
    gravity a rail is not enough. They begin `low` above the points, behind the rail, and carry a neon tube; a list of
    colours gives every pane its own, None leaves the tube out where it would cross somebody's view. With `lap`
    the panes run on past their corners, which closes the hair's breadth between them where nothing else does."""
    points = [np.array(p, float) for p in points]
    middle = np.mean(points, axis=0)
    glass = Paint("9FE9FF", "Glass", 0.82)
    tubes = [neon] * len(points) if isinstance(neon, str) else neon
    for a, b, light in zip(points, points[1:] + points[:1] if closed else points[1:], tubes):
        corners = np.array([a + (0, low, 0), b + (0, low, 0), b + (0, tall, 0), a + (0, tall, 0)])
        normal = np.cross(corners[1] - corners[0], corners[3] - corners[0])
        normal /= np.linalg.norm(normal)
        if normal @ (middle - a) < 0:
            normal = -normal
        faces = np.array([(0, 1, 2), (0, 2, 3)])
        if np.cross(corners[1] - corners[0], corners[2] - corners[0]) @ normal < 0:
            faces = faces[:, ::-1]
        way = (b - a) / np.linalg.norm(b - a) * lap
        longer = corners + np.array([-way, way, way, -way])
        h.triangles(longer, faces, "Wall")
        h.triangles(longer - normal * 0.3, faces[:, ::-1], "Wall")
        tone = np.tile([*shade("BFF6FF"), 0.16], (4, 1))
        h.scenery("pane", Mesh("glass", corners, faces, np.tile(normal, (4, 1)), None, tone))
        back = Mesh("glass", corners - normal * 0.3, faces[:, ::-1], np.tile(-normal, (4, 1)), None, tone)
        flat = np.linalg.norm((b - a)[[0, 2]])
        half = (tall - low) / 2
        lift = np.array([0, (tall + low) / 2, 0])
        part = surface.beam_part(a + lift, b + lift, normal, (0, 1, 0), (-0.3, 0), (-half, half), glass)
        h.scenery("pane", back, parts=[part] if flat > 0.1 else [])
        if light:
            _bar(h, "pane_top", a + (0, tall, 0), b + (0, tall, 0), tube, light)
        if posts:
            _bar(h, "pane_post", a - normal * 0.15, a - normal * 0.15 + (0, tall, 0), 0.4, "C9D2F0", "metallic")


def plate(h, corners, colors, surface_name="Metal", name="plate", thick=0.6, material="SmoothPlastic", look="painted"):
    """A flat convex floor through corners (x, y, z); `colors` (one or two) change from corner to corner of its fan."""
    corners = np.array(corners, float)
    faces = np.array([(0, i, i + 1) for i in range(1, len(corners) - 1)])
    normal = np.cross(corners[1] - corners[0], corners[2] - corners[0])
    if normal[1] < 0:
        faces, normal = faces[:, ::-1], -normal
    normal /= np.linalg.norm(normal)
    h.triangles(corners, faces, surface_name)
    h.triangles(corners - normal * thick, faces[:, ::-1], "Wall")
    tone = np.tile([*shade(colors[0]), 1.0], (len(corners), 1))
    normals = np.tile(normal, (len(corners), 1))
    uvs = None if look == "painted" else corners[:, [0, 2]] / 8
    h.scenery(
        name,
        Mesh(look, corners, faces, normals, uvs, tone if look == "painted" else None),
        color=None if look == "painted" else colors[0],
    )
    h.scenery(
        name,
        Mesh(
            "painted",
            corners - normal * thick,
            faces[:, ::-1],
            -normals,
            None,
            np.tile([*shade(colors[0], -0.2), 1.0], (len(corners), 1)),
        ),
    )
    paint = Paint(colors[0], material)
    if len(corners) == 4:
        a, b, c, d = corners
        parts = surface.trapezoid_parts(a, b, d, c, thick, paint)
    else:
        parts = [part for f in faces for part in surface.triangle_parts(*corners[f], thick, paint)]
    h.scenery(name, parts=parts)


def beam(h, a, b, wide, tall, color, look="gloss", name="beams", solid=None):
    """A box from a to b (the middle of its underside), for kerbs, cabinets and scaffolds."""
    a, b = np.array(a, float), np.array(b, float)
    along = (b - a) / np.linalg.norm(b - a)
    side = np.cross(along, (0, 1, 0))
    side /= np.linalg.norm(side)
    up = np.cross(side, along)
    half = wide / 2
    material = {"neon": "Neon", "metallic": "Metal"}.get(look, "SmoothPlastic")
    h.scenery(name, parts=[surface.beam_part(a, b, side, up, (-half, half), (0, tall), Paint(color, material))])
    bevel = min(wide, tall) * 0.18
    outline_ = [
        (-half, 0),
        (half, 0),
        (half, tall - bevel),
        (half - bevel, tall),
        (bevel - half, tall),
        (-half, tall - bevel),
    ]
    vertices, faces, normals, tones = [], [], [], []
    for i in range(6):
        (x0, y0), (x1, y1) = outline_[i], outline_[(i + 1) % 6]
        n = side * (y1 - y0) - up * (x1 - x0)
        n /= np.linalg.norm(n)
        quad = [a + side * x0 + up * y0, a + side * x1 + up * y1, b + side * x1 + up * y1, b + side * x0 + up * y0]
        if np.cross(quad[1] - quad[0], quad[2] - quad[0]) @ n < 0:
            quad = quad[::-1]
        base = len(vertices)
        vertices += quad
        normals += [n] * 4
        faces += [(base, base + 1, base + 2), (base, base + 2, base + 3)]
        tones += [[*shade(color, 0.05 if n @ up > 0.5 else -0.05 * (n @ up < -0.5)), 1.0]] * 4
    for end, way in ((a, -along), (b, along)):
        ring_ = [end + side * x + up * y for x, y in outline_]
        base = len(vertices)
        flip = np.cross(ring_[1] - ring_[0], ring_[2] - ring_[0]) @ way < 0
        vertices += ring_
        normals += [way] * 6
        tones += [[*shade(color), 1.0]] * 6
        faces += [(base, base + i + 1, base + i) if flip else (base, base + i, base + i + 1) for i in range(1, 5)]
    h.scenery(name, Mesh(look, np.array(vertices), np.array(faces), np.array(normals), None, np.array(tones)))
    if solid:
        frame = frames.to_matrix(frames.look_along(tuple((a + b) / 2 + up * tall / 2), along))
        h.solid("Box", solid, frames.to_frame(frame), (wide, tall, float(np.linalg.norm(b - a))))


def sky(h, spots, prop="glow_star_far", colors=("D8FF8A", "FFE27A", "9FF3FF", "FFB3EC")):
    """Glow stars in the dark around the hole: (x, y, z, scale), each turned to the middle of the hole."""
    cx, cz = 0, -35
    for i, (x, y, z, scale) in enumerate(spots):
        turn = math.degrees(math.atan2(x - cx, z - cz))
        h.place(prop, (x, y, z, 0, turn, (i * 37) % 50 - 25), scale=scale, tint=colors[i % len(colors)], solid=False)


def glass_roof(h, corners, top, neon=(LIME, CYAN)):
    """Triangles of solid glass from the corners up to one point `top`, with a neon rib on every edge: a dome."""
    top = np.array(top, float)
    corners = [np.array(c, float) for c in corners]
    glass = Paint("9FE9FF", "Glass", 0.86)
    parts = []
    for i, a in enumerate(corners):
        b = corners[(i + 1) % len(corners)]
        flat = np.array([a, b, top])
        faces = np.array([(0, 1, 2)])
        normal = np.cross(b - a, top - a)
        if normal[1] < 0:
            faces, normal = faces[:, ::-1], -normal
        normal /= np.linalg.norm(normal)
        h.triangles(flat, faces, "Wall")
        h.triangles(flat - normal * 0.3, faces[:, ::-1], "Wall")
        tone = np.tile([*shade("BFF6FF"), 0.12], (3, 1))
        h.scenery("pane", Mesh("glass", flat, faces, np.tile(normal, (3, 1)), None, tone))
        parts += surface.triangle_parts(a, b, top, 0.3, glass)
        _bar(h, "pane_top", a, top, 0.4, neon[i % 2])
    h.scenery("pane", parts=parts)


def glass_lid(h, corners):
    """A flat pane of solid, almost invisible glass with four corners (x, y, z): a, b, c, d in turn, ab along cd."""
    corners = np.array(corners, float)
    normal = np.cross(corners[1] - corners[0], corners[2] - corners[0])
    faces = np.array([(0, 1, 2), (0, 2, 3)])
    if normal[1] < 0:
        faces, normal = faces[:, ::-1], -normal
    normal /= np.linalg.norm(normal)
    h.triangles(corners, faces[:, ::-1], "Wall")
    h.triangles(corners + normal * 0.3, faces, "Wall")
    tone = np.tile([*shade("BFF6FF"), 0.06], (4, 1))
    h.scenery("pane", Mesh("glass", corners, faces, np.tile(normal, (4, 1)), None, tone))
    a, b, c, d = corners
    h.scenery("pane", parts=surface.trapezoid_parts(a, b, d, c, 0.2, Paint("9FE9FF", "Glass", 0.94)))
