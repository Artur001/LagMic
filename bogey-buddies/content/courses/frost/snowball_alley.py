from golfkit import outline
from golfkit.course import hole

from .dress import forest, snowfall, street_lamp
from .machines import snowball, snowball_houses


@hole("frost_5", "Snowball Alley", par=3, hint="Let the snowball pass, then go.")
def snowball_alley(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(12).straight(9, rise=1.5).straight(9)
    lane.left(40, 15, rise=1.5).straight(9).straight(9, rise=1.5).straight(10).right(65, 11).straight(22)
    deck.circle(*lane.xz(-1), 8)
    lane.tee()
    lane.cup(-1)
    deck.rail(outline.circle(*lane.xz(-1), 11), 2)
    deck.rail(lane.stretch(20, 90), 2.2)
    balls = ((25, 0), (45, 0.35), (62.5, 0.7), (91, 0.2))
    for distance, phase in balls:
        snowball(h, lane.at(distance), phase=phase, period=4.4)
        deck.rect(*lane.xz(distance + 4, 5), 4.5, 5, lane.heading(distance + 4))
    hills = [(*lane.xz(d, -28), 12, 1.6) for d, _ in balls]
    h.island(hills=hills)

    for distance, _ in balls:
        snowball_houses(h, lane.at(distance))
        for side in (-5, 5):
            h.place("snow_step", lane.at(distance, side))
    h.stand("cottage_b", 12, -10, turn=80)
    h.stand("cottage_a", -13, -10, turn=-90)
    h.stand("cottage_c", *lane.xz(54, 14), turn=lane.heading(54) + 90)
    x, z = lane.xz(-1)
    h.stand("owl_house", x + 3, z - 11, turn=170, scale=1.1)
    h.stand("snow_fence", x - 3.5, z - 11, turn=180)
    h.stand("snowman_builder", x + 11, z - 1, turn=110)
    street_lamp(h, x - 10.5, z + 4, turn=60)
    street_lamp(h, -8, -20, turn=0)
    h.stand("number_sign_5", 7.4, -4, turn=195)
    forest(h, 9, clumps=4, seed=4)
    snowfall(h, (-8, 9, -40))
    h.sound("snow", (-6, 4, -40), range=70)
