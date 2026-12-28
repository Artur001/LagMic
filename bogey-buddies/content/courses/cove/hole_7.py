from golfkit import gadgets, outline
from golfkit.course import hole

from .machines import afloat, bathroom, cork_trail

GOLD, CORAL, TEAL = "FFC83D", "FF6B5A", "3FB7B0"


@hole("cove_7", "Broadside", par=3, hint="Three cannons, three ways. The gold one is the boldest.")
def broadside(h):
    ship = h.deck(y=2)
    # A landing stage that opens like a fan: from the tee all three cannons are in plain sight. Straight on is the easy one.
    ship.polygon([(-5.5, 2), (5.5, 2), (15.5, -12), (17, -15), (-17, -15), (-15.5, -12)])
    ship.tee(0, -2)
    ship.polygon([(-17, -14), (17, -14), (20.5, -17), (20.5, -21), (17, -25.8), (-17, -25.8)])
    # The masts stand on two blocks that lead every ball into one of three bays.
    ship.cut(outline.polygon([(-7.6, -16.4), (-3.1, -24.8), (-3.1, -26.5), (-11, -26.5), (-11, -18.2)]))
    ship.cut(outline.polygon([(7.6, -16.4), (3.1, -24.8), (3.1, -26.5), (11, -26.5), (11, -21)]))
    # The way to the golden cannon is a slit between two blocks, and the left one has a nose that
    # turns away balls which come along the rail.
    ship.cut(outline.polygon([(-18, -11.5), (-13.7, -14.2), (-15.2, -16.9), (-15.2, -18.9), (-18, -18.9)]))
    ship.cut(outline.rect(-11.7, -17.9, 2.6, 2.0))
    # A capstan in the straight line to it. Past it on either side, off a rail or between two beats of the hatch.
    ship.cut(outline.circle(-9.6, -13.2, 1.3))
    isle = h.deck()
    isle.polygon([(-9, -56), (9, -56), (12, -62), (22, -64), (25, -74), (20, -82), (6, -82), (-3, -91), (-14, -93), (-23, -86), (-23, -76), (-14, -69)])
    isle.patch(outline.ellipse(1.5, -77, 2.6, 3.4, 30), "Sand")
    isle.cup(-14, -82)
    # Red to the wide front beach, teal to the bay beside the bunker, gold to the cup while its hatch is open.
    gadgets.cannon(h, ship.at(0, -24), target=(-2.5, 0, -62), angle=38, tint=CORAL)
    gadgets.cannon(h, ship.at(14, -24, 0), target=(16.5, 0, -70), angle=38, tint=TEAL)
    gadgets.gate(h, ship.at(-14.1, -19.9), width=6)
    gadgets.cannon(h, ship.at(-14, -24), target=(-14, 0, -81.2), angle=55, mark=False, tint=GOLD)
    h.path = [(0, 2, -2), (0, 2, -16), (0, 2, -25), (-1, 18, -43), (-2.5, 0, -62), (-7, 0, -74), (-14, 0, -82)]
    h.island(around=[isle], margin=14)

    h.place("bay_hull", (0, 2, -21, 0, 0, 0), solid=False)
    h.place("bay_stern", (25.6, 1.6, -21, 0, 90, 0), solid=False)
    for x in (-7.2, 7.2):
        h.place("bay_mast", (x, 2, -24.4, 0, 0, 0), solid=False)
    cork_trail(h, (0, -30), (-2, -52), 5)
    h.stand("bay_palm_a", -21, -66, turn=10, scale=1.1)
    h.stand("bay_palm_b", 26, -86, turn=200, scale=1.1)
    h.stand("bay_chest", 11, -88.5, turn=195, scale=1.1)
    h.place("bay_duck", (-19.6, 1.7, -21, 0, 195, 0), scale=0.7, solid=False)
    afloat(h, "bay_buoy", -30, -40)
    afloat(h, "bay_buoy", 31, -46)
    h.scatter(["bay_starfish"], 4, clumps=2, scale=(0.6, 1.0))
    # The captain has been here before: his footprints lead from the beach to the cup.
    for x, z, turn in ((-5.2, -68.5, 38), (-11, -76, 38)):
        h.place("bay_steps", isle.at(x, z, turn), solid=False)
    h.stand("bay_sandcastle", 15.5, -88, turn=170)
    afloat(h, "bay_suds", -14, 7, turn=30, scale=1.1)
    afloat(h, "bay_suds", 15, 5, turn=120, scale=0.9)
    bathroom(h, (0, -40), ("bay_mug", 26, 12), ("bay_shampoo", -55), ("bay_towel", -20))
    h.sound("bay", (0, 0, -40), range=100)
