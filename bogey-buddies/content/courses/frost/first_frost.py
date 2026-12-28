from golfkit import outline
from golfkit.course import hole


@hole("frost_1", "First Frost", par=2, hint="Ice makes the ball run and run.")
def first_frost(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(24).right(32, 16).straight(11)
    deck.circle(*lane.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1, dish=0.45)
    deck.rail(outline.circle(*lane.xz(-1), 11), 1.6)
    deck.rail(lane.stretch(20, 38, "left"), 2)
    deck.patch(outline.ellipse(*lane.xz(15), 3.1, 6.5), "Ice")
    h.island()
