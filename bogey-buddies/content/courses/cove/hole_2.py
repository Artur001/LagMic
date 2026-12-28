from golfkit import outline
from golfkit.course import hole


@hole("cove_2", "Message in a Bottle", par=2, hint="Through the bottle, or over the sand?")
def message_in_a_bottle(h):
    deck = h.deck()
    start = deck.lane((0, 0), width=12).straight(14).tee(4)
    # The bottle: a narrow neck, a wide belly with the ship in its middle, a round hole in the bottom.
    neck = deck.lane((0, 0, -13), width=4.4).straight(9)
    belly = deck.lane((0, 0, -20), width=8.4).straight(20)
    deck.lane((0, 0, -39), width=5).straight(6)
    deck.cut(outline.ellipse(-0.9, -30, 1.5, 3.6, 0))
    # The open sand path round it.
    path = deck.path([(3, -9), (13, -14), (15, -30), (12, -44), (2, -51)], width=7, radius=6)
    deck.patch(outline.ellipse(14.5, -26, 5, 5), "Sand")
    deck.patch(outline.ellipse(13, -40, 5, 3), "Sand")
    deck.circle(0, -51, 9)
    deck.cup(1.6, -53, dish=0.35)
    h.path = [(0, 0, -4), (0, 0, -20), (1.6, 0, -30), (0.5, 0, -40), (1.6, 0, -53)]
    h.island(margin=15)
