"""Pages 7 to 9: the staircase, the long hall and the last page."""

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .looks import book_land, face, floor, ghost_gate, mousehole, page_turn, ring, rug, spot, swinging, way_out, welcome


@hole("manor_7", "Upstairs, Downstairs", par=3, hint="Fall into the mirror and fly over the stairs.")
def upstairs_downstairs(h):
    top = floor(h, y=10, corner=0.4)
    top.rect(0, -8, 12, 18)
    top.tee(-1.5, -3)
    walk = top.lane((5, -5), heading=-90, width=8).straight(11).left(90, 11).straight(38).left(90, 11).straight(3)
    end = top.lane((0, -46), width=12).straight(27)
    green = end.xz(-3)
    top.circle(*green, 9)
    walk.to(end.at(17.5))
    end.cup(-3)
    top.open(outline.rect(0, -17, 11.9, 1))
    top.open(outline.rect(0, -46, 11.9, 1))
    top.rail(outline.rect(0, -66, 22, 22), 2)
    # Whoever rolls over the edge falls 10 studs onto a mirror and leaves the wall upstairs just as fast.
    pit = floor(h)
    pit.rect(0, -23.2, 12, 12)
    entry = h.zone("Portal", (0, 1.0, -23.2, 0, 0, 0), (11.6, 1.4, 11.6))
    way_out(h, (0, 9.6, -30.6, 16, 0, 0), entry)
    for x in (-6.6, 6.6):
        h.place("haunt_pit_wall", (x, 0, -23.2, 0, 90, 0))
        h.solid("Box", "Wood", (x, 5.8, -23.2, 0, 0, 0), (1.2, 11.6, 13))
    h.place("haunt_pit_wall", (0, 0, -29.8, 0, 0, 0))
    h.solid("Box", "Wood", (0, 9.5, -29.8, 0, 0, 0), (12, 19, 1.2))
    h.place("haunt_floor_mirror", (0, 0, -23.2, 0, 0, 0), solid=False)
    h.place("haunt_doorway", walk.at(36))
    swinging(h, walk.at(36), "haunt_chandelier", period=5)
    h.place("haunt_down_arrow", (0, 11.4, -23.2, 0, 180, 0), solid=False)
    book_land(h, (6, -44), popups=[(-34, -52, 2.8), (-30, -30, 2.4), (46, -48, 2.6)], around=[pit], shape=outline.rect(6, -40, 56, 84), wild=0.4)

    h.stand("haunt_stairs", 0, -38.4, 0, 1.0)
    h.stand("haunt_pages_hall", 2, -92, 180, up=2)
    h.place("haunt_portrait_egg", (-6.0, 4.4, -23.2, 0, -90, 0), solid=False)
    h.place("haunt_ghost_stuck", (-10.5, h.ground(-10.5, -38), -38, 0, -150, 0), scale=1.6)
    h.scatter(["haunt_books_b", "haunt_candles", "haunt_pumpkin_1_plain", "haunt_tree_c"], 6, keep_off=4, seed=3)
    welcome(h, ("haunt_tree_a", -14, -10, 1.25), ("haunt_tree_b", -17, -20, 1.5), ("haunt_tree_c", 15, -22, 1.4))
    h.sound("manor", (0, 8, -40), 70)
    h.flyover = [(17, 23, -42, 0, 9, -74), (14, 24, -6, 0, 3, -27), (-1.5, 17.6, 11, -1.5, 11.0, -14)]


@hole("manor_8", "The Long Hall", par=3, hint="Three shy ghosts lift their sheets, one after another.")
def long_hall(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(70).right(90, 12, bank=6).straight(24).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1)
    deck.rail(lane.stretch(12, 95), 2.2)
    # The servants' corridor: no ghosts, two bends, one stroke more.
    side = deck.path([(-3, -9), (-13, -14), (-13, -49), (-3, -55.5)], width=5.2, radius=6)
    for i in range(3):
        ghost_gate(h, lane.at(18 + 15 * i), period=5, phase=0.55 - 0.15 * i)
    rug(deck, lane, 25.5, 8)
    rug(deck, lane, 40.5, 8)
    rug(deck, lane, 87, 4)
    gadgets.conveyor(h, lane.at(66), length=8, speed=24, tint="C8446C")
    h.place("haunt_carpet_rolls", lane.at(66))
    h.place("haunt_doorway", lane.at(-15))
    swinging(h, lane.at(-15), "haunt_duster", period=5)
    x, z = lane.xz(-1)
    # Straight across from the end of the corridor the mouse has its front door.
    mousehole(h, lane.at(58.5, side=4, turn=90), ring(x, z, 8.9, 90))
    book_land(h, (18, -54), popups=[(-24, -72, 2.4), (30, -40, 2.0), (56, -60, 2.2)], shape=outline.rect(20, -94, 60, 18), wild=0.4)
    face(h, "haunt_mouse", 9.5, -55, (0, -30), 1.4)

    for i, prop in enumerate(("haunt_wall_window", "haunt_wall_plain", "haunt_wall_window")):
        h.stand(prop, 7.4, -12 - 14.4 * i, -90, up=-0.3)
    # Balls that the ghosts toss up bounce off the panelling.
    h.solid("Box", "Wood", (7.4, 4.5, -26.4), (0.8, 9.6, 43))
    h.place("haunt_portrait_fish", (6.8, 4.4, -24.4, 0, 90, 0))
    h.place("haunt_portrait_aunt", (6.8, 4.2, -28.8, 0, 90, 0))
    h.stand("haunt_pages_hall", 14, -103, 180, up=-2)
    h.stand("haunt_candelabra", -6.6, -30, 90, 0.95)
    face(h, "haunt_ghost_peek", -19.5, -28, (-6, -4), 1.4)
    h.stand("haunt_teapot", 20, -64, 90, 1.1)
    h.gallery = (x - 2, 0.6, z + 15, 0, 0, 0)
    face(h, "haunt_armchair", x + 12, z + 6, (x, z), 1.15)
    h.scatter(["haunt_books_a", "haunt_candles", "haunt_pumpkin_2_plain", "haunt_page_leaf"], 5, keep_off=3, seed=9)
    h.scatter(["haunt_tree_c"], 3, scale=(0.8, 1.1), keep_off=5, seed=9)
    h.sound("manor", (0, 8, -40), 60)
    welcome(h, ("haunt_tuft", -7.5, 1, 1.2), ("haunt_candles", -9.5, -4, 1.1), ("haunt_tuft", 7.5, 0, 1.1))
    h.sound("conveyor", (0, 1, -66), 25)
    h.flyover = [(36, 14, -66, 20, 3, -90), (-10, 13, 4, 1, 2, -36), (0, 7.6, 11, 0, 1.0, -14)]


@hole("manor_9", "The Last Page", par=3, hint="Over the turning pages, in at the door, out of the attic.")
def last_page(h):
    # High enough for the lanes to lie on the open book.
    level = 8
    first = floor(h, y=level, corner=0.4)
    a = first.lane(width=9).straight(18).tee()
    second = floor(h, y=level, corner=0.4)
    b = second.lane((0, -26.05), width=9).straight(20)
    third = floor(h, y=level, corner=0.4)
    c = third.lane((0, -54.1), width=9).widen(10, 5).straight(14)
    second.rail(outline.rect(0, -36, 12, 22), 3)
    third.rail(outline.rect(0, -66, 16, 28) - outline.rect(0, -65.5, 6, 6), 3)
    door = c.at(-1.2)
    pot = c.xz(11)
    third.cut(outline.circle(*pot, 1.2))
    # The doormat keeps balls that bounce off the candle from rolling back under a raised page.
    rug(third, c, 5, 6.5)
    for deck, z in ((first, -18), (second, -26.05), (second, -46.05), (third, -54.1)):
        deck.open(outline.rect(0, z, 9.2, 0.5))
    page_turn(h, a.end())
    page_turn(h, b.end(), phase=0.5)
    h.connect(a.at(-1), b.at(1))
    h.connect(b.at(-1), c.at(1))
    front = door[2] - 0.6
    attic = floor(h, y=level + 12)
    d = attic.lane((14, front - 5), heading=90, width=6).straight(8)
    attic.rail(outline.rect(8, front - 5, 26, 14), 2.6)
    entry = h.zone("Portal", spot(door, (0, 2.4, 0.9)), (4.4, 4.8, 2.6))
    way_out(h, d.at(1.6), entry, prop=None)
    slide = track.tube(h, d.end()).straight(32, rise=-5)
    tray = floor(h, y=slide.end()[1], felt=("8FC7A8", "A3D6B8"))
    e = tray.lane(slide.end(), width=6).straight(7)
    x, z = e.xz(-1)
    x -= 8
    tray.circle(x, z, 8)
    tray.cup(x - 1, z)
    tray.rail(outline.circle(x, z, 11), 2.8)
    # His napkin catches balls that come down the slide too fast.
    tray.patch(outline.rect(x + 9.5, z, 5.5, 5, 90), "Sand", depth=0, look="fabric", color="C8446C")
    book = outline.rect(0, -22, 38, 58)
    book_land(h, (-14, -44), y=-0.6, popups=[(-60, -60, 2.0), (34, -56, 2.4)], margin=8, around=[], shape=[book, outline.rect(x / 2 + 6, z - 3, 80, 30)], hills=[(0, -22, 46, -4)], wild=0.2)

    h.place("haunt_giant_book", (0, level - 5.6, -22, 0, 0, 0))
    h.place("haunt_mansion", (0, level, front, 0, 180, 0))
    h.place("haunt_wall_candle", (pot[0], level + 1.2, pot[1], 0, 0, 0), scale=1.3, solid=False)
    h.place("haunt_tray", (x, e.at(-1)[1], z, 0, 0, 0))
    h.place("haunt_giant_ghost", (x, e.at(-1)[1] - 11.2, z - 16.5, 0, 180, 0), scale=1.3)
    h.place("haunt_moon", (34, 40, front - 12, 0, 180, 0), scale=1.2)
    # Small pop-ups on both pages beside the lane.
    for prop, px, pz, turn, scale in (
        ("haunt_tree_a", -13, -12, 170, 0.75), ("haunt_tree_c", -15.5, -20, 200, 0.75), ("haunt_hills_b", 13, -15, 175, 0.8),
        ("haunt_tree_b", 14, -36, 190, 0.8), ("haunt_hills_b", -13, -38, 185, 0.8), ("haunt_tuft", 9, -4, 180, 1), ("haunt_tuft", -9, -3, 180, 1),
    ):  # fmt: skip
        h.place(prop, (px, level - 2.2, pz, 0, turn, 0), scale=scale, solid=False)
    h.sound("manor", (0, 8, -50), 70)
    h.gallery = (x - 18, e.at(-1)[1] + 2.5, z + 2, 0, -90, 0)
    h.flyover = [(-18, 24, -36, -46, 19, -88), (17, 25, -26, 0, 17, -75), (0, level + 7.6, 11, 0, level + 1, -14)]
