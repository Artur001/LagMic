"""The icon sheets: chunky little pictures, once in white for tinting and once in colour.

Everything a player must see to understand an icon is an outline, a gap or a hole, never just a shade of grey: a dark tint
would swallow it. The order of the functions is the order on the sheet, nine in a row and at most nine rows. The size of a
cell is known to the game as well (World/ArtLibrary).
"""

import numpy as np

from .ink import (
    INK, Picture, arc, around, box, curve, disc, ellipse, line, move, paint_color, paint_white, polygon, ring, scale,
    shrink_picture, smooth, soften, star, turn,
)  # fmt: skip

CELL = 112
COLUMNS = 9
SIDE = 1024  # of the whole sheet, the largest that Roblox takes

GOLD, AMBER, SILVER, BRONZE = "FFC83D", "D98A1F", "D3DBEA", "D98B54"
RED, CORAL, BERRY, PINK = "E8465A", "FF6B5A", "C8446C", "FF9DB0"
GREEN, LEAF, TEAL, SKY = "6DBE4F", "3F8F45", "2E8296", "6EC5FF"
BLUE, VIOLET, LIME, ORANGE = "3F7FD9", "8B5FD6", "A8E63E", "FF8B3D"
WHITE, CREAM, WOOD, STEEL, DIMPLE = "FFFFFF", "F4EBD9", "B27C48", "A9B6D3", "BCC6DF"

ICONS = {}


def icon(function):
    ICONS[function.__name__] = function
    return function


# Rewards ----------------------------------------------------------------------------------------------------------


@icon
def coin(p):
    p.add(disc(0, 0, 43), GOLD)
    p.mark(ring(0, 0, 33.5, 4), AMBER, 0.8)
    p.cut(line((-9, -20), (-9, 20), width=6.5) | polygon((-8, 23), (20, 11.5), (-8, 0), corner=2.5), "C4721A")


@icon
def star_(p):
    p.add(star(0, -3, 49, 25, corner=6), GOLD)


@icon
def trophy(p):
    bowl = polygon((-26, 41), (26, 41), (24, 12), (12, -9), (-12, -9), (-24, 12), corner=5)
    handles = (ring(-27, 21, 13, 7.5) | ring(27, 21, 13, 7.5)) - box(0, 21, 40, 40)
    p.add(soften(bowl | handles | box(0, -14, 11, 20), 2), GOLD)
    p.add(box(0, -35, 46, 14, 5), WOOD)
    p.cut(star(0, 17.5, 15, 7.5, corner=2), "C4721A")


def medal(p, metal, deep, ribbon, number):
    band = polygon((-34, 45), (-13, 45), (9, 6), (-12, 6), corner=2)
    p.add(band, ribbon)
    p.add(scale(band, -1, 1), ribbon)
    p.add(disc(0, -14, 30), metal)
    p.mark(ring(0, -14, 24.5, 2.8), deep, 0.82)
    p.cut(move(number, 0, -14), deep)


@icon
def medal_gold(p):
    medal(p, GOLD, "B8661A", RED, line((-6.5, 6.5), (1.5, 11.5), (1.5, -12), width=7.5))


@icon
def medal_silver(p):
    number = curve((-8, 6), (-2, 11.5), (6, 8.5), (5, 0), (-8, -11.5), width=7) | line((-8, -11.5), (9, -11.5), width=7)
    medal(p, SILVER, "66739A", BLUE, number)


@icon
def medal_bronze(p):
    number = curve((-7.5, 9), (0, 12), (6.5, 6.5), (-1, 0.8), width=6.6)
    number |= curve((-1, 0.8), (7.5, -5), (1, -12), (-8, -8.5), width=6.6)
    medal(p, BRONZE, "85401F", GREEN, number)


@icon
def crown(p):
    points = ((-40, 22), (-20, 1), (0, 33), (20, 1), (40, 22), (33, -15), (-33, -15))
    p.add(soften(polygon(*points, corner=2) | disc(-40, 23, 6.5) | disc(0, 34, 7.5) | disc(40, 23, 6.5), 1.5), GOLD)
    p.add(box(0, -30, 66, 14, 5), GOLD)
    p.cut(disc(0, -4, 5.5), RED)
    p.mark(disc(-19, -30, 3.4) | disc(0, -30, 3.4) | disc(19, -30, 3.4), RED, 0.6)


# The match --------------------------------------------------------------------------------------------------------


@icon
def flag(p):
    p.add(ellipse(-4, -36, 38, 9.5), GREEN)
    p.add(line((-14, -34), (-14, 42), width=8), CREAM)
    p.add(polygon((-9.5, 45), (38, 27), (-9.5, 7), corner=4), RED)


def dimples(radius, x=0, y=0, rings=((6, 0.44, 0.13), (12, 0.79, 0.09))):
    """The dimples of a golf ball, smaller towards the edge. A ring is (how many, how far out, how large)."""
    shape = disc(0, 0, 0.14)
    for count, reach, size in rings:
        shape |= around(disc(0, reach, size), count, 180 / count)
    return move(scale(shape, radius), x, y)


@icon
def ball(p):
    p.add(disc(0, 0, 42.5), WHITE)
    p.cut(dimples(42.5), DIMPLE)


@icon
def strokes(p):
    p.add(line((24, 41), (-3, -26), width=8), STEEL)
    p.add(line((25, 43), (16, 21), width=13), INK)
    p.add(soften(box(-18, -31, 46, 16, 6) | box(-2, -26, 12, 12, 3), 3), STEEL)
    p.add(disc(29, -28, 13), WHITE)


@icon
def clock(p):
    p.add(disc(0, 0, 43), RED)
    p.mark(disc(0, 0, 32), WHITE, 0.94)
    p.cut(line((0, 20), (0, -1), (14, -11), width=8.5))


@icon
def reset(p):
    p.add(soften(arc(1, -3, 29, 14, -165, 122) | polygon((-33, 8), (-30, 45), (3, 26), corner=2), 2), SKY)


@icon
def camera(p):
    p.add(soften(box(0, -6, 88, 56, 12) | polygon((-22, 18), (-14, 34), (14, 34), (22, 18), corner=3), 3), "5A6B9C")
    p.cut(disc(0, -5, 21), "2B2F55")
    p.add(disc(0, -5, 14), SKY)
    p.cut(disc(31, 10, 4.5), GOLD)


@icon
def eye(p):
    p.add(soften(disc(0, -25, 52) & disc(0, 25, 52), 3), WHITE)
    p.cut(disc(0, 0, 18.5), TEAL)
    p.add(disc(0, 0, 9.5), INK)
    p.cut(disc(4.5, 5, 3), WHITE)


# Emotes -----------------------------------------------------------------------------------------------------------


def smile(p, x, y, size):
    """The face of a ball buddy: two upright eyes and a wide open mouth."""
    eyes = ellipse(-14, 10, 5.2, 8.4) | ellipse(14, 10, 5.2, 8.4)
    mouth = soften(disc(0, -3, 22) & box(0, -17.5, 60, 22), 3)
    p.cut(move(scale(eyes | mouth, size), x, y))


@icon
def emote(p):
    p.add(disc(0, 0, 43), GOLD)
    smile(p, 0, 0, 1.0)


@icon
def aww(p):
    p.add(disc(0, 0, 43), GOLD)
    p.cut(ellipse(-15, 5, 5.4, 7.6) | ellipse(15, 5, 5.4, 7.6))
    brows = line((-24, 17), (-9, 24), width=5.5) | line((24, 17), (9, 24), width=5.5)
    p.cut(brows | arc(0, -29, 13, 6.5, 28, 152))
    drop = soften(disc(27, -17, 9) | polygon((20, -12), (34, -12), (27, 3)), 1.5)
    p.add(drop, SKY)


@icon
def confetti(p):
    cone = polygon((-45, -43), (-17, 12), (16, -20), corner=4)
    p.add(cone, VIOLET)
    p.mark(cone & (line((-46, -14), (0, -46), width=8) | line((-34, 10), (12, -28), width=8)), GOLD, 0.72)
    p.add(curve((0, 8), (-4, 22), (6, 30), (0, 43), width=7), GREEN)
    p.add(curve((15, 0), (27, 1), (30, -11), (43, -12), width=7), PINK)
    p.add(box(22, 24, 12, 20, 2.5, turn=-42), GOLD)
    p.add(disc(41, 35, 6), RED)
    p.add(disc(-23, 34, 6), SKY)
    p.add(disc(42, 9, 5), ORANGE)


@icon
def horn(p):
    side = smooth([(-15, 4), (0, 6), (12, 9.5), (22, 17), (30, 28)])
    bell = polygon(*side, *(side[::-1] * (1, -1)))
    p.add(turn(bell, 24), GOLD)
    p.add(turn(ellipse(32, 0, 8, 31), 24), GOLD)
    p.cut(turn(ellipse(32.5, 0, 3.6, 23), 24), "A55F17")
    p.add(turn(ellipse(-30, 0, 17, 15), 24), RED)


def open_hand():
    fingers = line((-11, 6), (-15, 29), width=10.5) | line((-1, 8), (-1.5, 35), width=10.5)
    fingers |= line((9, 8), (11.5, 32), width=10.5) | line((17, 2), (23, 21), width=9.5)
    return soften(fingers | line((-10, -14), (-28, 4), width=11) | box(3, -8, 32, 32, 12), 1.2)


@icon
def clap(p):
    p.add(move(turn(open_hand(), -24), 19, -9), ORANGE)
    p.add(move(turn(open_hand(), 8), -11, -18), GOLD)
    p.add(line((-22, 30), (-28, 42), width=7) | line((-5, 32), (-3, 45), width=7), CORAL)


@icon
def wave(p):
    p.add(move(turn(scale(open_hand(), 1.2), -8), 0, -8), GOLD)
    p.add(arc(4, 0, 51, 7.5, 20, 48) | arc(-2, 0, 50, 7.5, 132, 160), CORAL)


@icon
def dance(p):
    legs = curve((0, -10), (-13, -19), (-9, -42), width=11) | curve((0, -10), (15, -16), (30, -30), width=11)
    p.add(soften(legs | line((-9, -42), (-19, -42), width=9) | line((30, -30), (36, -22), width=9), 2), TEAL)
    arms = curve((-2, 13), (-20, 10), (-30, 30), width=9.5) | curve((2, 13), (19, 4), (33, 14), width=9.5)
    p.add(soften(arms | curve((0, 13), (2, 2), (0, -8), width=21), 3), CORAL)
    p.add(disc(2, 35, 13.5), GOLD)


# Friends ----------------------------------------------------------------------------------------------------------


@icon
def invite(p):
    p.add(box(-3, 2, 82, 58, 9), CREAM)
    p.cut(line((-37, 24), (-3, -3), (31, 24), width=6), "B9A27C")
    p.add(disc(29, -24, 19), GREEN)
    p.cut(line((29, -33), (29, -15), width=6.5) | line((20, -24), (38, -24), width=6.5), WHITE)


def buddy(x, y, size):
    """Head and shoulders."""
    body = soften(box(0, -32, 60, 60, 24) & box(0, -20, 80, 36), 4)
    return move(scale(body, size), x, y), move(scale(disc(0, 20, 18.5), size), x, y)


@icon
def add_friend(p):
    body, head = buddy(-10, 0, 1.05)
    p.add(body, SKY)
    p.add(head, GOLD)
    p.add(line((31, 0), (31, 30), width=11) | line((16, 15), (46, 15), width=11), GREEN)


@icon
def friends(p):
    body, head = buddy(20, 8, 0.86)
    p.add(body, VIOLET)
    p.add(head, PINK)
    body, head = buddy(-13, -4, 1.0)
    p.add(body, TEAL)
    p.add(head, GOLD)


@icon
def party(p):
    knot = polygon((-6, -28), (6, -28), (0, -18), corner=1)
    p.add(curve((20, -14), (14, -28), (3, -45), width=4.5) | curve((-15, -12), (-9, -28), (3, -45), width=4.5), CREAM)
    p.add(move(ellipse(0, 6, 20, 24) | knot, 20, 8), VIOLET)
    p.add(move(ellipse(0, 6, 22, 26) | knot, -16, 11), RED)
    p.cut(turn(ellipse(-24, 27, 3.6, 7), -38, (-24, 27)), "FFC9CF")


@icon
def room(p):
    p.add(soften((box(0, -14, 58, 60) | disc(0, 14, 29)), 3), WOOD)
    p.cut(disc(0, 16, 13.5) - line((0, 0), (0, 32), width=4.5) - line((-16, 16), (16, 16), width=4.5), SKY)
    p.cut(disc(17, -14, 5), GOLD)
    p.add(line((-38, -43), (38, -43), width=8), STEEL)


@icon
def key(p):
    teeth = line((9, -11), (19, -1), width=10) | line((23, -25), (33, -15), width=10)
    p.add(soften(disc(-18, 18, 25) | line((-6, 6), (33, -33), width=12) | teeth, 1.5) - disc(-22, 22, 10), GOLD)


# Shop -------------------------------------------------------------------------------------------------------------


@icon
def shop(p):
    p.add(box(0, -20, 70, 46, 5), CREAM)
    p.cut(box(13, -22, 26, 42, 4) | box(-19, -16, 20, 20, 3), "5E7FB0")
    for i, color in enumerate((RED, WHITE, RED, WHITE, RED)):
        x = -36 + 18 * i
        piece = polygon((x * 0.84 - 7.6, 42), (x * 0.84 + 7.6, 42), (x + 9, 12), (x - 9, 12)) | ellipse(x, 12, 9, 9)
        p.add(piece, color, 1.0 if i % 2 == 0 else 0.86)


@icon
def bag(p):
    p.add(arc(0, 28, 13, 8, 0, 180), WOOD)
    p.add(soften(box(0, -7, 66, 68, 20) | box(0, -22, 72, 36, 12), 3), BERRY)
    p.cut(line((-22, 6), (22, 6), width=5), "7C2145")
    p.add(box(0, -20, 40, 26, 8), CORAL)
    p.cut(line((0, -9), (0, -16), width=5.5), "7C2145")


@icon
def toybox(p):
    p.add(disc(-20, 22, 20), WHITE)
    p.cut(dimples(20, -20, 22, rings=((6, 0.6, 0.15),)) & box(-20, 32, 60, 30), DIMPLE)
    p.add(line((13, 0), (13, 45), width=7), CREAM)
    p.add(polygon((22, 49), (49, 37), (22, 25), corner=2.5), RED)
    p.add(box(0, -25, 78, 42, 8), BLUE)
    p.add(box(0, 0, 92, 15, 6), SKY)
    p.cut(line((-10, -24), (10, -24), width=10), "1F3F77")


@icon
def trail(p):
    for x, y, reach, color in ((-2, 34, 34, GOLD), (2, 6, 58, ORANGE), (30, -2, 42, RED)):
        p.add(
            curve((x, y), (x - reach * 0.38, y - reach * 0.33), (x - reach * 0.76, y - reach * 0.66), width=(15, 4)),
            color,
        )
    p.add(disc(20, 19, 24), WHITE)
    p.cut(dimples(24, 20, 19, rings=((7, 0.6, 0.13),)), DIMPLE)


@icon
def hat(p):
    crown_ = polygon((-27, 41), (27, 41), (22, 10), (24, -24), (-24, -24), (-22, 10), corner=4)
    p.add(turn(crown_, -8), VIOLET)
    p.cut(turn(box(0, -10, 47, 9) & crown_, -8), GOLD)
    p.add(turn(ellipse(0, -27, 45, 11), -8), VIOLET)


@icon
def celebrate(p):
    p.add(around(curve((0, 16), (0, 27), (0, 38), width=(5, 11)), 4), RED)
    p.add(around(curve((0, 16), (0, 21), (0, 26), width=(5, 9)), 4, 45), GOLD)
    p.add(around(disc(0, 42, 5.5), 4, 45), SKY)
    p.add(disc(0, 0, 8.5), GOLD)


# Buttons ----------------------------------------------------------------------------------------------------------


@icon
def lock(p):
    p.add(arc(0, 15, 18, 11, 0, 180) | line((-18, 15), (-18, 2), width=11) | line((18, 15), (18, 2), width=11), STEEL)
    p.add(box(0, -19, 66, 48, 10), GOLD)
    p.cut(disc(0, -14, 6.8) | line((0, -14), (0, -27), width=6.8), "8A4E14")


@icon
def check(p):
    p.add(line((-32, 0), (-11, -23), (33, 27), width=19), GREEN)


@icon
def cross(p):
    p.add(line((-27, -27), (27, 27), width=19) | line((-27, 27), (27, -27), width=19), RED)


@icon
def plus(p):
    p.add(line((-32, 0), (32, 0), width=19) | line((0, -32), (0, 32), width=19), GREEN)


@icon
def minus(p):
    p.add(line((-32, 0), (32, 0), width=19), RED)


@icon
def gear(p):
    tooth = polygon((-10, 26), (10, 26), (7, 44), (-7, 44), corner=2)
    p.add(soften(disc(0, 0, 31) | around(tooth, 8), 3), STEEL)
    p.cut(disc(0, 0, 13), "5E6C93")


@icon
def music(p):
    beam = polygon((-20, 23), (35, 38), (35, 20), (-20, 5), corner=2)
    stems = line((-16, 12), (-16, -25), width=8.5) | line((31, 26), (31, -13), width=8.5)
    heads = ellipse(-26, -28, 15, 12, 18) | ellipse(21, -16, 15, 12, 18)
    p.add(soften(beam | stems | heads, 1.5), VIOLET)


def speaker():
    return soften(box(-32, 0, 22, 32, 4) | polygon((-32, 14), (-5, 36), (-5, -36), (-32, -14), corner=4), 2)


@icon
def sound(p):
    p.add(speaker(), SKY)
    p.add(arc(-3, 0, 17, 9, -46, 46), GOLD)
    p.add(arc(-3, 0, 36, 9, -46, 46), GOLD)


@icon
def mute(p):
    p.add(speaker(), STEEL)
    p.add(line((13, -13), (39, 13), width=11) | line((13, 13), (39, -13), width=11), RED)


@icon
def home(p):
    p.add(box(0, -19, 62, 48, 6), CREAM)
    p.add(polygon((-46, 1), (0, 45), (46, 1), corner=5) | box(26, 28, 12, 26, 2), RED)
    p.cut(box(0, -27, 19, 33, 6), WOOD)


@icon
def play(p):
    p.add(polygon((-32, 45), (46, 0), (-32, -45), corner=8), GREEN)


@icon
def skip(p):
    p.add(polygon((-45, 34), (-3, 0), (-45, -34), corner=5), ORANGE)
    p.add(polygon((-10, 34), (32, 0), (-10, -34), corner=5), ORANGE)
    p.add(line((38, 28), (38, -28), width=11), ORANGE)


def arrow():
    return polygon((44, 0), (2, 40), (2, 15), (-40, 15), (-40, -15), (2, -15), (2, -40), corner=5)


@icon
def arrow_left(p):
    p.add(turn(arrow(), 180), SKY)


@icon
def arrow_right(p):
    p.add(arrow(), SKY)


@icon
def arrow_up(p):
    p.add(turn(arrow(), 90), SKY)


@icon
def arrow_down(p):
    p.add(turn(arrow(), -90), SKY)


# Controls ---------------------------------------------------------------------------------------------------------


@icon
def crosshair(p):
    p.add(ring(0, 0, 25, 10) | around(line((0, 28), (0, 40), width=10), 4), RED)
    p.add(disc(0, 0, 7.5), RED)


def pointing_hand():
    fingers = line((-9, 37), (-9, -14), width=16) | line((6, 9), (6, -14), width=15)
    fingers |= line((20, 5), (20, -16), width=15) | line((33, -1), (33, -18), width=13)
    thumb = curve((-31, 0), (-26, -14), (-12, -27), width=14)
    hand_ = soften(fingers | thumb | box(11, -24, 56, 38, 16), 1)
    gaps = line((-1.2, 0), (-1.2, -12), width=3.6) | line((13, -2), (13, -13), width=3.6)
    return hand_, gaps | line((26.6, -6), (26.6, -15), width=3.6)


@icon
def hand(p):
    shape, gaps = pointing_hand()
    p.add(shape, CREAM)
    p.cut(gaps, "B79A77")


@icon
def hand_drag(p):
    shape, gaps = pointing_hand()
    p.add(line((-31, 41), (-31, -22), width=9) | polygon((-46, -17), (-16, -17), (-31, -42), corner=2.5), CORAL)
    p.add(move(scale(shape, 0.8), 13, 4), CREAM)
    p.cut(move(scale(gaps, 0.8), 13, 4), "B79A77")


def mouse(p, side):
    body = box(0, 0, 60, 88, 29.5)
    left_button = soften((body.buffer(-8) & box(-20, 25, 34, 36)), 3)
    p.add(body - body.buffer(-8.5), CREAM)
    p.add(left_button if side < 0 else scale(left_button, -1, 1), RED)


@icon
def mouse_left(p):
    mouse(p, -1)


@icon
def mouse_right(p):
    mouse(p, 1)


@icon
def bot(p):
    p.add(line((0, 20), (0, 34), width=7) | disc(0, 38, 7.5), RED)
    p.add(box(-39, -9, 13, 24, 5) | box(39, -9, 13, 24, 5), STEEL)
    p.add(box(0, -9, 68, 60, 15), SKY)
    p.cut(disc(-14, -2, 8) | disc(14, -2, 8) | line((-12, -24), (12, -24), width=7))


@icon
def restart(p):
    arrow = arc(0, 0, 33, 12, 82, 362) | polygon((4, 52), (4, 14), (34, 33), corner=2)
    p.add(soften(arrow, 1.5), GREEN)
    p.add(disc(0, -2, 12.5), WHITE)
    p.cut(dimples(12.5, 0, -2, rings=((5, 0.6, 0.17),)), DIMPLE)


@icon
def info(p):
    p.add(disc(0, 0, 43), BLUE)
    p.cut(disc(0, 20, 7) | line((0, 1), (0, -22), width=12), WHITE)


def question():
    hook = curve((-15, 12), (-10, 25), (3, 28), (15, 18), (11, 5), (1, -3), (0, -11), width=11)
    return hook | disc(0, -27, 7)


@icon
def help_(p):
    p.add(disc(0, 0, 43), BLUE)
    p.cut(question(), WHITE)


@icon
def mystery(p):
    p.add(scale(question(), 1.4), VIOLET)


@icon
def warning(p):
    p.add(polygon((0, 49), (49, -39), (-49, -39), corner=9), GOLD)
    p.cut(line((0, 16), (0, -8), width=11) | disc(0, -25, 6.5))


# Power-ups and modes ----------------------------------------------------------------------------------------------


@icon
def goo(p):
    blob = soften(ellipse(0, 20, 42, 20) | disc(-22, 26, 15) | disc(12, 30, 17), 4)
    for x, end, size in ((-31, -4, 14), (-10, -32, 17), (11, -10, 13), (31, -20, 14)):
        blob |= line((x, 16), (x, end), width=size) | disc(x, end - 2, size * 0.62)
    p.add(soften(blob, 4.5), "FF86CB")  # like the puddles in the game: green ones would vanish on the turf
    p.cut(ellipse(-19, 28, 9, 4.6, 24) | disc(-4, 33, 3), WHITE)


@icon
def spring(p):
    levels = (-27, -11, 5, 21)
    for y in levels[:-1]:
        p.add(line((21, y + 7), (-21, y + 14), width=6.5), "6F7DA3", 0.62)
    for y in levels:
        p.add(line((-21, y - 2), (21, y + 7), width=9.5), STEEL)
    p.add(box(0, 39, 64, 11, 5) | box(0, -40, 64, 11, 5), RED)


@icon
def ice(p):
    arm = line((0, 0), (0, 40), width=8.5) | line((-13, 34), (0, 21), (13, 34), width=8)
    p.add(around(arm, 6), "8FD6F7")


@icon
def shape(p):
    p.add(polygon((-38, 22), (0, 44), (38, 22), (0, 0), corner=3), "FFB36B")
    p.add(polygon((-40, 15), (-3.5, -6), (-3.5, -46), (-40, -25), corner=3), ORANGE, 0.86)
    p.add(polygon((40, 15), (3.5, -6), (3.5, -46), (40, -25), corner=3), "D9632B", 0.7)


@icon
def magnet(p):
    whole = arc(0, 12, 25, 21, 0, 180) | line((-25, 12), (-25, -30), width=21) | line((25, 12), (25, -30), width=21)
    p.add(whole & box(0, 16, 120, 60), RED)
    p.add(box(-25, -27, 21, 16, 3) | box(25, -27, 21, 16, 3), SILVER)


@icon
def gust(p):
    p.add(line((-43, 10), (18, 10), width=9.5) | arc(18, 24, 14, 9.5, -90, 170), SKY)
    p.add(line((-30, -8), (30, -8), width=9.5) | arc(30, -20, 12, 9.5, 90, -170), SKY)
    p.add(line((-36, -27), (4, -27), width=9.5), SKY)


@icon
def bubble(p):
    p.glass(disc(-6, -7, 32), "8FDCFF", 0.35)
    p.add(ring(-6, -7, 32, 7.5), "8FDCFF")
    p.add(arc(-6, -7, 18.5, 8, 108, 165), WHITE)
    p.add(ring(33, 32, 8.5, 6), "8FDCFF")
    p.add(disc(37, 8, 4), "8FDCFF")


@icon
def classic(p):
    p.add(polygon((-20, -14), (20, -14), (6, -26), (3.5, -46), (-3.5, -46), (-6, -26), corner=2), WOOD)
    p.add(disc(0, 15, 30), WHITE)
    p.cut(dimples(30, 0, 15, rings=((7, 0.62, 0.13),)), DIMPLE)


@icon
def rush(p):
    bolt = polygon((14, 46), (-17, -4), (3, -4), (-7, -45), (36, 12), (13, 12), (29, 46), corner=3)
    p.add(bolt, GOLD)
    p.add(line((-40, 26), (-15, 26), width=8) | line((-43, 6), (-27, 6), width=8), ORANGE)
    p.add(line((-37, -16), (-18, -16), width=8), ORANGE)


@icon
def vote(p):
    p.add(turn(box(0, 18, 42, 50, 5), 8), WHITE)
    p.cut(turn(line((-10, 21), (-2, 12), (12, 30), width=7), 8), GREEN)
    p.add(box(0, -25, 80, 40, 7), BLUE)
    p.cut(line((-22, -13), (22, -13), width=6), "1F3F77")


NAMES = [name.rstrip("_") for name in ICONS]


def draw(name):
    picture = Picture()
    ICONS[name if name in ICONS else name + "_"](picture)
    return picture.fit(42.5)


def sheets(oversampling=4):
    """(alpha, white picture) and (alpha, coloured picture) of all icons."""
    shape = (SIDE, SIDE)
    white, colored = [(np.zeros(shape, np.float32), np.ones((*shape, 3), np.float32)) for _ in range(2)]
    for i, name in enumerate(NAMES):
        row, column = divmod(i, COLUMNS)
        cell = np.s_[row * CELL : (row + 1) * CELL, column * CELL : (column + 1) * CELL]
        for sheet, paint in ((white, paint_white), (colored, paint_color)):
            sheet[0][cell], sheet[1][cell] = shrink_picture(*paint(draw(name), CELL * oversampling), oversampling)
    return white, colored


def cells():
    return {name: [i % COLUMNS, i // COLUMNS] for i, name in enumerate(NAMES)}
