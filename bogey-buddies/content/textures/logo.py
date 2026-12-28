"""The name of the game: puffy felt letters, sewn onto dark cloth, with two golf balls among them."""

import shapely

from .ink import box, curve, disc, ellipse, line, move, polygon, scale, shrink_picture, soften, turn
from .relief import Relief

COLUMNS, ROWS = 1024, 512
_FINE = 2
CLOTH = "332A5E"
_TALL = 14.0  # letters are drawn this high, their left edge at 0


def _rounded(left, low, right, high, corner):
    return box((left + right) / 2, (low + high) / 2, right - left, high - low, corner)


def _letters():
    """Our own alphabet, as far as the name needs it: thick, a little uneven, like cut by hand."""
    b = _rounded(0, 0, 6, 14, 0.9) | _rounded(0, 6.4, 10, 14.1, 3.6) | _rounded(0, -0.1, 11, 8, 3.8)
    b -= _rounded(4.0, 9.2, 6.4, 10.9, 0.8) | _rounded(4.0, 3.2, 7.0, 5.1, 0.9)
    g = ellipse(6, 7, 6, 7.3) - ellipse(6.3, 7.1, 2.0, 3.4) - polygon((6, 7.8), (14, 7.2), (14, 10.4), (6, 9.8))
    g |= _rounded(5.8, 4.2, 11.7, 7.6, 0.8) | _rounded(8.2, 1.8, 11.7, 7, 0.8)
    e = _rounded(0, 0, 9.4, 14, 0.9) - _rounded(4.3, 9.0, 12, 10.4, 0.5) - _rounded(4.3, 3.7, 12, 5.1, 0.5)
    e -= polygon((8.7, 5), (8.7, 9.1), (12, 9.1), (12, 5))
    y = line((2, 12), (5.8, 6.2), width=4.4) | line((9.6, 12), (5.8, 6.2), width=4.4) | _rounded(3.5, 0, 8.1, 7.5, 0.9)
    u = (_rounded(0, 0, 10.8, 14, 4.6) | _rounded(0, 6, 10.8, 14, 0.9)) - _rounded(4.3, 4.6, 6.5, 18, 1)
    d = (_rounded(0, 0, 6, 14, 0.9) | (ellipse(4.2, 7, 7.2, 7) & box(8, 7, 14, 14))) - _rounded(4.2, 4.2, 6.8, 9.8, 1.2)
    i = _rounded(0, 0, 4.8, 8.6, 1.1)
    s = curve(
        (8.6, 11.3), (5.4, 12), (2.7, 10.2), (4.6, 7.5), (7.6, 5.4), (6.6, 2.6), (3.6, 2.1), (1.4, 3.1), width=4.3
    )
    return {"B": b, "G": g, "E": e, "Y": y, "U": u, "D": d, "I": i, "S": s}


LETTERS = {name: soften(shape, 0.35) for name, shape in _letters().items()}
BALL = 12.4  # width of the ball that stands in for the O

# Letter, colour, thread, tilt in degrees, step up or down
TOP = (
    ("B", "E8465A", "FFD5D0", 4, 0.2),
    ("O", None, None, 0, 0),
    ("G", "FF9A2E", "FFEBC4", -3, -0.4),
    ("E", "FFCB3D", "FFF6D6", 3, 0.5),
    ("Y", "5DBB4B", "DDF7CF", -5, 0.2),
)
BOTTOM = (
    ("B", "2F9BE0", "D3EEFF", 3, 0),
    ("U", "FF7F5E", "FFE0D3", -3, 0.5),
    ("D", "8F63D9", "E7D9FF", 2, -0.2),
    ("D", "2BB3A6", "D2F7F0", -3, 0.4),
    ("I", "FFCB3D", "FFF6D6", 2, 0),
    ("E", "E8465A", "FFD5D0", -2, 0.3),
    ("S", "5DBB4B", "DDF7CF", 4, 0),
)


def _row(row, size, base, arch, shift=0.0):
    """Sets a row of letters around the middle, on a gentle arch: (name, shape, colour, thread) for each."""
    widths = [BALL if name == "O" else LETTERS[name].bounds[2] for name, *_ in row]
    gap = 1.0
    x, placed = -(sum(widths) + gap * (len(row) - 1)) / 2, []
    for (name, color, thread, tilt, lift), width in zip(row, widths):
        middle = (x + width / 2) * size
        shape = disc(BALL / 2, _TALL / 2, BALL / 2) if name == "O" else LETTERS[name]
        shape = turn(move(shape, -width / 2, -_TALL / 2), tilt - middle * arch * 2.2)
        y = base + (_TALL / 2 + lift) * size - arch * middle**2 / 50
        placed.append((name, move(scale(shape, size), middle + shift, y), color, thread))
        x += width + gap
    return placed


def draw():
    """(alpha, colour) of the finished logo."""
    r = Relief(COLUMNS * _FINE, ROWS * _FINE, seed=5)
    letters = _row(TOP, 1.33, 2.4, 0.16, -3.6) + _row(BOTTOM, 1.19, -19.0, 0.10)
    stem = next(shape for name, shape, *_ in letters if name == "I")
    dot = (stem.centroid.x - 0.2, stem.bounds[3] + 3.4)
    # A flag beside the first word, a star on the other side
    pole = line((40.2, -0.5), (40.2, 18.5), width=1.5)
    cloth = polygon((40.8, 18.8), (40.8, 10.4), (47.8, 14.8), corner=0.6)
    flag = [turn(shape, -7, about=(40.2, -0.5)) for shape in (pole, move(cloth, -0.4, 0.4))]
    whole = shapely.union_all([shape for _, shape, *_ in letters] + [disc(*dot, 3.3)])
    backing = whole.buffer(3.2, 16).buffer(-1.4, 16)
    backing = shapely.union_all([type(backing)(p.exterior) for p in getattr(backing, "geoms", [backing])])
    r.felt(flag[0].buffer(1.0) | flag[1].buffer(1.0), CLOTH, 0, thick=1.0)
    r.felt(backing, CLOTH, 0, thick=1.4)
    r.felt(flag[0], "FFF3DC", 1.0, puff=0.4)
    r.felt(flag[1], "E8465A", 1.6, puff=0.8)
    for name, shape, color, thread in letters:
        if name == "O":
            r.golf_ball(shape.centroid.x, shape.centroid.y, BALL * 1.33 / 2 + 0.3, 1.2, tilt=0.12, flat=0.45)
            continue
        r.felt(shape, color, 1.3, thick=1.4, edge=1.3, puff=1.7)
        r.hem(shape_outline(shape), inset=1.15, length=1.75, gap=1.25, width=0.78, color=thread)
    r.golf_ball(*dot, 3.4, 1.4, tilt=-0.2, flat=0.5)
    return shrink_picture(*r.lit(), _FINE)


def shape_outline(shape):
    """The shape without its holes: seams follow the outside only."""
    return shapely.union_all([type(p)(p.exterior) for p in getattr(shape, "geoms", [shape])])
