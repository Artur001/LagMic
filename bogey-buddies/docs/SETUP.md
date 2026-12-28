# From the file to playing with your friends

You need a PC or Mac with [Roblox Studio](https://create.roblox.com/) and your Roblox account. Do the steps in this order.
Steps 1 and 2 are enough to play with friends today. Step 3 makes it pretty, step 4 is optional.

## 0. Get the files onto your computer (3 minutes)

1. Open the repository on GitHub in your browser. If you see no folder called `bogey-buddies`, pick the branch
   `claude/jolly-johnson-gmlh2b` in the menu at the top left of the list of files.
2. Press the green **Code** button, then **Download ZIP**.
3. Unpack the file (Windows: right-click, **Extract All**; Mac: double-click). Everything you need is in the folder `bogey-buddies`.

## 1. Try it (2 minutes)

1. Open `BogeyBuddies.rbxl` with Roblox Studio (double-click).
2. Press **Play** (F5). You get a ball right away: pull back with the left mouse button, let go to shoot. Right mouse button
   turns the camera, the wheel zooms.
3. Press **Stop**.

## 2. Put it online and invite friends (10 minutes)

1. **File > Publish to Roblox**. Give it a name and a description, save. It is private: only you can play.
   Please keep names like "Golf It" or "Golf With Your Friends" out of the title, those belong to other games.
2. **File > Invite early testers**. The first time, Roblox asks you for an age check (a face scan or an ID).
   Then pick up to 10 of your Roblox friends.
3. Your friends open the invite in the **Roblox app** (not the browser). They also need to have done Roblox's age check.
4. Start the game and play. Everybody who joins gets a ball at once; there is no lobby to wait in.

Good to know:

- In the [Creator Dashboard](https://create.roblox.com/dashboard/creations) open your game, then **Configure > Places > (the place) > Access** and set the
  maximum number of players to **12**.
- The game is made for every device. So that friends on phones, tablets, consoles and VR headsets see it too, look for **Playable Devices**
  in **File > Experience Settings > Basic Info** and tick all of them. How it plays on each of them: [PLATFORMS.md](PLATFORMS.md).
- To see saved coins and levels in Studio too, turn on **File > Experience Settings > Security > Enable Studio Access to API Services**.
  In the published game saving works without that.
- Private rooms and joining friends only work in the published game, not in Studio. To look at the room menus in Studio, select
  **Workspace**, add an attribute called `PrivateRoom` (boolean) and tick it. Untick it before you publish.
- A friend cannot join? Most of the time their age check is missing. Then: are they on the early testers list? Do they use the app?
  Friends in a very different age group must be your *Trusted Friends*.

## 3. Bring in the real art (10 minutes, once)

Without this step the game shows a simple version of everything, built from ordinary Roblox parts. The sculpted models, textures and
pictures are in files that only you can upload, because they must belong to your account.

1. Do step 2 first. The game has to be published once, so that Roblox gives it the right to use the files.
2. Open the published game in Studio. **File > Import**, go to the folder `assets/art` and select **all** `.glb` files.
3. Leave the settings as they are (*Add to Workspace* must be on) and press **Import**. It takes a few minutes. Everything lands somewhere in the
   world, in rows. That is fine: the game finds it, tidies it away and uses it. Do not rename or move anything.
4. Press **Play** and look at the **Output** window: a line that starts with `Art:` says what was found.
5. **File > Publish to Roblox** again.

If Roblox rejects a single picture or model, the game uses its simple version for that one thing.

## 4. Our own sounds and music (5 minutes, optional)

Until you do this, the game plays sounds and music from Roblox's free library.

1. In Studio open **Window > Asset Manager**, press **Import** and select all `.ogg` files in `audio/out`.
2. When they are done (a green tick), select them all in the Asset Manager, right-click, **Insert**.
3. Press **Play** and look at the **Output** window: a line that starts with `Audio:` says how many files were found.
4. Publish again.

## 5. Open it for more people (when you like it)

1. **File > Publish to Roblox > Continue**, answer the question about age-restricted content with **No**, **Publish**.
   Now everybody who is 16 or older and age-checked can play. Your account must be at least two days old.
2. Only for friends: Creator Dashboard > your game > **Publish settings > Manage Audience > Manage access > Public**, turn on **Friends**.
3. Turn on free private servers: **Audience > Advanced Settings**.
4. For younger players Roblox wants more (2-step verification, a questionnaire, a fee of 1,000 Robux or a subscription). See
   [Roblox's page about it](https://create.roblox.com/docs/production/publishing/publish-games-and-places).

## 6. Friends who speak another language (5 minutes, optional, free)

Roblox can translate everything the game says. On [create.roblox.com](https://create.roblox.com) open your game, then **Audience > Localization**:

1. **Settings**: turn on **Capture text from experience UI while users play** and **Use Translated Content**.
2. **Languages**: turn on automatic translation for the languages your friends use.

Roblox collects the texts while people play, so the translations appear after a few days, not at once.

## Changing things

- Name, number of holes, bots, times, coins: `ReplicatedStorage > Shared > Config` in Studio.
- How the ball feels: `ReplicatedStorage > Shared > Physics > PhysicsConfig`.
- For real changes work with the source files, see `README.md`. Then build a new file and publish it over the old one with
  **File > Publish to Roblox As**. The imported art lives in the place, so import it again into a new file, or copy the folder
  over from the old one.
