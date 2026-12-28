# Music

The soundtrack is written as notes in Python and played by instruments that are calculated from scratch. There are no
samples and no borrowed melodies.

## The signature motif: "hop"

Five notes: **1 – 3 – 2 – 5 – 3** of the scale. In C that is C E D G E: a hop up, a small step back, a big hop, and a landing.
It is in every track, each time in another costume:

| Track | Where it plays | Key, tempo, form | How the motif sounds there |
| --- | --- | --- | --- |
| `music_clubhouse` | between matches | F major, 96, soft swing | even eighths on the vibraphone |
| `music_clover` | Clover course | G major, 112.5 | skipping (long, short, long, short) on the whistle |
| `music_frost` | Frost course | D major, 104 | climbing in the flute, later four times slower in the choir |
| `music_cove` | Cove course | D dorian, 6/8, 108 | shanty call on the accordion, the crew answers |
| `music_manor` | Manor course | C minor, 120, swing | half speed on the theremin |
| `music_nebula` | Nebula course | A major, 116 | 3-3-2 rhythm on the synth lead, long bells in the middle |
| `music_podium` | results | B flat major, 128 | brass fanfare |

## Files

| File | What it does |
| --- | --- |
| `tracks/*.py` | one track each: chords, melodies, who plays what. This is where music is changed |
| `notation.py` | the short text notation for melodies, chords and rhythms |
| `score.py` | `Song` and `Part` |
| `harmony.py` | chord names, smooth voice leading, ukulele and guitar fingerings |
| `arranging.py` | `chords`, `strum`, `broken`, `pad` and `bass` play along with the chords of the song |
| `instruments/` | plucked strings, struck bars, winds and brass, keys, strings and choir, synths, drums |
| `tone.py`, `mixing.py` | building blocks of sound; filters, the shared room, compressor, limiter, loudness |
| `render.py` | plays a song and mixes it |
| `checks.py` | finds wrong notes and measures the finished sound |

## Building

    python audio/build_music.py            all tracks
    python audio/build_music.py clover     one track
    python audio/build_music.py --notes    only check the harmony (a few seconds)

The same notes always give the same files. The build fails with a list if a loop does not close, if a track is too loud or
too big, or if its notes clash.

`audio/out/music_index.json` says for each file, in seconds: `duration`, `loopStart`, `loopEnd`, `barSeconds`, and also `bpm`
and `gain` (volume to play at; the tracks are equally loud, so it is 1).

## Playing it in Roblox

Each file has 0.25 s of its own end in front of the loop and 0.25 s of its own start behind it. Set `Looped = true` and
`LoopRegion = NumberRange.new(loopStart, loopEnd)`, start at `TimePosition = loopStart`, and fade in over about half a second.
To change tracks on the beat, wait until `(TimePosition - loopStart) % barSeconds` starts again.

## Changing a melody

```python
whistle.line(1, "g5:.75> b5:.25 a5:.75 d6:.25 b5:1.5 d6:.5 | d6:.75~ c6:.25 b5:.5 a5 g5:2")
```

`1` is the bar. `g5:.75` is a note with its length in beats; octave and length stay the same until they change. `r` is a rest,
`g4+b4` two notes at once. Marks after a note: `'` short, `>` accent, `?` very soft, `~` slides into the next note. `|` must
stand exactly on a bar line, otherwise the build says which bar is too long.

## Adding a track

1. Copy a file in `tracks/` and give it a new name. `compose()` returns the `Song`.
2. The tempo must give a whole number of samples; the error message says so if it does not.
3. `song.harmony(...)` first, then the melody, then everybody who listens to it (`avoid=(melody,)`), then drums.
4. `level` is how loud a player is alone, in LUFS. Good starting points: melody -20.5, second voice -26, bass -24, chords -28,
   pads -30, drums -30 (kick) to -44 (shaker). `song.loudness_shape` makes sections louder or softer.
5. Put the motif in, add the name to `TRACKS` in `build_music.py`, and run it with `--notes` first.

Things that keep it pleasant for hours: a melody that stays within about an octave and has one highest point, a middle part
in another key or without drums, and never two players on the same notes in the same range except on purpose.
