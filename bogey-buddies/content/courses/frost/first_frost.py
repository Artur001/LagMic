from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks


@hole("frost_1", "First Frost", par=2, hint="Ice makes the ball run and run.")
def first_frost(h):
    deck = h.deck(rails="logs")
    lane = deck.lane((0, 0), width=9).straight(24).right(32, 16).straight(11)
    deck.circle(*lane.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1)
    deck.rail(outline.circle(*lane.xz(-1), 11), 2.2)
    deck.rail(lane.stretch(20, 42), 2.4)
    deck.patch(outline.ellipse(*lane.xz(15), 3.1, 6.5), "Ice")
    h.island(shape=outline.ellipse(2, -18, 26, 30))

    h.stand("cottage_a", -17, -14, turn=-90)  # closer to the lane its roof fills the picture of a phone
    h.stand("cottage_b", 13.5, -15, turn=90)
    h.place("string_lights", (0, 11.2, -14, 0, 0, 0), scale=1.1)
    x, z = lane.xz(-1)
    street_lamp(h, x + 10.5, z + 5, turn=-60)
    h.stand("snowman_wave", x - 3, z - 12.5, turn=170, scale=1.15)
    h.stand("owl_house", x + 9, z - 8, turn=150)
    h.stand("log_stack", -14, -23, turn=-80)
    h.stand("snow_pile", 8.5, -5, turn=30)
    h.stand("washing_line", 21, -26, turn=20)
    h.stand("birch_a", -20, -8)
    h.light((-12.5, 3, -14), "FFB35C", range=14)
    h.light((8.5, 4, -15), "FFB35C", range=14)
    horizon(h)
    forest(h, 9)
    h.corner("corner_breakfast", 10.5, -1, 160)
    h.corner("corner_mitten", -10, 0.5, 200)
    tracks(h, ("boots", [(-9, -9), (-11.5, -4), (-7.5, 4), (-1, 8.5), (6.5, 6), (8.8, 1.6)]), ("bird", [(-13.5, 5), (-11, 5), (-10.2, 2.8)]))
    snowfall(h, (0, 8, -10), (8, 8, -34))
    h.sound("snow", (0, 3, -20), range=60)
