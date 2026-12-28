#!/usr/bin/env python3
"""
Builds all sound effects and ambiences: renders them, packs them into three OGG files and writes the index that
tells the game where each sound sits. Same input, same bytes. Afterwards everything is measured again on the
decoded files, and the build fails when a sound left its limits.

    python audio/build_sfx.py                                  build everything into audio/out
    python audio/build_sfx.py --wav DIR                        also write every sound as its own WAV
    python audio/build_sfx.py --only cup_drop,putt_* --sheet cup.png   just draw some sounds, build nothing

Needs Python 3.11+, numpy, scipy, Pillow (for --sheet) and ffmpeg with libvorbis.
"""

import argparse
import fnmatch
import json
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from scipy.io import wavfile

sys.path.insert(0, str(Path(__file__).resolve().parent))

from synth import ambience, measure, sfx  # noqa: E402, F401  (importing them fills SOUNDS)
from synth.dsp import SR, count, eq, fade, gain, level, limit, rng  # noqa: E402
from synth.registry import SOUNDS  # noqa: E402

OUT = Path(__file__).resolve().parent / "out"
WORKERS = 2

FILES = {"sfx_main": "shot", "sfx_loops": "loop", "ambience": "ambience"}
QUALITY = {"sfx_main": 6, "sfx_loops": 6, "ambience": 5}

GAP = 0.15  # silence between one-shots
LEAD, TAIL = 0.001, 0.005  # a region starts and ends this much outside the sound itself
PAD = 0.2  # a loop is stored with this much of itself before and after the loop region
CEILING = 0.84  # leaves room for what the encoder adds to peaks


def trimmed(sound):
    """Cuts silence off both ends: 60 dB below the peak in front, 66 dB below it (or inaudible) at the end."""
    heights = np.abs(sound) if sound.ndim == 1 else np.max(np.abs(sound), axis=1)
    top = heights.max()
    first = int(np.argmax(heights > top * gain(-60)))
    last = len(heights) - int(np.argmax(heights[::-1] > max(top * gain(-66), gain(-84))))
    return fade(sound[first:last], 0.0, min(0.02, (last - first) / SR / 4))


def finished(sound, take):
    """One variation at its final loudness, ready to be packed."""
    samples = sound.render(rng(sound.name, take), take)
    shot = sound.kind == "shot"
    loudness = measure.hit_loudness if shot else measure.loudness
    samples = eq(samples, "high", 28, wrap=not shot)
    if shot:
        samples = trimmed(samples / np.max(np.abs(samples)))
    for _ in range(4):
        samples = limit(samples * gain(sound.loudness - loudness(samples)), CEILING)
    return samples


def _task(job):
    name, take = job
    return finished(SOUNDS[name], take)


def render(names):
    """All variations of the named sounds: {name: [samples, ...]}."""
    jobs = [(name, take) for name in names for take in range(SOUNDS[name].variations)]
    with ProcessPoolExecutor(WORKERS) as pool:
        results = list(pool.map(_task, jobs, chunksize=1))
    takes = {name: [] for name in names}
    for (name, _), samples in zip(jobs, results):
        takes[name].append(samples)
    return takes


def wide(samples):
    return samples if samples.ndim == 2 else np.stack([samples, samples], 1)


def pack(takes, kind):
    """Lines the sounds up in one file. Returns the samples and, for each name, the start and length of its takes."""
    parts, spots, at = [], {}, 0

    def add(samples):
        nonlocal at
        parts.append(wide(samples))
        at += len(samples)

    add(np.zeros(count(0.05)))
    for name, versions in takes.items():
        spots[name] = []
        for samples in versions:
            pad = 0 if kind == "shot" else count(PAD)
            if pad:
                add(samples[-pad:])
            spots[name].append((at, len(samples)))
            add(samples)
            if pad:
                add(samples[:pad])
            add(np.zeros(count(GAP)))
    return np.concatenate(parts), spots


def encode(samples, path, quality):
    """Vorbis, with the encoder told to spend bits on sharp attacks (iblock) and no random stream id (bitexact)."""
    raw = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-"]
    codec = ["-c:a", "libvorbis", "-q:a", str(quality), "-iblock", "-15"]
    exact = ["-fflags", "+bitexact", "-flags:a", "+bitexact", "-map_metadata", "-1"]
    command = ["ffmpeg", "-v", "error", "-y", *raw, *codec, *exact, str(path)]
    subprocess.run(command, input=samples.astype("<f4").tobytes(), check=True)


def decode(path):
    command = ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"]
    raw = subprocess.run(command, capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)


def shift_between(original, decoded, start):
    """
    How many samples later than planned the sound appears in the decoded file. Looks 3 ms around: further away a
    steady hum would match itself one wave later.
    """
    reach = count(0.003)
    piece = wide(original)[: count(0.5)].sum(axis=1)
    around = decoded[start - reach : start + len(piece) + reach].sum(axis=1)
    return int(np.argmax(np.correlate(around, piece, "valid"))) - reach


def problems_of(sound, original, decoded, start):
    """Everything that is wrong with one packed sound, measured on the decoded file."""
    found = []
    piece = decoded[start : start + len(original)]
    values = {
        "attack": measure.attack_ms,
        "decay": measure.decay_ms,
        "centroid": measure.centroid,
        "crest": measure.crest,
        "length": lambda samples: len(samples) / SR,
    }
    for what, (low, high) in sound.limits.items():
        value = values[what](piece)
        if not low <= value <= high:
            found.append(f"{what} {value:.4g} is not within {low}..{high}")
    if measure.true_peak(piece) > -0.3:
        found.append(f"peak {measure.true_peak(piece):.1f} dB")
    if measure.offset(piece) > 0.01:
        found.append(f"constant offset {measure.offset(piece):.3f}")
    heard = measure.hit_loudness(piece) if sound.kind == "shot" else measure.loudness(piece)
    if abs(heard - sound.loudness) > 1:
        found.append(f"loudness {heard:.1f} instead of {sound.loudness}")
    if sound.kind == "shot":
        before, after = decoded[start - count(0.05) : start - count(0.012)], decoded[start + len(original) + count(0.012) :]
        for side, silence in ("before", before), ("after", after[: count(0.05)]):
            if np.max(np.abs(silence)) > max(gain(-45) * np.max(np.abs(piece)), gain(-80)):
                found.append(f"not silent {side} the sound")
    else:
        pad = count(PAD)
        around = decoded[start - pad : start + len(original) + pad]
        lead, body, tail = around[:pad], around[pad:-pad], around[-pad:]
        for side, copy, source in ("start", lead, body[-pad:]), ("end", tail, body[:pad]):
            # The encoder adds noise of its own to noisy loops, about 12 dB below them. Audio that is not the same
            # audio would end up 3 dB above instead.
            if level(copy - source) > level(source) * gain(-9):
                found.append(f"padding at the {side} does not match the loop")
        if measure.seam(piece) > 1:
            found.append(f"audible seam ({measure.seam(piece):.2f})")
    return found


def variation_problems(versions):
    """Variations have to differ audibly, or the ear hears a repeat, but still sound like the same object."""
    pairs = [(a, b) for i, a in enumerate(versions) for b in versions[:i]]
    closest = min((measure.difference(a, b) for a, b in pairs), default=99)
    colours = [measure.centroid(samples) for samples in versions]
    found = []
    if closest < 2:
        found.append(f"two variations are nearly the same ({closest:.1f} dB apart)")
    if max(colours) > 2.2 * min(colours):
        found.append(f"variations are too far apart ({min(colours):.0f} to {max(colours):.0f} Hz)")
    return found


def build(wav_folder):
    index = {"files": {}, "sounds": {}}
    problems = []
    OUT.mkdir(exist_ok=True)
    for file_name, kind in FILES.items():
        takes = render([name for name, sound in SOUNDS.items() if sound.kind == kind])
        samples, spots = pack(takes, kind)
        path = OUT / f"{file_name}.ogg"
        encode(samples, path, QUALITY[file_name])
        decoded = decode(path)
        index["files"][file_name] = {"duration": round(len(decoded) / SR, 4)}
        for name, versions in takes.items():
            sound = SOUNDS[name]
            problems += [f"{name}: {text}" for text in variation_problems(versions)]
            regions = []
            for take, (start, length) in enumerate(spots[name]):
                original = versions[take]
                shift = shift_between(original, decoded, start)
                if abs(shift) > count(0.002):
                    problems.append(f"{name} {take + 1}: moved by {shift} samples")
                start += shift
                problems += [f"{name} {take + 1}: {text}" for text in problems_of(sound, original, decoded, start)]
                lead, tail = (count(LEAD), count(TAIL)) if kind == "shot" else (0, 0)
                regions.append([round((start - lead) / SR, 5), round((start + length + tail) / SR, 5)])
                if wav_folder:
                    write_wav(wav_folder / f"{name}{f'_{take + 1}' if len(versions) > 1 else ''}.wav", original)
            index["sounds"][name] = {
                "file": file_name,
                "regions": regions,
                "gain": 1.0,
                "loop": kind != "shot",
                "stereo": versions[0].ndim == 2,
            }
        size = path.stat().st_size / 1e6
        print(f"{path.name}: {len(takes)} sounds, {len(decoded) / SR:.1f} s, {size:.2f} MB")
        if len(decoded) / SR >= 420 or size >= 20:
            problems.append(f"{path.name} is too long or too big to upload")
    (OUT / "sfx_index.json").write_text(json.dumps(index, indent="\t") + "\n")
    return problems


def write_wav(path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    wavfile.write(path, SR, np.round(samples * 32767).astype(np.int16))


def chosen(patterns):
    return [name for name in SOUNDS if any(fnmatch.fnmatch(name, pattern) for pattern in patterns.split(","))]


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--wav", type=Path, metavar="DIR", help="also write every sound as its own WAV")
    options.add_argument("--only", metavar="NAMES", help="comma separated names, * allowed; builds no OGG")
    options.add_argument("--sheet", type=Path, metavar="PNG", help="draw waveforms and spectrograms (with --only)")
    chose = options.parse_args()
    if not chose.only:
        problems = build(chose.wav)
        print("\n".join(problems) if problems else "every sound is within its limits")
        return 1 if problems else 0
    tiles = []
    for name, versions in render(chosen(chose.only)).items():
        for take, samples in enumerate(versions, 1):
            tiles.append((f"{name} {take}", samples))
            if chose.wav:
                write_wav(chose.wav / f"{name}_{take}.wav", samples)
    if chose.sheet:
        from synth import sheet

        sheet.draw(chose.sheet, tiles)
    return 0


if __name__ == "__main__":
    sys.exit(main())
