"""Midnight Manor: small groups beside the tee. The book is old, so its ink, its bookmarks and its letters walk about."""

import math

from golfkit.props import prop
from golfkit.shading import BRASS, INK
from golfkit.shapes import block, lump, orb, rod, star

from .manor_friends import SHEET, ghost_face
from .manor_scenery import BERRY, BONE, FLAME, LILAC, MINT, PAGE, PUMPKIN, VELVET, book

BLOT = "2E2A6E"


@prop("haunt_corner_ink", file="manor")
def corner_ink(p):
    """An ink bottle has fallen over, 6 wide. The blot has made itself eyes and is going for a walk; the quill stays."""
    with p.group(at=(-1.5, 0.95, 0.5), rot=(0, 24, 0)):
        p.box((1.9, 1.7, 1.9), bevel=0.28, color="7F8FE0", look="gloss")
        p.cylinder(0.55, 0.6, at=(1.15, 0, 0), axis="x", segments=14, color="7F8FE0", look="gloss")
        p.cylinder(0.68, 0.34, at=(1.5, 0, 0), axis="x", segments=14, color=BRASS, look="gloss")
        p.box((1.3, 1.1, 0.12), at=(-0.1, 0, -0.98), bevel=0.03, color=PAGE)
        p.prism(star(0.36, soft=0), 0.1, at=(-0.1, 0, -1.06), color=PUMPKIN, bevel=0.02, parts=False)
    p.blob([lump((0.6, 0, 0.1), (1.3, 0.34, 0.9)), lump((2.1, 0, -0.4), (1.1, 0.5, 0.9)), lump((1.3, 0, 0.9), (0.6, 0.22, 0.5)), lump((2.9, 0, 0.5), (0.45, 0.24, 0.4))],
           melt=0.35, triangles=420, floor=0, color=BLOT, look="gloss", parts=[orb((1.5, 0.3, 0.9), (0.7, 0, 0)), orb((1.1, 0.5, 0.9), (2.1, 0, -0.4))])  # fmt: skip
    p.ball((0.75, 0.9, 0.7), at=(2.2, 0.55, -0.4), detail=3, color=BLOT, look="gloss")
    for x in (2.52, 1.9):
        p.ball((0.28, 0.34, 0.2), at=(x, 0.95, -0.92), detail=2, color="FFFFFF")
        p.ball((0.13, 0.17, 0.1), at=(x - 0.05, 0.92, -1.1), detail=1, color=INK)
    p.box((0.42, 0.1, 0.1), at=(2.2, 0.5, -1.06), rot=(0, 0, 8), bevel=0.03, color="8E9AF0", parts=False)
    for x, z in ((3.5, -0.9), (3.9, -1.6)):  # its small steps
        p.ball((0.24, 0.07, 0.18), at=(x, 0.03, z), detail=1, color=BLOT, parts=False)
    # The quill leans against the bottle.
    with p.group(at=(-2.75, 0, -0.2), rot=(16, 0, 14)):
        p.cylinder(0.1, 5.0, at=(0, 2.5, 0), segments=6, color=BONE)
        for side, tone in ((-1, "C9B8F2"), (1, "A98CE6")):
            shape = [(0, 1.9), (0.5, 2.3), (0.78, 3.4), (0.66, 4.6), (0.1, 5.5), (0, 5.4)]
            p.prism(
                [(side * x, y) for x, y in shape],
                0.14,
                rot=(0, side * 14, 0),
                bevel=0.04,
                color=tone,
                parts=[block((0.66, 3.2, 0.14), (side * 0.34, 3.7, 0))],
            )


@prop("haunt_corner_popup", file="manor")
def corner_popup(p):
    """A tiny pop-up book about golfers who frighten ghosts, 5 wide: a house, a moon and a ghost that pops up and down."""
    for side in p.mirror("x"):
        p.box((2.6, 0.26, 3.4), at=(1.3, 0.2, 0), rot=(0, 0, 4), bevel=0.06, color=BERRY)
        p.box((2.3, 0.3, 3.0), at=(1.2, 0.42, 0), rot=(0, 0, 4), bevel=0.08, color=PAGE)
        for z in (-1.0, -0.6):
            p.box((1.5, 0.05, 0.16), at=(1.25, 0.6, z), rot=(0, 0, 4), bevel=0.02, color="B8A6D6", parts=False)
    house = [(-1.0, 0), (-0.9, 1.5), (-1.25, 1.45), (-0.15, 2.7), (1.05, 1.75), (0.75, 1.7), (0.85, 0)]
    p.prism(
        house,
        0.2,
        at=(0.75, 0.5, 0.7),
        bevel=0.05,
        color=VELVET,
        parts=[block((1.75, 1.7, 0.2), (-0.05, 0.85, 0)), block((1.45, 1.45, 0.2), (-0.1, 1.6, 0), (0, 0, 45))],
    )
    for x, y in ((0.4, 1.5), (1.15, 1.4)):
        p.box((0.4, 0.55, 0.08), at=(x, y, 0.56), rot=(0, 0, 4), bevel=0.02, look="neon", color=FLAME)
    p.prism(
        [
            (-1.15, 0),
            *((1.15 * math.cos(a), 1.1 * math.sin(a)) for a in (math.radians(d) for d in range(160, 0, -20))),
            (1.15, 0),
        ],
        0.18,
        at=(-1.0, 0.5, 0.95),
        bevel=0.04,
        color="4F9A83",
        parts=[rod(1.12, 0.18, (0, -0.1, 0), (90, 0, 0))],
    )
    p.prism(
        star(0.42), 0.16, at=(-1.7, 2.9, 0.95), look="neon", color=FLAME, bevel=0.03, parts=[orb((0.32, 0.32, 0.12))]
    )
    p.cylinder(0.06, 1.7, at=(-1.7, 1.8, 0.95), segments=6, color=BONE, parts=False)
    jump = p.decor("Slide", (0, 0, 0), (0, 1.0, 0), 3.0, dwell=0.3)
    with p.group(at=(-0.7, 0.3, 0.3), decor=jump):
        p.prism(
            [
                (-0.62, 0),
                (-0.62, 0.95),
                *(
                    (0.62 * math.cos(a), 0.95 + 0.62 * math.sin(a))
                    for a in (math.radians(d) for d in range(160, 0, -20))
                ),
                (0.62, 0.95),
                (0.62, 0),
                (0.2, 0.2),
                (-0.2, 0),
            ],
            0.24,
            bevel=0.07,
            color=SHEET,
            parts=[block((1.24, 1.0, 0.24), (0, 0.45, 0)), rod(0.62, 0.24, (0, 0.95, 0), (90, 0, 0))],
        )
        for x in (-0.22, 0.22):
            p.ball((0.1, 0.15, 0.06), at=(x, 1.05, -0.15), detail=1, color=INK, parts=[orb(0.1)])
        p.ball((0.1, 0.1, 0.05), at=(0, 0.72, -0.14), detail=1, color="4A2A4F", parts=False)


@prop("haunt_corner_tea", file="manor")
def corner_tea(p):
    """A teacup on a book, 5 wide, with a small ghost in it who takes a bath. The biscuit is a bone, the sugar is a star."""
    book(p, (4.4, 0.8, 3.4), (0, 0, 0), 10, BERRY)
    p.cylinder(1.75, 0.16, at=(-0.2, 0.9, 0), segments=20, color=PAGE, look="gloss")
    p.cylinder(1.3, 0.1, at=(-0.2, 0.96, 0), segments=18, color=BRASS, parts=False)
    p.lathe(
        [(0.7, 0), (0.75, 0.15), (1.2, 0.7), (1.35, 1.6), (1.2, 1.6), (1.05, 1.2), (0, 1.2)],
        at=(-0.2, 0.95, 0),
        segments=20,
        bevel=0.04,
        color="7FA7E0",
        look="gloss",
        parts=[rod(1.28, 1.35, (0, 0.85, 0)), rod(0.8, 0.3, (0, 0.12, 0))],
    )
    p.torus(
        0.48,
        0.15,
        at=(1.4, 1.75, 0),
        axis="z",
        segments=14,
        color="7FA7E0",
        look="gloss",
        parts=[block((0.7, 0.85, 0.28))],
    )
    p.cylinder(
        1.12, 0.1, at=(-0.2, 2.35, 0), segments=16, color="C98A4B", look="gloss", parts=[rod(1.12, 0.12, (0, 0.08, 0))]
    )
    bob = p.decor("Slide", (0, 0, 0), (0, 0.16, 0), 2.6)
    with p.group(at=(-0.2, 2.35, 0.05), decor=bob):
        p.lathe(
            [(0.72, 0), (0.72, 0.7), (0.5, 1.2), (0, 1.38)],
            at=(0, 0, 0),
            segments=14,
            bevel=0,
            smooth=True,
            color=SHEET,
            parts=[rod(0.72, 0.8, (0, 0.35, 0)), orb(0.72, (0, 0.72, 0))],
        )
        with p.group(at=(0, 0.72, -0.66)):
            ghost_face(p, 0.78, "happy")
        p.lathe(
            [(0.6, 0), (0.7, 0.18), (0.5, 0.55), (0, 0.72)],
            at=(0.05, 1.12, 0),
            rot=(0, 0, -10),
            segments=12,
            bevel=0,
            smooth=True,
            color=MINT,
            parts=[orb((0.62, 0.42, 0.62), (0, 0.22, 0))],
        )
        for x in p.mirror("x"):
            p.ball((0.24, 0.17, 0.3), at=(0.78, 0.2, -0.72), detail=2, color=SHEET)
    with p.group(at=(2.5, 0.28, -1.3), rot=(0, 34, 0)):
        p.box((1.3, 0.36, 0.45), bevel=0.12, color="E9B878")
        for x in (-0.7, 0.7):
            for z in (-0.22, 0.22):
                p.ball(
                    (0.32, 0.22, 0.3),
                    at=(x, 0, z),
                    detail=1,
                    color="E9B878",
                    parts=z > 0 and [orb((0.34, 0.24, 0.5), (0, 0, -0.22))],
                )
    p.effect("steam", (-0.2, 3.6, 0), scale=0.5)


@prop("haunt_corner_sweets", file="manor")
def corner_sweets(p):
    """A pumpkin bucket has tipped over and the sweets are running away, 6 long. The biggest one is still asleep."""
    with p.group(at=(1.5, 1.05, 0.3), rot=(0, -20, 76)):
        p.lathe(
            [(0.75, -1.1), (1.3, -0.6), (1.42, 0.1), (1.2, 0.85), (1.02, 0.85), (1.1, 0.1), (0, -0.7)],
            segments=18,
            bevel=0.05,
            color=PUMPKIN,
            parts=[rod(1.3, 1.7, (0, -0.1, 0))],
        )
        p.cylinder(1.0, 0.12, at=(0, 0.72, 0), segments=14, color="8C3B1E", mesh=False)
        p.torus(1.1, 0.12, at=(0, 0.86, 0), segments=18, color="F26A2E", parts=False)
        p.tube(
            [(0, 0.8, -1.1), (0, 1.7, -0.95), (0, 2.1, 0), (0, 1.7, 0.95), (0, 0.8, 1.1)],
            0.1,
            smooth=False,
            color=VELVET,
            parts=[
                block((0.18, 0.18, 1.8), (0, 2.0, 0)),
                block((0.18, 1.2, 0.18), (0, 1.4, 1.0)),
                block((0.18, 1.2, 0.18), (0, 1.4, -1.0)),
            ],
        )
    sweets = (
        (-0.6, -0.5, 0.42, BERRY, 20),
        (-1.5, 0.5, 0.42, MINT, -35),
        (-2.0, -0.9, 0.42, LILAC, 60),
        (-3.0, 0.1, 0.55, "7FA7E0", 8),
    )
    for i, (x, z, r, color, turn) in enumerate(sweets):
        with p.group(at=(x, r, z), rot=(0, turn, 10 * (-1) ** i)):
            p.ball(r, detail=2, color=color, look="gloss")
            for _ in p.mirror("x"):
                p.prism(
                    [(r * 0.7, 0), (r * 1.9, r * 0.8), (r * 1.6, 0), (r * 1.9, -r * 0.8)],
                    0.16,
                    bevel=0,
                    color=PAGE,
                    parts=i in (0, 3) and [block((r, r * 1.2, 0.16), (r * 1.35, 0, 0))],
                )
            if i == 3:
                for x_ in (-0.2, 0.2):
                    p.box((0.2, 0.07, 0.08), at=(x_, 0.08, -r * 0.96), bevel=0.02, color=INK, parts=False)
    p.cylinder(0.09, 2.0, at=(0.2, 0.2, -1.8), rot=(0, 25, 90), segments=6, color=PAGE)
    p.cylinder(0.62, 0.26, at=(-0.9, 0.26, -2.25), segments=16, color=BERRY, look="gloss")
    p.cylinder(0.36, 0.3, at=(-0.9, 0.26, -2.25), segments=12, color=PAGE, look="gloss", parts=False)


@prop("haunt_book_pillar", file="manor")
def book_pillar(p):
    """Six thick books on top of each other, 5 wide and 9 high: they carry a lane, and have been lent to nobody since."""
    for i, (turn, wide, color) in enumerate(
        (
            (6, 5.2, "3C4A9E"),
            (-9, 4.8, BERRY),
            (12, 4.5, "2F7F78"),
            (-5, 4.9, "D9902F"),
            (9, 4.4, VELVET),
            (-3, 4.7, "8C3B5E"),
        )
    ):
        with p.group(at=(0.12 * (-1) ** i, 1.5 * i, 0), rot=(0, turn, 0)):
            p.box((wide - 0.3, 1.1, wide * 0.74), at=(-0.08, 0.75, 0), bevel=0.04, color=PAGE)
            for y in (0.14, 1.36):
                p.box((wide, 0.28, wide * 0.78), at=(0, y, 0), bevel=0.07, color=color)
            p.box((0.3, 1.5, wide * 0.78), at=(wide / 2 - 0.1, 0.75, 0), bevel=0.1, color=color, parts=False)


def _letters(name, text, words):
    @prop(name, file="manor")
    def letters(p):
        p.handmade = 0
        p.text3d(text, 3.0, depth=0.5, at=(0, 0.35, 0), rot=(8, 0, 0), color=BERRY)
        p.text3d(text, 3.0, depth=0.2, at=(-0.16, 0.2, 0.42), rot=(8, 0, 0), color=FLAME, parts=False)
        wide = 2.1 * len(text)
        # The fold on which they stand, and the strips that pull them up.
        p.box((wide + 1.4, 0.16, 2.6), at=(0, 0.1, 0.3), bevel=0.05, color="E3D5F0")
        for x in (-wide * 0.3, wide * 0.3):
            p.box((0.6, 0.12, 2.0), at=(x, 0.95, 1.2), rot=(40, 0, 0), bevel=0.03, color=LILAC)

    letters.__doc__ = words


_letters("haunt_letters_the", "THE", "THE: pop-up letters 3 high, the first half of what stands on every last page.")
_letters("haunt_letters_end", "END?", "END? The other half. The book is not quite sure.")


@prop("haunt_bookmark", file="manor")
def bookmark(p):
    """A velvet bookmark that lies across the page, 2.4 wide and 11 long, with a golden star and a tassel."""
    p.handmade = 0
    p.prism(
        [(-1.2, -5), (1.2, -5), (1.2, 4), (0, 5.2), (-1.2, 4)],
        0.14,
        axis="y",
        at=(0, 0.1, 0),
        bevel=0.03,
        color=BERRY,
        material="Fabric",
        parts=[block((2.4, 9, 0.14), (0, -0.5, 0))],
    )
    p.prism(
        [(-0.95, -4.7), (0.95, -4.7), (0.95, 3.85), (0, 4.8), (-0.95, 3.85)],
        0.06,
        axis="y",
        at=(0, 0.17, 0),
        bevel=0,
        color="E77FA4",
        parts=False,
    )
    p.prism(
        star(0.75),
        0.14,
        axis="y",
        at=(0, 0.22, -3.4),
        bevel=0.03,
        color=BRASS,
        look="gloss",
        parts=[rod(0.55, 0.14, rot=(90, 0, 0))],
    )
    p.prism(star(0.45), 0.12, axis="y", at=(0, 0.22, -1.6), bevel=0.02, color=BRASS, look="gloss", parts=False)
    p.ball(0.42, at=(0, 0.42, 5.4), detail=2, color=BRASS, look="gloss")
    for x in (-0.34, 0, 0.34):
        p.box((0.26, 0.2, 1.7), at=(x * 1.3, 0.24, 6.6), rot=(0, x * 40, 0), bevel=0.06, color=FLAME, material="Fabric")
