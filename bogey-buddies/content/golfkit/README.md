# golfkit: how to build a hole

A hole is a Python function. It draws lanes, puts land under them and scenery on the land; the kit turns that into the
collision the physics uses, sculpted meshes, a version made of plain Roblox parts, terrain, a camera flight and a place for
the spectators. This page is all you need to start. Three more pages have the details when you want them:

- [README_decks.md](README_decks.md): lanes, rails and tracks in depth, with speeds and distances that were measured.
- [PROPS_gadgets.md](PROPS_gadgets.md): boosters, bumpers, windmills, gates, cannons, portals ... with measured numbers.
- [PROPS.md](PROPS.md): the shared scenery, and how to make your own props.

## Build and look

```bash
cd content
python build.py clover_3 --no-art    # seconds: the hole, its checks, no meshes
python build.py clover_3             # the same with the sculpted meshes
python build.py clover               # a course; without names: everything
cd ..
node tools/render/hole.mjs clover_3 --all-views                      # sculpted
node tools/render/hole.mjs clover_3 --all-views --version parts      # what players see before the art files are uploaded
rosim tools/solve.luau assets/holes/clover_3.json --quick            # can it be finished, and in how many strokes?
```

`python` has to have the packages of `content/requirements.txt`; `tools/setup.sh content` makes one that does, in
`~/.cache/bogey-buddies/venv/bin`.

Holes live in `content/courses/<course>.py` (or in files of the package `content/courses/<course>/`), props in
`content/props/`. `build.py` prints errors and hints with the place where they are. Errors must go; hints are worth a look.
`--quick` leaves out the test rolls. The worlds are `clover`, `frost`, `cove`, `manor` and `nebula`.

## A complete hole

This is `courses/sample.py`. It builds and passes the checks. `build.py sample` puts it into `build/lab/`, once for every
world (`sample_1` is clover), then `node tools/render/hole.mjs sample_1 --assets build/lab --course assets/courses/clover.json --all-views`.

```python
from golfkit import outline
from golfkit.course import hole


@hole("sample_1", "Round the Pond", par=2, hint="Past the flowers, then up the hill.")
def round_the_pond(h):
    # The lane: straight, a left bend that climbs a hill, a right bend, and a round green at its end.
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(22).left(80, 14, rise=2.5, bank=6).right(80, 12).straight(5)
    deck.circle(*lane.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1, dish=0.4)

    # Things to play with: a flower bed to go around, a soft hump, a bunker beside the green.
    deck.cut(outline.ellipse(*lane.xz(15, -1), 1.4, 2.6))
    lane.hump(50, 10, 0.4)
    deck.patch(outline.ellipse(*lane.xz(-4, 5.5), 2.6, 3.4, lane.heading(-4)), "Sand")

    # The land: a pond in the bend and a hill behind the green.
    pond = outline.blob([(8, -24), (14, -28), (13, -38), (6, -40), (1, -34), (3, -27)])
    back = lane.xz(-1)
    h.island(ponds=[pond], hills=[(back[0] - 6, back[1] - 20, 13, 4)])

    # Scenery: a sign at the tee, a few crates, small things strewn over the grass.
    h.stand("number_sign_1", *lane.xz(6, side=-7.5), turn=160)
    h.scatter("crate", 3, clumps=1, scale=(0.7, 1.1))
    h.scatter(["button_big", "paper_star"], 9, scale=(0.5, 0.8), keep_off=3)
    h.sound("water_flow", (8, -2, -32))
```

The order matters: first decks and tracks, then everything that moves the ball, then `h.island()`, then scenery. After
`island()` the lanes are fixed.

## Directions and frames

- X points right, Y up, **the way ahead is −Z**. Heading 0 looks along −Z, positive headings turn left (90 looks along −X).
- A **frame** is `(x, y, z, rx, ry, rz)`: a place and a direction. Its front is the way the ball travels. You rarely write one:
  `lane.at(distance)`, `deck.at(x, z)` and `track.at(distance)` give them.
- One stud is a ball's diameter. Heights in this file mean the floor.

## Lanes and decks

A **deck** is one connected floor with rails around its edge. Lanes and greens on it melt together; its rails, seams and body
follow. Two floors that lie above each other need two decks.

| `h.` | |
|---|---|
| `deck(y=0, rail_height=None, surface="Turf", corner=2, blend=5, rails=True)` | a new deck. `rails=None`: no rails. `blend`: how long slopes take to begin and end. `felt=("RRGGBB", "RRGGBB")` changes the colours |

| `deck.` | |
|---|---|
| `lane(start=(0, 0), heading=0, width=8, ends="straight")` | a lane from a point, or from the `end()` of a lane or track. `ends="round"` for half circles |
| `path([(x, z), ...], width=8, radius=8)` | a lane through corner points; `(x, y, z)` sets heights |
| `circle(x, z, radius)`, `ellipse(...)`, `rect(x, z, width, length, heading)`, `polygon(points)`, `blob(points)` | greens and yards; level with the lane they touch, or `y=` |
| `cut(shape)` | a hole in the floor with a rail around it: flower beds, islands, bites out of the edge |
| `patch(shape, "Sand")` | other ground: `Sand`, `Rough`, `Mud`, `Ice`, `Wood`, `Stone`, `Metal` |
| `open(shape)` | no rail where the edge runs inside the shape: the ball can drop off there |
| `rail(shape, height)` | another rail height there, 0.9 to 3 |
| `hill(x, z, radius, height)`, `bowl(x, z, radius, depth)` | round and soft |
| `ridge(x0, z0, x1, z1, width, height)` | a long hill, or a valley with a negative height |
| `slope(heading, degrees, shape)` | tilts a part of the floor, rising towards the heading |
| `terrace(x, z, heading, rise, over=3)` | everything beyond the line lies higher |
| `waves(shape, heading, length, height)`, `raise_by(function, shape)` | waves; any height you can compute |
| `funnel(x, z, radius, depth, hole=1.5, drop=6)` | a coin funnel that drops the ball through a pipe; build a deck below |
| `tee(x, z, heading)`, `cup(x, z, dish=0)` | if they are not on a lane. `dish` makes a shallow bowl around the cup |
| `at(x, z, heading=0, lying=False)` | a frame on the floor |

| `lane.` (each returns the lane, so chain them) | |
|---|---|
| `straight(length, rise=0)` | straight on, climbing `rise` studs |
| `left(degrees, radius, rise=0, bank=0)`, `right(...)` | an arc; the radius is that of the lane's middle, `bank` lifts the outer edge by degrees |
| `widen(to, over=6)` | changes the width on the way |
| `to(target)` | an arc, a straight and an arc to a point or to another lane's `start()` |
| `hump(distance, length, height)`, `waves(first, last, count, height)` | bumps across the whole lane |
| `tee(distance=3)`, `cup(distance=-4, side=0, dish=0)` | |

| `lane.` to find places | |
|---|---|
| `at(distance, side=0, up=0, turn=0, lying=False)` | a frame on the floor; negative distances count from the end, `side` is studs to the right, `lying=True` follows the slope |
| `xz(distance, side=0)`, `heading(distance)` | the same as a point and a direction, for shapes |
| `stretch(first, last, side=None)` | that part of the lane as a shape, for `open`, `rail` and `patch`; `side="left"` is only that edge |
| `start()`, `end()`, `length` | tips to go on from |

Shapes for `cut`, `patch`, `ponds` and so on: `from golfkit import outline`, then `outline.circle(x, z, radius)`,
`ellipse(x, z, width_radius, length_radius, heading)`, `rect(...)`, `polygon(points)`, `blob(points)`, `grow(shape, studs)`.
Join them with `|`, cut them with `-`.

## Tracks: what leaves the floor

`from golfkit import track`. A track starts at the `end()` of a lane or track and is laid like a lane (`straight`, `left`,
`right`, `to`); its `end()` starts the next one. The rails of decks open by themselves. Posts grow below everything that
hangs high above land or sea.

| `track.` | |
|---|---|
| `bridge(h, start, width=None, rail_height=None, rails=True)` | a lane in the air; may cross above others |
| `helix(h, start, turns=1.5, radius=9, drop=8, side="left")` | a spiral; at least 4.5 studs of drop for each turn |
| `halfpipe(h, start, radius=4)` | a U-shaped lane |
| `wall_ride(h, start, degrees, radius)` | a bend whose outer edge curls up to a wall |
| `tube(h, start, radius=1.9, down=0)` | a closed pipe with a glass roof |
| `loop(h, start, radius=6, side="right")` | a looping with its booster; comes out beside itself |
| `jump(h, start, angle=20, speed=45)` | a ramp with its booster; build the next deck around `jump.lands(y)` |

```python
ramp = track.jump(h, lane.end(), angle=20, speed=50)
x, y, z = ramp.lands(2)[:3]                      # where the ball comes down on a floor at height 2
green = h.deck(y=2).lane((x, 2, z + 10), width=12).straight(34)     # 10 studs of floor before that place, 24 behind it
```

## Gadgets

`from golfkit import gadgets`, then `gadgets.windmill(h, lane.at(30))`, `boost`, `conveyor`, `bumper`, `gate`, `pendulum`,
`spinner`, `piston`, `cannon`, `portal_pair`, `fan`, `magnet`, `turntable`, `raft`, `drawbridge` ... Sizes and measured numbers
are in [PROPS_gadgets.md](PROPS_gadgets.md).

## Land

`h.island()` lays land under all decks: it follows the lanes about a stud below their floor and rolls away from them.

| `h.island(` | |
|---|---|
| `margin=12` | how far the land goes beyond the lanes |
| `around=[deck, ...]` | only these decks stand on land; the others are piers and flying lanes. Decks far apart get an island each |
| `ponds=[shape, ...]` | water, all at one height, a little below the land of the lowest lane (`water=` sets it) |
| `hills=[(x, z, radius, height), ...]` | hills for a castle or a windmill; negative heights make hollows |
| `shape=` | more land, for example for a village beside the lane |
| `wild=1` | how high the random hills are; 0 is flat |
| `sea=True` | water to the horizon; `cove` has that without asking |
| `style=` | `"meadow"`, `"snow"`, `"beach"`, `"graveyard"`, `"moon"`; every world has its own |
| `seed=1` | another number, another coast |

## Scenery

| `h.` | |
|---|---|
| `stand(prop, x, z, turn=0, scale=1, up=0, tint=None)` | puts a prop on the land. `turn=0` looks along −Z, so a sign that faces the tee needs about 180 |
| `scatter(props, count, region=None, clumps=0, scale=(0.85, 1.2), keep_off=2, tilt=0, tint=None, seed=1)` | strews props over the land. Keeps clear of lanes, water, the gallery and the player's view by itself |
| `corner(prop, x, z, turn=180, scale=1, lie=False, up=0, tint=None)` | puts a group beside the tee, turned towards the players: about 160 on the right, 200 on the left. What `scatter` has strewn there makes room; `lie=True` leans with the slope. The groups are in `props/*_corners.py` |
| `footprints.walk(h, points, kind="boots")` | tracks in snow, dust or sand along `points` `(x, z)`: `"boots"`, `"bird"`, `"round"`, `"runners"`, `"wheels"` |
| `place(prop, frame, scale=1, tint=None, solid=True)` | anywhere: on a lane, on a wall, in the sky |
| `ground(x, z)` | height of the land |
| `light((x, y, z), color, range=16)` | at most 8 in a hole |
| `effect(name, (x, y, z), scale=1, color=None)` | at most 10; names in docs/CONTENT_FORMAT.md |
| `sound(name, (x, y, z), range=40)` | a loop, at most 4: `water_flow`, `windmill`, `fan`, `clockwork`, `conveyor`, `meadow`, `snow`, `bay`, `manor`, `nebula` ... |
| `mover(...)`, `decor(...)` | motion, see the end of PROPS_gadgets.md |

## Things you may set, and what happens if you do not

| | |
|---|---|
| `h.path = [(x, y, z), ...]` | the way from tee to cup, for the camera and the bots. Found by itself over lanes, tracks, portals, cannons and drops |
| `h.connect(from_, to)` | tells the path about a flight it cannot see, for example off a spring |
| `h.gallery = (x, y, z, 0, turn, 0)` | the stand for the spectators, 16 x 8 studs, each world has its own. Finds a place near the cup, out of the view |
| `h.flyover = [((x, y, z), (x, y, z), seconds), ...]` | camera and what it looks at. Shows the green, the way and the tee |
| `h.gravity = 0.6` | for the moon |
| `h.kill_depth = 25` | how far a ball falls before it is given up |
| `h.world` | `@hole(..., world="cove")` borrows the looks of another world |
| `course.tune("clover", name="...", Lighting={"ClockTime": 15})` | light, sky and sea of your course, once per file |

## Numbers that play well

- Lanes are 8 wide, 6 for a careful putt, 10 to 12 for open fields; greens have a radius of 7 to 10.
- How far a putt rolls on level ground, in studs:

  | power | speed | Turf | Rough | Sand | Wood | Metal | Ice |
  |---|---|---|---|---|---|---|---|
  | 20 % | 13 | 8 | 3 | 1 | 10 | 15 | 59 |
  | 30 % | 21 | 16 | 7 | 3 | 21 | 32 | 127 |
  | 50 % | 41 | 42 | 18 | 8 | 54 | 83 | rolls until it hits something |
  | 70 % | 65 | 76 | 32 | 16 | 99 | 150 | |
  | 100 % | 105 | 140 | 59 | 30 | 182 | | |

- A par 2 has 35 to 60 studs of lane, a par 3 60 to 110, a par 4 100 to 160.
- Turns: radius 10 to 16 for a lane of 8. `bank` 5 to 10 helps fast balls around.
- Slopes: 3 to 8 degrees feel gentle, 15 is steep, over 25 needs a booster. A resting ball starts to roll at 4 degrees.
- Humps: 0.4 high and 10 long is a wobble; 0.5 on 7 studs already throws a hard shot over the rail.
- The cup needs 2.4 studs to every wall and level ground around it. A dish of 0.3 to 0.5 makes it friendlier.
- The cup catches balls up to about 35 studs/s that cross its middle; faster ones hop off its far edge. Leave 5 studs behind it.
- Gaps between floors above each other: 4.5 studs and more, so the camera sees the ball.

Budgets, checked for you: 4,000 collision triangles, 900 parts (aim for 700; long lanes, slopes and rails of the manor cost most),
150,000 triangles, 160 props, 250 KB.

## Do

- Give every hole one idea that can be seen from the tee, and show the flag or the way to it.
- Offer a safe way and a bold one: a wide bend, and a gap in the rail that saves a stroke.
- Teach with the scenery: arrows, a low rail, sand where a shot is too long.
- Put two or three big things on the land and many small ones in clumps. Leave some land empty.
- Look at the tee view first, then at the parts version: that is what players see until the art files are online.
- Use `phase` so that machines in a row do not open together, and leave a place to wait before each of them.

## Do not

- Do not draw two lanes over each other on one deck, and do not start a lane "about there": use `end()`.
- No tall props between the camera and the ball. The camera flies 13 studs behind the ball and 7 above it.
- No dead ends without a way back, and no place where a ball can lie forever.
- No text on signs that a player has to read; arrows and pictures work for everybody.
- Nothing random in the code except with a fixed seed: the same source has to give the same files.

## When the build complains

| | |
|---|---|
| "there is no way from the tee to the cup" | two decks do not touch. Start the next lane at `end()`, or describe a flight with `h.connect` |
| "a hole in the floor", "something above the floor" | two decks overlap: draw both on one deck |
| "a gap", "a step" | the next lane starts at another height or width |
| "jumps over the rail" | a test ball did. Raise the rail (`deck.rail(lane.stretch(a, b, "left"), 1.8)`) or flatten the hump before it |
| "the land rises above" | a wished hill is too near; the water is too high when it says "the water stands as high as" |
| "narrower than 2 studs" | a `cut` is too near the edge of the lane |
| "hides the ball" | a tall prop stands on the way of the camera; move it to the other side |
