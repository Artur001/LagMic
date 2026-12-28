"""The Star Machine: a pinball table as big as a stadium. Two loops, a launch lane, an arch, then down through the pegs."""

import math

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .pieces import FELT

HALF, LAUNCH = 21.0, 17.7  # half the width of the table, and the middle of its launch lane
FOOT, ARCH = -14.0, -56.0  # where the table begins to climb, and the centre of its round top
TILT = 13.0


@hole("nebula_9", "The Star Machine", par=3, hint="Three, two, one ... lift off!")
def star_machine(h):
    h.gravity = 0.45
    start = h.deck(**FELT)
    lane = start.lane((LAUNCH + 9, 12), width=6).straight(12).tee(4)
    ring = track.loop(h, lane.end(), radius=6.5, side="left")
    table = h.deck(surface="Metal", felt=("7E86C8", "9098D8"))
    launch = table.lane(ring.end(), width=6).straight(FOOT - ARCH)
    table.rect(0, (FOOT + ARCH) / 2, 2 * HALF, FOOT - ARCH)
    table.circle(0, ARCH, HALF)
    table.cut(outline.rect(LAUNCH - 4.2, (FOOT + ARCH) / 2 + 1, 1.7, FOOT - ARCH - 6))
    table.slope(0, TILT, about=(0, FOOT))
    gadgets.boost(h, launch.at(8, lying=True), 8)
    green = h.deck(**FELT)
    field = green.lane((-4, FOOT), 180, width=33).straight(22)
    table.rail(outline.rect(0, -45, 60, 90), 2.8)
    green.rail(outline.rect(0, 0, 60, 60), 2.4)
    table.open(outline.rect(-4, FOOT, 32.5, 1.5))
    green.open(outline.rect(-4, FOOT, 32.5, 1.5))
    for row, count in enumerate((4, 5, 4, 5)):
        for i in range(count):
            x, z = -4 + (i - (count - 1) / 2) * 7, -62 + row * 11
            if (row, i) in ((1, 1), (1, 3), (2, 2)):
                gadgets.bumper(h, table.at(x, z, lying=True))
            else:
                h.solid("Cylinder", "Metal", table.at(x, z, lying=True)[:3] + (0, 0, 90), (2.4, 1.2, 1.2))
    field.cup(-10)
    h.connect(table.at(-4, FOOT - 3), field.at(2))
    h.connect(table.at(LAUNCH, ARCH), table.at(8, ARCH - 6))
    h.island(margin=8)
