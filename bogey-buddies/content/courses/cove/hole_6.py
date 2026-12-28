from golfkit.course import hole

PORCELAIN = ("F6FAFB", "DDEEF2")


@hole("cove_6", "Down the Plug", par=2, hint="Round and round and down we go!")
def down_the_plug(h):
    tub = h.deck(y=10, felt=PORCELAIN)
    run = tub.lane((0, 10, 0), width=9).straight(18).tee(4)
    tub.circle(0, -30, 13)
    tub.funnel(0, -30, 12.4, 3.2, hole=1.6, drop=3.5)
    tub.rail(run.stretch(10, 44), 2.8)
    low = h.deck(y=0)
    chute = low.lane((0, 2.4, -26), width=9).straight(22, rise=-2.4).straight(4)
    low.circle(0, -56, 10.5)
    low.bowl(0, -56, 10, 0.7)
    low.cup(0, -56)
    h.path = [(0, 10, -4), (0, 9, -26), (0, 7, -30), (0, 2, -31), (0, 0, -48), (0, 0, -56)]
    h.island(around=[low], margin=13)
