# Bogey Buddies

A multiplayer minigolf game for Roblox. Up to 12 friends putt the same hole at the same time.

![A ball flies out of a cannon and into the hole, four balls roll through a giant toy cow](docs/pictures/play.gif)

*Real shots of the simulated game, drawn by our own preview program. The whole trailer (30 seconds, with sound):
[promo/trailer.mp4](promo/trailer.mp4)*

- **5 worlds, 45 holes:** a wind-up farm, a snow globe, a pirate bath, a friendly ghost house and a toy space station
- **3 modes:** Classic (fewest strokes), Rush (against the clock), Party (power-ups, and the balls bump into each other)
- **Friends:** invite them, join them, add new ones, open a private room with a code
- **Everybody can play:** phone, tablet, PC, Mac, Xbox, PlayStation and VR, three levels of help, hardly anything to read
- **All our own:** ball physics, models, textures, icons, sounds and music (until you import our sounds, free ones from Roblox's library play)

**Just want to play it with friends?** Read [docs/SETUP.md](docs/SETUP.md). You only need `BogeyBuddies.rbxl` and Roblox Studio.

## For people who change the code

| Folder | What |
|---|---|
| `src/shared`, `src/server`, `src/client`, `src/first` | the game (Luau, strict types); `first` is the loading screen |
| `content` | the Python course kit: holes, props and textures are written in code |
| `assets` | what the kit makes: hole and prop files, `art/*.glb` for Studio's importer |
| `audio` | the synthesizer for sounds and music, and its results in `audio/out` |
| `sim` | *rosim*, a small stand-in for Roblox, so that whole matches run in tests without Studio |
| `tests`, `tools` | tests, build scripts, solver, preview renderer |
| `docs` | [ARCHITECTURE](docs/ARCHITECTURE.md), [CONTENT_FORMAT](docs/CONTENT_FORMAT.md), [ART_STYLE](docs/ART_STYLE.md), [COURSES](docs/COURSES.md), [PLATFORMS](docs/PLATFORMS.md), [AGES](docs/AGES.md), [RESEARCH](docs/RESEARCH.md), [SETUP](docs/SETUP.md) |

```bash
tools/setup.sh            # once: installs the tools
tools/check.sh quick      # format, types, lint
tools/check.sh            # the same and all tests (10 to 20 minutes)
tools/build.sh            # builds BogeyBuddies.rbxl
rojo serve                # live sync into an open Studio (with the Rojo plugin)
```

Everything here was made for this game: models, textures, icons, sounds and music come out of the programs in `content` and `audio`.
It is not covered by the MIT License in the folder above; see [LICENSE](LICENSE).
Third-party code: ProfileStore by loleris (MAD STUDIO), Apache License 2.0, in `src/server/Vendor/ProfileStore` with its licence.
