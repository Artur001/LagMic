"""Our own chunky alphabet. Every sign is a few strokes of a thick round pen, so it works as a solid and as blocks.

A sign is drawn on a field 7 high and usually 4 wide, y up. Strokes are lists of points; arc() makes round ones.
"""

import math

import shapely
from shapely.geometry import LineString, Point

HEIGHT = 7.0
PEN = 1.9


def arc(x, y, rx, ry, start, end, step=22.5):
    """Points on an ellipse, angles in degrees, counter-clockwise from the right when `end` is larger."""
    count = max(2, round(abs(end - start) / step)) + 1
    turns = [math.radians(start + (end - start) * i / (count - 1)) for i in range(count)]
    return [(x + rx * math.cos(a), y + ry * math.sin(a)) for a in turns]


_O = arc(2, 3.5, 2, 3.5, 90, 450)
_BOWL = [(0, 7), *arc(1.9, 5.3, 2.1, 1.7, 90, -90), (0, 3.6)]

_SIGNS = {
    "A": (4, [[(0, 0), (2, 7), (4, 0)], [(0.8, 2.2), (3.2, 2.2)]]),
    "B": (4, [[(0, 0), *_BOWL], [(0, 3.6), *arc(2, 1.8, 2.1, 1.8, 90, -90), (0, 0)]]),
    "C": (4, [arc(2.3, 3.5, 2.3, 3.5, 50, 310)]),
    "D": (4, [[(0, 0), (0, 7), *arc(1.6, 3.5, 2.4, 3.5, 90, -90), (0, 0)]]),
    "E": (3.6, [[(3.6, 7), (0, 7), (0, 0), (3.6, 0)], [(0, 3.6), (3, 3.6)]]),
    "F": (3.6, [[(3.6, 7), (0, 7), (0, 0)], [(0, 3.6), (3, 3.6)]]),
    "G": (4.2, [[*arc(2.3, 3.5, 2.3, 3.5, 50, 360), (2.7, 3.5)]]),
    "H": (4, [[(0, 0), (0, 7)], [(4, 0), (4, 7)], [(0, 3.6), (4, 3.6)]]),
    "I": (0.1, [[(0, 0), (0, 7)]]),
    "J": (3.4, [[(3.4, 7), *arc(1.7, 1.8, 1.7, 1.8, 0, -160)]]),
    "K": (4, [[(0, 0), (0, 7)], [(3.8, 7), (0, 3)], [(1.4, 4.4), (4, 0)]]),
    "L": (3.4, [[(0, 7), (0, 0), (3.4, 0)]]),
    "M": (5, [[(0, 0), (0, 7), (2.5, 2.6), (5, 7), (5, 0)]]),
    "N": (4.2, [[(0, 0), (0, 7), (4.2, 0), (4.2, 7)]]),
    "O": (4, [_O]),
    "P": (4, [[(0, 0), (0, 7), *_BOWL]]),
    "Q": (4, [_O, [(2.4, 1.8), (4.2, -0.2)]]),
    "R": (4, [[(0, 0), *_BOWL], [(1.7, 3.6), (4, 0)]]),
    "S": (3.8, [[*arc(1.9, 5.2, 1.9, 1.8, 35, 250), *arc(1.9, 1.8, 1.9, 1.8, 70, -145)]]),
    "T": (4, [[(0, 7), (4, 7)], [(2, 7), (2, 0)]]),
    "U": (4, [[(0, 7), *arc(2, 2, 2, 2, 180, 360), (4, 7)]]),
    "V": (4, [[(0, 7), (2, 0), (4, 7)]]),
    "W": (5.4, [[(0, 7), (1.3, 0), (2.7, 4.6), (4.1, 0), (5.4, 7)]]),
    "X": (4, [[(0, 0), (4, 7)], [(0, 7), (4, 0)]]),
    "Y": (4, [[(0, 7), (2, 3.4), (4, 7)], [(2, 3.4), (2, 0)]]),
    "Z": (4, [[(0, 7), (4, 7), (0, 0), (4, 0)]]),
    "0": (4, [_O]),
    "1": (2, [[(0, 5.3), (1.7, 7), (1.7, 0)]]),
    "2": (3.9, [[*arc(1.95, 5, 1.95, 2, 160, -30), (0, 0), (3.9, 0)]]),
    "3": (3.8, [[*arc(1.8, 5.25, 1.9, 1.75, 150, -90)], [*arc(1.8, 1.85, 2, 1.85, 90, -150)]]),
    "4": (4.2, [[(2.9, 0), (2.9, 7), (0, 2.2), (4.2, 2.2)]]),
    "5": (3.8, [[(3.5, 7), (0.4, 7), (0.2, 4), *arc(1.7, 2.2, 2.1, 2.2, 105, -150)]]),
    "6": (4, [[(3.2, 7), *arc(2.6, 2.6, 2.6, 4.4, 120, 180), *arc(2, 2.1, 2, 2.1, 180, 540)]]),
    "7": (3.8, [[(0, 7), (3.8, 7), (1.3, 0)]]),
    "8": (3.9, [arc(1.95, 5.3, 1.75, 1.7, -90, 270), arc(1.95, 1.8, 2, 1.8, 90, 450)]),
    "9": (4, [[(0.8, 0), *arc(1.4, 4.4, 2.6, 4.4, -60, 0), *arc(2, 4.9, 2, 2.1, 0, 360)]]),
    "!": (0.1, [[(0, 7), (0, 2.8)], [(0, 0), (0, 0.01)]]),
    "?": (3.6, [[*arc(1.8, 5.1, 1.8, 1.9, 165, -60), (1.8, 2.6)], [(1.8, 0), (1.8, 0.01)]]),
    ".": (0.1, [[(0, 0), (0, 0.01)]]),
    "-": (2.4, [[(0, 3.4), (2.4, 3.4)]]),
    "+": (3.4, [[(0, 3.4), (3.4, 3.4)], [(1.7, 1.7), (1.7, 5.1)]]),
    "'": (0.1, [[(0, 7), (0, 5.6)]]),
    "&": (
        4.4,
        [
            [
                (4.4, 0),
                (1, 4.8),
                *arc(1.9, 5.6, 1.2, 1.4, 215, -30),
                (0.6, 2.6),
                *arc(1.8, 1.7, 1.8, 1.7, 150, 330),
                (4.2, 3),
            ]
        ],
    ),
    " ": (1.6, []),
}


def layout(text, size, pen=PEN):
    """Strokes of a line of text, `size` studs high, centred on x = 0 and standing on y = 0. Returns (strokes, pen width)."""
    scale = size / (HEIGHT + pen)
    strokes, x = [], 0.0
    for letter in text.upper():
        if letter not in _SIGNS:
            raise ValueError(f"there is no sign for {letter!r}; add it to golfkit/glyphs.py")
        width, lines = _SIGNS[letter]
        strokes += [[((px + x) * scale, (py + pen / 2) * scale) for px, py in line] for line in lines]
        x += width + pen * 1.35
    shift = (x - pen * 1.35) * scale / 2
    return [[(px - shift, py) for px, py in line] for line in strokes], pen * scale


def outlines(text, size, pen=PEN):
    """The same text as solid outlines (shapely polygons), one for every connected piece."""
    strokes, width = layout(text, size, pen)
    pieces = [
        Point(line[0]).buffer(width / 2)
        if len(line) == 2 and math.dist(*line) < width * 0.1
        else LineString(line).buffer(width / 2, quad_segs=3)
        for line in strokes
    ]
    joined = shapely.unary_union(pieces)
    # Soften the inner corners, as thick paint would.
    joined = joined.buffer(width * 0.14, quad_segs=3).buffer(-width * 0.14, quad_segs=3)
    return [shapely.simplify(piece, size * 0.007) for piece in getattr(joined, "geoms", [joined])]
