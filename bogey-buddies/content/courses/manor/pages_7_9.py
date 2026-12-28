"""Pages 7 to 9: the staircase, the long hall and the last page."""

from golfkit import gadgets, outline, track
from golfkit.course import hole

from .looks import MINT, face, floor, ghost_gate, mirrors, page_turn, spot, swinging, way_out, wild_paper


@hole("manor_7", "Upstairs, Downstairs", par=3, hint="Fall into the mirror and fly over the stairs.")
def upstairs_downstairs(h):
    top = floor(h, y=10)
    top.rect(0, -8, 12, 18)
    top.tee(-1.5, -3)
    walk = top.lane((5, -5), heading=-90, width=8).straight(11).left(90, 11).straight(38).left(90, 11).straight(3)
    end = top.lane((0, -46), width=12).straight(27)
    green = end.xz(-3)
    top.circle(*green, 9)
    walk.to(end.at(17.5))
    end.cup(-3)
    top.open(outline.rect(0, -17, 11, 3))
    top.open(outline.rect(0, -46, 11, 2))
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
    h.island(around=[pit], shape=outline.rect(6, -40, 56, 84), wild=0.4)

    h.stand("haunt_stairs", 0, -38.4, 0, 1.0)
    h.stand("haunt_pages_hall", 2, -92, 180, up=2)
    h.place("haunt_portrait_egg", (-6.0, 4.4, -23.2, 0, -90, 0), solid=False)
    h.place("haunt_ghost_stuck", (-10.5, h.ground(-10.5, -38), -38, 0, -150, 0), scale=1.6)
    h.scatter(["haunt_books_b", "haunt_candles", "haunt_pumpkin_1_plain", "haunt_tree_c"], 9, keep_off=4, seed=3)
    h.place("haunt_moon", (22, 38, -84, 0, 180, 0))
    h.sound("manor", (0, 8, -40), 70)


@hole("manor_8", "The Long Hall", par=4, hint="Three shy ghosts lift their sheets, one after another.")
def long_hall(h):
    deck = floor(h)
    lane = deck.lane(width=8).straight(64).right(90, 12, bank=6).straight(24).tee()
    deck.circle(*lane.xz(-1), 9)
    lane.cup(-1)
    deck.rail(lane.stretch(62, 88), 2)
    # The servants' corridor: no ghosts, two bends, one stroke more.
    side = deck.path([(-3, -9), (-13, -14), (-13, -45), (-3, -51.5)], width=5.2, radius=6)
    for i in range(3):
        ghost_gate(h, lane.at(18 + 13 * i), period=5, phase=0.55 - 0.13 * i)
    gadgets.conveyor(h, lane.at(58), length=8, speed=24, tint="C8446C")
    h.place("haunt_carpet_rolls", lane.at(58))
    h.place("haunt_doorway", lane.at(-15))
    swinging(h, lane.at(-15), "haunt_duster", period=5)
    x, z = lane.xz(-1)
    h.island(shape=outline.rect(20, -88, 60, 18), wild=0.4)

    for i, prop in enumerate(("haunt_wall_window", "haunt_wall_plain", "haunt_wall_window")):
        h.stand(prop, 9.5, -12 - 14.4 * i, -90, up=-0.3)
    h.place("haunt_portrait_fish", (8.9, 4.4, -24.4, 0, 90, 0))
    h.place("haunt_portrait_aunt", (8.9, 4.2, -28.8, 0, 90, 0))
    h.stand("haunt_pages_hall", 14, -97, 180, up=-2)
    h.stand("haunt_candelabra", -6.6, -30, 90, 0.95)
    face(h, "haunt_ghost_peek", -19.5, -28, (-6, -4), 1.4)
    h.stand("haunt_teapot", 20, -60, 90, 1.1)
    face(h, "haunt_armchair", x + 3, z + 13, (x, z), 1.15)
    h.scatter(["haunt_books_a", "haunt_candles", "haunt_pumpkin_2_plain", "haunt_books_b"], 7, keep_off=3, seed=9)
    h.scatter(["haunt_tree_c"], 4, scale=(0.8, 1.1), keep_off=5, seed=9)
    h.sound("manor", (0, 8, -40), 60)
    h.sound("conveyor", (0, 1, -58), 25)


@hole("manor_9", "The Last Page", par=4, hint="Over the turning pages, in at the door, out of the attic.")
def last_page(h):
    first = floor(h, y=5)
    a = first.lane(width=8).straight(18).tee()
    second = floor(h, y=5)
    b = second.lane((0, -26.3), width=9).straight(18)
    third = floor(h, y=5)
    c = third.lane((0, -52.6), width=9).widen(12, 5).straight(17)
    door = c.at(-1.2)
    page_turn(h, a.end(), period=6)
    page_turn(h, b.end(), period=6, phase=0.5)
    h.connect(a.at(-1), b.at(1))
    h.connect(b.at(-1), c.at(1))
    front = door[2] - 0.6
    attic = floor(h, y=17)
    d = attic.lane((14, front - 5), heading=90, width=6).straight(8)
    entry = h.zone("Portal", spot(door, (0, 0.95, 0.6)), (4.4, 1.9, 2.0))
    way_out(h, d.at(1.6), entry, prop=None)
    slide = track.tube(h, d.end()).straight(40, rise=-6)
    tray = floor(h, y=slide.end()[1], felt=("8FC7A8", "A3D6B8"))
    e = tray.lane(slide.end(), width=6).straight(5)
    x, z = e.xz(-1)
    x -= 8
    tray.circle(x, z, 9)
    tray.cup(x - 1, z)
    tray.rail(outline.circle(x, z, 11), 2)
    book = outline.rect(0, -22, 38, 58)
    h.island(around=[], shape=[book, outline.rect(x / 2 + 6, z - 3, 84, 28)], hills=[(0, front - 5, 24, 4.2)], wild=0.2)
    print(h.ground(0, -10), h.ground(0, front - 5), h.ground(x, z))

    h.place("haunt_giant_book", (0, h.ground(0, -22) - 0.4, -22, 0, 0, 0))
    h.place("haunt_mansion", (0, 5, front, 0, 180, 0))
    h.place("haunt_tray", (x, e.at(-1)[1], z, 0, 0, 0))
    h.place("haunt_giant_ghost", (x, e.at(-1)[1] - 8.6, z - 14, 0, 180, 0))
    h.place("haunt_moon", (34, 40, front - 12, 0, 180, 0), scale=1.2)
    h.sound("manor", (0, 8, -50), 70)
