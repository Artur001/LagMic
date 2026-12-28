"""Number fields that repeat without a seam: the raw material of every texture.

A field is a square numpy array, row 0 at the top of the picture. All sizes are given in studs, so a texture reads like
a building plan. Everything wraps around: what leaves on the right comes back on the left.
"""

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree


def smoothstep(low, high, value):
    """0 below `low`, 1 above `high`, a soft S in between. Swap the ends to fall instead of rise."""
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, amount):
    return a + (b - a) * amount


def rgb(hex_color):
    """ "RRGGBB" as three numbers from 0 to 1."""
    hex_color = hex_color.lstrip("#")
    return np.array([int(hex_color[i : i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def ramp(value, *stops):
    """Colours along `value`: ramp(v, (0, "202020"), (0.6, "8080FF"), (1, "FFFFFF"))."""
    positions = [position for position, _ in stops]
    colors = np.array([rgb(color) for _, color in stops])
    return np.stack([np.interp(value, positions, colors[:, i]) for i in range(3)], axis=-1).astype(np.float32)


class Tile:
    """One texture tile: `studs` wide in the world, `pixels` wide in memory."""

    def __init__(self, studs, pixels):
        self.studs, self.pixels = float(studs), int(pixels)
        self.step = self.studs / self.pixels
        line = ((np.arange(self.pixels) + 0.5) * self.step).astype(np.float32)
        self.x, self.y = np.meshgrid(line, line[::-1])  # y grows upwards in the picture

    # Smooth randomness ------------------------------------------------------------------------------------------------

    def noise(self, size, seed, octaves=1, gain=0.5, warp=None):
        """Soft hills between about -1 and 1. `size` is the size of a hill in studs, or (across, up) for stretched ones.

        `warp` is a pair of fields in studs that bends the pattern.
        """
        across, up = size if isinstance(size, tuple) else (size, size)
        total, weight, amplitude = np.zeros((self.pixels, self.pixels), np.float32), 0.0, 1.0
        for octave in range(octaves):
            nx = max(1, round(self.studs / across * 2**octave))
            ny = max(1, round(self.studs / up * 2**octave))
            total += amplitude * self._lattice(nx, ny, np.random.default_rng([seed, octave]), warp)
            weight += amplitude
            amplitude *= gain
        return total * (1.5 / weight)

    def _lattice(self, nx, ny, rng, warp):
        """Gradient noise on a lattice of nx by ny cells that wraps around."""
        angle = rng.uniform(0, 2 * np.pi, (ny, nx)).astype(np.float32)
        gx, gy = np.cos(angle), np.sin(angle)
        px, py = (self.x, self.y) if warp is None else (self.x + warp[0], self.y + warp[1])
        px, py = px * (nx / self.studs), py * (ny / self.studs)
        ix, iy = np.floor(px).astype(np.int32), np.floor(py).astype(np.int32)
        fx, fy = px - ix, py - iy
        x0, y0 = ix % nx, iy % ny
        x1, y1 = (ix + 1) % nx, (iy + 1) % ny
        sx, sy = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)

        def corner(cx, cy, dx, dy):
            return gx[cy, cx] * dx + gy[cy, cx] * dy

        low = mix(corner(x0, y0, fx, fy), corner(x1, y0, fx - 1, fy), sx)
        high = mix(corner(x0, y1, fx, fy - 1), corner(x1, y1, fx - 1, fy - 1), sx)
        return mix(low, high, sy)

    def ripples(self, spacing, seed, turn=0.3, rounds=9):
        """Stripes about `spacing` studs apart, mostly level, that wander and fork like wind ripples: about -1 to 1.

        Noise is filtered again and again until only waves of the right length are left. `turn` is how far they may turn
        (radians); more `rounds` make them more even, with fewer forks.
        """
        waves = np.fft.fftfreq(self.pixels, 1 / self.pixels)
        up, across = waves[:, None], waves[None, : self.pixels // 2 + 1]
        goal = self.studs / spacing
        length = np.exp(-(((np.hypot(up, across) - goal) / (0.16 * goal)) ** 2))
        angle = np.arctan2(across, np.maximum(np.abs(up), 1e-9))
        keep = length * np.exp(-((angle / turn) ** 2))
        field = np.random.default_rng(seed).normal(0, 1, (self.pixels, self.pixels))
        for _ in range(rounds):
            field = np.fft.irfft2(np.fft.rfft2(field) * keep, s=field.shape)
            field = np.tanh(1.4 * field / field.std())
        field = np.fft.irfft2(np.fft.rfft2(field) * keep, s=field.shape)
        return (field / np.abs(field).max()).astype(np.float32)

    # Blobs, stones, cells ---------------------------------------------------------------------------------------------

    def scatter(self, spacing, seed, jitter=0.8):
        """Points about `spacing` studs apart, as an (n, 2) array of x and y."""
        n = max(1, round(self.studs / spacing))
        rng = np.random.default_rng(seed)
        gx, gy = np.meshgrid(np.arange(n), np.arange(n))
        points = np.stack([gx.ravel(), gy.ravel()], axis=1) + 0.5
        points = points + rng.uniform(-0.5, 0.5, points.shape) * jitter
        return (points * (self.studs / n)) % self.studs

    def relax(self, points, rounds):
        """Moves points apart until their cells have similar sizes, like pebbles shaken in a box."""
        n = 256
        line = (np.arange(n) + 0.5) * (self.studs / n)
        samples = np.stack(np.meshgrid(line, line), axis=-1).reshape(-1, 2)
        for _ in range(rounds):
            owner = cKDTree(points, boxsize=self.studs).query(samples)[1]
            offset = samples - points[owner]
            offset -= np.round(offset / self.studs) * self.studs
            count = np.maximum(np.bincount(owner, minlength=len(points)), 1)
            shift = np.stack([np.bincount(owner, offset[:, i], len(points)) / count for i in (0, 1)], axis=1)
            points = (points + shift) % self.studs
        return points

    def cells(self, points, warp=None, stretch=1.0, neighbours=6):
        """Splits the tile into the cells around `points`; `stretch` makes them that much longer upwards.

        Returns (owner, border, dx, dy): the number of the nearest point, the distance to the edge of its cell, and the
        way from the point to here, all in studs (upwards divided by `stretch`).
        """
        px, py = (self.x, self.y) if warp is None else (self.x + warp[0], self.y + warp[1])
        scale, size = np.array([1.0, 1.0 / stretch]), np.array([self.studs, self.studs / stretch])
        points = points * scale
        here = np.stack([px.ravel(), py.ravel()], axis=1) * scale % size
        _, near = cKDTree(points, boxsize=size).query(here, k=min(neighbours, len(points)))
        toward = points[near] - here[:, None, :]
        toward -= np.round(toward / size) * size
        first = toward[:, :1, :]
        between = toward[:, 1:, :] - first
        length = np.maximum(np.linalg.norm(between, axis=2), 1e-9)
        border = np.sum((toward[:, 1:, :] + first) * 0.5 * between, axis=2) / length
        shape = self.x.shape
        return (
            near[:, 0].reshape(shape),
            border.min(axis=1).reshape(shape).astype(np.float32),
            -first[:, 0, 0].reshape(shape).astype(np.float32),
            -first[:, 0, 1].reshape(shape).astype(np.float32),
        )

    # Tools ------------------------------------------------------------------------------------------------------------

    def blur(self, field, studs):
        """Soft focus; `studs` is how far it reaches."""
        return ndimage.gaussian_filter(field, studs / self.step, mode="wrap", truncate=3.0)

    def hollows(self, height, studs):
        """0 on open ground and hilltops, towards 1 in creases about `studs` wide: soft shade without a direction."""
        depth = self.blur(height, studs) - height
        return np.clip(depth / studs, 0.0, 1.0)

    def moved(self, field, dx, dy):
        """The field shifted by whole fields of studs: the value at a place is taken from (dx, dy) further on."""
        rows = np.arange(self.pixels, dtype=np.float32)
        ry, rx = np.meshgrid(rows, rows, indexing="ij")
        return ndimage.map_coordinates(field, [ry - dy / self.step, rx + dx / self.step], order=1, mode="grid-wrap")

    def window(self, x, y, reach):
        """The pixels within `reach` studs of a place (or a pair: across, up): (index, dx, dy).

        Index any field with it; it also works across the seam.
        """
        across, up = reach if isinstance(reach, tuple) else (reach, reach)
        rx, ry = int(np.ceil(across / self.step)) + 1, int(np.ceil(up / self.step)) + 1
        col, row = int(x / self.step), int((self.studs - y) / self.step)
        cols, rows = np.arange(col - rx, col + rx + 1), np.arange(row - ry, row + ry + 1)
        dx = ((cols + 0.5) * self.step - x).astype(np.float32)
        dy = (self.studs - (rows + 0.5) * self.step - y).astype(np.float32)
        return np.ix_(rows % self.pixels, cols % self.pixels), dx[None, :], dy[:, None]
