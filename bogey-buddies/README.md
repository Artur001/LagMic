# Bogey Buddies

A multiplayer minigolf game for Roblox: 5 worlds, 45 holes, up to 12 players, own ball physics, own models, textures, sounds and music.

**Just want to play it with friends?** Read [docs/SETUP.md](docs/SETUP.md). You only need `BogeyBuddies.rbxl` and Roblox Studio.

## For people who change the code

| Folder | What |
|---|---|
| `src/shared`, `src/server`, `src/client` | the game (Luau, strict types) |
| `content` | the Python course kit: holes, props and textures are written in code |
| `assets` | what the kit makes: hole and prop files, `art/*.glb` for Studio's importer |
| `audio` | the synthesizer for sounds and music, and its results in `audio/out` |
| `sim` | *rosim*, a small stand-in for Roblox, so that whole matches run in tests without Studio |
| `tests`, `tools` | tests, build scripts, solver, preview renderer |
| `docs` | [ARCHITECTURE](docs/ARCHITECTURE.md), [CONTENT_FORMAT](docs/CONTENT_FORMAT.md), [ART_STYLE](docs/ART_STYLE.md), [COURSES](docs/COURSES.md), [PLATFORMS](docs/PLATFORMS.md), [AGES](docs/AGES.md), [RESEARCH](docs/RESEARCH.md), [SETUP](docs/SETUP.md) |

```bash
tools/setup.sh            # once: installs the tools
tools/check.sh quick      # format, types, lint
tools/check.sh            # the same and all tests
tools/build.sh            # builds BogeyBuddies.rbxl
rojo serve                # live sync into an open Studio (with the Rojo plugin)
```

Everything here was made for this game: models, textures, icons, sounds and music come out of the programs in `content` and `audio`.
Third-party code: ProfileStore by loleris (MAD STUDIO), Apache License 2.0, in `src/server/Vendor/ProfileStore` with its licence.
