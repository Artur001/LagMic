"""Clover: a sunny walk over the fields. G major, whistle over ukulele, upright bass and light hand percussion.

A  (1-8)    whistle tune that starts with the motif, ends open
A' (9-16)   same call, new answer that comes home, flute joins with long notes
B  (17-24)  flute sings, broken guitar chords, strings
C  (25-32)  handclaps, motif in minor, thrown between whistle and glockenspiel
A" (33-40)  everybody, tune in two voices, last bar leads back to the start
"""

from ..arranging import broken, chords, pad, strum, bass
from ..harmony import GUITAR_STRINGS
from ..instruments.bars import GLOCKENSPIEL, MARIMBA
from ..instruments.drums import Drum, brush_tap, hand_clap, hand_drum, shaker, soft_kick, tambourine, woodblock
from ..instruments.ensembles import SOFT_STRINGS
from ..instruments.plucked import BASS_BODY, GUITAR, GUITAR_BODY, UKULELE, UKULELE_BODY, UPRIGHT_BASS
from ..instruments.voices import FLUTE, WHISTLE
from ..score import Song

G = 7  # pitch class of the key


def compose() -> Song:
    song = Song("clover", bpm=112.5, bars=40, swing=0.55, swing_unit=0.5)
    song.harmony(1, "G | G/B | C | D | Em | A7 | Am7 | D7")
    song.harmony(9, "G | G/B | C | D | C | G/B | Am7 D7 | G*3 D7")
    song.harmony(17, "Cmaj7 | D/C | Bm7 | Em7 | Am7 | D7 | G C/G | G/D D7")
    song.harmony(25, "Em | C | G/B | D | Em | C | A7 | D7sus4 D7")
    song.harmony(33, "G | G/B | C | D | C | G/B | Am7 D7 | G*3 D7")

    whistle = song.part("whistle", WHISTLE, "lead", level=-21.5, pan=0.08, room=0.32, timing_ms=7)
    whistle.line(1, """
        g5:.75> b5:.25 a5:.75 d6:.25 b5:1.5 d6:.5 | d6:.75~ c6:.25 b5:.5 a5:.5 g5:2 |
        e5:.75> g5:.25 f#5:.75 b5:.25 g5:1.5 b5:.5 | a5:.75~ g5:.25 f#5:.5 e5:.5 d5:1.5 r:.5 |
        g5:.5 a5 b5 d6 e6:1.5>~ d6:.5 | c#6:.75~ d6:.25 c#6:.5 b5:.5 a5:2 |
        c6:.75>~ d6:.25 c6:.5 a5:.5 e5:1 g5:1 | f#5:.75~ g5:.25 a5:1 r:.5 d5:.5 e5 f#5 """)
    whistle.line(9, """
        g5:.75> b5:.25 a5:.75 d6:.25 b5:1.5 d6:.5 | d6:.75~ c6:.25 b5:.5 a5:.5 g5:2 |
        e5:.75> g5:.25 f#5:.75 b5:.25 g5:1.5 b5:.5 | a5:.75 b5:.25 a5:.5 f#5:.5 d5:1.5 d6:.5 |
        e6:1.5>~ d6:.5 c6:.5 b5:.5 a5:1 | b5:.75 d6:.25 g5:1.5 g5:.5 a5 b5 |
        c6:.75>~ b5:.25 a5:.5 c6:.5 b5:.5~ a5 f#5 a5 | g5:3 r:1 """)
    whistle.line(25, """
        e5:.75> g5:.25 f#5:.75 b5:.25 g5:1.5 r:.5 | r:4 | b5:.75> d6:.25 c6:.75 g5:.25 b5:1.5 r:.5 | r:4 |
        e5:.75> g5:.25 f#5:.75 b5:.25 g5:.5 b5:.5 e6:1 | e6:.5~ d6 c6 b5 c6:1 g5:1 |
        a5:.75> c#6:.25 b5:.75 e6:.25 c#6:1 b5:.5~ a5:.5 | g5:1.5 a5:.5 f#5:1 r:.5 d5:.5 """)
    whistle.line(33, """
        g5:.75> b5:.25 a5:.75 d6:.25 b5:1 a5:.5 b5:.5 | d6:.5~ e6 d6 b5 g5:1.5 r:.5 |
        e5:.75> g5:.25 f#5:.75 b5:.25 g5:1 a5:.5 b5:.5 | a5:.75 b5:.25 a5:.5 f#5:.5 d5:1.5 d6:.5 |
        e6:1.5>~ d6:.5 c6:.5 b5:.5 a5:1 | b5:.75 d6:.25 g5:1.5 g5:.5 a5 b5 |
        c6:.75>~ b5:.25 a5:.5 c6:.5 b5:.5~ a5 f#5 a5 | g5:2.5 r:1.5 """)

    flute = song.part("flute", FLUTE, "counter", level=-24, pan=-0.35, room=0.34, timing_ms=8, eq=(("high", 5500, -4),))
    flute.line(9, """
        r:2 d5:1 g5:1 | g5:1.5~ e5:.5 d5:2 | r:2 e5:1 c5:1 | d5:1.5 e5:.5 f#5:1 a5:1 |
        g5:2 e5:1 f#5:1 | g5:1.5~ e5:.5 d5:2 | e5:2 d5:1 c5:1 | b4:3 r:1 """, velocity=0.5)
    flute.line(17, """
        e5:1 g5:1 b5:1.5~ a5:.5 | a5:1 f#5:.5 d5:.5 e5:.5~ f#5:.5 a5:1 | d6:1.5>~ b5:.5 a5:1 f#5:1 | g5:2.5 r:.5 e5:.5 g5:.5 |
        a5:1 c6:1 e6:1.5>~ d6:.5 | d6:1 c6:.5 a5:.5 b5:.5~ c6:.5 a5:1 | b5:1 d6:.5 b5:.5 c6:1 a5:1 | b5:.75~ a5:.25 g5:.5 b5:.5 a5:1 r:1 """, velocity=0.78)
    flute.line(33, """
        d5:.75 g5:.25 f#5:.75 b5:.25 g5:1 f#5:.5 g5:.5 | b5:.5~ c6 b5 g5 d5:1.5 r:.5 | c5:.75 e5:.25 d5:.75 g5:.25 e5:1 f#5:.5 g5:.5 |
        f#5:.75 g5:.25 f#5:.5 d5:.5 a4:1.5 f#5:.5 | g5:1.5~ f#5:.5 e5:.5 d5:.5 c5:1 | d5:.75 b5:.25 d5:1.5 d5:.5 f#5 g5 |
        e5:.75~ d5:.25 c5:.5 e5:.5 d5:1 c5:1 | b4:2.5 r:1.5 """, velocity=0.55)

    glock = song.part("glockenspiel", GLOCKENSPIEL, "counter", level=-31, pan=0.42, room=0.4, eq=(("high", 6000, -5),))
    glock.line(8, "r:2.5 d6:.5 e6 f#6 ", velocity=0.45)
    glock.line(16, "r:1 g6:.5 d6 b5 a5 d6 f#6 ", velocity=0.5)
    glock.line(26, "e6:.75 g6:.25 f#6:.75 b6:.25 g6:2 | r:4 | f#6:.75 a6:.25 g6:.75 d6:.25 f#6:2 ", velocity=0.7)
    glock.line(33, """
        r:2 b6:.5 a6 g6 d6 | r:4 | r:2 g6:.5 f#6 e6 c6 | r:4 | r:2 e6:.5 g6 a6 g6 | r:4 | r:4 | g6:.75 b6:.25 a6:.75 d6:.25 b6:.5 a6 f#6 d6 """, velocity=0.55)

    uke = song.part("ukulele", UKULELE, "chords", level=-25.5, pan=-0.5, room=0.2, eq=UKULELE_BODY + (("peak", 2800, 4, 0.8),), timing_ms=5)
    strum(uke, 1, 16, "D...d.u...u.d.u.")
    strum(uke, 25, 8, "x...D.u.x.u.D.u.", velocity=0.95)
    strum(uke, 33, 7, "D.u.d.u.x.u.d.u.")
    strum(uke, 40, 1, "D...d.u.D.d.u.u.")

    guitar = song.part("guitar", GUITAR, "chords", level=-28, pan=0.55, room=0.2, eq=GUITAR_BODY + (("peak", 2500, 4, 0.8),), timing_ms=6)
    broken(guitar, 1, 16, "0.2.1.3.0.2.3.1.", 52, 67, step=0.25, length=1.2, velocity=0.55)
    broken(guitar, 17, 8, "0.1.2.3.2.1.3.2.", 52, 69, step=0.25, length=1.6, velocity=0.72)
    strum(guitar, 33, 8, "d...D...d...D.u.", strings=GUITAR_STRINGS, velocity=0.75)

    low = song.part("bass", UPRIGHT_BASS, "bass", level=-25.5, room=0.08, eq=BASS_BODY, timing_ms=5)
    bass(low, 1, 7, "R:1.5 5:.5 R:1 a:1", G)
    low.line(8, "d2:1.5 a2:.5 d2:.5 e2 f#2 a2 ", velocity=0.7)
    bass(low, 9, 7, "R:1.5 5:.5 8:1 a:1", G)
    low.line(16, "g2:1 b2:.5 d3:.5 d2:1 f#2:1 ", velocity=0.7)
    bass(low, 17, 6, "R:2 5:1.5 a:.5", G)
    low.line(23, "g2:1.5 d2:.5 g2:1 c3:1 | d3:1.5 a2:.5 d2:1 f#2:.5 a2 ", velocity=0.7)
    low.line(25, "e2:.5' r:3.5 | c3:.5' r:3.5 | b2:.5' r:1 b2:.5' r:2 | d3:.5' r:1 d3:.5' a2:1 d2:1 ", velocity=0.75)
    bass(low, 29, 4, "R:1.5 5:.5 R:1 a:1", G)
    bass(low, 33, 7, "R:1 5:.5 8:.5 R:1 a:1", G)
    low.line(40, "g2:1 d2:.5 g2:.5 d3:1 a2:.5 f#2 ", velocity=0.75)

    strings = song.part("strings", SOFT_STRINGS, "pad", level=-31, room=0.35, eq=(("lowcut", 180), ("high", 4500, -5)))
    pad(strings, 17, 8, 55, 74, velocity=0.6)
    pad(strings, 33, 8, 55, 72, voices=3, velocity=0.55)

    marimba = song.part("marimba", MARIMBA, "chords", level=-31, pan=-0.6, room=0.35)
    chords(marimba, 9, 8, "..6..6..", 60, 76, voices=3, length=0.4)
    chords(marimba, 25, 8, "...5..5.", 60, 76, voices=3, length=0.4)
    chords(marimba, 33, 8, "..6..6.5", 60, 76, voices=3, length=0.4)

    song.part("shaker", Drum(shaker), "drums", level=-40.5, pan=0.6, room=0.15, timing_ms=4).hits(9, "6254625462546255", bars=16).hits(33, "7254725472547255", bars=8)
    drum = song.part("hand drum", Drum(hand_drum), "drums", level=-30, pan=-0.12, room=0.2, timing_ms=5)
    for first, bars in ((1, 7), (9, 7), (17, 7), (29, 3), (33, 7)):
        for bar in range(first, first + bars):
            drum.line(bar, "a2:1.5 a2:.5? e3:.5? a2:.5 e3:.75 e3:.25? ", velocity=0.7 if bar > 8 else 0.55)
    for bar in (8, 24, 32, 40):
        drum.line(bar, "a2:1 e3:.5 a3:.5 e3:.25 e3 a3:.5 e3:.25 e3 a2:.5 ", velocity=0.75)
    drum.line(16, "a2:1.5 e3:.5 a2:1 e3:.5 a3:.5 ", velocity=0.65)
    song.part("kick", Drum(soft_kick), "drums", level=-31, room=0.05).hits(9, "8.....5.7.......", bars=16).hits(29, "8.....5.7.......", bars=12)
    song.part("brush", Drum(brush_tap), "drums", level=-35, pan=0.15, room=0.25).hits(9, "....7.......7..3", bars=8).hits(17, "....5.......5...", bars=8).hits(33, "....8.......8.33", bars=8)
    song.part("claps", Drum(hand_clap), "drums", level=-34, room=0.5, eq=(("high", 4500, -4),)).hits(25, "....8.......8...", bars=2).hits(27, "....8.....8.8...", bars=6).hits(33, "....6.......6...", bars=8)
    song.part("tambourine", Drum(tambourine), "drums", level=-42, pan=-0.6, room=0.25).hits(33, "5.3.6.3.5.3.6.33", bars=8)
    blocks = song.part("woodblock", Drum(woodblock), "drums", level=-37, pan=0.35, room=0.25)
    for bar in (4, 12, 20, 36):
        blocks.line(bar, "r:2.5 g5:.5 d5:.5 g5:.5 ", velocity=0.6)
    song.loudness_shape((1, -1.0), (9, 0.0), (17, -0.6), (25, -1.0), (29, 0.0), (33, 0.8))
    return song
