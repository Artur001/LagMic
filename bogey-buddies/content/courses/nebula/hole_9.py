"""The Star Machine: a pinball table as big as a stadium. A loop, a launch lane, a round top, then down through the pegs."""

import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .pieces import CYAN, FELT, LIME, ORANGE, PINK, beam, glass_wall, neon_line, plate, sky

LEFT, RIGHT, LAUNCH = -21.0, 20.75, 17.75  # sides of the table, and the middle of its launch lane
FOOT, ARCH = -25.0, -64.0  # where the table begins to climb, and where its top begins to close
TILT = math.tan(math.radians(14))
PEGS = ((-73, 3), (-63, 4), (-53, 5), (-43, 4), (-33.5, 5))  # z of each row and how many
STARS = {(1, 1): PINK, (2, 1): LIME, (2, 3): ORANGE}  # these ones are bumpers


def on(x, z, up=0.0):
    """A place on the tilted table."""
    return x, (FOOT - z) * TILT + up, z


@hole("nebula_9", "The Star Machine", par=3, hint="Three, two, one ... lift off!")
def star_machine(h):
    h.gravity = 0.5
    start = h.deck(**FELT)
    lane = start.lane((LAUNCH + 9, 12), width=6).straight(12).tee(4)
    loop = track.loop(h, lane.end(), radius=6.5, side="left")
    link = h.deck(**FELT)
    run = link.lane(loop.end(), width=6).straight(11)
    # On level ground, not on the slope: a ball that rolls back down is launched again.
    gadgets.boost(h, run.at(5.5, lying=True), 8, 1.75)
    green = h.deck(**FELT)
    field = green.lane((-4, FOOT), 180, width=33).straight(25)
    for deck in (green, link, start):
        deck.rail(outline.rect(0, -45, 90, 150), 2.4)
    link.join(run.end(), 6)
    green.join(field.start(), 33)
    field.cup(-12, -12.5)

    # The table: one tilted plate, straight sides and a top of seven sides, all of it behind glass.
    middle, half = (LEFT + RIGHT) / 2, (RIGHT - LEFT) / 2
    arch = [(middle + half * math.cos(a), ARCH - half * math.sin(a)) for a in (math.radians(180 * k / 7) for k in range(8))]
    for (first, last, tone) in ((FOOT, -38, "8E97DE"), (-38, -51, "7F88D2"), (-51, ARCH, "8E97DE")):
        plate(h, [on(LEFT, first), on(RIGHT, first), on(RIGHT, last), on(LEFT, last)], [tone])
    plate(h, [on(*arch[0]), on(*arch[1]), on(*arch[6]), on(*arch[7])], ["7F88D2"])
    plate(h, [on(*arch[1]), on(*arch[2]), on(*arch[5]), on(*arch[6])], ["8E97DE"])
    plate(h, [on(*arch[2]), on(*arch[3]), on(*arch[4]), on(*arch[5])], ["7F88D2"])
    around = [on(RIGHT, FOOT), *(on(*p) for p in arch), on(LEFT, FOOT)]
    glass_wall(h, around, 6, low=0, posts=False)
    for a, b in zip(around, around[1:]):
        beam(h, *(((x - middle) * 1.02 + middle, y - 2.2, (z - FOOT) * 1.012 + FOOT) for x, y, z in (a, b)), 1.1, 3.4, "4C57C4")
    wall = LAUNCH - 3.6
    beam(h, on(wall, FOOT), on(wall, ARCH + 3), 1.0, 1.6, "C9D2F0", solid="Metal")
    # Nothing falls through where the table meets the two decks.
    beam(h, on(12.2, FOOT + 0.3), on(14.9, FOOT + 0.3), 0.9, 1.9, "C9D2F0", solid="Wall")
    beam(h, on(20.3, FOOT + 0.3), on(21.4, FOOT + 0.3), 0.9, 1.9, "C9D2F0", solid="Wall")
    neon_line(h, [on(wall, FOOT, 1.75), on(wall, ARCH + 3, 1.75)], CYAN)
    for row, (z, count) in enumerate(PEGS):
        for i in range(count):
            x = -4 + (i - (count - 1) / 2) * 6.6
            at = (*on(x, z), 13, 0, 0)
            if (row, i) in STARS:
                gadgets.bumper(h, at, tint=STARS[row, i])
                h.place("bumper_star", at, tint=STARS[row, i])
            else:
                h.place("glow_peg", at, tint=(CYAN, LIME, PINK)[(row + i) % 3])
    glass_wall(h, [(-21.6, 0, FOOT), (-21.6, 0, 1), (13.6, 0, 1), (13.6, 0, FOOT)], 5, low=1.5, posts=False)

    h.path = [(26.75, 0, 8), (26.75, 0, 1), (26.75, 0, -8), (22, 12, -9), (17.75, 0, -11), (17.75, 0, -24), on(17.75, -40), on(17.75, -62),
              on(12, -76), on(0, -81), on(-4, -70), on(-1, -58), on(-4, -45), on(-4, -30), (-4, 0, -22), (-6, 0, -11)]  # fmt: skip
    h.island(around=[start, link, green], margin=8)
    # The cabinet: legs under the high end, the picture above it, and the robot who wants to play too.
    for x in (LEFT + 3, RIGHT - 3):
        for z in (-46, -74):
            top = on(x, z, -1)
            beam(h, (x, -9, z + 0.5), (x, top[1], z), 1.6, 1.6, "C9D2F0")
    x, y, z = on(middle, ARCH - half)
    h.place("machine_head", (x, y - 1, z - 2.5, 0, 180, 0), solid=False)
    h.stand("robot_golfer", 35, 2, turn=140)
    h.stand("cable_reel", 35, -12, tint=LIME, turn=200)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 5, clumps=2, scale=(0.8, 1.3))
    h.scatter(["screw_big", "nut_big", "crater_small"], 6, scale=(0.5, 0.9))
    sky(h, [(-44, 18, -60, 1.6), (36, 26, -70, 2), (-30, 8, -92, 1.2), (38, 9, -48, 1), (-40, 12, -30, 1), (40, 24, -96, 1.4)])
    h.light((-4, 8, -50), PINK, 30)
    h.light((-4, 6, -15), CYAN, 22)
    h.effect("stardust", (0, 14, -55))
    h.sound("nebula", (0, 6, -40), range=60)
