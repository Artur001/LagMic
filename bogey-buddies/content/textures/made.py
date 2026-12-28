"""Materials somebody made or built: boards, timber, bark, straw, walls, cloth, roofs, tin. Grain runs upwards."""

import numpy as np
from scipy.interpolate import LinearNDInterpolator
from scipy.spatial import Delaunay

from .fields import mix, ramp, rgb, smoothstep
from .ground import fibre, tone
from .material import Surface, material


def wrapped(offset, size):
    """The shortest way to something that repeats every `size`."""
    return offset - np.round(offset / size) * size


def rounded_box(dx, dy, half_x, half_y, radius):
    """Distance to the edge of a rectangle with round corners: negative inside."""
    qx, qy = np.abs(dx) - half_x + radius, np.abs(dy) - half_y + radius
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - radius


def pillow(inside, edge):
    """0 at the rim, 1 from `edge` inwards, round in between: the profile of a soft bevel."""
    t = np.clip(inside / edge, 0, 1)
    return np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1))


def pick(rng, colors, owner):
    """Gives every cell one of the colours."""
    return np.array([rgb(c) for c in colors])[rng.integers(0, len(colors), owner.max() + 1)[owner]]


@material("planks", studs=8, pixels=1024, tint=True)
def planks(t):
    """Four painted boards, 2 studs wide. The paint is worn off along the edges, each board ends once per tile."""
    rng = np.random.default_rng(101)
    wide = 2.0
    board = np.floor(t.x / wide).astype(int)
    dx = t.x - (board + 0.5) * wide
    ends = np.array([0.9, 5.1, 2.9, 7.0])
    dy = wrapped(t.y - ends[board] - t.studs / 2, t.studs)
    wobble = 0.022 * t.noise((0.8, 1.6), 102, octaves=2)
    inside = -rounded_box(dx, dy, wide / 2 - 0.035, t.studs / 2 - 0.035, 0.09) + wobble

    grain = t.noise((0.16, 3.2), 103, octaves=3, warp=(0.12 * t.noise(1.8, 104), 0.0 * t.x))
    lines = smoothstep(0.1, 0.75, np.abs(grain)) - 0.5
    brush = t.noise((0.07, 2.0), 105, octaves=2)
    lift = 0.02 * rng.uniform(-1, 1, 4)[board]
    height = 0.1 * pillow(inside, 0.17) + lift * smoothstep(0, 0.1, inside) + 0.007 * lines + 0.002 * brush

    patchy = t.noise((0.35, 1.1), 106, octaves=3)
    bare = smoothstep(0.02, -0.02, inside - 0.075 - 0.11 * np.clip(patchy, -0.55, 1))
    value = 0.865 + 0.03 * rng.uniform(-1, 1, 4)[board] + 0.012 * brush + 0.02 * lines
    color = mix(tone(value, 0.01), tone(0.975 + 0.05 * lines, 0.05), bare[..., None])
    height -= 0.008 * bare  # the paint has a thickness
    gap = smoothstep(0.035, -0.01, inside)
    color = mix(color, tone(0.36, 0.05), gap[..., None])
    color *= (1 - 0.5 * t.hollows(height, 0.16))[..., None]

    rough = 0.55 + 0.25 * bare + 0.05 * brush
    for i, end in enumerate(ends):
        for side in (-1, 1):
            for across in (-0.52, 0.52):
                spot = ((i + 0.5) * wide + across + rng.normal(0, 0.03), (end + side * 0.34) % t.studs)
                index, nx, ny = t.window(*spot, 0.2)
                away = np.hypot(nx, ny)
                head = smoothstep(0.105, 0.085, away)
                ring = np.exp(-(((away - 0.115) / 0.022) ** 2))
                height[index] += 0.035 * pillow(0.1 - away, 0.09) - 0.012 * ring
                color[index] = mix(color[index] * (1 - 0.35 * ring)[..., None], tone(0.66, -0.03), head[..., None])
                rough[index] = mix(rough[index], 0.35, head)
    return Surface(height, color, rough)


def grain_flow(t, knots, spread):
    """How far wood grain is pushed sideways around knots (x, y, radius)."""
    push, eyes = np.zeros_like(t.x), np.full_like(t.x, 9.0)
    for x, y, radius in knots:
        dx, dy = wrapped(t.x - x, t.studs), wrapped(t.y - y, t.studs) / spread
        away = np.hypot(dx, dy)
        fade = smoothstep(t.studs / 2, 0.6, away)
        push -= dx * np.minimum(radius**2 / np.maximum(away, 1e-3) ** 2, 1.0) * fade
        eyes = np.minimum(eyes, away / radius)
    return push, eyes


@material("timber", studs=6, pixels=1024)
def timber(t):
    """Warm raw wood: bold, calm grain that flows around a few knots."""
    knots = [(1.45, 4.3, 0.3), (4.5, 1.2, 0.2), (3.2, 5.6, 0.1)]
    push, eyes = grain_flow(t, knots, 2.1)
    sway = 0.2 * t.noise((2.2, 5.0), 111, octaves=2)
    flow = t.x + push + sway
    # Growth rings: slowly darker, then a sharp step back to light. Uneven spacing keeps it alive.
    turn = 2 * np.pi * flow / t.studs
    rings = flow / t.studs * 15 + 0.55 * np.sin(turn + 1.0) + 0.38 * np.sin(2 * turn + 4.0) + 0.2 * np.sin(5 * turn)
    ring = np.floor(rings).astype(int) % 15
    phase = rings - np.floor(rings)
    strength = np.random.default_rng(112).uniform(0.45, 1.0, 15)[ring]
    late = smoothstep(0.25, 0.93, phase) * smoothstep(1.0, 0.95, phase) * strength
    fine = t.noise((0.05, 1.6), 113, octaves=2, warp=(push + sway, 0 * t.x))
    broad = t.noise((1.6, 5.0), 114, octaves=2)
    dark = 0.25 + 0.46 * late + 0.05 * fine + 0.09 * broad
    height = 0.014 * (1 - late) + 0.003 * fine

    eye = smoothstep(1.12, 0.9, eyes)
    circles = 0.5 + 0.5 * np.sin(eyes * 17 + 0.8 * t.noise(0.4, 115))
    rim = np.exp(-(((eyes - 1.02) / 0.13) ** 2))
    dark = mix(dark, 0.5 + 0.17 * circles + 0.14 * (1 - np.clip(eyes, 0, 1)), eye) + 0.24 * rim
    height = mix(height, 0.03 * np.sqrt(np.clip(1.1 - eyes**2, 0, 1)) + 0.006 * circles, eye) - 0.012 * rim
    color = ramp(dark, (0.05, "E2B47C"), (0.3, "D09E66"), (0.55, "B47C48"), (0.8, "8E5C33"), (1.05, "6F4527"))
    return Surface(t.blur(height, 0.008), color, 0.68 + 0.1 * dark)


@material("bark", studs=4)
def bark(t):
    """Chunky bark: upright ridges that swell and narrow in turn, with deep clefts between, as a woodcarver cuts it."""
    rng = np.random.default_rng(121)
    ridges = 8
    wide = t.studs / ridges
    sway = 0.17 * t.noise((1.3, 1.5), 122, octaves=2)
    swing = 0.13 * np.sin(2 * np.pi * (t.y / 2 + 0.12 * t.noise(2.0, 123)))
    place = (t.x + sway) / wide
    # Cleft number i lies at i + 0.5 ridges; every other one swings the opposite way.
    near = np.floor(place).astype(int) + np.array([-1, 0, 1])[:, None, None]
    gaps = (place - near - 0.5) * wide - np.where(near % 2 == 0, swing, -swing)
    closest = np.abs(gaps).argmin(axis=0)[None]
    gap = np.take_along_axis(gaps, closest, axis=0)[0]
    owner = (np.take_along_axis(near, closest, axis=0)[0] + (gap > 0)) % ridges
    fibres = t.noise((0.1, 1.5), 124, octaves=2, warp=(sway - swing, 0 * t.x))
    inside = np.abs(gap) - 0.022 + 0.022 * fibres
    height = 0.2 * pillow(inside, 0.2) + 0.03 * fibres * smoothstep(0, 0.12, inside)
    height = t.blur(height.astype(np.float32), 0.014)
    light = 0.42 + 0.42 * pillow(inside, 0.22) + 0.11 * fibres + 0.07 * rng.uniform(-1, 1, ridges)[owner]
    light -= 0.35 * t.hollows(height, 0.15)
    color = ramp(light, (0.15, "452D1E"), (0.45, "6A472E"), (0.8, "93673F"), (1.05, "B88E60"))
    return Surface(height, color, 0.88)


@material("hay", studs=4)
def hay(t):
    """Thick golden straws, mostly upright, laid over each other."""
    rng = np.random.default_rng(131)
    height, color = np.zeros_like(t.x), np.empty((*t.x.shape, 3), np.float32)
    color[:] = rgb("8A6424")
    straws = [rgb(c) for c in ("E9C15C", "DDB04B", "F3D37C", "D19F3E", "EBC96B", "C8953A", "F7DE95")]
    for i in range(760):
        level = i / 760
        length, width = rng.uniform(0.9, 2.1), rng.uniform(0.055, 0.09)
        angle = np.pi / 2 + rng.normal(0, 0.3) + (rng.random() < 0.08) * rng.uniform(-1.0, 1.0)
        index, along, across = fibre(t, *rng.uniform(0, t.studs, 2), angle, length, width, rng.normal(0, 0.05))
        body = np.sqrt(np.clip(1 - across**2, 0, 1)) * smoothstep(0, 0.012, along) * smoothstep(1, 0.988, along)
        inside = body > 0.05
        lift = 0.2 * level + width * 1.1 * body
        height[index] = np.where(inside, lift, height[index])
        light = (0.72 + 0.3 * body) * (0.86 + 0.14 * level) * rng.uniform(0.95, 1.05)
        straw = straws[rng.integers(0, len(straws))] * light[..., None]
        color[index] = np.where(inside[..., None], straw, color[index])
    height = t.blur(height, 0.008)
    color *= (1 - 0.8 * t.hollows(height, 0.12))[..., None]
    return Surface(height, color, 0.82)


def courses(t, heights, widths, rng):
    """Rows of blocks as (centre x, centre y, half width, half height); each row fills the tile exactly."""
    blocks, bottom = [], 0.0
    for high in np.array(heights) * (t.studs / sum(heights)):
        share = rng.uniform(*widths, size=round(t.studs / np.mean(widths)))
        left = rng.uniform(0, t.studs)
        for wide in share * (t.studs / share.sum()):
            blocks.append(((left + wide / 2) % t.studs, bottom + high / 2, wide / 2, high / 2))
            left += wide
        bottom += high
    return blocks


@material("stone", studs=8)
def stone(t):
    """A wall of chunky, rounded blocks in uneven rows."""
    rng = np.random.default_rng(141)
    warp = 0.055 * t.noise(0.9, 142, octaves=2)
    height, light, inside = np.full_like(t.x, -0.02), np.zeros_like(t.x), np.full_like(t.x, -1.0)
    owner = np.zeros(t.x.shape, int)
    lumps = t.noise(1.3, 143, octaves=2)
    for i, (x, y, half_x, half_y) in enumerate(courses(t, (1.5, 1.1, 1.75, 1.25, 1.6), (1.35, 2.7), rng)):
        index, dx, dy = t.window(x, y, (half_x + 0.1, half_y + 0.1))
        radius = rng.uniform(0.24, 0.42)
        depth = -rounded_box(dx, dy, half_x - 0.055, half_y - 0.055, radius) + warp[index]
        lift = 0.3 * pillow(depth, 0.34) + rng.uniform(-0.05, 0.05) + 0.03 * lumps[index]
        lift = lift + rng.normal(0, 0.035) * dx / half_x + rng.normal(0, 0.035) * dy / half_y
        mine = depth > inside[index]
        inside[index] = np.where(mine, depth, inside[index])
        height[index] = np.where(mine & (depth > 0), np.maximum(lift, 0), height[index])
        light[index] = np.where(mine, rng.uniform(-1, 1), light[index])
        owner[index] = np.where(mine, i, owner[index])
    height = t.blur(height, 0.022)
    color = pick(rng, ("CFC8BB", "C3BBAE", "D9D3C7", "BAB3A9", "CDC3B4", "C4C0BA"), owner)
    edge = smoothstep(0.02, 0.3, inside)
    color = color * (0.86 + 0.14 * edge + 0.035 * lumps + 0.03 * light)[..., None]
    color = mix(rgb("9A9084"), color, smoothstep(-0.015, 0.045, inside)[..., None])
    color *= (1 - 0.35 * t.hollows(height, 0.25))[..., None]
    return Surface(height, color, 0.86)


@material("cobble", studs=8)
def cobble(t):
    """Round cobbles set in earth."""
    rng = np.random.default_rng(151)
    spots = t.relax(t.scatter(1.0, 152, jitter=1.0), 4)
    owner, border, dx, dy = t.cells(spots, warp=(0.03 * t.noise(0.5, 153), 0.03 * t.noise(0.5, 154)))
    size = rng.uniform(0.47, 0.56, len(spots))[owner]
    inside = t.blur(np.minimum(border - 0.045, 1.15 * (size - np.hypot(dx, dy))).astype(np.float32), 0.045)
    lumps = t.noise(0.7, 155, octaves=2)
    dome = pillow(inside, 0.42)
    height = 0.26 * dome + 0.05 * rng.uniform(-1, 1, len(spots))[owner] * smoothstep(0, 0.1, inside) + 0.015 * lumps
    height = t.blur(height.astype(np.float32), 0.02)
    color = pick(rng, ("BDB4A8", "ABA298", "CEC4B5", "9F9A95", "C5B09A", "B4B2B0"), owner)
    color = color * (0.8 + 0.22 * dome + 0.03 * lumps)[..., None]
    earth = ramp(0.5 + 0.4 * t.noise(0.35, 156, octaves=2), (0.1, "594D42"), (0.9, "77685A"))
    color = mix(earth, color, smoothstep(0.0, 0.05, inside)[..., None])
    return Surface(height, color, 0.84)


@material("brick", studs=8)
def brick(t):
    """Fat toy bricks, 2 by 1 studs with the joint, every one a little different."""
    rng = np.random.default_rng(161)
    row = np.floor(t.y).astype(int)
    shift = (row % 2) * 1.0 + rng.uniform(-0.05, 0.05, 8)[row]
    column = np.floor(((t.x + shift) % t.studs) / 2).astype(int)
    owner = row * 4 + column
    dx = (t.x + shift) % 2 - 1 - rng.uniform(-0.02, 0.02, 32)[owner]
    dy = t.y - row - 0.5 - rng.uniform(-0.015, 0.015, 32)[owner]
    turn = rng.uniform(-0.018, 0.018, 32)[owner]
    dx, dy = dx + turn * dy, dy - turn * dx
    warp = 0.025 * t.noise(0.6, 162, octaves=2)
    inside = -rounded_box(dx, dy, 0.92, 0.42, 0.15) + warp
    lumps = t.noise((0.9, 0.5), 163, octaves=2)
    height = 0.12 * pillow(inside, 0.14) + smoothstep(0, 0.05, inside) * (
        0.03 * rng.uniform(-1, 1, 32)[owner] + 0.012 * lumps + 0.02 * rng.uniform(-1, 1, 32)[owner] * dx
    )
    height = t.blur(height.astype(np.float32), 0.014)
    color = pick(rng, ("C96A4B", "BE5F42", "D47A59", "C4664A", "DA8763", "B4573E"), owner)
    color = color * (0.9 + 0.1 * smoothstep(0.0, 0.2, inside) + 0.045 * lumps)[..., None]
    mortar = tone(0.86 + 0.02 * t.noise(0.4, 164, octaves=2), 0.09)
    color = mix(mortar, color, smoothstep(-0.012, 0.018, inside)[..., None])
    color *= (1 - 0.35 * t.hollows(height, 0.12))[..., None]
    return Surface(height, color, mix(0.92, 0.78, smoothstep(0, 0.03, inside)))


def folded(t, points, heights):
    """A surface folded from flat triangles between points, like paper. Returns its height and the triangle numbers."""
    copies = [(points + [i * t.studs, j * t.studs], heights) for i in (-1, 0, 1) for j in (-1, 0, 1)]
    places = np.concatenate([p for p, _ in copies])
    values = np.concatenate([h for _, h in copies])
    net = Delaunay(places)
    here = np.stack([t.x.ravel(), t.y.ravel()], axis=1)
    height = LinearNDInterpolator(net, values)(here).reshape(t.x.shape)
    corners = np.sort(net.simplices[net.find_simplex(here)] % len(points), axis=1)
    facet = np.unique(corners, axis=0, return_inverse=True)[1].reshape(t.x.shape)
    return height.astype(np.float32), facet


@material("rock", studs=12, pixels=1024)
def rock(t):
    """A toy cliff: level layers, each chiselled into flat facets, with a worn upper lip."""
    rng = np.random.default_rng(171)
    layers = np.array([1.5, 2.2, 1.15, 1.9, 1.35, 2.3, 1.6])
    layers *= t.studs / layers.sum()
    points, heights = [], []
    bottom = 0.0
    for thick in layers:
        lean = rng.uniform(-0.12, 0.12)
        for share, out, spacing in ((0.07, 0.05, 1.5), (0.3, 0.42, 1.9), (0.72, 0.62, 1.7), (0.93, 0.7, 1.4)):
            n = round(t.studs / spacing)
            x = (np.arange(n) + rng.uniform(0, 1) + rng.uniform(-0.33, 0.33, n)) * t.studs / n
            y = bottom + share * thick + rng.uniform(-0.05, 0.05, n) * thick
            points.append(np.stack([x % t.studs, y % t.studs], axis=1))
            heights.append(out + lean + rng.uniform(-0.17, 0.17, n))
        bottom += thick
    height, facet = folded(t, np.concatenate(points), np.concatenate(heights))
    sharp = t.blur(height, 0.03)
    height = t.blur(height, 0.05) + 0.02 * t.noise(0.9, 172, octaves=3)

    sway = 0.12 * t.noise(3.0, 173, octaves=2)
    edges = np.concatenate([[0], np.cumsum(layers)])
    level = (t.y + sway) % t.studs
    layer = np.clip(np.searchsorted(edges, level, side="right") - 1, 0, len(layers) - 1)
    tones = np.array([rgb(c) for c in ("B5A08B", "C4B29C", "A18D7A", "BBA58E", "AC9782", "C9B8A4", "A8947F")])
    color = tones[layer]
    ridge = np.clip((sharp - t.blur(sharp, 0.16)) / 0.09, -1, 1)
    light = (
        1
        + 0.05 * rng.uniform(-1, 1, facet.max() + 1)[facet]
        + 0.12 * np.clip(ridge, 0, 1)
        + 0.16 * np.clip(ridge, -1, 0)
    )
    light = light + 0.025 * t.noise(1.4, 174, octaves=3) + 0.16 * (height - 0.45)
    color = np.stack([t.blur(color[..., i], 0.03) for i in range(3)], axis=-1) * light[..., None]
    return Surface(height, color, 0.9)


@material("fabric", studs=4, tint=True)
def fabric(t):
    """Canvas woven from thick, slightly uneven threads."""
    rng = np.random.default_rng(181)
    count = 24
    pitch = t.studs / count
    sway_x, sway_y = 0.018 * t.noise((0.5, 1.4), 182), 0.018 * t.noise((1.4, 0.5), 183)
    column, row = ((t.x + sway_x) / pitch) % count, ((t.y + sway_y) / pitch) % count
    i, j = np.floor(column).astype(int) % count, np.floor(row).astype(int) % count
    dx, dy = (column % 1 - 0.5) * 2, (row % 1 - 0.5) * 2
    over = np.where((i + j) % 2 == 0, 1.0, -1.0)
    thick = rng.uniform(0.86, 1.04, (2, count))
    lift = 0.30 * pitch
    warp = lift * (over * np.cos(np.pi * dy / 2) + 1.1 * np.sqrt(np.clip(1 - (dx / thick[0][i]) ** 2, 0, 1)))
    weft = lift * (-over * np.cos(np.pi * dx / 2) + 1.1 * np.sqrt(np.clip(1 - (dy / thick[1][j]) ** 2, 0, 1)))
    height = np.maximum(warp, weft).astype(np.float32)
    shade = rng.uniform(-1, 1, (2, count))
    value = np.where(warp > weft, shade[0][i], shade[1][j]) * 0.022
    height = t.blur(height, 0.007)
    low, high = np.percentile(height, (2, 98))
    value = 0.74 + 0.2 * np.clip((height - low) / (high - low), 0, 1) + value + 0.015 * t.noise(1.3, 184, octaves=2)
    return Surface(height, tone(value, 0.025), 0.93)


@material("shingles", studs=6, tint=True)
def shingles(t):
    """Rows of round wooden scales, tips down. Each row lies on the one below."""
    columns, rows = 6, 8
    wide, high = t.studs / columns, t.studs / rows
    height, value, warm = np.zeros_like(t.x), np.full_like(t.x, 0.5), np.zeros_like(t.x)
    grain = t.noise((0.09, 0.9), 192, octaves=2)
    for row in range(rows):
        for column in range(columns):
            rng = np.random.default_rng([191, row, column])
            x = (column + 0.5 * (row % 2) + 0.5) * wide + rng.normal(0, 0.012)
            index, dx, dy = t.window(x, (row + 1) * high, (wide * 0.6, high * 1.2))
            up = dy + high - rng.normal(0, 0.03)  # above the tip
            half = wide / 2 - 0.028
            inside = np.where(up < half, half - np.hypot(dx, up - half), half - np.abs(dx))
            # Thick at the tip and thin at the top, so the next row always wins where it covers this one.
            lift = 0.19 - 0.125 * up / high + 0.05 * (pillow(inside, 0.09) - 1) + rng.normal(0, 0.006)
            on_top = (inside > 0) & (lift > height[index])
            height[index] = np.where(on_top, lift + 0.006 * grain[index], height[index])
            light = 0.92 + rng.uniform(-0.05, 0.04) - 0.17 * smoothstep(0.5 * high, 1.1 * high, up)
            light = light + 0.03 * smoothstep(0.12, 0.03, inside) + 0.02 * grain[index]
            value[index] = np.where(on_top, light, value[index])
            warm[index] = np.where(on_top, rng.uniform(-0.03, 0.05), warm[index])
    height = t.blur(height, 0.008)
    value = value * (1 - 0.75 * t.hollows(height, 0.12))
    return Surface(height, tone(value, warm), 0.72)


@material("panels", studs=8, tint=True)
def panels(t):
    """Painted tin plates of a toy space ship, with rivets, two vents and a round hatch. Only partly metallic, because
    pure metal looks black under a dark sky."""
    rng = np.random.default_rng(201)
    plates = ((0, 0, 3, 2), (3, 0, 2, 3), (5, 0, 3, 2), (0, 2, 2, 3), (2, 2, 1, 1), (5, 2, 3, 3), (2, 3, 3, 2),
              (0, 5, 4, 3), (4, 5, 2, 3), (6, 5, 2, 1), (6, 6, 2, 2))  # fmt: skip
    height, value = np.zeros_like(t.x), np.full_like(t.x, 0.42)
    metal, rough = np.full_like(t.x, 0.2), np.full_like(t.x, 0.7)
    smudge = t.noise(1.6, 202, octaves=2)
    for x, y, wide, high in plates:
        index, dx, dy = t.window(x + wide / 2, y + high / 2, (wide / 2, high / 2))
        inside = -rounded_box(dx, dy, wide / 2 - 0.035, high / 2 - 0.035, 0.2)
        body = smoothstep(-0.01, 0.02, inside)
        lift = 0.07 * pillow(inside, 0.1) + 0.035 * np.cos(np.pi * dx / wide) * np.cos(np.pi * dy / high)
        height[index] = np.where(inside > 0, lift + rng.uniform(-0.012, 0.012), height[index])
        shine = 0.9 + rng.uniform(-0.035, 0.035) + 0.05 * np.exp(-(((inside - 0.05) / 0.035) ** 2))
        value[index] = mix(value[index], shine, body)
        metal[index] = mix(metal[index], 0.35, body)
        rough[index] = mix(rough[index], 0.36 + 0.05 * smudge[index], body)
        for px, py in rivets(wide, high):
            place = t.window((x + wide / 2 + px) % t.studs, (y + high / 2 + py) % t.studs, 0.16)
            stud(place, height, value, metal, rough)
    for x, y in ((6.5, 3.62), (6.5, 3.2), (6.5, 2.78 + 1.26)):
        index, dx, dy = t.window(x, y, (1.0, 0.3))
        slot = -rounded_box(dx, dy, 0.78, 0.13, 0.13)
        height[index] += 0.05 * np.exp(-((slot / 0.045) ** 2)) - 0.09 * smoothstep(0, 0.06, slot)
        value[index] *= 1 - 0.62 * smoothstep(0.0, 0.05, slot) + 0.04 * np.exp(-(((slot + 0.03) / 0.03) ** 2))
    index, dx, dy = t.window(2.0, 6.5, 1.1)
    away = np.hypot(dx, dy)
    height[index] += 0.06 * np.exp(-(((away - 0.86) / 0.1) ** 4)) + 0.05 * pillow(0.62 - away, 0.3)
    value[index] *= 1 - 0.3 * np.exp(-(((away - 0.68) / 0.03) ** 2)) - 0.22 * np.exp(-(((away - 1.0) / 0.03) ** 2))
    for i in range(6):
        turn = np.pi * (i + 0.5) / 3
        stud(t.window(2 + 0.86 * np.cos(turn), 6.5 + 0.86 * np.sin(turn), 0.16), height, value, metal, rough)
    height = t.blur(height, 0.01)
    value = value * (1 - 0.4 * t.hollows(height, 0.1)) + 0.012 * smudge
    return Surface(height, tone(value, -0.02), rough, metal=metal)


def rivets(wide, high):
    """Places for rivets along the edge of a plate, from its centre."""
    x, y = wide / 2 - 0.24, high / 2 - 0.24
    across = np.linspace(-x, x, max(2, round(wide / 0.95) + 1))
    up = np.linspace(-y, y, max(2, round(high / 0.95) + 1))[1:-1]
    return [(a, s * y) for a in across for s in (-1, 1)] + [(s * x, b) for b in up for s in (-1, 1)]


def stud(place, height, value, metal, rough):
    """One domed rivet."""
    index, dx, dy = place
    away = np.hypot(dx, dy)
    head = smoothstep(0.085, 0.07, away)
    ring = np.exp(-(((away - 0.098) / 0.02) ** 2))
    height[index] += 0.05 * pillow(0.08 - away, 0.075) - 0.014 * ring
    value[index] = mix(value[index] * (1 - 0.3 * ring), 0.97, head)
    metal[index] = mix(metal[index], 0.8, head)
    rough[index] = mix(rough[index], 0.28, head)


@material("tiles", studs=8, tint=True)
def tiles(t):
    """Glazed floor tiles, 2 studs wide, laid by hand: each leans a tiny bit differently and so catches the light."""
    rng = np.random.default_rng(211)
    column, row = np.floor(t.x / 2).astype(int), np.floor(t.y / 2).astype(int)
    owner = row * 4 + column
    dx, dy = t.x - 2 * column - 1, t.y - 2 * row - 1
    inside = -rounded_box(dx, dy, 0.945, 0.945, 0.16) + 0.012 * t.noise(0.8, 212, octaves=2)
    lean = rng.normal(0, 0.012, (2, 16))
    body = smoothstep(0.0, 0.04, inside)
    glaze = t.noise(1.4, 213, octaves=2)
    height = 0.075 * pillow(inside, 0.13) + body * (lean[0][owner] * dx + lean[1][owner] * dy + 0.006 * glaze)
    height = t.blur(height.astype(np.float32), 0.012)
    pooled = np.exp(-(((inside - 0.12) / 0.08) ** 2))
    value = 0.91 + rng.uniform(-0.035, 0.03, 16)[owner] + 0.02 * glaze - 0.05 * pooled
    joint = 0.62 + 0.02 * t.noise(0.3, 214, octaves=2)
    value = mix(joint, value, body)
    return Surface(height, tone(value, 0.015), mix(0.85, 0.14 + 0.03 * glaze, body))


@material("metal", studs=4, tint=True)
def metal(t):
    """Brushed tin with a few soft dents. A little diffuse light is kept, or it would look black under a night sky."""
    streaks = 0.6 * t.noise((3.0, 0.045), 221, octaves=2) + 0.4 * t.noise((1.2, 0.02), 222, octaves=2)
    dents = t.noise(1.7, 223, octaves=2)
    height = 0.02 * dents + 0.0009 * streaks
    value = 0.92 + 0.022 * streaks + 0.015 * dents
    return Surface(height, tone(value, 0.01), 0.36 + 0.07 * streaks, metal=0.8)
