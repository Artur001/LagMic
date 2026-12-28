from golfkit import outline
from golfkit.course import hole

from .machines import afloat, bathroom


@hole("cove_2", "Message in a Bottle", par=2, hint="Through the bottle, or over the sand?")
def message_in_a_bottle(h):
    deck = h.deck()
    deck.lane((0, 0, 0), width=13).straight(11).tee(4)
    # The bottle: its neck starts as a funnel, the belly holds a little ship, the way out is a round hole in the bottom.
    deck.polygon([(-6.5, -10), (6.5, -10), (2.6, -16), (2.6, -24), (-2.6, -24), (-2.6, -16)])
    deck.lane((0, 0, -21), width=10).straight(19)
    deck.lane((0, 0, -39), width=5.6).straight(7)
    deck.cut(outline.ellipse(-0.9, -30, 1.45, 3.4, 0))
    # The open sand path round it.
    deck.path([(4, -6), (13, -11), (16, -28), (13, -44), (3, -52)], width=7, radius=7)
    deck.patch(outline.ellipse(15.5, -24, 6, 4.5), "Sand")
    deck.patch(outline.ellipse(14.5, -39, 6, 3), "Sand")
    deck.circle(0, -52, 9)
    deck.rail(outline.rect(8, -34, 40, 60) - outline.rect(0, -25, 14, 38), 1.7)
    deck.cup(3.3, -53.5)
    h.path = [(0, 0, -4), (0, 0, -16), (1.6, 0, -24), (2.3, 0, -30), (1.2, 0, -40), (2.4, 0, -53)]
    h.island(margin=17)

    h.place("bay_bottle", (0, 0, -30, 0, 0, 0))
    h.place("bay_ship", (-0.9, 0.75, -30, 0, 0, 0), scale=0.92, solid=False)
    h.stand("bay_big_cork", -13, -8, turn=125, scale=1.05)
    h.stand("bay_palm_b", -13.5, -47, turn=10, scale=1.2)
    h.stand("bay_palm_a", -13.5, -58, turn=200, scale=1.05)
    h.stand("bay_palm_c", 24, -20, turn=80)
    h.stand("bay_duck", -12.5, -36, turn=232)
    h.stand("bay_crab", 22, -9, turn=130)
    h.stand("bay_sandcastle", 24, -46, turn=100, scale=0.9)
    h.stand("number_sign_2", -9.5, -3, turn=165)
    afloat(h, "bay_paper_boat", 38, -30, turn=20, scale=1.3)
    afloat(h, "bay_buoy", -30, -26)
    h.scatter(["bay_mail", "bay_shell_a", "bay_shell_b", "bay_starfish"], 10, clumps=4, scale=(0.6, 1.0))
    h.scatter("bay_coral_a", 2, scale=(0.7, 0.9))
    bathroom(h, (0, -30), ("bay_duck", -16, 25), ("bay_towel", 24))
    h.sound("bay", (0, 0, -30), range=90)
