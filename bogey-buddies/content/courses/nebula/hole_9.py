"""The Star Machine: a pinball table as big as a stadium. A loop, a launch lane, a round top, then down through the pegs."""

import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .pieces import FELT, PINK, glass_wall

HALF, LAUNCH = 21.0, 17.7  # half the width of the table, and the middle of its launch lane
FOOT, ARCH = -25.0, -65.0  # where the table begins to climb, and the centre of its round top
TILT = 13.0
PEGS = ((-74, 3), (-64, 4), (-54, 5), (-44, 4), (-34, 5))  # z of each row and how many
STARS = {(1, 1), (2, 1), (2, 3), (3, 2)}  # these ones are bumpers


def level(z):
    return max(0.0, (FOOT - z) * math.tan(math.radians(TILT)))


@hole("nebula_9", "The Star Machine", par=3, hint="Three, two, one ... lift off!")
def star_machine(h):
    h.gravity = 0.45
    start = h.deck(**FELT)
    lane = start.lane((LAUNCH + 9, 12), width=6).straight(12).tee(4)
    loop = track.loop(h, lane.end(), radius=6.5, side="left")
    link = h.deck(**FELT)
    run = link.lane(loop.end(), width=6).straight(11)
    # On level ground, not on the slope: a ball that rolls back down is launched again.
    gadgets.boost(h, run.at(5.5, lying=True), 8, 1.35)
    table = h.deck(surface="Metal", stripes=False, felt=("8890D4", "9AA2E2"))
    table.lane(run.end(), width=6).straight(FOOT - ARCH)
    table.rect(0, (FOOT + ARCH) / 2, 2 * HALF, FOOT - ARCH)
    table.circle(0, ARCH, HALF)
    table.cut(outline.rect(LAUNCH - 4.2, (FOOT + ARCH) / 2 + 1, 1.7, FOOT - ARCH - 6))
    table.slope(0, TILT, about=(0, FOOT))
    green = h.deck(**FELT)
    field = green.lane((-4, FOOT), 180, width=33).straight(25)
    for deck in (table, green, link, start):
        deck.rail(outline.rect(0, -45, 90, 150), 2.4)
    table.open(outline.rect(-4, FOOT, 32.5, 1.5))
    green.open(outline.rect(-4, FOOT, 32.5, 1.5))
    for row, (z, count) in enumerate(PEGS):
        for i in range(count):
            x = -4 + (i - (count - 1) / 2) * 6.6
            at = table.at(x, z, lying=True)
            if (row, i) in STARS:
                gadgets.bumper(h, at, tint=PINK)
            else:
                h.solid("Cylinder", "Metal", (*at[:3], 0, 0, 90), (2.4, 1.2, 1.2))
    field.cup(-11, 2)
    around = [(LAUNCH + 4.4, FOOT + 1), (LAUNCH + 4.4, ARCH)]
    around += [((HALF + 1.1) * math.cos(a), ARCH - (HALF + 1.1) * math.sin(a)) for a in (math.radians(22.5 * k) for k in range(1, 8))]
    around += [(-HALF - 1.1, ARCH), (-HALF - 1.1, FOOT + 1)]
    glass_wall(h, [(x, level(z), z) for x, z in around], 6, low=1.5, posts=False)
    glass_wall(h, [(-21.6, 0, FOOT), (-21.6, 0, 0)], 5, low=1.5, posts=False)
    glass_wall(h, [(-21.6, 0, 1), (13.6, 0, 1)], 5, low=1.5, posts=False)
    h.connect(run.at(-1), table.at(LAUNCH, FOOT - 2))
    h.connect(table.at(LAUNCH, ARCH), table.at(8, ARCH - 6))
    h.connect(table.at(-4, FOOT - 3), field.at(2))
    h.island(around=[start, link, green], margin=8)
