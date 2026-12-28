"""Gadgets that work: every function puts the props, movers, zones and solids of one obstacle on a hole.

    from golfkit import gadgets
    gadgets.boost(hole, lane.at(12))
    gadgets.windmill(hole, lane.at(30), period=12)

`at` is a frame on the floor, usually lane.at(distance) or deck.at(x, z, heading): its front (-Z) is the way the ball
travels. Flat things (boost, conveyor, turntable) want lane.at(distance, lying=True) on a slope. `tint` replaces the accent
colour of the world. `phase` (0 to 1) shifts the start of a movement, so that several of them make a rhythm.
PROPS_gadgets.md has a picture and the measured numbers of each.
"""

import math

import numpy as np

from . import frames

GRAVITY = 95.0
BALL = 0.5  # radius
SPEED_LIMIT = 170.0

# The one strong colour of each world; gadgets wear it so that players learn what matters.
ACCENTS = {"clover": "FFCA3A", "frost": "E8465A", "cove": "FFC83D", "manor": "9FFFD0", "nebula": "22E3FF"}


def _tint(hole, tint):
    return tint or ACCENTS.get(hole.world)


def _base(at):
    return frames.to_matrix(tuple(at))


def _spot(base, at=(0, 0, 0), rot=(0, 0, 0)):
    """The frame of something given relative to a gadget."""
    return frames.to_frame(base @ frames.to_matrix((*at, *rot)))


def _way(base, direction):
    return base[:3, :3] @ np.asarray(direction, float)


def _variant(name, sizes, wanted, what):
    """Props that exist in several sizes: `sizes` maps a size to the ending of the name."""
    if wanted not in sizes:
        raise ValueError(f"{name}: {what} must be one of {', '.join(str(s) for s in sizes)}, not {wanted}")
    return name + sizes[wanted]


# Pads and pushers -------------------------------------------------------------------------------------------------


def boost(hole, at, length=4, power=1.0, tint=None):
    """Arrows 4 wide that speed the ball up along the front. `length` is a multiple of 4.

    A pad at full power turns speed v into sqrt(v * v + 1520), so a slow ball leaves with 39 studs/s.
    """
    count = round(length / 4)
    if count < 1 or abs(length - 4 * count) > 1e-6:
        raise ValueError(f"boost: length must be a multiple of 4, not {length}")
    base = _base(at)
    for i in range(count):
        spot = _spot(base, (0, 0, -4 * (i - (count - 1) / 2)))
        hole.place("boost_pad", spot, tint=_tint(hole, tint), solid=False)
    hole.solid("Box", "Boost", _spot(base, (0, -0.22, 0)), (4, 0.5, length), power=power)


def conveyor(hole, at, length=8, speed=12.0, tint=None):
    """A belt 4 wide and 4 or 8 long that carries the ball along its front with `speed` studs/s."""
    bed = _variant("conveyor", {4: "", 8: "_8"}, length, "length")
    base = _base(at)
    slat = 0.6
    hole.place(bed, _spot(base), tint=_tint(hole, tint), solid=False)
    flow = hole.decor("Flow", base[:3, 3], _way(base, (0, 0, -slat)), slat / speed)
    hole.place(f"{bed}_belt", _spot(base), tint=_tint(hole, tint), decor=flow, solid=False)
    hole.solid("Box", "Conveyor", _spot(base, (0, -0.22, 0)), (4, 0.5, length), power=speed)


def roller_belt(hole, at, length=8, speed=8.0, tint=None):
    """Like conveyor(), but made of turning drums; slower and louder looking."""
    bed = _variant("conveyor", {4: "", 8: "_8"}, length, "length")
    base = _base(at)
    radius, pitch = 0.42, 1.0
    hole.place(bed, _spot(base), tint=_tint(hole, tint), solid=False)
    count = int((length - 1.5) / pitch) + 1
    for i in range(count):
        axle = _spot(base, (0, -radius + 0.05, (i - (count - 1) / 2) * pitch))
        turn = hole.decor("Spin", axle[:3], _way(base, (-1, 0, 0)), 2 * math.pi * radius / speed)
        hole.place("roller", axle, tint=_tint(hole, tint), decor=turn, solid=False)
    hole.solid("Box", "Conveyor", _spot(base, (0, -0.22, 0)), (4, 0.5, length), power=speed)


def bumper(hole, at, scale=1.0, tint=None):
    """A round button, radius 1.3, that throws the ball back with at least 34 studs/s."""
    hole.place("bumper", _spot(_base(at)), scale=scale, tint=_tint(hole, tint))


def bumper_wall(hole, at, tint=None):
    """A padded bar, 4 long, across the front direction. Kicks like a bumper."""
    hole.place("bumper_wall", _spot(_base(at)), tint=_tint(hole, tint))


def trampoline(hole, at, power=1.0, tint=None):
    """Radius 2.6, sunk nowhere: only a ball that comes from above gets on it. It leaves with 42 studs/s * power upwards
    (9 studs high) or 85 % of the speed it fell with, and keeps its speed over ground."""
    base = _base(at)
    hole.place("trampoline", _spot(base), tint=_tint(hole, tint), solid=False)
    hole.solid("Cylinder", "Wall", _spot(base, (0, 0.15, 0), (0, 0, 90)), (0.3, 5.24, 5.24))
    hole.solid("Cylinder", "Trampoline", _spot(base, (0, 0.18, 0), (0, 0, 90)), (0.36, 4.9, 4.9), power=power)


SPRING_SLOPE = math.degrees(math.atan2(0.92, 3.4))


def spring(hole, at, power=1.0, tint=None):
    """A springboard 3 wide: the ball rolls up from behind, is pushed on, and flies off along the front at 15 degrees."""
    base = _base(at)
    hole.place("launch_spring", _spot(base), tint=_tint(hole, tint))
    plate = base @ frames.to_matrix((0, 0.46, 0, SPRING_SLOPE, 0, 0))
    hole.solid("Box", "Boost", _spot(plate, (0, -0.22, 0)), (2.6, 0.5, 3.4), power=power)


# Throwing and pulling ---------------------------------------------------------------------------------------------

CANNONS = {22: ("cannon_low", 22), 38: ("cannon", 38), 55: ("cannon_high", 55)}
AXLE, MUZZLE = np.array([0.0, 2.0, -0.3]), 2.45


def launch(start, target, angle):
    """Speed at which a ball thrown `angle` degrees upwards from `start` lands on the floor point `target`."""
    start, target = np.asarray(start, float), np.asarray(target, float) + (0, BALL, 0)
    flat = float(np.hypot(*(target - start)[[0, 2]]))
    rise = float(target[1] - start[1])
    slope = math.radians(angle)
    room = flat * math.tan(slope) - rise
    if room <= 0:
        raise ValueError(
            f"a throw at {angle} degrees cannot reach a target {flat:.1f} studs away and {rise:.1f} higher"
        )
    return math.sqrt(GRAVITY * flat * flat / (2 * math.cos(slope) ** 2 * room))


def cannon(hole, at, target=None, angle=38, speed=None, mark=True, tint=None):
    """The ball rolls into the horn at the back, sits still for 0.65 s and is fired along the barrel.

    target   (x, y, z) or a frame on the floor. The cannon turns towards it, at most 35 degrees away from the front of
             `at`, and its strength is worked out. The ball then bounces and rolls on, usually about as far again as
             half its flight: leave room or put a rail or a slope behind the target
    angle    22, 38 or 55 degrees upwards
    speed    instead of a target: studs/s along the front
    mark     puts a round felt mat on the target
    Returns the speed.
    """
    if angle not in CANNONS:
        raise ValueError(f"cannon: angle must be 22, 38 or 55, not {angle}")
    if (target is None) == (speed is None):
        raise ValueError("cannon: give either a target or a speed")
    base = _base(at)
    tilt = math.radians(angle)
    tip = AXLE + MUZZLE * np.array([0, math.sin(tilt), -math.cos(tilt)])
    if target is not None:
        away = base[:3, :3].T @ (np.asarray(target[:3], float) - base[:3, 3])
        turn = math.degrees(math.atan2(-away[0], -away[2]))
        if abs(turn) > 35:
            raise ValueError(
                f"cannon: the target lies {turn:.0f} degrees to the side, turn `at` towards it (35 at most)"
            )
        base = base @ frames.to_matrix((0, 0, 0, 0, turn, 0))
        speed = launch(frames.apply(base, [tip])[0], target[:3], angle)
        if mark:
            spot = tuple(target) if len(target) > 3 else (*target, 0, 0, 0)
            hole.place("target_mat", spot, tint=_tint(hole, tint))
    if speed > SPEED_LIMIT:
        raise ValueError(f"cannon: {speed:.0f} studs/s are needed, the ball cannot fly faster than {SPEED_LIMIT:.0f}")
    hole.place(CANNONS[angle][0], _spot(base), tint=tint)
    mouth = hole.zone("Cannon", _spot(base, (0, 0.8, 1.95)), (2.5, 1.9, 1.8), power=speed)
    muzzle = hole.zone("PortalExit", _spot(base, tip, (angle, 0, 0)), (1.4, 1.4, 1.4), power=speed)
    hole.link(mouth, muzzle)
    return speed


def portal_pair(hole, entry, exit, both_ways=False, tint="8B5CF6"):
    """Two rings of the same colour. The ball goes in at `entry` and comes out at `exit` along the front of that frame,
    just as fast (at least 14 studs/s).

    both_ways   the ball may also roll back into the exit; it then leaves the entry against the front of `entry`
    """
    way_in, way_out = _base(entry), _base(exit)
    if both_ways:
        way_in = way_in @ frames.to_matrix((0, 0, 0, 0, 180, 0))
    zones = []
    for base, kind in ((way_in, "Portal"), (way_out, "Portal" if both_ways else "PortalExit")):
        hole.place("portal", _spot(base), tint=tint)
        # The ball comes out in the middle of the zone, so that is where it rolls: 0.56 above the floor.
        zones.append(hole.zone(kind, _spot(base, (0, 0.56, 0)), (4.2, 5.0, 3.4)))
    hole.link(zones[0], zones[1])
    if both_ways:
        hole.link(zones[1], zones[0])


def fan(hole, at, reach=14.0, strength=40.0, width=4.0, tint=None):
    """Blows along its front: `strength` studs/s² on a box `reach` long and `width` wide that begins at the fan.

    Felt holds a resting ball against up to 7, ice against 0.9. More than that and no ball comes to rest in the wind.
    """
    base = _base(at)
    hole.place("fan", _spot(base), tint=_tint(hole, tint))
    hole.zone("Wind", _spot(base, (0, 1.75, -0.4 - reach / 2)), (width, 3.6, reach), power=strength)


def magnet(hole, at, reach=6.0, strength=45.0, tint=None):
    """Pulls every ball within `reach` studs in front of it, and as far to its sides, towards its two tips."""
    base = _base(at)
    hole.place("magnet", _spot(base), tint=_tint(hole, tint))
    hole.zone("Magnet", _spot(base, (0, 0.6, -1.6)), (reach * 2, 3.2, reach * 2), power=strength)


def gravity_field(hole, at, size=(8, 8), height=14.0, strength=0.35, tint=None):
    """Inside a box of `size` (width, length) and `height`, gravity is only `strength` times as strong. Rings of light
    rise from a pad in the middle."""
    base = _base(at)
    hole.place("gravity_pad", _spot(base), tint=_tint(hole, tint))
    hole.zone("Gravity", _spot(base, (0, height / 2 - 0.5, 0)), (size[0], height, size[1]), power=strength)


# Things that move -------------------------------------------------------------------------------------------------


def _spin(hole, base, pivot, axis, period, phase):
    return hole.mover("Spin", frames.apply(base, [pivot])[0], _way(base, axis), period, phase=phase % 1)


def _slide(hole, base, travel, period, phase, dwell):
    return hole.mover("Slide", base[:3, 3], _way(base, travel), period, phase=phase % 1, dwell=dwell)


def spinner(hole, at, period=5.0, reach=3.5, arms=1, phase=0.0, tint=None):
    """A padded arm that turns around a post, `reach` 3.5 or 4.5 studs to both sides; arms=2 for a cross.

    The way is free most of the time near the rails and seldom beside the post: with one arm of 3.5 a ball gets through
    untouched 54 % of the time 2.8 studs beside the middle, 29 % at 1.5. A cross shuts the middle altogether, so give it
    a green at least 12 wide. A negative period turns it the other way (clockwise from above).
    """
    prop = _variant("spinner" if arms == 1 else "spinner_cross", {4.5: "", 3.5: "_small"}, reach, "reach")
    base = _base(at)
    hole.place(prop, _spot(base), mover=_spin(hole, base, (0, 0, 0), (0, 1, 0), period, phase), tint=_tint(hole, tint))


PENDULUM_AXLE = 10.2


def pendulum(hole, at, period=4.0, angle=17.0, width=8, phase=0.0, frame=True, tint=None):
    """A padded hammer that swings across a lane 6, 8 or 10 wide. It hits the ball sideways, never backwards.

    The head is 2.6 wide and swings sin(angle) * 9 studs to each side: 17 degrees sweep a lane of 8, 21 a lane of 10.
    frame=False leaves out the wooden frame, for a hammer that hangs from something of your own 10.2 above the floor.
    """
    base = _base(at)
    if frame:
        hole.place(
            _variant("pendulum", {8: "", 6: "_6", 10: "_10"}, width, "width"), _spot(base), tint=_tint(hole, tint)
        )
    axle = frames.apply(base, [(0, PENDULUM_AXLE, 0)])[0]
    swing = hole.mover("Swing", axle, _way(base, (0, 0, 1)), period, amount=math.radians(angle), phase=phase % 1)
    hole.place("pendulum_arm", _spot(base), mover=swing, tint=_tint(hole, tint))


GATE_RISE = 3.0
_GATE_CLEAR = 1.02  # so far up the ball fits underneath


def gate(hole, at, period=4.0, open_share=0.55, width=8, phase=0.0, tint=None):
    """A door across a lane 6, 8 or 10 wide that runs up and down. It starts closed; `open_share` is 0.52 to 0.6."""
    # The door is in the way until it has risen by _GATE_CLEAR: that share of a glide, on the way up and on the way down.
    blocked = math.acos(1 - 2 * _GATE_CLEAR / GATE_RISE) / math.pi
    dwell = (1 - blocked - open_share) / (0.5 - blocked)
    if not 0 <= dwell <= 0.9:
        raise ValueError(f"gate: open_share must lie between 0.52 and 0.6, not {open_share}")
    name = _variant("gate", {8: "", 6: "_6", 10: "_10"}, width, "width")
    base = _base(at)
    hole.place(name, _spot(base), tint=_tint(hole, tint))
    slide = _slide(hole, base, (0, GATE_RISE, 0), period, phase, dwell)
    hole.place(f"{name}_door", _spot(base), mover=slide, tint=_tint(hole, tint))


def piston(hole, at, period=3.5, travel=3.4, dwell=0.3, phase=0.0, tint=None):
    """A machine 3 wide and 3.8 deep behind `at`, which pushes a padded block out along the front by up to 3.6 studs.

    Beside a lane it needs a gap in the rail (deck.open) or a place on the floor. `dwell` is the share it rests at the ends.
    """
    if not 0 < travel <= 3.6:
        raise ValueError(f"piston: travel must be at most 3.6, not {travel}")
    base = _base(at)
    hole.place("piston", _spot(base), tint=_tint(hole, tint))
    slide = _slide(hole, base, (0, 0, -travel), period, phase, dwell)
    hole.place("piston_block", _spot(base), mover=slide, tint=_tint(hole, tint))


def turntable(hole, at, period=6.0, radius=5.0, tint=None):
    """A flat disc, radius 5 or 3.4, that carries the ball round. A ball that stops on it rides along and can be hit."""
    prop = _variant("turntable", {5.0: "", 3.4: "_small"}, radius, "radius")
    base = _base(at)
    hole.place(prop, _spot(base), mover=_spin(hole, base, (0, 0, 0), (0, 1, 0), period, 0), tint=_tint(hole, tint))


def raft(hole, start, end, period=9.0, dwell=0.5, phase=0.0, tint=None):
    """A platform of 6 x 6 that goes there and back. `start` and `end` are the middle of its floor at both stops, level
    with the decks; leave a gap of 0.2 between raft and deck. Its open sides are the front and back of `start`.

    dwell   share of the period it waits, half of that at each stop
    """
    base = _base(start)
    travel = base[:3, :3].T @ (np.asarray(end[:3], float) - base[:3, 3])
    slide = _slide(hole, base, travel, period, phase, dwell)
    hole.place("raft", _spot(base), mover=slide, tint=_tint(hole, tint))


def drawbridge(hole, at, period=5.0, lift=28.0, phase=0.0, tint=None):
    """A bridge 6 wide and 8 long. `at` is the middle of its hinge, on the near edge; the far end rises by `lift` degrees.

    It never stops. A firm ball (30 or more) always gets over it and jumps when the end is up, so the next deck has to be long
    enough to catch it; a slow one rolls back and stays on this side. It starts half way, rising.
    """
    base = _base(at)
    hole.place("drawbridge_posts", _spot(base), tint=_tint(hole, tint))
    half = lift / 2
    swing = hole.mover("Swing", base[:3, 3], _way(base, (1, 0, 0)), period, amount=math.radians(half), phase=phase % 1)
    hole.place("drawbridge", _spot(base, (0, 0, 0), (half, 0, 0)), mover=swing, tint=_tint(hole, tint))


MILL_HUB, MILL_FACE = 8.1, 3.45


def windmill(hole, at, period=12.0, phase=0.0, tint=None):
    """A mill across a lane up to 8 wide. The lane runs through its arch (5 wide, 4 high, 5.4 deep), and four sails sweep
    the mouth on the side the ball comes from, 3.45 studs before `at`.

    A sail passes every quarter of the period. The arch is free for 77 % of the time.
    """
    base = _base(at)
    hole.place("windmill_tower", _spot(base), tint=_tint(hole, tint))
    turn = _spin(hole, base, (0, MILL_HUB, MILL_FACE), (0, 0, 1), period, phase)
    hole.place("windmill_blades", _spot(base), mover=turn, tint=_tint(hole, tint))


BARREL = 1.15


def barrel_gate(hole, at, period=4.0, travel=3.8, phase=0.0, tint=None):
    """A barrel, 3 long, that rolls to and fro across the lane. With travel 3.8 there is always a way past it on one side
    of a lane 8 wide."""
    base = _base(at)
    hole.place("barrel_track", _spot(base))
    rest = base @ frames.to_matrix((-travel / 2, 0, 0))
    slide = _slide(hole, rest, (travel, 0, 0), period, phase, 0)
    # The barrel has to turn by as much as it rolls: a swing with the same period, a quarter behind the slide.
    axle = frames.apply(rest, [(0, BARREL, 0)])[0]
    roll = hole.decor(
        "Swing", axle, _way(base, (0, 0, -1)), period, amount=travel / 2 / BARREL, phase=(phase - 0.25) % 1
    )
    hole.place("barrel_gate", _spot(rest), mover=slide, decor=roll, tint=_tint(hole, tint))
