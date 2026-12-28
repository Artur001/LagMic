"""Pages 1 to 3: the garden, the library and the hall with the first mirror."""

from golfkit import outline
from golfkit.course import hole

from .looks import book_land, face, floor, mirrors, welcome, wild_paper


@hole("manor_1", "Page One", par=2, hint="Around the pumpkin bed, left or right.")
def page_one(h):
    deck = floor(h)
    lane = deck.lane(width=9.6).straight(15).left(55, 15).right(55, 15).straight(10).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1, dish=0.35)
    # The bed in the bend: the inner way is short and narrow, the outer one wide and easy.
    bed = lane.xz(28, 0.9)
    deck.cut(outline.ellipse(*bed, 1.4, 2.7, lane.heading(28)))
    deck.rail(lane.stretch(40, 60), 1.7)
    x, z = lane.xz(-1)
    book_land(h, (-12, -40), popups=[(-44, -48, 2.2), (-40, -22, 1.6), (24, -36, 2.0)], shape=outline.ellipse(x, z - 20, 25, 13), hills=[(x, z - 21, 15, 2.2)])

    # The book opens: two pages stand up behind the crooked house.
    h.stand("haunt_pages_night", x, z - 31, 180, up=-1.5)
    h.stand("haunt_house", x + 1, z - 20, 180 + 5)
    h.place("haunt_garden_gate", lane.at(10.5))
    h.stand("haunt_moon", x + 21, z - 25, 180, up=27)
    h.place("haunt_pumpkin_1", (bed[0], 1.2, bed[1], 0, 170, 0), scale=0.95)
    for d, side, kind in ((21, -8, 3), (38, 7.6, 2)):
        px, pz = lane.xz(d, side)
        face(h, f"haunt_pumpkin_{kind}", px, pz, scale=1.25)
    # The small ghost's first try: BOO, in slippers and a sheet that ends at his knees.
    gx, gz = lane.xz(25, 9.5)
    face(h, "haunt_ghost_short", gx, gz, scale=1.35)
    for i in range(3):
        h.stand("haunt_fence", 10.5 + 0.8 * i, 1 - 6 * i, 90 + 8 * i)
        h.stand("haunt_fence", -11 - 0.5 * i, 2 - 6 * i, 90 - 4 * i) if i < 2 else None
    h.stand("haunt_tree_b", -17, -13, 160, 1.25)
    h.stand("haunt_tree_a", x + 17, z - 12, 0, 1.2)
    h.stand("haunt_vine", x + 13, z - 5, 40)
    welcome(h, ("haunt_tuft", 7.6, -5, 1.1), ("haunt_tuft", -8, 0.5, 1), ("haunt_tuft", 9, -20, 1.2))
    wild_paper(h, trees=5, pumpkins=4, small=8, seed=3)
    h.sound("manor", (x, 8, z - 14), 60)
    h.effect("fireflies", (6, 3, -22))
    h.effect("mist", (x + 6, 1, z - 12))
    h.corner("haunt_corner_sweets", 7.6, 2.6, 165, 0.8)
    h.corner("haunt_corner_popup", -7.6, 3.6, 200, 0.8, lie=True)
    h.flyover = [(x + 15, 14, z + 20, x, 9, z - 18), (9, 9, -12, -9, 2, -36), (0, 7.6, 11, 0, 1.0, -14)]


@hole("manor_2", "Bookworm Bend", par=2, hint="Bounce off the big atlas. Or find the worm's own way.")
def bookworm_bend(h):
    deck = floor(h)
    # A corner cut at 45 degrees: the ball that rolls straight on leaves towards the green.
    deck.polygon([(-6, 1), (5, 1), (5, -28), (34, -28), (34, -38), (4, -38), (-6, -28)], heading=0)
    deck.circle(34, -33, 8.5)
    # The worm has eaten a way through the shelf, straight from the tee to the green, 3.4 wide.
    worm = deck.lane((4, -9.5), heading=-50.7, width=3.4).straight(31)
    deck.tee(-3.2, -3.6)
    deck.cup(36.5, -31.6, dish=0.3)
    deck.cut(outline.circle(18, -31.2, 1.2))
    book_land(h, (14, -28), popups=[(-26, -52, 2.0), (56, -58, 1.8)], shape=outline.rect(12, -46, 50, 22), wild=0.5)

    h.stand("haunt_atlas", -4.6, -37, 180 + 45, up=0.2)
    h.place("haunt_wormhole", worm.at(11.5))
    h.stand("haunt_pages_hall", 9, -61, 180, up=-1)
    face(h, "haunt_bookworm", 20, -47, (-3, 0), 1.25)
    h.stand("haunt_book_wall_a", -11.5, -9, 88)
    h.stand("haunt_book_wall_b", -11.2, -20, 94)
    h.stand("haunt_books_a", 10, -3, 20, 1.2)
    h.stand("haunt_books_c", 16, -7, 200, 1.1)
    h.stand("haunt_books_b", 19, -6, 130, 1.3)
    face(h, "haunt_armchair", 45, -46, (30, -30), 1.25)
    h.stand("haunt_candelabra", 37.5, -47, 180, 1.2)
    h.stand("haunt_teapot", 41, -21, 60, 1.1)
    # The ghost hides behind the books, and there is no sheet long enough for that.
    h.stand("haunt_ghost_peek", -11.5, -14.7, -120, 1.3, up=1.6)
    h.place("haunt_spider", (14, 14, -45, 0, 180, 0), scale=1.2)
    h.place("haunt_wall_candle", (18, 1.3, -31.2, 0, 0, 0), scale=1.1, solid=False)
    h.scatter(["haunt_books_a", "haunt_books_b", "haunt_candles"], 5, scale=(0.7, 1.1), keep_off=3.5, seed=5)
    h.scatter(["haunt_page_leaf", "haunt_pumpkin_3_plain"], 8, scale=(0.7, 1), seed=2)
    welcome(h, ("haunt_tuft", 8, 1, 1.1), ("haunt_candles", -10, 1.5, 1), ("haunt_tuft", -8.6, -3.5, 1))
    h.light((-1, 9, -30), "FFC878", 22)
    h.gallery = (31.5, 1.6, -16, 0, -3.5, 0)
    h.sound("manor", (10, 8, -40), 60)
    h.effect("magic_dust", (worm.at(11.5)[0], 5, worm.at(11.5)[2]), 0.8, "FFD98A")
    h.effect("fireflies", (20, 6, -46))
    h.corner("haunt_corner_ink", 7.8, 2.6, 160)
    h.flyover = [(20, 12, -27, 38, 1, -32), (12, 15, -2, 8, 1, -32), (-3.2, 7.6, 11, -3.2, 1.0, -14)]


@hole("manor_3", "Mirror, Mirror", par=2, hint="Roll into the mirror. Its twin stands on the balcony.")
def mirror_mirror(h):
    hall = floor(h)
    # The floor sinks a little towards the mirror, so that shy putts get there as well.
    lane = hall.lane(width=8).straight(17).straight(9, rise=-1).straight(4).tee()
    balcony = floor(h, y=5)
    walk = balcony.lane((18, -5), width=8).straight(17).left(80, 12).straight(8)
    balcony.circle(*walk.xz(-1), 8.5)
    balcony.rail(walk.stretch(15, 60), 1.9)
    walk.cup(-1, dish=0.35)
    mirrors(h, lane.at(28.6), walk.at(1.4))
    x, z = walk.xz(-1)
    book_land(h, (2, -30), popups=[(-32, -58, 2.2), (40, -26, 1.8), (37, -58, 2.2)], shape=outline.rect(4, -44, 50, 30), wild=0.6)

    h.place("haunt_moon_carpet", lane.at(20))
    h.place("haunt_moon_carpet", walk.at(8.5))
    # A hall with portraits on the left; the small ghost wanted to float through one of the frames.
    for i, prop in enumerate(("haunt_wall_window", "haunt_wall_plain", "haunt_wall_window")):
        h.stand(prop, -8.6, -4 - 14 * i, 90, up=-0.4)
    h.place("haunt_portrait_aunt", (-8.0, 4.2, -14.5, 0, -90, 0), scale=1.05)
    h.place("haunt_portrait_fish", (-8.0, 4.0, -19, 0, -90, 0), scale=1.05)
    h.place("haunt_portrait_egg", (-8.0, 4.2, -23.4, 0, -90, 0), scale=1.05)
    face(h, "haunt_ghost_stuck", -8.5, -37.5, (0, 2), 1.5)
    h.stand("haunt_pages_night", x + 3, z - 27, 180, up=-3)
    h.place("haunt_moon", (x + 28, 30, z - 12, 0, 180, 0))
    h.stand("haunt_candelabra", 8.5, -2, 90, 1.1)
    face(h, "haunt_armchair", 27.5, -30, (18, -20), 1.1)
    h.stand("haunt_tree_b", x - 17, z - 4, 150, 1.2)
    h.place("haunt_bats", (24, 20, -42, 0, 180, 0))
    welcome(h, ("haunt_tuft", 7, 1.5, 1.2), ("haunt_mushrooms", 9, -12, 1.3), ("haunt_tuft", 7, -13, 1.1), ("haunt_books_b", 11.5, -5, 0.9))
    wild_paper(h, trees=5, pumpkins=4, small=7, seed=8)
    h.sound("manor", (0, 8, -30), 60)
    h.sound("portal_hum", (0, 3, -28), 24)
    h.effect("fireflies", (12, 3, -12))
    h.corner("haunt_corner_popup", 9.4, 1.4, 150, lie=True)
    h.flyover = [(23, 16, -16, x - 4, 9, z - 8), (10, 12, 0, -6, 3, -24), (0, 7.6, 11, 0, 1.0, -14)]
