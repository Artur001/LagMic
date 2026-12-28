from golfkit import outline
from golfkit.course import hole

from .machines import afloat, bathroom

PORCELAIN = ("F2F8FA", "DCECF1")


@hole("cove_6", "Down the Plug", par=2, hint="Round and round and down we go!")
def down_the_plug(h):
    tub = h.deck(y=10, felt=PORCELAIN, rails="china")
    tub.body = ("tiles", "F6FAFB", "F6FAFB", "SmoothPlastic")
    run = tub.lane((0, 10, 0), width=9).straight(18).tee(4)
    tub.circle(0, -30, 13)
    tub.funnel(0, -30, 12.4, 3.2, hole=1.6, drop=3.5)
    tub.rail(outline.circle(0, -30, 16), 3)
    low = h.deck(y=0)
    low.lane((0, 2.4, -26), width=9).straight(22, rise=-2.4).straight(4)
    low.circle(0, -56, 10.5)
    low.cup(0, -53.5)
    h.path = [(0, 10, -4), (0, 9, -26), (0, 7, -30), (0, 2, -31), (0, 0, -48), (0, 0, -58)]
    h.island(around=[low], margin=15)

    h.place("bay_tub", (0, 10, -30, 0, 0, 0), solid=False)
    afloat(h, "bay_tap", -18, -30, turn=-90, scale=3.0, up=-0.5)
    h.place("bay_plug", (0, 21.4, -30, 0, 0, 0), solid=False)
    h.stand("bay_duck", 11.5, -64, turn=130, scale=1.1)
    h.stand("bay_palm_a", -14, -62, turn=60, scale=1.1)
    h.stand("bay_palm_c", 11, -68, turn=10)
    h.stand("bay_soap", -13.5, -49, turn=215, scale=0.8)
    h.stand("bay_bubbles", -9.5, -70, scale=1.1)
    afloat(h, "bay_bubbles", 14, -18, scale=1.4)
    afloat(h, "bay_paper_boat", 22, -34, turn=60, scale=1.2)
    afloat(h, "bay_buoy", 12, -6)
    h.scatter(["bay_starfish", "bay_shell_b"], 5, clumps=3, scale=(0.6, 1.0))
    h.effect("bubbles", (0, 7, -30))
    bathroom(h, (0, -35), ("bay_shampoo", -22, -10), ("bay_towel", 30))
    h.sound("water_flow", (0, 6, -30), range=45)
    h.sound("bay", (0, 0, -40), range=90)
