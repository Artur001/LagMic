"""Frost: breakfast time in a snow-globe village. D major, celesta and bells over pizzicato, sleigh bells and a trotting woodblock.

A  (1-8)    celesta tune, pizzicato, a shaker like footsteps in the snow
A' (9-16)   tune comes home, flute answers, sleigh bells and hoofs join
B  (17-24)  the motif climbs in the flute over harp and strings
C  (25-32)  snow falls: the motif four times slower in F major, a music box drifts down around it
A" (33-40)  everybody, bells double the tune, the last bar rings the motif and turns back
"""

from ..arranging import bass, broken, chords, pad
from ..instruments.bars import CELESTA, GLOCKENSPIEL, MUSIC_BOX
from ..instruments.drums import Drum, brush_tap, cymbal_swell, shaker, sleigh_bells, soft_kick, triangle, woodblock
from ..instruments.ensembles import CHOIR_OH, SOFT_STRINGS
from ..instruments.plucked import BASS_BODY, HARP, HARP_BODY, PIZZICATO, PIZZICATO_BODY, UPRIGHT_BASS
from ..instruments.voices import FLUTE
from ..score import SAMPLE_RATE, Song

D = 2


def compose() -> Song:
    song = Song("frost", bpm=60 * SAMPLE_RATE / 27648, bars=40, swing=0.56, swing_unit=0.5)  # 104.2 bpm, a whole number of samples per beat
    song.harmony(1, "D | A/C# | Bm7 | D7/A | Gmaj7 | Gm6 | D/F# B7 | Em7 A7")
    song.harmony(9, "D | A/C# | Bm7 | D7/A | Gmaj7 | Gm6 | D/A A7 | D")
    song.harmony(17, "G | A/G | F#m7 | Bm7 | Em7 | A7 | D | Dm7 C7")
    song.harmony(25, "F | C/E | Dm7 | Bbmaj7 | Gm7 | C7 | A7sus4 | A7")
    song.harmony(33, "D | A/C# | Bm7 | D7/A | Gmaj7 | Gm6 | D/A A7 | D*3 A7")

    tune = """
        r:.5 a5 f#5 a5 d6:1.5> c#6:.5 | b5:.5 c#6 a5:1 e5:2 | r:.5 f#5 d5 f#5 b5:1.5> a5:.5 | f#5:.5 g5 a5:1 c6:.75 b5:.25 a5:1 |
        b5:1.5 d6:.5 f#6:1.5> d6:.5 | e6:1.5 d6:.5 bb5:1 g5 """
    celesta = song.part("celesta", CELESTA, "lead", level=-19.5, pan=0.05, room=0.34, timing_ms=7, eq=(("high", 6500, -3),))
    celesta.line(1, tune + "| f#5:1 a5 d#5 f#5 | g5:.5 f#5 e5 g5 e5:1 c#5 ")
    celesta.line(9, tune + "| f#5:1 a5 g5:.5 b5 a5 c#6 | d6:2.5 r:1.5 ")
    celesta.line(33, tune + "| f#6:1 d6 g5:.5 b5 a5 c#6 | d6:2.5 r:1.5 ", velocity=0.76)

    bells = song.part("glockenspiel", GLOCKENSPIEL, "counter", level=-30.5, pan=0.5, room=0.42, timing_ms=9, eq=(("high", 6000, -5),))
    bells.line(8, "r:2 d6:.75 f#6:.25 e6:.75 a6:.25 | f#6:1 r:3 ", velocity=0.55)
    bells.line(16, "r:2 d6:.5 a6 f#6 e6 ", velocity=0.5)
    bells.line(18, "r:2.5 e6:.5 a6 g6 | r:4 | r:2.5 f#6:.5 a6 f#6 | r:4 | r:2 g6:.5 e6 c#6 b5 ", velocity=0.5)
    bells.line(33, """
        r:.5 a6 f#6 a6 d7:1.5 c#7:.5 | b6:.5 c#7 a6:1 e6:2 | r:.5 f#6 d6 f#6 b6:1.5 a6:.5 | f#6:.5 g6 a6:1 c7:.75 b6:.25 a6:1 |
        b6:1.5 d7:.5 f#6:1.5 d6:.5 | g6:1.5 bb6:.5 g6:1 e6 | d6:1 a6 g6:.5 b6 a6 g6 | d6:.75> f#6:.25 e6:.75 a6:.25 f#6:1 e6:.5 c#6 """, velocity=0.5)

    flute = song.part("flute", FLUTE, "lead", level=-20.5, pan=-0.12, room=0.34, timing_ms=9, eq=(("high", 5500, -4),))
    flute.line(17, """
        g5:.75> b5:.25 a5:.75 d6:.25 b5:2 | a5:.75> c#6:.25 b5:.75 e6:.25 c#6:2 | c#6:1.5~ b5:.5 a5:1 c#6 | d6:1.5~ c#6:.5 b5:1.5 r:.5 |
        g5:.75> b5:.25 a5:.75 e6:.25 d6:1~ b5 | c#6:1.5~ d6:.5 e6:1 g5 | f#5:1.5~ g5:.5 a5:1 c#6 | d6:1.5~ c6:.5 bb5:1 g5 """, velocity=0.8)
    answer = song.part("flute answers", FLUTE, "counter", level=-28, pan=-0.4, room=0.36, timing_ms=9, eq=(("high", 5500, -4),))
    answer.line(9, """
        r:2 f#5:1~ e5 | e5:1.5~ d5:.5 c#5:2 | r:2 d5:1~ e5 | d5:2 f#5 | g5:2 f#5 | g5:1.5~ f#5:.5 e5:2 | d5:2 e5:1 g5 | f#5:2.5 r:1.5 """, velocity=0.6)
    answer.line(33, """
        f#5:4 | e5:2~ a4 | d5:2 d5:1~ e5 | d5:2 f#5 | g5:2 f#5 | g5:1.5~ f#5:.5 e5:2 | d5:2 e5:1 g5 | f#5:2.5 r:1.5 """, velocity=0.62)

    choir = song.part("choir", CHOIR_OH, "lead", level=-23.5, room=0.4, timing_ms=8, eq=(("lowcut", 200),))
    slow_motif = "f5:3 a5:1 | g5:3 c6:1 | a5:4 | d6:3 c6:1 | bb5:3 a5:1 | g5:2 e5 | d5:2 e5 | c#5:3 r:1 "
    choir.line(25, slow_motif, velocity=0.75)
    high_strings = song.part("high strings", SOFT_STRINGS, "counter", level=-25.5, room=0.4, eq=(("lowcut", 250), ("high", 4500, -4)))
    high_strings.line(25, slow_motif, velocity=0.7)

    snow = song.part("music box", MUSIC_BOX, "counter", level=-28.5, pan=0.3, room=0.45, timing_ms=11, eq=(("high", 6000, -5),))
    snow.line(25, """
        r:1 c7:.5 a6 f6 c6 a5:1 | r:1 g6:.5 e6 c6 g5 e5:1 | r:1 c7:.5 a6 f6 d6 c6:1 | r:1 a6:.5 f6 d6 f5 a5:1 |
        r:1 bb6:.5 g6 f6 d6 f5:1 | r:1 bb6:.5 g6 e6 c6 bb5:1 | r:1 a6:.5 g6 e6 d6 a5:1 | c#6:.5 e6 g6 a6 g6 e6 c#6 a5 """, velocity=0.55)

    harp = song.part("harp", HARP, "chords", level=-28, pan=-0.3, room=0.3, timing_ms=6, eq=HARP_BODY + (("peak", 1500, 4, 0.7),))
    broken(harp, 17, 8, "0.2.3.4.5.4.3.2.", 50, 76, voices=6, step=0.25, length=1.5, velocity=0.7, avoid=(flute,))
    broken(harp, 25, 8, "0...2...3...4...", 50, 74, voices=5, step=0.25, length=3, velocity=0.6, avoid=(choir,))
    harp.line(16, "r:2 a4:.25 d5 e5 f#5 a5 d6 e6 f#6 ", velocity=0.5)
    harp.line(32, "a4:.5 c#5 e5 g5 a5:.25 c#6 e6 g6 a6:.5 r ", velocity=0.6)

    plucks = song.part("pizzicato", PIZZICATO, "chords", level=-29, pan=-0.35, room=0.28, timing_ms=7, eq=PIZZICATO_BODY)
    chords(plucks, 1, 16, "..6...6...6..66.", 55, 72, voices=3, step=0.25, length=0.4, avoid=(celesta, answer))
    chords(plucks, 33, 8, "..7...7...7..67.", 55, 72, voices=3, step=0.25, length=0.4, avoid=(celesta, answer))

    strings = song.part("strings", SOFT_STRINGS, "pad", level=-30.5, pan=0.1, room=0.35, eq=(("lowcut", 180), ("high", 4500, -5)))
    pad(strings, 9, 8, 55, 72, voices=3, velocity=0.5, avoid=(celesta, answer))
    pad(strings, 17, 16, 52, 72, velocity=0.62, avoid=(flute, choir, harp))
    pad(strings, 33, 8, 55, 72, voices=3, velocity=0.62, avoid=(celesta, answer))

    low = song.part("bass", UPRIGHT_BASS, "bass", level=-25.5, room=0.1, timing_ms=6, eq=BASS_BODY)
    bass(low, 1, 7, "R:1 r:1 5:1 a:1", D, low=30)
    low.line(8, "e2:1 r b2:.5' a2 g2 e2 ")
    bass(low, 9, 7, "R:1.5 5:.5 R:1 a:1", D, low=30)
    low.line(16, "d2:1 a2 f#2:.5 d2 e2 f#2 ")
    bass(low, 17, 8, "R:2 5:1 a:1", D, low=30)
    bass(low, 25, 7, "R:3 a:1", D, low=30, velocity=0.6)
    low.line(32, "a2:2 g2:1 e2 ", velocity=0.65)
    bass(low, 33, 7, "R:1 5:.5 R:.5 5:1 a:1", D, low=30)
    low.line(40, "d2:1 a2 d3 a2:.5 c#3 ")

    song.part("shaker", Drum(shaker), "drums", level=-42, pan=0.55, room=0.2, timing_ms=5).hits(1, "5.3.6.3.5.3.6.33", bars=24).hits(33, "6.3.7.3.6.3.7.43", bars=8)
    song.part("sleigh bells", Drum(sleigh_bells), "drums", level=-38.5, pan=-0.5, room=0.3, timing_ms=6, eq=(("highcut", 9000),)).hits(9, "7.4.6.4.7.4.6.44", bars=8).hits(
        25, "6...............", bars=8
    ).hits(33, "8.4.7.4.8.4.7.45", bars=8)
    hoofs = song.part("hoofs", Drum(woodblock), "drums", level=-36.5, pan=0.3, room=0.3, timing_ms=6)
    for first, bars in ((9, 7), (17, 7), (33, 7)):
        for bar in range(first, first + bars):
            hoofs.line(bar, "e5:.5 b4 e5 b4 e5 b4 e5:.25 e5? b4:.5 ", velocity=0.5 if bar < 17 or bar > 32 else 0.36)
    for bar in (8, 16, 24, 40):
        hoofs.line(bar, "r:2 e5:.25 e5 b4:.5 e5 b4 ", velocity=0.55)
    song.part("kick", Drum(soft_kick), "drums", level=-34, room=0.05).hits(9, "7.......6.......", bars=16).hits(33, "8.....4.7.......", bars=8)
    song.part("brush", Drum(brush_tap), "drums", level=-37, pan=0.15, room=0.25).hits(17, "....5.......5...", bars=7).hits(24, "....5.....456678", bars=1).hits(33, "....7.......7..3", bars=7).hits(40, "....7.....334567", bars=1)
    song.part("triangle", Drum(triangle), "drums", level=-44, pan=-0.6, room=0.4).hits(1, "............5...", bars=8).hits(25, "....5...........", bars=8)
    song.part("cymbal", Drum(cymbal_swell), "drums", level=-42, pan=0.2, room=0.3).line(24, "r:2 c4:2 ", velocity=0.6).line(32, "r:2 c4:2 ", velocity=0.7)
    song.loudness_shape((1, -0.8), (9, 0.0), (17, 0.0), (25, -1.0), (33, 0.8))
    return song
