# Fun for every age

A child of six who cannot read yet, a parent who plays once a week and somebody who wants the perfect round play the same
holes in the same match. This page says how that works, where it is in the code, and how well it works.

## Three levels of help

| | Lots of help | A little help (usual) | No help |
|---|---|---|---|
| Aim line | the whole way, until the ball stops | until shortly after the first bounce, fades | a short arrow, only the direction |
| At its end | a ghost ball: it smiles when the ball drops, looks surprised when it gets lost | | the point of the arrow |
| Power | lights on both sides of the ring swell at the power that reaches the cup | | |
| Cup | pulls a little from 4 studs away | | |
| Sign above the cup | hops until the ball is near | only before the very first hit | only before the very first hit |
| Clock | small and grey | golden in the last ten seconds | golden in the last ten seconds |
| Next to the name | a mitten | | a feather |

The level is changed with one tap: in the settings, or with the button in the own row of the score card. On the tee it counts
at once, after the first hit from the next hole on; both places say so. Lots of help is not for the leaderboards.

Code: `src/client/Aim/Preview*.luau` (line, end of the line, lights, sign above the cup, level), `Controls` puts them together.

## The game notices

`src/client/Controllers/Helper` watches the own holes. Out of strokes, twice in a row four over par or more, or 25 seconds on
the first hole without a hit: one card with a picture and two big buttons asks "Some help? You will see where your ball
goes!". Three holes in a row at par or better with lots of help: "You are getting good! Try a bit less help?". There is at
most one card per match, and none at all after somebody has said no twice. The card makes room for the score card and the
menu, and disappears when somebody starts to aim.

## Without reading

What somebody sees who cannot read, on the first hole:

| Moment | What explains it |
|---|---|
| The hole | the camera flies to the cup and back; the number is big, the flag is an icon |
| Where to? | a round sign with a flag hops above the cup and points at it |
| How? | after three seconds a hand touches the ball, pulls back and lets go, again and again |
| How hard? | the ring fills, a tone rises, the line grows |
| Did it work? | the flag swings, confetti, applause, the ribbon |
| What now? | the camera moves on by itself; nobody has to press anything between two holes |
| It was too hard | the card with the mitten; the green button with the tick is the friendly one |

Found and fixed on this walk: the hand came only after eight seconds, its sentence lay under the "Restart" button on phones, and
nothing showed where the cup was when it is far away and small. Still words only: the hint of a hole (nice to have, never
needed), the names of the menu pages (each has an icon) and the names of things in the shop (each has a picture).

## Calm

The clock never turns red, never blinks and never jumps. Three over par or more is "You made it!", not a number with a name. Out
of strokes or out of time is "Good try!". Strokes over par are bronze, not red. Private rooms can be "Relaxed" or have no clock.

## A good evening for everybody

- **Waiting is playing.** Good players are done after ten seconds, a small child needs a minute, and nobody should hurry the child. So whoever
  has finished may play the hole again with a ball of their own until the others are in: "Play on for fun". Nothing of it counts, and nobody
  else sees it. On the score card the green arrow says "seen enough"; when all have pressed it, the next hole comes at once.
- **Something to tell.** At the podium every person gets one title for something they really did, the winner and the last one: "Longest putt:
  38 studs", "Splash champion", "Never gives up". `src/shared/Titles.luau` has them all and the rule that shares them out.
- **Robots let people win.** Whoever plays alone meets two robots. In the first match of all and after two lost ones they have two left hands: then a
  child with a little help comes first in 50 to 72 % of the matches, depending on the course. Against the gentle ones, who come for beginners, for
  people with lots of help and after a lost match, it is 12 to 26 %. The good ones wait until somebody has reached level 5.
- **Party is on the side of the last one.** Three strokes behind the best, one only finds things that help, first of all the magnet; and the
  last one gets a second item on every hole. The last hole counts double.
- **Once more!** One of the three cards at the vote is always the same course again.

## Something to master

- **Medals** for whole courses.
- **The bold line** of every hole: one stroke where a fair ace exists, otherwise the fewest strokes known, but at least two
  (`solver.bold` in the hole file). The card at the start of a hole names it, whoever equals it sees the stamp come down. Whoever
  has finished a hole before and has no stamp yet sees golden stitches on the tee and a golden notch on the power ring: that is
  the line. `src/shared/Mastery.luau` has the rules.
- **The ghost** of the own best round of a hole rolls along when one plays alone (settings, "Play against a ghost of my best
  round"). Only the hits are kept; the simulation is exact and rolls them again. It is remembered until one leaves the server.

## Eyes, ears, hands

- **Colour** never stands alone: names at the balls, a tick or a cross in the score card, numbers next to the pips.
- **Sounds as pictures** (settings): cheers, horns, items, the last ten seconds, and at the edge of the screen a ball that drops,
  splashes or flies out of a cannon somewhere else, on the side where it happens. The face of the player is in the corner.
- **Hands**: one finger or one button is enough (aim, then hit with a button), there are buttons for left-handers and a
  sensitivity from half to double. On a gamepad the left hand alone plays with L2 and the left stick; the right hand alone with the
  right stick and A, with the setting "Aim first, then hit with a button".
- **Movement**: "Less movement on the screen", or the same setting of the device, stops hopping signs, shaking and swinging.
- **Flashes**: lights swell and fade; nothing large blinks.

## Does it work?

Simulated players play all 45 holes by the rules and the clock of Classic, 60 rounds per hole and level of help:

- *Child*: 8 degrees off, 25 % too hard or too soft, plays by eye.
- *Casual adult*: 1.6 degrees and 6 %, tries a few shots in the head. *Expert*: 0.7 degrees and 3 %, knows the banks. These are
  the same players that the pars are made with.

Average strokes per hole (10 for a hole that is not finished):

| | No help | A little help | Lots of help |
|---|---|---|---|
| Child | 4.54 | 4.04 | **3.05** |
| Casual adult | 2.19 | **2.04** | 1.74 |
| Expert | **1.83** | 1.67 | 1.48 |

A child with lots of help needs 1.01 strokes per hole more than a casual adult with the usual help; the goal was 1.5. By course:
Clover Hills 0.7, Midnight Manor 0.8, Frosty Hollow 1.0, Cannonball Cove 1.2, Neon Nebula 1.4. It finishes 99.6 % of all holes, without
any help 98 %.

What is behind these numbers, honestly: nobody has measured real children. Somebody who sees a line is assumed to pull back and
forth, to keep the best of three looks and then to have 30 % of the usual error left in the hand that lets go. With the short
line only the direction gets better that way. A child that never looks at the line and only profits from the cup that pulls needs
4.16 strokes, a little less than without any help. The line does the work, not the cup.

The largest gap between a child with help and an adult is on Ring Road (nebula_4) with 3.2 strokes; then come Meteor Belt (nebula_8), Three Mills
(clover_8), The Icicle Organ (frost_8) and Robot Works (nebula_5) with a little over 2. Three Mills is also the hole that a child without help
fails most often, one time in seven.

`rosim tests/ages_players.luau 60 clover_1 clover_2` makes these numbers again, `tests/ages.spec.luau` checks the goal on the small
test courses.
