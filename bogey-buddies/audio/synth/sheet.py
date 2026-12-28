"""Draws waveform and spectrogram of many sounds into one PNG, so that they can be judged by eye."""

import numpy as np
from PIL import Image, ImageDraw
from scipy import signal

from . import measure
from .dsp import SR

TILE_W, WAVE_H, SPEC_H, TEXT_H, GAP = 300, 46, 170, 26, 8
LOW, HIGH, RANGE_DB = 50.0, 20000.0, 75.0
MARKS = (100, 300, 1000, 3000, 10000)


def _colour(value):
    """0..1 to a dark blue - orange - white scale."""
    stops = np.array([[8, 10, 30], [60, 30, 110], [190, 60, 90], [250, 160, 60], [255, 250, 220]], float)
    x = np.clip(value, 0, 1) * (len(stops) - 1)
    low = np.minimum(x.astype(int), len(stops) - 2)
    part = (x - low)[..., None]
    return (stops[low] * (1 - part) + stops[low + 1] * part).astype(np.uint8)


def _spectrogram(mono):
    n = 512 if len(mono) < SR * 0.4 else 2048
    hop = max(len(mono) // (TILE_W * 2), 16)
    padded = np.concatenate([np.zeros(n // 2), mono, np.zeros(n)])
    f, _, cells = signal.stft(padded, SR, nperseg=n, noverlap=n - hop, nfft=4096, boundary=None, padded=False)
    db = 20 * np.log10(np.abs(cells) + 1e-9)
    db -= db.max()
    rows = np.geomspace(HIGH, LOW, SPEC_H)
    columns = np.linspace(0, min(len(mono) / hop, db.shape[1] - 1), TILE_W)
    picked = db[np.searchsorted(f, rows).clip(0, len(f) - 1)][:, columns.astype(int)]
    return _colour(1 + picked / RANGE_DB)


def _tile(title, sound):
    mono = sound if sound.ndim == 1 else sound.mean(axis=1)
    tile = np.full((TEXT_H + WAVE_H + SPEC_H, TILE_W, 3), 24, np.uint8)
    edges = np.linspace(0, len(mono), TILE_W + 1).astype(int)
    peak = np.max(np.abs(mono)) + 1e-9
    middle = TEXT_H + WAVE_H // 2
    for x in range(TILE_W):
        part = mono[edges[x] : max(edges[x + 1], edges[x] + 1)] / peak * (WAVE_H / 2 - 1)
        tile[int(middle - part.max()) : int(middle - part.min()) + 1, x] = (120, 200, 255)
    tile[TEXT_H + WAVE_H :] = _spectrogram(mono)
    image = Image.fromarray(tile)
    draw = ImageDraw.Draw(image)
    draw.text((2, 0), f"{title}  {len(mono) / SR * 1000:.0f} ms", fill=(255, 255, 255))
    text = (
        f"{measure.hit_loudness(sound):.0f} dB  a{measure.attack_ms(sound):.1f}  d{measure.decay_ms(sound):.0f}  "
        f"c{measure.centroid(sound):.0f}  cr{measure.crest(sound):.0f}"
    )
    draw.text((2, 12), text, fill=(180, 180, 180))
    for mark in MARKS:
        y = TEXT_H + WAVE_H + int(np.log(HIGH / mark) / np.log(HIGH / LOW) * SPEC_H)
        draw.line([(0, y), (4, y)], fill=(255, 255, 255))
        draw.text((6, y - 6), f"{mark // 1000}k" if mark >= 1000 else str(mark), fill=(200, 200, 200))
    return image


def draw(path, sounds, columns=5):
    """sounds is a list of (title, samples)."""
    rows = -(-len(sounds) // columns)
    height = TEXT_H + WAVE_H + SPEC_H + GAP
    page = Image.new("RGB", (columns * (TILE_W + GAP), rows * height), (50, 50, 50))
    for i, (title, sound) in enumerate(sounds):
        page.paste(_tile(title, sound), (i % columns * (TILE_W + GAP), i // columns * height))
    page.save(path)
