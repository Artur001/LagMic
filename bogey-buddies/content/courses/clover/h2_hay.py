"""Hole 2: a corner with a slanted wall of hay. One clean bank is the ace. A mouse knows a way through the hay stack."""

from golfkit import outline
from golfkit.course import hole

from . import farm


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
    away.cup(-3)
    farm.island(h, shape=outline.rect(8, -42, 54, 16))
    x, z = 0.35 - 0.95 * 0.707 - 0.35, -29.65 - 0.95 * 0.707 - 0.35
    h.stand("hay_wall", x, z, -135, up=0.9)
    h.place("hay_stack", tunnel.at(8.6))
    h.stand("scarecrow", 14, -44, 180, 1.1)
    h.stand("sheep_hay", -14, -12, -60)
    h.stand("number_sign_2", -8.2, -7, 160)
    farm.fence(h, 2, -42.5, 0, 1)
    farm.fence(h, 19, -42.5, 0, 1)
    for x, z, turn in ((-13, -27, 20), (-12.6, -30.4, 80)):
        h.stand("hay_bale", x, z, turn, solid=False)
    h.stand("hen", -10.4, -20, 240)
    h.stand("bee_hive", 40.5, -36, 150)
    h.stand("field_wheat", 27, -8, 20)
    h.stand("sunflowers", 36, -26, 190)
    farm.grow(h, 5, trees=6, bushes=4, flowers=5, pumpkins=4)
    h.land.clear(-3, 9, 5)
    h.corner("corner_garden", -11.2, -2.2, 200, lie=True)
    h.corner("corner_letter", 11.7, -4.2, 160)
    farm.sky(h, ("a", 24, 8, -72, 15, 1.1), ("b", -34, 4, -44, 0, 1.2), ("c", 62, -6, -30, 80, 0.9))
    h.sound("meadow", (10, 3, -30), range=60)
