"""Things that several holes of the cove share: the sponge ferry with its gates, and places on the water."""

from golfkit import frames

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
    for matrix, z, open_first, rides in ((base, 2.35, True, True), (base, -2.35, False, True), (base, 3.85, True, False), (far, -3.85, False, False)):
        at = spot(matrix, z, LIFT if open_first else 0.0)
        axis = tuple((travel[i] if rides else 0.0) + (-up[i] if open_first else up[i]) for i in range(3))
        put("bay_roller", at, slide(at, axis))
        if not rides:
            for side in (-3.25, 3.25):
                put("bay_gatepost", spot(matrix, z) @ frames.to_matrix((side, 0, 0, 0, 0, 0)))


def afloat(h, prop, x, z, turn=0.0, scale=1.0, up=0.0, tint=None):
    """Puts a prop on the sea."""
    h.place(prop, (x, h.land.water + up, z, 0.0, turn, 0.0), scale=scale, tint=tint, solid=False)


def cork_trail(h, start, end, count, high=0.0):
    """Corks on the water below the flight of a cannon ball: a dotted line that says where it goes."""
    for i in range(count):
        t = (i + 0.5) / count
        x, z = start[0] + (end[0] - start[0]) * t, start[1] + (end[1] - start[1]) * t
        if h.ground(x, z) < h.land.water - 0.6:
            afloat(h, "bay_cork", x, z, turn=37 * i, scale=1.2, up=high)
