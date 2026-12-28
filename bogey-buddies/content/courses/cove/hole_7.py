from golfkit import gadgets, outline
from golfkit.course import hole

from .machines import afloat, cork_trail

GOLD, CORAL, TEAL = "FFC83D", "FF6B5A", "3FB7B0"


@hole("cove_7", "Broadside", par=3, hint="Three cannons, three ways. The gold one is the boldest.")
def broadside(h):
    ship = h.deck(y=2)
    ship.lane((0, 2, 2), width=10).straight(18)
    ship.tee(-2.6, -2)
    ship.polygon([(-22, -21), (-17, -14), (17, -14), (20.5, -17), (20.5, -22.5), (17, -25.8), (-17, -25.8)])
    # The masts stand on two blocks that part the deck into three bays; the middle one is narrow.
    for x in (-5.3, 5.3):
        ship.cut(outline.rect(x, -25.6, 6.6, 7.2))
    # A capstan in the straight line to the golden cannon: that one takes a cushion shot.
    ship.cut(outline.circle(-1.5, -10.5, 1.2))
    isle = h.deck()
    isle.circle(0, -80, 10)
    isle.lane((-20, 0, -66), heading=-50, width=9).straight(18)
    isle.rect(-20, -65, 14, 14)
    isle.circle(14, -70, 8.5)
    isle.patch(outline.ellipse(7.2, -75, 2.4, 3.2, 40), "Sand")
    isle.cup(0, -82)
    # Red to the low beach on the left, teal to the next bay, gold straight to the cup, but only while its hatch is open.
    gadgets.cannon(h, ship.at(-12, -24, 8), target=(-20, 0, -65), angle=38, tint=CORAL)
    gadgets.cannon(h, ship.at(12, -24, 0), target=(14.5, 0, -69), angle=38, tint=TEAL)
    gadgets.gate(h, ship.at(0, -18.9), width=6)
    gadgets.cannon(h, ship.at(0, -24), target=(0, 0, -74), angle=55, tint=GOLD)
    h.path = [(-2.6, 2, -2), (1.6, 2, -10), (0, 2, -25), (0, 20, -50), (0, 0, -74), (0, 0, -82)]
    h.island(around=[isle], margin=14)

    h.place("bay_hull", (0, 2, -21, 0, 0, 0), solid=False)
    h.place("bay_stern", (25.6, 1.6, -21, 0, 90, 0), solid=False)
    for x in (-5.3, 5.3):
        h.place("bay_mast", (x, 2, -25.6, 0, 0, 0), solid=False)
    cork_trail(h, (0, -30), (0, -66), 6)
    h.stand("bay_palm_a", -26.5, -76, turn=10, scale=1.1)
    h.stand("bay_palm_b", 20, -82, turn=200, scale=1.1)
    h.stand("bay_chest", -13.5, -91, turn=215, scale=1.1)
    h.place("bay_duck", (-14, 3.0, -27, 0, 160, 0), scale=0.55, solid=False)
    afloat(h, "bay_buoy", -30, -40)
    afloat(h, "bay_buoy", 31, -46)
    h.scatter(["bay_starfish"], 4, clumps=2, scale=(0.6, 1.0))
    h.sound("bay", (0, 0, -40), range=100)
