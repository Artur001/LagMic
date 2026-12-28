# How the game fits together

One place, one kind of server, no lobby: a server plays match after match, and whoever joins gets a ball at once.
That is why Roblox's own Join button, invites and parties simply work.

```
Loading → Play (hole 1) → HoleResult → Play (hole 2) → … → HoleResult → Podium (results + vote) → next match
```

## Ideas behind it

- **Own ball physics.** `Shared/Physics` simulates the ball at a fixed 120 ticks per second in plain Luau. Roblox's
  physics engine is not used. The same code runs on the server, on every client and in the tests.
- **Shared clock instead of positions.** A hole has an *epoch* (server time at tick 0). Moving obstacles are functions of the
  tick. Clients send shots ("tick 812, this way, this hard"), the server applies them at that tick, checks them, and tells
  everybody. The own ball reacts at once; others are shown a moment late and catch up. Details in `Shared/Netcode`.
- **The server builds nothing you can see.** Holes are data. Each client builds the scenery itself, moves the obstacles and
  draws the balls. The server only has invisible floors for the avatars.
- **State is attributes, events are remotes.** What is true right now is written to attributes, so late joiners need no
  special treatment. Remotes carry actions, ball messages and one-time news.

## Folders

| Path | In the game | What |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | rules, physics, netcode, catalog: no Instances, testable without Roblox (except `Content`, `Remotes`) |
| `src/server` | `ServerScriptService.Server` | `init.server.luau` loads every module in `Services/` |
| `src/client` | `StarterPlayerScripts.Client` | `init.client.luau` loads every module in `Controllers/`; `World/`, `UI/` and others are libraries |
| `src/first` | `ReplicatedFirst` | the loading screen; it arrives before everything else and may need nothing else |
| `assets` | `ReplicatedStorage.Content` | holes, props, courses, looks, art index (see CONTENT_FORMAT.md) |
| `content` | – | the Python course kit that writes `assets` |
| `sim` | – | the headless stand-in for Roblox used by the tests |

A **service** (server) or **controller** (client) is a ModuleScript that returns a table. All are loaded first, then every
`init()` runs (connect to others, must not wait), then every `start()` in its own thread. To add one, add a file; there is no
list to edit. If one fails, the others go on. Modules may require each other as long as it stays one-way:
`Racers`, `Channel` ← `Balls` ← `Match` ← everything else. The lower ones offer `Signal`s to listen to.

Epochs, deadlines and `PhaseEnds` are `workspace:GetServerTimeNow()` values.

### The first seconds

1. `src/first/Loading.client.luau` shows our name and a ball that rolls to the cup, drawn without a single picture.
2. The place arrives, `init.client.luau` starts the controllers. `Holes` builds the first hole, `Preload` fetches its meshes and
   pictures (`ContentProvider:PreloadAsync`), and `Curtain` tells the loading screen how far that is (its attribute `Share`). Icons, particle pictures, balls, hats and
   toys are fetched before anything uses them (`Preload.basics`, at most 4 s), course covers and patches after the curtain went up. What Roblox does not hand out is
   replaced by plain parts, see below.
3. The curtain goes up (attribute `Lifting`), and only then `Holes.opened` fires: the flight, the name of the hole and the music start
   when somebody can see and hear them. During the podium the clubhouse takes the place of the hole.

Nobody waits forever: 8 s after the hole began to load it opens with what is there, and 14 s after the place arrived the loading screen
goes away by itself, whatever is broken behind it. Later holes and the clubhouse are built and fetched while the one before is played.

## What everybody can read

### `ReplicatedStorage.Match` (attributes)

| Attribute | Meaning |
|---|---|
| `Phase` | `Loading`, `Play`, `HoleResult`, `Podium` |
| `PhaseEnds` | server time when it ends at the latest, 0 = no clock (somebody plays alone, or the room wants none) |
| `Hurried` | the clock of this hole was just shortened, because most people have finished |
| `Course`, `Mode` | ids of the running match (`Shared/Modes`) |
| `HoleCount`, `HoleNumber` | 9, 1..9. `Rules.golden(mode, HoleNumber, HoleCount)`: in Party the last hole counts double |
| `HoleId`, `NextHoleId` | for example `clover_3`; `NextHoleId` is `""` after the last hole until the vote is decided, then it is the first hole of the next course |
| `HoleSerial` | goes up with every hole this server plays; set last, so it is the signal that all the others are new |
| `HoleEpoch`, `Slot`, `Collisions`, `StrokeLimit` | tick 0; which of the two building sites (`Content.origin(slot)`); balls bump; strokes allowed |
| `GoesOn` | on the score card between two holes: everybody has seen enough, the next hole comes at once |
| `Card1Course`, `Card1Mode` … `Card3…` | podium: the vote cards. The first two show courses that were not among the last two, the third the same course and mode once more |
| `Voting`, `Winner` | podium: vote or host's choice; winning card, 0 while open |
| `RoomCode`, `HostId` | private rooms: the code to share, the UserId of the host; `""` and 0 in public servers. The code may follow a moment after the host |
| `HouseHoles`, `HouseClock`, `HouseStrokes`, `HouseBumps`, `HouseBots`, `HouseVoting`, `HouseFriends` | private rooms only, what the host has set: 3, 9 or 18 holes; clock 0 (off), 1 or 2 times the usual; `"mode"` or 6 to 20 strokes; `"mode"`, true or false for collisions; bots (they come however many people there are); vote instead of host's choice; friends of players may come in without the code |
| `NextCourse`, `NextMode` | private rooms only: what the host picked for the next match, `""` = nothing yet |
| `Tonight` | JSON list of `{ userId, name, wins }`, best first, at most 6: who won how often since this server started, only matches with at least two people. Missing until somebody has won, never saved |

### `ReplicatedStorage.Match.Field`

What lies on the lane in Party mode. Its attribute `Serial` is the `HoleSerial` it belongs to. Children have `Kind` (`"Box"` or `"Goo"`) and `Pos`
in the hole's own space; a box also has `Open`, goo has `Up` and `By` (whose it is).

### `ReplicatedStorage.Match.Racers`

One `Configuration` per player or bot. Its name is the racer's **id**, which is also the number of the ball.

| Attribute | Meaning |
|---|---|
| `UserId`, `DisplayName`, `Bot`, `Colour` | 0 for bots; name to show; colour number 1..12 (`Shared/Colours`) |
| `Status` | `Waiting` (joined too late, plays the next hole), `Playing`, `Holed`, `Limit`, `TimeUp`, `Skipped`, `Cut` (the host of the room went on) |
| `Since` | server time from which on this racer's own time counts on this hole; in Rush after the flight over the hole, or with the first hit |
| `Strokes` | on this hole |
| `Card`, `Total`, `ToPar`, `Place` | `Rules.unpackCard(Card)` gives outcome, strokes and score per hole (a letter each, `J` = was not there); a golden hole has a score of twice the strokes. Place 1 is leading, 0 = no score yet, or was not there for any hole. While a hole is played, whoever is still on it counts as if they needed par (in Rush: what missing the hole costs), so a hole in one brings somebody to the top at once |
| `Vote` | 1..3, 0 = not voted |
| `Idle` | no input for a while |
| `Level`, `Skin`, `Trail`, `Hat`, `Celebration` | ids from `Shared/Catalog` |
| `Item` | party item in the pocket, `""` = none |
| `FriendsHere` | how many of their Roblox friends are in this server |
| `Podium` | 1 to 3 on the steps in the clubhouse, otherwise 0 |
| `Title` | what somebody did best in this match: an id from `Shared/Titles`, for some with a number (`putt 38`); `Titles.read` gives the title and the words. `""` = none. Set when the match ends, cleared when the next one starts; robots never have one |
| `Help` | how much help the player wants: `big` (long aim preview, the cup pulls slow balls), `some`, `none`; a small mitten next to the name stands for `big`, a feather for `none`. What the cup really does is decided on the tee (`racer.pull`), so nobody can switch it on just before the last putt |

## Remotes (`ReplicatedStorage.Remotes`)

| Remote | Direction | Content |
|---|---|---|
| `Shot` | client → server | `Codec.shot` |
| `Ball` | server → client | `Codec` messages: operations, resting places, full state |
| `Snapshot` | both ways, unreliable | server: moving balls and other players' aim; client: own aim (`Codec.aim`) |
| `Action` | client → server | name, arguments. Fire and forget |
| `Request` | client → server → client | name, arguments → `ok, result or reason` |
| `Notify` | server → client | name, payload: news that is not state |

Server code uses `Channel.onAction`, `Channel.onRequest`, `Channel.tell`, `Channel.tellAll`. Client code uses `State.act`,
`State.request`, `State.told`. Every argument from a client is checked by the handler; the channel limits the rate.

| Action | Arguments | Handled by |
|---|---|---|
| `Ready` | serial: this client has loaded the hole, send all balls | Match |
| `Active` | sign of life, at most every 10 s while there is input | Match |
| `Reset` | put my ball back to where I hit it from | Match |
| `Restart`, `Skip` | only when alone | Match |
| `Vote` | card 1..3 | Match |
| `GoOn` | "I have seen the score card". When everybody who is awake has said so, the card goes after `Time.GO_ON` | Match |
| `React` | kind: `confetti`, `horn`, `clap`, `wave`, `dance`, `aww`. Four in a row, then one every four seconds | Gallery |
| `UseItem` | yaw (0..65535) | Items |
| `Settings` | table of changed settings | Data |
| `CancelTrip` | stop waiting for a place in a friend's game | Friends |
| `Friend` | userId, whether they are friends: a client noticed a change | Friends |

| Request | Arguments → result | Handled by |
|---|---|---|
| `Buy` | catalog key → nil | Data |
| `Equip` | kind, id or `""` → nil | Data |
| `ClaimMission` | mission number → coins | Rewards |
| `Board` | name, course? → `{ rows = { { userId, name, value, place } }, me = { value, place? }?, course? }`. Names: `Wins`, `Aces`, `Coins`, `WinsWeek`, `AcesWeek`, `CoinsWeek`, `Friends` (best rounds of friends on a course). `me.place` is missing below place 50 | Boards |
| `CreateRoom` | `{ course, mode }?` → nil (then teleports) | Rooms |
| `JoinRoom` | code → nil (then teleports) | Rooms |
| `JoinFriend` | userId → nil (then teleports) | Friends |
| `LeaveRoom` | nil → nil (then teleports to an open game) | Rooms |
| `Echo` | nil → `true` at once: the client measures its connection | Echo |
| `House` | table of changed room settings, `{ holes, clock, strokes, bumps, bots, voting, friends }` (host only) → nil | Rooms |
| `Host` | command, argument (host only): `"Next"` course mode, `"SkipHole"`, `"EndMatch"`, `"Kick"` userId | Rooms |

| Notify | Payload |
|---|---|
| `Profile` | the player's saved data as a client may see it (type `Profile` in `Shared/Profile`), after loading and after every change |
| `Reward` | `{ coins, reasons = { { text, coins } }, level?, match?, medal?, patches?, unlocked? }`; `match` is true for the reward of a whole match, which the podium shows; `unlocked` is a list of catalog keys |
| `React` | `{ id, kind }` |
| `Item` | `{ item, by, target?, pos?, yaw? }`: somebody used an item from `Shared/Items`; `"box"` = picked one up, `"stuck"` = rolled into goo |
| `Trip` | `{ state = "going" | "waiting" | "over", text }`: on the way to another server |
| `RoomInvite` | `{ code, name, userId }`: a friend in this server opened a room |
| `Toast` | `{ text, icon?, tone = "good" | "bad" | "info" }` |

## Server

| Service | Job | Offers |
|---|---|---|
| `Racers` | everybody who takes part | `list`, `of(player)`, `byId(id)`, `add(nil, name)` for bots, `remove`, `set(racer, attribute, value)`, `touch`, `people()`; signals `added`, `removed` |
| `Channel` | incoming calls | see above |
| `Balls` | the simulation of the current hole | `hole`, `mayShoot(racer, time?)` (set by Match: may they hit now, or at that server time), `of(racer)`, `tee`, `putBack`, `act(racer, kind, fields)`, `shoot(racer, direction, power)`; signals `struck(racer)`, `changed(racer, state)`, `stepped(clock)` |
| `Match` | phases, clock, cards, results, vote | `setup()`, `mode()`, `phase()`, `holeNumber()`, `house`, `chosen`, `cut`; signals `matchStarted(setup)`, `holeStarted(number, hole)`, `finished(racer, number, score)`, `holeEnded(number)`, `matchEnded(results, setup)` |
| `Data` | saved progress, shop | `get(player)`, `isLoaded(player)`, `saves()` (false: nothing is kept today), `change(player, function(profile) end)` (may run twice, so it must only change the profile), `earn(player, coins)`; signal `loaded(player, profile)` |
| `Rewards` | coins, medals, missions; the title of everybody at the end of a match (`Rewards/Deeds` counts, `Shared/Titles` chooses); who won tonight (`Rewards/Tonight`) | – |
| `Boards` | leaderboards | `add(userId, board, amount)`, `best(userId, course, strokes)` |
| `Friends` | who knows whom, joining friends. `Friends/Trips` moves people between servers. Every failed trip opens Roblox's own window "Teleport Failed", so a server without a free place says so in the shared list (`Rooms/Registry`), and whoever wants to go there waits until that is over | `friendsHere(player)`, `friendsOf(player)`, `together(a, b)`, `order(racers)` puts friends next to each other; signal `changed` |
| `Rooms` | private rooms and their host. Whoever the host sends away is moved to an open game; who does not go is disconnected after 20 s and cannot come back to this room | `isPrivate()` |
| `Bots` | practice opponents for somebody who is alone, and in rooms that switch them on (`Match.house.bots`). They let a person begin (up to 12 s). Beginners, people with lots of help and whoever just lost to them get gentle ones, the first match of all and two losses in a row bring clumsy ones | `wanted()`, `strongest()` |
| `Items` | party items and item boxes; whoever is last gets a second one a while after the first. Somebody last and three strokes behind the best finds the magnet first, and after that only items that help | `use(racer, yaw)` → ok, reason; giving one: `Racers.set(racer, "Item", id)`; signal `used(racer, id)` |
| `Echo` | answers so that clients can tell how good their connection is | – |
| `Gallery` | avatars: platform beside the hole, clubhouse, podium, reactions | `load(player)`; signal `reacted(racer, kind)` |
| `AudioReady` | finds our own sound files after the owner uploaded them and moves them to `ReplicatedStorage.OwnAudio` | – |

## Client

Work that happens every frame registers with `Frame.on(step, callback)`; the steps run in this order:
`Input` → `Simulate` → `World` → `Balls` → `Camera` → `Overlay`.

| Controller | Job | Offers |
|---|---|---|
| `State` | everything the server says | `get`, `watch`, `records`, `record(id)`, `me()`, `myId()`, `mine(attribute)`, `alone()`, `timeLeft()`, `act`, `request`; signals `racerAdded`, `racerRemoved`, `racerChanged(record, attribute)`, `told(name, payload)` |
| `Settings` | the player's settings | `get(name)`, `set(name, value)`, `watch(name, callback)` |
| `Holes` | loads and prepares holes, runs the ball simulation | `current` (`doc`, `course`, `data`, `world`, `origin`, `sim`, `built`), `clock(hole)`, `canShoot()`, `shoot(direction, power 0..1)` → whether the ball was hit, `aim(direction, power)` shows the others where we aim (call it every frame, power 0 ends it); signals `opened(hole)`, `closed(hole)`, `shot(power, hole)`: the own ball was hit just now, `happened(id, event, hole)`: everything that happens to a ball, at the moment it is seen. The practice ball: `practice` (a copy of `current` with its own `sim`, where it is alone), `played()` → that copy or `current`, `practise(place?, pull?)` puts the ball down, without a place it is gone. `shot` and `happened` fire for it too, with its hole and the id `PRACTICE` (-1): whoever counts something must leave it out |
| `Practice` | the ball for fun while others still play; it lives on this device only | `active`, `offered`, `begin()`, `stop()`, `putBack()`, `waitingFor()` → how many people still play and one of them; signal `changed` |
| `Balls` | balls, trails, hats, names | `position(id)`, `velocity(id)`, `preview(kind, id)` for the shop |
| `Camera` | where we look | `yaw`, `mode` (`Fly`, `Play`, `Watch`, `Free`, `Cup`, `Avatar`, `Show`), `watching`, `hidden` (the own ball is behind something), `direction()`, `project(point)`, `ballOnScreen()`, `shake(strength)`, `next(±1)` watches somebody else, `free()` free look on and off, `play()` back to the own ball, `home(tee?)` to the ball that is played now or back to watching, `show(function(t) return cframe, fov end, seconds, star)` (what stands in front of `star` becomes see-through), `endShow()`, `crowdAround(star)` returns a function that tells how much would hide the star from a camera on its way around it (for the moment after a hole in one; ask for a few ways per frame), `aside(share)` makes room for something that covers the right side; signal `changed(mode, watching)` |
| `Controls` | mouse, touch, gamepad, keyboard → shots | `aiming`, `power`, `locked` (menus set it); signals `notch(step)` 0 to 10 while pulling, `cancelled` |
| `Sounds`, `Music` | what we hear | `Sounds.play(name, { at \| part, volume, pitch, near }?)`, `Sounds.loop(name, { at \| part, volume, pitch, reach, fade }?)` → handle with `set(volume, pitch)`, `move(position)`, `stop()`. Names and mix: `Audio/Cues` |
| `Effects` | particles, flashes, celebrations | `Effects.play(name, position, { normal, speed, colour, scale, amount }?)` with names from `Fx/Recipes`, `Effects.celebrate(id, position, { scale, ace }?)` |
| `Weather` | the air of a course: pollen, snow, fireflies, effect markers of the scenery | `Weather.dress(built)` → function that undresses it, `Weather.air(name?)` |
| `Social` | friends, invites, rooms | `friends()`, `isFriend(userId)` (nil = not known yet), `canInvite()`, `invite(userId?)`, `addFriend(player)`, `trip`, `cancelTrip()`; signal `changed`, also when a friendship begins or ends |
| `Items` | what lies on the lane and what items look like | – |
| `Hud`, `Scores`, `Podium`, `Toasts`, `Menu` … | the screen | `Hud.calm`, `Hud.announcing()`, `Scores.show/hide/toggle`, `Toasts.show(text, icon?, tone?)` (`text` may be a function that says the words later, or nil when they are out of date; messages wait while the player aims), `Menu.open(page?)`, `close()`, `toggle()`, `isOpen()`, `covers()`, signal `changed(open)`; the player's saved data for all pages is in `UI/Pages/Store` (`profile`, `claimable()`, signal `changed`); the building blocks are in `UI/Kit` (with a README). `require(UI.Others)("Menu")` gives another controller or nil, without require cycles |
| `Connection` | says so when the connection is bad | `slow` |
| `Helper` | offers more or less help at the right moment, sounds as pictures, stamps for bold lines, the ghost of the own best round | `setHelp("big" \| "some" \| "none")`, `nextHelp()`, `isAsking()` (a question is on the screen). How much the aim line shows on this hole: `Aim/PreviewLevel` (`current`, signal `changed`); the pictures of mitten and feather: `Helper/Marks` |
| `Clubhouse` | the podium scene and walking around | `built`, `open`, `course` (its light, music and air), `walk()` ends the picture of the winners, `makeRoom(free)` moves them into the part of the screen that the cards leave free; signals `opened(built)`, `closed()`. `Avatars/Signs` shows names and titles above the heads in place of Roblox's names; while the camera shows the winners only they wear one, on a phone in turn. Avatars: `Avatars.root(player)`, `react(id, kind)`, `cheer(step)`, `applaud()` |

`Device` knows what we play on: `screen` (`Phone`, `Tablet`, `Computer`, `TV`, `Headset`), `input` (`Touch`, `Mouse`, `Gamepad`), `vr`,
`nameOf(button)`, `pictureOf(button)`, signal `changed`. In a headset `Aim/Seat` decides where we sit. See `PLATFORMS.md`.
`Aim/Room` knows where buttons and cards leave room on the screen (`look(overlay)`, `free(left, top, right, bottom)`); the sign over the cup and the guide's
sentence use it. It looks at the visible children of `Root` in the screens `Hud` and `HudTop`: a new ScreenGui has to be added to its `SCREENS`.
`Aim/BoldLine` draws the golden stitches on the tee.

**Where something is on the screen.** The camera draws behind the notch of a phone and `FieldOfView` counts for the whole screen, but `Camera.ViewportSize` and
the viewport functions leave the notch out, and `AbsolutePosition` and touches count from the corner of Roblox's own buttons. So what lies on the picture (ring, hand,
sign over the cup) uses the size of `GuiService:GetInsetArea(Enum.ScreenInsets.None)`, `Camera.size()`; what has to fit on the screen (`UI/Kit/Screen`, `Device`) uses `ViewportSize`.

`Shared/Mastery` knows the bold line of every hole (`solver.bold` in the hole file, otherwise one below par), counts the stamps in a profile (`stamps`) and knows which holes
somebody has finished before (`known`).

**What Roblox does not hand out.** Uploads that are still being checked, or were refused, are invisible to everybody but the owner. `Preload` asks for each piece, and 1.5 s later once more
for those that were refused or timed out. What stays refused is withdrawn (`library:withdraw`): `library:has` says no, and the plain parts stand in as if the piece had never been imported.
Things that somebody looks at already (icons, effects, balls, a hole that is played) do not wait for the second round or for the rest of the list: they are taken out within a quarter of a second
after their own refusal, and come back for later if the second answer has them. At every podium `Preload.again` asks for everything that is withheld, and what has been approved in the meantime
comes back (`library:giveBack`). At the same time `Preload.ahead` fetches the first holes of all three vote cards, about 80 meshes and 3 MB each.

`library.changed` fires with every change and says how many pictures were among it, `library.edition` counts the changes. Whoever keeps finished things either compares the edition before using
them (`PropCache`, templates of figures) or listens to the signal: balls and hats are made again only if they would look different now (`Figures.isCurrent`), particle emitters whenever pictures
have changed, icons as long as the first answer about their sheet is due (`Art.settle`).

A hole or the clubhouse that was built too early is built again (`built:again`), in place, while people play: with the same simulation, and the land and the water stay (`built:destroy(true)`).
`Holes.rebuilt` and `Clubhouse.rebuilt` tell everybody who holds something of the first version (weather, sounds, camera).

The icons are one sheet of pictures (`content/textures/icons.py`). Where each one is on it stands in `assets/images/icons.json`, in the place as `Content.Icons`; an icon that is not in that
list, and all of them while the sheet is missing, are drawn from plain shapes (`UI/Kit/Shapes`).

Libraries: `Art.get()` (the one `World/ArtLibrary` of this client: our meshes, looks, pictures and icons as far as they were imported; waits until `Preload.basics` is through, `Art.get(true)` does not),
`World/` (HoleBuilder, TerrainBuilder, Theme), `UI/Kit`, `Quality` (how much this device can take: 1 low, 2 medium, 3 high; signal `changed`).

## The life of a shot

1. `Controls` turns input into direction and power and calls `Holes.shoot`. The own ball moves in the next frame.
2. The message goes to the server with the tick. `Balls` checks with `Match` whether the racer may play, then
   `SimServer.shoot` goes back to that tick, checks that the ball could be hit, applies it and tells everybody.
3. Every client applies the same operation. For the shooter nothing changes; the others see the ball start and catch up.
4. While balls move, snapshots 15 times a second correct tiny differences. When one stops, its place is sent reliably.
5. `Holes.happened` reports bounces, splashes, the cup … on every client when they are *seen*. Sounds and effects hang on it.
6. The server notices that the ball sank, writes the score to the racer's attributes, and the banner appears.

## Fair play, in numbers

All of it is in `Shared/Rules` (pure functions), `Shared/Config` (`Time`) and `Services/Match`.

- **Clock:** 45 s + 15 s for every stroke of par (Party 60 + 15, Rush 30 + 10), after 4 s to look at the hole. None for somebody who is alone, or in rooms
  that want none; then a hole ends only after five minutes without any input.
- **Rush:** everybody's own clock starts with their first hit, at the latest after those 4 s. For somebody who joins in the middle of a hole it
  starts after 10 s, so that loading costs nothing.
- **Hurry:** when two thirds have finished, or only sleepers are left, the others get 35 s. Rooms with another clock are not hurried. Who still slept at the
  end of a hole is not waited for on the next one until they touch something.
- **Time is up:** strokes so far (at least par) + 2. Only who never hit the ball gets the most. A ball that still rolls may finish (5 s), and a shot that was made
  in time may arrive 0.6 s late.
- **Late, left, or cut by the host:** par + 1, or strokes so far + 1 if that is more, so leaving a hole never pays. Coming back gives the old card, strokes and
  clock back; whoever had no strokes left is finished at once.
- **Help** counts as it is when somebody hits the ball for the first time on a hole. The saved setting arrives a moment after the player and still counts for the
  first hole.
- **Places:** whoever was there for fewer than half of the holes stands behind the others; whoever was there for none has no place.
- **Coins and wins** go by the place on the podium, never by the sum of strokes.
- **The host's choice** in a room waits for the next vote if everybody has voted before the host picked something.
- **Robots:** what they can do changes only between matches. In our model a child with some help comes first in 12 to 26 % of the matches against two gentle ones,
  depending on the course, and in 50 to 72 % against two clumsy ones.
- **World boards:** nothing from a match with lots of help. A best round is a whole course in one match (Classic or Party) with every hit that was made, also
  those before a restart.

## Rules of the house

- The server decides everything that counts: strokes, scores, coins, purchases, items. Clients only predict pictures.
- Never trust or repeat text from players. There is no custom chat; reactions are wordless.
- No paid random items, nothing that looks like gambling.
- Saved data can be missing, Studio can have no API access, a request can fail: the game goes on and says so quietly.
- Saved data may come from a newer version of the game (somebody publishes an old file again): fields, settings and numbers we do not know are kept, not
  dropped.
