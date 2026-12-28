# From the file to playing with your friends

You need a PC or Mac, [Roblox Studio](https://create.roblox.com/) (free) and your Roblox account. Do the steps in this order.

| Step | What for | How long |
|---|---|---|
| 0 and 1 | look at the game | 5 minutes |
| 2 | put it online, only for you | 10 minutes |
| 3 | bring in the real models, textures and pictures | about 30 minutes, once |
| 4 | play with up to 10 friends | 5 minutes |
| 5 | bring in our own sounds and music. Worth it | 5 minutes, once |
| 6, 7, 8 | more players, other languages, badges | when you like |

**In a hurry?** Steps 0, 1, 2 and 4 are enough to play today. The game then shows a simpler version of everything, built from
ordinary Roblox parts. Step 3 makes it look like the pictures in `promo`.

## 0. Get Studio and the file

1. Install [Roblox Studio](https://create.roblox.com/) and sign in with your Roblox account.
2. On GitHub open the folder `bogey-buddies`, click `BogeyBuddies.rbxl` and then the download button at the top right (**Download raw
   file**). If you do not see the folder, pick the other branch in the menu at the top left of the list of files.
3. For the pictures in step 2, the art in step 3 and the music in step 5 you need the other files too. Go to the front page of the
   repository. **Do you see the folder `bogey-buddies` in the list of files? If not, pick the other branch first**, in the menu at the top
   left of the list. Then press the green **Code** button and **Download ZIP** (about 120 MB), and unpack it (Windows: right-click, **Extract
   All**; Mac: double-click). Everything is in the folder `bogey-buddies`; the rest belongs to another program.

## 1. Try it

1. Open `BogeyBuddies.rbxl` with Roblox Studio (double-click).
2. Press **Play** (F5). You get a ball right away: hold the left mouse button, pull back, let go. The right mouse button turns the
   camera, the wheel zooms.
3. Press **Stop**.

## 2. Put it online, only for you

1. **File > Publish** (older versions of Studio say *Publish to Roblox*). Is it grey? Then the test is still running: press **Stop**.
2. Fill in the window and press **Save**. All of this is ready, you can copy it:

   | Field | What to put in |
   |---|---|
   | Name | **Bogey Buddies**, or a name of your own. Not "Golf It" or "Golf With Your Friends", those belong to other games |
   | Genre, Subgenre | **Party & casual**, **Minigame** |
   | Description | see below |
   | Icon | `promo/icon.png` |
   | Thumbnails | `promo/thumbnail_1.png`, `thumbnail_2.png`, `thumbnail_3.png` |

   > Minigolf for up to 12 friends, all on the same hole at the same time! Putt through 45 toy-like holes in five worlds: a wind-up
   > farm, a snow globe, a pirate bath, a friendly ghost house and a space station. Bounce off bumpers, roll into cannons and win
   > medals. Play Classic, Rush, or Party with funny power-ups. Easy for beginners, with bold lines for experts. Works on phone,
   > tablet, computer, console and VR.

   Now the game is online, but nobody can see it except you. A video can wait: Roblox only takes real recordings of the game, so record one
   after step 3. The trailer that comes with these files (`promo/trailer.mp4`) is drawn by our own program. It is for your friends, not for Roblox.
3. **12 players:** in the [Creator Dashboard](https://create.roblox.com/dashboard/creations) open your game, then **Configurations > Places >**
   (the place) **> Access**. Set **Maximum Visitor Count** to **12** and press **Save Changes**.
4. **Every device:** in Studio open **File > Experience Settings > Basic Info**, look for **Playable Devices** and tick all of them: computer,
   phone, tablet, console, VR. Then press **Save** at the bottom of that window; without it nothing changes. If Roblox has moved this switch, look
   for it in the Creator Dashboard, in the settings of your game. How the game plays on each device: [PLATFORMS.md](PLATFORMS.md).

## 3. Bring in the real art

The sculpted models, textures and pictures are in files that only you can upload, because they must belong to your account.
Do step 2 first: the game has to be online once, so that Roblox gives it the right to use the files.

1. **Do you want to keep the art to yourself? Decide now, it cannot be changed later.** Normally every Roblox creator may use the
   pictures and models that somebody uploads. To prevent that: [Creator Dashboard](https://create.roblox.com/dashboard/creations) > your name at
   the top right > **Settings > Advanced > Asset Privacy** > turn on **Opt-in to restrict assets on creation**. Leave the switch **Asset Draft
   Status** below it off, otherwise your friends may not see the new models.
2. **Is the game from step 2 still open in Studio?** Go on. **Closed it?** Then open it from the internet: [Creator
   Dashboard](https://create.roblox.com/dashboard/creations) > move the mouse over your game > **Edit in Studio**. From now on do not open the
   downloaded `BogeyBuddies.rbxl` any more: that is still the untouched file, and publishing it would make a second game.
3. **First a small trial with three files.** **File > Import**, go to the folder `assets/art`, hold **Ctrl** (Mac: **Cmd**) and click
   `bogey_core.glb`, `bogey_core_2.glb` and `bogey_clover.glb`. In the list that opens every file needs a tick in front, and **Import Preset**
   has to be **Studio Default**. An orange sign is only a warning. Press **Import** and wait. Everything lands somewhere in the world, in rows.
   That is fine: the game finds it, tidies it away and uses it. Do not rename or move anything.
4. Press **Play**. The game always begins with Clover Hills, the world of these three files. Open **Window > Output**: the lines that start with `Art:`
   say what was found:

   | The line says | What to do |
   |---|---|
   | `Art: the painted colours are right` | all is well, go on with number 5 |
   | `Art: the painted colours are too pale` (or `too dark`) | press **Stop** and delete the models called `bogey_…` in **Workspace** (if the line names some, only those). Double-click the file `tools/paint.html`, choose what the line says and then all 15 `.glb` files. It makes repaired files with the same names in your folder for downloads. **From now on import only those**, never again the ones in `assets/art`. First the same three, then press **Play** again: now the line has to say `right` |
   | `Art: the painted colours are missing` | press **Stop**, delete the models and import them again. In the settings of the import **Ignore Vertex Colors** has to be off |
   | `Art: Studio did not let the game look at the painted colours` | press **Stop**, turn on **File > Experience Settings > Security > Allow Mesh / Image APIs** and press **Save** in that window. Then press **Play** and read the line again. Turn the switch off afterwards |
   | `Art: … meshes are ready` | these files have arrived. Look for the line about the painted colours too |
   | `… not imported yet: bogey_cove` | import that file. During the trial twelve names are missing, that is right |
   | `… did not arrive and stay plain parts (such as … in bogey_cove)` | import that file again |
   | `… do not fit and stay plain parts` | delete that model and import the file again |
   | `Art: no imported files` | the import did not reach this place. Look for models called `bogey_…` in **Workspace** |
   | `Art: Roblox does not show … meshes and … pictures (yet)` | wait a few hours, Roblox is still checking them |

5. Press **Stop** and import the other twelve files the same way. (Had to repair the colours? Then take them from your folder for downloads.) A red
   sign, or a file without a tick? Import the others first and then that file alone. If it fails again, take a picture of the message.
   **Taking a break?** First press **Stop**, then **File > Save to Roblox**. Later open the game as in number 2 and go on with the files that are
   missing; the line in **Output** names them.
6. **Make it light for phones** (once after every import): open the Command Bar with **Ctrl+9** (Mac: **Cmd+9**), paste this line and press **Enter**.
   If Enter only makes a new line there, press **Run**.

   ```lua
   for _, p in workspace:GetDescendants() do if p:IsA("MeshPart") then p.CollisionFidelity = Enum.CollisionFidelity.Box p.Anchored = true end end
   ```

7. Press **Play** once more. Now the line says `Art: … meshes are ready` and nothing behind it.
8. Press **Stop**, then **File > Publish**. **Look before you click:** if the window offers **Invite** and **Continue**, or asks about age-restricted
   content, close it. That is the way to open the game for everybody (step 6). Use **File > Save to Roblox** instead. If it only asks for a name for
   this version, type anything, for example `art`, and press **Publish**.
9. **Then check it once** in the Roblox app, not in Studio: [Creator Dashboard](https://create.roblox.com/dashboard/creations) > move the mouse over
   your game > **⋯ > Copy URL**, open that address and press the play button. Do you see the new models? Good. Still the simple version after a few
   hours? Then Roblox has perhaps only saved your work and not published it. In Studio open **Window > Version History** and look whether the newest
   version is a published one. If not: **File > Publish with Notes**, type anything and press **Publish**. If that window talks about age-restricted
   content, close it.

**Best wait a few hours before you invite anybody.** Roblox checks every upload. You see everything at once, but other people only when the check is
over. Until then the game shows them its simple version of each piece; it notices that by itself. Look once in the Roblox app, not in Studio, what others
see. Was a piece refused? Then the game keeps the simple version of that one thing. You can delete the piece in the **Explorer** and publish again.

## 4. Invite your friends

1. **File > Invite early testers**. The first time Roblox asks you for an age check (a face scan or an ID). Then pick up to 10 of your
   Roblox friends and press **Invite**. Your friends need the age check too: Roblox app > **More > Settings > Account Info**.

   | You are | You can invite friends who are | Your *Trusted Friends* |
   |---|---|---|
   | 18 or older | 16 or older | any age |
   | 16 or 17 | 13 or older | any age |
   | 13 to 15 | 9 to 17 | any age |
   | 9 to 12 | 9 to 15 | any age |

   **A little brother or sister?** Become [Trusted Friends](https://en.help.roblox.com/hc/en-us/articles/37725513985812-Unlocking-trusted-friends)
   first, then invite. Children under 9 always need a parent's approval too.
2. Your friends open the invite in the **Roblox app**, not in the browser. A small mark on the screen says that it is a preview. That is
   normal.
3. Everybody starts the game and plays. Whoever joins gets a ball at once; there is no lobby to wait in.

**A friend cannot join?** Check in this order:

1. Is their age check done?
2. Does their age fit the table? If not: Trusted Friends.
3. Are they on your list of early testers? In Studio: **Manage Collaborators**, at the top right.
4. Do they use the app?
5. Are they under 16? Then the parental controls have to allow previews.
6. Are they on an Xbox or a PlayStation? Is the console ticked in step 2, number 4? Roblox also wants the whole questionnaire about the content for
   consoles: Creator Dashboard > your game > **Publish settings > Content ratings > Get a rating**. The answers are in [PLATFORMS.md](PLATFORMS.md).
   We could not try whether a console can join a preview at all. Does it not work tonight? Then this friend can play on a phone or a computer.

**Playing among yourselves:** in the game open the menu, page **Private room**, and press **Open a room**. You get a code with six
digits. Friends type it in on the same page. Whoever opened the room picks course, mode, number of holes, clock and robots. We could not
try rooms in a preview: if yours does not open, play in the normal server until the game is released (step 6).

## 5. Our own sounds and music

Until you do this, the game plays sounds and music from Roblox's free library, and a few sounds are missing.

1. In Studio open **Window > Asset Manager**, press **Import** and select all `.ogg` files in `audio/out` (10 files, free).
2. When they are done (a green tick), select them all in the Asset Manager, right-click, **Insert**.
3. Press **Play** and look at **Window > Output**: `Audio: 10 of our 10 sound and music files are in the place`. Is the first number smaller? Then
   the line also says which ones are missing: import and insert those.
4. Press **Stop**, then **File > Publish** again (look before you click, as in step 3, number 8).

## The first real look (10 minutes, once)

There is no Roblox on the computer where this game was made, only our own copy of its rules. So look at these things once with your own eyes, best
after steps 3 and 5. For the last three you need a friend.

| Look at | It should be like this |
|---|---|
| The start | the loading picture lifts within about ten seconds, and **Window > Output** shows no red lines |
| Every course: vote for the next one after each match, or pick one in a private room | land, water, sky and air are there, nothing is black or see-through |
| A phone: choose an iPhone with a notch in the row of devices above the picture in Studio, then **Play**. (No such row? **File > Beta Features > New Device Simulator**, then close Studio and open it again) | the ring lies exactly around the ball, and the pull starts there |
| The winners | they stand on the steps with their names above their heads. **Walk around** works, and on the next hole the usual names are back |
| Sounds | putting, rolling, water, the cup, music |
| Your friend on a phone, Wi-Fi off for three seconds | the game goes on by itself |
| Your friend presses **Join** on your profile; one opens a private room, the other comes in with the code | you are in the same match |
| Leave and come back | coins and level are still there |
| Finish a match with at least one friend, then menu > **Progress > Best** | the lists show names, not an excuse |

Something is different? Copy the red lines of **Output**, or take a picture, and give them to whoever works on the source with you.

## 6. Open it for more people (when you like it)

**Read numbers 1 to 5 before you click.** Number 1 opens the game for everybody of 16 or older. You only want your friends? Look at number 2 first: if
the switch **Friends** is there already, turn it on before number 1, otherwise directly after it.

1. **File > Publish > Continue**. Roblox asks whether there is age-restricted content: **No**. Then **Publish**. Now everybody who is 16 or
   older and age-checked can play, and your Trusted Friends. Your account must be at least two days old. **Does somebody you know have a headset?**
   Let them play one match before you do this: it is the one device where we could only calculate how it feels. If it is not good, take the tick off
   VR (step 2, number 4).
2. **Only for friends:** Creator Dashboard > your game > **Publish settings > Manage Audience > Manage access > Public**, turn on **Friends**, **Save
   Changes**.
3. **Free private servers:** Creator Dashboard > your game > **Audience > Advanced Settings**, turn on **Allow private servers**, leave
   **Requires Robux** off, **Save Changes**.
4. **No voice chat wanted?** It is on in every new game, for players of 13 or older whose age is checked. Studio: **File > Experience Settings >
   Communication**, turn it off, press **Save** and publish again (look before you click, as in step 3, number 8).
5. **Friends on Xbox or PlayStation?** Then also fill in the whole questionnaire about the content. It is free, and the answers are in
   [PLATFORMS.md](PLATFORMS.md).

### All children, not only the ones you know

**Do not pay anything before you have read this.** Roblox wants all of these:

- 2-step verification on your account, and your age verified (18 or older: with an ID; younger: with a face scan),
- a Roblox Plus or Premium subscription that has run for two months, **or** a fee of 1,000 Robux per game. Roblox gives the fee back later
  if the game has enough players and behaves,
- the whole questionnaire about the content (15 minutes to an hour; the answers are in [PLATFORMS.md](PLATFORMS.md)),
- and the hard one: 100 plays within 60 days by active, age-checked players of 16 or older. You see how far you are in the Creator
  Dashboard under **Publish settings > Manage Audience**.

For the children you know you need none of this: make them *Trusted Friends* and invite them (step 4). A parent can also allow a single
game in the parental controls (**Approved Experience**).

## 7. Friends who speak another language (optional, free)

Roblox can translate everything the game says. In the [Creator Dashboard](https://create.roblox.com/dashboard/creations) open your game, then
**Audience > Localization**:

1. **Languages**: set **Source Language** to **English**. The game is written in English, but Roblox starts with the language of your account.
2. **Languages**: add the languages your friends use and turn on automatic translation for them.
3. **Settings**: turn on **Capture text from experience UI while users play** and **Use Translated Content**.

Roblox collects the texts while people play, so the translations appear after a few days, not at once.

## 8. Badges for the profile (optional, free)

Whoever plays a whole course gets a cloth patch for it, and one more for a match with a friend. In the game they are there already. If you make
badges for them, they also appear on the Roblox profile, where friends see them. Whoever earned a patch before gets the badge at the next visit.

1. [Creator Dashboard](https://create.roblox.com/dashboard/creations) > move the mouse over your game > **⋯ > Create Badge**. Upload the picture,
   copy name and description, leave **Badge is Enabled** on, **Create Badge**. Five are free per day. Make the sixth **on the next day**, otherwise
   it costs 100 Robux.

   | Picture (in `assets/images`) | Name | Description | In `Config` |
   |---|---|---|---|
   | `emblem_clover.png` | Clover Hills | Play all nine holes of Clover Hills in one match. | `clover` |
   | `emblem_frost.png` | Frosty Hollow | Play all nine holes of Frosty Hollow in one match. | `frost` |
   | `emblem_cove.png` | Cannonball Cove | Play all nine holes of Cannonball Cove in one match. | `cove` |
   | `emblem_manor.png` | Midnight Manor | Play all nine holes of Midnight Manor in one match. | `manor` |
   | `emblem_nebula.png` | Neon Nebula | Play all nine holes of Neon Nebula in one match. | `nebula` |
   | `emblem_clubhouse.png` | Good company | Finish a match together with a friend. | `friends` |

2. Your game > **Engagement > Badges**: **⋯ > Copy Asset ID** at each badge. In Studio open `ReplicatedStorage > Shared > Config`, find `BADGES`
   and put the numbers in place of the zeros, for example `clover = 1234567890,`.
3. **File > Publish** again (look before you click, as in step 3, number 8). Badges are only given in the published game, not in Studio.

## Good to know

- **You published something new and friends still see the old game?** Everybody leaves and joins again after a minute. Or: Creator
  Dashboard > your game > **Configurations > Server management > Restart Servers > Restart only servers with outdated versions**.
- **Coins and levels in Studio** are only saved if you turn on **File > Experience Settings > Security > Enable Studio Access to API
  Services** and press **Save** in that window. In the published game saving works without that.
- **Private rooms and joining friends** only work in the published game. To look at the room menus in Studio, select **Workspace**, add an
  attribute called `PrivateRoom` (boolean) and tick it. Take the tick away before you publish.

## Changing things

- Number of holes, robots, times, coins: `ReplicatedStorage > Shared > Config` in Studio.
- The name on the loading picture: `ReplicatedFirst > Loading`, the line that starts with `local NAME =`. Up to four words look good.
- How the ball feels: `ReplicatedStorage > Shared > Physics > PhysicsConfig`.
- For real changes work with the source files, see `README.md`. Then build a new file, open it and put it over the old one: **File >
  Publish As** > your game > the place > **Overwrite** (not **Add as a new place**). The art and the sounds you imported live in the old place:
  copy the models called `bogey_…` and the sounds from its **Workspace** into the new one first (Ctrl+C, Ctrl+V), or import them again.
  The same goes for everything you typed into `Config`, above all the numbers of the badges (step 8): write them into the new one too.
