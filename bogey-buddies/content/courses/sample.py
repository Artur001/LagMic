"""The example of golfkit/README.md, once in every world. It is built into build/lab/ and never gets into the game."""

from golfkit import outline
from golfkit.course import hole


@hole("sample_1", "Round the Pond", par=2, hint="Past the flowers, then up the hill.")
def round_the_pond(h):
    # The lane: straight, a left bend that climbs a hill, a right bend, and a round green at its end.
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(22).left(80, 14, rise=2.5, bank=6).right(80, 12).straight(5)
    deck.circle(*lane.xz(-1), 8.5)
    lane.tee()
    lane.cup(-1, dish=0.4)

    # Things to play with: a flower bed to go around, a soft hump, a bunker beside the green.
    deck.cut(outline.ellipse(*lane.xz(15, -1), 1.4, 2.6))
    lane.hump(50, 10, 0.4)
    deck.patch(outline.ellipse(*lane.xz(-4, 5.5), 2.6, 3.4, lane.heading(-4)), "Sand")

    # The land: a pond in the bend and a hill behind the green.
    pond = outline.blob([(8, -24), (14, -28), (13, -38), (6, -40), (1, -34), (3, -27)])
    back = lane.xz(-1)
    h.island(ponds=[pond], hills=[(back[0] - 6, back[1] - 20, 13, 4)])

    # Scenery: a sign at the tee, a few crates, small things strewn over the grass.
    h.stand("number_sign_1", *lane.xz(6, side=-7.5), turn=160)
    h.scatter("crate", 3, clumps=1, scale=(0.7, 1.1))
    h.scatter(["button_big", "paper_star"], 9, scale=(0.5, 0.8), keep_off=3)
    h.sound("water_flow", (8, -2, -32))


for number, world in enumerate(("frost", "cove", "manor", "nebula"), 2):
    hole(f"sample_{number}", f"Round the Pond, {world}", par=2, world=world)(round_the_pond)
