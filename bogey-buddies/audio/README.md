# Audio

All sounds of the game are calculated from scratch by the Python code in this folder. There are no recordings.

| Path | What it is |
| --- | --- |
| `build_sfx.py` | builds the sound effects and ambiences |
| `synth/dsp.py` | the tool box: tones, noise, filters, struck objects, rooms |
| `synth/sfx/` | one function per sound effect, grouped by topic |
| `synth/ambience/` | background sound of the places |
| `synth/music/`, `build_music.py` | the music, see `synth/music/README.md` |
| `out/` | the finished files that get uploaded |

## Building

You need Python 3.11 or newer with numpy, scipy and Pillow, and ffmpeg.

    python audio/build_sfx.py                                       build everything (2 to 3 minutes)
    python audio/build_sfx.py --wav DIR                             also write every sound as its own WAV
    python audio/build_sfx.py --only 'cup_*,coin' --sheet cup.png   only draw some sounds, build nothing

After a build run `python audio/make_sounds_module.py`: it writes `src/client/Audio/Regions.luau`, which tells the game where in
the files every sound is. The sound tests fail when the two do not fit together.

The same code always gives the same files, byte for byte. The build measures every sound again after packing and
fails with a list if one is too loud, too long, clipped, misplaced or no longer sounds as described.

## What is in `out/`

- `sfx_main.ogg`: all one-shots, one after the other with 0.15 s of silence in between.
- `sfx_loops.ogg`: all loops. Each has 0.2 s of its own end in front of it and 0.2 s of its own start behind it.
- `ambience.ogg`: the ambiences, packed the same way.
- `sfx_index.json`: where each sound is. Times are in seconds.

```json
{
  "files": { "sfx_main": { "duration": 110.3 } },
  "sounds": {
    "putt_soft": { "file": "sfx_main", "regions": [[0.05, 0.16], [0.31, 0.43]], "gain": 1.0, "loop": false, "stereo": false }
  }
}
```

`regions` has one `[start, end]` per variation: pick one at random, but not the same one twice in a row. `gain` is
the volume to play at. It is 1 for all sounds, because their loudness is already balanced in the files; change it
there if something turns out too loud in the game.

## Playing them in Roblox

- One-shots: `PlaybackRegionsEnabled = true` and `PlaybackRegion = NumberRange.new(start, end)`.
- Loops: `Looped = true`, `LoopRegion = NumberRange.new(start, end)`, and a `PlaybackRegion` that is 0.15 s longer on
  both sides. The padding is the same audio, so a loop point that is not exact cannot click.
- Sounds with `stereo: true` are for the whole screen. Put them in `SoundService`, not on a part in the world.
- Rolling loops are made at medium speed. Volume from 0 to 1 and `PlaybackSpeed` from about 0.7 to 1.5 cover slow to
  fast. `charge` gets its tension the same way, by raising `PlaybackSpeed`.
- A little random `PlaybackSpeed` (0.96 to 1.04) on ball hits hides repeats even better.
- `cannon_load` and `cannon_fuse` start together; the fuse is as long as the cannon holds the ball (0.65 s).
- `fall_out` and `sizzle` fit into the 0.7 s before the ball comes back with `respawn`.

## Adding a sound

Write a function in the fitting file of `synth/sfx/`:

```python
@shot("door_bell", loudness=-20, variations=2, attack=(0, 5), length=(0.3, 1.0))
def door_bell(generator, take):
    return room(layer((kalimba(generator, note("E6"), 0.4), 0, 0), (kalimba(generator, note("C6"), 0.6), 0.2, -1)))
```

- `generator` is the only allowed source of chance; `take` is the number of the variation.
- Return the samples at any level. `loudness` sets the level: hard hits are around -16, normal effects -20, menu clicks
  -25, loops -25 to -28, ambiences -30.
- The other limits are optional and checked by the build: `attack` and `decay` in milliseconds, `centroid` in Hz (how
  bright it is), `crest` in dB (how spiky), `length` in seconds.
- `@loop` and `@ambience` work the same way, but the end has to run into the start. Use `noise`, `wobble` and `cloud`
  with `wrap=True`, whole numbers of tone cycles, and `place(..., wrap=True)`.
- Look at the result with `--only door_bell --sheet bell.png`.

What makes things sound real here: many irregular overtones instead of a few clean ones (`rough_body`), a short click
at the moment of contact (`crack`, `tick`), variations that hit the same object in another spot (`struck_at`), and a
bit of room. A sound that only lives below 300 Hz cannot be heard on a phone.
