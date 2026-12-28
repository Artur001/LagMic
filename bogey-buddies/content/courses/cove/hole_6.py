import math

from golfkit import outline
from golfkit.course import hole

from .machines import afloat, bathroom

MINT = ("BFEADB", "AADFCE")  # the ball is white, so the floor of the tub must not be


@hole("cove_6", "Down the Plug", par=2, hint="Round and round and down we go!")
def down_the_plug(h):
    tub = h.deck(y=10, felt=MINT, rails="china")
    tub.body = ("tiles", "F6FAFB", "F6FAFB", "SmoothPlastic")
    run = tub.lane((0, 10, 0), width=9).straight(18).tee(4)
    tub.circle(0, -30, 13)
    tub.funnel(0, -30, 12.4, 3.2, hole=1.6, drop=3.5)
    tub.rail(outline.circle(0, -30, 16), 3)
    low = h.deck(y=0)
    low.lane((0, 2.4, -26), width=9).straight(28, rise=-2.4).straight(4)
    # So far out that the camera behind the ball has left the shade of the tub.
    low.circle(0, -64, 10.5)
    low.cup(0, -64)
    h.path = [(0, 10, -4), (0, 9, -26), (0, 7, -30), (0, 2, -31), (0, 0, -54), (0, 0, -64)]
    h.island(around=[low], margin=15)

    h.place("bay_tub", (0, 10, -30, 0, 0, 0), solid=False)
    afloat(h, "bay_tap", -18, -30, turn=-90, scale=3.0, up=-0.5)
    h.place("bay_drain", (0, 7.02, -30, 0, 0, 0), solid=False)
    # Three arms of foam say what the water does, and so what the ball is going to do.
    for arm in range(3):
        for i in range(5):
            angle, r = math.radians(120 * arm + 24 * i), 9.8 - 1.45 * i
            h.place("bay_foam", tub.at(r * math.sin(angle), -30 - r * math.cos(angle), -math.degrees(angle) - 68, lying=True), solid=False, scale=1.1 - 0.08 * i)
    h.place("bay_plug", (0, 21.4, -30, 0, 0, 0), solid=False)
    h.stand("bay_duck", 12.5, -71, turn=130, scale=1.1)
    h.stand("bay_palm_a", 14, -60, turn=60, scale=1.1)
    h.stand("bay_palm_c", 10, -78, turn=10)
    h.stand("bay_soap", -11.5, -53, turn=215, scale=0.8)
    h.stand("bay_bubbles", -9.5, -77, scale=1.1)
    afloat(h, "bay_bubbles", 14, -18, scale=1.4)
    afloat(h, "bay_paper_boat", 22, -34, turn=60, scale=1.2)
    afloat(h, "bay_buoy", 12, -6)
    h.scatter(["bay_starfish", "bay_shell_b"], 5, clumps=3, scale=(0.6, 1.0))
    h.effect("bubbles", (0, 7, -30))
    for x, z, turn, scale in ((15, 3, 20, 1.5), (-15, 6, 100, 1.3), (17, -16, 200, 1.2)):
        afloat(h, "bay_suds", x, z, turn=turn, scale=scale)
    afloat(h, "bay_ripples", 12, -6, scale=0.6)
    bathroom(h, (0, -35), ("bay_shampoo", -22, -10), ("bay_towel", 30))
    h.sound("water_flow", (0, 6, -30), range=45)
    h.sound("bay", (0, 0, -40), range=90)
