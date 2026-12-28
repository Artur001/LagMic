"""Loop the Loop: arrows, a full loop with neon ribs and a mat of moon dust that calms the ball. A calm way leads round."""

import math

from golfkit import outline, track
from golfkit.course import hole

from .dress import dust, moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, loop_boost, neon_line, sky


@hole("nebula_3", "Loop the Loop", par=2, hint="Follow the arrows all the way round.")
def loop_the_loop(h):
    deck = h.deck(**FELT)
    deck.lane((-1, 0), width=14).straight(15)
    deck.tee(3, -3)
    right = deck.lane((3, -13), width=6).straight(4)
    left = deck.lane((-5, -13), width=6).straight(6)
    loop = track.loop(h, right.end(), radius=6.5)
    loop_boost(h, loop)
    green = h.deck(**FELT)
    out = green.lane(loop.end(), width=6).straight(12).straight(26)
    x, z = out.xz(-13)
    green.rect(x, z, 17, 26)
    green.patch(out.stretch(5, 11), "Rough")
    calm = green.lane(left.end(), width=6).left(35, 7).right(35, 7).straight(17).right(50, 8).straight(11)
    out.cup(-10, -2)
    green.rail(outline.rect(6, -45, 60, 70), 1.9)
    h.connect(left.at(-1), calm.at(1))
    h.island(**moon("rose", 1.0))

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
    for a in (68, 112):
        a = math.radians(a)
        bar(
            h,
            (-0.7, high + 8.2 * math.sin(a), middle + 8.2 * math.cos(a)),
            (x + 3.7, high + 8.2 * math.sin(a), middle + 8.2 * math.cos(a)),
            0.4,
            "C9D2F0",
            "gloss",
        )
    h.place("glow_star", (top, high + 11.2, middle, 0, 0, 8), scale=1.9, tint="FFE27A", solid=False)
    h.stand("robot_dizzy", -13, -42, turn=215)
    h.stand("neon_arrow", -13, -8, turn=180, tint=PINK, scale=1.1)
    h.scatter(["crystal_a", "crystal_b", "crystal_c"], 2, clumps=2, scale=(0.8, 1.4))
    h.scatter("crater_small", 2, scale=(0.6, 1.3))
    h.stand("nut_big", 13, -14, turn=20)
    # Beside the tee.
    h.corner("moon_top", 9, 1.5, 160, tint=dust("rose"))
    h.corner("moon_geode", -7.6, 4.4, 200, 0.95, tint=CYAN)
    tracks(h, "rose", ("round", [(10, -8), (12.5, -3), (11.5, 0)]))
    sky(h, [(-32, 14, -58, 1.6), (-22, 28, -86, 2)])
    h.place("tin_planet", (-20, 16, -70, 0, 0, 0), scale=1.7, tint=ORANGE, solid=False)
    h.light((out.xz(-10, -2)[0], 7, out.xz(-10)[1]), LIME, 20)
    h.light((top, 8, middle), PINK, 22)
    h.sound("portal_hum", (3, 6, -26), range=30)
