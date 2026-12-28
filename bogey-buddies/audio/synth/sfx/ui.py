"""Menus and match messages: small things made of wood, paper and felt, with thumb piano notes from the C major scale."""

import numpy as np

from ..dsp import count, curve, layer, noise, place, ring, room, rough_body, scuff, sparks, strike, times, unit
from ..registry import shot
from .ball import CUP_WALL, PLANK, RUBBER, TIN, impact, thump, tick
from .gadgets import LATCH, rush
from .instruments import glockenspiel, kalimba, marimba, note, pop, shimmer, strum, toy_piano, toy_trumpet
from .results import MOTIF, phrase

BUTTON = PLANK.pitched(1.7)
BLOCK = PLANK.pitched(1.25)
TOKEN = rough_body("token", 1800, 14500, 290, [(1800, -5), (3000, 0), (6000, -2), (14500, -13)], 24, 3)


def knock(generator, body, contact_ms=0.35, tick_db=-12.0, seconds=0.12):
    """A light finger on a small wooden part. No golf ball in it."""
    return layer((unit(strike(body.struck_at(generator, 2, 0.006), seconds, contact_ms)), 0, 0), (tick(generator, 2200), 0, tick_db))


def paper(generator, seconds, points, flutter=0.0, speckle=0.9):
    """A sheet that slides or flips. points is a curve of (seconds, Hz); flutter makes it flap that often a second."""
    sheet = rush(generator, seconds, points, 0.9, 0.35, 1.0, speckle)
    if flutter:
        t = times(len(sheet))
        sheet = sheet * (0.35 + 0.65 * np.abs(np.sin(np.pi * flutter * t)) ** 3)
    return unit(sheet)


@shot("ui_hover", loudness=-35, attack=(0, 12), centroid=(500, 3500), length=(0.02, 0.15))
def ui_hover(generator, take):
    return layer((knock(generator, BUTTON, 0.7, -30, 0.05), 0, 0), (scuff(generator, 0.03, 1200, 6000, 0.02), 0, -20))


@shot("ui_click", loudness=-25, attack=(0, 3), centroid=(600, 3000), length=(0.04, 0.25))
def ui_click(generator, take):
    return room(layer((knock(generator, BUTTON), 0, 0), (kalimba(generator, note("C6"), 0.12, 0.3), 0.002, -11)), -24, 0.08)


@shot("ui_back", loudness=-26, attack=(0, 40), centroid=(400, 2400), length=(0.05, 0.3))
def ui_back(generator, take):
    return room(
        layer((knock(generator, BUTTON.pitched(0.86)), 0, -5), (knock(generator, BUTTON.pitched(0.68), 0.5), 0.05, 0), (kalimba(generator, note("G5"), 0.14, 0.2), 0.05, -11)),
        -24,
        0.08,
    )


@shot("ui_open", loudness=-25, attack=(0, 200), centroid=(500, 3200), length=(0.2, 0.8))
def ui_open(generator, take):
    slide = paper(generator, 0.2, [(0, 1200), (0.2, 3400)])
    return room(
        layer((slide, 0, -7), (kalimba(generator, note("G5"), 0.35, 0.4), 0.05, -2), (kalimba(generator, note("C6"), 0.45, 0.4), 0.115, 0), (knock(generator, BUTTON), 0.0, -9)),
        -21,
        0.18,
    )


@shot("ui_close", loudness=-26, attack=(0, 200), centroid=(400, 2800), length=(0.15, 0.7))
def ui_close(generator, take):
    slide = paper(generator, 0.18, [(0, 3000), (0.18, 1000)])
    return room(
        layer((slide, 0, -7), (kalimba(generator, note("C6"), 0.25, 0.3), 0.02, -1), (kalimba(generator, note("G5"), 0.3, 0.3), 0.08, 0), (knock(generator, BUTTON.pitched(0.7), 0.5), 0.14, -4)),
        -21,
        0.15,
    )


@shot("ui_toggle_on", loudness=-25, attack=(0, 60), centroid=(700, 3000), length=(0.08, 0.5))
def ui_toggle_on(generator, take):
    return room(
        layer((knock(generator, BUTTON.pitched(0.9)), 0, -3), (knock(generator, BUTTON.pitched(1.2)), 0.045, -2), (kalimba(generator, note("E6"), 0.28, 0.4), 0.045, -2)),
        -22,
        0.12,
    )


@shot("ui_toggle_off", loudness=-25, attack=(0, 60), centroid=(500, 2400), length=(0.08, 0.5))
def ui_toggle_off(generator, take):
    return room(
        layer((knock(generator, BUTTON.pitched(1.1)), 0, -3), (knock(generator, BUTTON.pitched(0.78)), 0.045, -1), (kalimba(generator, note("A5"), 0.2, 0.2), 0.045, -4)),
        -22,
        0.12,
    )


@shot("ui_error", loudness=-23, attack=(0, 150), centroid=(200, 1300), length=(0.15, 0.6))
def ui_error(generator, take):
    def bonk(name):
        return layer((marimba(generator, note(name), 0.2, 0.7), 0, 0), (knock(generator, BLOCK.pitched(0.6), 0.8, -24), 0, -4))

    return room(layer((bonk("F4"), 0, 0), (bonk("E4"), 0.105, -1)), -22, 0.1)


def coin_ring(generator, size=1.0):
    """A brass token. Its overtones are packed as densely as in real coins: a few clean tones would beep instead."""
    disc = TOKEN.pitched(1 / size).struck_at(generator, 4, 0.006)
    return layer((unit(strike(disc, 0.35, 0.06)), 0, 0), (tick(generator, 4000, 0.004), 0, -9))


@shot("coin", loudness=-21, variations=3, attack=(0, 90), centroid=(2500, 6500), length=(0.15, 0.7))
def coin(generator, take):
    size = [1.0, 0.95, 1.05][take]
    second = [0.058, 0.05, 0.066][take]
    return room(
        layer(
            (coin_ring(generator, 0.95 * size), 0, -4),
            (coin_ring(generator, 1.05 * size), second, 0),
            (coin_ring(generator, size), 1.8 * second, -7),
            (coin_ring(generator, 0.93 * size), 2.4 * second, -11),
        ),
        -24,
        0.15,
        dark=8000,
    )


@shot("ui_buy", loudness=-20, attack=(0, 250), centroid=(700, 4200), length=(0.5, 1.3))
def ui_buy(generator, take):
    coins = layer(*[(coin_ring(generator, size), at, db) for size, at, db in ((1.1, 0, -4), (0.95, 0.05, -2), (1.02, 0.115, -5), (0.89, 0.15, -3))])
    drawer = layer((impact(generator, PLANK.pitched(0.8), 0.6, 0.2, -20, -14), 0, 0), (impact(generator, LATCH, 0.3, 0.1, -30, -12), 0.012, -5))
    return room(
        layer((drawer, 0, -4), (coins, 0.06, -7), (kalimba(generator, note("G5"), 0.4, 0.7), 0.1, -4), (kalimba(generator, note("C6"), 0.3, 0.7), 0.17, -2), (kalimba(generator, note("E6"), 0.7, 0.8), 0.24, 0)),
        -20,
        0.2,
    )


@shot("ui_equip", loudness=-22, attack=(0, 250), centroid=(700, 3800), length=(0.2, 0.7))
def ui_equip(generator, take):
    cloth = paper(generator, 0.16, [(0, 900), (0.08, 2200), (0.16, 1300)], speckle=0.6)
    snap = layer((knock(generator, CUP_WALL.pitched(0.9), 0.3, -8), 0, 0), (impact(generator, LATCH, 0.2, 0.08, -30, -8), 0.014, -6))
    return room(layer((cloth, 0, -5), (snap, 0.13, 0), (kalimba(generator, note("D6"), 0.35, 0.4), 0.135, -5)), -21, 0.15)


@shot("count_tick", loudness=-29, attack=(0, 2), centroid=(1000, 4500), length=(0.02, 0.15))
def count_tick(generator, take):
    return layer((knock(generator, BUTTON.pitched(1.5), 0.25, -10, 0.06), 0, 0), (kalimba(generator, note("G6"), 0.06, 0.4), 0, -9))


@shot("level_up", loudness=-17, attack=(0, 1500), centroid=(500, 2600), length=(1.2, 2.4))
def level_up(generator, take):
    beat = 0.1
    ladder = [(kalimba(generator, note(name), 0.5, 0.8), k * beat, -3 + 0.5 * k) for k, name in enumerate(("C5", "E5", "G5", "C6", "E6"))]
    end = 5.5 * beat
    return room(
        layer(
            *ladder,
            (kalimba(generator, note("G6"), 1.0, 0.9), end, 0),
            (toy_piano(generator, note("C6"), 0.9, 0.6), end, -6),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.5), 0, -8),
            (strum(generator, ["C4", "G4", "E5", "C6"], 1.2, 0.022, 0.8), end, -3),
            (shimmer(generator, ["G6", "C7", "E7", "G7"], 1.0, 0.055, 1.0), end + 0.05, -10),
            (thump(generator, 1.2, 4), end, -6),
        ),
        -18,
        0.4,
        1.5,
    )


@shot("vote", loudness=-21, attack=(0, 60), centroid=(300, 2400), length=(0.12, 0.6))
def vote(generator, take):
    stamp = layer((knock(generator, BLOCK.pitched(0.75), 0.6, -12), 0, 0), (thump(generator, 0.9, 1.5), 0, -4))
    return room(layer((stamp, 0, 0), (paper(generator, 0.09, [(0, 1500), (0.09, 2600)]), 0.0, -14), (kalimba(generator, note("G5"), 0.35, 0.5), 0.012, -5)), -21, 0.15)


@shot("notify", loudness=-21, attack=(0, 200), centroid=(600, 2800), length=(0.4, 1.1))
def notify(generator, take):
    return room(
        layer((kalimba(generator, note("G5"), 0.4, 0.6), 0, -2), (kalimba(generator, note("D6"), 0.7, 0.6), 0.1, 0), (glockenspiel(generator, note("D7"), 0.6), 0.1, -17)),
        -18,
        0.3,
    )


@shot("player_join", loudness=-21, attack=(0, 200), centroid=(400, 2000), length=(0.3, 0.9))
def player_join(generator, take):
    return room(
        layer((pop(generator, 330, 820, 0.09), 0, -2), (marimba(generator, note("G4"), 0.35, 0.6), 0.04, -2), (marimba(generator, note("C5"), 0.5, 0.7), 0.13, 0), (kalimba(generator, note("E5"), 0.45), 0.13, -7)),
        -20,
        0.2,
    )


@shot("player_leave", loudness=-23, attack=(0, 200), centroid=(250, 1600), length=(0.3, 0.9))
def player_leave(generator, take):
    return room(
        layer((marimba(generator, note("C5"), 0.35, 0.4), 0, -1), (marimba(generator, note("G4"), 0.5, 0.4), 0.1, 0), (pop(generator, 420, 240, 0.09, 0.0), 0.19, -6)), -20, 0.2
    )


@shot("invite", loudness=-19.5, attack=(0, 600), centroid=(600, 2800), length=(0.7, 1.7))
def invite(generator, take):
    def bell(name, seconds=0.6):
        return layer((toy_piano(generator, note(name), seconds, 0.5), 0, 0), (kalimba(generator, note(name), seconds, 0.6), 0, -3))

    return room(
        layer((bell("C6"), 0, -2), (bell("G5"), 0.13, -3), (bell("C6"), 0.26, -2), (bell("E6", 0.9), 0.39, 0), (glockenspiel(generator, note("E7"), 0.8), 0.39, -17)),
        -18,
        0.3,
    )


@shot("countdown", loudness=-20, attack=(0, 9), centroid=(400, 2200), length=(0.12, 0.6))
def countdown(generator, take):
    return room(
        layer((impact(generator, BLOCK, 0.4, 0.15, -20, -12), 0, 0), (marimba(generator, note("G4"), 0.4, 0.8), 0, -3), (kalimba(generator, note("G5"), 0.3, 0.6), 0, -5)), -20, 0.18
    )


@shot("countdown_go", loudness=-16.5, attack=(0, 120), centroid=(500, 2400), length=(0.6, 1.4))
def countdown_go(generator, take):
    n = count(0.42)
    toot = toy_trumpet(generator, note("C6"), 0.42, 0.65) * curve(n, (0, 1), (0.2, 0.9), (0.42, 0.2))
    return room(
        layer(
            (impact(generator, BLOCK, 0.4, 0.15, -20, -12), 0, -3),
            (unit(toot), 0, 0),
            (toy_trumpet(generator, note("G5"), 0.36, 0.5), 0, -7),
            (strum(generator, ["C4", "G4", "E5", "C6"], 0.9, 0.012, 0.8), 0, -3),
            (glockenspiel(generator, note("C7"), 0.8), 0, -13),
            (thump(generator, 1.2, 4), 0, -5),
        ),
        -19,
        0.25,
    )


@shot("clock_tick", loudness=-24, attack=(0, 2), centroid=(700, 3800), length=(0.04, 0.3))
def clock_tick(generator, take):
    return room(layer((knock(generator, BLOCK.pitched(1.25), 0.25, -8), 0, 0), (impact(generator, LATCH, 0.2, 0.08, -30, -14), 0.004, -9)), -20, 0.1)


@shot("time_up", loudness=-17.5, attack=(0, 900), centroid=(600, 3200), length=(0.8, 1.8))
def time_up(generator, take):
    bell = np.zeros(count(1.2))
    for k in range(9):  # a wind-up alarm clock that runs down
        place(bell, toy_piano(generator, note("G6") * 2 ** (0.003 * (k % 2)), 0.35, 0.8), 0.052 * k * (1 + 0.03 * k), -0.6 * k)
    clapper = ring(TIN.pitched(1.7), sparks(generator, count(0.45), 60.0, 0.4))
    return room(
        layer((unit(bell), 0, 0), (unit(clapper), 0, -15), (marimba(generator, note("G4"), 0.4, 0.7), 0.52, -2), (marimba(generator, note("C4"), 0.6, 0.7), 0.66, 0), (kalimba(generator, note("C5"), 0.5, 0.6), 0.66, -4)),
        -20,
        0.25,
    )


@shot("hole_start", loudness=-18, attack=(0, 900), centroid=(400, 2600), length=(1.0, 2.0))
def hole_start(generator, take):
    beat = 0.27
    air = rush(generator, 0.6, [(0, 400), (0.35, 1500), (0.6, 900)], 0.8, 0.5, 1.5)
    return room(
        layer(
            (air, 0, -13),
            (phrase(lambda f, _: kalimba(generator, f, 0.8, 0.6), MOTIF, beat), 0.1, 0),
            (strum(generator, ["C4", "G4", "C5", "E5"], 0.7), 0.1, -6),
            (strum(generator, ["C4", "G4", "D5", "G5"], 1.1, 0.03, 0.6), 0.1 + 2 * beat, -5),  # stays open: here we go
            (glockenspiel(generator, note("G6"), 0.9), 0.1 + 2 * beat, -14),
        ),
        -18,
        0.35,
        1.5,
    )


@shot("scorecard", loudness=-25, attack=(0, 250), centroid=(1200, 5500), length=(0.25, 0.8))
def scorecard(generator, take):
    flip = paper(generator, 0.24, [(0, 1600), (0.1, 3800), (0.24, 2200)], 26, 0.7)
    n = count(0.2)
    pencil = noise(generator, n, 1, 1800, 7500) * np.abs(np.sin(np.pi * 14 * times(n) ** 0.95)) ** 0.6 * curve(n, (0, 0), (0.02, 1), (0.16, 0.8), (0.2, 0))
    return room(layer((flip, 0, 0), (knock(generator, BUTTON.pitched(0.7), 0.8, -20), 0.17, -6), (unit(pencil), 0.27, -9)), -24, 0.1)


@shot("power_tick", loudness=-31, attack=(0, 2), centroid=(1200, 5500), length=(0.01, 0.12))
def power_tick(generator, take):
    return layer((knock(generator, CUP_WALL.pitched(1.25), 0.2, -7, 0.04), 0, 0), (unit(strike(RUBBER, 0.03, 0.8)), 0, -12))
