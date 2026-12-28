# Services: data, friends, teleports, chat, sound

Every file here is one Roblox service. They behave as documented, only the world behind them is small: "the cloud" is a table
that all sessions of one test program share, and people exist when a test names them.
Each file starts with a comment that lists its own options. This page is the overview.

## Making things fail
Every web call takes 0.1 virtual seconds and works, unless `session.options` says otherwise. Set it at launch or change it at
any time while the session runs:

```luau
local session = Engine.launch({ studio = true, dataStore = { fail = true } }) -- Studio without API access
session.options.teleport = { initFailed = "GameFull" }
session.options.friends = { latency = 5, fail = function(api) return api == "Player:GetFriendsOnlineAsync" end }
```

`fail` is `true` (the usual error of that service), a text (this error) or a function that decides per call. `latency` is in
seconds. The groups are `dataStore`, `memoryStore`, `messaging`, `teleport`, `social`, `friends` (also `UserService`), `marketplace`,
`badges`, `text`, `chat`, `policy`, `localization` and `assets` (`AssetService`). Special cases:

| Option | Meaning |
|---|---|
| `dataStore.fail = "unpublished"` | `GetDataStore` itself fails, as in a place that was never published. The function gets `{ api, store, key }`. |
| `memoryStore.fail = "unpublished"` | The same for memory stores. |
| `messaging.delivery` | Seconds until subscribers get a message (1). |
| `teleport.initFailed`, `teleport.leaveAfter` | The teleport starts and then fails with this `TeleportResult` (or what a `function(trip)` returns); seconds until players are gone (2). |
| `maxPlayers` | `Players.MaxPlayers` (12). Nobody is turned away, a test decides that with `teleport.initFailed`. |
| `social.canInvite = false`, `social.promptSeconds` | Invites are not allowed; how long a prompt stays open (1). |
| `badges.known`, `policy.info` | The badges that exist; answers of `PolicyService` that differ from the normal ones. |
| `people` | Users who are not in this session: `{ [500] = { name = "Ola", friends = { 101 }, online = true, placeId = 1, jobId = "x", partyId = "P", hasPlayed = true } }`. |
| `blockedWords` | Words the text filter turns into `####`. |
| `badAssets`, `assetLatency`, `assetLengths` | Asset ids that never load, seconds an asset needs the first time (0.1), and `{ ["rbxassetid://9"] = 120 }`, the length of uploaded sounds and animations. Sounds that play a region of a packed file need the length. |
| `coreScriptsDelay` | Seconds until `StarterGui:SetCore` works on a new client (0.5). |

`session:addClient` understands `friends`, `displayName`, `partyId`, `followUserId`, `accountAge`, `locale`, `country`, `policy`, `joinData`,
`canChat = false`, `chatGroups = { "9-12" }`, `haptics`, `tenFoot`, `vr = true` (then `client:moveVr("RightHand", cframe)` moves a hand), `reducedMotion`, `preferredTextSize = "Large"`, `preferredTransparency` and
`gameSettings = { MouseSensitivity = 2, CameraYInverted = true }` (what `UserSettings()` answers).

## Doing things as a player
`client:chat("hello", channelName?)`, `client:pressReset()`, `client:openMenu(true)`, `client:setAccessibility({ reducedMotion = true })`,
`client:setParty("P")`, `session:setFriends(101, 102, true)`. `session:clearCloud()` empties all stores; call it after `launch` when a test
must not see what earlier tests saved.

A second server is a second `Engine.launch` with another `jobId`. Let both run in turns (`a:run(0.1) b:run(0.1)`). To follow a teleport, pass
`session.teleports[1].joinData` to `addClient` of the other session.

## Logs
Each is an array; every entry has `time`, and `peer` or `player`.

| Log | One entry per |
|---|---|
| `soundLog` | sound that starts on a client: `soundName, id, region, volume, gain, distance, speed, looped, sound` |
| `vfxLog` | burst or steady particle emitter: `kind, name, count, position, emitter` |
| `animationLog`, `hapticLog` | animation started, vibration started |
| `chatLog` | message shown to a client: `channel, text, metadata, from, system` |
| `teleports`, `invites`, `shareLinks`, `friendRequests` | request to the platform, with everything the game passed on |
| `notifications`, `purchases`, `feedbackPrompts` | prompt shown (`notifications[1].press("Yes")` presses a button) |
| `analytics` | event, with its arguments by name |

```luau
local heard = false
for _, entry in session.soundLog do
	heard = heard or (entry.peer == ana and entry.soundName == "Splash" and entry.volume > 0)
end
```

## What is only a stub
- Shop: nobody owns anything, every purchase prompt is cancelled. VR: never enabled. Experience events, ratings and feedback: prompts close.
- Particles, beams, trails and animations are not drawn and move nothing. An animation is only known to the peer that plays it.
- `AssetService` only knows `GetAudioMetadataAsync`, `CreateSurfaceAppearanceAsync` and `CreateEditableMeshAsync`, and an
  `EditableMesh` only its vertex colours (option `meshColors`: `{ [mesh id] = { Color3, ... } }`, `false`: not allowed).
- The new audio objects (`AudioPlayer` and so on), avatars, groups and bans are not simulated.
- A method that is missing says so: `"Class:Method is not implemented in rosim"`.

Estimates, because Roblox does not publish them: the lengths of the built-in sounds, the length of unknown uploads (sound 2 s,
animation 1 s), the duration of vibrations, `TextService:GetTextSizeOffsetAsync`, and the wording of some errors.
