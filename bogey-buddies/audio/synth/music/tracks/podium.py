"""Podium: everybody wins something. B flat major, bouncy brass and marimba, claps and a toy snare.

A  (1-8)    the brass proclaims the motif, tuba and marimba bounce below
A' (9-16)   in two voices, climbs to the top note and lands
B  (17-24)  the marimba dances alone, claps on two and four, short brass answers
C  (25-32)  the proud part: horns and strings hold the motif wide in far-away keys, drum roll home
A" (33-40)  everybody, glockenspiel on top
Tag (41-44) three cheers, then back to the start
"""

from ..arranging import bass, broken, chords, pad
from ..instruments.bars import GLOCKENSPIEL, MARIMBA
from ..instruments.drums import Drum, cymbal_swell, hand_clap, shaker, soft_crash, soft_kick, stomp, tambourine, timpani, toy_snare
from ..instruments.ensembles import SHORT_STRINGS, SOFT_STRINGS
from ..instruments.plucked import BASS_BODY, UPRIGHT_BASS
from ..instruments.voices import BRASS, LOW_BRASS
from ..score import Song

B_FLAT = 10
D_FLAT = 1


def compose() -> Song:
    song = Song("podium", bpm=128, bars=44, swing=0.54, swing_unit=0.5)
    song.harmony(1, "Bb | Bb/D | Eb | F | Gm | Eb | Cm7 | F7")
    song.harmony(9, "Bb | Bb/D | Eb | F | Gm | Eb Ebm | Bb/F F7 | Bb")
    song.harmony(17, "Eb | Bb/D | Cm7 | F7 | Dm7 | Gm7 | C7 | F7sus4 F7")
    song.harmony(25, "Gb | Ab/Gb | Fm7 | Bbm | Ebm7 | Ab7 | Db | F7sus4 F7")
    song.harmony(33, "Bb | Bb/D | Eb | F | Gm | Eb Ebm | Bb/F F7 | Bb")
    song.harmony(41, "Eb F | Dm7 Gm | Cm7 F7 | Bb F7")

    call = "bb4:1> d5:.5 c5 f5:1.5> d5:.5 | f5:.5' f5' d5' f5' bb5:1.5> r:.5 | g5:1> bb5:.5 a5 g5:1 eb5 | f5:1.5> g5:.5 a5:1 c5 "
    call_again = "bb4:.5> bb4' d5 c5 f5:1> f5:.5' d5 | f5:.25 f5 f5:.5' d5 f5 bb5:1.5> r:.5 | g5:.5> bb5 a5 bb5 g5:1 eb5 | f5:1> g5:.5 a5 c6:1> a5 "
    home = "| bb5:1> a5:.5 g5 d5:1 g5 | bb5:1.5> g5:.5 gb5:1 eb5 | d5:.5 f5 bb5 d6 c6:1> a5 | bb5:1> f5:.5 d5 bb4:1' r "
    trumpets = song.part("brass", BRASS, "lead", level=-19.5, pan=0.05, room=0.3, timing_ms=6, eq=(("peak", 2600, 2.5, 0.8), ("high", 6000, -4)))
    trumpets.line(1, call + "| bb4:1> d5:.5 c5 g5:1.5> d5:.5 | g5:.5' g5' eb5' g5' bb5:1.5> r:.5 | c6:1> bb5:.5 g5 eb5:1 g5 | f5:2 r ", velocity=0.7)
    trumpets.line(9, call + home, velocity=0.74)
    trumpets.line(33, call_again + home, velocity=0.8)
    trumpets.line(41, "g5:.5'> g5' bb5:1 a5:.5'> a5' c6:1 | a5:.5'> a5' f5:1 g5:1.5 r:.5 | eb5:.5 g5 f5 bb5 a5:1> c5 | bb4:1> d5:.5 c5 f5:1.5> r:.5 ", velocity=0.76)

    second = song.part("second brass", BRASS, "counter", level=-28, pan=-0.35, room=0.3, timing_ms=8, eq=(("peak", 3000, -3, 0.8), ("high", 5000, -5)))
    below = """
        f4:1 bb4:.5 a4 d5:1.5 bb4:.5 | d5:.5' d5' bb4' d5' f5:1.5 r:.5 | eb5:1 g5:.5 f5 eb5:1 bb4 | c5:1.5 d5:.5 f5:1 a4 |
        g5:1 f5:.5 d5 bb4:1 d5 | g5:1.5 eb5:.5 eb5:1 bb4 | bb4:.5 d5 f5 bb5 a5:1 f5 | f5:1 d5:.5 bb4 f4:1' r """
    second.line(9, below, velocity=0.62)
    second.line(33, below, velocity=0.68)
    second.line(18, "r:2.5 d5:.5' f5' r | r:4 | r:2.5 f4:.5' a4 c5' | r:4 | r:2.5 bb4:.5' d5' r | r:4 | r:2 f4:1> a4 ", velocity=0.7)
    second.line(41, "bb4:.5' bb4' g4:1 c5:.5' c5' f5:1 | f5:.5' f5' d5:1 d5:1.5 r:.5 | g4:.5 bb4 a4 d5 c5:1 a4 | f4:1 bb4:.5 a4 c5:1.5 r:.5 ", velocity=0.66)

    marimba = song.part("marimba", MARIMBA, "lead", level=-20.5, pan=-0.05, room=0.26, timing_ms=6)
    marimba.line(17, """
        g5:.5> bb5 g5 eb5 r g5 bb5:1 | f5:.5> bb5 f5 d5 r f5 bb5:1 | eb5:.5> g5 f5 bb5 g5:1 eb5 | c5:.5 eb5 f5 a5 c6:1 a5 |
        a5:.5> c6 a5 f5 r a5 c6:1 | bb5:.5> d6 bb5 g5 r f5 d5:1 | e5:.5> g5 f5 bb5 g5:1 e5 | f5:.5 g5 bb5 c6 a5:1 c6 """, velocity=0.8)
    runs = song.part("marimba runs", MARIMBA, "counter", level=-26.5, pan=0.35, room=0.28, timing_ms=6)
    runs.line(8, "r:2 c5:.25 d5 eb5 f5 g5 a5 bb5 c6 ", velocity=0.7)
    runs.line(16, "r:2 bb5:.25 f5 d5 f5 bb5 c6 d6:.5 ", velocity=0.7)
    runs.line(34, "r:2 bb5:.25 f5 d5 f5 bb5 d6 f6:.5 | r:4 | r:2 a5:.25 f5 c5 f5 a5 c6 f6:.5 | r:4 | r:4 | r:4 | bb5:.25 f5 d5 f5 bb5 c6 d6 f6 bb6:1 r ", velocity=0.7)
    runs.line(44, "r:2 c5:.25 d5 eb5 f5 g5 a5 bb5 a5 ", velocity=0.7)

    bounce = song.part("marimba chords", MARIMBA, "chords", level=-27.5, pan=0.42, room=0.24, timing_ms=6)
    broken(bounce, 1, 7, "..0.2.1...0.2.1.", 55, 72, voices=3, step=0.25, length=0.4, velocity=0.7, avoid=(trumpets,))
    broken(bounce, 9, 8, "..0.2.1...0.2.10", 55, 72, voices=3, step=0.25, length=0.4, velocity=0.7, avoid=(trumpets, second))
    broken(bounce, 25, 8, "0.1.2.3.2.1.2.1.", 53, 74, voices=4, step=0.25, length=0.5, velocity=0.55)
    broken(bounce, 33, 12, "..0.2.1...0.2.10", 55, 72, voices=3, step=0.25, length=0.4, velocity=0.75, avoid=(trumpets, second))

    glockenspiel = song.part("glockenspiel", GLOCKENSPIEL, "counter", level=-31.5, pan=0.5, room=0.4, timing_ms=8, eq=(("high", 6000, -5),))
    glockenspiel.line(24, "r:2 a5:.5 c6 eb6 a6 ", velocity=0.45)
    glockenspiel.line(33, """
        bb5:1> d6:.5 c6 f6:1.5 d6:.5 | f6:.5 f6 d6 f6 bb6:2 | g6:1 bb6:.5 a6 g6:1 eb6 | f6:1.5 g6:.5 a6:1 c6 |
        bb6:1 a6:.5 g6 d6:1 g6 | bb6:1.5 g6:.5 gb6:1 eb6 | d6:.5 f6 bb6 d7 c7:1 a6 | bb6:1 f6:.5 d6 bb5:1 r """, velocity=0.5)

    horns = song.part("horns", LOW_BRASS, "lead", level=-19.5, pan=-0.1, room=0.36, timing_ms=9)
    horns.line(25, """
        gb4:1>~ bb4:.5~ ab4 db5:2 | c5:1.5~ bb4:.5 ab4:1 c5 | ab4:1>~ c5:.5~ bb4 eb5:2 | db5:1.5~ c5:.5 bb4:1 db5 |
        gb5:1.5>~ f5:.5 eb5:1 db5 | eb5:1.5~ db5:.5 c5:1 eb5 | f5:2~ ab5 | bb5:2~ a5:1 r """, velocity=0.82)
    violins = song.part("violins", SOFT_STRINGS, "counter", level=-28, pan=0.2, room=0.38, eq=(("lowcut", 250), ("high", 4500, -4)))
    violins.line(25, """
        bb5:3 gb5:1 | ab5:2 eb5 | c6:3 ab5:1 | bb5:2 f5 | bb5:2 gb5 | c6:2 ab5 | ab5:2 f6 | f6:2 eb6:1 c6 """, velocity=0.65)

    strings = song.part("strings", SHORT_STRINGS, "chords", level=-31, pan=-0.45, room=0.3, timing_ms=7, eq=(("lowcut", 180), ("high", 4500, -4)))
    chords(strings, 1, 8, "..6...6...6...6.", 55, 72, voices=3, step=0.25, length=0.3, avoid=(trumpets,))
    chords(strings, 9, 8, "..6...6...6...6.", 55, 72, voices=3, step=0.25, length=0.3, avoid=(trumpets, second))
    chords(strings, 17, 8, "6.....6.....6...", 53, 70, voices=3, step=0.25, length=0.4, avoid=(marimba, second))
    chords(strings, 33, 12, "..7...7...7...7.", 55, 72, voices=3, step=0.25, length=0.3, avoid=(trumpets, second))
    carpet = song.part("string carpet", SOFT_STRINGS, "pad", level=-30.5, room=0.36, eq=(("lowcut", 180), ("high", 4500, -4)))
    pad(carpet, 25, 8, 53, 72, voices=3, velocity=0.65, avoid=(horns, violins))
    pad(carpet, 33, 8, 55, 72, voices=3, velocity=0.5, avoid=(trumpets, second))

    tuba = song.part("tuba", LOW_BRASS, "bass", level=-27, pan=-0.12, room=0.18, timing_ms=6)
    contrabass = song.part("bass", UPRIGHT_BASS, "bass", level=-25, room=0.08, timing_ms=5, eq=BASS_BODY)
    for player, share in ((tuba, 0.92), (contrabass, 1.0)):
        bass(player, 1, 7, "R:.6 r:.4 5:.6 r:.4", B_FLAT, low=33, velocity=0.74 * share)
        player.line(8, "f2:.5' f2' a2:1 c3:.5' c3' a2:1 ", velocity=0.76 * share)
        bass(player, 9, 7, "R:.6 r:.4 5:.6 r:.4 R:.6 r:.4 a:1", B_FLAT, low=33, velocity=0.76 * share)
        player.line(16, "bb2:1' f2' bb1:1 d2 ", velocity=0.76 * share)
        bass(player, 33, 7, "R:.6 r:.4 5:.6 r:.4 R:.6 r:.4 a:1", B_FLAT, low=33, velocity=0.8 * share)
        player.line(40, "bb2:1' f2' bb1:1 d2 ", velocity=0.8 * share)
        player.line(41, "eb2:1' g2' f2' a2' | d2:1' f2' g2' bb2' | c3:1' g2' f2' a2' | bb2:1' f2' f2:.5' f2' g2 a2 ", velocity=0.8 * share)
    bass(contrabass, 17, 8, "R:.75 r:.75 R:.5 5:.5 r:.5 a:1", B_FLAT, low=33)
    bass(contrabass, 25, 8, "R:3 a:1", D_FLAT, low=33, velocity=0.7)
    bass(tuba, 25, 8, "R:4", D_FLAT, low=33, velocity=0.55)

    song.part("kick", Drum(soft_kick), "drums", level=-28, room=0.05, timing_ms=3).hits(1, "8...6...8...6...", bars=15).hits(16, "8...8...8.......").hits(17, "8.....6...7.....", bars=8).hits(
        25, "7...............", bars=8
    ).hits(33, "8...6...8...6...", bars=8).hits(41, "8...8...8...8...", bars=4)
    song.part("toy snare", Drum(toy_snare), "drums", level=-32, pan=0.12, room=0.28, timing_ms=4).hits(1, "....7.......7..3", bars=7).hits(8, "7...5.5.34455678").hits(
        9, "....7..3....7.33", bars=7
    ).hits(16, "8...8...8...4567").hits(25, "7..33.3.5..33.33", bars=7).hits(32, "3333444455556678").hits(33, "....8..3....8.33", bars=7).hits(40, "8...8...8...4567").hits(
        41, "8.8.7...8.8.7..4", bars=3
    ).hits(44, "8...6...45566789")
    song.part("claps", Drum(hand_clap), "drums", level=-32, pan=-0.25, room=0.32, timing_ms=6).hits(17, "....7.......7...", bars=7).hits(24, "....7.....7.7.7.").hits(33, "....7.......7...", bars=7).hits(
        41, "7.7.8...7.7.8...", bars=3
    )
    song.part("tambourine", Drum(tambourine), "drums", level=-40, pan=0.55, room=0.25, timing_ms=5).hits(9, "4.7.4.7.4.7.4.7.", bars=8).hits(33, "5.7.5.7.5.7.5.75", bars=12)
    song.part("shaker", Drum(shaker), "drums", level=-43, pan=-0.55, room=0.2, timing_ms=5).hits(1, "5.3.6.3.5.3.6.33", bars=8).hits(17, "6.3.7.3.6.3.7.34", bars=8)
    song.part("stomp", Drum(stomp), "drums", level=-36, pan=-0.05, room=0.25, timing_ms=5).hits(41, "7.7.....7.7.....", bars=3)
    drum = song.part("timpani", Drum(timpani), "drums", level=-32.5, pan=-0.2, room=0.35, timing_ms=4)
    drum.line(1, "bb2:1 r r r ", velocity=0.8).line(8, "f2:1 r f2:.25 f2 f2 f2 f2:1 | bb2:1 r r r ", velocity=0.75)
    drum.line(16, "bb2:1 f2 bb2 r ", velocity=0.8).line(32, "f2:.25? f2? f2? f2? f2? f2? f2? f2? f2 f2 f2 f2 f2 f2 f2 f2 | bb2:1 r r r ", velocity=0.8)
    drum.line(40, "bb2:1 f2 bb2 r ", velocity=0.8).line(44, "bb2:1 r f2 f2:.5 f2 ", velocity=0.8)
    song.part("crash", Drum(soft_crash), "drums", level=-38.5, pan=-0.3, room=0.36).hits(1, "7...", step=1).hits(9, "6...", step=1).hits(25, "6...", step=1).hits(33, "8...", step=1).hits(41, "6...", step=1)
    song.part("cymbal", Drum(cymbal_swell), "drums", level=-41, pan=0.25, room=0.35).line(32, "r:2 c4:2 ", velocity=0.8)
    song.loudness_shape((1, 0.0), (9, 0.2), (17, -0.8), (25, -0.4), (33, 0.8), (41, 0.6))
    return song
