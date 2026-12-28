"""Loop the Loop: arrows, a full loop with neon ribs and a mat of moon dust that calms the ball. A calm way leads round."""

from golfkit import outline, track
from golfkit.course import hole

from .pieces import FELT


@hole("nebula_3", "Loop the Loop", par=2, hint="Follow the arrows all the way round.")
def loop_the_loop(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=12).straight(13).tee()
    right = deck.lane((3, -11), width=6).straight(6)
    loop = track.loop(h, right.end(), radius=6.5)
    x, _, z = loop.end()[:3]
    green = h.deck(**FELT)
    out = green.lane(loop.end(), width=6).straight(5).widen(16, 8).straight(26)
    middle = out.xz(-12, -3)
    green.patch(out.stretch(5, 13), "Rough")
    calm = green.lane((-3, -12), width=6)
    calm.left(35, 9).right(35, 9).straight(16).right(40, 10).straight(10)
    out.cup(-9, -3, dish=0.3)
    green.rail(out.stretch(0, 45), 1.8)
    h.island()
