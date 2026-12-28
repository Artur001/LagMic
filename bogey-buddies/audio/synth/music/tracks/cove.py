"""Cove: bathtub pirates in the late afternoon. D dorian, 6/8, accordion calls and the crew answers with the motif.

A  (1-16)   accordion call, crew answer, twice; then the tune climbs and comes home
A' (17-32)  the same with a whistle on top, claps and a fuller crew
B  (33-48)  open sea in F major: whistle and strings, long notes over a rolling harp
C  (49-64)  deck dance: a fast jig on the whistle over stomps and claps, the crew shouts the motif between
A" (65-80)  everybody at once, last bar throws the rope back to the start
Bars have two beats (dotted quarters), written lengths count eighths.
"""

from ..arranging import bass, broken, chords, pad
from ..instruments.drums import Drum, frame_drum, hand_clap, hand_drum, shaker, soft_crash, stomp, tambourine, woodblock
from ..instruments.ensembles import CHOIR_AH, SOFT_STRINGS
from ..instruments.keys import ACCORDION
from ..instruments.plucked import BASS_BODY, GUITAR, GUITAR_BODY, HARP, HARP_BODY, UPRIGHT_BASS
from ..instruments.voices import LOW_BRASS, WHISTLE
from ..score import SAMPLE_RATE, Song

F = 5  # D dorian shares most of its notes with F and C major
EIGHTH = 1 / 3


def compose() -> Song:
    song = Song("cove", bpm=60 * SAMPLE_RATE / 26640, bars=80, bar_beats=2)  # 108.1 dotted quarters per minute
    verse = "Dm | G Dm | Dm Am | Dm | Dm | F C | F C | F | Bb F | Gm C | F Dm | A7 | Dm | G Dm | Bb C | Dm"
    song.harmony(1, verse)
    song.harmony(17, verse)
    song.harmony(33, "F | C/E | Dm | Bb | F/A | Bb | Gm7 | C7 | F | C/E | Dm | Bb | Bb | C/Bb | Asus4 | A7")
    song.harmony(49, "Dm | Dm C | Dm Am | Dm | F | F C | Dm | Am Dm | Dm | Dm C | Dm Am | Dm | Bb | C | Dm Am | Dm")
    song.harmony(65, verse)

    def eighths(part, bar, text, **options):
        part.line(bar, text, unit=EIGHTH, **options)

    squeeze = song.part("accordion", ACCORDION, "lead", level=-21, pan=-0.08, room=0.24, timing_ms=7, eq=(("lowcut", 200), ("high", 3500, -3)))
    first_call = "a4:2> d5:1 f5:2 e5:1 | d5:2 c5:1 a4:3 | r:6 | r:6 "
    second_call = "a4:2> d5:1 f5:2 g5:1 | a5:2 g5:1 e5:3 | r:6 | r:6 "
    climb = "d6:2> c6:1 a5:2 c6:1 | bb5:2 a5:1 g5:3 | a5:2 g5:1 f5:2 d5:1 | e5:2 f5:1 e5:3 "
    home = "a4:2> d5:1 f5:2 e5:1 | d5:2 c5:1 a4:3 | bb4:2 d5:1 c5:2 e5:1 | d5:3 r:3 "
    for start, force in ((1, 0.74), (17, 0.78), (65, 0.82)):
        eighths(squeeze, start, f"{first_call} | {second_call} | {climb} | {home}", velocity=force)

    crew = "d4:2 f4:1 e4:2 a4:1 | f4:3 r:3 "
    crew_high = "f4:2 a4:1 g4:2 c5:1 | a4:3 r:3 "
    brass = song.part("low brass", LOW_BRASS, "counter", level=-24.5, pan=0.2, room=0.32, timing_ms=9, eq=(("lowcut", 110),))
    choir = song.part("crew", CHOIR_AH, "counter", level=-24.5, pan=0.1, room=0.42, timing_ms=12, eq=(("lowcut", 160),))
    for start, force in ((3, 0.75), (19, 0.82), (67, 0.86)):
        for part in (brass, choir):
            eighths(part, start, crew, velocity=force)
            eighths(part, start + 4, crew_high, velocity=force)
    for start in (15, 31, 79):
        eighths(brass, start, "d4:2 f4:1 e4:2 g4:1 | f4:2' a4:1' d4:3' ", velocity=0.8)
        eighths(choir, start + 1, "f4:2' a4:1' d4:3' ", velocity=0.8)
    for start in (50, 54, 58, 62):
        eighths(brass, start, "r:3 r:2 a3:1 " if start != 62 else "r:6 ", velocity=0.7)
    for start in (51, 59):
        eighths(brass, start, "d4:2 f4:1 e4:2 a4:1 | f4:3 r:3 ", velocity=0.85)
        eighths(choir, start, "d4:2 f4:1 e4:2 a4:1 | f4:3 r:3 ", velocity=0.85)

    whistle = song.part("whistle", WHISTLE, "lead", level=-21, pan=0.16, room=0.32, timing_ms=7)
    eighths(whistle, 33, """
        c5:3 f5:2 g5:1 | g5:3~ e5:2 c5:1 | f5:2 a5:1 d6:2~ c6:1 | bb5:3~ f5:3 | a5:3 c6:2~ bb5:1 | bb5:2~ a5:1 f5:2 d5:1 | g5:2 bb5:1 a5:2 g5:1 | g5:3 r:2 c5:1 |
        c5:3 f5:2 g5:1 | g5:3~ e5:2 c5:1 | f5:2 a5:1 d6:2~ e6:1 | f6:3~ d6:3 | d6:2~ c6:1 a5:2 bb5:1 | c6:2~ bb5:1 g5:2 e5:1 | d5:2 e5:1 a5:3 | c#5:2 e5:1 a5:2 r:1 """, velocity=0.76)
    jig = """
        d5:1> a5 f5 d5 e5 f5 | g5 f5 e5 c5:2 d5:1 | r:6 | r:6 | a5:1> c6 a5 f5 g5 a5 | c6 a5 f5 g5 e5 c5 | d5 e5 f5 a5 g5 f5 | e5 c5 a4 d5:2' r:1 |
        d5:1> a5 f5 d5 e5 f5 | g5 f5 e5 c5:2 d5:1 | r:6 | r:6 | d6:1> bb5 f5 bb5 d6 bb5 | c6 g5 e5 g5 c6 e6 | f6 d6 a5 e6 c6 a5 | d6:3 r:3 """
    eighths(whistle, 49, jig, velocity=0.72)
    descant = song.part("whistle descant", WHISTLE, "counter", level=-26, pan=0.35, room=0.36, timing_ms=8)
    for start in (17, 65):
        eighths(descant, start, """
            r:6 | r:3 r:2 a5:1 | d6:2 r:1 c6:2 e6:1 | d6:3 a5:2 r:1 | r:6 | r:3 c6:2 e6:1 | f6:2 r:1 e6:2 g6:1 | f6:3 c6:3 |
            bb5:2 a5:1 f5:2 a5:1 | g5:2 f5:1 e5:3 | f5:2 e5:1 d5:2 a4:1 | c#5:2 d5:1 c#5:3 | r:6 | r:3 f5:2 a5:1 | d6:2 f6:1 e6:2 g6:1 | f6:2' e6:1' d6:3' """, velocity=0.6)

    tune = (squeeze, whistle, descant, brass)
    strums = song.part("guitar", GUITAR, "chords", level=-28, pan=0.5, room=0.18, timing_ms=6, eq=GUITAR_BODY + (("peak", 2200, 4, 0.8),))
    for start in (1, 17, 49, 65):
        chords(strums, start, 16, "8.57.5", 53, 69, step=EIGHTH, length=0.28, avoid=tune)

    waves = song.part("harp", HARP, "chords", level=-26.5, pan=-0.35, room=0.3, timing_ms=6, eq=HARP_BODY + (("peak", 1500, 4, 0.7),))
    broken(waves, 33, 16, "024542", 48, 74, voices=6, step=EIGHTH, length=1.2, velocity=0.7, avoid=tune)

    wind = song.part("strings", SOFT_STRINGS, "pad", level=-29.5, pan=0.05, room=0.35, eq=(("lowcut", 160), ("high", 4500, -4)))
    pad(wind, 33, 16, 52, 71, velocity=0.65, avoid=(*tune, waves))
    pad(wind, 65, 16, 55, 71, voices=3, velocity=0.5, avoid=tune)

    low = song.part("bass", UPRIGHT_BASS, "bass", level=-24.5, room=0.08, timing_ms=6, eq=BASS_BODY)
    swagger = "R:0.6667 5:0.3333 R:0.6667 a:0.3333"
    for start in (1, 17, 65):
        bass(low, start, 15, swagger, F, low=29, velocity=0.74)
        eighths(low, start + 15, "d3:2 a2:1 d2:2 a2:1 " if start < 65 else "d3:2 a2:1 g2:2 e2:1 ", velocity=0.76)
    bass(low, 33, 16, "R:1.6667 a:0.3333", F, low=29, velocity=0.66)
    bass(low, 49, 16, "R:0.6667 R:0.3333 5:0.6667 a:0.3333", F, low=29, velocity=0.74)

    big = song.part("frame drum", Drum(frame_drum), "drums", level=-29.5, room=0.18, timing_ms=6)
    for start in (1, 17, 65):
        big.hits(start, "9..5.3", bars=16, step=EIGHTH)
    big.hits(33, "6.....", bars=16, step=EIGHTH)
    hands = song.part("hand drum", Drum(hand_drum), "drums", level=-31, pan=-0.3, room=0.22, timing_ms=6)
    for bar in [*range(1, 16), *range(17, 32), *range(65, 80)]:
        eighths(hands, bar, "a2:1? r e3:1 a2:1 e3:1? e3:1 ", velocity=0.7)
    for bar in range(33, 48, 2):
        eighths(hands, bar, "r:3 a2:2 e3:1 | r:2 e3:1 a2:2 r:1 ", velocity=0.45)
    for bar in (16, 32, 48, 80):
        eighths(hands, bar, "a2:1 e3 e3 a3:.5 a3 e3:1 a2 ", velocity=0.85)
    for bar in range(49, 65):
        eighths(hands, bar, "a2:1 e3:.5? e3:.5? e3:1 a2:1 e3:1 a3:1 ", velocity=0.75)
    boots = song.part("boots", Drum(stomp), "drums", level=-29.5, room=0.2, timing_ms=8)
    boots.hits(49, "9..9..", bars=16, step=EIGHTH).hits(17, "...8..", bars=16, step=EIGHTH).hits(65, "9..8..", bars=16, step=EIGHTH)
    claps = song.part("claps", Drum(hand_clap), "drums", level=-34, room=0.5, timing_ms=6, eq=(("high", 4500, -4),))
    claps.hits(17, "...7..", bars=16, step=EIGHTH).hits(49, "..8..8", bars=16, step=EIGHTH).hits(65, "...8..", bars=16, step=EIGHTH)
    song.part("tambourine", Drum(tambourine), "drums", level=-41.5, pan=0.55, room=0.25, timing_ms=6).hits(17, "4.35.3", bars=16, step=EIGHTH).hits(49, "5.36.3", bars=16, step=EIGHTH).hits(65, "5.36.4", bars=16, step=EIGHTH)
    song.part("shaker", Drum(shaker), "drums", level=-42, pan=-0.55, room=0.2, timing_ms=6).hits(33, "6.45.4", bars=16, step=EIGHTH)
    blocks = song.part("woodblock", Drum(woodblock), "drums", level=-37, pan=-0.45, room=0.3, timing_ms=6)
    for bar in (4, 8, 20, 24, 52, 60, 68, 72):
        eighths(blocks, bar, "r:3 g5:1 d5 g5 ", velocity=0.6)
    song.part("splash", Drum(soft_crash), "drums", level=-40, pan=0.2, room=0.3).line(33, "c4:2 ", velocity=0.7).line(65, "c4:2 ", velocity=0.8)
    song.loudness_shape((1, -0.6), (17, 0.0), (33, -0.7), (49, 0.0), (65, 0.8))
    return song
