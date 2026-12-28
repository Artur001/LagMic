import shapely
from golfkit import outline
from golfkit.course import hole

from .dress import forest, horizon, snowfall, street_lamp, tracks
from .machines import snowball, snowball_houses


@hole("frost_5", "Snowball Alley", par=3, hint="Let the snowball pass, then go.")
def snowball_alley(h):
    deck = h.deck(rails="snow")
    lane = deck.lane((0, 0), width=9).straight(12).straight(9, rise=1.5).straight(9)
    lane.left(40, 15, rise=1.5).straight(9).straight(9, rise=1.5).straight(10).right(65, 11).straight(22)
    deck.circle(*lane.xz(-1), 8)
    lane.tee()
    lane.cup(-1)
    deck.rail(outline.circle(*lane.xz(-1), 11), 2.8)
    deck.rail(lane.stretch(20, 90, "left"), 3)
    deck.rail(lane.stretch(20, 90, "right"), 2.7)
    balls = ((25, 0), (45, 0.35), (62.5, 0.7), (89, 0.55))
    for distance, phase in balls:
        snowball(h, lane.at(distance), phase=phase, period=3.6)
        deck.rect(*lane.xz(distance + 4, 5), 4.5, 5, lane.heading(distance + 4))
    hills = [(*lane.xz(d, -28), 12, 1.6) for d, _ in balls]
    sheds = [outline.circle(*lane.xz(d, -27), 10) for d, _ in balls]
    h.island(hills=hills, shape=outline.circle(0, -9, 21).union(shapely.union_all(sheds)))

    for distance, _ in balls:
        snowball_houses(h, lane.at(distance))
        for side in (-5, 5):
            h.place("snow_step", lane.at(distance, side))
    h.stand("snowman_headless", 10.5, -9, turn=150, scale=1.25)  # one of the snowballs is his head
    h.stand("cottage_a", -13, -10, turn=-90)
    x, z = lane.xz(-1)
    side = lane.at(lane.length + 2, 17)
    h.gallery = (side[0], side[1] + 1.1, side[2], 0, lane.heading(-1) + 90, 0)
    h.stand("owl_house", x + 3, z - 11, turn=170, scale=1.1)
    h.stand("snow_fence", x - 3.5, z - 11, turn=180)
    h.stand("snowman_builder", x - 11, z - 6, turn=-130)
    street_lamp(h, x - 10.5, z + 5, turn=60)
    h.light((-9, 4, -10), "FFB35C", range=14)
    horizon(h, ("far_village", -30), ("far_peaks", 16))
    forest(h, 5, clumps=2, seed=4)
    h.corner("corner_igloo", -11.5, 0, 200)
    h.corner("corner_angel", 11, 0, 160, lie=True, up=0.4)
    tracks(h, ("bird", [(-9, 3.5), (-6, 6.5), (-1, 7), (3, 9)]), ("boots", [(10.5, -5.5), (14.5, -3.5), (14.5, 2), (12, 5)]))
    snowfall(h, (-8, 9, -40))
    h.sound("snow", (-6, 4, -40), range=70)
