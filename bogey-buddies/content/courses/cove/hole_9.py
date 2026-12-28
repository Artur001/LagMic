import math

from golfkit import frames, gadgets, outline
from golfkit.course import hole
from golfkit.gadgets import PENDULUM_AXLE, launch

from .machines import afloat, bathroom

RING = 19
HIGH = 3.0  # of the tee above the plaza
MIDDLE = (0.0, -12.0 - RING)


def sway(h, at, period, phase):
    """One arm of the kraken: it bows over the lane and swings its stuffed end across, as wide as the 10-stud hammer."""
    base = frames.to_matrix(at)
    axle = frames.apply(base, [(0, PENDULUM_AXLE, 0)])[0]
    swing = h.mover("Swing", axle, tuple(base[:3, 2]), period, amount=math.radians(20), phase=phase)
    h.place("bay_kraken_sock", at, mover=swing)
    out = math.degrees(math.atan2(-(at[0] - MIDDLE[0]), -(at[2] - MIDDLE[1])))
    back = frames.to_matrix((*at[:3], 0, out, 0)) @ frames.to_matrix((0, 0, 14, 0, 0, 0))
    h.place("bay_kraken_arm", frames.to_frame(back), solid=False)


@hole("cove_9", "The Sock Kraken", par=4, hint="Once around, then feed the kraken!")
def the_sock_kraken(h):
    ring = h.deck()
    # Coming from the left: a ball hit straight along the lane meets the ring, one aimed at the kraken meets the golden cannon.
    # The lane sinks into the whirlpool on its way round, so even a soft shot rolls a long way.
    ring.lane((-5.5, HIGH, 4.5), heading=-22, width=9).straight(20).tee(4)
    ring.rect(-3.6, -13.2, 9.5, 7)
    ring.cut(outline.circle(-3.3, -5.2, 1.15))
    lane = ring.lane((0, HIGH, -12), heading=-90, width=9.5).left(215, RING, rise=-HIGH)
    mouth = (MIDDLE[0], 11.6, MIDDLE[1])
    # The way ends on a round plaza; its cannon looks at the kraken and can be hit from everywhere on it.
    away = math.radians(234)
    out = (math.sin(away), math.cos(away))
    plaza = (MIDDLE[0] + RING * out[0], MIDDLE[1] + RING * out[1])
    ring.circle(*plaza, 8)
    # No corner beside the cannon, from where its horn could not be hit.
    ring.cut(outline.circle(-13.0, -33.6, 3.5))
    end = (plaza[0] - 5.6 * out[0], 0, plaza[1] - 5.6 * out[1])
    isle = h.deck(felt=("CF9A2E", "DBA93E"))
    isle.circle(0, -96, 12)
    isle.cup(0, -98)
    turn = math.degrees(math.atan2(-(mouth[0] - end[0]), -(mouth[2] - end[2])))
    gadgets.cannon(h, (*end, 0, turn, 0), target=mouth, angle=55, mark=False, tint="FF6B5A")
    # The kraken swallows, thinks about it, and hiccups the ball over to Treasure Island.
    gulp = h.zone("Cannon", (*mouth, 0, 0, 0), (5.4, 3.4, 5.4), power=1)
    lips = (mouth[0], mouth[1] + 2.2, mouth[2] - 0.5)
    speed = launch(lips, (0, 0, -88), 70)
    h.link(gulp, h.zone("PortalExit", (*lips, 70, 0, 0), (1.5, 1.5, 1.5), power=speed))
    # The bold way: a golden cannon close to the tee, behind a coral stump. It feeds the kraken at once.
    gadgets.cannon(h, (-3.2, HIGH, -13.4, 0, -10, 0), target=mouth, angle=55, mark=False, tint="FFC83D")
    for i, d in enumerate((18, 36, 54)):
        sway(h, lane.at(d), 4.4, i * 0.33)
    horn = (end[0] + 2.6 * out[0], 0, end[2] + 2.6 * out[1])
    way = [tuple(lane.at(d)[:3]) for d in range(2, 72, 7)]
    top = (horn[0], 5.5, horn[2])
    h.path = [(-4, HIGH, 0.8), *way, (plaza[0], 0, plaza[1]), horn, top, mouth, (0, 17, -31), (0, 25, -31), (0, 0, -88), (0, 0, -98)]
    h.island(around=[isle], margin=15)

    water = h.land.water
    h.place("bay_kraken", (MIDDLE[0], water + 3.9, MIDDLE[1], 0, 180, 0))
    h.place("bay_whirl", (MIDDLE[0], water + 0.15, MIDDLE[1], 0, 0, 0), solid=False)
    for angle in (200,):
        a = math.radians(angle)
        afloat(h, "bay_kraken_tip", MIDDLE[0] + 11 * math.cos(a), MIDDLE[1] - 11 * math.sin(a), turn=angle, scale=0.8)
    h.stand("bay_chest", -13.5, -107.5, turn=195, scale=1.4)
    h.stand("bay_coins", -10, -109.5, turn=20, scale=1.2)
    h.stand("bay_starfish", 15.5, -101)
    h.stand("bay_palm_a", -16, -101, turn=70, scale=1.2)
    h.stand("bay_palm_b", 12.5, -109, turn=200, scale=1.2)
    h.stand("bay_duck", -15.5, -91, turn=235)
    bathroom(h, (0, -50), ("bay_shampoo", -20, -10), ("bay_towel", 14))
    h.sound("bay", (0, 0, -40), range=110)
    h.sound("water_flow", (MIDDLE[0], 0, MIDDLE[1]), range=45)
