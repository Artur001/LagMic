# Textures and pictures

Everything here is painted by our own code: `python -m textures.build` (from `content/`, about six minutes) writes
`assets/textures/`, `assets/images/` and `assets/looks.json`. `python -m textures.build turf emblem sky_manor` paints only what
starts with these words, `--list` prints all names. Building twice gives identical files.

| File | What |
|---|---|
| `fields.py`, `material.py` | seamless number fields; how a material becomes colour, normal and roughness pictures |
| `ground.py`, `made.py` | the materials |
| `preview.py` | renders a material on a sphere, a box and a large floor (Blender) |
| `ink.py`, `icons.py`, `sprites.py` | paper cut-outs: icons, particles, beams, patterns |
| `relief.py`, `emblems.py`, `logo.py` | felt, thread, buttons and golf balls: course badges and the logo |
| `skies.py` | painted skyboxes |

## Adding one

- Material: a function with `@material(name, studs)` in `ground.py` or `made.py`, plus its closest Roblox material in `ROBLOX` in `build.py`.
- Icon: a function with `@icon` in `icons.py`. Append it: the order gives the place on the sheet (9 x 9 cells of 112 pixels, there is
  room for 81; the game knows the size of a cell, too). Check it at 32 pixels and in one colour.
- Badge: a function with `@emblem(rim colour)` in `emblems.py`, one big thing in the middle, readable at 48 pixels.
- Sky: a function with `@sky` in `skies.py` that turns directions into colours.

## Conventions

- **V grows upwards**: v = 0 is the bottom row of a picture, u = 0 its left edge, as in Blender. glTF counts from the top, so
  the exporter has to flip V. Normal maps are OpenGL style (green = up in the picture).
- **Grain runs along V**: planks, timber, bark and hay lie upright in the picture. Shingles point down, the layers of `rock` and
  `dirt` are level.
- `studs` in `looks.json` is the size of one tile. Textures of tintable looks are nearly white.
- `shade` is a strip: v = 0 at the wall, where it is darkest, v = 1 where it has faded out; u runs along the wall. `blob` is one
  round shadow for a square from (0, 0) to (1, 1). Both need `Transparency` 0.02 on the MeshPart, or Roblox shows hard edges.
- `lava_emissive` is a grey mask: Roblox multiplies it with the colour map.
- `icons.json`: name to [column, row], counted from 0. `icons` is white and shaded, for any tint; `icons_color` has the same cells.
- `beam_arrow` and `beam_dash` repeat upwards, the arrow points up.
- Skies are JPEG, everything else in `assets/images/` is PNG. `sky_<name>_{ft,bk,lf,rt,up,dn}` fit the properties of the same
  name; the big things (planet, moon) hang in front, towards -Z, where holes run. Do not turn them with `SkyboxOrientation`: sun and
  moon in the paint stand where the light of the course comes from.
- `skies.py` holds the colours, `stages.py` the solid things (clouds, hills, islands), `diorama.py` the tools for them. The solid things
  are rendered, which takes some minutes per sky; the result stays in `build/skies/` until one of the two files changes, so that
  colours can be tried out quickly. Whoever changes a sky compares felt and rails before and after: the picture is also a light.
