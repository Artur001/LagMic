from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks
from .machines import organ_row


@hole("frost_8", "The Icicle Organ", par=3, hint="Listen to the tune, then run through.")
def icicle_organ(h):
    deck = h.deck(rails="logs_long")
    lane = deck.lane((0, 0), width=10.5).straight(28).left(70, 11).straight(46)
    tail = lane.right(60, 11).straight(13)
    deck.circle(*tail.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1)
    deck.rail(outline.rect(-30, -30, 140, 140) - outline.circle(0, -2, 8), 2.6)
    deck.rail(outline.circle(*lane.xz(-1), 11), 1.7)
    deck.patch(lane.stretch(11, 24), "Ice")
    deck.patch(lane.stretch(46, 74), "Ice")
    for i, (d, side) in enumerate(((17.5, -1), (50, 1), (60, -1), (70, 1))):
        organ_row(h, lane.at(d), width=5.2, side=side * 1.35, phase=-i * 0.15)
    a, b = 47.4, 78.4
    ledge = [lane.xz(a - 8, 2), lane.xz(a + 1, 10.8), lane.xz(b - 8, 10.8)]
    deck.path([*ledge, lane.xz(b - 2, 8), lane.xz(b + 3, 3)], width=5.4, radius=4)
    corner = lane.xz(35, -16)
    h.island(shape=outline.circle(*corner, 14))

    x, z = 2, -49
    h.stand("organ", x, z, turn=180, scale=1.4)
    y = h.ground(x, z)
    h.place("organist", (x, h.ground(x, z + 6.6), z + 6.6, 0, 0, 0), 1.25)
    h.sound("clockwork", (x, y + 5, z), range=45)
    h.stand("cottage_b", -14, -16, turn=-90)
    h.stand("snowman_wave", 11, -8, turn=130)
    x, z = tail.xz(-1)
    street_lamp(h, x - 9.5, z - 6, turn=-130)
    street_lamp(h, -9, -30, turn=-90)
    horizon(h, ("far_village", -24), ("far_peaks", 26))
    forest(h, 6, seed=9)
    h.corner("corner_igloo", 11, -1, 158)
    h.corner("corner_mitten", -11, 0.5, 200)
    tracks(h, ("boots", [(10, -3), (8.5, 2), (4, 8), (-4, 9), (-9, 5)]), ("bird", [(9, 5), (6, 5.5), (3, 11)]))
    snowfall(h, (0, 8, -25))
    h.sound("snow", (-10, 3, -30), range=70)
