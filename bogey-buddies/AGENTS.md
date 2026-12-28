# Notes for coding agents

Read `docs/ARCHITECTURE.md` before changing game code and `docs/CONTENT_FORMAT.md` before changing holes, props or anything in `assets`.

## Commands
- `tools/check.sh quick` after every change (format, types, lint), `tools/check.sh` before finishing (adds build and all tests).
- One test file: `rosim tests/match.spec.luau`. Tests of the running game need `tools/test_place.sh` first, those with the real courses (`arrival`, `courses`, `goal`,
  `view`) also `tools/test_place.sh --real`.
  `TEST_FILTER="part of a name"` runs single tests.
- `TEST_FILTER=cove rosim tests/courses.spec.luau` lets bots play a whole course and prints how many strokes they needed: the best measure for how hard a hole is.
- `rosim tests/evening.luau 6 1 4` plays a long evening on one server and shows whether anything piles up; `rosim tests/ages_players.luau 6 cove_7` how a child, a casual adult and an expert do on a hole.
- Holes and props: `cd content && ~/.cache/bogey-buddies/venv/bin/python build.py clover_3` (`tools/setup.sh content` makes that Python), then
  `rosim tools/solve.luau assets/holes/clover_3.json` proves it can be played, `node tools/render/hole.mjs clover_3 --all-views` shows it.
- `tools/showcase.sh && tools/build.sh` writes `BogeyBuddies.rbxl` (in this order: the place contains the showcase, the scene one sees in Studio before
  pressing Play). Commit both together with the sources when you want the owner to have it.

## Rules
- The simulation in `src/shared/Physics` and `src/shared/Netcode` must give identical results on every machine: no `math.random`, no `os.clock`, no
  `math.lerp`/`vector.lerp`, no engine physics, fixed ticks only. After changing it, run the physics, netcode and solver tests, and the solver over all holes.
- The server decides everything that counts. Check every argument that comes from a client.
- Never change tables that come from `Content`.
- Files in `assets/holes`, `assets/props`, `assets/art` and `audio/out` are generated. Change the generator, not the file.
- Only current Roblox APIs; look them up, much has been deprecated (`docs/RESEARCH.md` lists what we checked).
- Code: strict Luau, tabs, small modules, comments say why. Texts for players: short, friendly, understandable for a 9 year old.
- No custom text chat, no paid random items, nothing that looks like gambling, no names or designs from other games.
- Nothing here can be tested in real Roblox without the owner. Say so when something still needs a look in Studio.
