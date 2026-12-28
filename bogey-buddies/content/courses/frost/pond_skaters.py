from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks
from .machines import skater


@hole("frost_3", "Pond Skaters", par=3, hint="Wait for a gap between the skaters.")
def pond_skaters(h):
    deck = h.deck(rails="logs_long")
    lane = deck.lane((0, 0), width=9).straight(14)
    deck.ellipse(0, -35, 15, 23)
    away = deck.lane((5, -54), -10, width=8).straight(12).left(100, 11).straight(12)
    deck.circle(*away.xz(-1), 8)
    # The brave line: a plank from the ice straight to the cup, in one line with the tee.
    x, z = away.xz(-1)
    deck.path([(0.61 * x, 0.61 * (z + 3) - 3), (0.95 * x, 0.95 * (z + 3) - 3)], width=3.8)
    lane.tee()
    away.cup(-1)
    deck.rail(outline.circle(*away.xz(-1), 11), 1.6)
    deck.patch(outline.ellipse(0, -35, 11.2, 19), "Ice")
    tints = ("E8465A", "FFC66B", "3A93A7", "8E6BB8")
    for z, phase, tint in zip((-22, -31, -40, -49), (0, 0.3, 0.6, 0.9), tints):
        skater(h, deck.at(0, z), phase=phase, travel=14, period=6.5, tint=tint)
    h.island(shape=outline.ellipse(0, -36, 32, 36))

    h.stand("ice_fountain", 22, -24, turn=20)
    h.stand("cottage_b", -23, -22, turn=-80)
    h.stand("snowman_headless", 14, -10, turn=130)
    for at in ((-13, -10), (19, -53)):
        street_lamp(h, *at, turn=90)
    horizon(h, ("far_village", 34), ("far_peaks", -26))
    forest(h, 3, seed=5)
    h.corner("corner_skis", -10.5, -2, 205)
    h.corner("corner_angel", 11.5, -1, 160, lie=True)
    tracks(h, ("boots", [(-10.5, 2.2), (-9, 6), (-3, 9), (5, 7.5), (9.5, 5), (10.5, 2.5)]), ("bird", [(-14, 6), (-11, 4), (-9, 4.5), (-8, 2.5)]), plain=0)
    snowfall(h, (0, 8, -35))
    h.sound("snow", (0, 3, -35), range=60)
