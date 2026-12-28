"""Manor: tiptoeing through a pop-up haunted house. C minor, swung, theremin over pizzicato, funfair organ, bones and a music box.

A  (1-8)    theremin sings the motif at half speed over a bass that creeps down, a clock ticks
A' (9-16)   climbs higher and comes home, a low clarinet follows, music box echoes
B  (17-24)  the organ starts a funfair in F minor, xylophone bones answer
C  (25-32)  the ghosts are nice after all: music box lullaby in E flat, choir
A" (33-40)  theremin and organ together, the bones run along
Tag (41-48) the motif sneaks from pizzicato to bones to clarinet to music box and out of the door
"""

from ..arranging import bass, chords, pad
from ..instruments.bars import MUSIC_BOX, XYLOPHONE
from ..instruments.drums import Drum, brush_tap, clock_tick, cymbal_swell, shaker, soft_kick, timpani, toy_snare, triangle, woodblock
from ..instruments.ensembles import CHOIR_OH, SOFT_STRINGS
from ..instruments.keys import PIPE_ORGAN
from ..instruments.plucked import BASS_BODY, PIZZICATO, PIZZICATO_BODY, UPRIGHT_BASS
from ..instruments.voices import CLARINET, THEREMIN
from ..score import Song

E_FLAT = 3  # C minor uses the notes of E flat major


def compose() -> Song:
    song = Song("manor", bpm=120, bars=48, swing=0.6)
    song.harmony(1, "Cm G/B | Cm7/Bb | Eb Bb/D | F7/A | Abmaj7 | Dm7b5 G7 | Cm/Eb Ab | G7")
    song.harmony(9, "Cm G/B | Cm7/Bb | Eb Bb/D | F7/A | Abmaj7 | Dm7b5 G7b9 | Cm/G G7 | Cm")
    song.harmony(17, "Fm | Cm | Fm | Cm | Db | Cm/G | Ab7 | G7")
    song.harmony(25, "Eb | Bb/D | Cm7 | Gm7 | Ab | Eb/G | Fm7 Bb7 | G7")
    song.harmony(33, "Cm G/B | Cm7/Bb | Eb Bb/D | F7/A | Abmaj7 | Dm7b5 G7b9 | Cm/G G7 | Cm")
    song.harmony(41, "Cm | Fm6 | Cm | Fm6 | Ab7 | G7 | Cm Ab7 | G7")

    theme = "c5:1.5>~ eb5:.5~ d5:1.5~ g5:.5~ | eb5:3 r:1 | eb5:1.5>~ g5:.5~ f5:1.5~ bb5:.5~ | a5:3 r:1 "
    theme_again = """
        c5:1.5>~ eb5:.5~ d5:1.5~ g5:.5~ | eb5:2 g5:1.5 r:.5 | eb5:1.5>~ g5:.5~ f5:1.5~ bb5:.5~ | a5:2~ c6:1.5 r:.5 |
        c6:1.5>~ bb5:.5~ ab5:1~ g5 | f5:1.5~ g5:.5~ ab5:1~ f5 | eb5:1.5~ d5:.5~ c5:1~ b4 | c5:3 r:1 """
    ghost = song.part("theremin", THEREMIN, "lead", level=-21, pan=0.1, room=0.4, timing_ms=10, lag_ms=6)
    ghost.line(1, theme + "| ab5:1.5>~ g5:.5~ f5:1~ eb5 | d5:1.5~ eb5:.5~ f5:1~ d5 | eb5:1.5~ d5:.5~ c5:1~ ab4 | g4:2.5 r:1.5 ")
    ghost.line(9, theme_again, velocity=0.74)
    ghost.line(33, theme_again, velocity=0.8)
    ghost.line(46, "r:2 g4:1.5~ b4:.5~ | c5:2 r:2 ", velocity=0.5)

    organ = song.part("organ", PIPE_ORGAN, "lead", level=-21.5, pan=-0.12, room=0.34, timing_ms=6, eq=(("lowcut", 180), ("high", 5000, -3)))
    organ.line(17, """
        f5:.5' g5' ab5:1 c6:.5' ab5' f5:1 | eb5:.5' f5' g5:1 c6:.5' g5' eb5:1 | f5:.5' g5' ab5:1 c6:.5' db6' c6:1 | c6:.5' bb5' g5:1 eb5:1.5 r:.5 |
        f5:.5' g5' ab5:1 db6:.5' ab5' f5:1 | eb5:.5' f5' g5:1 c6:.5' g5' eb5:1 | c6:.5' bb5' ab5:1 gb5:.5' ab5' c6:1 | b5:1.5> g5:.5' d5:1 r:1 """, velocity=0.76)
    organ_left = song.part("organ left hand", PIPE_ORGAN, "chords", level=-28, pan=-0.3, room=0.3, timing_ms=6, eq=(("lowcut", 200), ("high", 3000, -5)))
    chords(organ_left, 17, 8, "..7...7.", 53, 70, voices=3, length=0.35, avoid=(organ,))
    chords(organ_left, 33, 8, "8...7...", 51, 67, voices=3, velocity=0.7, avoid=(ghost,))
    chords(organ_left, 45, 1, "8...5...", 55, 70, voices=3, length=0.5)

    bones = song.part("xylophone", XYLOPHONE, "counter", level=-26.5, pan=0.45, room=0.3, timing_ms=6)
    bones.line(17, """
        r:4 | r:2 r:.5 g5:.5 c6 eb6 | r:4 | r:1.5 eb6:.5 d6 c6 bb5 g5 | r:4 | r:2 r:.5 g5:.5 c6 eb6 | r:4 | r:.5 d6 b5 g5 f5 d5 b4 g4 """, velocity=0.72)
    bones.line(33, """
        r:.5 g5 eb6 c6 b5 g5 d5 g5 | bb5:.5 g5 eb5 g5 bb5 c6 eb6 c6 | bb5:.5 g5 eb5 g5 bb5 f5 d5 f5 | a5:.5 f5 c5 f5 a5 c6 eb6 c6 |
        ab5:.5 c6 eb6 c6 ab5 eb5 c5 eb5 | f5:.5 ab5 c6 ab5 b5 d6 f6 d6 | eb6:.5 c6 g5 eb5 f5 d5 b4 d5 | c5:.5 g5 c6 eb6 g6:1 r:1 """, velocity=0.55)
    bones.line(42, "f5:.5> ab5 g5 c6 ab5:1 r:1 | r:4 | r:2 r:.5 c6:.5 ab5 f5 | c6:.5 gb5 eb5 c5 r:2 | b5:.5 f5 d5 b4 r:2 | c5:.5> eb5 d5 g5 eb5:1 gb5:.5 c6 ", velocity=0.72)

    box = song.part("music box", MUSIC_BOX, "lead", level=-21.5, pan=0.02, room=0.42, timing_ms=10, eq=(("high", 6000, -5),))
    box.line(25, """
        eb5:.75> g5:.25 f5:.75 bb5:.25 g5:2 | f5:1.5 g5:.5 d5:2 | c5:.75> eb5:.25 d5:.75 g5:.25 eb5:2 | d5:1.5 eb5:.5 bb4:2 |
        c5:1 eb5 ab5 c6 | bb5:1.5 ab5:.5 g5:2 | ab5:1 g5:.5 f5 d5:1 f5 | g5:1.5 f5:.5 d5:1 b4 """, velocity=0.78)
    echo = song.part("music box echo", MUSIC_BOX, "counter", level=-30, pan=0.5, room=0.5, timing_ms=12, eq=(("high", 6000, -5),))
    echo.line(10, "r:2 eb6:.5 d6 g6 eb6 | r:4 | r:2 f6:.5 c6 a5 c6 ", velocity=0.5)
    echo.line(16, "c6:.5> eb6 d6 g6 eb6:1 r:1 ", velocity=0.55)
    echo.line(25, """
        r:2 bb5:.5 eb6 g6 bb6 | r:2 f6:.5 d6 bb5 f5 | r:2 g5:.5 c6 eb6 g6 | r:2 d6:.5 bb5 g5 d5 |
        r:4 | r:2 eb6:.5 g6 bb6 g6 | r:2 f6:.5 d6 ab5 f5 | r:4 """, velocity=0.42)
    echo.line(44, "f6:.5> ab6 g6 c7 ab6:1 r:1 ", velocity=0.6)

    shadow = song.part("clarinet", CLARINET, "counter", level=-26.5, pan=-0.35, room=0.32, timing_ms=9)
    shadow.line(9, """
        r:2 g4:1~ b4 | bb4:2~ g4:1.5 r:.5 | r:2 bb4:1~ d5 | c5:2~ f4:1.5 r:.5 | eb4:2~ c4 | f4:1.5~ eb4:.5 d4:2 | g4:2 f4 | eb4:3 r:1 """, velocity=0.6)
    shadow.line(33, """
        g4:2.5~ b4:1 r:.5 | bb4:2~ g4:1.5 r:.5 | bb4:3 r:1 | c5:2~ f4:1.5 r:.5 | eb4:2~ c4 | f4:1.5~ eb4:.5 d4:2 | g4:2 f4 | eb4:3 r:1 """, velocity=0.62)
    shadow.line(43, "c4:.5> eb4 d4 g4 eb4:1 r:1 | r:4 | r:2 gb4:.5~ eb4 c4 ab3 | g3:2 r:2 ", velocity=0.8)

    plucks = song.part("pizzicato", PIZZICATO, "chords", level=-26, pan=-0.38, room=0.28, timing_ms=7, eq=PIZZICATO_BODY + (("peak", 2300, 5, 0.7),))
    chords(plucks, 1, 7, "..7...7.", 53, 70, voices=3, length=0.35, avoid=(ghost, shadow))
    plucks.line(8, "r:1 g4:.5' ab4' b4' c5' d5' f5' ", velocity=0.75)
    chords(plucks, 9, 8, "..7...7.", 53, 70, voices=3, length=0.35, avoid=(ghost, shadow))
    chords(plucks, 25, 8, "6.......", 53, 70, voices=3, length=0.35, velocity=0.8, avoid=(box,))
    chords(plucks, 33, 8, "..8...8.", 53, 70, voices=3, length=0.35, avoid=(ghost, shadow))
    plucks.line(41, "c4:.5'> eb4' d4' g4' eb4:1' r:1 | r:4 | r:4 | r:4 | r:4 | r:2.5 g4:.5' b4' d5' | c4:.5'> eb4' d4' g4' eb4:1' c5:.5' gb4' | r:1 g4:.5' ab4' b4' c5' d5' f5' ", velocity=0.85)

    low = song.part("bass", UPRIGHT_BASS, "bass", level=-23.5, room=0.1, timing_ms=6, eq=BASS_BODY)
    bass(low, 1, 7, "R:1 r:1 5:1 r:1", E_FLAT, low=31)
    low.line(8, "g2:.5 r:1.5 d2:.5 r g2 b2 ")
    bass(low, 9, 7, "R:1 r:1 5:1 a:1", E_FLAT, low=31)
    low.line(16, "c3:.5 g2 eb2 g2 c2:1 c3:.5 e2 ")
    bass(low, 17, 7, "R:1 r:1 5:1 r:1", E_FLAT, low=31, velocity=0.78)
    low.line(24, "g2:1 f2 d2 b1 ")
    bass(low, 25, 7, "R:3 5:1", E_FLAT, low=31, velocity=0.6)
    low.line(32, "g2:2 d2:1 g2:.5 b2 ", velocity=0.66)
    bass(low, 33, 7, "R:1 5:1 3:1 a:1", E_FLAT, low=31, velocity=0.78)
    low.line(40, "c3:.5 g2 eb2 g2 c2:1 r ", velocity=0.8)
    bass(low, 41, 6, "R:0.5 r:1.5 5:0.5 r:1.5", E_FLAT, low=31)
    low.line(47, "c2:.5 r:1.5 ab2:.5 r:1.5 | g2:.5 r:1.5 g2:.5 r b2 d3 ", velocity=0.7)

    choir = song.part("choir", CHOIR_OH, "pad", level=-29, room=0.45, eq=(("lowcut", 180),))
    pad(choir, 25, 8, 55, 72, velocity=0.6, avoid=(box,))
    pad(choir, 33, 8, 55, 70, voices=3, velocity=0.55, avoid=(ghost, shadow))
    strings = song.part("strings", SOFT_STRINGS, "pad", level=-31, pan=0.1, room=0.36, eq=(("lowcut", 170), ("high", 4500, -4)))
    pad(strings, 9, 8, 53, 70, voices=3, velocity=0.5, avoid=(ghost, shadow))
    pad(strings, 25, 16, 53, 70, voices=3, velocity=0.6, avoid=(ghost, box, choir))

    clock = song.part("clock", Drum(clock_tick), "drums", level=-36.5, pan=0.45, room=0.35, timing_ms=0, touch=0.02)
    for bar in [*range(1, 17), *range(33, 49)]:
        clock.line(bar, "c4:1 a3 c4 a3 ", velocity=0.7)
    song.part("brush", Drum(brush_tap), "drums", level=-37, pan=0.12, room=0.25, timing_ms=5).hits(9, "..6...6.", bars=8, step=0.5).hits(33, "..7..37.", bars=8, step=0.5)
    song.part("toy snare", Drum(toy_snare), "drums", level=-38, pan=0.1, room=0.25, timing_ms=5).hits(17, "..7...7.", bars=7, step=0.5).hits(24, "..7..356", step=0.5)
    blocks = song.part("woodblock", Drum(woodblock), "drums", level=-36, pan=-0.5, room=0.3, timing_ms=6)
    for bar in (4, 12, 20, 36):
        blocks.line(bar, "r:2.5 c5:.5 g4 c5 ", velocity=0.6)
    blocks.line(16, "r:3 c5:.5 g4 ", velocity=0.6).line(45, "r:3 g4:.5 c5 ", velocity=0.6)
    song.part("kick", Drum(soft_kick), "drums", level=-32, room=0.05).hits(9, "7...6...", bars=16, step=0.5).hits(33, "8...6...", bars=8, step=0.5)
    song.part("timpani", Drum(timpani), "drums", level=-35, pan=-0.2, room=0.35).line(16, "c2:1 r r r ", velocity=0.7).line(24, "g2:1 r g2:.5 g2 g2:1 ", velocity=0.7).line(40, "c2:1 r r r ", velocity=0.8)
    song.part("shaker", Drum(shaker), "drums", level=-42, pan=-0.6, room=0.25, timing_ms=6).hits(17, "5.6.5.67", bars=8, step=0.5).hits(33, "5.7.5.76", bars=8, step=0.5)
    song.part("triangle", Drum(triangle), "drums", level=-44, pan=0.6, room=0.4).hits(25, "5.......", bars=8, step=0.5)
    song.part("cymbal", Drum(cymbal_swell), "drums", level=-42, pan=0.2, room=0.35).line(32, "r:2 c4:2 ", velocity=0.7)
    song.loudness_shape((1, 0.0), (9, 0.0), (17, 0.0), (25, -0.5), (33, 0.3), (41, 1.0))
    return song
