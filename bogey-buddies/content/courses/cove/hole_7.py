from golfkit import gadgets, outline
from golfkit.course import hole


@hole("cove_7", "Broadside", par=3, hint="Three cannons, three ways. The gold one is the boldest.")
def broadside(h):
    ship = h.deck()
    ship.lane((0, 0, 0), width=10).straight(16).tee(4)
    ship.polygon([(-22, -21), (-17, -14), (17, -14), (20, -21), (17, -28), (-17, -28)])
    ship.cut(outline.rect(-6.4, -26, 1.6, 6))
    ship.cut(outline.rect(6.4, -26, 1.6, 6))
    isle = h.deck()
    isle.circle(0, -78, 10)
    left = isle.lane((-20, 0, -62), heading=0, width=10).straight(6).to((-4, 0, -78))
    isle.circle(-20, -62, 7.5)
    isle.circle(14, -68, 9)
    isle.slope(-60, 7, outline.circle(16, -66, 8))
    isle.cup(0, -80, dish=0.4)
    gadgets.cannon(h, ship.at(-12, -24, 10), target=(-20, 0, -61), angle=22)
    gadgets.cannon(h, ship.at(12, -24, 0), target=(15, 1, -66), angle=38)
    gadgets.gate(h, ship.at(0, -19), width=6)
    gadgets.cannon(h, ship.at(0, -25), target=(0, 0, -74), angle=55)
    h.island(around=[isle], margin=13)
