"""Covers of the five courses for the vote cards: assets/images/cover_<course>.png, 640 x 400.

    python tools/render/cycles_covers.py                    all five, about five minutes each
    python tools/render/cycles_covers.py cove --draft       one, quick and rough, into build/render/

Needs a Python with bpy, numpy and Pillow. A cover shows one big thing that can still be recognised 200 pixels wide.
"""

import argparse

import numpy as np
from cycles_stage import ASSETS, ROOT, Stage
from cycles_toys import racer, snowfall

SIZE = (640, 400)
DAY = [(-1, "8FB7C9"), (0, "F2FAFF"), (0.12, "B4E2FF"), (0.5, "5DB2F2"), (1, "2F86DC")]
AFTERNOON = [(-1, "7FC4CC"), (0, "FFF1D9"), (0.1, "D5EEF4"), (0.4, "6FC3EE"), (1, "2F86D0")]
DUSK = [(-1, "8FA2DC"), (-0.42, "F2B8C4"), (-0.24, "C79AD0"), (0.0, "7A7FD0"), (0.4, "4A62BC"), (1, "2E479C")]


def clover():
    """The Clockwork Cow: straight into her mouth."""
    s = Stage()
    s.hole("clover_9", time=0.3)
    racer(s, (0.6, 4.02, -33.5), (-0.1, 0.05, -1), "ball_melon", "hat_propeller", scale=2.0, roll=0.8)
    s.sun((0.55, 0.9, 0.75), 5.0, "FFF0D0")
    s.sky(DAY, 1.15)
    s.camera((9.4, 13.2, -15.5), (-2.6, 10.6, -44), 43, focus=(0, 10, -36), blur=0.4)
    return s, {"saturation": 1.06, "contrast": 0.05}


def frost():
    """The Snow Globe on a winter evening, with the village inside."""
    s = Stage(glow=4, lamps=1.4)
    # Chimneys and hats that the edge of the picture would cut off
    s.hole("frost_6", without=("snowman_wave", "cottage_a", "cottage_c"))
    racer(s, (0.5, 0.55, -11.8), (0.35, 0, 1), "ball_candy", "hat_beanie", scale=2.0, roll=0.1)
    snowfall(s, (0, 9, -31), 13, 170, seed=4, size=0.36)
    s.sun((-0.75, 0.42, 0.7), 3.6, "FFCB9A", 4)
    s.sky(DUSK, 1.25)
    s.lamp((0, 13, -31), {"color": "FFD9A0", "brightness": 1, "range": 40})
    s.camera((21, 21, 13), (0.5, 8.6, -31), 40, focus=(0, 6, -24), blur=0.25)
    return s, {"bloom": 0.3, "saturation": 1.1, "exposure": 0.05, "contrast": 0.1}


def cove():
    """The Sock Kraken holds the lane in his arms."""
    s = Stage()
    # Without the cannon at the start, which the edge of the picture would cut in half
    hole = s.hole("cove_9", time=0.3, change=lambda prop: None if prop["prop"] == "cannon_high" and prop["at"][2] > -20 else prop)
    s.sea(hole)
    racer(s, (16.2, 1.95, -28.2), (-0.7, 0, 1), "ball_dragon", "hat_pirate", scale=2.0, roll=0.2)
    s.sun((0.65, 0.75, 0.8), 4.8, "FFE3B0")
    s.sky(AFTERNOON, 1.15)
    s.camera((9, 14.5, -2), (4.7, 7.9, -31), 43, focus=(1, 8, -26), blur=0.12)
    return s, {"saturation": 1.12, "contrast": 0.06}


def manor():
    """Pumpkin Belly, lit from the inside."""
    s = Stage(glow=3.5, lamps=1.3)
    s.hole("manor_6", without=("haunt_ghost_boo",), flag=20)
    racer(s, (1.2, 0.02, -14.5), (-0.3, 0, 1), "ball_moon", "hat_wizard", scale=2.0, roll=0.0)
    s.sun((-0.5, 0.8, 0.7), 1.7, "C2CCFF", 5)
    s.painted_sky("sky_manor", 1.5, 1.1)
    s.softbox((0, 22, -30), (0, 0, -32), 10, 9, "FFC27A")
    s.camera((-5, 12.5, 14), (0, 9.4, -34), 43, focus=(0, 6, -24), blur=0.15)
    return s, {"bloom": 0.25, "exposure": 0.35, "contrast": 0.12}


def nebula():
    """Loop the Loop."""
    s = Stage(glow=1.9, lamps=1.0)
    s.hole("nebula_3", time=0.3)
    racer(s, (3.0, 0.05, -16.5), (0, 0, -1), "ball_tin", "hat_antenna", scale=2.0, roll=0.6)
    # Another one on its way up the far side of the loop, 68 degrees after the lowest point
    onwards, inwards = np.array([0, 0.927, -0.375]), np.array([0, 0.375, 0.927])
    racer(s, np.array([3.6, 7.15, -26]) - inwards * 7, onwards, "ball_candy", "hat_party", scale=2.0, up=inwards)
    s.sun((-0.6, 0.8, 0.8), 2.4, "D8D8FF", 5)
    s.painted_sky("sky_nebula", 1.6, 1.0)
    s.camera((-13.5, 9.5, -0.5), (3.2, 8.8, -28), 46, focus=(2, 8, -24), blur=0.2)
    return s, {"bloom": 0.3, "exposure": 0.2}


COVERS = {"clover": clover, "frost": frost, "cove": cove, "manor": manor, "nebula": nebula}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("courses", nargs="*", metavar="course", help=", ".join(COVERS))
    parser.add_argument("--draft", action="store_true")
    options = parser.parse_args()
    for name in options.courses or COVERS:
        stage, finish = COVERS[name]()
        folder = ROOT / "build" / "render" if options.draft else ASSETS / "images"
        print(stage.render(folder / f"cover_{name}.png", SIZE, 8 if options.draft else 160, **finish), flush=True)


if __name__ == "__main__":
    main()
