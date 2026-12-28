from golfkit import gadgets, outline
from golfkit.course import hole

from .machines import afloat, bathroom, ferry

PINK, MINT = ("FFB3C7", "FFC6D5"), ("BFE8D0", "D2F2DE")


@hole("cove_8", "Slippery When Wet", par=3, hint="Soap is slippery. The long walk is not.")
def slippery_when_wet(h):
    dock = h.deck()
    dock.rect(0, -7, 15, 18)
    dock.tee(0, -3)
    dock.open(outline.rect(0, -16, 5.8, 3))
    walk = dock.lane((5, 0, -6), heading=-90, width=8).straight(6).left(90, 9).straight(18)
    walk.right(25, 20).left(25, 20).straight(22).left(90, 9).straight(6)
    # The secret of the drain: through the slit in the rail, and out again beside the cup.
    dock.rect(-8, -9, 3, 2)
    dock.rect(-12.6, -9, 7, 7)
    # Two bars of soap: a wall on the far side of the first one stops the ball, the way on is at its left end.
    soap = h.deck(felt=PINK, surface="Ice", rails="soap")
    soap.body = ("fabric", "FF8FB0", "FF8FB0", "SmoothPlastic")
    soap.rect(0, -39.5, 12, 12)
    soap.lane((-3.4, 0, -44), width=5).straight(5)
    soap.rect(0, -54, 12, 12)
    soap.open(outline.rect(0, -33.4, 5.8, 3))
    soap.open(outline.rect(1, -60, 5.8, 3))
    # Bath mats before the gates: whoever slides that far stops here.
    soap.patch(outline.rect(0, -35.7, 14, 2.4), "Rough")
    soap.patch(outline.rect(0, -58.2, 14, 2.0), "Rough")
    green = h.deck()
    green.polygon([(-6, -76.5), (8, -76.5), (8, -84), (11, -89), (11, -94), (6, -99), (-4, -99), (-9, -94), (-9, -89), (-6, -84)])
    green.open(outline.rect(1, -76.4, 5.8, 3))
    green.cup(-1, -92)
    gadgets.portal_pair(h, dock.at(-13, -9, 90), green.at(-4, -81, -15))
    green.lane(walk.end(), width=8).straight(5)
    ferry(h, (0, 0, -19.2, 0, 0, 0), (0, 0, -30.3, 0, 0, 0), period=9)
    ferry(h, (1, 0, -63.2, 0, 0, 0), (1, 0, -73.3, 0, 0, 0), period=9, phase=0.5)
    h.path = [(0, 0, -3), (5, 0, -6), *[tuple(walk.at(d)[:3]) for d in range(5, int(walk.length), 6)], (1, 0, -84), (-1, 0, -92)]
    h.island(around=[green], margin=14)

    afloat(h, "bay_tap", -17, -44, turn=-70, scale=2.0, up=-1)
    afloat(h, "bay_soap", -13, -27, turn=200)
    h.stand("bay_palm_a", -12, -93, turn=120, scale=1.1)
    h.stand("bay_duck", 15, -87, turn=150)
    # Somebody is having a bath of its own between the soap and the long walk.
    afloat(h, "bay_whale", 11.5, -40, turn=-28, scale=0.9)
    afloat(h, "bay_ripples", 11.5, -40, scale=0.75)
    afloat(h, "bay_suds", -13, 3, turn=30)
    afloat(h, "bay_suds", 4, 12, turn=200, scale=1.1)
    bathroom(h, (0, -45), ("bay_mug", 27, 10), ("bay_shampoo", -30, -10))
    h.effect("bubbles", (-9, 1, -40))
    h.sound("bay", (0, 0, -40), range=100)
    h.sound("water_flow", (-10, 0, -44), range=40)
