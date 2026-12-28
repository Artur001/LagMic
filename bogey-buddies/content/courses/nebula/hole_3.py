"""Loop the Loop: arrows, a full loop with neon ribs and a mat of moon dust that calms the ball. A calm way leads round."""

import math

from golfkit import outline, track
from golfkit.course import hole

from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, neon_line, sky, street


@hole("nebula_3", "Loop the Loop", par=2, hint="Follow the arrows all the way round.")
def loop_the_loop(h):
    deck = h.deck(**FELT)
    deck.lane(width=12).straight(13)
    deck.tee(3, -3)
    right = deck.lane((3, -11), width=6).straight(6)
    loop = track.loop(h, right.end(), radius=6.5)
    green = h.deck(**FELT)
    out = green.lane(loop.end(), width=6).straight(12).straight(26)
    x, z = out.xz(-13)
    green.rect(x, z, 17, 26)
    green.patch(out.stretch(5, 11), "Rough")
    calm = [(-3, -13), (-3, -17), (-8, -25), (-8, -46), (4, -56)]
    green.polygon(street(calm, 6))
    out.cup(-10, -2)
    green.rail(outline.rect(6, -45, 60, 70), 1.9)
    h.connect((-3, 0, -11), (-3, 0, -15))
    h.island()

    # Neon ribs on both sides of the loop, and the biggest star of the shelf on its top.
    x = loop.end()[0]
    middle, high = -26.0, 6.5
    for side, color in ((3 - 3.7, PINK), (x + 3.7, CYAN)):
        arc = [math.radians(a) for a in range(-48, 229, 34)]
        points = [(side, high + 8.2 * math.sin(a), middle + 8.2 * math.cos(a)) for a in arc]
        neon_line(h, points, color, 0.45)
        for end in (points[0], points[-1]):
            bar(h, end, (side, -3, end[2]), 0.7, "8E9ADB", "gloss")
    top = (x + 3) / 2
    for a in (60, 90, 120):
        a = math.radians(a)
        bar(h, (-0.7, high + 8.2 * math.sin(a), middle + 8.2 * math.cos(a)), (x + 3.7, high + 8.2 * math.sin(a), middle + 8.2 * math.cos(a)), 0.4, "C9D2F0", "gloss")
    h.place("glow_star", (top, high + 11.2, middle, 0, 0, 8), scale=1.9, tint="FFE27A", solid=False)
    h.stand("saucer", 27, -44, turn=130, up=6)
    h.stand("robot_golfer", -9.5, -4, turn=130)
    h.stand("neon_arrow", 11.5, -8, turn=180, tint=CYAN)
    h.stand("moon_cheese", -16, -40, turn=60, scale=1.3)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 6, clumps=2, scale=(0.8, 1.4))
    h.scatter("crater_small", 5, scale=(0.6, 1.3))
    h.scatter(["screw_big", "nut_big", "moon_rock"], 5, scale=(0.5, 0.9))
    sky(h, [(-32, 14, -58, 1.6), (-22, 28, -86, 2), (38, 26, -76, 1.4), (12, 32, -98, 1.2)])
    h.place("tin_planet", (-20, 16, -70, 0, 0, 0), scale=1.7, tint=ORANGE, solid=False)
    h.light((out.xz(-10, -2)[0], 7, out.xz(-10)[1]), LIME, 20)
    h.light((top, 8, middle), PINK, 22)
