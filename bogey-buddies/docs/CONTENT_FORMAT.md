# Content format

Holes, props and textures are written in Python (`content/`), built into plain files (`assets/`), and read by the
game, the solver and the preview renderer. This page is the contract between them.

```
content/  →  assets/holes/<hole>.json        one playable hole
             assets/props/<prop>.json        one decoration or gadget, reusable
             assets/courses/<course>.json    nine holes, lighting, music
             assets/looks.json               materials by name
             assets/art/index/<file>.json    which meshes and pictures are in an art file, and where
             assets/art/bogey_<file>.glb     meshes and textures for Studio's Import 3D
```

Rojo turns every JSON file into a ModuleScript that returns the table, so nothing has to be parsed at run time.
Roblox takes at most 200,000 characters per script. `tools/check.sh` fails when a file comes too close to that.

## Two ways to look at the same hole

A new Roblox game cannot show own meshes and textures until its owner has uploaded them. So every visible thing exists
twice, made from one source:

- **Mesh version**: sculpted meshes and our own textures. Used as soon as the art files were imported in Studio.
- **Part version**: ordinary Roblox parts with built-in materials. Always works, and fills in for any mesh that is missing.

The game decides piece by piece, so a failed upload never leaves a hole in the scenery.

## Conventions

- Units are studs, Y is up, right-handed, like Roblox. A hole's origin is its own; the tee sits near it and the hole
  usually runs towards −Z.
- A **frame** is `[x, y, z, rx, ry, rz]`, angles in degrees:
  `CFrame.new(x, y, z) * CFrame.fromOrientation(rad(rx), rad(ry), rad(rz))` (matrix `Ry · Rx · Rz`).
- Colours are `"RRGGBB"`.
- Every index counts from 1, as in Luau.
- Numbers are rounded to 3 decimals. Names use `a-z 0-9 _` only.
- Fields marked *opt.* may be missing.

## Hole

```jsonc
{
  "format": 1,
  "id": "clover_1", "course": "clover", "index": 1,
  "name": "Warm Welcome", "par": 2,
  "hint": "Bank it off the left rail.",          // opt., one short line
  "physics": { },                                // everything the ball can touch, see below
  "terrain": { },                                // opt., the land around the hole
  "path": [[x, y, z], ...],                      // best route on the floor, tee to cup, a point every 3 to 5 studs
  "gallery": [x, y, z, rx, ry, rz, width, depth],// the stand for the avatars; floor centre, front (−Z) faces the hole. The prop is `gallery_<course>`
  "flyover": [[ex, ey, ez, tx, ty, tz], ...],    // 3 to 6 camera eye/target pairs, cup first, behind the tee last
  "art": { "paints": [], "movers": [], "pieces": [], "props": [], "lights": [], "effects": [], "sounds": [] },
  "solver": { }                                  // opt., what the solver found out, see below
}
```

### physics

```jsonc
{
  "gravity": 1,                                  // opt., multiplier
  "tee": [x, y, z], "look": [0, 0, -1],          // on the floor; first aim direction
  "cup": [x, y, z], "cupUp": [0, 1, 0],          // centre of the lip, on the floor
  "killY": -30, "boundsMin": [], "boundsMax": [],// leaving this box means out of bounds
  "verts": "0 0 4000 250 0 0 ...",               // x, y, z of every vertex, see below
  "tris": "1 2 3 1 2 0 2 0 ...",                 // for every triangle three vertex numbers and a surface number
  "surfaces": ["Turf", "Wall", "Sand"],          // names from src/shared/Physics/Surfaces.luau
  "solids": [{ "shape": "Box", "surface": "Bumper", "pos": [], "right": [], "up": [], "half": [], "power": 1, "mover": 2 }],
  "movers": [{ "kind": "Spin", "pivot": [], "axis": [], "period": 4, "amount": 0.8, "phase": 0.25, "dwell": 0.2 }],
  "zones": [{ "kind": "Portal", "pos": [], "right": [], "up": [], "half": [], "power": 60, "link": 2 }]
}
```

**Packed lists**: `verts` and `tris` are text, to keep the files short. They hold whole numbers, `verts` in thousandths of a
stud. Every number is the difference to the same number of the vertex or triangle before. `content/golfkit/packed.py` and
`HoleData.luau` read them; holes made by hand may use plain lists, with `verts` in studs.

**Triangles** are solid from the front only. Corners run counter-clockwise seen from the side the ball is on. Neighbouring
triangles share corners exactly. Floors, rails, ramps, bowls, loops and tubes are triangles.

**The cup** needs no hole in the physics floor: within 2.3 studs of its centre the simulation uses its own flat ring and
shaft. The floor there must be flat, and nothing else may stand inside that circle.

**Solids** are `Box`, `Wedge`, `Cylinder` or `Ball`. `right` and `up` are the part's axes, `half` half its size; a cylinder's
axis is `right`, a wedge has its tall side at the back (+Z) and its slope facing up and forward (−Z), as in Roblox. Use
solids for anything that moves, and for surfaces that push: `Bumper`, `Trampoline`, `Boost`, `Conveyor` act along the
solid's front (−Z) with `power`. Triangles cannot do that.

**Movers** follow a fixed function of time, see `Motion.luau`. `Spin`: `axis`, `period` seconds per turn, negative turns the other
way. `Swing`: `axis`, `amount` in radians to each side. `Slide`: there and back, `axis` is the whole travel vector. `Flow`:
steady travel along `axis`, then back to the start at once (belts, trains that vanish in a tunnel). `phase` 0 to 1 shifts the
start, `dwell` is the share of a cycle a slide waits at the ends. A solid or piece that belongs to a mover is described
in its rest position.

**Zones** are boxes: `Water`, `Out`, `Wind` (pushes along the front, `power` studs/s²), `Portal` (to the zone `link`, leaves along
that zone's front), `PortalExit`, `Cannon` (fires along its own front with speed `power`; with a `link`, from that exit and with the exit's `power`), `Magnet`,
`Gravity` (multiplier `power`).

### solver

```jsonc
{
  "best": 2,                                     // fewest strokes that a careful player needs
  "ace": false,                                  // whether a fair hole in one exists (one that forgives small mistakes)
  "average": 2.3,                                // strokes of a casual player
  "lines": [[352.1, 0.47], ...],                 // good first shots: heading in degrees (0 = -Z, clockwise from above), power 0 to 1
  "bold": { "strokes": 1, "heading": 31.8, "power": 0.486, "chance": 0.94 }  // what the game asks for as the bold line
}
```

`bold` is the score that earns the stamp of a hole. It is one stroke when somebody who has been shown the line makes it in at least one of four tries at the
best moment, with small human mistakes (1 degree, 4 % power, 0.15 s). `heading` and `power` are that line, `chance` is how often it works. Otherwise `strokes`
is the fewest known, at least 2, and the other three fields are missing. `rosim tools/solve.luau <holes> --bold --write` works out only this block.

Written by `tools/solve.luau --write`. Bots use the lines. Building a hole again keeps the block as long as nothing the
ball can touch has changed; otherwise run the solver again.

### terrain

A height map with one column every 4 studs. It becomes Roblox terrain, and a ball that lands on it is out of bounds.

```jsonc
{
  "x0": -78, "z0": -142, "nx": 41, "nz": 55,     // first column centre; x0 and z0 are 2 more than a multiple of 4
  "top": [ -25, ... ],                           // nx * nz heights in tenths of a stud, x runs fastest; -9999 = no land
  "under": [ ... ],                              // opt., underside of a floating island, same layout
  "mats": ["Grass", "Rock"], "mat": [1, ...],    // Roblox terrain material per column
  "water": -4.5,                                 // opt., height of the water surface
  "sea": true                                    // opt., the water goes on to the horizon
}
```

Land must stay at least 1 stud below every playable surface above it, and may not rise over a lane.

### art

A **piece** is one mesh, or the parts that stand in for it.

```jsonc
{
  "name": "turf",
  "mesh": "clover_1_turf",                       // opt., name in the art files; missing = only the parts exist
  "look": "turf",                                // material, see Looks
  "color": "6FBF5A",                             // opt., tint of a textured look
  "at": [x, y, z, rx, ry, rz],                   // opt., default is the origin
  "mover": 2,                                    // opt., rides on physics mover 2
  "decor": 1,                                    // opt., moves with entry 1 of this file's own "movers" (looks only)
  "tint": true,                                  // opt., takes the tint of the prop placement
  "parts": [["B", x, y, z, rx, ry, rz, sx, sy, sz, paint], ...]   // may be empty: then the piece exists as a mesh only
}
```

Pieces whose name starts with `land` are the sculpted ground of the diorama. Their `parts` are empty, because Roblox terrain
stands in for them; with the art imported the mesh replaces the terrain.

Part shapes: `B` block, `W` wedge, `C` cylinder (axis along its X), `S` ball or ellipsoid, `K` corner wedge. Positions are relative to
`at`. `paint` points into `paints`: `["RRGGBB", "RobloxMaterial", transparency, reflectance]`, the last two *opt.*

`movers` in `art` (and in props) use the same fields as physics movers but only move decoration.

A **prop placement**: `{ "prop": "oak_a", "at": frame, "scale": 1.2, "mover": 1, "decor": 1, "tint": "FF8A3D", "detail": true }`. Everything but
`prop` and `at` is optional. `detail` marks small extras that weak devices may leave out.

**Lights** `{ "at": [x, y, z], "color": "FFB35C", "range": 16, "brightness": 1.2 }`, **effects** `{ "at": frame, "effect": "torch", "scale": 1, "color": "FFFFFF" }`,
**sounds** `{ "at": [x, y, z], "sound": "fan", "range": 40 }`; each may have `mover` or `decor`.

Effect names: `torch candle chimney_smoke steam sparks embers fireflies pollen leaves bubbles mist splash_idle snow_gust ice_glitter magic_dust
portal wind cannon_fuse stardust ghost_wisp confetti_idle`.

The game adds the cup, the flag, the balls and the tee marker by itself.

## Prop

```jsonc
{ "format": 1, "name": "oak_a", "size": [9.5, 13, 9], "paints": [], "movers": [], "pieces": [], "lights": [], "effects": [], "sounds": [] }
```

Same fields as `art`. The origin is on the ground in the middle of the prop, its front faces −Z.

`"cave": [x, y, z, rx, ry, rz]` *opt.*: a round room that is open to the front; middle and radii of its wall, which is only
there in the back half. It becomes see-through when the wall is between ball and camera; other props do when their box is.
Such a prop is placed without a `scale`.

## Looks

`assets/looks.json`: name → `{ "texture": "turf", "material": "Grass", "studs": 8, "transparency": 0, "reflectance": 0 }`.

- `texture` *opt.*: our own colour, normal and roughness maps. Textures of tintable looks are nearly white, the tint gives the colour.
- `material`: the Roblox material used for meshes without the texture, and the usual one for parts.
- `studs`: size of one texture tile in the world. Mesh UVs are already in tiles.

Looks without a texture use the mesh's vertex colours, which carry painted colours, soft gradients and baked shading.

| Look | Texture | For |
|---|---|---|
| `painted`, `gloss`, `metallic`, `neon`, `glass` | – | vertex colours on SmoothPlastic, Plastic, Metal, Neon, Glass |
| `clear` | – | vertex colours one sees through much better than through `glass`: bubbles, ice around a ball |
| `turf`, `rough` | tintable | lanes, longer grass |
| `planks`, `fabric`, `shingles`, `panels`, `tiles` | tintable | painted boards, canvas, roofs, space hull, floor tiles |
| `timber`, `bark`, `hay` | own colour | rails, logs, straw |
| `stone`, `cobble`, `brick`, `rock`, `dirt`, `moon` | own colour, light tint | walls, paths, cliffs, diorama sides, space ground |
| `sand`, `snow`, `ice`, `lava`, `water` | own colour | special ground |
| `metal` | tintable | tin, gold, copper |
| `shade`, `blob` | black with alpha | soft contact shadows along edges and under props; meshes only |

## Art files

There is one index per art file, for example `assets/art/index/core.json`. A world with many meshes is spread over several
files (`cove`, `cove_2`), because Studio takes at most 20 MB at once.

```jsonc
{
  "format": 1,
  "files": { "core": { "root": "bogey_core", "paint": "804020", "probes": { "o": [0,0,0], "x": [10,0,0], "y": [0,5,0], "z": [0,0,20] } } },
  "meshes": { "oak_a_body": { "file": "core", "at": [x, y, z], "center": [cx, cy, cz], "size": [sx, sy, sz], "tris": 1240 } },
  "looks":  { "turf": { "file": "core", "mesh": "look_turf" } },
  "images": { "icon_coin": { "file": "core", "mesh": "image_icon_coin" } }
}
```

In a `.glb` every mesh is its own node, laid out on a shelf at `at` so it can be looked at. `center` and `size` describe the mesh's
bounding box around its own origin. `looks` and `images` point to small carrier meshes: the game copies their SurfaceAppearance,
or reads the picture's id from it. The four probe cubes sit at known places, so the game can work out how Studio turned
and scaled the import.

**Painted colours.** What is painted onto a mesh stands in its vertex colours (`COLOR_0`), as the same sRGB numbers that are used everywhere else. The glTF
standard says these numbers are linear, but what we found about Studio (little, see `RESEARCH.md`) says that it shows them as they are; linear numbers
would come out far too dark. The probe cubes are painted in one known colour (`paint` in the index). In Studio the game reads it back from the imported cube and
says in the output whether it is right. If it is not, `tools/paint.html` rewrites the files, and `golfkit/glb.py` is the place to change it for good.

A flat sheet gets a tiny foot under it, because Studio wants every mesh to have a volume.

## Course

```jsonc
{
  "format": 1, "id": "clover", "name": "Clover Hills", "tagline": "One short line", "difficulty": 1,
  "holes": ["clover_1", "clover_2"],
  "music": "music_clover", "ambience": "meadow", "air": "pollen", "cover": "cover_clover",
  "flag": "FF6B6B", "accent": "FFCA3A", "titleFont": "LuckiestGuy",
  "lighting": { "Lighting": { }, "Atmosphere": { }, "Clouds": { }, "Bloom": { }, "ColorCorrection": { }, "SunRays": { }, "Sky": { }, "Terrain": { }, "Workspace": { } },
  "terrainColors": { "Grass": "6FA84F" },
  "painted": { "sky": "clover", "Clouds": { "Enabled": false } }
}
```

Lighting values are property names with plain JSON values; colours as `"RRGGBB"`, vectors as `[x, y, z]`.
`air` names what drifts through the air: `pollen`, `snow`, `spray`, `fireflies` or `stardust`.

`painted` is the sky we have drawn ourselves: six pictures called `sky_clover_ft`, `_bk`, `_lf`, `_rt`, `_up` and `_dn` (`python -m textures.build sky_clover`
in `content`). As soon as all six are imported they are shown, and the other tables in `painted` take the place of the same values in `lighting`, because
clouds and haze are in the picture already (so haze, clouds, stars, sun and moon should be 0 or off in `painted`). Until then the course has Roblox's own sky.
A sky also lights the course: compare felt, rails and ball before and after changing one.

The clubhouse (`assets/holes/clubhouse.json`) is a hole without `physics`, `path` and `flyover`. Instead it has
`"walk": [["B", x, y, z, rx, ry, rz, sx, sy, sz], ...]` (invisible parts avatars stand on) and `"spots": { "spawn": [frame, ...], "podium": [frame × 3], "beside": [frame × 2], "board": frame }`: where the first three stand, the next two (small steps beside the podium) and all others.

## Budgets

| Per hole | Limit |
|---|---|
| Collision triangles | 4,000 |
| Parts, if no mesh is available, props included | 900 |
| Triangles drawn | 150,000 |
| Prop placements | 160 |
| One mesh | 10,000 triangles |
| Hole file | 250 KB |
| Lights / looping sounds / effects | 8 / 4 / 10 |
