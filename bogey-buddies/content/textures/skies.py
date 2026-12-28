"""Painted skies: colours for every direction, cut into the six pictures of a Roblox skybox.

A sky is a function that gets unit vectors and returns colours, so there is no seam to hide. The clouds of
the night skies are layers with soft but clear edges, like sheets of coloured paper with light between them. Solid clouds and
far hills (stages.py) stand before the painted colours, veiled by more air the farther away they are.

The islands of the game float and the camera looks down at them, so most of what a player sees of a sky is the part from
60 degrees below the horizon to 10 above. The lighting tables of the courses switch Haze and Clouds off when these pictures
are there: air and clouds are in the paint.
"""

import numpy as np

from . import diorama
from .fields import mix, ramp, rgb, smoothstep
from .stages import STAGES, sun

PIXELS = 1024
SAMPLES = 40  # rays of light per pixel
# The exposure of the game lifts the middle tones: what shall look pale blue by day has to be painted deeper.
DEEPER = {"clover": 1.35, "frost": 1.35, "cove": 1.8, "clubhouse": 1.35, "manor": 1.6}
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
def nebula(d, _side):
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
def manor(d, side):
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
    # Below: a sea of clouds in the moonlight.
    color = before(color, d, "manor", side, gain=1.0, reach=1500)
    # Ground mist hides where the world ends.
    mist = np.exp(-(((rise + 0.05) / 0.10) ** 2))
    return mix(color, mix(np.float32(rgb("7E5CAB")), rgb("D9A6CF"), lit), (0.5 * mist)[..., None])


def rise_of(d):
    """Degrees above the horizon."""
    return np.degrees(np.arcsin(np.clip(d[..., 1], -1, 1)))


def glow(color, d, middle, paint, size, strength):
    """Soft light around a direction; `size` in degrees."""
    away = np.degrees(np.arccos(np.clip(d @ middle, -1, 1)))
    return mix(color, rgb(paint), (strength * np.exp(-((away / size) ** 2)))[..., None])


def before(color, d, name, side, gain=1.75, reach=2600.0, veil=0.9, air=None):
    """Puts the solid things of a sky before its colours. `reach` is the distance after which two thirds of a thing are lost
    in the air, `veil` the most that can be lost; `gain` is how bright the light on them looks."""
    light, cover, away = diorama.render(name, STAGES[name], SIDES, color.shape[0], SAMPLES)[side]
    shown = (1 - np.exp(-gain * light / np.maximum(cover, 0.02)[..., None])) ** (1 / 2.2)
    lost = veil * (1 - np.exp(-away / reach))
    # The feet of the far hills are lost in mist.
    lost = 1 - (1 - lost) * (1 - smoothstep(-1.5, -7, rise_of(d)) * smoothstep(850, 1200, away))
    shown = mix(shown, color if air is None else air, lost[..., None])
    return mix(color, shown, cover[..., None])


@sky
def clover(d, side):
    rise = rise_of(d)
    color = ramp(rise, (-90, "78C2F0"), (-40, "94D0F4"), (-12, "BFE3F4"), (-3, "E6EEE6"), (1, "F6F0DA"), (4.5, "DDEDEA"),
                 (10, "ABDDF6"), (28, "7CC8F6"), (60, "5FB2EE"), (90, "4A9FE6"))  # fmt: skip
    color = glow(color, d, sun(14.5, 12), "FFF9E4", 30, 0.7)
    return before(color, d, "clover", side, gain=2.3)


@sky
def frost(d, side):
    rise = rise_of(d)
    warm = toward(113, 4)  # below the sun
    color = ramp(rise, (-90, "A9A4DE"), (-45, "BDB4E4"), (-14, "DCC8E8"), (-2, "F6D2DC"), (3, "FFDCCB"), (9, "FBC3CB"),
                 (20, "D3B3E2"), (42, "92A3E4"), (90, "5F7CD0"))  # fmt: skip
    cold = ramp(rise, (-90, "A9A4DE"), (-45, "B6B2E6"), (-14, "C6C2EA"), (-2, "E3CDE6"), (3, "F2CFDD"), (9, "D9BDE2"),
                (20, "B3AEE6"), (42, "8BA0E2"), (90, "5F7CD0"))  # fmt: skip
    flat = d[..., [0, 2]] / np.maximum(np.hypot(d[..., 0], d[..., 2]), 0.05)[..., None]
    color = mix(cold, color, (0.5 + 0.5 * flat @ (warm[[0, 2]] / np.hypot(warm[0], warm[2])))[..., None])
    color = glow(color, d, warm, "FFE3B8", 26, 0.75)
    color = glow(color, d, sun(9.5, 38), "FFF1DC", 22, 0.6)
    # The glass of the globe: a pale curve high above, with two gleams.
    middle = toward(-50, 52)
    x, y, near = around(d, middle, 0)
    turn, away = np.arctan2(y, x), np.degrees(np.arccos(np.clip(d @ middle, -1, 1)))
    rim = np.exp(-(((away - 34) / 1.1) ** 2)) * 0.16 + smoothstep(18, 34, away) * smoothstep(35, 34, away) * 0.12
    for size, wide, start, end, strength in ((28.5, 1.7, 1.75, 2.75, 0.55), (28.5, 1.4, 1.35, 1.6, 0.45)):
        off = np.maximum(np.maximum(start - turn, turn - end) * size, 0)
        rim = np.maximum(rim, strength * smoothstep(wide, wide * 0.35, np.hypot(away - size, off)) * near)
    color = mix(color, rgb("FFFFFF"), (rim * smoothstep(8, 22, rise))[..., None])
    return before(color, d, "frost", side, reach=2300)


@sky
def cove(d, side):
    rise = rise_of(d)
    light = sun(16.4, 14)
    color = ramp(rise, (-90, "137E96"), (-30, "1F93A6"), (-9, "49AEB6"), (-2.5, "A9D3CB"), (0, "F6DFC4"), (7, "FFD3AE"),
                 (17, "F4C6AE"), (30, "B5D0C6"), (50, "72C3C9"), (90, "3FA6BC"))  # fmt: skip
    color = air = glow(color, d, light, "FFE6B4", 42, 0.6)
    # The bathroom: four walls of big tiles, seen through steam. A place on a wall is (across, up), one is its half width.
    reach = np.maximum(np.maximum(np.abs(d[..., 0]), np.abs(d[..., 2])), 1e-3)
    on_side = np.abs(d[..., 0]) > np.abs(d[..., 2])
    across = np.where(on_side, d[..., 2] * np.sign(d[..., 0]), -d[..., 0] * np.sign(d[..., 2])) / reach
    up = d[..., 1] / reach
    tile = 0.2
    gap = np.minimum(*(0.5 - np.abs((v / tile) % 1 - 0.5) for v in (across, up - 0.02))) * tile
    seen = smoothstep(0.0, 0.05, up) * smoothstep(0.95, 0.25, up)
    joint = smoothstep(0.013, 0.004, gap)
    edge = smoothstep(0.035, 0.012, gap) * (1 - joint)
    color = mix(color, rgb("FFFFFF"), (0.12 * seen * edge)[..., None])
    color = mix(color, rgb("5FA9B0"), (0.12 * seen * joint)[..., None])
    corner = np.exp(-(((1 - np.abs(across)) / 0.05) ** 2))
    color = mix(color, rgb("7FB4B6"), (0.12 * seen * corner)[..., None])
    # The window with the sun behind its misty glass
    wall = on_side & (d[..., 0] < 0)
    x, y = across - light[2] / light[0], up - light[1] / -light[0]
    half, sill = 0.30, -0.27
    inside = np.where(y > 0.08, half - np.hypot(x, y - 0.08), np.minimum(half - np.abs(x), y - sill))
    inside = np.where(wall, inside, -1)
    frame = smoothstep(-0.046, -0.038, inside) * smoothstep(0.012, 0.0, inside)
    bars = np.minimum(np.abs(x), np.abs(y - 0.08)) * (inside > 0) + (inside <= 0)
    frame = np.maximum(frame, smoothstep(0.016, 0.009, bars))
    pane = ramp(y, (-0.27, "FFE2B4"), (0.1, "FFF0CC"), (0.4, "FFE9C6"))
    pane = mix(pane, rgb("FFFFF2"), np.exp(-((np.hypot(x, y) / 0.13) ** 2))[..., None])
    color = mix(color, pane, (0.85 * smoothstep(0.0, 0.01, inside))[..., None])
    color = mix(color, rgb("FFF4E2"), (0.8 * frame)[..., None])
    return before(color, d, "cove", side, gain=2.5, reach=3400, veil=0.8, air=air)


@sky
def clubhouse(d, side):
    rise = rise_of(d)
    light = sun(17.75, 18)
    warm = ramp(rise, (-90, "6E5AAE"), (-40, "8D6CB8"), (-10, "D58FB4"), (0, "FFC79C"), (6, "FFB48E"), (14, "F49AA0"),
                (28, "C583BE"), (50, "7C68BC"), (90, "4C4A9A"))  # fmt: skip
    cool = ramp(rise, (-90, "6E5AAE"), (-40, "7C66B8"), (-10, "A983C4"), (0, "E6A6BE"), (6, "D797C2"), (14, "B284C6"),
                (28, "8A72C2"), (50, "605AAC"), (90, "4C4A9A"))  # fmt: skip
    flat = d[..., [0, 2]] / np.maximum(np.hypot(d[..., 0], d[..., 2]), 0.05)[..., None]
    color = mix(cool, warm, smoothstep(-0.9, 0.95, flat @ (light[[0, 2]] / np.hypot(light[0], light[2])))[..., None])
    color = glow(color, d, light, "FFD9A0", 24, 0.8)
    away = np.degrees(np.arccos(np.clip(d @ light, -1, 1)))
    color = mix(color, ramp(rise, (-4, "FFC98A"), (11, "FFF0C4")), smoothstep(7.2, 6.9, away)[..., None])
    dark = float(d[d.shape[0] // 2, d.shape[1] // 2] @ light)  # no star on the bright side
    if dark < 0.5:
        color = stars(color, d, 420, 0.11, 7, ("FFF3DC", "FFFFFF", "E3DAFF"), glow=0.3, low=24)
        color = stars(color, d, 26, 0.7, 19, ("FFE7A3", "FFF6E0"), points=5, glow=0.25, low=26)
    return before(color, d, "clubhouse", side, reach=1900)


def paint(name, side, pixels=PIXELS):
    color = np.clip(SKIES[name](directions(side, pixels), side), 0, 1)
    return color ** DEEPER.get(name, 1)
