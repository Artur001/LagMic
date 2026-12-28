"""The Star Machine: a pinball table as big as a stadium. A loop, a launch lane, a round top, then down through the pegs."""

import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .dress import moon, tracks
from .pieces import (
    CYAN,
    FELT,
    LIME,
    ORANGE,
    PINK,
    beam,
    glass_lid,
    glass_wall,
    inlay,
    loop_boost,
    neon_line,
    plate,
    sky,
    wide_boost,
)

LEFT, RIGHT, LAUNCH = -21.0, 20.75, 17.75  # sides of the table, and the middle of its launch lane
FOOT, ARCH = -25.0, -58.0  # where the table begins to climb, and where its top begins to close
TILT = math.tan(math.radians(17))
LIP = -51.0  # where the launch lane ends
PEGS = ((-60, 4), (-51, 5), (-42, 4), (-33.5, 5))  # z of each row and how many
STARS = {(3, 1): PINK, (3, 3): LIME}  # these ones are bumpers


SPARE = 0.6  # the floor runs on under the glass, so that no gap can open there


def on(x, z, up=0.0):
    """A place on the tilted table."""
    return x, (FOOT - z) * TILT + up, z


@hole("nebula_9", "The Star Machine", par=3, hint="Three, two, one ... lift off!")
def star_machine(h):
    h.gravity = 0.65
    start = h.deck(**FELT)
    lane = start.lane((LAUNCH + 9, 12), width=6).straight(12).tee(4)
    loop = track.loop(h, lane.end(), radius=6.5, side="left")
    link = h.deck(**FELT)
    run = link.lane(loop.end(), width=6).straight(11)
    # On level ground, not on the slope: a ball that rolls back down is launched again.
    gadgets.boost(h, run.at(5.5, lying=True), 8, 1.75)
    wide_boost(h, run.at(5.5, lying=True), 8, 1.75)
    loop_boost(h, loop)
    green = h.deck(**FELT)
    field = green.lane((-4, FOOT), 180, width=33).straight(25)
    for deck in (green, link, start):
        deck.rail(outline.rect(0, -45, 90, 150), 3)
    link.join(run.end(), 6)
    green.join(field.start(), 33)
    field.cup(-4.5, -9)

    # The table: one tilted plate, straight sides and a top of seven sides, all of it behind glass.
    wall = LAUNCH - 3.6
    middle, half = (LEFT + RIGHT) / 2, (RIGHT - LEFT) / 2
    arch = [
        (middle + half * math.cos(a), ARCH - half * math.sin(a)) for a in (math.radians(180 * k / 7) for k in range(8))
    ]
    under = [((x - middle) * (1 + SPARE / half) + middle, (z - ARCH) * (1 + SPARE / half) + ARCH) for x, z in arch]
    for first, last, tone in ((FOOT, -38, "8E97DE"), (-38, -51, "7F88D2"), (-51, ARCH, "8E97DE")):
        plate(
            h,
            [on(LEFT - SPARE, first), on(RIGHT + SPARE, first), on(RIGHT + SPARE, last), on(LEFT - SPARE, last)],
            [tone],
        )
    plate(h, [on(*under[0]), on(*under[1]), on(*under[6]), on(*under[7])], ["7F88D2"])
    plate(h, [on(*under[1]), on(*under[2]), on(*under[5]), on(*under[6])], ["8E97DE"])
    plate(h, [on(*under[2]), on(*under[3]), on(*under[4]), on(*under[5])], ["7F88D2"])
    # The launch lane climbs a little more than the table and ends in a slanted step: up there every ball drops onto the
    # table, and none finds the way back into the lane.
    plate(
        h,
        [on(wall, FOOT, 0.05), on(RIGHT + SPARE, FOOT, 0.05), on(RIGHT + SPARE, ARCH, 1.75), on(wall, LIP, 1.45)],
        ["A9D8F2"],
    )
    beam(h, on(wall - 0.8, LIP + 0.6), on(RIGHT, ARCH - 0.2), 0.5, 1.4, "22E3FF", look="neon", solid="Metal")
    around = [on(RIGHT, FOOT), *(on(*p) for p in arch), on(LEFT, FOOT)]
    glass_wall(h, around, 7, low=0, posts=False, lap=0.6)
    # Every pinball machine has a pane of glass on top. This one keeps the fastest balls in.
    lid = [on(x, z, 7) for x, z in ((LEFT, FOOT), (RIGHT, FOOT), *arch)]
    glass_lid(h, [lid[i] for i in (0, 1, 2, 9)])
    glass_lid(h, [lid[i] for i in (2, 3, 8, 9)])
    glass_lid(h, [lid[i] for i in (3, 4, 7, 8)])
    glass_lid(h, [lid[i] for i in (4, 5, 6, 7)])
    for a, b in zip(around, around[1:]):
        beam(
            h,
            *(((x - middle) * 1.02 + middle, y - 2.2, (z - FOOT) * 1.012 + FOOT) for x, y, z in (a, b)),
            1.1,
            3.4,
            "4C57C4",
        )
    beam(h, on(wall, FOOT), on(wall, LIP), 1.0, 2.6, "C9D2F0", solid="Metal")
    # Nothing falls through where the table meets the two decks.
    beam(h, on(14.3, FOOT - 5), on(12.4, FOOT + 0.6), 0.9, 1.9, "C9D2F0", solid="Wall")
    h.solid("Box", "Wall", (21.4, 1.5, FOOT), (1.2, 4, 2.4))
    neon_line(h, [on(wall, FOOT, 2.75), on(wall, LIP, 2.75)], CYAN)
    # Glass on top of that wall: a ball that hops back from the pegs would roll to and fro at the foot of the lane.
    glass_wall(h, [on(wall, FOOT), on(wall, LIP)], 7, low=2.4, posts=False, neon=CYAN, tube=0.2)
    for row, (z, count) in enumerate(PEGS):
        for i in range(count):
            x = -4 + (i - (count - 1) / 2) * 6.6
            at = (*on(x, z), 13, 0, 0)
            if (row, i) in STARS:
                gadgets.bumper(h, at, tint=STARS[row, i])
                h.place("bumper_star", at, tint=STARS[row, i])
            else:
                h.place("glow_peg", at, tint=(CYAN, LIME, PINK)[(row + i) % 3])
    glass_wall(
        h,
        [(-21.6, 0, FOOT), (-21.6, 0, 1), (13.6, 0, 1), (13.6, 0, FOOT)],
        8,
        low=1.5,
        posts=False,
        neon=[PINK, None, PINK],
    )

    # A slanted rail at the left foot turns balls that slide down the side back to the middle.
    beam(h, on(LEFT - 0.3, -33.5, -0.4), on(-16.4, FOOT + 0.2, -0.4), 0.9, 2.1, "C9D2F0", solid="Wall")
    neon_line(h, [on(LEFT - 0.3, -33.5, 1.8), on(-16.4, FOOT + 0.2, 1.8)], PINK)

    # The biggest star of all is drawn on the table.
    spikes = [(math.radians(36 * i), 12 if i % 2 == 0 else 5.2) for i in range(10)]
    inlay(h, [on(-3 + r * math.sin(a), -48 - r * math.cos(a)) for a, r in spikes], "FFE27A", 0.45, closed=True, up=0.08)

    # The two flippers keep the cup from being too easy: through the middle, or past one of the ends.
    for a, b in (((-17, 0, -15.5), (-7.5, 0, -10.5)), ((9, 0, -15.5), (-0.5, 0, -10.5))):
        beam(h, *((x, -0.5, z) for x, _, z in (a, b)), 1.5, 2.2, ORANGE, solid="Metal")
        neon_line(h, [(x, 1.75, z) for x, _, z in (a, b)], "FFE27A", 0.35)
    h.path = [(26.75, 0, 8), (26.75, 0, 1), (26.75, 0, -8), (22, 12, -9), (17.75, 0, -11), (17.75, 0, -24), on(17.75, -40), on(17.75, -56),
              on(12, -70), on(0, -75), on(-4, -65), on(-1, -56), on(-4, -45), on(-4, -30), (-4, 0, -22), (-4, 0, -8)]  # fmt: skip
    h.flyover = [
        (-1, 7.5, -15.5, 5, 0.5, -4.5),
        (1, 19, -50, -4, 0, -19.5),
        (-24, 32, -34, 0, 9, -62),
        (14.8, 18.6, -32.7, 13, 13, -67.5),
        (40, 21, -8, 4, 3, -44),  # past the loop, never behind it: the machine stays in the picture
        (33, 13, 26, 13, 3, -16),
    ]
    h.island(around=[start, link, green], margin=11, **moon("violet", 0.8))
    # The cabinet: legs under the high end, the picture above it, and the robot who wants to play too.
    for x in (LEFT + 3, RIGHT - 3):
        for z in (-44, -68):
            top = on(x, z, -1)
            beam(h, (x, -9, z + 0.5), (x, top[1], z), 1.6, 1.6, "C9D2F0")
    x, y, z = on(middle, ARCH - half)
    h.place("machine_head", (x, y - 1, z - 2.5, 0, 180, 0), solid=False)
    h.stand("robot_champion", -16.5, 6, turn=-26, scale=1.15)
    h.stand("neon_arrow", 35, 1, turn=180, tint=PINK, scale=1.2)
    h.stand("cable_reel", 35, -12, tint=LIME, turn=200)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 5, clumps=2, scale=(0.8, 1.3))
    h.scatter(["screw_big", "nut_big", "crater_small"], 6, scale=(0.5, 0.9))
    # Beside the tee.
    h.corner("moon_rover", 35.3, 13, 150, tint=LIME)
    h.corner("moon_marbles", 17, 13.5, 205, tint=PINK)
    tracks(h, "violet", ("wheels", [(18, 21), (26, 22.5), (33, 20), (35.8, 16)]))
    sky(
        h,
        [
            (-44, 18, -60, 1.6),
            (36, 26, -70, 2),
            (-30, 8, -92, 1.2),
            (38, 9, -48, 1),
            (-40, 12, -30, 1),
            (40, 24, -96, 1.4),
        ],
    )
    h.light((-4, 8, -50), PINK, 30)
    h.light((-4, 6, -15), CYAN, 22)
    h.effect("stardust", (0, 14, -55))
    h.sound("nebula", (0, 6, -40), range=60)
