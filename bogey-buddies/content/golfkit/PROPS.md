# Props: toy models from code

A prop is a small Python function. Every call in it adds a solid twice: as a sculpted mesh with painted shading, and as
ordinary Roblox parts that stand in for it until the art files are uploaded. You design once and get both.

```python
from golfkit.props import prop
from golfkit.shading import CREAM, INK
from golfkit.shapes import lump, orb


@prop("sheep_a", file="clover")          # file = the art file of your world
def sheep_a(p):
    """A sheep with a wind-up key, 4 studs long."""
    curls = [(x, y, z) for z in (-1.0, 0, 1.0) for x, y in ((-0.85, 2.3), (0, 2.85), (0.85, 2.3))]
    p.blob([lump((0, 2.0, 0), (1.15, 0.95, 1.6)), *(lump(at, 0.68) for at in curls)], melt=0.2, triangles=1000, color=CREAM)
    p.blob([lump((0, 2.55, -2.0), (0.52, 0.62, 0.72), rot=(-20, 0, 0))], color=INK, triangles=250)
    p.ball((0.5, 0.36, 0.46), at=(0, 3.15, -1.75), color=CREAM)
    for _ in p.mirror("x"):
        p.cylinder(0.25, 1.3, foot=(0.62, 0, -0.85), color=INK)
        p.cylinder(0.25, 1.3, foot=(0.62, 0, 0.85), color=INK)
        p.ball((0.42, 0.14, 0.24), at=(0.72, 2.85, -1.75), rot=(0, 0, -22), color=INK)
        p.button(0.2, at=(0.24, 2.78, -2.5), rot=(-78, -18, 0), color="FFFFFF", parts=[orb(0.16)])
    turn = p.decor("Spin", (0, 2.4, 0), (0, 0, 1), period=6)
    p.key(1.7, at=(0, 2.4, 1.5), rot=(0, 180, 0), decor=turn)
```

Build and look:

```
cd content && python build.py sheep_a      writes assets/props/sheep_a.json and the art file
node tools/render/sheet.mjs sheep_a --out sheep.png          both versions side by side
node tools/render/sheet.mjs --file core                      every shared prop on one sheet
```

Place it with `hole.place("sheep_a", lane.at(12, side=9, turn=180), scale=1.2)`; props with a tinted part also take `tint="FF8A3D"`.

## Rules worth remembering

- Studs, Y up, right-handed. The origin is on the ground in the middle, the **front faces −Z**. Someone who looks at the
  front has +X on their **left**. Angles are `(x, y, z)` degrees, as in `CFrame.fromOrientation`.
- `lane.at()` faces along the lane, so the front of a prop looks **away** from the players on the tee. Signs, faces and benches
  want `lane.at(distance, side, turn=180)`.
- Nothing visible is thinner than 0.25 studs (strings and wires may be). Edges are bevelled for you.
- A common prop has 200 to 1,500 triangles and up to 14 parts, a hero prop up to 6,000 and 45. `build.py` prints both.
  What costs most: many small buttons, long curved tubes, stars and round outlines.
- Give details that nobody sees from 20 studs `parts=False`.
- Random numbers come from `p.random` only, so that a prop looks the same in every build.
- `p.handmade = 0` switches off the slight crookedness of the whole prop. Do that where the ball touches it or where pieces
  have to join up.
- `p.cave = (middle, radii)` is for a round room that is open to the front: where its wall is. Props between ball and camera
  become see-through; this one only when its wall is, and not as soon as the ball rolls into it.

## Solids

All take `at=(x, y, z)`, `rot=(x, y, z)` and the style words below. `foot=` instead of `at=` places a solid by the middle of its
underside. Round solids stand upright; `axis="x"` or `"z"` lays them down.

| Call | Makes |
|---|---|
| `p.box(size, bevel, taper, bend, twist)` | block with rounded edges. `taper=0.7` narrows the top, `(0.7, 1)` only along x. `bend=40` rolls it up lengthwise, `(40, "x", "y")` along x towards y |
| `p.cylinder(radius, height)` | rod or disc |
| `p.frustum(bottom, top, height)`, `p.cone(radius, height)` | round and narrower at one end |
| `p.ball(radius)` | ball, or an egg with `(rx, ry, rz)`. `detail` 1 to 5 sets the triangles: 20, 80, 180, 320 ... |
| `p.capsule(radius, length)` | rod with round ends |
| `p.torus(radius, thickness)` | ring; `axis` is the direction you look through it |
| `p.lathe([(radius, height), ...])` | anything turned: vases, posts, bells, wheels. Bottom to top along the outside; `smooth=True` for a soft curve; ending where it began makes a ring or bowl |
| `p.prism(outline, depth)` | an outline with thickness: signs, gears, planks. `axis="y"` lays it on the floor, top towards the front; with `axis="x"` the corners are (z, y) |
| `p.sheet(outline, thickness, curl, wave, warp)` | cloth, paper, leaves. `cell` is the size of its folds |
| `p.tube(points, radius)` | rope, pipe, stem, arm; one radius, or one per point; `smooth=False` for straight pieces, `closed=True` for a loop |
| `p.blob([lump(...), limb(...)], melt, triangles, floor, bumpy)` | balls and limbs melted together: foliage, clouds, snow, clay animals |
| `p.facets(points, faces)` | sharp creases: folded paper, crystals, cut stones. Without `faces` the tightest skin around the points |

Outlines are lists of `(x, y)` or ready ones from `golfkit.shapes`: `star(radius, inner, points)`, `chevron(width, depth, thickness)`,
`rounded(width, height, radius)`, `gear(radius, teeth)`, `heart(radius)`, `softened(corners, radius)`. Shapely polygons work too, holes included.

`lump(at, radius, rot, color)` is a ball or egg, `limb(start, end, radius, end_radius, color)` an arm or neck. Their colours blend.

### Ready-made details

| Call | Makes |
|---|---|
| `p.planks(size, count, run, across, uneven)` | boards side by side that fill a box |
| `p.shingles(width, height, rows, count, taper)` | a roof surface in X/Y, outside towards +Z, lower edge at y = 0 |
| `p.button(radius, holes=4)`, `p.peg(radius)` | sewn-on button and wooden peg, both face up; `rot=(-90, 0, 0)` puts them on a front |
| `p.stitches(points, closed)` | dashed line of thick thread |
| `p.key(size)` | wind-up key that sticks out towards −Z |
| `p.text3d("HOLE 3", size)` | chunky letters that stand on `at` and are read from the front |

## Style words

Give them to a solid, or to `with p.group(at, rot, scale, **style):` for everything inside.

| Word | Meaning |
|---|---|
| `color`, `gradient=(bottom, top)` | "RRGGBB". Without a gradient a gentle one is made |
| `look` | `painted` (default), `gloss`, `metallic`, `neon`, `glass`, or a texture: `timber`, `planks`, `fabric`, `stone` ... (CONTENT_FORMAT.md, Looks). `grain="x"` turns the pattern, `tile` changes its size |
| `material` | Roblox material of the part version, if the look's own does not fit: `"Wood"`, `"Metal"`, `"Fabric"`, `"Slate"` |
| `tint=True` | takes the tint of the placement; `color` is what it has without one. `tint=0.4` is the same in a dark shade: 40 % of it |
| `solid="Wood"` | the ball bounces off it (names in Surfaces.luau); `power` for surfaces that push |
| `decor=number` | moves with a motion from `p.decor()` |
| `wobble`, `vary` | handmade look: crooked by 0.01 to 0.03, colour off by 0.02 to 0.05 |
| `warp=function` | bends the mesh by hand, points → points |
| `parts=False`, `mesh=False` | only in one version |
| `parts=[...]` | an own part version: `block(size, at, rot)`, `rod(radius, height, ...)`, `orb(radius, ...)`, `wedge(size, ...)`, `*triangle(corners, depth)`, relative to the solid |
| `piece="cloth"` | own name for the piece, when the game must find it |

The toy box colours are in `golfkit.shading`: `CREAM RED SUN SKY WOOD CORK LEAF TEAL BERRY NIGHT INK BRASS TIN`; `shade(color, light, warm)` makes
a colour lighter or warmer.

## Repeating, moving, glowing

- `for i in p.array(5, (1.2, 0, 0)):` in a row, centred. `for i in p.repeat_circle(8, radius=3):` around the upright axis.
  `for side in p.mirror("x"):` as written, then mirrored. Work inside the loop as if there were one.
- `p.decor("Spin" | "Swing" | "Slide" | "Flow", pivot, axis, period, amount)` moves looks, never what the ball touches. Obstacles that
  move are gadgets.
- `p.light(at, color, range)`, `p.effect("chimney_smoke", at)`, `p.sound("fan", at)`: names in CONTENT_FORMAT.md. A hole may have
  8 lights, 10 effects and 4 sounds in all, so use them where they count.
- `p.solid("Box", "Wood", size, at, rot)` is an invisible solid for the ball, simpler than the visible shape.

## Shared props (art file `core`)

Sizes are width x height x depth in studs.

| Prop | Size | |
|---|---|---|
| `arrow_sign` | 4 x 5.4 x 1.4 | tint. Points to the right of someone who looks at its front; turned by 180 degrees it points left |
| `number_sign_1` … `number_sign_9` | 3 x 6.5 x 1.4 | tint. Turn its front to the players: the part version has no number on its back |
| `lamp` | 2.2 x 7.9 x 3.8 | tint, light. The arm reaches out to the front |
| `lantern` | 1.5 x 2.4 x 1.5 | tint, light. Put it on things, or hang it up |
| `bench` | 5.1 x 3.4 x 2.7 | tint. One looks out over the front |
| `arch` | 14 x 12.7 x 1.7 | tint. Gateway over a lane: 11 studs between the posts, at least 7.5 high. Posts are solid |
| `fence_4` | 4 x 2.6 x 0.6 | pieces join every 4 studs |
| `steps` | 4 x 2.4 x 3.8 | three steps that climb towards the back; solid |
| `crate`, `barrel` | 2.6 cube, 2.4 x 3 | solid, the ball bounces off; stars on the front and back of the crate |
| `bunting_8` | 8 x 2.1 | hangs from (−4, 0, 0) and (4, 0, 0), so place it at the height of its ends |
| `balloon_bunch` | 3.9 x 8.4 x 3.7 | sways |
| `cloud_a`, `cloud_b`, `cloud_c` | 14.6, 9.2 and 21.7 wide | cotton wool, for the sky around the island |
| `paper_star` | 3 x 2.8 x 0.8 | tint. 68 triangles, scatter freely |
| `button_big` | 3.2 across, 0.5 high | tint. Lies face up |
| `windup_key` | 3 x 1.4 x 1.8 | turns. Its origin is where it enters something, it sticks out towards the front |

`place(..., solid=False)` leaves out the solids of a prop that stands where no ball can go.

The game places these itself: `cup`, `flag` (pieces `pole`, `cloth`, `cloth_star`), `tee_marker`. The kit adds the stand for the spectators: `gallery_<course>` in the five worlds,
`gallery` elsewhere (`props/core_stands.py`).

Machines such as boosters, windmills and cannons, and the functions that put them on a hole, are in `PROPS_gadgets.md`.

## Art files

`build.py` collects the meshes of all props and holes of a world in `assets/art/bogey_<file>.glb` and notes them in `index.json`
(`golfkit/glb.py`). `core` also carries every texture and picture. The limits are 10,000 triangles for a mesh and 20 MB for a file; the
build stops when one is passed.
