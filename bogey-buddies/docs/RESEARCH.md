# What we looked up (December 2026)

Short notes behind the decisions in this project. Sources: Roblox's official documentation (repository `Roblox/creator-docs`, 26 December 2026), the API
dump of client 0.751, staff posts and player discussions found by web search. Nothing here was tried in real Roblox Studio, because the project was made on a
Linux machine without it. Facts marked (?) come from a single or weak source.

## The genre

- What people love about minigolf with friends: everybody putts at the same time, bumping each other, surprising courses, laughing about bad luck.
- What they complain about: shot power that feels different every time, balls that jump back out of curves or catch on seams, too long waits between holes and in
  lobbies, unclear reset rules, very hard pars, thin sound. So: own exact physics, no lobby, a clear "put back", honest pars, a lot of sound.
- Games of this kind on Roblox lose most players in the first minute. Roblox's own ranking counts leaving within 60 and 180 seconds against a game. So: a ball at once,
  an easy first hole with a real chance for a hole in one, no pop-ups, never "waiting for players".
- 12 players fit two full Roblox parties of six. The normal matchmaking puts friends together more than anything else, and only public servers can be joined from the friend list.
  So: one place, public servers, no teleports in normal play.
- Paid random items need shown odds and are blocked for some players. We have none.

## Own physics instead of engine physics

Engine balls catch on the seams between parts, jitter differently per platform, and belong to one machine, which can cheat with them. A putt is a single message,
and until the next putt everything follows from it. So every machine computes the same roll from the same message, 120 times a second, in plain Luau. Moving obstacles are functions of the tick.
Luau numbers behave the same everywhere as long as `math.lerp`/`vector.lerp` (which may use other instructions) and trigonometry inside the state are avoided; small differences are corrected by snapshots anyway.

## Friends and private rooms: the current APIs

| For | Use | Not any more |
|---|---|---|
| Invite window | `SocialService:CanSendGameInviteAsync`, `PromptGameInvite(player, ExperienceInviteOptions)` on the client; `LaunchData` up to 200 characters | `PromptPhoneBook`, `PromptLinkSharing` |
| Friends here, in this game, online | `Player:GetFriendsInServerAsync`, `GetFriendsInUniverseAsync`, `GetFriendsOnlineAsync`, only on the own player | `GetFriendsOnline` |
| Are two people friends | `Player:IsFriendsWithAsync(userId)` | `IsFriendsWith` |
| Friend request | `StarterGui:SetCore("PromptSendFriendRequest", player)`: Roblox shows its own window | |
| Where is a friend | `TeleportService:GetPlayerPlaceInstanceAsync(userId)` on the server | |
| Teleport | `TeleportService:TeleportAsync(placeId, players, TeleportOptions)` on the server, `ServerInstanceId` for a friend's server | `Teleport`, `TeleportToPlaceInstance`, `TeleportPartyAsync` |
| Private room | `HttpService:GenerateGUID` and `TeleportOptions.ReservedServerId`; the first arrival opens the server | `ReserveServerAsync`, access codes |
| How somebody came | `Player.FollowUserId`, `Player.PartyId`, `Player:GetJoinData()` with `LaunchData` (may arrive seconds late) and `ReferredByPlayerId` | |

- The friend lists can be empty for good reasons (privacy settings, age rules in some countries). Empty is normal, not an error.
- Room codes are digits only: random letters would need text filtering. Launch data is ignored inside a private room, otherwise people can end up in a loop of teleports.
- In Studio, teleports open a test server at best, invites may do nothing, and data stores need to be switched on.
- No custom chat and no fixed phrases: the rules for both changed several times and cost age groups. Roblox's chat stays as it is; reactions have no words.

## Art

- Meshes and pictures cannot be shipped inside a place file without an upload. `EditableMesh` and `EditableImage` work in published games only for owners with a verified ID. So the game comes with a version made
  of plain parts and looks for the imported art piece by piece.
- Studio's importer reads `.glb` with PBR textures and vertex colours and turns them into `MeshPart` and `SurfaceAppearance`. "Add to Workspace" gives the game the right to use the files only if the game was
  published or saved to Roblox before.
- **Vertex colours (?).** Neither the documentation nor the API says whether the importer takes the numbers in `COLOR_0` of a `.glb` as linear (glTF's rule) or as sRGB. Two weak hints say it keeps
  the numbers as they are and shows them as sRGB: the title of a forum thread ("Vertex colored mesh appears darker when imported into Roblox Studio", 3067141) and another project that converts to sRGB for
  that reason (`S4US/Roqer`, pull request 31). So our files hold sRGB numbers, the game checks one known colour in Studio, and `tools/paint.html` repairs the files if this is wrong.
- **Uploads are checked**, "generally within a few hours". Until then, and if they are refused, other players do not get them; the owner does. `ContentProvider:PreloadAsync` tells: `AssetFetchStatus.Failure`
  for those, `TimedOut` for a slow connection. The game shows its plain version of every piece that failed.
- The importer adds collision shapes to every mesh. Our scenery never collides, so the guide sets `CollisionFidelity` to `Box` once with the command bar (scripts of a running game cannot change it).
- Only about eight particle pictures inside the client can be used as sprites. `ParticleEmitter.Color` runs over the life of a particle, so confetti needs one emitter per colour. Additive particles turn white in daylight.
- Lighting settings that only the place file can hold (`LightingStyle`, `PrioritizeLightingQuality`, `Use2022Materials` ...) are in `default.project.json`; everything else is set per course by the client.
- Below graphics level 4 there are no shadows: airborne balls get their own.

## Sound

- The 11 files in `rbxasset://sounds`, and everything uploaded by Roblox and its music and sound partners, may be played in any game. A licensed track can disappear one day, so every sound has several
  candidates and the game notices when one does not load. At most 250 different licensed tracks per game.
- Own files: up to 100 uploads in 30 days without an ID check, each under 7 minutes and 20 MB.

## Phones

- Two thirds of the players use Android phones, many with 2 to 4 GB of memory. Targets: under 500 draw calls and 500,000 triangles in view, about 150 particles, six lamps near the camera, one trail per moving ball.
- On a phone the ball is about 16 pixels wide, so a finger needs a grab area of about 56. One pixel of the default camera drag is a whole stud at 60 studs distance; ours turns 0.35 degrees per pixel.

## What still needs a look in Studio

1. Output window: no red or orange lines in the first match.
2. A finger on a real phone: grabbing the ball, pull length, camera turning, buttons near the notch.
3. Colours and brightness of every course at graphics level 1 and 10.
4. Sizes and colours of particles; trails.
5. Sounds: do the library sounds load, is the mix pleasant.
6. After the import of the art: does the line in the output say that everything was found and that the painted colours are right, do models stand where the simple versions stood.
   Do the patterns on large meshes repeat (felt, planks)? Our texture coordinates go beyond 0 to 1, which the documentation neither promises nor forbids for meshes.
7. Frame rate on the weakest phone at hand with several balls rolling.
8. Two accounts: join a friend, invite, private room, leaving and coming back, saved coins.
