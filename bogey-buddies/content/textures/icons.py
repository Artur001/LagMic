"""The icon sheets: 64 chunky little pictures, once in white for tinting and once in colour.

Everything a player must see to understand an icon is an outline, a gap or a hole, never just a shade of grey: a dark tint
would swallow it. The order of the functions is the order on the sheet, eight in a row. To add an icon, replace one that
is no longer used or make the sheet larger here and in the game.
"""

import numpy as np

from .ink import (
    INK, Picture, arc, around, box, curve, disc, ellipse, line, mask, move, paint_color, paint_white, polygon, ring, scale,
    shrink_picture, soften, star, turn,
)  # fmt: skip

CELL = 128
COLUMNS = 8

GOLD, AMBER, SILVER, BRONZE = "FFC83D", "D98A1F", "D3DBEA", "D98B54"
RED, CORAL, BERRY, PINK = "E8465A", "FF6B5A", "C8446C", "FF9DB0"
GREEN, LEAF, TEAL, SKY = "6DBE4F", "3F8F45", "2E8296", "6EC5FF"
BLUE, VIOLET, LIME, ORANGE = "3F7FD9", "8B5FD6", "A8E63E", "FF8B3D"
WHITE, CREAM, WOOD, STEEL = "FFFFFF", "F4EBD9", "B27C48", "A9B6D3"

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


def dimples(reach, size):
    """Golf ball dimples, smaller towards the edge."""
    spots = [disc(0, 0, size)] + [
        disc(reach * r * np.cos(a), reach * r * np.sin(a), size * k)
        for count, r, k, first in ((6, 0.42, 0.95, 0), (12, 0.76, 0.72, np.pi / 12))
        for a in first + np.arange(count) * 2 * np.pi / count
    ]
    shape = spots[0]
    for spot in spots[1:]:
        shape |= spot
    return shape


@icon
def ball(p):
    p.add(disc(0, 0, 42), WHITE)
    p.mark(dimples(42, 5.6), "C3CCE2", 0.7)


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
    bell = polygon((-14, 5), (4, 7), (22, 25), (30, 25), (30, -25), (22, -25), (4, -7), (-14, -5), corner=2)
    p.add(turn(bell | box(31, 0, 9, 58, 4), 28), GOLD)
    p.add(turn(ellipse(-28, 0, 17, 15), 28), RED)


@icon
def clap(p):
    hand = soften(box(0, -4, 30, 40, 13) | line((-15, -4), (-22, 12), width=12), 2)
    p.add(move(turn(hand, 32), 17, -13), ORANGE)
    p.add(move(turn(hand, -16), -12, -14), GOLD)
    p.add(line((-4, 28), (-4, 43), width=7.5), CORAL)
    p.add(line((-22, 24), (-31, 36), width=7.5), CORAL)
    p.add(line((14, 25), (23, 37), width=7.5), CORAL)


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
    p.cut(disc(0, 17, 11.5), SKY)
    p.mark(line((0, 6), (0, 28), width=3.5) | line((-11, 17), (11, 17), width=3.5), "7A4E2A", 0.6)
    p.cut(disc(17, -14, 5), GOLD)
    p.add(line((-38, -43), (38, -43), width=8), STEEL)


@icon
def key(p):
    teeth = line((9, -11), (19, -1), width=10) | line((23, -25), (33, -15), width=10)
    p.add(soften(disc(-18, 18, 25) | line((-6, 6), (33, -33), width=12) | teeth, 1.5), GOLD)
    p.cut(disc(-22, 22, 9.5), "FFFFFF")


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
def trail(p):
    p.add(curve((14, 34), (-14, 24), (-41, 2), width=(15, 3)), GOLD)
    p.add(curve((8, 6), (-14, -8), (-38, -33), width=(15, 3)), ORANGE)
    p.add(curve((30, -8), (16, -24), (0, -45), width=(15, 3)), RED)
    p.add(disc(21, 19, 23), WHITE)
    p.mark(move(dimples(23, 3.6), 21, 19), "C3CCE2", 0.7)


@icon
def hat(p):
    crown_ = polygon((-27, 41), (27, 41), (22, 10), (24, -24), (-24, -24), (-22, 10), corner=4)
    p.add(turn(crown_, -8), VIOLET)
    p.cut(turn(box(0, -10, 47, 9) & crown_, -8), GOLD)
    p.add(turn(ellipse(0, -27, 45, 11), -8), VIOLET)


@icon
def celebrate(p):
    rays = curve((0, 15), (0, 24), (0, 34), width=(4, 10))
    p.add(around(rays, 4), RED)
    p.add(around(rays, 4, 45), GOLD)
    p.add(around(disc(0, 41, 4.6), 8, 22.5), SKY)
    p.add(disc(0, 0, 8), WHITE)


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
    p.add(ring(0, 0, 25, 10) | around(line((0, 24), (0, 40), width=10), 4), RED)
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
def dice(p):
    p.add(turn(box(0, 0, 74, 74, 15), 12), WHITE)
    pips = disc(0, 0, 7.6)
    for x, y in ((-20, -20), (20, 20), (-20, 20), (20, -20)):
        pips |= disc(x, y, 7.6)
    p.cut(turn(pips, 12), RED)


@icon
def info(p):
    p.add(disc(0, 0, 43), BLUE)
    p.cut(disc(0, 20, 7) | line((0, 1), (0, -22), width=12), WHITE)


@icon
def warning(p):
    p.add(polygon((0, 49), (49, -39), (-49, -39), corner=9), GOLD)
    p.cut(line((0, 16), (0, -8), width=11) | disc(0, -25, 6.5))


# Power-ups and modes ----------------------------------------------------------------------------------------------


@icon
def goo(p):
    blob = disc(0, 4, 27)
    for angle, reach, size in ((20, 33, 12), (75, 32, 10), (128, 34, 13), (175, 35, 9), (222, 33, 11), (322, 33, 10)):
        a = np.radians(angle)
        blob |= line((0, 4), (reach * np.cos(a), 4 + reach * np.sin(a)), width=size * 1.4)
        blob |= disc(reach * np.cos(a), 4 + reach * np.sin(a), size)
    blob |= line((4, 0), (4, -34), width=14) | disc(4, -35, 9)
    p.add(soften(blob, 5), LIME)
    p.cut(ellipse(-10, 14, 8, 5, 35), WHITE)


@icon
def spring(p):
    p.add(box(0, 40, 62, 12, 5) | box(0, -40, 62, 12, 5), RED)
    turns = [(-22, -29), (22, -19), (-22, -7), (22, 5), (-22, 17), (22, 29)]
    p.add(line(*turns, width=9.5), STEEL)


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
    horseshoe = arc(0, 6, 25, 20, 0, 180) | line((-25, 6), (-25, -12), width=20) | line((25, 6), (25, -12), width=20)
    p.add(horseshoe & box(0, 18, 120, 56), RED)
    p.add(box(-25, -26, 20, 14, 3) | box(25, -26, 20, 14, 3), SILVER)
    p.add(line((-25, -42), (-25, -45), width=6) | line((25, -42), (25, -45), width=6), GOLD)


@icon
def gust(p):
    p.add(line((-43, 10), (18, 10), width=9.5) | arc(18, 24, 14, 9.5, -90, 170), SKY)
    p.add(line((-30, -8), (30, -8), width=9.5) | arc(30, -20, 12, 9.5, 90, -170), SKY)
    p.add(line((-40, -27), (2, -27), width=9.5) | arc(2, -36, 9, 9, 90, -150), SKY)


@icon
def bubble(p):
    p.add(ring(-3, 4, 34, 8.5), "8FDCFF")
    p.add(arc(-3, 4, 20, 8, 105, 165), WHITE)
    p.add(disc(34, -34, 9), "8FDCFF")


@icon
def classic(p):
    p.add(polygon((-20, -14), (20, -14), (6, -26), (3.5, -46), (-3.5, -46), (-6, -26), corner=2), WOOD)
    p.add(disc(0, 15, 29), WHITE)
    p.mark(move(dimples(29, 4.2), 0, 15), "C3CCE2", 0.7)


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
    return picture


def sheets(oversampling=4):
    """(alpha, white picture) and (alpha, coloured picture) of all icons."""
    rows = -(-len(NAMES) // COLUMNS)
    shape = (rows * CELL, COLUMNS * CELL)
    white, colored = [(np.zeros(shape, np.float32), np.ones((*shape, 3), np.float32)) for _ in range(2)]
    for i, name in enumerate(NAMES):
        row, column = divmod(i, COLUMNS)
        cell = np.s_[row * CELL : (row + 1) * CELL, column * CELL : (column + 1) * CELL]
        for sheet, paint in ((white, paint_white), (colored, paint_color)):
            sheet[0][cell], sheet[1][cell] = shrink_picture(*paint(draw(name), CELL * oversampling), oversampling)
    return white, colored


def cells():
    return {name: [i % COLUMNS, i // COLUMNS] for i, name in enumerate(NAMES)}
