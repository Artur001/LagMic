import math

from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, street_lamp, tracks


@hole("frost_6", "The Snow Globe", par=2, hint="In through the little door.")
def snow_globe(h):
    deck = h.deck(rails="logs")
    lane = deck.lane((0, 0), width=8).straight(18, rise=0.8)
    deck.circle(0, -31, 14)
    deck.bowl(0, -31, 12.5, 1.1)
    lane.tee()
    deck.cup(0, -31)
    deck.rail(outline.circle(0, -31, 16), 1.8)
    h.place("tiny_tower", deck.at(0, -24))
    for x, z, turn, tint in ((-6.8, -34.5, -70, "9CC9E4"), (6.2, -35.5, 55, "F8E7CF")):
        h.place("tiny_house", deck.at(x, z, turn), tint=tint)
    h.island(margin=16, shape=outline.ellipse(8, 4, 24, 15))

    h.gallery = (24.5, 2.1, -31, 0, 90, 0)
    h.place("globe_glass", (0, 0.8, -31, 0, 0, 0))
    h.place("globe_door", (0, 0.8, -14.6, 0, 0, 0))
    for turn in (35, 90, 145, 180, 215, 270, 325):
        a = math.radians(turn)
        h.place("pine_b", (13.2 * math.sin(a), 1.9, -31 + 13.2 * math.cos(a), 0, turn, 0), scale=0.42, detail=True)
    h.stand("cottage_a", -19, -8, turn=-55)
    h.stand("cottage_c", 21, -10, turn=55)
    h.stand("snowman_wave", 9, -8, turn=140)
    street_lamp(h, -8, -9)
    street_lamp(h, -20, -36, turn=-90)
    h.light((0, 9, -31), "FFE2B0", range=30, brightness=1.2)
    horizon(h)
    forest(h, 7, seed=6)
    h.corner("corner_tray", -9.5, 1.5, 200, lie=True)
    h.corner("corner_skis", 10, 1.5, 165)
    tracks(h, ("runners", [(-13, -5), (-12, -2), (-10, 0)]), ("boots", [(9.4, 3.6), (6, 7), (-1, 8), (-5, 11)]))
    h.effect("snow_gust", (0, 13, -31), scale=2)
    h.effect("magic_dust", (0, 8, -31), scale=1.5)
    h.sound("snow", (0, 3, -20), range=60)
