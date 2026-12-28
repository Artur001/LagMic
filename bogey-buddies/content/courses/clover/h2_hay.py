"""Hole 2: a corner with a slanted wall of hay. One clean bank is the ace. A mouse knows a way through the hay stack."""

from golfkit import outline
from golfkit.course import hole


@hole("clover_2", "Hay Turn", par=2, hint="Bounce off the hay. Or ask the mouse.")
def hay_turn(h):
    deck = h.deck()
    lane = deck.lane((0, 0), width=9).straight(29.5)
    deck.rect(-0.0, -30, 9, 9)
    away = deck.lane((-4.5, -30), heading=-90, width=9).straight(34)
    deck.circle(*away.xz(-3), 8)
    # The corner is cut off at 45 degrees; hay bales stand there instead of a rail.
    corner = outline.polygon([(-9, -20.3), (-4.5, -24.8), (5.2, -34.5), (0, -40), (-9, -40)])
    deck.cut(corner)
    deck.open(outline.rect(0.35, -29.65, 2.2, 10.6, 45))
    # The mouse hole: a narrow lane under the hay stack.
    tunnel = deck.lane((4.0, -13.0), heading=-41, width=3.4).straight(18)
    lane.tee(3)
    away.cup(-3, dish=0.35)
    h.island()
    x, z = 0.35 - 0.95 * 0.707 - 0.35, -29.65 - 0.95 * 0.707 - 0.35
    h.stand("hay_wall", x, z, -135, up=0.9)
    h.place("hay_stack", tunnel.at(8.6))
