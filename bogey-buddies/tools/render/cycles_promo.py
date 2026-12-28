"""The game's shop window: promo/icon.png (1024 x 1024) and promo/thumbnail_1...3.png (1920 x 1080).

    python tools/render/cycles_promo.py                       all four, about an hour with two threads
    python tools/render/cycles_promo.py thumbnail_2 --draft   one, small and rough, into build/render/

Needs a Python with bpy, numpy and Pillow. The places are the game's own holes; the balls are drawn bigger than in play, so
that one can see who they are on a phone.
"""

import argparse

import numpy as np
from cycles_covers import AFTERNOON
from cycles_stage import ROOT, Stage, shift
from cycles_toys import racer, shot, title


def thumbnail_1():
    """Clover Hills with the name of the game: everybody comes out of the mill at once, and one takes the cannon."""
    s = Stage(glow=4)
    away = {"number_sign_3", "apple_tree", "corner_barrow", "gallery_clover", "cloud_a", "cloud_c", "field_cabbage", "flour_sacks", "milk_churn"}
    s.hole("clover_3", time=0.42, without=away, furniture=False)
    s.sun((0.45, 0.85, 0.95), 5.0, "FFF0D0")
    s.painted_sky("sky_clover", 1.25, 1.0)
    view = s.camera((1.0, 5.2, 10.5), (-9.0, 3.9, -27), 46, focus=(1, 2, -3), blur=0.1)
    title(s, view @ shift((-7.9, 1.5, -25)), 3.05, hat="hat_crown")
    s.prop("cannon", (-7.9, -1.2, -4.0, 0, 262, 0), 1.2)
    muzzle, ball = np.array([-4.9, 3.3, -3.6]), (view @ [1.2, -0.9, -14.5, 1])[:3]
    shot(s, muzzle, ball, 0.74, size=2.2, seed=3, sag=0.35)
    racer(s, ball, (0.8, 0.2, 0.7), "ball_moon", "hat_pirate", scale=1.9, roll=0.1, lean=0.2)
    racer(s, (2.0, 0, -2.6), (-0.1, 0, 1), "ball_ladybird", "hat_propeller", scale=2.0, roll=0.15, lean=0.15)
    racer(s, (-1.4, 0, -4.8), (0.25, 0, 1), "ball_hedgehog", "hat_party", scale=2.0, roll=-0.1, lean=0.15)
    racer(s, (6.4, 0, -10), (-0.4, 0, 1), "ball_candy", "hat_duck", scale=2.0, roll=0.5, lean=0.1)
    racer(s, (1.8, 0, -11.5), (0, 0, 1), "ball_classic", "hat_beanie", tint="2F9BE0", scale=2.0, roll=0.4, lean=0.15)
    racer(s, (0.4, 0, -20.5), (0, 0, 1), "ball_melon", "hat_umbrella", scale=2.0, roll=0.4, lean=0.15)
    return s, {"saturation": 1.06, "contrast": 0.05}


def thumbnail_2():
    """Cannonball Cove: the whole broadside, straight at whoever is looking."""
    s = Stage(glow=4)
    hole = s.hole("cove_7", time=0.3, furniture=False)
    s.sea(hole)
    s.sun((-0.55, 0.7, -0.75), 5.0, "FFE3B0")
    s.painted_sky("sky_cove", 1.15, 0.95, bands=AFTERNOON)
    view = s.camera((-13, 6.0, -52), (1.2, 7.4, -24), 43, blur=0.08, focus=(-9, 6, -42))
    flights = (
        ((0, 5.4, -26.4), (-0.7, 0.65, 10), "ball_ladybird", "hat_pirate", 0.25),
        ((14, 5.4, -26.4), (-9.2, 3.6, 17), "ball_sock", "hat_propeller", 0.55),
        ((-14, 5.0, -27), (6.6, 1.2, 13), "ball_dragon", "hat_crown", -0.2),
    )
    for number, (muzzle, (x, y, distance), ball, hat, turn) in enumerate(flights):
        spot = (view @ [x, y, -distance, 1])[:3]
        shot(s, muzzle, spot - [0, -1, 0], 0.8, size=3.8, seed=number + 5, puffs=8, sag=1.2)
        racer(s, spot, view[:3, 2] + turn * view[:3, 0], ball, hat, scale=2.1, roll=0.0, lean=0.2, up=view[:3, 1] + turn * 0.7 * view[:3, 0])
    return s, {"saturation": 1.12, "contrast": 0.06}


def thumbnail_3():
    """Midnight Manor: the big ghost holds the last green in his hands and watches."""
    s = Stage(glow=3.0, lamps=1.5)
    s.hole("manor_9", time=0.3, flag=25)
    s.sun((0.3, 0.7, 0.9), 2.6, "D2D8FF", 5)
    s.painted_sky("sky_manor", 1.5, 1.15)
    s.softbox((-44, 34, -52), (-40, 15, -78), 8, 9, "FFD9A6")
    s.camera((-44, 31, -49), (-35.4, 22.2, -86), 49, blur=0.1, focus=(-40, 16, -76))
    racer(s, (-39.8, 15, -74.2), (-0.1, 0, 1), "ball_hedgehog", "hat_wizard", scale=2.9, roll=-0.1, lean=0.1)
    racer(s, (-35.0, 15, -75.4), (-0.3, 0, 1), "ball_ladybird", "hat_beanie", scale=2.9, roll=0.1, lean=0.1)
    racer(s, (-45.2, 15, -76.0), (0.2, 0, 1), "ball_classic", "hat_tophat", tint="FFCB3D", scale=2.9, roll=0.1, lean=0.1)
    racer(s, (-36.6, 15, -80.5), (-0.6, 0, 0.6), "ball_melon", "hat_party", scale=2.9, roll=0.3, lean=0.1)
    racer(s, (-31.4, 17.0, -77.4), (-1, 0.2, 0.5), "ball_candy", "hat_propeller", scale=2.9, roll=0.2, lean=0.15, up=(0.2, 1, 0))
    return s, {"bloom": 0.25, "exposure": 0.35, "contrast": 0.12}


def icon():
    """One friendly ball, the mill and the flag: more does not fit into 128 pixels."""
    s = Stage()
    s.hole("clover_3", time=0.5, without={"gallery_clover", "number_sign_3", "paper_sun", "cloud_a", "cloud_c", "flour_sacks", "milk_churn"}, furniture=False)
    s.sun((0.45, 0.85, 0.95), 5.0, "FFF0D0")
    s.painted_sky("sky_clover", 1.25, 1.0)
    s.camera((-1.1, 3.4, 9.2), (-1.9, 5.4, -27), 37, focus=(-0.6, 1.6, -4), blur=0.08)
    racer(s, (-1.3, 0, -3.0), (0.02, 0, 1), "ball_ladybird", "hat_propeller", scale=4.0, roll=0.08, lean=0.12)
    racer(s, (2.1, 0, -7.0), (-0.25, 0, 1), "ball_classic", "hat_crown", tint="2F9BE0", scale=2.7, roll=0.1, lean=0.1)
    s.prop("flag", (-3.2, 0, -8.5, 0, 172, 0), 1.0, tint="E4572E")
    return s, {"saturation": 1.08, "contrast": 0.05}


PICTURES = {"icon": icon, "thumbnail_1": thumbnail_1, "thumbnail_2": thumbnail_2, "thumbnail_3": thumbnail_3}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pictures", nargs="*", metavar="picture", help=", ".join(PICTURES))
    parser.add_argument("--draft", action="store_true")
    options = parser.parse_args()
    for name in options.pictures or PICTURES:
        stage, finish = PICTURES[name]()
        width, height = (1024, 1024) if name == "icon" else (1920, 1080)
        if options.draft:
            print(stage.render(ROOT / "build" / "render" / f"{name}.png", (width * 2 // 5, height * 2 // 5), 8, **finish), flush=True)
        else:
            print(stage.render(ROOT / "promo" / f"{name}.png", (width, height), 64, **finish), flush=True)


if __name__ == "__main__":
    main()
