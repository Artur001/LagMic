# Gadgets

`golfkit/gadgets.py` puts whole obstacles on a hole: props, movement, zones and collision in one call.

```python
from golfkit import gadgets

gadgets.boost(hole, lane.at(9, lying=True))
gadgets.windmill(hole, lane.at(30), tint="E4572E")
gadgets.gate(hole, lane.at(44), phase=0.25)
gadgets.cannon(hole, lane.at(60), target=green.at(0, -90))
```

- `at` is a frame on the floor whose front is the way the ball travels: `lane.at(distance)` or `deck.at(x, z, heading)`. On a slope use
  `lying=True` for everything flat (boost, conveyor, roller belt, turntable, spring); all others stand upright.
- `tint` replaces the accent colour of the world. Without it all gadgets of a world match.
- `phase` (0 to 1) shifts a movement. Two gates with phases 0 and 0.25 open one after the other.
- Pictures of all of them, sculpted and as plain parts:
  `node tools/render/sheet.mjs "spinner*" "pendulum*" "gate*" "piston*" "windmill*" "cannon*" portal fan raft drawbridge`

All numbers below were measured with the real ball simulation.

## Pads and pushers

| Function | Size | What the ball does |
|---|---|---|
| `boost(hole, at, length=4, power=1)` | 4 wide, length in steps of 4 | 10 → 42, 20 → 46, 40 → 57 studs/s after one pad. With `length=8, power=0.5`: 37, 41, 54 |
| `conveyor(hole, at, length=8, speed=12)` | 4 wide, length 4 or 8 | leaves with `speed`; a ball that comes in at 40 still has 23 after 4 studs. Climbs slopes up to 18 degrees |
| `roller_belt(hole, at, length=8, speed=8)` | as above | the same made of turning drums |
| `bumper(hole, at, scale=1)` | radius 1.3 | throws every ball back with 34 studs/s or more |
| `bumper_wall(hole, at)` | 4 x 0.9 | the same as a bar across the front direction |
| `trampoline(hole, at, power=1)` | radius 2.6 | only for balls that fall on it: 9 studs high, more only after a very high fall. Rolling balls bounce off its rim |
| `spring(hole, at, power=1)` | 3 wide, 3.4 long | at `power=0.6` a ball of 12 to 20 studs/s lands 8 to 9 studs beyond `at`, one of 40 lands 15, one of 80 lands 41 |

- A boost on a slope has to carry the ball over the crest. If it does not, the ball rolls back onto the pad and hangs at its upper end.
- The same goes for a conveyor: let it end on level ground.

## Throwing and pulling

| Function | What it does |
|---|---|
| `cannon(hole, at, target=..., angle=38)` | Works out the strength and lands within 0.2 studs of the target. The horn is at the back of `at` and catches every ball aimed at it, also from the side. Angles 22, 38, 55; the target may be higher or lower. `speed=` instead of a target shoots along the front |
| `portal_pair(hole, entry, exit, both_ways=False, tint=...)` | In at `entry`, out along the front of `exit`, just as fast (at least 14). The ring is 4 wide: on a wider lane a ball can pass beside it. Give every pair its own colour |
| `fan(hole, at, reach=14, strength=40, width=4)` | Blows along its front. Across a lane with reach 6: a ball of 30 studs/s drifts 2.3 studs, one of 60 drifts 0.4. No ball comes to rest in more than 7 on felt or 0.9 on ice |
| `magnet(hole, at, reach=6, strength=45)` | Six studs beside the line: a ball of 60 studs/s bends by 1.6 studs, below about 30 it is caught at the magnet |
| `gravity_field(hole, at, size=(8, 8), height=14, strength=0.35)` | A ball that would fly 5 studs high reaches 13 |

The ball bounces and rolls on after a landing. Leave room behind a cannon's target, or a slope or a wall that stops it.

## Things that move

"Free" is the share of the time in which a ball gets through without touching anything (24 and 45 studs/s).

| Function | Lane | Free |
|---|---|---|
| `windmill(hole, at, period=12)` | up to 8 | arch 5 wide: 77 % |
| `gate(hole, at, period=4, open_share=0.55, width=8)` | 6, 8, 10 | 55 %; `open_share` from 0.52 to 0.6 |
| `pendulum(hole, at, period=4, angle=17, width=8)` | 6, 8, 10 | middle 58 %, halfway to the rail 52 %, at the rail 67 %. Use `angle=21` for a lane of 10 |
| `spinner(hole, at, period=5, reach=3.5, arms=1)` | 8 (`reach=4.5`: 12) | 1.5 beside the post 21 to 29 %, 2.8 beside it 46 to 54 % |
| `spinner(..., arms=2, period=8)` | 12 or more | only beside the arms; the middle is shut for good |
| `barrel_gate(hole, at, period=4, travel=3.8)` | 8 | middle 46 %, halfway 58 %, at the rail 90 %; one side is always open |
| `piston(hole, at, period=3.5, travel=3.4)` | any | pushes sideways; `lane.at(12, 4, turn=90)` puts it on the right rail of a lane 8 wide. Its half of the lane is free 45 to 50 %, the other half always |

| Function | What to know |
|---|---|
| `turntable(hole, at, period=6, radius=5)` | radius 5 or 3.4. A ball that stops on it rides along and can be hit at any time |
| `raft(hole, start, end, period=9, dwell=0.5)` | 6 x 6, level with the decks, 0.2 studs of gap at both stops: a raft centre 3.2 from the edge. Its shaggy mat stops balls that arrive with 8 to 20 studs/s. It is at each stop for about a quarter of the time, so give the player a place to wait and open the rail (`deck.open`) |
| `drawbridge(hole, at, period=5, lift=28)` | 6 wide, 8 long, hinged at `at`. 40 studs/s always gets across, 25 every fifth time (else it rolls back), 60 and more jumps far when the end is up |

Balls lying anywhere in the way of these machines were pushed aside for ten seconds without one being squeezed through a floor or a rail.

## Something of your own

A moving part is a mover, and a prop that rides on it:

```python
base = lane.at(20)
lift = hole.mover("Slide", base[:3], (0, 1.8, 0), period=4, phase=0.5, dwell=0.4)
hole.place("ice_pipe", base, mover=lift)      # its solids ride along
```

- Draw moving props in the same space as the thing they belong to, so both are placed with the same frame.
- Give everything that comes down on a ball, or pushes it against a wall, a round edge (a `Cylinder` solid): then the ball slips out.
- A mover can carry scenery that moves by itself: `hole.place(prop, at, mover=slide, decor=roll)`, as `barrel_gate` does.
- Trigger zones have to be at least 1.5 studs deep, or a fast ball passes between two ticks.
