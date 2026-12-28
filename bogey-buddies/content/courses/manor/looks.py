"""What all nine pages of the Manor share: moonlight, rails with bone knobs, the mirrors and the machines."""

import math
from dataclasses import replace

from golfkit import forms, frames, gadgets, land
from golfkit.course import tune
from golfkit.parts import BALL, Paint, Part
from golfkit.rails import STYLES, Ornament, tinted

MINT, ORANGE, VIOLET = "3FE3A6", "FF7A1F", "9A5BFF"
MOSS = ("6FB38A", "80C49A")
FLESH = ("E9A24C", "F2B35F")

tune(
    "manor",
    tagline="The ghosts are more afraid than you",
    Lighting={
        "ClockTime": 0.6, "GeographicLatitude": 30, "Brightness": 3.1, "ExposureCompensation": 0.95,
        "Ambient": "9A8CB4", "OutdoorAmbient": "B3A4CC", "ColorShift_Top": "2A2430", "ShadowSoftness": 0.3,
    },
    Atmosphere={"Density": 0.3, "Haze": 1.5, "Color": "DDA6FF", "Decay": "5A4596"},
    Bloom={"Intensity": 0.6, "Size": 26, "Threshold": 1.5},
    ColorCorrection={"Brightness": 0.02, "Contrast": 0.1, "Saturation": 0.12, "TintColor": "FFF4EC"},
    # Moon, stars, clouds and mist are in the paint (textures/skies.py).
    painted={
        "sky": "manor",
        "Atmosphere": {"Density": 0.26, "Haze": 0, "Color": "9A86CC"},
        "Clouds": {"Enabled": False},
        "Sky": {"StarCount": 0, "MoonAngularSize": 0},
    },
    terrainColors={"LeafyGrass": "5E9A78", "Grass": "5F9670", "Ground": "8D7FB4", "Rock": "4A4078"},
)  # fmt: skip


def _knob():
    """A bone knob: like the kit's own, with a tenth of its triangles, because a hole has fifty of them."""
    balls = [forms.ball((0.29, 0.26, 0.27), detail=2) for _ in range(2)]
    for ball, x in zip(balls, (-0.2, 0.2)):
        ball.vertices[:, 0] += x
        ball.vertices[:, 1] += 0.16
    parts = [Part(BALL, (0, 0.16, 0, 0, 0, 0), (0.92, 0.52, 0.54), Paint("E9E2CF", "SmoothPlastic"))]
    return Ornament([(tinted(ball, "E9E2CF"), None) for ball in balls], parts)


STYLES["manor_stone"] = replace(STYLES["stone_bone"], ornament=_knob, beam=7.0)


# In the part version the book under the land stands in for the plates of the land, which the terrain hides anyway.
PLATES = tuple(replace(plate, paint=None) for plate in land.STYLES["graveyard"].layers)


def book_land(h, middle, y=-5.2, popups=(), **options):
    """The land of a hole, on an open double page of the book. `middle` is the centre of the page (x, z); `popups` are
    paper hills that stand on it, (x, z, scale) each, small ones first."""
    h.kill_depth = 9
    h.island(layers=PLATES, **options)
    h.place(f"haunt_spread_{h.id.rsplit('_', 1)[1]}", (middle[0], y, middle[1], 0, 0, 0), solid=False)
    for i, (x, z, scale) in enumerate(popups):
        h.place("haunt_hills_b" if i % 2 else "haunt_hills_a", (x, y + 0.4, z, 0, towards(x, z, (0, 8)), 0), scale, solid=False)


def mousehole(h, entry, exit):
    """The mice's secret way: a small door in one rail, and its twin in another. Both frames stand on the floor at the
    inner face of the rail and look into the lane."""
    h.place("haunt_mousehole", entry)
    h.place("haunt_mousehole", exit)
    zone = h.zone("Portal", spot(entry, (0, 0.8, 0.1)), (1.8, 1.6, 1.6))
    h.link(zone, h.zone("PortalExit", spot(exit, (0, 0.56, -0.9)), (1.8, 1.6, 1.6)))


def ring(x, z, radius, heading):
    """The place on a round rail from which `heading` leads to the middle; height 0."""
    a = math.radians(heading)
    return (x + radius * math.sin(a), 0, z + radius * math.cos(a), 0, heading, 0)


def main_way(h, lane):
    """The camera and the bots shall follow the lane, not a secret way that happens to be shorter."""
    steps = max(2, round(lane.length / 5))
    h.path = [tuple(lane.at(3 + (lane.length - 4) * i / steps)[:3]) for i in range(steps + 1)]


def welcome(h, *things):
    """Small stories beside the tee: (prop, x, z, scale) each, all looking at the player."""
    for prop, x, z, scale in things:
        face(h, prop, x, z, (0, 8), scale)


def floor(h, y=0.0, felt=MOSS, **more):
    """A deck in the colours of the Manor."""
    return h.deck(y=y, rails="manor_stone", felt=felt, **more)


def spot(at, move=(0, 0, 0), turn=(0, 0, 0)):
    """A place given relative to another frame."""
    return frames.to_frame(frames.to_matrix(at) @ frames.to_matrix((*move, *turn)))


def way_in(h, at, tint=MINT, sign=None):
    """A mirror across the end of a lane; `at` is its place on the lane, looking the way the ball travels."""
    h.place("haunt_mirror", spot(at, turn=(0, 180, 0)), tint=tint)
    h.effect("magic_dust", spot(at, (0, 3.2, -0.6))[:3], 0.8, tint)
    if sign:
        h.place(sign, spot(at, (0, 3.7, 0.35), (0, 180, 0)), scale=0.95, solid=False)
    return h.zone("Portal", spot(at, (0, 2.4, 1.1)), (4.3, 4.8, 2.8))


def way_out(h, at, zone, tint=MINT, prop="haunt_mirror"):
    """The twin mirror. The ball comes out of it along the front of `at`."""
    if prop:
        h.place(prop, at, tint=tint)
    h.link(zone, h.zone("PortalExit", spot(at, (0, 0.56, -0.9)), (4.3, 1.8, 1.8)))


def mirrors(h, entry, exit, tint=MINT, sign=None):
    way_out(h, exit, way_in(h, entry, tint, sign), tint)


def swinging(h, at, arm, period=5.0, angle=17.0, phase=0.0, axle=10.2):
    """A prop that hangs from an axle 10.2 studs above the lane and swings across it."""
    base = frames.to_matrix(at)
    pivot = frames.apply(base, [(0, axle, 0)])[0]
    swing = h.mover("Swing", pivot, tuple(base[:3, 2]), period, amount=math.radians(angle), phase=phase)
    h.place(arm, at, mover=swing)


def ghost_gate(h, at, period=5.0, phase=0.0, open_share=0.64):
    """A bedsheet ghost who blocks the lane, loses his nerve and floats up."""
    clear, rise = gadgets._GATE_CLEAR, gadgets.GATE_RISE
    blocked = math.acos(1 - 2 * clear / rise) / math.pi
    dwell = (1 - blocked - open_share) / (0.5 - blocked)
    slide = h.mover("Slide", at[:3], (0, rise, 0), period, phase=phase % 1, dwell=dwell)
    h.place("haunt_gate", at)
    h.place("haunt_gate_ghost", at, mover=slide)


def page_turn(h, at, period=6.0, phase=0.0, lift=7.5):
    """A page of the giant book that turns up and down like a drawbridge; 9 wide and 8 long, hinged at `at`."""
    half = lift / 2
    base = frames.to_matrix(at)
    swing = h.mover("Swing", at[:3], tuple(base[:3, 0]), period, amount=math.radians(half), phase=phase % 1)
    h.place("haunt_page_rings", at)
    h.place("haunt_page_turn", spot(at, turn=(half, 0, 0)), mover=swing)


def towards(x, z, to):
    """The turn with which something at (x, z) looks at another place."""
    return math.degrees(math.atan2(x - to[0], z - to[1]))


def face(h, prop, x, z, to=(0, 6), scale=1.0, up=0.0, **more):
    """Puts a prop on the land so that it looks at a point, usually the players on the tee."""
    h.stand(prop, x, z, towards(x, z, to), scale, up, **more)


def wild_paper(h, trees=7, pumpkins=4, seed=1, small=6):
    """The usual planting of paper trees, hedges, pumpkins and mushrooms; every hole adds its own story to it."""
    h.scatter(["haunt_tree_a", "haunt_tree_b", "haunt_tree_c"], trees, scale=(0.8, 1.25), keep_off=4.5, seed=seed)
    h.scatter(["haunt_pumpkin_1_plain", "haunt_pumpkin_2_plain", "haunt_pumpkin_3_plain"], pumpkins, clumps=2, scale=(0.6, 1.2), keep_off=2.5, seed=seed + 1)
    h.scatter(["haunt_bush", "haunt_mushrooms", "haunt_page_leaf"], small, scale=(0.7, 1.1), keep_off=2.5, seed=seed + 2)


def rug(deck, lane, distance, length=5.0, color="C8446C"):
    """A shaggy rug across the lane. It swallows speed like sand, a place to wait for the next ghost, but lies
    flat, so that no ball takes off at its edge."""
    deck.patch(lane.stretch(distance - length / 2, distance + length / 2), "Sand", depth=0, look="fabric", color=color)
