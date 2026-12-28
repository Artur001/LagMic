"""Turns audio/out/*_index.json into src/client/Audio/Regions.luau, which tells the game where every sound is.

    python audio/make_sounds_module.py

Run it after every build of the sounds or the music. Needs nothing but Python.
"""

import json
from pathlib import Path

AUDIO = Path(__file__).resolve().parent
TARGET = AUDIO.parent / "src" / "client" / "Audio" / "Regions.luau"

HEAD = """--!strict
--[[
	Where every one of our own sounds lies inside the few files we upload, in seconds.
	Made by audio/make_sounds_module.py from audio/out/*_index.json. Do not edit.
]]

export type Region = {
	file: string,
	regions: { { number } }, -- one { start, end } per variation
	gain: number,
	loop: boolean,
	stereo: boolean,
}

local Regions = {}

-- stylua: ignore
Regions.sounds = {
"""


def number(value):
    return f"{value:g}" if value == round(value, 4) else f"{value:.5f}".rstrip("0")


def flag(value):
    return "true" if value else "false"


def main():
    sounds = json.loads((AUDIO / "out" / "sfx_index.json").read_text())["sounds"]
    music = json.loads((AUDIO / "out" / "music_index.json").read_text())
    lines = [HEAD.rstrip("\n")]
    for name, sound in sounds.items():
        regions = ", ".join("{ " + ", ".join(f"{t:.5f}".rstrip("0").rstrip(".") for t in r) + " }" for r in sound["regions"])
        lines.append(
            f'\t["{name}"] = {{ file = "{sound["file"]}", regions = {{ {regions} }}, gain = {number(sound["gain"])}, '
            f'loop = {flag(sound["loop"])}, stereo = {flag(sound["stereo"])} }},'
        )
    lines += ["} :: { [string]: Region }", "", "-- The part of a piece of music that repeats.", "-- stylua: ignore", "Regions.music = {"]
    for name, piece in music.items():
        lines.append(
            f'\t["{name}"] = {{ from = {piece["loopStart"]}, to = {piece["loopEnd"]}, '
            f'length = {piece["duration"]}, gain = {number(piece["gain"])} }},'
        )
    lines += ["} :: { [string]: { from: number, to: number, length: number, gain: number } }", "", "return Regions", ""]
    TARGET.write_text("\n".join(lines))
    print(f"{len(sounds)} sounds and {len(music)} pieces of music -> {TARGET.relative_to(AUDIO.parent)}")


if __name__ == "__main__":
    main()
