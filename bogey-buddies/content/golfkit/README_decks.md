# Lanes, rails and tracks in depth

The start is in [README.md](README.md). The numbers here were measured with the physics of the game.

## Decks and lanes

A deck is one floor: lanes and greens that touch become one piece, with one body and one rail around it. Things at another
height, or one above the other, need a deck of their own. Lanes on one deck must not cross at different heights.

```python
deck = h.deck()
lane = deck.lane(width=8).straight(20).left(90, 11).straight(12).tee()
deck.circle(*lane.xz(-1), 9)     # a green at the end
lane.cup(-1)
```

Distances are studs along the lane; negative ones count from its end. Heading 0 looks towards -Z, positive angles turn left.

### Laying a lane

| Call | What it does |
|---|---|
| `straight(length, rise=0, width=None)` | goes on, climbs `rise` on the way |
| `left(degrees, radius, rise=0, bank=0, width=None)`, `right(...)` | an arc; `bank` lifts its outer edge by that many degrees |
| `widen(to, over=6)` | another width from here on |
| `to(place, radius=None)` | leads to another lane's `start()` or to a point: arc, straight, arc; heights are matched |
| `deck.path(points, width=8, radius=8)` | a lane through corner points, with round corners |
| `tee(3)`, `cup(-4, side=0, dish=0)` | start and hole; the floor around both is made level |
| `end()`, `start()` | where a track or another lane goes on; the rails open there by themselves |
| `xz(d, side)`, `at(d, side, up, turn, lying)`, `heading(d)` | places on the lane, for shapes, props and gadgets |
| `stretch(first, last, side=None)` | a part of the lane as a shape, for `open`, `rail` and `patch` |

### Greens and shapes

`circle`, `ellipse`, `rect`, `polygon` and `blob` add ground, `cut(shape)` takes it away: an island in the lane, a bite out of its
edge. Shapes come from `outline.circle(x, z, r)`, `outline.rect(x, z, width, length, heading)`, `outline.blob(points)` ...
Leave 2.5 studs or more between a cut and the edge. Islands under 2 studs of radius become one post, bigger ones get rails.

### Height

| Call | What it does |
|---|---|
| `hill(x, z, radius, height)` | easy to roll over up to `height = radius / 6`; negative makes a hollow |
| `bowl(x, z, radius, depth)` | gathers balls in its middle |
| `ridge(x0, z0, x1, z1, width, height)` | a long hill, negative a valley |
| `lane.hump(d, length, height)`, `lane.waves(first, last, count, height)` | across the whole lane |
| `terrace(x, z, heading, rise, over=3)` | a step: everything beyond the line lies higher |
| `slope(heading, degrees, shape=None)` | tilts the floor; a resting ball starts to roll at 4 degrees |
| `funnel(x, z, radius, depth, hole=1.5, drop=6)` | a bowl with a hole; put a deck below it |
| `raise_by(function, shape=None)` | any height you can write as a function of x and z |

### Ground

`patch(shape, "Sand")`, also `Rough`, `Ice`, `Mud`, `Wood`, `Stone`, `Metal`. Let the shape stick out over the rails to cover the whole
width. Sand lies a little lower and has a soft edge.

## Rails

Every edge has a rail in the style of the world, 1.2 studs high.

| Call | What it does |
|---|---|
| `deck.rail(shape, height)` | another height (0.9 to 3) where the edge lies inside the shape |
| `deck.open(shape)` | no rail there: the ball can fall off |

On a level lane 1.2 is enough at full power. Go higher where the floor throws the ball up:

| Where | Height |
|---|---|
| outer edge of a banked turn (`lane.stretch(a, b, "right")`) | 1.8 to 2 |
| beside hills, ridges and waves, and behind them | 2.4 to 2.6 |
| around a funnel | 2.8 |
| the first 12 to 16 studs behind a wall ride or a half-pipe with a turn | 2.4 |

The three plain numbers of a deck: about 250 to 450 parts with rails, 1,000 to 2,500 collision triangles. Bowls, dishes and patches
cost most in the plain version: a lane with waves and a bowl needs about 100 more than a level one.

## Tracks

`from golfkit import track`. Everything that leaves the plane of a deck. A track starts at the `end()` of a lane or track and is
laid like a lane. Its own `end()` starts the next lane; `to(lane.start())` leads into a lane that is there already.

```python
tube = track.tube(h, lane.end()).straight(9, rise=-3).left(90, 8).straight(8)
next_deck = h.deck()
lane = next_deck.lane(tube.end()).straight(20)
```

| Call | What it is |
|---|---|
| `bridge(h, start, width=None)` | a lane in the air; may cross above lanes and above itself |
| `helix(h, start, turns=1.5, radius=9, drop=8, side="left")` | a spiral; a negative `drop` climbs |
| `halfpipe(h, start, radius=4)` | a U; in turns its outer wall curls over like a wave |
| `wall_ride(h, start, degrees, radius)` | a turn whose outer edge curls up into a wall |
| `tube(h, start, radius=1.9)` | a closed pipe with a glass roof |
| `loop(h, start, radius=6, side="right")` | a looping; comes out 9 studs to the side, next to its run-up |
| `jump(h, start, angle=20, speed=45)` | a ramp; `lands(y)` returns where the ball touches down at height `y` |

All of them: `boost(distance)` puts booster arrows on the track, `legs(y, every=14, skip=())` columns under it, down to height `y`.
`at(distance)` gives frames, as for lanes.

**Loop.** Its booster (`booster=True`) is as strong as a ball needs that arrives slowly. Works from 20 to 105 studs/s at every radius
from 4.5 to 8. A ball that starts in the middle of the arrows gets half the push and drops out, so keep tees and resting places
away from them. Without a booster the ball needs this speed at the foot:

| radius | 5 | 6 | 7 | 8 |
|---|---|---|---|---|
| studs/s | 53 | 59 | 65 | 70 |

**Jump.** Ask `lands()` first, then build the deck around that point. Balls that come in slower than `speed` are brought up to it, so
they land within a stud of `lands()`; faster ones fly further, so leave 20 studs behind it.

| angle | flies at 35 | at 45 | at 55 studs/s |
|---|---|---|---|
| 12 | 7 | 11 | 15 |
| 20 | 11 | 17 | 24 |
| 30 | 15 | 23 | 32 |

```python
ramp = track.jump(h, lane.end(), angle=20, speed=48)
x, y, z, *_ = ramp.lands(-1)
green = h.deck(y=-1)
green.rect(x, z - 11, 14, 34)    # begins 6 studs before the landing point
```

**Helix, bridge, tube.** Two floors above each other need 2.6 studs between them, a helix 4.5 per turn. The build refuses less and
says where. Climbs: after 11 level studs a ball with 30 / 45 / 60 / 80 studs/s gets 1 / 3 / 6 / 11 studs up a bridge that
climbs 1 in 5. Give long climbs a booster.

## Numbers that play well

| | |
|---|---|
| a ball rolls on level turf, from 20 / 30 / 45 / 60 / 80 / 105 studs/s | 14 / 26 / 47 / 69 / 100 / 140 studs |
| lane width | 7 to 9; 6 before a loop, 10 and more with hills |
| turns | radius 9 and more, 11 feels fast; bank 8 to 14 degrees |
| half-pipe, wall ride | turns of radius 10 to 13 |
| tube | radius 1.9; at least 8 straight studs before its end, or fast balls come out bouncing |

## Do

- Leave a lot of level ground between waves or hills and the rail behind them. In `lab_3`, with 10 studs and a rail of 2.6, every
  fifth random shot still flew over it.
- Set `h.path` yourself when the ball falls through a funnel or when the way that was found looks wrong.
- Look at both versions, `--version parts` too.

## Do not

- Do not put the cup close to the end if balls arrive fast. With 5 to 6 studs behind it, 2 to 6 % of the solver's random shots bounced
  off its rim and over the rail.
- Do not begin the landing deck of a flat jump (under 15 degrees) with a rail: `deck.open(...)` there. The build tells you.
