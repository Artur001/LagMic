from golfkit import outline
from golfkit.course import hole

from .machines import organ_row


@hole("frost_8", "The Icicle Organ", par=4, hint="Listen to the tune, then run through.")
def icicle_organ(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(36).left(70, 11).straight(46)
    deck.circle(*lane.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1)
    deck.rail(lane.stretch(8, 90), 1.8)
    deck.rail(outline.circle(*lane.xz(-1), 11), 1.7)
    deck.patch(lane.stretch(12, 34), "Ice")
    deck.patch(lane.stretch(54, 82), "Ice")
    for i, (d, side) in enumerate(((17, -1), (27, 1), (59, -1), (68, 1), (77, -1))):
        organ_row(h, lane.at(d), side=side * 1.3, phase=-i * 0.12)
    a, b = lane.length - 40, lane.length - 9
    ledge = [lane.xz(a - 4, 3), lane.xz(a + 2, 8.6), lane.xz(a + 12, 8.6), lane.xz(a + 16, 10.6), lane.xz(b - 8, 10.6)]
    deck.path([*ledge, lane.xz(b - 2, 8), lane.xz(b + 3, 3)], width=4.2, radius=4)
    h.island()
