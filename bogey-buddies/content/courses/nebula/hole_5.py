"""Robot Works: belts that run there and back, still tiles between them, and stamping machines with a clear beat."""

from golfkit import gadgets, outline
from golfkit.course import hole

from .dress import dust, moon, tracks
from .pieces import CYAN, FELT, LIME, ORANGE, PINK, bar, sky


@hole("nebula_5", "Robot Works", par=3, hint="Pick the belt that goes your way.")
def robot_works(h):
    deck = h.deck(**FELT)
    lane = deck.lane(width=8).straight(44).left(90, 12).straight(16).tee()
    x, z = lane.xz(-1)
    deck.circle(x, z, 9.5)
    # The stamping machine beside each still tile pushes lazy balls over to the belt that helps.
    for distance, way in ((14, 1), (32, -1)):
        gadgets.conveyor(h, lane.at(distance, -2 * way), speed=17, tint=LIME)
        gadgets.conveyor(h, lane.at(distance, 2 * way, turn=180), length=4, speed=6, tint=PINK)
        gadgets.piston(h, lane.at(distance + 9, -4 * way, turn=-90 * way), period=4, phase=0.25 + 0.25 * way)
    deck.cup(x - 2.5, z + 3)
    deck.rail(outline.circle(x, z, 14), 1.8)
    h.path = [(0, 0, -3), (-2, 0, -9), (-2, 0, -20), (2, 0, -27), (2, 0, -38), (0, 0, -44), *(
        (lane.xz(d)[0], 0, lane.xz(d)[1]) for d in (50, 56, 62, 67, 72)), (x - 2.5, 0, z + 3)]  # fmt: skip
    h.gallery = (x - 1, 1.6, z + 18.5, 0, 0, 0)
    h.island(**moon("steel", 1.0))

    # The packing hall: two robots, boxes, and a frame full of cogwheels over the way.
    h.stand("robot_packer", 10.5, -21, turn=110, scale=1.15)
    h.stand("robot_packer", -11, -35, turn=235, scale=1.15)
    h.stand("star_box", 11.5, -30, turn=20)
    h.stand("star_box", 9.5, -34.5, turn=70, scale=0.85)
    h.stand("star_box", -11.5, -15, turn=40, scale=1.1)
    h.stand("control_desk", -11.5, -8, turn=215)
    h.stand("robot_boxed", 13.5, -42, turn=150, scale=1.1)  # they have packed him too
    for side in (-1, 1):
        bar(h, (side * 6.6, -2, -46.5), (side * 6.6, 12, -46.5), 0.9, "5561B8", "gloss")
    bar(h, (-7.2, 12, -46.5), (7.2, 12, -46.5), 1.0, "5561B8", "gloss")
    for at, scale, color in (
        ((-3.6, 13.6, -46.5), 1.0, ORANGE),
        ((1.9, 14.2, -46.5), 1.15, PINK),
        ((6.9, 12.4, -46.5), 0.75, CYAN),
    ):
        h.place("gear_big", (*at, 0, 0, 0), scale=scale, tint=color, solid=False)
    h.scatter(["screw_big", "nut_big", "oil_can"], 7, clumps=3, scale=(0.5, 0.9))
    h.scatter("crater_small", 4, scale=(0.6, 1.2))
    h.scatter(["crystal_b", "crystal_c"], 4, scale=(0.8, 1.3))
    # Beside the tee.
    h.land.clear(7.5, 4, 2.5)
    h.corner("moon_blocks", 9.6, 1.5, 155, tint=dust("steel"))
    h.corner("moon_top", -9.5, 2.5, 215, 0.95, tint=dust("steel"))
    tracks(h, "steel", ("round", [(-10.5, -4), (-7.5, 7), (0, 9.5), (6, 7.5), (8.5, 4)]))
    sky(h, [(-30, 18, -78, 1.6), (12, 28, -96, 2), (32, 20, -74, 1.4), (-46, 24, -50, 1.2)])
    h.light((0, 8, -23), ORANGE, 20)
    h.light((0, 8, -40), CYAN, 20)
    h.light((x, 8, z), LIME, 20)
    h.sound("conveyor", (0, 1, -14))
    h.sound("clockwork", (0, 12, -46))
