# Every device

The game is one and the same everywhere, and friends on different devices play in the same match. The game looks at the device in
use (`src/client/Device.luau`) and shows the right size, the right buttons and the right help. Somebody who connects a keyboard or a
gamepad to a tablet can use it at once, in the middle of a match.

## How to play on what

| Device | Shoot | Look around | Good to know |
|---|---|---|---|
| Phone | touch anywhere near the ball, pull back, let go | one finger beside the ball, two fingers zoom | buttons are where the right thumb is; nothing lies under the notch or Roblox's own buttons |
| Tablet | same | same | more names and words are shown |
| PC, Mac with a mouse | press, pull back, let go | right button, wheel zooms | right click or Esc takes a shot back |
| Laptop with a trackpad | press, pull back, let go | hold **Shift** and move, two fingers zoom | no right button needed |
| Only a keyboard | arrows aim, hold **Space** for more power, let go to hit | arrows | **S** takes power away. **M** menu, arrows and Enter in it, **G** cheer (1 to 6), **F** look, **1 to 3** vote, **Tab** score card |
| Xbox, PlayStation, any gamepad | hold **A** (Cross), pull the left stick back, let go of **A** | right stick | D-pad down menu, D-pad up cheer, **B** (Circle) always goes back, **X** (Square) held puts the ball back |
| VR headset | hold **A**, pull the left stick or your right hand back, let go | your head; right stick turns in steps of 30 degrees | the hole stands in front of you like a big toy |

Small signs on the buttons show the key, or the button of the gamepad that is really connected.
Alone on a hole: hold **T** (D-pad left) to start it again, **N** (D-pad right) to skip it. A short press does nothing but say so.

## What changes by itself

| | |
|---|---|
| **TV** | everything is larger, 5 % of the edge stays free, one button is always selected and has a thick blue frame. The chat window is off, because nobody types on a TV |
| **Weak devices** | the game starts with less on phones and measures how many pictures per second it gets. On the lowest level: no shadows from small things, fewer decorations, particles and voices, flat water, no clouds or glow. Never more than two holes exist at the same time. Measured: a hole is at most 900 parts and 150,000 triangles; weather and scenery keep 30 to 80 particles alive on the lowest level, 80 to 240 on the highest |
| **Headset** | the view never moves by itself: no flight over the hole, no shaking, no zoom. It stands behind the ball while it rolls. When the ball would get lost, the picture gets dark for a moment and you are at the next place. The power stands in the air above the ball |
| **Bad connection** | "Slow connection" appears at the top left and goes away again. Shots are not lost and count once. A phone that slept comes back into the running match |
| **Less transparency, larger text, less motion** | what players set in Roblox's own settings is respected |
| **No chat, no invites** | everything works without chat; cheers are pictures. If Roblox does not let a player invite, the button says so and names the other way: friends can join from the profile |
| **In the way** | players on the platform become see-through when they stand between you and your ball |

## What was tested, and how

There is no Roblox on the machine where the game was made. It ran in our own simulator (`sim/`), which behaves like Roblox as
far as its documentation says. `tests/platforms.spec.luau` repeats most of this in about a minute.

| What | How |
|---|---|
| Small phone 667 x 375, phone with a notch 851 x 392, tablet 1180 x 820, PC 1280 x 720 and 3440 x 1440, TV 1920 x 1080, headset | whole matches with virtual fingers, mouse, keys and gamepads; we looked at pictures of the main screens, and a program looked for texts that are cut off, things outside the screen and buttons too small for a finger |
| Keyboard and gamepad connected to a tablet in the middle of a match | simulated |
| Time per picture, 12 balls rolling, lowest level | about 0.8 ms for our scripts, 1.2 ms together with the simulator's own work. A cheap phone is roughly six times slower: 4.5 to 7 ms. That is an estimate, and it says nothing about the graphics chip |
| 0.3 s delay with 8 % loss, 3 s without a connection, phone asleep for a minute | simulated: every shot counted once, nobody got stuck |

**Not tested, because it needs the real thing:**

- **A headset.** How Roblox places our buttons in the room is not written in its documentation. The size of the toy, the comfort and
  the pull with the hand are set by calculation. If it does not feel right: `SCALE`, `BACK` and `UP` in `src/client/Aim/Seat.luau`,
  `FULL` in `src/client/Aim/HandPull.luau`.
- **A console.** Rumble, the pictures of the buttons and the edge of a real TV.
- **A cheap phone.** The graphics chip and the heat after half an hour.
- Studio can show most of it: **Test > Device** switches between phones, tablets, consoles and a headset.

## What you have to set once

1. **Playable devices.** In Studio: **File > Experience Settings > Basic Info > Playable Devices**. Tick all: computer, phone,
   tablet, console, VR. Before you open the game for strangers, let somebody with a headset play one match. If it does not feel right, untick VR.
2. **Screen direction** is already set: landscape, both ways round.
3. **Questions about the content** (Creator Dashboard > your game > questionnaire). The first question is about age-restricted content:
   **No**. If Roblox asks for more, this is what is in the game:

   | Question about | True answer |
   |---|---|
   | Violence, blood | none. Balls bump into each other, party items push balls or make them slow |
   | Frightening things | a cheerful ghost house (Midnight Manor), nothing jumps at you |
   | Gambling, random items for money | none. Coins are earned by playing; every item in the shop has a fixed price and is shown before |
   | Purchases with Robux | none |
   | Rude jokes, romance, alcohol, tobacco | none |
   | Players talking to each other | only Roblox's own chat, which follows Roblox's rules for each age |

   Answer what you see on the screen; the questions change from time to time.
4. **Children under 16** can only find the game after Roblox's extra steps, see `SETUP.md`, step 5.
