# Art style: toy-box dioramas

Every hole is a handmade toy playset that floats in the sky of its own little world. It should look as if someone spent
weeks building it from painted wood, felt, clay, tin, paper, buttons and string, and then lit it like a film set.

## Rules

1. **Chunky.** Short, thick, slightly oversized. Nothing thinner than 0.25 studs. Silhouettes must read at thumbnail size.
2. **Soft edges.** Every hard edge has a round bevel, about 8 to 15 % of the smallest side, at least 0.06 studs. A bevel catches
   the light, and that is most of what makes a model look expensive.
3. **Handmade.** Small irregularities: 1 to 3 % wobble, planks that differ a little in length and colour, a button eye that
   sits slightly crooked. Never mechanical repetition; trees and rocks come in at least three variants.
4. **Few, clear materials.** Felt, painted wood, raw timber, clay, tin, paper, cloth, glass. Two or three per object.
5. **Soft gradients, no noise.** Lighter and warmer towards the top, darker and cooler towards the base, shading baked into
   corners. No photographic grime, no tiny random speckles.
6. **60 / 30 / 10.** Main colour, second colour, accent. Accents belong to things that matter in play: boosters, bumpers, cannons,
   portals, the flag.
7. **The lane is the calmest place in the picture.** Its colour is clearly different from its rails (brightness ratio about 3)
   and from the land. No busy props on it unless they are obstacles.
8. **A story in every hole.** One thing to look at and tell a friend about (a sheep with a wind-up key, a snowman losing his
   head, a kraken made of socks). It sits where the camera sees it while aiming or in the flyover.
9. **Original.** No characters, logos or shapes from films, toys, brands or other games.

## Signature details, used in every world

- Lanes are **felt with a stitched seam**: a dashed line of thread about half a stud inside the rails.
- Rails are solid, rounded beams with visible **pegs or buttons** at corners and joints.
- Every island stands on a layered base: cover (felt, snow, sand), a thin contrasting line, then thick **cork, wood or rock** that narrows
  downwards, as if cut from a model railway.
- Wind-up **keys**, big **buttons**, **bunting** and **paper stars** turn up as small running jokes.

## Worlds

| World | Mood | Colours | Lane | Rails | Mechanic |
|---|---|---|---|---|---|
| **Clover Hills** | sunny farm on a play mat | felt green 6DBE4F, 4E9A3B, cream F4EBD9, barn red E4572E, sun FFCA3A, sky 6EC5FF, wood B27C48 | fresh green 63B24B with lighter stripes 74C259 | cream-painted wood, red pegs | ramps, windmills, bouncy mushrooms |
| **Frosty Hollow** | snow-globe village at breakfast time | snow F4F8FF, ice A9DDF5, pine 2F6B4F, candy red E8465A, window light FFC66B, night blue 27496D | teal 2E8296 / 3A93A7 | warm timber with snow caps | ice, ski jumps, rolling snowballs |
| **Cannonball Cove** | bathtub pirates, late afternoon | lagoon 1FA6A0, sand F2D49B, plank B5793E, navy 1E3A5F, coral FF6B5A, gold FFC83D | sea green 2E8F74 / 3A9F83 | rope-bound planks | cannons, rafts, water |
| **Midnight Manor** | pop-up book of a haunted house, more cosy than scary | midnight 2B2350, velvet 5B3A8C, moss 4F7D5C, bone E9E2CF, pumpkin FF8B3D, ghost mint 9FFFD0 | moss 4E7F63 / 5A8E70 | pale stone and bone | mirrors (portals), pendulums, ghostly gates |
| **Neon Nebula** | tin space toys and glow-in-the-dark stars | space 0E1030, hull C9D2F0, indigo 2C3168, cyan 22E3FF, magenta FF4FD8, lime B6FF4A, orange FF9A3D | indigo 343B7D / 3E4690 | tin with neon tubes | low gravity, boosters, loops, tubes |
| **Clubhouse** | toymaker's terrace at dusk, strings of lamps | wood B27C48, cream F4EBD9, teal 2E8296, berry C8446C, lamp FFC66B | – | – | trophy podium, shop, party |

## What the camera sees around the lane

- **The sky is painted** (`content/textures/skies.py`), because the islands float and the camera looks down: farm hills behind the clouds, snow with
  far fir trees, the tiled wall and the foam of a bathtub, a night of layered paper, a nebula. Six pictures per world, only in the mesh version.
- **Every world has its own stand** for the avatars (`content/props/core_stands.py`): a picket fence, skis and mittens, a pier with oars, a theatre box
  with velvet, a tin saucer on rocket feet. All share the same measures.
- **The ground beside the tee tells something small** (`content/props/<world>_corners.py`, placed with `h.corner(...)`): somebody was here a minute
  ago. It is in the foreground of every shot, so it is never empty, and it never stands in the way of the ball or the camera.

## Two versions

The mesh version is the real look. The part version (plain Roblox parts, no uploads) has to be charming on its own: same
silhouette, same colours, built-in materials used on purpose (`Fabric`, `WoodPlanks`, `Wood`, `Cobblestone`, `Slate`, `Sand`, `Snow`,
`Ice`, `Metal`, `Neon`, `Glass`), balls and cylinders for round things, never a pile of grey boxes.
