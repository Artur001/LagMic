from golfkit import outline
from golfkit.course import hole

from .machines import afloat, ferry

PINK, MINT = ("FFB3C7", "FFC6D5"), ("BFE8D0", "D2F2DE")


@hole("cove_8", "Slippery When Wet", par=3, hint="Soap is slippery. The long walk is not.")
def slippery_when_wet(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 18)
    dock.tee(0, -3)
    dock.open(outline.rect(0, -16, 5.8, 3))
    walk = dock.lane((5, 0, -6), heading=-90, width=8).straight(6).left(90, 9).straight(6)
    walk.right(70, 9).straight(6).left(70, 9).straight(7).left(70, 9).straight(6).right(70, 9).straight(6).left(90, 9)
    # Two bars of soap: a wall on the far side of the first one stops the ball, the way on is at its left end.
    soap = h.deck(felt=PINK, surface="Ice")
    soap.rect(0, -39.5, 12, 12)
    soap.lane((-3.4, 0, -44), width=5).straight(5)
    soap.rect(0, -54, 12, 12)
    soap.open(outline.rect(0, -33.4, 5.8, 3))
    soap.open(outline.rect(1, -60, 5.8, 3))
    # Bath mats before the gates: whoever slides that far stops here.
    soap.patch(outline.rect(0, -34.6, 14, 2.4), "Rough")
    soap.patch(outline.rect(0, -58.9, 14, 2.4), "Rough")
    green = h.deck()
    green.circle(1, -90, 9.5)
    green.rect(1, -81, 13, 9)
    green.open(outline.rect(1, -76.4, 5.8, 3))
    green.cup(-1, -92)
    green.lane(walk.end(), width=8).straight(5)
    ferry(h, (0, 0, -19.2, 0, 0, 0), (0, 0, -30.3, 0, 0, 0), period=9)
    ferry(h, (1, 0, -63.2, 0, 0, 0), (1, 0, -73.3, 0, 0, 0), period=9, phase=0.5)
    h.path = [(0, 0, -3), (5, 0, -6), *[tuple(walk.at(d)[:3]) for d in range(5, 124, 6)], (1, 0, -84), (-1, 0, -92)]
    h.island(around=[green], margin=14)

    afloat(h, "bay_tap", -17, -44, turn=-70, scale=2.0, up=-1)
    afloat(h, "bay_soap", -13, -25, turn=200, scale=0.9)
    afloat(h, "bay_bubbles", 9.5, -46, scale=1.1)
    h.stand("bay_palm_a", -12, -93, turn=120, scale=1.1)
    h.stand("bay_duck", 13, -98, turn=150)
    h.effect("bubbles", (-9, 1, -40))
    h.sound("bay", (0, 0, -40), range=100)
    h.sound("water_flow", (-10, 0, -44), range=40)
