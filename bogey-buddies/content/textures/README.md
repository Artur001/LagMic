# Textures and pictures

Everything here is painted by our own code: `python -m textures.build` (from `content/`) writes `assets/textures/`,
`assets/images/` and `assets/looks.json`. Building twice gives identical files.

## Conventions

- **V grows upwards**: v = 0 is the bottom row of a picture, u = 0 its left edge, as in Blender. glTF counts from the top, so
  the exporter has to flip V. Normal maps are OpenGL style (green = up in the picture).
- **Grain runs along V**: planks, timber, bark and hay lie upright in the picture. Shingles point down, the layers of `rock` and
  `dirt` are level.
- `studs` in `looks.json` is the size of one tile. Textures of tintable looks are nearly white.
- `shade` is a strip: v = 0 at the wall, where it is darkest, v = 1 where it has faded out; u runs along the wall. `blob` is one
  round shadow for a square from (0, 0) to (1, 1). Both need `Transparency` 0.02 on the MeshPart, or Roblox shows hard edges.
- `lava_emissive` is a grey mask: Roblox multiplies it with the colour map.
