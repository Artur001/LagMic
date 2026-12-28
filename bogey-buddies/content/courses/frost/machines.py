"""What moves in Frosty Hollow: skaters, snowballs and organ pipes. `at` is a frame on the floor whose front is the way
the ball travels, as for the gadgets of the kit."""

import math

from golfkit import frames

UPRIGHT = (0, 0, 90)


def spot(at, offset=(0, 0, 0), rot=(0, 0, 0)):
    """The frame of something given relative to `at`."""
    return frames.to_frame(frames.to_matrix(tuple(at)) @ frames.to_matrix((*offset, *rot)))


def way(at, direction):
    return frames.to_matrix(tuple(at))[:3, :3] @ direction


def skater(h, at, tint=None, travel=12.0, period=7.0, phase=0.0):
    """A wind-up skater who glides to and fro across the ice, `travel` studs in all."""
    rest = spot(at, (-travel / 2, 0, 0))
    glide = h.mover("Slide", rest[:3], way(at, (travel, 0, 0)), period, phase=phase % 1, dwell=0.1)
    h.solid("Cylinder", "Wood", spot(rest, (0, 1.3, 0), UPRIGHT), (2.6, 3.2, 3.2), mover=glide)
    h.place("skater", spot(rest, (0, 0, 0), (0, 180, 0)), mover=glide, tint=tint, solid=False)


SNOWBALL = 1.9


def snowball(h, at, period=5.0, phase=0.0, before=27.0, after=11.0, fall=0.08):
    """A big snowball that rolls down from the left, crosses the lane at `at` and vanishes in the snow on the right."""
    travel = (before + after, -fall * (before + after), 0)
    top = spot(at, (-before, SNOWBALL + 0.35 + fall * before, 0))
    roll = h.mover("Flow", top[:3], way(at, travel), period, phase=phase % 1)
    h.solid("Ball", "Rough", top, (2 * SNOWBALL,) * 3, mover=roll)
    turns = math.hypot(travel[0], travel[1]) / (math.tau * SNOWBALL)
    spin = h.decor("Spin", top[:3], way(at, (0, 0, -1)), period / turns)
    h.place("snowball", top, mover=roll, decor=spin, solid=False)


def snowball_houses(h, at, before=27.0, after=11.0, fall=0.08):
    """The igloo with the slide on the left and the igloo on the right. Call it after h.island()."""
    tilt = -math.degrees(math.atan(fall))
    h.place("snowball_works", spot(at, (-before - 1, fall * before + 0.25, 0), (tilt, -90, 0)))
    h.place("snowball_hole", spot(at, (after, -0.3, 0), (0, 90, 0)))


def organ_row(h, at, width=5.0, side=0.0, period=6.0, phase=0.0):
    """Ice pipes that rise out of the lane and sink again. They stand up for a good third of the time and leave a gap beside them."""
    low = -3.3
    lift = h.mover("Slide", at[:3], (0, 4.9, 0), period, phase=phase % 1, dwell=0.3)
    h.solid("Cylinder", "Ice", spot(at, (side, low - 0.9, 0)), (width, 1.8, 1.8), mover=lift)
    h.solid("Box", "Ice", spot(at, (side, low - 2.8, 0)), (width, 3.8, 1.8), mover=lift)
    h.place("ice_pipes", spot(at, (side, low, 0)), scale=width / 6.4, mover=lift, solid=False)
    h.place("organ_slot", spot(at, (side, 0.03, 0)), scale=width / 6.4)
