from golfkit import gadgets, outline
from golfkit.course import hole

from .machines import afloat, bathroom, cork_trail

GOLD, CORAL = "FFC83D", "FF6B5A"


@hole("cove_3", "Fire in the Hole", par=2, hint="Roll into a cannon. Boom!")
def fire_in_the_hole(h):
    deck = h.deck()
    # A wide funnel to the red cannon; on its right a narrow lane to the golden one, which is a much better shot.
    deck.polygon([(-8.5, 1), (7.8, 1), (7.8, -27), (4.0, -27), (4.0, -15.5), (3, -15.5), (-1.2, -26), (-4.8, -26), (-8.5, -15)])
    deck.cut(outline.rect(4.2, -15.2, 3.0, 2.2))
    deck.tee(-3, -3)
    green = h.deck()
    green.circle(0, -72, 11)
    green.rect(-4, -61, 12, 8)
    green.cup(2.5, -75, dish=0.5)
    gadgets.cannon(h, deck.at(-3, -22.5), target=(-4, 0, -63), tint=CORAL)
    gadgets.cannon(h, deck.at(5.9, -24), target=(2.44, 0, -74.06), angle=55, mark=False, tint=GOLD)
    h.island(margin=9, hills=[(-15, -80, 8, 2.2)])

    cork_trail(h, (-3, -26), (-4, -60), 8)
    h.stand("bay_palm_a", -14.5, -73, turn=150, scale=1.15)
    h.stand("bay_palm_c", -16, -66, turn=20)
    h.stand("bay_palm_b", 11, -89.5, turn=190, scale=1.1)
    h.stand("bay_chest", 1, -88, turn=180, scale=1.1)
    h.stand("bay_duck", 13.5, -9, turn=240)
    h.stand("barrel", -11.6, -10.5, turn=20)
    h.stand("barrel", -13.2, -7.6, turn=70)
    h.stand("crate", -11, -13.6, turn=35)
    h.stand("bay_peg", 12.5, -21, turn=80, tint="FF6B5A")
    h.stand("number_sign_3", -12, -3, turn=165)
    afloat(h, "bay_ship", 44, -76, turn=110, scale=3.0)
    afloat(h, "bay_gull", 13, -45, turn=140)
    afloat(h, "bay_buoy", -14, -43)
    h.scatter(["bay_shell_a", "bay_starfish", "bay_shell_b"], 8, clumps=4, scale=(0.6, 1.0))
    h.effect("cannon_fuse", (-3, 3.6, -21.6))
    h.effect("cannon_fuse", (5.9, 3.9, -23.2))
    bathroom(h, (0, -40), ("bay_mug", 17, 15), ("bay_shampoo", -48), ("bay_towel", -14))
    h.sound("bay", (0, 0, -40), range=100)
