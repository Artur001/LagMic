"""Robot Works: belts that run there and back, still tiles between them, and stamping machines with a clear beat."""

from golfkit import gadgets, outline
from golfkit.course import hole

from .pieces import FELT


@hole("nebula_5", "Robot Works", par=3, hint="Pick the belt that goes your way.")
def robot_works(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=8).straight(48).left(90, 12).straight(16).tee()
    x, z = lane.xz(-1)
    deck.circle(x, z, 9.5)
    # The stamping machine beside each still tile pushes lazy balls over to the belt that helps.
    for distance, way in ((15, 1), (32, -1)):
        gadgets.conveyor(h, lane.at(distance, -2 * way), speed=15)
        gadgets.conveyor(h, lane.at(distance, 2 * way, turn=180), speed=9)
        gadgets.piston(h, lane.at(distance + 8.5, -4 * way, turn=-90 * way), period=4, phase=0.25 + 0.25 * way)
    h.solid("Cylinder", "Metal", lane.at(-15, -1.4, 1.2)[:3] + (0, 0, 90), (2.4, 2.4, 2.4))
    deck.cup(x - 2.5, z + 4)
    deck.rail(outline.circle(x, z, 14), 1.8)
    h.path = [(0, 0, -3), (-2, 0, -9), (-2, 0, -20), (2, 0, -27), (2, 0, -38), (0, 0, -47), *(
        (lane.xz(d)[0], 0, lane.xz(d)[1]) for d in (52, 58, 64, 70, 76)), (x - 2.5, 0, z + 4)]  # fmt: skip
    h.island()
