"""Builds the music of the game: audio/out/music_<name>.ogg and audio/out/music_index.json.

    python audio/build_music.py                 build all tracks (about 3 minutes)
    python audio/build_music.py clover cove     only these, the others stay as they are
    python audio/build_music.py --notes         only read the written notes for wrong harmony, no sound

Every file is measured again after packing. If a loop does not close, or a track is too loud, too big or out of tune with its own
chords, the build stops with a list. Needs Python 3.11+, numpy, scipy and ffmpeg with libvorbis. How to write music: synth/music/README.md
"""

import argparse
import importlib
import json
import os
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

os.environ.setdefault("OMP_NUM_THREADS", "1")  # before numpy is loaded; the tracks run side by side instead

import numpy as np

from synth.music import checks
from synth.music.mixing import true_peak
from synth.music.render import TARGET_LOUDNESS, render
from synth.music.tone import SAMPLE_RATE

OUT = Path(__file__).parent / "out"
TRACKS = ("clubhouse", "clover", "frost", "cove", "manor", "nebula", "podium")
QUALITY = 5
WORKERS = 2
PADDING = SAMPLE_RATE // 4  # the loop goes on for this long on both sides, so a loop point that is not exact cannot click
MAX_BYTES = 20_000_000
MAX_PEAK = -1.5  # dBTP
RUBS_ALLOWED = 6  # half-beat passing notes that touch a neighbour are fine now and then


def compose(name):
    return importlib.import_module(f"synth.music.tracks.{name}").compose()


def encode(sound, path):
    """Vorbis without a random stream id, so that the same music gives the same file."""
    raw = ["-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", "2", "-i", "-"]
    exact = ["-fflags", "+bitexact", "-flags:a", "+bitexact", "-map_metadata", "-1"]
    command = ["ffmpeg", "-v", "error", "-y", *raw, "-c:a", "libvorbis", "-q:a", str(QUALITY), *exact, str(path)]
    subprocess.run(command, input=sound.T.astype("<f4").tobytes(), check=True)


def decode(path):
    command = ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2", "-ar", str(SAMPLE_RATE), "-"]
    return np.frombuffer(subprocess.run(command, capture_output=True, check=True).stdout, "<f4").reshape(-1, 2).T.astype(np.float32)


def position_of_start(decoded, loop, expected):
    """Where the first samples of the loop are heard in the decoded file, near the expected place. They are heard twice: at the loop start
    and again right after the loop end."""
    reach = PADDING // 4
    piece = loop[:, : PADDING // 2].sum(axis=0)
    around = decoded[:, expected - reach : expected + reach + piece.size].sum(axis=0)
    size = around.size + piece.size
    match = np.fft.irfft(np.fft.rfft(around, size) * np.conj(np.fft.rfft(piece, size)), size)[: 2 * reach + 1]
    return expected - reach + int(np.argmax(match))


def seam_error(decoded, start, end):
    """How much the sound after the loop end differs from the sound after the loop start, in dB compared to the music. About -25 is what
    the encoder alone does; -99 means that both came out exactly the same."""
    span = PADDING // 2
    first, again = decoded[:, start : start + span], decoded[:, end : end + span]
    return 10 * np.log10(np.mean((first - again) ** 2) / np.mean(first**2) + 1e-10)


def problems_of(decoded, start, end, count, path):
    heard = checks.measure(decoded[:, start:end])
    peak = 20 * np.log10(true_peak(decoded).max())
    seam = seam_error(decoded, start, end)
    rules = [
        (abs(heard.loudness - TARGET_LOUDNESS) < 0.7, f"loudness is {heard.loudness:.1f} LUFS"),
        (peak < MAX_PEAK, f"peak is {peak:.1f} dBTP"),
        (0.2 <= heard.correlation <= 0.92, f"left and right correlate by {heard.correlation:.2f}"),
        (heard.seam < 1.5, f"the loop jumps by {heard.seam:.1f} usual steps"),
        (seam < -15, f"the sound after the loop end is not the sound after its start ({seam:.0f} dB)"),
        (start == PADDING, f"the encoder moved the sound by {start - PADDING} samples"),
        (end - start == count, f"the loop is {end - start - count} samples too long"),
        (path.stat().st_size < MAX_BYTES, "the file is too big"),
    ]
    line = f"{heard.loudness:.1f} LUFS, peak {peak:.1f} dBTP, left/right {heard.correlation:.2f}, seam {seam:.0f} dB, {path.stat().st_size / 1e6:.2f} MB"
    return line, [text for good, text in rules if not good]


def build(name):
    song = compose(name)
    loop = render(song).sound
    path = OUT / f"music_{name}.ogg"
    encode(np.pad(loop, ((0, 0), (PADDING, PADDING)), mode="wrap"), path)
    decoded = decode(path)
    start = position_of_start(decoded, loop, PADDING)
    end = position_of_start(decoded, loop, PADDING + song.samples)
    line, problems = problems_of(decoded, start, end, song.samples, path)
    entry = {
        "duration": round(decoded.shape[1] / SAMPLE_RATE, 6),
        "bpm": round(song.bpm, 3),
        "loopStart": round(start / SAMPLE_RATE, 6),
        "loopEnd": round(end / SAMPLE_RATE, 6),
        "barSeconds": round(song.bar_beats * 60 / song.bpm, 6),
        "gain": 1.0,
    }
    return name, entry, f"{song.seconds:.1f} s, {line}", problems


def written_problems(names):
    found = {}
    for name in names:
        problems = checks.harmony_problems(compose(name))
        if len(problems) > RUBS_ALLOWED:
            found[name] = problems
    return found


def write_index(entries):
    path = OUT / "music_index.json"
    index = json.loads(path.read_text()) if path.exists() else {}
    index.update({f"music_{name}": entry for name, entry in entries.items()})
    ordered = {f"music_{name}": index[f"music_{name}"] for name in TRACKS if f"music_{name}" in index}
    path.write_text(json.dumps(ordered, indent=2) + "\n")


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("tracks", nargs="*", metavar="track", help=", ".join(TRACKS))
    options.add_argument("--notes", action="store_true", help="only check the written notes")
    chosen = options.parse_args()
    names = chosen.tracks or TRACKS
    if unknown := set(names) - set(TRACKS):
        options.error(f"no such track: {', '.join(sorted(unknown))}")

    failures = written_problems(names)
    if not chosen.notes and not failures:
        OUT.mkdir(exist_ok=True)
        entries = {}
        with ProcessPoolExecutor(WORKERS) as pool:
            for name, entry, line, problems in pool.map(build, names):
                print(f"music_{name}: {line}", flush=True)
                entries[name] = entry
                if problems:
                    failures[name] = problems
        write_index(entries)
    for name, problems in failures.items():
        print(f"\n{name} needs work:", *problems, sep="\n  ")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
