"""Nebula: a slow ride past the ringed planets. A major with a floating raised fourth, soft synth lead over arpeggios and warm pads.

A  (1-8)    the lead bends the motif into a 3-3-2 rhythm, arpeggio and a light beat
A' (9-16)   motif climbs step by step to the top note and lands, bells answer
B  (17-24)  somewhere else: C major, an ocarina hums like a friendly alien
C  (25-32)  engines off, no beat: bells ring the motif four times slower over the pads
A" (33-40)  everybody, the ocarina sings along above the synth
Tag (41-44) the motif bounces from bells to ocarina to lead and back to the start
"""

from ..arranging import bass, broken, chords, pad
from ..instruments.drums import Drum, cymbal_swell, finger_snap, hat, open_hat, rim, shaker, soft_crash, soft_kick
from ..instruments.ensembles import CHOIR_OH, GLASS_PAD, WARM_PAD
from ..instruments.keys import ELECTRIC_PIANO
from ..instruments.synths import ARP_PLUCK, FM_BELL, SYNTH_BASS
from ..instruments.voices import OCARINA, SOFT_LEAD
from ..score import SAMPLE_RATE, Song

A = 9
C = 0


def compose() -> Song:
    song = Song("nebula", bpm=60 * SAMPLE_RATE / 24800, bars=44)  # 116.1 bpm, a whole number of samples per beat
    song.harmony(1, "Aadd9 | B/A | F#m7 | Dmaj7 | A/C# | Dmaj9 | Bm7 | E7sus4 E")
    song.harmony(9, "Aadd9 | B/A | F#m7 | Dmaj7 | Bm7 | C#m7 | Dmaj7 E | A")
    song.harmony(17, "Fmaj9 | G/F | Em7 | Am7 | Dm7 | G | Em/C | E7sus4 E7")
    song.harmony(25, "Dmaj9 | E/D | C#m7 | F#m7 | Bm7 | A/C# | Gmaj7 | E7sus4 E7")
    song.harmony(33, "Aadd9 | B/A | F#m7 | Dmaj7 | Bm7 | C#m7 | Dmaj7 E | A")
    song.harmony(41, "F#m7 | Dmaj7 | Bm7 | E7sus4 E7")

    call = """
        a4:.75> c#5 b4:.5 e5:.75~ c#5:1.25 | b4:.75> d#5 c#5:.5 f#5:.75~ d#5:1.25 |
        c#5:.75 e5 c#5:.5 a5:1.5~ g#5:.5 | f#5:1.5~ e5:.5 c#5:1.5 r:.5 """
    call_again = """
        a4:.75> c#5 b4:.5 e5:.75 a5:.25~ e5:.5 c#5 | b4:.75> d#5 c#5:.5 f#5:.75 b5:.25~ f#5:.5 d#5 |
        c#5:.5> e5 a5 e5 a5:1 c#6:.5~ b5 | a5:1.5~ g#5:.5 f#5:1.5 r:.5 """
    climb = "| d5:.75> f#5 e5:.5 a5:.75~ f#5:1.25 | e5:.75> g#5 f#5:.5 b5:.75~ g#5:1.25 | a5:1> c#6 b5:1.5~ g#5:.5 | a5:2.5 r:1.5 "
    lead = song.part("lead", SOFT_LEAD, "lead", level=-20.5, pan=0.04, room=0.32, timing_ms=4)
    lead.line(1, call + """
        | a4:.75> c#5 b4:.5 e5:.75~ c#5:1.25 | d5:.75> f#5 e5:.5 a5:1.25~ f#5:.75 |
        f#5:1 e5:.5 d5:1 b4:.5 d5:1 | e5:2 r:.5 e5:.5 d5 b4 """, velocity=0.72)
    lead.line(9, call + climb, velocity=0.76)
    lead.line(33, call_again + climb, velocity=0.82)
    lead.line(43, "d5:.75> f#5 e5:.5 a5:.75~ f#5:1.25 | e5:2.5 r:1.5 ", velocity=0.7)

    alien = song.part("ocarina", OCARINA, "lead", level=-20.5, pan=-0.1, room=0.4, timing_ms=8, eq=(("high", 5500, -4),))
    alien.line(17, """
        a5:2~ g5:.5~ e5 c5:1 | d5:1.5~ e5:.5 g5:1.5 r:.5 | b5:2~ a5:.5~ g5 e5:1 | c5:1.5~ d5:.5 e5:1.5 r:.5 |
        f5:.75> a5 g5:.5 c6:1.25~ a5:.75 | b5:1.5~ a5:.5 g5:1 d5 | e5:.75> g5 f5:.5 b5:1.25~ g5:.75 | a5:1.5~ b5:.5 g#5:1.5 r:.5 """, velocity=0.78)
    alien.line(42, "r:.5 a5 c#6 e6 c#6:1 r:1 ", velocity=0.6)
    above = song.part("ocarina above", OCARINA, "counter", level=-26.5, pan=-0.4, room=0.42, timing_ms=9, eq=(("high", 5500, -4),))
    above.line(33, """
        r:2 c#6:1.5~ b5:.5 | f#5:2.5 r:1.5 | r:2.5 c#6:.5 e6:1 | a5:2.5 r:1.5 |
        r:2 d6:1~ b5 | r:2 e6:1~ c#6 | f#6:1.5~ e6:.5 e6:2 | e6:1~ c#6:1.5 r:1.5 """, velocity=0.62)

    bells = song.part("bells", FM_BELL, "lead", level=-21.5, pan=0.12, room=0.44, timing_ms=6, eq=(("high", 5500, -5),))
    bells.line(25, "a5:2> c#6 | b5:2 e6 | c#6:3 b5:1 | a5:3 r:1 | b5:2> d6 | c#6:2 e6 | f#6:2 d6 | b5:2 g#5:1 r ", velocity=0.72)
    bells.line(41, "a5:.75> c#6 b5:.5 e6:.75 c#6:1.25 ", velocity=0.62)
    sparks = song.part("bell echoes", FM_BELL, "counter", level=-29.5, pan=0.5, room=0.5, timing_ms=6, eq=(("high", 5500, -5),))
    sparks.line(4, "r:2.5 a5:.5 c#6 f#6 ", velocity=0.5)
    sparks.line(8, "r:2 e6:.5 b5 g#5 b5 | a5:1 r:3 ", velocity=0.5)
    sparks.line(10, "r:2.5 f#6:.5 d#6 b5 | r:4 | r:2 c#6:.5 f#6 e6 c#6 | r:4 | r:4 | r:4 | a5:.75 c#6 b5:.5 e6:.75 c#6:1.25 ", velocity=0.55)
    sparks.line(18, "r:2.5 b5:.5 d6 g6 | r:4 | r:2.5 c6:.5 e6 g6 | r:4 | r:2 d6:.5 b5 g5 b5 ", velocity=0.45)
    sparks.line(25, """
        r:1 f#6:.5 a6 e6 a5 r:1 | r:1 g#6:.5 b6 g#6 b5 r:1 | r:1 e6:.5 g#6 e6 c#6 g#5:1 | r:1 c#6:.5 e6 a6 e6 c#6:1 |
        r:1 f#6:.5 a6 f#6 d6 b5:1 | r:1 a6:.5 e6 c#6 a5 r:1 | r:1 a6:.5 f#6 d6 b5 d5:1 | r:1 e6:.5 b5 r:2 """, velocity=0.42)
    sparks.line(40, "a5:.75> c#6 b5:.5 e6:.75 a6:1.25 ", velocity=0.6)

    warm = song.part("warm pad", WARM_PAD, "pad", level=-28.5, room=0.35, eq=(("lowcut", 160), ("peak", 320, -2.5, 0.8)))
    pad(warm, 1, 16, 52, 71, velocity=0.55, avoid=(lead,))
    pad(warm, 17, 8, 52, 71, velocity=0.6, avoid=(alien,))
    pad(warm, 25, 8, 50, 71, velocity=0.75, avoid=(bells,))
    pad(warm, 33, 12, 52, 71, velocity=0.6, avoid=(lead, above, alien, bells))

    arp = song.part("arpeggio", ARP_PLUCK, "chords", level=-30, pan=-0.3, room=0.3, timing_ms=1, touch=0.04, eq=(("lowcut", 170), ("high", 4500, -4)))
    broken(arp, 1, 8, "0.2.3.1.2.4.3.2.", 52, 74, voices=5, step=0.25, length=0.4, velocity=0.62, avoid=(lead,))
    broken(arp, 9, 8, "0123412401234321", 52, 74, voices=5, step=0.25, length=0.3, velocity=0.66, avoid=(lead,))
    broken(arp, 17, 8, "0..2..3.1..3..2.", 52, 72, voices=4, step=0.25, length=0.6, velocity=0.62, avoid=(alien,))
    broken(arp, 25, 7, "0...1...2...3...", 50, 72, voices=4, step=0.25, length=1.0, velocity=0.45, avoid=(bells,))
    broken(arp, 32, 1, "0123012301230123", 52, 74, voices=4, step=0.25, length=0.3, velocity=0.6)
    broken(arp, 33, 8, "0123412401234321", 52, 74, voices=5, step=0.25, length=0.3, velocity=0.7, avoid=(lead, above))
    broken(arp, 41, 4, "0.2.3.1.2.4.3.2.", 52, 74, voices=5, step=0.25, length=0.4, velocity=0.66, avoid=(lead, alien, bells))

    piano = song.part("electric piano", ELECTRIC_PIANO, "chords", level=-29.5, pan=0.32, room=0.25, timing_ms=6)
    chords(piano, 9, 8, "...6..6.........", 54, 71, voices=3, step=0.25, length=0.45, avoid=(lead, sparks, warm))
    chords(piano, 17, 8, "7.....5.....5...", 53, 70, voices=4, step=0.25, avoid=(alien, warm))
    chords(piano, 33, 8, "...7..7.......5.", 54, 71, voices=3, step=0.25, length=0.45, avoid=(lead, above, warm))

    glass = song.part("glass pad", GLASS_PAD, "pad", level=-33, pan=0.1, room=0.42, eq=(("lowcut", 300), ("high", 4500, -5)))
    pad(glass, 17, 16, 60, 77, voices=3, velocity=0.6, avoid=(alien, bells, warm))
    choir = song.part("choir", CHOIR_OH, "counter", level=-28, room=0.45, eq=(("lowcut", 200),))
    choir.line(25, "f#4:2 a4 | g#4:4 | g#4:3 e4:1 | a4:4 | f#4:2 b4 | a4:4 | b4:2 a4 | a4:2 g#4 ", velocity=0.6)

    low = song.part("bass", SYNTH_BASS, "bass", level=-24, room=0.05, timing_ms=2, touch=0.04)
    bass(low, 1, 7, "R:.75 r:.75 R:.5 r:1 5:.5 a:.5", A, low=31)
    low.line(8, "e2:.75 r e2:.5 e2:.5 b2 g#2 b2 ")
    bass(low, 9, 7, "R:.75 R:.75 8:.5 R:.75 5:.75 a:.5", A, low=31)
    low.line(16, "a2:.75 a2 e2:.5 a2:.75 g2 e2:.5 ")
    bass(low, 17, 7, "R:1.5 5:1.5 a:1", C, low=31)
    low.line(24, "e2:1.5 b2:.5 e2:1 g#2 ")
    bass(low, 25, 8, "R:4", A, low=33, velocity=0.6)
    bass(low, 33, 7, "R:.75 R:.75 8:.5 R:.75 5:.75 a:.5", A, low=31, velocity=0.76)
    low.line(40, "a2:.75 a2 e2:.5 a2:.75 e2 e2:.5 ")
    bass(low, 41, 3, "R:.75 r:.75 R:.5 r:1 5:.5 a:.5", A, low=31)
    low.line(44, "e2:.75 r e2:.5 e2:.5 b2 d3 g#2 ")

    song.part("kick", Drum(soft_kick), "drums", level=-29, room=0.04, timing_ms=1).hits(1, "8.....6...7.....", bars=7).hits(8, "8.....6.........").hits(
        9, "8...7...8...7...", bars=7
    ).hits(16, "8...7...8.......").hits(17, "8.........6.....", bars=8).hits(33, "8...7...8...7...", bars=8).hits(41, "8.....6...7.....", bars=4)
    song.part("rim", Drum(rim), "drums", level=-36, pan=0.2, room=0.28, timing_ms=3).hits(1, "....6.......6...", bars=7).hits(8, "....6.....5.6.57").hits(17, "........6.......", bars=8)
    song.part("snap", Drum(finger_snap), "drums", level=-34, pan=-0.2, room=0.35, timing_ms=5).hits(9, "....7.......7...", bars=8).hits(33, "....7.......7..4", bars=8).hits(41, "....6.......6...", bars=4)
    song.part("hat", Drum(hat), "drums", level=-42.5, pan=0.4, room=0.15, timing_ms=2).hits(1, "..5...5...5...5.", bars=8).hits(9, "3.6.3.6.3.6.3.64", bars=8).hits(
        33, "4.7.4.7.4.7.4.75", bars=8
    ).hits(41, "..5...5...5...5.", bars=4)
    song.part("open hat", Drum(open_hat), "drums", level=-46, pan=0.4, room=0.2).hits(16, "............6...").hits(33, "..............5.", bars=7).hits(44, "............6...")
    song.part("shaker", Drum(shaker), "drums", level=-44, pan=-0.55, room=0.2, timing_ms=4).hits(17, "5.3.6.3.5.3.6.34", bars=8).hits(33, "5.3.6.3.5.3.6.34", bars=12)
    song.part("cymbal", Drum(cymbal_swell), "drums", level=-42, pan=0.2, room=0.4).line(24, "r:2 c4:2 ", velocity=0.5).line(32, "r:2 c4:2 ", velocity=0.7)
    song.part("crash", Drum(soft_crash), "drums", level=-41, pan=-0.25, room=0.4).hits(9, "5...", step=1).hits(33, "7...", step=1)
    song.loudness_shape((1, -0.6), (9, 0.2), (17, -0.2), (25, -1.0), (33, 0.8), (41, 0.0))
    return song
