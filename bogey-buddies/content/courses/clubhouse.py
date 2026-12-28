"""The clubhouse: the toymaker's terrace at dusk, where everybody meets after a match.

It is no hole: nobody putts here, avatars walk. Instead of collision for a ball it has `walk`, boxes that the server turns
into invisible ground, and `spots`, the places of the winners, of the others and of the slate with the results. Where
things stand is measured in content/props/club_kit.py, because the props and the ground under them have to agree.
"""

import math
from types import SimpleNamespace

import numpy as np
from shapely.geometry import Point

from golfkit import frames
from golfkit.check import EXTRAS, LIMITS, _numbers
from golfkit.course import place
from golfkit.hole import Hole
from golfkit.land import Layer
from props import club_kit as kit

SOFT_LIMIT = 110_000  # triangles: twelve avatars stand in front of it
HEAD = 34  # how high the invisible walls reach; the trampoline throws people 15 studs up


class Club(Hole):
    """A place of scenery with ground for avatars."""

    def __init__(self, id, name, par, hint, world):
        super().__init__(f"{id}_0", name, par, hint, world)
        self.id = self.course = id
        self.walk, self.spots = [], {}
        # What Land expects of a hole: a floor to lie under, a way, a place for spectators.
        floor = Point(0, 0).buffer(kit.RADIUS, quad_segs=24)
        self.decks = [
            SimpleNamespace(
                finished=SimpleNamespace(shape=floor), thickness=1.6, height=lambda spots: np.zeros(len(spots))
            )
        ]
        self.path, self.gallery = [(0, 0, 8), (0, 0, 0)], (0, 0, 0, 0, 0, 0)

    def lay_out(self):
        self._laid = True

    def finish(self):
        self.land.build()

    def block(self, size, at, rot=(0, 0, 0)):
        """Ground or a wall for avatars."""
        self.walk.append(["B", *frames.rounded((*at, *rot, *size))])

    def wall(self, start, end, height=HEAD, foot=0.0, thick=0.6):
        """An upright wall between two places (x, z)."""
        (ax, az), (bx, bz) = start, end
        turn = math.degrees(math.atan2(-(bz - az), bx - ax))
        size = (math.hypot(bx - ax, bz - az) + thick, height, thick)
        self.block(size, ((ax + bx) / 2, foot + height / 2, (az + bz) / 2), (0, turn, 0))

    def to_dict(self):
        self._settle()
        names = ("paints", "movers", "pieces", "props", "lights", "effects", "sounds")
        lists = (self._paints.rows, self._decor, self._pieces, self._props, self._lights, self._effects, self._sounds)
        return {
            "format": 1, "id": self.id, "course": self.course, "index": 0, "name": self.name, "par": 0,
            "terrain": self.terrain,
            "art": dict(zip(names, lists)),
            "walk": self.walk,
            "spots": {name: [frames.rounded(f) for f in spot] if isinstance(spot, list) else frames.rounded(spot) for name, spot in self.spots.items()},
        }  # fmt: skip

    def check(self, doc, size):
        """The budgets of a hole, and whether people can stand where they are put."""
        errors, warnings = [], []
        numbers = _numbers(self, {**doc, "physics": {"tris": []}}, size)
        for key, (limit, _, what) in LIMITS.items():
            if numbers[key] > limit:
                errors.append(f"{numbers[key]} {what}, at most {limit} are allowed")
        if numbers["drawn"] > SOFT_LIMIT:
            warnings.append(f"{numbers['drawn']} triangles: stay under {SOFT_LIMIT}")
        from golfkit.props import get_prop

        for kind, limit in EXTRAS.items():
            count = len(doc["art"][kind]) + sum(len(get_prop(p["prop"]).doc.get(kind, ())) for p in doc["art"]["props"])
            if count > limit:
                errors.append(f"{count} {kind}, at most {limit} are allowed")
        for name in ("spawn", "podium", "beside"):
            for spot in doc["spots"][name]:
                ground = [self._top(row, spot) for row in doc["walk"]]
                if not any(abs(y - spot[1]) < 0.02 for y in ground if y is not None):
                    errors.append(f"nothing to stand on at {name} {spot[:3]}")
                if any(self._inside(row, spot, up) for row in doc["walk"] for up in (1, 3, 5)):
                    errors.append(f"{name} {spot[:3]} is inside a block")
        return {**numbers, "errors": errors, "warnings": warnings}

    @staticmethod
    def _top(row, spot):
        """Height of a level block at this place."""
        if row[4] or row[6]:
            return None
        local = np.linalg.inv(frames.to_matrix(row[1:7])) @ [spot[0], 0, spot[2], 1]
        inside = abs(local[0]) <= row[7] / 2 and abs(local[2]) <= row[9] / 2
        return row[2] + row[8] / 2 if inside else None

    @staticmethod
    def _inside(row, spot, up):
        local = np.linalg.inv(frames.to_matrix(row[1:7])) @ [spot[0], spot[1] + up, spot[2], 1]
        return all(abs(local[i]) < row[7 + i] / 2 + (1.0 if i != 1 else 0) for i in range(3))


@place("clubhouse", "Clubhouse", Club)
def clubhouse(h):
    land(h)
    for name in ("club_terrace", "club_railing", "club_lights", "club_workshop", "club_loft", "club_podium"):
        h.place(name, (0, 0, 0))
    x, _, z, *turn = kit.BOARD
    h.place("club_board", (x, 0, z, *turn))
    corners(h)
    toys(h)
    garden(h)
    sky(h)
    ground(h)
    people(h)


def land(h):
    """A garden around the terrace on a slice of cork, as every island of the game has it."""
    h.island(
        "meadow", margin=7, wild=0.8, seed=3, tones=("4C8F57", "3B7D54"),
        layers=(
            Layer(0.5, 0.35, "painted", "F4EBD9", ("F4EBD9", "SmoothPlastic"), 0.0),
            Layer(3.6, 0.6, "dirt", "F3E2CB", ("C08E58", "Cardboard"), 0.35),
            Layer(4.0, 2.6, "dirt", "D9BFA2", ("A97948", "Cardboard"), 0.9),
        ),
        shape=[Point(0, -26).buffer(17), Point(-20, -22).buffer(12)],
        thread=None,
    )  # fmt: skip


WORLDS = ("clover", "frost", "cove", "manor", "nebula")


def corners(h):
    """Places to go to, all along the railing."""
    # The five worlds on reels of thread, at the right.
    for i, world in enumerate(WORLDS):
        degrees = 68 + 13 * i
        x, z = kit.bearing(degrees, 25.4)
        h.place("club_reel", (x, 0, z, 0, 20 * i, 0), tint=None, solid=False)
        h.place(f"club_world_{world}", (x, 2.5, z, 0, 90 - (degrees - 90) + (4, -6, 3, -3, 5)[i], 0), solid=False)
        h.block((3.2, 5.5, 3.2), (x, 2.75, z), (0, 90 - (degrees - 90), 0))
    # The music box at the left, the stage with its camera and the case of giant balls at the front.
    x, z = kit.bearing(262, 25.2)
    h.place("club_music_box", (x, 0, z, 0, -90 + 8, 0), solid=False)
    h.block((8, 12, 4.4), (x, 6, z), (0, -82, 0))
    x, z = kit.bearing(207, 25.0)
    turn = 207 - 180
    h.place("club_stage", (x, 0, z, 0, -turn, 0), solid=False)
    h.block((13, 1, 5.4), (x, 0.5, z), (0, -turn, 0))
    way = np.array([math.sin(math.radians(turn)), -math.cos(math.radians(turn))])
    back = np.array([x, z]) - way * 2.6
    side = np.array([way[1], -way[0]])
    h.wall(tuple(back - side * 6.4), tuple(back + side * 6.4))
    for s in (-1, 1):
        end = np.array([x, z]) + side * s * 5.95
        h.wall(tuple(end + way * 2.2), tuple(end - way * 2.6), foot=1)
    # Behind the camera that shows the winners, and where nobody's own view passes on the way to the podium.
    ahead, aside = 8.0, -5.0
    cx, cz = np.array([x, z]) + way * ahead + side * aside
    h.place("club_camera", (cx, 0, cz, 0, 180 - turn + math.degrees(math.atan2(aside, ahead)), 0), solid=False)
    h.block((1.8, 5.5, 1.8), (cx, 2.75, cz))
    x, z = kit.bearing(156, 25.6)
    h.place("club_case", (x, 0, z, 0, 24, 0), solid=False)
    h.block((14, 8, 3.6), (x, 4, z), (0, 24, 0))
    along = np.array([math.cos(math.radians(24)), -math.sin(math.radians(24))])
    for i, ball in enumerate(("melon", "galaxy", "beach", "candy")):
        bx, bz = (
            np.array([x, z])
            + along * (i - 1.5) * 3.4
            + np.array([-math.sin(math.radians(24)), -math.cos(math.radians(24))]) * 0.6
        )
        h.place(f"ball_{ball}", (bx, 3.75, bz, 0, 24, 0), 2.9, solid=False)


def toys(h):
    """Loose toys with a block inside, so that people bump into them."""
    for name, x, z, turn, size in (
        ("club_blocks", 14.8, -11.2, 160, (3.4, 1.9, 1.8)),
        ("club_rings", 20.4, -6.6, 0, (2.6, 4.2, 2.6)),
        ("club_yarn", 13.9, 11.4, 60, (2.6, 3.0, 2.6)),
        ("club_jack", 18.7, 16.4, 45, (2.6, 2.6, 2.6)),
        ("club_robot", -15.2, -9.6, 205, (2.2, 5.0, 1.4)),
        ("club_top", -23.6, 11.0, 20, (2.6, 2.6, 2.6)),
        ("club_mouse", -15.8, 9.6, -130, (2.0, 2.2, 3.2)),
        ("club_horse", -19.6, 15.6, -150, (1.8, 3.4, 4.0)),
        ("club_caterpillar", 9.2, 20.0, 114, (1.8, 2.2, 6.4)),
        ("club_bell", -1.0, 25.4, 0, (3.4, 4.6, 1.0)),
        ("duck", 20.6, 4.6, 80, (2.4, 2.6, 3.2)),
        ("ball_hedgehog", -3.4, 16.2, 0, None),
    ):  # fmt: skip
        if size is None:
            h.place(name, (x, 1.75, z, 0, 150, 0), 2.8, solid=False)
            h.block((1.9, 2.6, 1.9), (x, 1.5, z))
            continue
        h.place(name, (x, 0, z, 0, turn, 0), solid=False)
        h.block(size, (x, size[1] / 2, z), (0, turn, 0))
    h.block((8.4, 0.3, 8.4), (0, 0.15, 18.6))
    # The drum beside the podium: from here one can jump onto the loft.
    h.place("club_trampoline", (-11.4, 0, -17.6, 0, 0, 0), solid=False)
    h.block((5.2, 1.3, 5.2), (-11.4, 0.65, -17.6))


def garden(h):
    for name, x, z, turn, scale in (
        ("tree_b", 18.5, -31.5, 0, 1.2), ("tree_a", -19.5, -33.0, 40, 1.15), ("bush_a", 24, -26, 70, 1.0),
        ("bush_b", -30.5, -21, 20, 1.0), ("bush_a", 34, 6, 90, 0.9), ("bush_c", -34, 6, 60, 0.9),
    ):  # fmt: skip
        h.stand(name, x, z, turn, scale, solid=False, up=-0.15)


def sky(h):
    """Clouds of cotton wool, and the worlds again, far away: there is more to see than this terrace."""
    for at, turn, scale in (
        ((-62, 6, -92), 15, 1.9), ((66, 10, -98), -20, 2.0), ((-88, -12, -34), 60, 1.8), ((40, -16, 74), 170, 1.9), ((-60, -8, 66), 140, 1.8),
    ):  # fmt: skip
        h.place("club_cloud", (*at, 0, turn, 0), scale, solid=False)
    for at, turn, scale in (
        ((74, 27, -126), 200, 2.4),
        ((-52, 28, -128), 160, 2.0),
        ((-88, 14, 22), 70, 3.6),
        ((66, 22, 78), 10, 3.2),
        ((104, 30, -72), 120, 2.6),
    ):
        h.place("club_islet", (*at, 0, turn, 0), scale, solid=False)


def ground(h):
    """What avatars stand on and bump into. Simple blocks; every gap is closed or wide enough to walk out of."""
    # The floor, and a wall inside the railing.
    h.block((62, 2, 62), (0, -1, 0))
    count, first, last = 22, kit.RAIL_FROM - 2, kit.RAIL_TO
    ring = [kit.bearing(first + (last - first) * i / count, kit.RAIL - 0.55) for i in range(count + 1)]
    for a, b in zip(ring, ring[1:]):
        h.wall(a, b)
    # Pockets between the things along the railing in which somebody could get stuck.
    for i in range(4):
        h.wall(kit.bearing(68 + 13 * i, 24.6), kit.bearing(81 + 13 * i, 24.6))
    for start, end in ((50, 68), (120, 131), (131, 141), (171, 194), (228, 238), (238, 248), (248, 256), (268, 275)):
        h.wall(kit.bearing(start, 25.6), kit.bearing(end, 25.6), height=12)
    # The podium and its steps.
    for x, wide, high in (*kit.PODIUM, *kit.PODIUM_STEPS):
        deep = kit.PODIUM_DEEP if wide > 3 else 4.4
        h.block((wide, high, deep), (x, high / 2, kit.PODIUM_Z))
    # The front of the workshop.
    h.wall((-13.4, kit.WALL + 0.1), (12.9, kit.WALL + 0.1))
    h.wall((12.7, kit.WALL), (12.7, -26.5))
    # The loft: floor, railings, the shelf below it.
    x0, x1, z0, z1 = kit.LOFT
    high = kit.LOFT_HIGH
    mx = (x0 + x1) / 2
    h.block((x1 - x0, 1, z1 - z0), (mx, high - 0.5, (z0 + z1) / 2))
    h.wall((x0 + 0.2, z0), (x1, z0), foot=high - 1)
    h.wall((x0, z0), (x0, z1), foot=high - 1)
    h.wall((x1 + 0.1, z0), (x1 + 0.1, kit.WALL), foot=high - 1)
    h.wall((kit.SLIDE[1] + 0.3, z1), (x1, z1), height=3, foot=high)
    h.block((x1 - kit.STAIRS[1], high - 1, 0.6), ((x1 + kit.STAIRS[1]) / 2, (high - 1) / 2, z1 + 0.1))
    h.wall((x1 + 0.1, z1 + 0.1), (x1 + 0.1, kit.WALL), height=high - 1)
    # The stairs, and walls beside them.
    sx0, sx1, count, run = kit.STAIRS
    for i in range(count - 1):
        y = high * (i + 1) / count
        h.block((sx1 - sx0, y, run + 0.02), ((sx0 + sx1) / 2, y / 2, z1 + run * (count - 1 - i) - run / 2))
    foot = z1 + run * (count - 1)
    h.wall((sx0 - 0.2, z1), (sx0 - 0.2, foot))
    h.wall((sx0 - 0.2, foot), (ring[-1][0] - 0.4, ring[-1][1]))
    # The slide: a ramp, its two sides down to the floor.
    x0, x1, z0, z1 = kit.SLIDE
    long, tilt = math.hypot(high, z1 - z0), math.degrees(math.atan2(high, z1 - z0))
    up = np.array([0, math.cos(math.radians(tilt)), math.sin(math.radians(tilt))])
    middle = np.array([(x0 + x1) / 2, high / 2, (z0 + z1) / 2])
    h.block((x1 - x0, 1, long + 0.6), middle - up * 0.5, (tilt, 0, 0))
    for x in (x0 + 0.2, x1 - 0.2):
        h.block((0.5, 3.4, long), np.array([x, middle[1], middle[2]]) - up * 0.5, (tilt, 0, 0))
        h.block((0.5, 2.6, 9), (x, 1.3, z0 + 4.5))
    # The easel, and the corner behind it.
    x, _, z, _, turn, _ = kit.BOARD
    h.block((14, 11, 1.4), (x, 5.5, z), (0, turn, 0))
    side = np.array([math.cos(math.radians(turn)), -math.sin(math.radians(turn))])
    corner = np.array([x, z]) - side * 7
    h.wall(tuple(corner), kit.bearing(56))


def people(h):
    h.spots["podium"] = [(x, high, kit.PODIUM_Z, 0, 180, 0) for x, _, high in kit.PODIUM]
    # Whoever comes fourth and fifth: on the small steps, a little outside and in front, so that arms and feet do not meet those
    # of the winners.
    small = kit.PODIUM_STEPS[0], kit.PODIUM_STEPS[2]
    h.spots["beside"] = [(x + math.copysign(0.25, x), high, kit.PODIUM_Z + 1.2, 0, 180, 0) for x, _, high in small]
    h.spots["board"] = kit.BOARD
    # Two loose arcs in front of the podium with a free lane in the middle for the camera.
    spots = []
    for radius, angles in ((15, (-62, -40, -20, 20, 40, 62)), (22, (-50, -34, -17, 17, 34, 50))):
        for angle in angles:
            a = math.radians(angle)
            x, z = radius * math.sin(a), kit.PODIUM_Z + radius * math.cos(a)
            spots.append((x, 0, z, 0, math.degrees(math.atan2(x, z - kit.PODIUM_Z)), 0))
    h.spots["spawn"] = spots
