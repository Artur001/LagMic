from golfkit import outline
from golfkit.course import hole

from .dress import forest, snowfall, street_lamp
from .machines import organ_row


@hole("frost_8", "The Icicle Organ", par=4, hint="Listen to the tune, then run through.")
def icicle_organ(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(36).left(70, 11).straight(46)
    tail = lane.right(75, 11).straight(16)
    deck.circle(*tail.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1)
    deck.rail(lane.stretch(8, 90), 1.8)
    deck.rail(outline.circle(*lane.xz(-1), 11), 1.7)
    deck.patch(lane.stretch(12, 34), "Ice")
    deck.patch(lane.stretch(54, 82), "Ice")
    for i, (d, side) in enumerate(((17, -1), (27, 1), (59, -1), (68, 1), (77, -1))):
        organ_row(h, lane.at(d), side=side * 1.3, phase=-i * 0.12)
    a, b = 55.4, 86.4
    ledge = [lane.xz(a - 4, 3), lane.xz(a + 2, 8.6), lane.xz(a + 12, 8.6), lane.xz(a + 16, 10.6), lane.xz(b - 8, 10.6)]
    deck.path([*ledge, lane.xz(b - 2, 8), lane.xz(b + 3, 3)], width=4.2, radius=4)
    corner = lane.xz(43, -16)
    h.island(shape=outline.circle(*corner, 14))

    x, z = 2, -57
    h.stand("organ", x, z, turn=180)
    y = h.ground(x, z)
    h.place("organist", (x, y, z + 5.2, 0, 0, 0))
    h.sound("clockwork", (x, y + 5, z), range=45)
    h.stand("cottage_b", -14, -16, turn=-90)
    h.stand("cottage_c", *lane.xz(66, -15), turn=lane.heading(66) - 90 + 180)
    h.stand("snowman_wave", 11, -8, turn=130)
    x, z = tail.xz(-1)
    h.stand("snowman_headless", x - 3, z - 12, turn=175)
    street_lamp(h, x + 10, z + 4, turn=-60)
    street_lamp(h, 9, -38, turn=90)
    street_lamp(h, -9, -30, turn=-90)
    h.stand("number_sign_8", -7.4, -4, turn=165)
    forest(h, 11, seed=9)
    snowfall(h, (0, 8, -25))
    h.sound("snow", (-10, 3, -30), range=70)
