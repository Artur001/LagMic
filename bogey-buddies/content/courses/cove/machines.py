"""Things that several holes of the cove share: the sponge ferry with its gates, the way to the golden
cannons, places on the water, and the bath tub all around."""

import math
from dataclasses import replace

from golfkit import forms, frames, gadgets, outline, rails

RIM = 200  # studs from the middle of a hole to the rim of the tub
GAP, PIER = 2.4, 3.3  # the gap in the rail before the bridge to a golden cannon, and the radius of its pier
HORN = 2.5  # studs from the opening of the horn of a cannon to the middle of the cannon

# Two more rails besides the roped planks: white china for the tub, and soap.
def _brass_nail():
    head = forms.lathe([(0.36, -0.05), (0.36, 0.1), (0.2, 0.2)], bevel=0.07, segments=14)
    return rails.Ornament([(rails.tinted(head, "FFC83D"), None)], [])


def _plain():
    return rails.Ornament([], [])


for _name, _color, _joint in (("china", "F6FAFB", _brass_nail), ("soap", "FFD3DF", _plain)):
    _wood = rails.STYLES["painted_wood"]
    rails.STYLES[_name] = replace(
        _wood,
        layers=tuple(replace(layer, color=_color) for layer in _wood.layers),
        blocks=tuple((*block[:4], _color, "SmoothPlastic") for block in _wood.blocks),
        ornament=_joint,
    )

LIFT = 1.04  # how far a gate roller rises: a ball fits underneath, but only while the sponge is at the dock


def ferry(h, dock, landing, period=10.0, dwell=0.55, phase=0.0):
    """A sponge that carries a resting ball from `dock` to `landing`, frames in the middle of its floor at both stops.

    Four cork rollers keep every ball safe: those at the docks only open while the sponge lies there, and those on the
    sponge itself are shut on the side of the water. So nobody falls in who hits at the wrong moment.
    """
    base, far = frames.to_matrix(dock), frames.to_matrix(landing)
    travel = far[:3, 3] - base[:3, 3]

    def slide(at, axis):
        return h.mover("Slide", at[:3, 3], axis, period, phase=phase % 1, dwell=dwell)

    def spot(matrix, z, up=0.0):
        return matrix @ frames.to_matrix((0, up, z, 0, 0, 0))

    def put(prop, at, mover=0, tint=None):
        h.place(prop, frames.to_frame(at), mover=mover, tint=tint)

    put("bay_sponge", base, slide(base, tuple(travel)))
    up = (0.0, LIFT, 0.0)
    for matrix, z, open_first, rides in ((base, 2.1, True, True), (base, -2.1, False, True), (base, 3.0, True, False), (far, -3.0, False, False)):
        at = spot(matrix, z, LIFT if open_first else 0.0)
        axis = tuple((travel[i] if rides else 0.0) + (-up[i] if open_first else up[i]) for i in range(3))
        put("bay_roller", at, slide(at, axis))
        if not rides:
            for side in (-3.25, 3.25):
                put("bay_gatepost", spot(matrix, z) @ frames.to_matrix((side, 0, 0, 0, 0, 0)))


def golden_cannon(h, deck, tee, heading, leaves, prop, length, target, angle=55, height=0.0, gap=2.4):
    """The bold way of a hole: a golden cannon on a little round pier, behind a bridge that is a little narrower than the ball.

    A hand that knows the line hits it about every second time, and whoever does not gets wet. Without the water the cannon
    would be right for everybody, always.

    deck      gets a gap in its rail where the bridge begins; `gap` is how deep it cuts, more where the rail runs slantwise
    tee       (x, z) that the bridge points at; heading in degrees to the left of -Z
    leaves    studs from the tee to the beginning of the bridge, `length` as long as the prop
    """
    a = math.radians(heading)

    def along(reach):
        return tee[0] - reach * math.sin(a), tee[1] - reach * math.cos(a)

    deck.open(outline.rect(*along(leaves), GAP, gap, heading))
    h.place(prop, _on(along(leaves + length / 2), height, heading))
    middle = along(leaves + length + PIER - 0.25)
    pier = h.deck(y=height)
    pier.circle(*middle, PIER)
    pier.open(outline.rect(*along(leaves + length), GAP, 2.4, heading))
    # The horn waits in the middle of the pier; behind it the cannon stands turned towards its target.
    turn = math.atan2(middle[0] - target[0], middle[1] - target[2])
    base = (middle[0] - HORN * math.sin(turn), middle[1] - HORN * math.cos(turn))
    gadgets.cannon(h, _on(base, height, math.degrees(turn)), target=target, angle=angle, mark=False, tint="FFC83D")
    h.effect("cannon_fuse", (base[0], height + 3.9, base[1] + 0.8))


def _on(spot, y, heading):
    return (spot[0], y, spot[1], 0.0, heading, 0.0)


def afloat(h, prop, x, z, turn=0.0, scale=1.0, up=0.0, tint=None):
    """Puts a prop on the sea."""
    h.place(prop, (x, h.land.water + up, z, 0.0, turn, 0.0), scale=scale, tint=tint, solid=False)


def bathroom(h, middle, *things):
    """The rim of the tub on the horizon, and what stands on it: (prop, degrees to the left of -Z, turn on the spot)."""
    x, z = middle
    level = h.land.water
    h.place("bay_rim", (x, level, z, 0, 0, 0), solid=False)
    for name, heading, *turn in things:
        a = math.radians(heading)
        hangs = name == "bay_towel"
        far = RIM if hangs else RIM + 6
        at = (x - far * math.sin(a), level + (3 if hangs else 14), z - far * math.cos(a))
        h.place(name, (*at, 0, heading + 180 + (turn[0] if turn else 0), 0), solid=False, scale={"bay_duck": 7, "bay_towel": 1}.get(name, 0.46))


def cork_trail(h, start, end, count, high=0.0):
    """Corks on the water below the flight of a cannon ball: a dotted line that says where it goes."""
    for i in range(count):
        t = (i + 0.5) / count
        x, z = start[0] + (end[0] - start[0]) * t, start[1] + (end[1] - start[1]) * t
        if h.ground(x, z) < h.land.water - 0.6:
            afloat(h, "bay_cork", x, z, turn=37 * i, scale=1.2, up=high)
