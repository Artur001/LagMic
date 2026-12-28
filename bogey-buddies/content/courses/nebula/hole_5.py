"""Robot Works: belts that run there and back, still tiles between them, and stamping machines with a clear beat."""

from golfkit import gadgets, outline
from golfkit.course import hole

from .pieces import FELT


@hole("nebula_5", "Robot Works", par=3, hint="Pick the belt that goes your way.")
def robot_works(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=8).straight(45).left(90, 12).straight(12).tee()
    green = lane.xz(-1)
    deck.circle(*green, 9)
    for distance, way in ((16, 1), (31, -1)):
        gadgets.conveyor(h, lane.at(distance, -2 * way), speed=14)
        gadgets.conveyor(h, lane.at(distance, 2 * way, turn=180), speed=10)
    gadgets.piston(h, lane.at(23.5, 4, turn=90), period=4)
    gadgets.piston(h, lane.at(38.5, -4, turn=-90), period=4, phase=0.5)
    deck.cup(green[0] - 2, green[1] + 2, dish=0.35)
    h.island()
