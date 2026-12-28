"""Painted skies: colours for every direction, cut into the six pictures of a Roblox skybox.

A sky is a function that gets unit vectors and returns colours, so there is no seam to hide. Layers of cloud have soft but
clear edges, like sheets of coloured paper with light between them.
"""

import numpy as np

from .fields import mix, ramp, rgb, smoothstep

PIXELS = 1024
SKIES = {}

# Seen from inside. Whoever looks along -Z sees the front and, turning right, left, back and right. The bottom edge of the
# upper picture and the top edge of the lower one touch the left one. Vectors: middle, right and down in the picture.
SIDES = {
    "ft": ((0, 0, -1), (1, 0, 0), (0, -1, 0)),
    "lf": ((1, 0, 0), (0, 0, 1), (0, -1, 0)),
    "bk": ((0, 0, 1), (-1, 0, 0), (0, -1, 0)),
    "rt": ((-1, 0, 0), (0, 0, -1), (0, -1, 0)),
    "up": ((0, 1, 0), (0, 0, 1), (1, 0, 0)),
    "dn": ((0, -1, 0), (0, 0, 1), (-1, 0, 0)),
}


def sky(function):
    SKIES[function.__name__] = function
    return function


def directions(side, pixels=PIXELS):
    middle, right, down = (np.array(v, np.float32) for v in SIDES[side])
    line = ((np.arange(pixels) + 0.5) / pixels * 2 - 1).astype(np.float32)
    across, below = np.meshgrid(line, line)
    d = middle + across[..., None] * right + below[..., None] * down
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def toward(turn, rise):
    """A direction from degrees: `turn` to the right of the front (-Z), `rise` above the horizon."""
    a, b = np.radians(turn), np.radians(rise)
    return np.array([np.sin(a) * np.cos(b), np.sin(b), -np.cos(a) * np.cos(b)], np.float32)


class Clouds:
    """Smooth randomness in space, about -1 to 1."""

    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        self.order = np.tile(rng.permutation(256), 3)
        slopes = rng.normal(size=(256, 3))
        self.slopes = (slopes / np.linalg.norm(slopes, axis=1, keepdims=True)).astype(np.float32)

    def noise(self, p):
        cell = np.floor(p).astype(np.int32)
        f = p - cell
        cell &= 255
        s = f * f * f * (f * (f * 6 - 15) + 10)
        total = np.zeros(p.shape[:-1], np.float32)
        for corner in np.ndindex(2, 2, 2):
            index = self.order[self.order[self.order[cell[..., 0] + corner[0]] + cell[..., 1] + corner[1]]
                               + cell[..., 2] + corner[2]]  # fmt: skip
            slope = self.slopes[index]
            weight = np.ones_like(total)
            value = np.zeros_like(total)
            for axis, high in enumerate(corner):
                weight *= s[..., axis] if high else 1 - s[..., axis]
                value += slope[..., axis] * (f[..., axis] - high)
            total += weight * value
        return total * 1.5

    def layered(self, p, octaves=4, gain=0.5):
        total, weight = 0.0, 0.0
        for i in range(octaves):
            total = total + gain**i * self.noise(p * 2**i + 17.3 * i)
            weight += gain**i
        return total / weight


def sheet(color, field, edge, paint, strength=1.0, soft=0.07):
    """One layer of paper where the field is above `edge`: a clear but soft border, lighter along it, a shadow around it."""
    shade = smoothstep(edge - 0.16, edge, field) * 0.16 * strength
    color = color * (1 - shade)[..., None]
    cover = smoothstep(edge, edge + soft, field) * strength
    rim = np.exp(-(((field - edge - soft) / 0.05) ** 2)) * 0.22
    return mix(color, np.clip(rgb(paint) * (1 + rim)[..., None], 0, 1), cover[..., None])


def around(d, middle, tilt=0.0):
    """Coordinates on a flat plate at `middle`, in degrees: to the right, up, and whether it is on this side of the sky."""
    side = np.cross(middle, (0, 1, 0))
    side = side / np.linalg.norm(side)
    up = np.cross(side, middle)
    c, s = np.cos(np.radians(tilt)), np.sin(np.radians(tilt))
    ahead = d @ middle
    away = np.degrees(1.0) / np.maximum(ahead, 0.05)
    x, y = (d @ side) * away, (d @ up) * away
    return x * c + y * s, y * c - x * s, ahead > 0.3


def stars(color, d, count, size, seed, paints=("FFFFFF",), points=0, glow=0.0, low=-90):
    """Scatters stars of about `size` degrees; with `points` they are cut-out paper stars."""
    rng = np.random.default_rng(seed)
    places = rng.normal(size=(count, 3))
    places /= np.linalg.norm(places, axis=1, keepdims=True)
    sizes, turns, picks = (
        rng.uniform(0.7, 1.3, count) * size,
        rng.uniform(0, 72, count),
        rng.integers(0, len(paints), count),
    )
    pixel = 90 / d.shape[0]
    middle = d[d.shape[0] // 2, d.shape[1] // 2]
    right, down = d[d.shape[0] // 2, -1] - d[d.shape[0] // 2, 0], d[-1, d.shape[1] // 2] - d[0, d.shape[1] // 2]
    right, down = right / np.linalg.norm(right), down / np.linalg.norm(down)
    for place, radius, turn, pick in zip(places, sizes, turns, picks):
        ahead = place @ middle
        if ahead < 0.3 or place[1] < np.sin(np.radians(low)):
            continue
        half = d.shape[0] / 2
        column, row = ((place @ axis) / ahead * half + half for axis in (right, down))
        reach = int(np.radians(radius * (4 if glow else 1.5) + 2 * pixel) / ahead**2 * half) + 2
        rows = slice(max(0, int(row) - reach), max(0, int(row) + reach + 1))
        columns = slice(max(0, int(column) - reach), max(0, int(column) + reach + 1))
        here = d[rows, columns]
        if not here.size:
            continue
        x, y, _ = around(here, place.astype(np.float32), turn)
        away = np.hypot(x, y)
        edge = radius
        if points:
            angle = np.abs((np.degrees(np.arctan2(y, x)) % (360 / points)) - 180 / points) / (180 / points)
            edge = radius * (0.5 + 0.5 * angle**1.3)
        cover = smoothstep(pixel, -pixel, away - edge)
        paint = rgb(paints[pick])
        if glow:
            cover = np.maximum(cover, glow * np.exp(-((away / (1.6 * radius)) ** 2)))
        color[rows, columns] = mix(color[rows, columns], paint, cover[..., None])
    return color


def disc_cover(away, radius, pixels):
    return smoothstep(90 / pixels, -90 / pixels, away - radius)


@sky
def nebula(d):
    a, b, c = Clouds(3), Clouds(8), Clouds(21)
    n = d.shape[0]
    bend = np.stack([a.noise(d * 1.6 + s) for s in (0, 31, 67)], axis=-1)
    p = d + 0.34 * bend
    # A wide ribbon of cloud across the sky; it is calm away from it.
    ribbon = np.exp(-((((d @ np.array([0.32, 0.86, 0.40], np.float32)) - 0.10) / 0.42) ** 2))
    cloud = b.layered(p * 2.0, 5, 0.42) + 0.75 * ribbon - 0.42
    # The planet hangs in a clearing.
    cloud = cloud - 0.30 * smoothstep(0.90, 0.985, d @ toward(27, 25))
    cool = c.layered(p * 1.7 + 9, 4, 0.4) + 0.35 * ribbon - 0.12
    color = ramp(d[..., 1], (-1, "17124A"), (-0.2, "1A1B58"), (0.35, "14164A"), (1, "0E1038"))
    color = np.clip(color * (1 + 0.16 * a.layered(p * 1.2 + 5, 3))[..., None], 0, 1)
    color = stars(color, d, 2600, 0.085, 5, ("C9D2F0", "FFF3DC", "9FD8FF"))
    color = sheet(color, cool, 0.02, "1F2F82", 0.85, 0.12)
    color = sheet(color, cool, 0.17, "1C5BA8", 0.75, 0.12)
    color = sheet(color, cool, 0.33, "2596C9", 0.7, 0.12)
    color = sheet(color, cloud, -0.08, "3B2A8C", 0.9, 0.12)
    color = sheet(color, cloud, 0.10, "6A38AF", 0.9, 0.10)
    color = sheet(color, cloud, 0.25, "A743B8", 0.88, 0.09)
    color = sheet(color, cloud, 0.39, "DE5FC0", 0.85, 0.09)
    color = sheet(color, cloud, 0.53, "FF9BD0", 0.8, 0.09)
    color = stars(color, d, 420, 0.17, 6, ("FFFFFF", "FFF3DC", "BFEFFF", "FFD3F0"), glow=0.35)
    color = stars(color, d, 60, 0.85, 12, ("FFE79A", "FFFFFF", "A8F3FF"), points=5, glow=0.30)
    # Galaxy: a felt spiral, high on the right
    x, y, near = around(d, toward(112, 34), 24)
    y = y / 0.52
    away, angle = np.hypot(x, y), np.arctan2(y, x)
    arms = 0.5 + 0.5 * np.cos(2 * angle - 5.2 * np.log(np.maximum(away, 0.2)))
    haze = np.exp(-((away / 8.5) ** 2)) * near
    color = mix(color, rgb("5E6BE0"), (0.55 * haze)[..., None])
    spiral = smoothstep(0.45, 0.8, arms) * smoothstep(12.5, 5, away) * near
    color = mix(
        color, ramp(away, (0, "FFF3DC"), (4, "FFB9E6"), (8, "8FD9FF"), (12, "7F9BFF")), (0.9 * spiral)[..., None]
    )
    color = mix(color, rgb("FFF6DC"), (np.exp(-((away / 2.0) ** 2)) * near)[..., None])
    # Planet with a stitched ring, in front to the right
    x, y, near = around(d, toward(27, 25), -20)
    big = 7.2
    away = np.hypot(x, y)
    color = mix(color, rgb("FFA95E"), (0.30 * np.exp(-((np.maximum(away - big, 0) / 3.2) ** 2)) * near)[..., None])
    ring_away = np.hypot(x, y / 0.27)
    ring = disc_cover(ring_away, 14.4, n * 0.35) * (1 - disc_cover(ring_away, 9.6, n * 0.35)) * near
    band = ramp(ring_away, (9.6, "FFE9AE"), (11.3, "FFD87A"), (11.5, "E9A95B"), (11.9, "FFE39A"), (14.4, "FFF1C9"))
    turnings = (np.arctan2(y / 0.27, x) / (2 * np.pi) * 44) % 1
    thread = smoothstep(0.42, 0.28, np.abs(turnings - 0.5)) * smoothstep(0.42, 0.22, np.abs(ring_away - 13.2))
    band = mix(band, rgb("FF7FC8"), thread[..., None])
    dome = np.sqrt(np.clip(1 - (away / big) ** 2, 0, 1))
    belt = y / big + 0.10 * (1 - dome) + 0.02 * np.sin(x * 1.3)
    ball = ramp(belt, (-1, "E8604A"), (-0.52, "E8604A"), (-0.48, "FF9A3D"), (-0.14, "FF9A3D"), (-0.10, "FFC36B"),
                (0.22, "FFC36B"), (0.26, "FF9A3D"), (0.55, "FF9A3D"), (0.59, "FF7A4D"), (1, "FF7A4D"))  # fmt: skip
    light = np.clip(0.62 + 0.42 * (0.55 * dome - 0.5 * x / big + 0.55 * y / big), 0.35, 1.12)
    ball = np.clip(ball * light[..., None] ** 0.9, 0, 1)
    ball = mix(ball, rgb("5B2E8C"), (0.55 * smoothstep(0.62, 0.36, light))[..., None])
    shadow = ring * (1 - 0.6 * smoothstep(1.35, 0.9, away / big) * (y > 0))
    behind, front = shadow * (y > 0), ring * (y <= 0)
    color = mix(color, band * 0.86, behind[..., None])
    color = mix(color, ball, (disc_cover(away, big, n) * near)[..., None])
    return mix(color, band, front[..., None])


@sky
def manor(d):
    a, b = Clouds(5), Clouds(14)
    n, rise = d.shape[0], d[..., 1]
    color = ramp(rise, (-1, "1A1440"), (-0.35, "2A2058"), (-0.02, "6A4796"), (0.06, "6E4C9C"), (0.28, "4A3687"),
                 (0.6, "2D2464"), (1, "1D1848"))  # fmt: skip
    color = stars(color, d, 900, 0.09, 3, ("CFC4F5", "FFF3DC"), low=4)
    color = stars(color, d, 60, 0.20, 4, ("FFF3DC", "E3DAFF"), glow=0.3, low=8)
    color = stars(color, d, 26, 0.80, 9, ("FFE7A3", "FFF6E0"), points=5, glow=0.25, low=14)
    # The moon hangs low in front, a little to the left.
    place = toward(-17, 19)
    x, y, near = around(d, place, 0)
    big = 11.0
    away = np.hypot(x, y)
    halo = 0.62 * np.exp(-((np.maximum(away - big, 0) / 6) ** 2)) + 0.34 * np.exp(-((away / 34) ** 2))
    color = mix(color, rgb("C79BD8"), (np.clip(halo, 0, 0.8) * near)[..., None])
    dome = np.sqrt(np.clip(1 - (away / big) ** 2, 0, 1))
    moon = ramp(0.6 * dome + 0.25 * y / big - 0.2 * x / big, (0, "F0C98A"), (0.35, "FFE7A3"), (0.8, "FFF7DC"))
    for cx, cy, size in ((-4.2, 3.6, 2.3), (3.8, -1.6, 2.9), (2.6, 5.6, 1.4), (-5.0, -2.6, 1.6), (7.2, 3.4, 1.0)):
        dent = np.hypot(x - cx, y - cy) / size
        moon = mix(moon, rgb("EFC77E"), (0.55 * smoothstep(1.05, 0.9, dent))[..., None])
        moon = np.clip(moon * (1 + 0.10 * np.exp(-(((dent - 1.08) / 0.1) ** 2)))[..., None], 0, 1)
    color = mix(color, moon, (disc_cover(away, big, n) * near)[..., None])
    # Long thin clouds; the ones near the moon catch its light.
    p = d * np.array([1.5, 10.0, 1.5], np.float32)
    p[..., 1] += 1.5 * a.noise(d * 1.3) + 0.5 * a.noise(d * 3.1 + 7)
    veil = b.layered(p, 3, 0.35) + 0.34 * np.exp(-(((rise - 0.13) / 0.13) ** 2)) - 0.16
    veil = veil - 0.6 * smoothstep(0.02, -0.12, rise) - 0.35 * smoothstep(0.3, 0.7, rise)
    veil = veil - 0.55 * np.exp(-((away / 8) ** 4)) * near * smoothstep(-8, -3, y)
    lit = (np.clip(d @ place, 0, 1) ** 9)[..., None]
    for edge, dark, bright, strength in ((0.06, "453485", "8F6BB8", 0.75), (0.22, "5A4298", "C79AD0", 0.75),
                                         (0.38, "7A5AB2", "F3CFD6", 0.7)):  # fmt: skip
        plain, glowing = sheet(color, veil, edge, dark, strength), sheet(color, veil, edge, bright, strength)
        color = mix(plain, glowing, lit)
    # Ground mist hides where the world ends.
    mist = np.exp(-(((rise + 0.05) / 0.10) ** 2))
    return mix(color, mix(np.float32(rgb("7E5CAB")), rgb("D9A6CF"), lit), (0.5 * mist)[..., None])


def paint(name, side, pixels=PIXELS):
    return np.clip(SKIES[name](directions(side, pixels)), 0, 1)
