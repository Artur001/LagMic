"""Pages 7 to 9: the staircase, the long hall and the last page."""

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .looks import book_land, face, floor, ghost_gate, main_way, mousehole, page_turn, ring, rug, spot, swinging, way_out, welcome


@hole("manor_7", "Upstairs, Downstairs", par=3, hint="Fall into the mirror and fly over the stairs.")
def upstairs_downstairs(h):
    top = floor(h, y=10, corner=0.4)
    top.rect(0, -8, 12, 18)
    top.tee(-1.5, -3)
    # The gallery runs around the stairwell and straight on to the green; the flying balls land beside it.
    walk = top.lane((5, -5), heading=-90, width=8).straight(11).left(90, 11).straight(38).left(90, 11).straight(33)
    top.rect(0, -54, 12, 20)
    green = (-17.5, -65.5)
    top.circle(*green, 9)
    top.cup(-20, -66.5)
    top.open(outline.rect(0, -17, 11.9, 1))
    top.open(outline.rect(0, -44, 11.9, 1))
    top.rail(outline.rect(-6, -66, 50, 24), 2)
    # Whoever rolls over the edge falls 10 studs onto a mirror, and it throws every ball over the stairs, shy or not.
    pit = floor(h)
    pit.rect(0, -23.2, 12, 12)
    entry = h.zone("Cannon", (0, 1.0, -23.2, 0, 0, 0), (11.6, 1.4, 11.6), power=47)
    h.link(entry, h.zone("PortalExit", (0, 10.6, -31.4, 45, 5, 0), (4.3, 1.8, 1.8), power=47))
    h.place("haunt_mirror", (0, 9.6, -30.6, 16, 0, 0))
    for x in (-6.6, 6.6):
        h.place("haunt_pit_wall", (x, 0, -23.2, 0, 90, 0))
        h.solid("Box", "Wood", (x, 5.8, -23.2, 0, 0, 0), (1.2, 11.6, 13))
    h.place("haunt_pit_wall", (0, 0, -29.8, 0, 0, 0))
    h.solid("Box", "Wood", (0, 9.5, -29.8, 0, 0, 0), (12, 19, 1.2))
    # The way everybody sees first: over the edge. The gallery is the slow road for those who do not trust mirrors.
    h.path = [(-1.5, 10, -3), (-1, 10, -8), (0, 10, -13), (0, 1, -23.2), (0, 10, -31), (0, 10, -50), (-1, 10, -56), (-3, 10, -61), (-7, 10, -64.5), (-13, 10, -65.5), (-20, 10, -66.5)]
    h.gallery = (3, 11.6, -81, 0, 130, 0)
    h.place("haunt_floor_mirror", (0, 0, -23.2, 0, 0, 0), solid=False)
    h.place("haunt_doorway", walk.at(36))
    swinging(h, walk.at(36), "haunt_chandelier", period=5)
    h.place("haunt_down_arrow", (0, 11.4, -23.2, 0, 180, 0), solid=False)
    book_land(h, (6, -44), popups=[(-38, -34, 2.0), (47, -48, 2.6), (-36, -90, 2.4)], around=[pit], shape=outline.rect(6, -40, 56, 84), wild=0.4)

    h.stand("haunt_stairs", 0, -37.4, 0, 0.9)
    h.stand("haunt_pages_hall", -2, -97, 180, up=2)
    h.place("haunt_portrait_egg", (-6.0, 4.4, -23.2, 0, -90, 0), solid=False)
    h.place("haunt_ghost_stuck", (-10.5, h.ground(-10.5, -38), -38, 0, -150, 0), scale=1.6)
    h.scatter(["haunt_books_b", "haunt_candles", "haunt_pumpkin_1_plain", "haunt_tree_c"], 6, keep_off=4, seed=3)
    welcome(h, ("haunt_tree_a", -14, -10, 1.25), ("haunt_tree_b", -17, -20, 1.5), ("haunt_tree_c", 15, -22, 1.4))
    h.sound("manor", (0, 8, -40), 70)
    h.sound("portal_hum", (0, 3, -23), 26)
    h.effect("magic_dust", (0, 3, -23.2), 1.4, "9FFFD0")
    h.effect("mist", (12, 1, -36))
    # The top floor stands on books, and under the tee is the reading corner.
    for x, z, turn in ((-4.2, -1.6, 8), (4.2, -1.8, -14), (-4.4, -13, 80), (4.4, -13.2, 95), (17.5, -5.5, 20), (21, -26, 70), (21, -40, 110)):
        h.stand("haunt_book_pillar", x, z, turn, solid=False)
    h.corner("haunt_corner_tea", 9.5, 3.5, 160)
    h.corner("haunt_corner_ink", -11, 2.5, 205)
    h.corner("haunt_armchair", 0, 0.6, 180)
    h.flyover = [(0, 23, -44, -18, 9, -72), (14, 24, -6, 0, 3, -27), (-1.5, 17.6, 11, -1.5, 11.0, -14)]


@hole("manor_8", "The Long Hall", par=3, hint="Three shy ghosts lift their sheets, one after another.")
def long_hall(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(70).right(90, 12, bank=6).straight(24).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1)
    deck.rail(lane.stretch(12, 95), 2.2)
    # The servants' corridor: no ghosts, two bends, one stroke more.
    side = deck.path([(-3, -9), (-13, -14), (-13, -49), (-3, -55.5)], width=6, radius=6)
    for i in range(3):
        ghost_gate(h, lane.at(18 + 15 * i), period=5, phase=0.55 - 0.15 * i)
    rug(deck, lane, 25.5, 6)
    rug(deck, lane, 40.5, 6)
    gadgets.conveyor(h, lane.at(66), length=8, speed=24, tint="C8446C")
    h.place("haunt_carpet_rolls", lane.at(66))
    h.place("haunt_doorway", lane.at(-15))
    swinging(h, lane.at(-15), "haunt_duster", period=5)
    x, z = lane.xz(-1)
    # Straight across from the end of the corridor the mouse has its front door.
    mousehole(h, lane.at(58.5, side=4, turn=90), ring(x, z, 8.9, 90))
    main_way(h, lane)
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
    h.effect("fireflies", (-12, 3, -30))
    h.effect("mist", (12, 1, -58))
    welcome(h, ("haunt_tuft", -7.5, 1, 1.2), ("haunt_candles", -9.5, -4, 1.1), ("haunt_tuft", 7.5, 0, 1.1))
    h.sound("conveyor", (0, 1, -66), 25)
    h.corner("haunt_corner_tea", 10, 1, 155)
    h.corner("haunt_corner_popup", -10.5, 0.5, 205, lie=True)
    h.flyover = [(36, 14, -66, 20, 3, -90), (-10, 13, 4, 1, 2, -36), (0, 7.6, 11, 0, 1.0, -14)]


@hole("manor_9", "The Last Page", par=3, hint="Over the turning pages, in at the door, out of the attic.")
def last_page(h):
    # High enough for the lanes to lie on the open book.
    level = 8
    first = floor(h, y=level, corner=0.4)
    a = first.lane(width=9).straight(18).tee()
    second = floor(h, y=level, corner=0.4)
    b = second.lane((0, -26.05), width=9).straight(20)
    # A candle on the middle page: the wide way past it is on the left.
    pot = b.xz(11, 1.3)
    second.cut(outline.circle(*pot, 1.1))
    third = floor(h, y=level, corner=0.4)
    # The last stretch narrows towards the front door, so that a shaky putt finds it too.
    c = third.lane((0, -54.1), width=9).straight(8).widen(5.4, 8).straight(3)
    second.rail(outline.rect(0, -36, 12, 22), 3)
    third.rail(outline.rect(0, -66, 16, 28) - outline.rect(0, -65.5, 6, 6), 3)
    door = c.at(-1.2)
    # The doormat keeps balls that bounce off the door posts from rolling back under a raised page.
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
    tray.cup(x - 1.5, z - 3)
    tray.rail(outline.circle(x, z, 11), 2.8)
    # His napkin catches balls that come down the slide too fast.
    tray.patch(outline.rect(x + 9.5, z, 5.5, 5, 90), "Sand", depth=0, look="fabric", color="C8446C")
    book = outline.rect(0, -22, 38, 58)
    book_land(h, (-14, -44), y=-0.6, popups=[(-60, -60, 2.0), (34, -56, 2.4)], margin=8, around=[], shape=[book, outline.rect(x / 2 + 6, z - 3, 80, 30)], hills=[(0, -22, 46, -4)], wild=0.2)

    h.place("haunt_giant_book", (0, level - 5.6, -22, 0, 0, 0))
    h.place("haunt_mansion", (0, level, front, 0, 180, 0))
    h.place("haunt_wall_candle", (pot[0], level + 1.2, pot[1], 0, 0, 0), scale=1.2, solid=False)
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
    h.effect("magic_dust", (door[0], level + 3, door[2] + 1), 1, "FFF3C4")
    h.effect("fireflies", (12, level + 2, -20))
    h.effect("fireflies", (x, e.at(-1)[1] + 4, z))
    h.gallery = (x - 18, e.at(-1)[1] + 2.5, z + 2, 0, -90, 0)
    # The last words, a bookmark and a blot of ink on the page that was so empty.
    for prop, px, pz, turn, scale in (
        ("haunt_letters_the", -11.6, 1.2, 196, 1), ("haunt_letters_end", 12.4, 1.2, 164, 1), ("haunt_bookmark", -13.4, -6, 28, 0.8),
        ("haunt_corner_ink", 7.4, 4.8, 165, 0.8),
    ):  # fmt: skip
        h.place(prop, (px, level - 2.3, pz, 0, turn, 0), scale=scale, solid=False)
    h.flyover = [(-18, 24, -36, -46, 19, -88), (17, 25, -26, 0, 17, -75), (0, level + 7.6, 11, 0, level + 1, -14)]
