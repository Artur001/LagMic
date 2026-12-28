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
    green = h.deck(**FELT)
    out = green.lane(loop.end(), width=6).straight(5).widen(16, 8).straight(26)
    green.patch(out.stretch(5, 13), "Rough")
    calm = green.lane((-3, -12), width=6)
    calm.left(35, 9).right(35, 9).straight(16).right(40, 10).straight(10)
    out.cup(-9, -1.5)
    green.rail(outline.rect(6, -45, 60, 70), 1.9)
    h.connect(lane.at(-1, -3), calm.at(2))
    h.island()
