"""The one mesh type everything is made of."""

from dataclasses import dataclass, field, replace

import numpy as np

from . import frames


@dataclass
class Mesh:
    """Triangles with one look (material).

    Front faces run counter-clockwise. Vertices are split where normals, texture positions or colours differ.
    """

    look: str
    vertices: np.ndarray  # (n, 3) studs
    faces: np.ndarray  # (m, 3) vertex numbers, from 0
    normals: np.ndarray | None = None  # (n, 3)
    uvs: np.ndarray | None = None  # (n, 2) in texture tiles, needed by looks with a texture
    colors: np.ndarray | None = None  # (n, 4) sRGB 0..1, needed by looks without one
    name: str = ""  # name in the art files, a-z 0-9 _
    file: str = "core"  # which art file it goes to

    def __post_init__(self):
        self.vertices = np.asarray(self.vertices, float).reshape(-1, 3)
        self.faces = np.asarray(self.faces, np.int64).reshape(-1, 3)

    @property
    def bounds(self):
        return self.vertices.min(axis=0), self.vertices.max(axis=0)

    def transformed(self, matrix):
        """A moved copy. Mirroring matrices keep the outside outside."""
        rot = matrix[:3, :3]
        normals = None
        if self.normals is not None:
            normals = self.normals @ np.linalg.inv(rot)
            normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
        faces = self.faces[:, ::-1] if np.linalg.det(rot) < 0 else self.faces
        return replace(self, vertices=frames.apply(matrix, self.vertices), faces=faces.copy(), normals=normals)


def merge(meshes, name="", file="core"):
    """Joins meshes of the same look into one."""
    meshes = [m for m in meshes if len(m.faces)]
    if not meshes:
        raise ValueError("nothing to merge")
    if len({m.look for m in meshes}) > 1:
        raise ValueError("only meshes with the same look can be merged")
    offsets = np.cumsum([0] + [len(m.vertices) for m in meshes[:-1]])

    def join(attribute):
        parts = [getattr(m, attribute) for m in meshes]
        if all(p is None for p in parts):
            return None
        if any(p is None for p in parts):
            raise ValueError(f"some meshes lack {attribute}")
        return np.concatenate(parts)

    return Mesh(
        look=meshes[0].look,
        vertices=np.concatenate([m.vertices for m in meshes]),
        faces=np.concatenate([m.faces + o for m, o in zip(meshes, offsets)]),
        normals=join("normals"),
        uvs=join("uvs"),
        colors=join("colors"),
        name=name,
        file=file,
    )
