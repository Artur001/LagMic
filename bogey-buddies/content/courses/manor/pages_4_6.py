"""Pages 4 to 6: the clock, the three mirrors and the pumpkin as big as a hall."""

from golfkit import gadgets, outline
from golfkit.course import hole

from .looks import FLESH, MINT, ORANGE, VIOLET, book_land, face, floor, main_way, mirrors, mousehole, ring, swinging, welcome, wild_paper


@hole("manor_4", "Grandfather's Clock", par=3, hint="Tick: wait. Tock: go!")
def grandfathers_clock(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(40).right(85, 14, bank=9).straight(12).left(75, 12).straight(8).tee()
    deck.circle(*lane.xz(-1), 8.5)
    lane.cup(-1, dish=0.3)
    deck.rail(lane.stretch(37, 80), 3)
    # Behind the clock its spring lies on the lane: who comes through the middle is wound up for the bend.
    gadgets.boost(h, lane.at(32), length=4, power=0.45)
    h.place("haunt_clock", (0, 0, -20, 0, 180, 0))
    swinging(h, lane.at(20), "haunt_pendulum", period=5, angle=17)
    x, z = lane.xz(-1)
    # The mouse has a cottage in the rail right behind the clock, and another one at the green.
    mousehole(h, lane.at(29, side=4, turn=90), ring(x, z, 8.4, 60))
    main_way(h, lane)
    book_land(h, (18, -48), popups=[(-20, -62, 2.4), (30, -30, 1.8), (56, -16, 2.0)], shape=outline.rect(18, -86, 58, 28), wild=0.7)

    h.stand("haunt_cogs", -11.5, -27, 165, 1.4)
    h.stand("haunt_cogs", 12, -24, 200, 1.15)
    h.stand("haunt_pages_night", 20, -99, 180, up=-2)
    # The mouse keeps the time, and the ghost was hiding in the dust behind the case.
    face(h, "haunt_mouse", 8.8, -9, (0, 6), 1.5)
    face(h, "haunt_ghost_sneeze", -11, -46, (0, -8), 1.6)
    h.stand("haunt_tree_c", 30, -34, 0, 1.2)
    face(h, "haunt_armchair", 14, -39, (4, -52), 1.15)
    h.stand("haunt_teapot", 20, -36, 150, 0.9)
    h.place("haunt_stars", (12, 30, -84, 0, 180, 0), scale=1.3)
    face(h, "haunt_pumpkin_1", -9, -12, scale=1.2)
    face(h, "haunt_pumpkin_2", x + 13, z + 9, scale=1.4)
    wild_paper(h, trees=6, pumpkins=3, small=7, seed=12)
    welcome(h, ("haunt_books_b", -10, -3.5, 0.9), ("haunt_tuft", -7.4, -3, 1.1), ("haunt_tuft", 7.4, 0, 1.1), ("haunt_mushrooms", 10, -2, 1.0))
    h.sound("clockwork", (0, 8, -20), 45)
    h.sound("manor", (10, 8, -60), 60)
    h.effect("fireflies", (14, 3, -44))
    h.effect("sparks", (-11.5, 5, -27), 0.6, "FFD98A")
    h.corner("haunt_corner_ink", 9.5, 3.8, 160)
    h.corner("haunt_corner_tea", -10, 1.8, 205)
    h.flyover = [(x + 6, 17, z + 26, x, 2, z - 4), (3, 15, 17, 0, 12.5, -20), (0, 7.6, 11, 0, 1.0, -14)]


@hole("manor_5", "Three Mirrors", par=3, hint="One mirror shows the flag. The others show a snail.")
def three_mirrors(h):
    hall = floor(h)
    hall.polygon([(-5, 1), (5, 1), (5, -9), (13.8, -15), (13.8, -32), (-13.8, -32), (-13.8, -15), (-5, -9)], heading=0)
    hall.tee(0, -3)
    # A shelf hides the best mirror from a straight ball: go around it, or play it over the side.
    hall.cut(outline.rect(5.4, -18.5, 5, 1.8, 12))
    # A tea table in the middle, so that nobody rolls straight on without a look at the pictures.
    hall.cut(outline.circle(-2.5, -22, 1.6))
    top = floor(h, y=5)
    # The good mirror opens on a short lane with one bend, the snails on two long ones.
    top.circle(-6, -66, 9.5)
    good = top.lane((11, -37), width=8).straight(17).left(90, 12).straight(3)
    bend = top.lane((-28, -28), width=7).straight(26).right(90, 12).straight(6)
    runway = top.lane((-47, -66), heading=-90, width=7).straight(24)
    top.rail(good.stretch(10, 34), 1.8)
    top.cup(-9, -69)
    ways = ((-9.2, runway, VIOLET, "haunt_sign_snail"), (0, bend, ORANGE, "haunt_sign_snail"), (9.2, good, MINT, "haunt_sign_flag"))
    for x, way, tint, sign in ways:
        mirrors(h, hall.at(x, -30.6), way.at(1.8), tint, sign)
    h.gallery = (4, 5, -81.5, 0, 165, 0)
    book_land(h, (-4, -46), y=-4.4, popups=[(-52, -40, 2.2), (28, -52, 2.4)], margin=9, shape=outline.rect(0, -84, 60, 14), wild=0.6)

    h.place("haunt_moon_carpet", good.at(7))
    welcome(h, ("haunt_tuft", 7.5, 1.5, 1.2), ("haunt_tuft", -8, -1, 1.1))
    h.place("haunt_teapot", (-2.5, 1.25, -22, 0, 160, 0), scale=0.85, solid=False)
    h.stand("haunt_pages_night", -2, -97, 180, up=-3)
    h.place("haunt_moon", (24, 32, -82, 0, 180, 0))
    # He has given up scaring for today and sells tickets instead.
    face(h, "haunt_ticket_booth", 12, -6, (-2, 4), 1.1)
    face(h, "haunt_candelabra", -11, -7)
    h.stand("haunt_tree_b", -19, -14, 170, 1.1)
    h.scatter(["haunt_pumpkin_3_plain", "haunt_page_leaf"], 5, scale=(0.7, 1.1), keep_off=2.5, seed=6)
    h.sound("manor", (0, 8, -40), 60)
    h.sound("portal_hum", (0, 3, -30), 26)
    h.corner("haunt_corner_sweets", -10, 2, 205)
    h.corner("haunt_corner_popup", 10.5, 3.5, 150, lie=True)
    h.flyover = [(14, 20, -42, -7, 5, -70), (3, 9, -8, 0, 6, -31), (0, 7.6, 11, 0, 1.0, -14)]


@hole("manor_6", "Pumpkin Belly", par=2, hint="Everything rolls to the middle.")
def pumpkin_belly(h):
    way = floor(h)
    lane = way.lane(width=8).straight(12).tee()
    belly = floor(h, felt=FLESH, stripes=False)
    belly.lane(lane.end(), width=8).straight(8)
    x, z = 0, -34
    belly.circle(x, z, 17)
    belly.bowl(x, z, 17, 1.25)
    belly.cup(x, z)
    h.connect(lane.at(-1), belly.at(0, -14))
    # One seed lies in the straight line to the cup: the bowl has to do the work.
    for bx, bz in ((0, -25), (-9.5, -31), (9.5, -31), (-6, -42.5), (6, -42.5)):
        gadgets.bumper(h, belly.at(bx, bz), tint="FFE9B0")
    h.gallery = (-22, 0.6, -12, 0, -45, 0)
    book_land(h, (2, -34), popups=[(-44, -40, 2.4), (48, -44, 2.2)], shape=outline.ellipse(0, -36, 33, 31), wild=0.4)

    h.stand("haunt_pumpkin_hall", x, z, 180, up=0.2)
    h.place("haunt_pumpkin_lid", (0, 34, -40, 14, 0, -8))
    h.place("haunt_moon", (27, 31, -52, 0, 180, 0), scale=1.1)
    h.place("haunt_stars", (-22, 30, -50, 0, 180, 0), scale=1.4)
    # The ghost lives here. He says BOO and is dreadfully sorry straight away.
    face(h, "haunt_ghost_boo", 11, -9, (0, 4), 1.5)
    h.stand("haunt_vine", -10.5, -7, 30, 1.2)
    h.stand("haunt_vine", 14, -2, 160, 1.1)
    h.stand("haunt_vine", 26, -20, 70, 1.3)
    face(h, "haunt_pumpkin_2", 8.5, -3, scale=1.3)
    face(h, "haunt_pumpkin_3", -9, -1, scale=1.1)
    h.scatter(["haunt_tree_a", "haunt_tree_b", "haunt_tree_c"], 6, scale=(0.8, 1.1), keep_off=8, seed=5)
    h.scatter(["haunt_pumpkin_1_plain", "haunt_pumpkin_2_plain", "haunt_pumpkin_3_plain", "haunt_mushrooms"], 12, clumps=4, scale=(0.5, 1.4), keep_off=7, seed=7)
    h.sound("manor", (0, 8, -34), 60)
    h.effect("embers", (0, 2, -46), 1, "FFB35C")
    h.effect("fireflies", (12, 3, -8))
    h.corner("haunt_corner_ink", 9, 4, 160)
    h.corner("haunt_corner_tea", -9.5, 4.5, 210)
    h.flyover = [(15, 8, -14, -3, 11, -50), (-13, 15, 2, 0, 3, -34), (0, 7.6, 11, 0, 1.0, -14)]
