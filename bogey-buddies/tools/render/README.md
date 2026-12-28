# Preview renderer

Pictures of holes, props and the running game without Roblox Studio. Setup once: `cd tools/render && npm ci && npx playwright install chromium`.

## Content

```
node tools/render/hole.mjs clover_1                                   the tee view, sculpted version if its art files exist
node tools/render/hole.mjs clover_1 --version parts --all-views       every view on one sheet, plain Roblox parts
node tools/render/hole.mjs clover_1 --view "top;orbit:40,25,90" --size 960x540 --time 1.5
node tools/render/hole.mjs clover_1 --view top --overlay physics,path,zones,bounds
node tools/render/hole.mjs windup_key --all-views                     a single prop in the studio
node tools/render/sheet.mjs "number_*" bench --out sheet.png          props, both versions side by side
node tools/render/sheet.mjs --file core                               every prop of one art file
node tools/render/compare.mjs before.png after.png --difference
```

Files are read from `assets/`; `--assets <folder>` reads another folder with the same layout. `--help` lists all options.
Courses with a painted sky (`painted` in the course file) show it and its own light in the sculpted version; `--version parts` shows the
usual sky, as long as nobody has imported the art. The light of the clubhouse comes from `src/client/Avatars/Club/Evening.luau`.
Pictures go to `build/render/` unless `--out` says otherwise. Several views in one call are much cheaper than several calls.

Overlays: triangles coloured by surface (green turf, orange wall, pale yellow sand, light blue ice), solids and zones as boxes with
an arrow where they push, the route in white, bounds and kill height in red. The dashed red circle around the cup has to stay free.

## The running game

```luau
local Shot = load("sim/lib/shot.luau")
Shot.take(ana.client, "aiming")      -- in any test or script that uses sim/lib/game.luau
```
```
node tools/render/shot.mjs aiming    → build/shots/aiming.png, the world with the interface over it
```

`--world` leaves out the interface, `--gui` the world. The size is the client's `viewport`; phones get two pixels per point.
What is in the files between the two steps: `sim/README.md`, "Pictures of the game". `scene.mjs` and `gui.mjs` draw one of them alone.

`node tools/render/fx.mjs confetti splash` draws particle effects from `src/client/Fx` as a strip of moments (`--help` lists the
options). That is the quickest way to see a new effect.

## The trailer

```
node tools/render/film.mjs                    promo/trailer.mp4 and docs/pictures/play.gif; started again, it goes on where it stopped
node tools/render/film.mjs --draft            small and quick: build/film/draft.mp4
node tools/render/film.mjs --scene loop       plays and draws one scene only
node tools/render/film.mjs --cut-only         only cuts and mixes what has been drawn
node tools/render/film.mjs --still loop:1.2   one large picture out of a cut, 1920 x 1080
```

People play real shots in the simulated game (`film/scenes/*.luau`: who plays what, which camera, how many beats). `film/film.luau`
writes down what their clients show, thirty times a second; the browser draws it. `film/cutlist.mjs` is the film in one list: order,
captions, bars of the music, the part for the GIF. The sounds are the ones the clients played, at the same moments; `crowd` adds
spectators. If a hole changes, the recorder corrects a shot a little by itself; if that is not enough, it prints "LOOK AT THIS".
Everything in between is in `build/film`. A whole film takes about 25 minutes. It is for friends and for the readme: Roblox only accepts
videos recorded in the real game.

## How the light was calibrated

The formulas in `web/lighting.js` and `web/shaders.js` were fitted to pictures of the official documentation whose settings are
written next to them: the tone curve from one scene at three exposures, ambient light from a series with known
`OutdoorAmbient` colours, the sun from white blocks with documented `Brightness`, lamps from one street lamp at two ranges, haze from the
Atmosphere pictures, terrain colours from the material table. Settings a course leaves out get the game's own values (`USUAL` in
`src/client/World/Theme.luau`; keep the copy in `web/lighting.js` the same).

## What is only an approximation

- **Built-in materials** are our own drawings at the right scale and colour, not Roblox's pictures. Judge colour and scale, not grain.
- **Terrain** has the right heights and soft material borders; the exact corners of Roblox's smooth surface and its grass blades differ.
- **Shadows** are equally sharp everywhere near the camera; Roblox gets blurrier with distance and switches lamps' shadows on at high quality. Lamps never throw shadows here. At most 24 lamps.
- **Particles** are a still worked out from the emitter's settings, not a recording. Flipbooks, `LockedToPart`, wind and emission shapes other than the box are ignored.
  In `hole.mjs` effects are only a coloured glow. Trails need `Shot.take(client, name, { trails = 0.5 })`.
- **Not drawn**: `Highlight`, `Decal` and `Texture` on parts, `ViewportFrame` contents, SunRays, wind in clouds, a turned `SkyboxOrientation`. Avatars are plain body parts.
- `Glass` does not bend what is behind it, and things in the world never cover a `BillboardGui` or `SurfaceGui`.

## Files

`lib/` runs in Node: `content` reads assets, `world` turns holes and props into a flat list, `scene`, `voxels` and `particles` do the same for a
dump of the game, `materials` draws the built-in materials (cached in `build/render-cache`), `studio` runs the browser. `web/` is the
page in it: `main` puts the scene together, `renderer` draws, `shaders` holds all GLSL. `RENDER_LOG=1` prints how long things take. `node --test tools/render/looks.test.mjs`
checks without a browser that faded things are drawn faded.
