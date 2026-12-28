from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, street_lamp, tracks
from .tracks import Scarf


@hole("frost_9", "Keep Your Head On", par=3, hint="Along the scarf and into the hat!")
def keep_your_head_on(h):
    # The tee is on a hill at the height of his chin, so that everybody looks him in the face.
    deck = h.deck(y=15, rails="logs_long")
    lane = deck.lane((9.5, 23), 24, width=8).straight(17, rise=-0.8).right(24, 16, rise=-0.4).straight(4)
    lane.tee()
    x, _, z = lane.at(-1)[:3]
    gx, gz = x - 15.5, z - 13  # the middle of his tummy
    scarf = Scarf(h, lane.end(), rail_height=3.0)
    scarf.straight(13, rise=-0.3).left(180, 15.5, rise=-1.2, bank=11).left(90, 6.5, rise=-0.3).straight(9)
    scarf.boost(5)
    scarf.boost(44)
    tummy = Scarf(h, scarf.end(), width=4.6, felt=("7CC4E8", "C9ECFB"), material="Ice", facet=18.0)
    tummy.left(630, 6.5, rise=0.5 - scarf.end()[1], bank=9)
    green = h.deck(rails="snow")
    exit_ = green.lane((gx, gz + 19), 180, width=8).straight(11).right(40, 12).straight(8)
    green.circle(*exit_.xz(-1), 9.5)
    exit_.cup(-1)
    green.rail(exit_.stretch(0, 40), 1.8)
    tummy.to(exit_.start())
    # The spectators look over the cup into his face.
    x, z = exit_.xz(-1)
    h.gallery = (x - 6, 1.3, z + 15.5, 0, -21, 0)
    h.island(
        around=[green],
        hills=[(12, 12, 17, 7)],
        margin=14,
        shape=outline.ellipse(13, -6, 17, 24) | outline.circle(x - 6, z + 17, 13),
    )

    giant = (gx, 0, gz, 0, 180, 0)
    h.place("giant_body", giant)
    hop = h.decor("Slide", giant[:3], (0, 5.5, 0), 5, dwell=0.6)
    h.place("giant_head", giant, decor=hop)
    h.place("giant_hat", scarf.at(-7.5))
    h.light((gx, 7, gz), "CDEBFF", range=26)
    h.effect("ice_glitter", (gx, 6, gz), scale=2)
    # A village at his feet shows how big he is.
    for tx, tz, turn, tint in ((11, -4, 150, "9CC9E4"), (17, 3, 120, "F8E7CF"), (20, -9, 170, "F3C3B4")):
        h.stand("tiny_house", tx, tz, turn, tint=tint)
    for prop, tx, tz in (("pine_a", 25, 2), ("pine_c", 13, -14), ("pine_b", 27, -5)):
        h.stand(prop, tx, tz)
    h.stand("snowman_builder", 21, 10, turn=60, scale=0.8)
    street_lamp(h, -1, 31, turn=-60)
    horizon(h, ("far_village", 40), ("far_peaks", -14))
    forest(h, 5, clumps=2, seed=11)
    h.corner("corner_skis", 16.5, 16.6, 184)
    h.corner("corner_tray", 18.5, 23.5, 186, lie=True)
    tracks(h, ("boots", [(17, 19), (15.5, 25), (12, 31), (7, 33)]))
    h.flyover = [
        (x + 11, 8, z + 8, x, 0.5, z),
        (gx - 6, 21, gz + 58, gx, 15, gz),
        (gx + 40, 25, gz + 20, gx, 14, gz),
        (13.6, 22, 32.2, 3.5, 14.8, 9.5),
    ]
    h.sound("snow", (gx, 4, gz + 20), range=70)
