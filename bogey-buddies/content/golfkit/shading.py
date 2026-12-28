"""Painted shading: colours, soft gradients and baked shadows for meshes without a texture.

A toy looks handmade when its corners are a little darker, its top a little lighter and warmer, and when a red roof
leaves a hint of red on the wall below. All of that is worked out here once and stored in the vertex colours. Colours
are sRGB 0..1 everywhere; "RRGGBB" strings are turned into arrays by rgb().
"""

import math

import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh

from .mesh import Mesh

# The toy box: colours that turn up in every world.
CREAM, RED, SUN, SKY = "F4EBD9", "E4572E", "FFCA3A", "6EC5FF"
WOOD, CORK, LEAF, TEAL = "B27C48", "C79A63", "6DBE4F", "2E8296"
BERRY, NIGHT, INK, BRASS, TIN = "C8446C", "2B3350", "3A3445", "E8B23A", "B9C3CF"

# How dark a completely enclosed spot gets, and the warm tint its shadow keeps.
_DEPTH = 0.62
_SHADOW = np.array([0.46, 0.34, 0.36])


# Colours ----------------------------------------------------------------------------------------------------------


def rgb(color):
    """An array from "RRGGBB" (arrays pass through)."""
    if isinstance(color, str):
        text = color.lstrip("#")
        return np.array([int(text[i : i + 2], 16) for i in (0, 2, 4)]) / 255
    return np.asarray(color, float)


def hex_of(color):
    return "".join(f"{round(float(np.clip(v, 0, 1)) * 255):02X}" for v in rgb(color))


def to_linear(srgb):
    srgb = np.asarray(srgb, float)
    return np.where(srgb <= 0.04045, srgb / 12.92, ((np.maximum(srgb, 0.04045) + 0.055) / 1.055) ** 2.4)


def to_srgb(linear):
    linear = np.clip(linear, 0, None)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * np.maximum(linear, 0.0031308) ** (1 / 2.4) - 0.055)


# Oklab: a colour space in which equal steps look equal, so lightening a red keeps it red.
_TO_LMS = np.array(
    [
        [0.4122214708, 0.5363325363, 0.0514459929],
        [0.2119034982, 0.6806995451, 0.1073969566],
        [0.0883024619, 0.2817188376, 0.6299787005],
    ]
)
_TO_LAB = np.array(
    [
        [0.2104542553, 0.7936177850, -0.0040720468],
        [1.9779984951, -2.4285922050, 0.4505937099],
        [0.0259040371, 0.7827717662, -0.8086757660],
    ]
)


def shade(color, light=0.0, warm=0.0, rich=0.0):
    """A colour made lighter (or darker), warmer (or cooler) and richer (or greyer). 0.1 is a clear step."""
    lab = np.cbrt(to_linear(rgb(color)) @ _TO_LMS.T) @ _TO_LAB.T
    lab = lab * [1, 1 + rich, 1 + rich] + [light, warm * 0.12, warm * 0.35]
    linear = (lab @ np.linalg.inv(_TO_LAB).T) ** 3 @ np.linalg.inv(_TO_LMS).T
    return np.clip(to_srgb(linear), 0, 1)


def blend(a, b, share):
    """Mixes two colours; share 0 gives the first, 1 the second."""
    return to_srgb(to_linear(rgb(a)) * (1 - share) + to_linear(rgb(b)) * share)


# Light and shadow -------------------------------------------------------------------------------------------------


def _directions(count):
    """Evenly spread directions. The same set for every point, so neighbours agree and nothing looks noisy."""
    turn = math.pi * (3 - math.sqrt(5))
    index = np.arange(count) + 0.5
    height = 1 - 2 * index / count
    flat = np.sqrt(1 - height * height)
    return np.stack([np.cos(turn * index) * flat, height, np.sin(turn * index) * flat], axis=1)


class Surroundings:
    """Everything that can throw a soft shadow on a surface: some meshes and, for things that stand, the ground."""

    RAYS = _directions(150)

    def __init__(self, meshes, reach, ground=None):
        self.reach, self.ground = reach, ground
        vertices, faces, colors, offset = [], [], [], 0
        for mesh in meshes:
            vertices.append(mesh.vertices)
            faces.append(mesh.faces + offset)
            tint = np.full((len(mesh.vertices), 3), 0.6) if mesh.colors is None else mesh.colors[:, :3]
            colors.append(tint[mesh.faces].mean(axis=1))
            offset += len(mesh.vertices)
        self.scene = rtcore_scene.EmbreeScene()
        self.colors = np.concatenate(colors)
        TriangleMesh(self.scene, np.concatenate(vertices).astype(np.float32), np.concatenate(faces).astype(np.int32))

    def _cast(self, origins, directions):
        result = self.scene.run(origins.astype(np.float32), directions.astype(np.float32), output=1)
        hit = result["primID"] >= 0
        inside = np.einsum("ij,ij->i", result["Ng"], directions) > 0
        return hit, result["tfar"].astype(float), result["primID"], hit & inside

    def look(self, points, normals):
        """For every point: how enclosed it is (0..1), the colour around it, and whether it is buried in something."""
        rays = self.RAYS
        weights = np.clip(normals @ rays.T, 0, None)
        rows, columns = np.nonzero(weights > 0.04)
        strength = weights[rows, columns]
        origins = points[rows] + normals[rows] * 0.012
        directions = rays[columns]
        hit, distance, triangle, inside = self._cast(origins, directions)

        cover = np.where(hit, np.clip(1 - distance / self.reach, 0, 1) ** 1.5, 0)
        tint = np.where(hit[:, None], self.colors[triangle], 0.5)
        if self.ground is not None:
            falling = np.where(
                directions[:, 1] < -1e-3, (self.ground - origins[:, 1]) / np.minimum(directions[:, 1], -1e-3), np.inf
            )
            first = (falling >= 0) & (falling < np.where(hit, distance, np.inf))
            cover = np.where(first, 0.75 * np.clip(1 - falling / self.reach, 0, 1) ** 1.5, cover)
            tint[first] = 0.5

        count = len(points)
        total = np.maximum(np.bincount(rows, strength, count), 1e-9)
        covered = np.bincount(rows, strength * cover, count)
        around = np.stack([np.bincount(rows, strength * cover * tint[:, i], count) for i in range(3)], axis=1)
        around = np.where(covered[:, None] > 1e-6, around / np.maximum(covered, 1e-6)[:, None], 0.5)
        buried = np.bincount(rows, strength * inside, count) / total > 0.93
        return covered / total, around, buried


def _shadow_tint(enclosed, around):
    """What a colour is multiplied with: white in the open, a warm dark that borrows from the neighbours in corners."""
    amount = (np.clip(enclosed, 0, 1) ** 0.85 * _DEPTH)[:, None]
    dark = _SHADOW * 0.55 + around * 0.45
    return 1 - amount + amount * dark


def bake(mesh, surroundings, finest, tolerance=0.06):
    """Adds baked shadows to a painted mesh and removes what is buried inside other solids.

    Edges are cut in half where a shadow bends more between two corners than a straight blend could show: the worst
    ones first, never into pieces shorter than `finest`, and only until the mesh has grown by a quarter.
    """
    enclosed, around, buried = surroundings.look(mesh.vertices, mesh.normals)
    mesh = _only(mesh, ~_buried_faces(mesh, buried, surroundings), keep_corners=True)
    room = max(300, len(mesh.faces) // 4)
    fresh = 0  # corners from this number on are new, only edges that touch them need another look
    while room > 0:
        pairs, numbers = _edges(mesh)
        bends = _bent_edges(mesh, pairs, enclosed, buried, surroundings, fresh, finest)
        bends = np.maximum(bends, _bent_faces(mesh, pairs, numbers, enclosed, buried, surroundings, fresh, finest))
        worst = np.argsort(-bends * np.sqrt(_lengths(mesh, pairs)), kind="stable")[: room // 2]
        cut = np.zeros(len(pairs), bool)
        cut[worst[bends[worst] > tolerance]] = True
        if not cut.any():
            break
        fresh, count = len(mesh.vertices), len(mesh.faces)
        mesh = _split(mesh, pairs, numbers, cut)
        room -= len(mesh.faces) - count
        more = surroundings.look(mesh.vertices[fresh:], mesh.normals[fresh:])
        enclosed, around, buried = (np.concatenate(two) for two in zip((enclosed, around, buried), more))

    tint = _spread(mesh, _shadow_tint(enclosed, around), buried)
    colors = mesh.colors.copy()
    colors[:, :3] = np.clip(colors[:, :3] * tint, 0, 1)
    mesh = Mesh(mesh.look, mesh.vertices, mesh.faces, mesh.normals, mesh.uvs, colors, mesh.name, mesh.file)
    return _only(mesh, ~_buried_faces(mesh, buried, surroundings))


def _bent_edges(mesh, pairs, enclosed, buried, surroundings, fresh, finest):
    """For every edge: how far the shadow along it is from a blend of its two ends (0 = no need to cut)."""
    a, b = pairs[:, 0], pairs[:, 1]
    chosen = np.nonzero((b >= fresh) & (_lengths(mesh, pairs) > finest * 2))[0]
    a, b = a[chosen], b[chosen]
    # The end inside another solid counts as if it looked like the one outside.
    at_a = np.where(buried[a] & ~buried[b], enclosed[b], enclosed[a])
    at_b = np.where(buried[b] & ~buried[a], enclosed[a], enclosed[b])
    both = buried[a] & buried[b]
    bend = np.zeros(len(chosen))
    for share in (0.5, 0.2, 0.8):
        points = mesh.vertices[a] * (1 - share) + mesh.vertices[b] * share
        normals = _unit(mesh.normals[a] * (1 - share) + mesh.normals[b] * share)
        value, _, hidden = surroundings.look(points, normals)
        off = np.where(both, 1, np.abs(value - (at_a * (1 - share) + at_b * share)))
        bend = np.maximum(bend, np.where(hidden, 0, off))
    result = np.zeros(len(pairs))
    result[chosen] = bend
    return result


def _bent_faces(mesh, pairs, numbers, enclosed, buried, surroundings, fresh, finest):
    """The same for shadows in the middle of a face that do not reach its edges; the longest edge gets the value."""
    lengths = _lengths(mesh, pairs)[numbers]
    chosen = np.nonzero((mesh.faces.max(axis=1) >= fresh) & (lengths.max(axis=1) > finest * 3))[0]
    faces = mesh.faces[chosen]
    known = ~buried[faces]
    # Buried corners take the average of the others.
    average = (enclosed[faces] * known).sum(axis=1) / np.maximum(known.sum(axis=1), 1)
    values = np.where(known, enclosed[faces], average[:, None])
    bend = np.zeros(len(chosen))
    for weights in ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6)):
        points = np.einsum("ijk,j->ik", mesh.vertices[faces], weights)
        normals = _unit(np.einsum("ijk,j->ik", mesh.normals[faces], weights))
        value, _, hidden = surroundings.look(points, normals)
        off = np.where(known.any(axis=1), np.abs(value - values @ weights), 1)
        bend = np.maximum(bend, np.where(hidden, 0, off))
    result = np.zeros(len(pairs))
    np.maximum.at(result, numbers[chosen, lengths[chosen].argmax(axis=1)], bend)
    return result


def _buried_faces(mesh, buried, surroundings):
    """Faces that lie completely inside other solids. Corners alone do not tell: a beam can end in two posts."""
    hidden = buried[mesh.faces].all(axis=1)
    for weights in ((1 / 3, 1 / 3, 1 / 3), (0.5, 0.5, 0), (0, 0.5, 0.5), (0.5, 0, 0.5)):
        places = np.nonzero(hidden)[0]
        if not len(places):
            break
        points = np.einsum("ijk,j->ik", mesh.vertices[mesh.faces[places]], weights)
        normals = _unit(np.einsum("ijk,j->ik", mesh.normals[mesh.faces[places]], weights))
        hidden[places] = surroundings.look(points, normals)[2]
    return hidden


def drop_buried(mesh, surroundings):
    """A mesh without the triangles that lie completely inside other solids."""
    _, _, buried = surroundings.look(mesh.vertices, mesh.normals)
    return _only(mesh, ~_buried_faces(mesh, buried, surroundings))


def _spread(mesh, tint, buried):
    """Corners inside another solid see nothing at all; give them the shade of their visible neighbours instead."""
    unknown = buried.copy()
    pairs = np.concatenate([mesh.faces[:, [0, 1]], mesh.faces[:, [1, 2]], mesh.faces[:, [2, 0]]])
    pairs = np.concatenate([pairs, pairs[:, ::-1]])
    for _ in range(4):
        useful = unknown[pairs[:, 0]] & ~unknown[pairs[:, 1]]
        if not useful.any():
            break
        target, source = pairs[useful, 0], pairs[useful, 1]
        count = np.bincount(target, minlength=len(tint))
        total = np.stack([np.bincount(target, tint[source, i], len(tint)) for i in range(3)], axis=1)
        known = count > 0
        tint[known] = total[known] / count[known, None] * 0.94
        unknown[known] = False
    return tint


# Mesh surgery -----------------------------------------------------------------------------------------------------


def _unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=1, keepdims=True), 1e-12)


def _lengths(mesh, pairs):
    return np.linalg.norm(mesh.vertices[pairs[:, 0]] - mesh.vertices[pairs[:, 1]], axis=1)


def _only(mesh, keep, keep_corners=False):
    """The same mesh with some of its faces, normally without corners nobody uses any more."""
    faces = mesh.faces[keep]
    if keep_corners:
        return Mesh(mesh.look, mesh.vertices, faces, mesh.normals, mesh.uvs, mesh.colors, mesh.name, mesh.file)
    used, numbers = np.unique(faces, return_inverse=True)

    def pick(values):
        return None if values is None else values[used]

    return Mesh(
        mesh.look,
        mesh.vertices[used],
        numbers.reshape(-1, 3),
        pick(mesh.normals),
        pick(mesh.uvs),
        pick(mesh.colors),
        mesh.name,
        mesh.file,
    )


def _edges(mesh):
    """(edges as pairs of corners, for every face the numbers of its edges 0-1, 1-2 and 2-0)."""
    faces = mesh.faces
    pairs = np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1)
    pairs, numbers = np.unique(pairs, axis=0, return_inverse=True)
    return pairs, numbers.reshape(3, -1).T


def _split(mesh, pairs, numbers, cut):
    """Cuts edges in half. Faces that share an edge are always cut together, so nothing tears."""
    # Corners are doubled where colours or normals differ; both sides of such a seam must be cut alike.
    places = np.unique(np.round(mesh.vertices / 1.37e-5).astype(np.int64), axis=0, return_inverse=True)[1].reshape(-1)
    same = np.unique(np.sort(places[pairs], axis=1), axis=0, return_inverse=True)[1].reshape(-1)
    cut = np.bincount(same, cut)[same] > 0

    a, b = pairs[cut, 0], pairs[cut, 1]
    middle = np.full(len(pairs), -1)
    middle[cut] = np.arange(len(a)) + len(mesh.vertices)

    def extended(values, unit=False):
        if values is None:
            return None
        half = (values[a] + values[b]) / 2
        return np.concatenate([values, _unit(half) if unit else half])

    points = extended(mesh.vertices)
    mids = middle[numbers]  # new corner on every edge of every face, or -1
    pattern = (mids >= 0) @ np.array([1, 2, 4])
    out = [mesh.faces[pattern == 0]]
    for i in range(3):  # one edge cut: two triangles
        f, m = mesh.faces[pattern == 1 << i], mids[pattern == 1 << i]
        j, k = (i + 1) % 3, (i + 2) % 3
        out += [np.stack([f[:, i], m[:, i], f[:, k]], axis=1), np.stack([m[:, i], f[:, j], f[:, k]], axis=1)]
    for i, flags in ((1, 3), (2, 6), (0, 5)):  # two edges cut: a tip and a quad, which is split along its shorter side
        f, m = mesh.faces[pattern == flags], mids[pattern == flags]
        before, after = (i + 2) % 3, (i + 1) % 3
        left, right, p, q = m[:, before], m[:, i], f[:, after], f[:, before]
        out.append(np.stack([f[:, i], right, left], axis=1))
        short = np.linalg.norm(points[left] - points[p], axis=1) < np.linalg.norm(points[right] - points[q], axis=1)
        out += [np.stack([left, right, p], axis=1)[short], np.stack([left, p, q], axis=1)[short]]
        out += [np.stack([left, right, q], axis=1)[~short], np.stack([right, p, q], axis=1)[~short]]
    f, m = mesh.faces[pattern == 7], mids[pattern == 7]
    for corners in ((f[:, 0], m[:, 0], m[:, 2]), (m[:, 0], f[:, 1], m[:, 1]), (m[:, 2], m[:, 1], f[:, 2]), m.T):
        out.append(np.stack(list(corners), axis=1))
    normals, uvs, colors = extended(mesh.normals, unit=True), extended(mesh.uvs), extended(mesh.colors)
    return Mesh(mesh.look, points, np.concatenate(out), normals, uvs, colors, mesh.name, mesh.file)
