"""The clubhouse: the podium of giant toy blocks and the easel for the slate with the results."""

from golfkit.props import prop
from golfkit.shading import BERRY, BRASS, CREAM, INK, LEAF, TEAL
from golfkit.shapes import block, heart, rod, rounded, star

from .club_kit import APRICOT, GOLD, PODIUM, PODIUM_DEEP, PODIUM_STEPS, PODIUM_Z, SKYBLUE, WALNUT, pencil

SILVER, COPPER = "9FC3D2", "E08A5C"


def toy_block(p, x, wide, high, color, draw, deep=PODIUM_DEEP, inset=0.42):
    """A painted block on the floor of the podium, its picture towards the people."""
    front = PODIUM_Z + deep / 2
    with p.group(at=(x, 0, PODIUM_Z)):
        p.box((wide - 0.06, high, deep), foot=(0, 0, 0), bevel=0.2, color=color, vary=0.01)
        p.box(
            (wide - 2 * inset + 0.1, 0.14, deep - 2 * inset + 0.1),
            at=(0, high - 0.03, 0),
            bevel=0.05,
            color=CREAM,
            material="Wood",
            parts=False,
        )
    with p.group(at=(x, 0, front), rot=(0, 180, 0)):  # from here on -Z looks at the people
        panel = (wide - 2 * inset, high - 2 * inset * 0.8)
        if min(panel) > 0.5:
            p.prism(
                rounded(*panel, 0.28),
                0.16,
                at=(0, high / 2, -0.02),
                bevel=0.06,
                color=CREAM,
                material="Wood",
                parts=[block((*panel, 0.16))],
            )
            for sx in (-1, 1):
                for sy in (-1, 1):
                    p.cylinder(
                        0.14,
                        0.14,
                        at=(sx * (wide / 2 - inset / 2), high / 2 + sy * (high / 2 - inset * 0.42), -0.05),
                        axis="z",
                        segments=8,
                        bevel=0,
                        color=BRASS,
                        parts=False,
                    )
        draw(p, high)


# The digits of the part version, each drawn with a few blocks in a field 1 high: x (to the left), y, width, height,
# turn.
STROKES = {
    "1": ((0, 0.5, 0.24, 1.0, 0), (0.155, 0.83, 0.2, 0.36, -48)),
    "2": ((0, 0.89, 0.44, 0.22, 0), (-0.25, 0.7, 0.22, 0.36, 0), (0.02, 0.36, 0.22, 0.66, -44), (0, 0.11, 0.72, 0.22, 0), (0.27, 0.8, 0.2, 0.24, 0)),
    "3": ((-0.02, 0.89, 0.6, 0.22, 0), (-0.05, 0.5, 0.42, 0.2, 0), (-0.02, 0.11, 0.6, 0.22, 0), (-0.26, 0.5, 0.22, 0.84, 0)),
}  # fmt: skip


def number(text, size, color):
    def draw(p, high):
        foot = (high - size) / 2
        p.text3d(text, size, depth=0.34, at=(0, foot, -0.18), color=color, parts=False)
        with p.parts_only():
            for i, (x, y, wide, tall, turn) in enumerate(STROKES[text]):
                p.box(
                    (wide * size, tall * size, 0.3 + 0.012 * i),
                    at=(x * size, foot + y * size, -0.18),
                    rot=(0, 0, -turn),
                    color=color,
                )

    return draw


def picture(outline, color, parts):
    def draw(p, high):
        p.prism(outline, 0.24, at=(0, high / 2, -0.16), bevel=0.07, color=color, parts=parts)

    return draw


@prop("club_podium", file="club")
def club_podium(p):
    """1, 2 and 3 as toy blocks with small steps beside them, 21 wide."""
    p.handmade = 0
    (x1, w1, h1), (x2, w2, h2), (x3, w3, h3) = PODIUM
    toy_block(p, x1, w1, h1, GOLD, number("1", 2.9, BERRY))
    toy_block(p, x2, w2, h2, SILVER, number("2", 2.1, TEAL))
    toy_block(p, x3, w3, h3, COPPER, number("3", 1.3, "B24A3A"))
    looks = ((TEAL, star(0.6), GOLD), (BERRY, heart(0.42), BERRY), (LEAF, star(0.5, 0.7, 8), APRICOT))
    for (x, wide, high), (color, shape, ink) in zip(PODIUM_STEPS, looks):
        spot = [rod(0.42, 0.24, rot=(90, 0, 0))]
        toy_block(p, x, wide, high, color, picture(shape, ink, spot), deep=4.4, inset=0.3)
    # Stars on top of the three, so that everybody knows where to stand.
    for (x, _, high), color in zip(PODIUM, (GOLD, SILVER, COPPER)):
        p.prism(star(1.35, 0.55), 0.1, at=(x, high + 0.04, PODIUM_Z), axis="y", bevel=0, color=color, parts=False)


@prop("club_board", file="club")
def club_board(p):
    """An easel for a slate of 12 x 7 whose middle is 6.9 above the ground; the game draws the slate itself."""
    p.handmade = 0
    y = 6.9
    for side in (-1, 1):
        p.box((0.75, 8.5, 0.62), at=(side * 6.33, y, 0.05), bevel=0.14, look="timber", color="FFE9CF")
        p.box((13.4, 0.75, 0.62), at=(0, y + side * 3.86, 0.03), bevel=0.14, look="timber", grain="x", color="FFE9CF")
        for up in (-1, 1):
            p.ball((0.34, 0.34, 0.2), at=(side * 6.33, y + up * 3.86, -0.28), detail=2, color=BERRY)
        pencil(p, (side * 7.3, 0.0, 0.9), (side * 4.3, 12.6, 0.62), 0.42, TEAL if side < 0 else BERRY, eraser=False)
    p.box((12.4, 7.4, 0.22), at=(0, y, 0.26), color=WALNUT, material="Wood")
    pencil(p, (0, 0.0, 3.6), (0, 11.4, 0.75), 0.4, GOLD, eraser=False)
    # The ledge with chalk and a sponge.
    p.box((12.6, 0.3, 1.1), at=(0, y - 4.2, -0.62), bevel=0.1, look="timber", grain="x", color="FFE9CF")
    p.box((12.6, 0.3, 0.2), at=(0, y - 4.02, -1.12), bevel=0.07, look="timber", grain="x", color="FFE9CF", parts=False)
    for x, turn, color in ((-4.2, 8, CREAM), (-3.1, -14, "F39AA4"), (-2.2, 5, SKYBLUE)):
        p.cylinder(
            0.17,
            1.1,
            at=(x, y - 3.86, -0.6),
            rot=(0, turn, 90),
            segments=10,
            color=color,
            parts=[rod(0.17, 1.1)] if x < -3 else False,
        )
    p.box((1.5, 0.55, 0.8), at=(3.6, y - 3.78, -0.62), rot=(0, 12, 0), bevel=0.16, color=GOLD, material="Sand")
    # A golf ball between two leaves as the crest.
    with p.group(at=(0, y + 4.75, -0.1)):
        p.prism(
            rounded(4.6, 1.5, 0.7),
            0.4,
            color=TEAL,
            parts=[
                block((3.4, 1.5, 0.4)),
                rod(0.75, 0.4, (-1.6, 0, 0), (90, 0, 0)),
                rod(0.75, 0.4, (1.6, 0, 0), (90, 0, 0)),
            ],
        )
        p.ball(0.72, at=(0, 0.35, -0.2), detail=3, color="FFFDF6")
        for side in (-1, 1):
            p.prism(star(0.42), 0.2, at=(side * 1.55, 0, -0.24), color=GOLD, parts=False)
    # Two lamps that lean over the slate.
    for x in (-3.4, 3.4):
        p.tube([(x, y + 4.1, 0.2), (x, y + 5.5, 0.0), (x, y + 5.5, -1.6)], 0.12, smooth=False, color=INK, parts=False)
        with p.group(at=(x, y + 5.25, -1.7), rot=(28, 0, 0)):
            p.lathe(
                [(0.9, -0.55), (0.8, -0.3), (0.3, 0.2), (0.22, 0.45), (0, 0.45)],
                bevel=0,
                segments=14,
                color=BRASS,
                parts=[rod(0.75, 0.4, (0, -0.25, 0)), rod(0.35, 0.5, (0, 0.2, 0))],
            )
            p.ball((0.55, 0.3, 0.55), at=(0, -0.5, 0), detail=2, look="neon", color="FFE2A6")
    p.light((0, y + 4.2, -3.2), "FFD9A0", 14, 0.9)
