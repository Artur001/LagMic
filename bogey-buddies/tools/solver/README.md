# The solver

Plays a hole thousands of times before any player does, and says what to change.

```
rosim tools/solve.luau assets/holes/clover_3.json --quick    while building, under 10 seconds
rosim tools/solve.luau assets/holes/clover_3.json --write    when it is finished, under 40 seconds
tools/solve_all.sh clover --write                            a whole course, three holes at a time
```

`--write` puts the result into the hole file, where bots find good first shots. Building the hole again keeps it as long as nothing that the ball touches has changed; otherwise write it again.
`tools/solve_all.sh` prints one line per hole and leaves the full reports in `build/solver/`. The exit code is 1 when a hole has an `ERROR`.

## Reading a report

```
clover_3 "Duck Crossing", par 3, 85 studs: check (22.1 s)
  best: 2 strokes, no fair ace
    1. 3.6 deg right, 47 % power, hit at 0.9 s -> (2.3, 0.5, -42.2)
    2. 58.9 deg left, 32 % power, 1 bank, hit at 4.4 s -> cup
```

Directions are measured from `look`, the first aim direction at the tee. `hit at` counts from the start of the hole and matters
only with moving obstacles. For an ace the *room* follows: how many degrees of aim and percent of power it forgives, and at how
many moments it works. Good aces forgive 1 to 3 degrees, more than 5 is a gift.
Less than half a degree, or more than 4 banks, is luck: such an ace only gets a note and does not count.

**bold line**: the score that earns the stamp of a hole. One stroke, when somebody who has been shown the line makes it in at least
one of four tries at the best moment, with small human mistakes (1 degree, 4 % power, 0.15 s). Otherwise the fewest strokes
known, at least 2. The game shows known players where a one stroke line begins. `rosim tools/solve.luau <holes> --bold --write` works out only
this for holes that have been solved before: a few seconds per hole.

**players**: 200 rounds each by a new, a casual and a good player, with the clock and stroke limit of Classic mode.

| Number | Good | Otherwise |
|---|---|---|
| strokes, casual | par to par + 1 | change the par first, the hole second |
| strokes, new minus good | 1 to 3 | less: add a risky short cut. More: widen the lane, add rails |
| finish, new | over 80 % | look at "strokes wasted at": the lane is too narrow, too steep or blocked there |
| aces, casual | 2 to 25 % | more: turn or block the direct line. 0 with best = 1: widen the way of the best line |
| ball lost | under 15 % | add a rail at the outer side, or a wider landing area |
| seconds | under 45 + 15 x par | shorten the way, or shorten the wait for obstacles |

**mover**: the share of its cycle in which a ball can get past, and how many shots do when nobody waits. 40 to 75 % open is fun. Under 35 %, or
closed for more than 5 seconds, is waiting in a queue: make the gap wider, or the mover slower with a bigger gap.

**safety**: random shots from everywhere, a slow and a hard ball at every piece of rail, and a look at every place a ball can lie.

| Message | What to do |
|---|---|
| nobody reaches the cup | the position is the last one balls get to; look at what comes right after it |
| a gap in the rail | rails must overlap at joints; close it |
| the rail is open for ... | between 2.5 and 6 studs it looks like a mistake; close it, or open it properly |
| a ball went through the floor or a wall | triangles do not share corners there, or a wall faces the wrong way |
| no way back from here to the cup | a ramp out, a hazard zone that returns the ball, or a slope that rolls it back |
| ... good shots away | the same, less urgent |
| a returned ball is swept away again | balls return to where they were hit; keep that place out of the obstacle's reach |
| never comes to rest, still move ... | bumpers, conveyors or boosters feed each other; move one of them, or turn it by 20 degrees |
| jumps the rail, fly over the rail | normal at full power near the cup or a ramp (a `note`); higher rail when it is a `warning` |

`try:` repeats the shot that showed the problem. Positions are in the hole's own space, as in its Python file.

A `warning` may stay when it is on purpose, for example falling off a cliff that the hole is about. An `ERROR` may not.

## How it works

`Judge` runs everything and gives the verdicts; `Report` prints them. `Search` looks for the best shots, `Rounds` lets the bots of the game
(`src/shared/Bot`) play, `Safety` tries to break the hole, with `Outline` to find rails and edges and `Spots` to remember where balls
can lie. `Flight` follows one ball. `HoleMap` draws small holes from text for tests. The physics is the one of the game, tick for tick, and
random numbers have fixed seeds: the same file always gets the same report.
