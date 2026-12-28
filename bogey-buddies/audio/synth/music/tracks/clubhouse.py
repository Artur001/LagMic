"""Clubhouse: the toymaker's terrace at dusk. F major, soft swing, vibraphone and clarinet over electric piano, bass and brushes.

A  (1-8)    vibraphone tells the tune, finger snaps, the bass strolls
A' (9-16)   tune varied and doubled by a celesta, the bass starts to walk, guitar joins
B  (17-24)  clarinet over strings, the harmony drifts away to A flat and comes back
A" (25-32)  vibraphone and clarinet together
Tag (33-36) the motif is handed from player to player and back to the start
"""

from ..arranging import bass, chords, pad
from ..instruments.bars import CELESTA, VIBRAPHONE
from ..instruments.drums import Drum, brush_swirl, brush_tap, finger_snap, hat, soft_kick, triangle
from ..instruments.ensembles import SOFT_STRINGS
from ..instruments.keys import ELECTRIC_PIANO
from ..instruments.plucked import BASS_BODY, GUITAR, GUITAR_BODY, UPRIGHT_BASS
from ..instruments.voices import CLARINET
from ..score import Song

F = 5


def compose() -> Song:
    song = Song("clubhouse", bpm=96, bars=36, swing=0.61)
    song.harmony(1, "Fmaj9 | Em7b5 A7b9 | Dm9 | Cm9 F13 | Bbmaj9 | Am7 D7b9 | Gm9 | C9sus4 C7b9")
    song.harmony(9, "Fmaj9 | Em7b5 A7b9 | Dm9 | Cm9 F13 | Bbmaj7 Bbm6 | Am7 D7b9 | Gm9 C13 | F69")
    song.harmony(17, "Bbmaj9 | Bbm7 Eb9 | Abmaj9 | Fm9 | Dbmaj9 | Gm7b5 C7b9 | Fmaj9 Dm9 | Gm9 C13")
    song.harmony(25, "Fmaj9 | Em7b5 A7b9 | Dm9 | Cm9 F13 | Bbmaj7 Bbm6 | Am7 D7b9 | Gm9 C13 | F69")
    song.harmony(33, "Fmaj9 Dm9 | Gm9 C13 | Am7 D7b9 | Gm9 C7b9")

    vibes = song.part("vibraphone", VIBRAPHONE, "lead", level=-20.5, pan=0.08, room=0.32, timing_ms=9, lag_ms=8, eq=(("lowcut", 180), ("peak", 1800, 3, 0.7)))
    tune_again = """
        f4:.5> a4 g4 c5 a4:1 c5:.5 d5 | e5:1 d5:.5 bb4 a4 bb4 c#5:1 | d5:.5> f5 e5 a5 f5:2 | r:.5 g5 f5 eb5 d5:1 c5 |
        d5:1.5 bb4:.5 db5:1.5 bb4:.5 | c5:1.5 a4:.5 eb5:1 c5 | bb4:.5 d5 c5 bb4 a4:1 g4 | f4:2.5 r:1.5 """
    vibes.line(1, """
        f4:.5> a4 g4 c5 a4:2 | r:.5 g4 bb4 d5 c#5:1 bb4:.5 g4 | a4:2.5 r:.5 d5 e5 | f5:1 eb5:.5 d5 c5:1 a4 |
        bb4:.5> d5 c5 f5 d5:2 | r:.5 c5 e5 g5 f#5:1 eb5:.5 c5 | d5:1.5 bb4:.5 a4:1 g4 | c5:1.5 bb4:.5 g4:1 e4 """)
    vibes.line(9, tune_again)
    vibes.line(25, """
        f4:.5> a4 g4 c5 a4 c5 f5:1 | e5:1 d5:.5 bb4 a4 bb4 c#5:1 | d5:.5> f5 e5 a5 f5:1.5 e5:.5 | d5:.5 eb5 g5 f5 d5:1 c5 |
        d5:1 f5 db5 f5 | e5:1 c5:.5 a4 c5 eb5 d5:1 | bb4:.5 d5 f5 a5 g5 e5 d5 bb4 | a4:1 g4:.5 f4:1.5 r:1 """, velocity=0.75)
    vibes.line(33, "f4:.5> a4 g4 c5 a4:2 | r:4 | a4:.5> c5 b4 e5 c5:2 | r:4 ")

    clarinet = song.part("clarinet", CLARINET, "lead", level=-21.5, pan=-0.15, room=0.34, timing_ms=10, lag_ms=10)
    clarinet.line(17, """
        a5:1.5~ g5:.5~ f5:1 d5 | f5:1.5~ db5:.5 g5:1.5~ f5:.5 | g5:1.5~ f5:.5~ eb5:1 c5 | eb5:2 g5:.5~ f5 eb5 c5 |
        f5:1.5~ eb5:.5~ db5:1 ab4 | bb4:1 db5 c5 e5 | e5:.5~ d5 c5 e5 a5:2 | g5:.5~ f5 d5 bb4 a4:1 r """, velocity=0.8)
    clarinet.line(25, """
        r:2 f4:1 a4 | g4:1.5~ f4:.5 e4:1 g4 | f4:2 a4 | bb4:1.5~ a4:.5 g4:1 f4 | f4:2 g4:1 f4 | e4:2 f#4 | f4:1 bb4 bb4 g4:.5~ e4 | f4:2 r """, velocity=0.45)
    clarinet.line(34, "g4:.5> bb4 a4 d5 bb4:2 | r:4 | g4:.5~ bb4 d5 f5 e5~ db5 bb4 g4 ", velocity=0.7)

    celesta = song.part("celesta", CELESTA, "counter", level=-31, pan=0.45, room=0.4, timing_ms=10, lag_ms=8, eq=(("high", 6000, -4),))
    celesta.line(4, "r:2.5 c6:.5 f6 a5 ", velocity=0.5)
    celesta.line(8, "r:2 g6:.5 e6 db6 bb5 ", velocity=0.5)
    celesta.line(9, tune_again, transpose=12, velocity=0.5)
    celesta.line(16, "r:2 a5:.5 c6 f6 a6 ", velocity=0.55)
    celesta.line(18, "r:4 | r:2.5 bb5:.5 g6 eb6 | r:4 | r:2.5 ab5:.5 c6 f6 ", velocity=0.6)
    celesta.line(24, "r:2.5 a5:.5 c6 e6 ", velocity=0.55)
    celesta.line(33, "r:2 e6:.5 c6 a5 f5 | r:2 d6:.5 bb5 a5 e5 | r:2 eb6:.5 c6 a5 f#5 | r:4 ", velocity=0.5)

    tune = (vibes, clarinet)
    piano = song.part("electric piano", ELECTRIC_PIANO, "chords", level=-26, pan=-0.42, room=0.2, timing_ms=7, eq=(("lowcut", 130), ("peak", 480, -4, 0.8), ("high", 1500, 5)))
    chords(piano, 1, 16, "7..56..5 6..56.5.", 50, 67, avoid=tune)
    chords(piano, 17, 8, "6...6... 6..56...", 50, 67, avoid=tune)
    chords(piano, 25, 12, "7..56..5 6..56.5.", 50, 67, avoid=tune)

    guitar = song.part("guitar", GUITAR, "chords", level=-31, pan=0.55, room=0.18, timing_ms=5, eq=GUITAR_BODY)
    chords(guitar, 9, 8, "5.7.5.7.", 53, 67, voices=3, length=0.3, avoid=(*tune, piano))
    chords(guitar, 25, 12, "5.7.5.7.", 53, 67, voices=3, length=0.3, avoid=(*tune, piano))

    low = song.part("bass", UPRIGHT_BASS, "bass", level=-25, room=0.08, timing_ms=6, eq=BASS_BODY)
    bass(low, 1, 8, "R:1.5 5:.5 3:1 a:1", F, low=29)
    bass(low, 9, 7, "R:1 3:1 5:1 a:1", F, low=29)
    low.line(16, "f2:1 c2 a2:.5 f2 a2 c3 ")
    bass(low, 17, 7, "R:1.5 5:.5 R:1 a:1", F, low=29)
    low.line(24, "g2:1 d3 c3:.5 g2 bb2 e2 ")
    bass(low, 25, 8, "R:1 3:1 5:1 a:1", F, low=29)
    bass(low, 33, 4, "R:1 5:1 3:1 a:1", F, low=29)

    strings = song.part("strings", SOFT_STRINGS, "pad", level=-30.5, room=0.35, eq=(("lowcut", 200), ("high", 4500, -5)))
    pad(strings, 17, 8, 55, 74, avoid=(*tune, piano))
    pad(strings, 25, 8, 55, 72, voices=3, velocity=0.5, avoid=(*tune, piano))

    song.part("snaps", Drum(finger_snap), "drums", level=-33, pan=0.25, room=0.4, timing_ms=6).hits(1, "..8...8.", bars=8, step=0.5).hits(33, "..8...8.", bars=4, step=0.5)
    song.part("brush swirl", Drum(brush_swirl), "drums", level=-41, pan=-0.35, room=0.15).hits(1, "6565", bars=36, step=1)
    taps = song.part("brush tap", Drum(brush_tap), "drums", level=-33.5, pan=0.12, room=0.18, timing_ms=5)
    taps.hits(1, "..5...5.", bars=7, step=0.5).hits(9, "..7..37.", bars=7, step=0.5).hits(17, "..5...5.", bars=7, step=0.5)
    taps.hits(25, "..7..37.", bars=11, step=0.5)
    for bar in (8, 16, 24, 36):
        taps.hits(bar, "....7.....4.6.4.5.6.7.8.", step=1 / 6)
    song.part("ride", Drum(hat), "drums", level=-44, pan=0.5, room=0.2, timing_ms=4).hits(9, "6.7.46.7", bars=8, step=0.5).hits(25, "6.7.46.7", bars=8, step=0.5)
    song.part("kick", Drum(soft_kick), "drums", level=-34, room=0.05).hits(9, "7...5...", bars=8, step=0.5).hits(17, "6....5..", bars=8, step=0.5).hits(25, "7...5.3.", bars=8, step=0.5)
    song.part("triangle", Drum(triangle), "drums", level=-46, pan=-0.5, room=0.4).hits(17, "6.......", bars=8, step=0.5)
    song.loudness_shape((1, -0.8), (9, 0.0), (17, -0.4), (25, 0.7), (33, -0.5))
    return song
