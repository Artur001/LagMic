from golfkit import gadgets
from golfkit.course import hole


@hole("cove_3", "Fire in the Hole", par=2, hint="Roll into a cannon. Boom!")
def fire_in_the_hole(h):
    deck = h.deck()
    deck.polygon([(-8, 1), (8, 1), (8, -14), (7.6, -27), (4.0, -27), (4.0, -16), (3, -16), (-1.2, -26), (-4.8, -26), (-8, -16)])
    deck.tee(-3, -3)
    green = h.deck()
    green.circle(0, -72, 11)
    green.circle(-3, -61, 7)
    green.cup(1.5, -73, dish=0.4)
    green.bowl(0, -72, 10.5, 0.8)
    gadgets.cannon(h, deck.at(-3, -22.5), target=(-3, 0, -60))
    gadgets.cannon(h, deck.at(5.8, -24), target=(2.5, 0, -66), angle=55)
    h.island(margin=13)
