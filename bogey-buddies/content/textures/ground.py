"""Ground materials: felt, long felt, sand, snow, ice, cork, moon dust, lava, water.

Tintable ones are nearly white and carry only a hint of warm and cool, so that a tint looks lively.
"""

import numpy as np

from .fields import mix, ramp, rgb, smoothstep
from .material import Surface, material


def tone(value, warm=0.0):
    """Grey as a colour; `warm` shifts it a little towards yellow (positive) or blue (negative)."""
    value = np.asarray(value, np.float32)
    return np.stack([value * (1 + 0.5 * warm), value, value * (1 - warm)], axis=-1)


def fibre(t, x, y, angle, length, width, bend=0.0):
    """A bent hair starting at (x, y): (index, position along it 0..1, distance across -1..1)."""
    c, s = np.cos(angle), np.sin(angle)
    spare = abs(bend) + width
    index, dx, dy = t.window(
        x + c * length / 2, y + s * length / 2, (abs(c) * length / 2 + spare, abs(s) * length / 2 + spare)
    )
    along = (dx * c + dy * s) / length + 0.5
    across = (dy * c - dx * s - 4 * bend * along * (1 - along)) / width
    return index, along, across


@material("turf", studs=8, pixels=1024, tint=True)
def turf(t):
    """Short felt. The calmest texture of all: the ball has to stand out on it."""
    rng = np.random.default_rng(11)
    height = np.zeros_like(t.x)
    shade = np.full_like(t.x, 0.5)
    for _ in range(16000):
        length, width = rng.uniform(0.18, 0.4), rng.uniform(0.015, 0.024)
        index, along, across = fibre(
            t, *rng.uniform(0, t.studs, 2), rng.uniform(0, 2 * np.pi), length, width, rng.normal(0, 0.04)
        )
        body = 1 - across**2 - (2 * along - 1) ** 6
        lift = rng.uniform(0, 0.012) + 0.014 * np.sqrt(np.clip(body, 0, 1))
        on_top = (body > 0) & (lift > height[index])
        height[index] = np.where(on_top, lift, height[index])
        shade[index] = np.where(on_top, rng.uniform(0, 1), shade[index])
    height = t.blur(height, 0.007)
    pile = t.noise(1.2, 12, octaves=3)
    threads = 2 * np.pi * 32 / t.studs
    weave = np.sin(threads * t.x) * np.sin(threads * t.y)
    height = height + 0.018 * pile + 0.004 * weave
    value = 0.87 + 0.06 * (t.blur(shade, 0.008) - 0.5) + 0.02 * pile + 0.01 * weave
    value -= 0.12 * t.hollows(height, 0.05)
    color = tone(value, warm=0.03 * t.noise(2.0, 13, octaves=2))
    return Surface(height, color, 0.95 + 0.03 * pile)


@material("rough", studs=8, tint=True)
def rough(t):
    """Long, fluffy felt: tufts of soft fibres that lean outwards."""
    rng = np.random.default_rng(21)
    height = np.zeros_like(t.x)
    value = np.full_like(t.x, 0.74)
    warm = np.zeros_like(t.x)
    tufts = t.relax(t.scatter(0.5, 22), 2)
    layers = rng.permutation(len(tufts)) / len(tufts)
    for tuft in range(len(tufts)):
        for turn in range(30):
            angle = turn * 2.39996 + rng.normal(0, 0.4)
            length, width = rng.uniform(0.4, 0.85), rng.uniform(0.045, 0.075)
            root = tufts[tuft] + rng.normal(0, 0.05, 2)
            index, along, across = fibre(t, *root, angle, length, width, rng.normal(0, 0.09))
            reach = np.clip(along, 0, 1)
            body = 1 - (across / np.sqrt(np.clip(1.03 - reach**4, 0.03, 1))) ** 2
            inside = (body > 0) & (along > 0) & (along < 1)
            lift = 0.07 * layers[tuft] + 0.13 * np.sin(np.pi * (0.25 + 0.5 * reach)) + rng.uniform(0, 0.03)
            lift = lift + 0.035 * np.sqrt(np.clip(body, 0, 1))
            on_top = inside & (lift > height[index])
            height[index] = np.where(on_top, lift, height[index])
            light = 0.78 + 0.16 * reach + rng.normal(0, 0.025)
            value[index] = np.where(on_top, light, value[index])
            warm[index] = np.where(on_top, 0.06 * reach + rng.normal(0, 0.015), warm[index])
    height = t.blur(height, 0.014)
    value = t.blur(value, 0.01) - 0.5 * t.hollows(height, 0.12)
    return Surface(height, tone(value, warm), 0.96)


@material("sand", studs=8)
def sand(t):
    """Beach sand with soft wind ripples that fork, and calm patches between them."""
    ripple = t.moved(t.ripples(0.85, 36, turn=0.55, rounds=4), 0 * t.x, 0.35 * t.noise(3.0, 31, octaves=2))
    strength = 0.25 + 0.75 * smoothstep(-0.5, 0.45, t.noise(2.9, 33, octaves=2))
    crest = strength * (0.5 + 0.5 * ripple) ** 1.3
    dunes = t.noise(4.0, 34, octaves=2)
    grain = t.blur(np.random.default_rng(35).normal(0, 1, t.x.shape).astype(np.float32), 0.02)
    height = 0.1 * crest + 0.12 * dunes + 0.005 * grain
    light = 0.36 + 0.34 * crest + 0.13 * dunes + 0.035 * grain
    color = ramp(light, (0.1, "E4BC7C"), (0.35, "EECA8E"), (0.6, "F5D9A6"), (0.9, "FBE9C4"))
    return Surface(height, color, 0.92)


@material("snow", studs=8)
def snow(t):
    """Fresh snow like a duvet: round mounds, soft bluish dips. Tiny smooth crystals sparkle through the roughness map."""
    rng = np.random.default_rng(41)
    # A smooth union of domes: the exponent decides how soft the dips between them are.
    total = np.zeros_like(t.x)
    for x, y in t.relax(t.scatter(2.7, 42, jitter=1.0), 1):
        reach, lift = rng.uniform(2.3, 3.6), rng.uniform(-0.06, 0.12)
        dx, dy = t.x - x, t.y - y
        dx, dy = dx - np.round(dx / t.studs) * t.studs, dy - np.round(dy / t.studs) * t.studs
        total += np.exp(12 * (lift - 1.1 * (dx**2 + dy**2) / reach**2))
    height = np.log(total) / 12 + 0.05 * t.noise(1.5, 43, octaves=2)
    dip = smoothstep(0.0, 0.24, t.blur(height, 0.8) - height)
    color = ramp(dip + 0.06 * t.noise(3.0, 44), (0.0, "FCFDFF"), (0.4, "F0F6FF"), (1.0, "D2E4F8"))
    rough = np.full_like(t.x, 0.82)
    for x, y in rng.uniform(0, t.studs, (70, 2)):
        index, dx, dy = t.window(x, y, 0.05)
        rough[index] = np.where(np.abs(dx) + np.abs(dy) < rng.uniform(0.025, 0.05), 0.12, rough[index])
    return Surface(height, color, rough)


@material("ice", studs=8)
def ice(t):
    """Clear lake ice: faint plates, white cracks that run out, little bubbles caught below."""
    rng = np.random.default_rng(51)
    depth = t.noise(3.4, 52, octaves=3)
    warp = (0.32 * t.noise(1.5, 53, octaves=2), 0.32 * t.noise(1.5, 54, octaves=2))
    plates = t.relax(t.scatter(2.7, 55), 1)
    owner, border, _, _ = t.cells(plates, warp=warp)
    light = 0.5 + 0.2 * depth + 0.09 * t.blur(rng.uniform(-1, 1, len(plates))[owner].astype(np.float32), 0.1)
    visible = smoothstep(-0.35, 0.3, t.noise(1.9, 56))
    crack = (1 - smoothstep(0.012, 0.04, border)) * visible
    haze = np.exp(-border / 0.16) * visible
    _, fine, _, _ = t.cells(t.scatter(1.25, 57), warp=(1.6 * warp[1], 1.6 * warp[0]))
    hair = (1 - smoothstep(0.006, 0.022, fine)) * smoothstep(0.15, 0.6, t.noise(1.6, 58))
    bubbles = np.zeros_like(t.x)
    for cluster in t.scatter(2.7, 59):
        for _ in range(rng.integers(4, 9)):
            x, y = cluster + rng.normal(0, 0.42, 2)
            radius = rng.uniform(0.035, 0.13)
            index, dx, dy = t.window(x % t.studs, y % t.studs, radius * 1.3)
            away = np.hypot(dx, dy) / radius
            drop = 0.35 * (1 - smoothstep(0.85, 1.0, away)) + 0.65 * np.exp(-(((away - 0.84) / 0.13) ** 2))
            bubbles[index] = np.maximum(bubbles[index], drop)
    color = ramp(light, (0.1, "74BFE8"), (0.4, "93D3F2"), (0.65, "ADE1F8"), (0.95, "D2F1FD"))
    white = np.clip(0.28 * haze + 0.85 * crack + 0.6 * hair + 0.5 * bubbles, 0, 1)[..., None]
    color = mix(color, rgb("F6FDFF"), white)
    height = 0.03 * t.noise(2.4, 60) - 0.012 * t.blur(crack, 0.02) - 0.004 * t.blur(hair, 0.015)
    return Surface(height, color, 0.07 + 0.3 * crack + 0.16 * hair + 0.05 * haze)


@material("dirt", studs=8)
def dirt(t):
    """The body of an island: pressed cork, like a model railway, with soft layers and a few round pebbles."""
    rng = np.random.default_rng(61)
    warp = (0.07 * t.noise(0.3, 63, octaves=2), 0.07 * t.noise(0.3, 64, octaves=2))
    grains = t.scatter(0.36, 65, jitter=1.3)
    owner, border, _, _ = t.cells(grains, warp=warp)
    palette = np.array([rgb(c) for c in ("C28D59", "BB8652", "C99561", "B78150", "CD9B67", "C28D59", "AC7647")])
    color = palette[rng.integers(0, len(palette), len(grains))[owner]]
    edge = 1 - smoothstep(0.0, 0.06, border)
    height = 0.034 * np.sqrt(np.clip(border / 0.15, 0, 1)) + 0.016 * rng.uniform(-1, 1, len(grains))[owner]
    height = t.blur(height.astype(np.float32), 0.03)
    # Wavy layers of uneven thickness, each a little lighter or darker than its neighbours.
    edges = np.array([0.0, 2.1, 3.0, 5.3, 6.4, 8.0])
    tones = np.array([1.06, 0.94, 1.02, 0.92, 1.0])
    level = (t.y + 0.34 * t.noise(3.2, 62, octaves=2)) % t.studs
    layer = np.searchsorted(edges, level, side="right") - 1
    above = level - edges[layer]
    layers = mix(tones[(layer - 1) % 5], tones[layer % 5], smoothstep(0.0, 0.2, above))
    seam = np.exp(-(((above - 0.1) / 0.075) ** 2))
    color = color * (layers * (1 - 0.1 * seam) * (1 - 0.09 * edge))[..., None]
    height = height + 0.05 * t.blur(layers.astype(np.float32), 0.05) - 0.03 * seam
    stones = [rgb(c) for c in ("CFC3B0", "BDB09E", "DCD2C0", "B0A395")]
    for x, y in t.scatter(2.7, 66):
        radius, squash, turn = rng.uniform(0.18, 0.36), rng.uniform(0.65, 0.95), rng.uniform(0, np.pi)
        index, dx, dy = t.window(x, y, radius * 1.5)
        c, s = np.cos(turn), np.sin(turn)
        away = np.hypot(dx * c + dy * s, (dy * c - dx * s) / squash) / radius
        away = away * (1 + 0.06 * np.sin(3 * np.arctan2(dy, dx) + turn))
        body = 1 - smoothstep(0.93, 1.0, away)
        rim = np.exp(-(((away - 1.05) / 0.12) ** 2))
        height[index] += 0.55 * radius * np.sqrt(np.clip(1 - away**2, 0, 1)) - 0.04 * rim
        stone = stones[rng.integers(0, 4)] * (1.04 - 0.14 * away**2)[..., None]
        color[index] = mix(color[index] * (1 - 0.3 * rim)[..., None], stone, body[..., None])
    return Surface(height, color, 0.9)


@material("moon", studs=12)
def moon(t):
    """Soft moon dust with round toy craters in several sizes."""
    rng = np.random.default_rng(73)
    dust = t.noise(3.5, 72, octaves=3)
    height, light = 0.12 * dust, 0.55 + 0.1 * dust
    spots = []
    for radius in [1.25, 1.0, 0.85] + [0.6] * 5 + [0.38] * 9 + [0.2] * 16:
        for _ in range(200):
            spot = rng.uniform(0, t.studs, 2)
            gaps = [spot - other for other, _ in spots]
            gaps = [np.hypot(*(g - np.round(g / t.studs) * t.studs)) for g in gaps]
            if all(gap > 1.35 * (radius + r) for gap, (_, r) in zip(gaps, spots)):
                break
        spots.append((spot, radius))
        index, dx, dy = t.window(*spot, radius * 2.2)
        turn = np.arctan2(dy, dx)
        wobble = 1 + 0.035 * np.sin(2 * turn + rng.uniform(0, 6)) + 0.025 * np.sin(3 * turn + rng.uniform(0, 6))
        away = np.hypot(dx, dy) / (radius * wobble)
        bowl = -0.3 * (1 - smoothstep(0.35, 1.0, away))
        rim = 0.13 * np.exp(-(((away - 1.08) / 0.17) ** 2))
        height[index] += radius * (bowl + rim)
        light[index] += 0.2 * np.exp(-(((away - 1.06) / 0.14) ** 2)) - 0.2 * (1 - smoothstep(0.6, 1.0, away))
    color = ramp(light, (0.2, "9C9BB4"), (0.45, "B7B6CB"), (0.65, "CAC9DA"), (0.9, "E4E3EE"))
    return Surface(height, color, 0.94)


@material("lava", studs=8)
def lava(t):
    """Dark, cushion-like crust on glowing lava. The emissive map says how strongly each place glows."""
    rng = np.random.default_rng(81)
    warp = (0.2 * t.noise(1.8, 82, octaves=2), 0.2 * t.noise(1.8, 83, octaves=2))
    plates = t.relax(t.scatter(2.0, 84, jitter=1.0), 2)
    owner, border, _, _ = t.cells(plates, warp=warp)
    # Blurring the distance to the edge rounds the corners, so the glow gathers where three plates meet.
    width = 0.07 + 0.09 * smoothstep(-0.4, 0.6, t.noise(2.6, 85))
    inland = t.blur(np.minimum(border, 0.5), 0.13) - 0.06 - width
    heat = 1 - smoothstep(-0.16, 0.13, inland)
    crust = smoothstep(-0.02, 0.05, inland)
    glow = ramp(heat, (0.0, "3E2022"), (0.3, "A3241A"), (0.55, "E8501A"), (0.8, "FF8A24"), (1.0, "FFC24A"))
    lumps = t.noise(1.0, 88, octaves=3)
    stone = ramp(0.5 + 0.35 * lumps, (0.1, "35272C"), (0.5, "47353B"), (0.9, "5C464B"))
    stone = stone * (1 + 0.12 * rng.uniform(-1, 1, len(plates)))[owner][..., None]
    height = 0.26 * (1 - (1 - np.clip(inland / 0.42, 0, 1)) ** 2) + 0.035 * lumps * crust
    height = t.blur(height.astype(np.float32), 0.03)
    return Surface(height, mix(glow, stone, crust[..., None]), mix(0.4, 0.85, crust), emissive=heat**1.6)


@material("water", studs=12)
def water(t):
    """Painted toy water: gentle waves, a net of light on top. Also fine when it slides slowly."""
    height = np.zeros_like(t.x)
    waves = ((3, 1, 0.05, 0.3), (-2, 3, 0.05, 2.1), (1, 4, 0.035, 4.0), (5, -2, 0.025, 1.2), (4, 5, 0.018, 5.3))
    sway = 0.35 * t.noise(4.0, 91)
    for across, up, lift, start in waves:
        height += lift * np.sin(2 * np.pi * (across * (t.x + sway) + up * (t.y + sway)) / t.studs + start)
    warp = (0.55 * t.noise(2.0, 92, octaves=2), 0.55 * t.noise(2.0, 93, octaves=2))
    _, border, _, _ = t.cells(t.relax(t.scatter(2.1, 94), 1), warp=warp)
    thickness = 0.05 + 0.055 * t.noise(1.7, 95)
    net = 1 - smoothstep(0.3, 1.0, border / np.maximum(thickness, 0.012))
    net = net * smoothstep(-0.3, 0.25, t.noise(2.6, 96))
    light = 0.5 + 1.1 * height + 0.18 * t.noise(5.0, 97, octaves=2) + 0.12 * np.exp(-border / 0.35)
    color = ramp(light, (0.1, "1B8FA6"), (0.4, "27A5B4"), (0.65, "3DBAC0"), (0.95, "6ED4CE"))
    color = mix(color, rgb("C9F6EE"), (0.55 * net)[..., None])
    return Surface(height + 0.012 * t.blur(net, 0.05), color, 0.06)
