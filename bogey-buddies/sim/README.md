# rosim: the game without Roblox Studio

`sim/host` is a small command line program (`rosim`) that runs Luau with Roblox's native vectors. `sim/lib/engine` is a
stand-in for the Roblox engine written on top of it: one server and any number of clients in one process, on virtual time.
It runs the place file we really ship, so a whole multiplayer match can be tested in seconds, and wrong API use raises
errors like it would in Studio.

## Writing a test

`sim/lib/game.luau` starts the real game (see its first comment); `Engine.launch` starts any place:

```luau
local Engine = load("sim/lib/engine/init.luau")
local session = Engine.launch({ place = "build/test_place.json", latency = 0.05, jitter = 0.005, loss = 0.02, seed = 1 })
local ana = session:addClient({ name = "Ana", userId = 101, input = "Touch", viewport = { 844, 390 } })
session:run(5)                                             -- five virtual seconds
session:runUntil(function() return ... end, 30)            -- whether it became true within 30
local value = ana:exec(function(env) return env.workspace:GetAttribute("X") end) -- as a script of that client
session.server.game, ana.game, ana.player                  -- every peer has its own DataModel
session.errors, session.warnings, session.prints           -- { peer, script, message, time }
session:removeClient(ana)
```

`place` may also be a table like the one in `tests/engine.spec.luau`. Everything repeats exactly for the same seed. Remember that events
are deferred: a handler runs at the next `task.wait()` or `session:run()`, not inside the line that caused it.
`session:addClient` takes `name`, `userId`, `friends`, `viewport` (default 1280 x 720), `safeArea` (`{ left = 47, right = 47, bottom = 21 }` for a phone
with a cutout), `input` (`"MouseAndKeyboard"`, `"Touch"`, `"Gamepad"`), `fps`, `latency`, `clockSkew`, `busy` (seconds that
pass with every call of `os.clock`, normally none: with 0.001 a budget of 12 ms is used up after 12 pieces of work and frames get
longer, as on a slow phone; `ana.client.options.busy` may change at any time), and what `lib/engine/services/README.md` lists.

### Hands and eyes
With `game:join("Ana")` of `game.luau` these are methods of `ana.client`. Positions are pixels of the whole screen, the top bar included.

| Call | What the player does |
|---|---|
| `tap(target)` | Taps or clicks an element, or a text on the screen: `tap("Vote")`. With a gamepad the element gets selected and A is pressed. **Fails and says why** when a real player could not do it: hidden, off the screen, covered (by what), switched off, no button there. |
| `tapAt(x, y)` | Taps whatever is there. |
| `drag(x1, y1, x2, y2, seconds?)` | Presses, moves, lets go; the session runs meanwhile. Scrolls lists with a finger. |
| `scrollTo(object)` | Scrolls the lists around an element until it can be seen. |
| `type(text)` | Types into the text box that has the focus (tap it first). `"\n"` presses Enter. |
| `key(keyCode)`, `keyDown`, `keyUp` | Keyboard. Enums come from `client:exec(function(env) return env.Enum end)`. |
| `mouseMove(x, y)`, `mouseDown(button?)`, `mouseUp(button?)`, `mouseWheel(notches)` | Mouse. |
| `attach("Keyboard" or "Gamepad")` | The player connects one while the game runs, for example to a tablet. |
| `touchStart(id, x, y)`, `touchMove(id, x, y)`, `touchEnd(id)` | Fingers, several at a time with different ids. |
| `gamepad(keyCode, value?)`, `stick(keyCode, x, y)` | A button (press and release without `value`; true, false, or 0 to 1 for triggers), a thumbstick. |
| `setWindowFocus(false)` | The player looks at another window; everything held down is let go. |
| `findText(text)` | The element that shows this text, or nil. An exact match wins over a part. Only what can be read: not hidden, clipped or buried. |
| `texts()` | All texts that can be read, those in front first. |

Inputs reach the scripts right away, in Roblox's order: elements, bound actions, `UserInputService` with `gameProcessed`.

### Layout problems
`client:checkLayout()` judges what is on the screen now, so open the menu first. It returns `{ { kind, object, path, message } }`; empty means fine.

```luau
for _, problem in ana.client:checkLayout() do print(problem.kind, problem.message) end
```

| Kind | Meaning |
|---|---|
| `text`, `tiny` | A text does not fit its box, or is lower than 9 pixels. |
| `overlap` | Two texts are written over each other. |
| `clipped`, `scroll` | A parent cuts off an element; something lies beyond the canvas of a list. |
| `offscreen`, `topbar` | Outside the screen or behind the cutout; under the platform's own buttons. |
| `small`, `covered` | A button is smaller than 44 x 44, or something keeps taps from it. |
| `font`, `markup` | Unknown font, broken rich text. |

Try at least a phone (`{ 844, 390 }` with a `safeArea`), a tablet (`{ 1180, 820 }`) and a screen (`{ 1920, 1080 }`), and once
`preferredTextSize = "Largest"`. Text widths come from free fonts that resemble Roblox's: leave a few pixels of room.

### Pictures
```luau
host.writeFile("gui.json", host.jsonEncode(ana.client:dumpGui()))     -- node tools/render/gui.mjs gui.json gui.png
host.writeFile("scene.json", host.jsonEncode(ana.client:dumpScene()))
```
`dumpScene()` lists what the client has in its Workspace:

| Field | Content |
|---|---|
| `camera` | `cframe` (12 numbers as from `GetComponents`), `fov`, `viewport` |
| `parts` | `name, shape` (`Block, Ball, Cylinder, Wedge, CornerWedge, Ellipsoid`), `mesh` (name of a MeshPart), `cframe, size, color, material, transparency, reflectance, shadow`; invisible parts are left out |
| `terrain` | the calls that shaped it and its colours |
| `lights`, `emitters`, `trails`, `gui` | lights with `class` and `cframe`; steady particles with `texture`, `rate`, `at`; names of trails, beams and BillboardGuis |
| `lighting`, `effects` | the settings of `Lighting`, its children with `class` |

### Speed
A match with 12 clients runs about ten times faster than real time. To see where the time goes, `ROSIM_PROFILE=profile.txt rosim test.luau` writes one line per
call stack, sampled every millisecond (`samples outer;...;inner`).

## What is simulated, what is not
Real: scripts, modules, scheduler, deferred signals, properties with types and limits, attributes, tags, tweens, replication with delay and order, remotes with
their copy rules and limits, late joiners, characters that walk, stand and are moved, rays and overlaps, terrain, layout, input, and the services in `lib/engine/services`.

- **No physics engine.** Unanchored parts stay where they are, constraints and forces do nothing, `Touched` never fires. Characters
  walk along the ground without bumping into things.
- Rays and overlaps treat wedges, meshes and unions as their boxes and ignore collision groups.
- `EncodingService`, the network of `HttpService`, streaming, parallel Luau and `EditableMesh` are missing.
- Changes a client makes to its own character are not sent to the server except for the movement.
- Any method that is missing raises `"Class:Method is not implemented in rosim"`; add it as described below.

## Extending the engine: `services/` and `gui/`

Every file directly in `sim/lib/engine/services/` and `sim/lib/engine/gui/` returns `function(engine) ... end`. The files run
in alphabetical order (services first) once per `Engine.launch`, before any instance exists. Locals inside that function are
therefore state of one session. Put helpers in a subfolder and load them with `engine.include("gui/lib/layout.luau")` (path
relative to `sim/lib/engine/`): included files run once per process, so their locals are shared by all sessions.

```luau
-- sim/lib/engine/services/Example.luau
return function(engine)
	engine.session.inviteLog = {}

	engine.methods("SocialService", {
		-- peer: the server or client that made the call. self: the instance, as scripts see it.
		CanSendGameInviteAsync = function(peer, self, player, recipientId)
			if peer.isServer then
				engine.fail("SocialService:CanSendGameInviteAsync can only be called from the client")
			end
			engine.yieldFor(peer, 0.1) -- yields the calling script for 0.1 virtual seconds
			return true
		end,
	})

	engine.onCreate("Sound", function(peer, self)
		engine.raw(self).soundState = { startedAt = nil } -- own fields on the raw record are fine
	end)
	engine.getters("Sound", {
		IsPlaying = function(peer, self)
			return engine.raw(self).props.Playing
		end,
	})
	engine.setters("Sound", {
		Playing = function(peer, self, value, old)
			engine.fire(self, if value then "Played" else "Stopped", self.SoundId)
		end,
	})
	engine.onFrame(function(peer, dt) end)
end
```

### Registering behaviour
A registration for a base class works for all subclasses; the most specific class wins. Names that are not in the API
database are refused at load time, so typos surface at once.

| Call | Meaning |
|---|---|
| `engine.methods(class, { Name = function(peer, self, ...) end })` | Implements a method. Arguments are already checked and converted by the API database: missing or wrong ones raised an error, enum names became EnumItems, defaults are filled in. May yield. A method without an implementation raises `"Class:Method is not implemented in rosim"`. |
| `engine.getters(class, { Prop = function(peer, self) return value end })` | Computed property, called on every read (also of read-only properties). `raw.props.Prop` still holds what was last written. |
| `engine.setters(class, { Prop = function(peer, self, value, old) end })` | Runs after a write was checked and stored. Not called when the value did not change. |
| `engine.callbacks(class, { OnX = function(peer, self, fn) end })` | A callback member (`OnServerInvoke`...) was assigned; `raw.callbacks.OnX` holds it. |
| `engine.onCreate(class, function(peer, self) end)` | Every new instance of the class or a subclass, however it came to be, before its properties are filled in. |
| `engine.onChanged(class, function(peer, self, property) end)` | Immediately after any property changed, including `Parent` and `Name`. Good for invalidating caches. |
| `engine.onDestroy(class, function(peer, self) end)` | The instance is being destroyed (still has its parent). |
| `engine.onEnterGame(class, fn(peer, self))`, `engine.onLeaveGame(class, fn)` | The instance became, or stopped being, a descendant of `game`. |
| `engine.onEnterWorld(class, fn(peer, self))`, `engine.onLeaveWorld(class, fn)` | The same for `Workspace`. |
| `engine.onFrame(function(peer, dt) end)` | Every rendered frame of a client (before `PreRender` handlers), every heartbeat of the server. |
| `engine.onPhase(phase, function(peer, dt) end)` | A certain point of the frame, before the scripts' handlers of the same name: `"Input"`, `"PreRender"` (clients only), `"PreAnimation"`, `"PreSimulation"`, `"PostSimulation"`, `"Heartbeat"`. |
| `engine.onPeer(function(peer) end)` | A server or client was created; its DataModel exists, its scripts have not started. |
| `engine.onPeerRemoved(function(peer) end)` | A client left. |
| `engine.clientMethods({ tap = function(client, ...) end })` | Adds `client:tap(...)` for tests. `engine.peerMethods` also covers the server, `engine.sessionMethods` adds to `session`. |
| `engine.globals({ name = value })` | Adds a global to every script. |

### Working with instances
| Call | Meaning |
|---|---|
| `engine.raw(self)` | The record behind an instance (below). |
| `engine.new(peer, className, parent?)` | Creates an instance as the engine, also of classes scripts cannot create (`InputObject`, `AnimationTrack`...). |
| `engine.service(peer, name)` | The peer's service, like `game:GetService`. |
| `engine.setInternal(self, "TimeLength", 1.2)` | Writes a property as the engine: read-only and protected ones too. Fires the change signals and replicates like any write. |
| `engine.fire(self, "Ended", ...)` | Fires an event member. Handlers run deferred. |
| `engine.isA(self, className)` | Like `IsA`, false for non-instances. |
| `engine.counterpart(self, peer)` | The same replicated instance on another peer, or nil. |
| `engine.clientOf(player)` | The client peer that belongs to a `Player` instance of any peer, or nil. |

`raw` is a plain table: `raw.instance` (what scripts see), `raw.className`, `raw.class`, `raw.peer`, `raw.props` (stored value or
the default, never runs a getter; unknown names give nil), `raw.children` (array of **raw** records, in order), `raw.parent`
(a **raw** record or nil), `raw.destroyed`. Read it freely, never write to these fields. Own extra fields are welcome.

### Time, threads, errors
| Call | Meaning |
|---|---|
| `engine.session` | The running session: `.now` (virtual seconds), `.options`, `.server`, `.clients`, `.errors`, `.warnings`. Logs of a service belong here too. |
| `engine.yieldFor(peer, seconds)` | Suspends the calling thread. |
| `engine.spawn(peer, fn, ...)`, `engine.defer(peer, fn, ...)`, `engine.delay(peer, seconds, fn, ...)` | Like `task.*`, owned by that peer. |
| `engine.running()`, `engine.resume(peer, thread, ...)` | For waiting on something else: `local t = engine.running(); ...; return coroutine.yield()`. |
| `engine.fail(message)` | Raises an API error that points at the script line which made the call. Plain `error` is for bugs in the engine itself. |
| `engine.warn(peer, message)` | Same as a script calling `warn`; also recorded in `session.warnings`. |
| `engine.unixTime(peer)` | Seconds since 1970 on the clock of that peer (a client's clock is off by its `clockSkew`). |
| `engine.random()` | 0 to 1 from the session's seeded generator. Never use `math.random`, runs must repeat exactly. |

### Values
`engine.datatypes` holds the constructor tables (`Vector3`, `Vector2`, `CFrame`, `Color3`, `UDim2`, `Rect`, `Font`, ...), `engine.Enum` the enums.
`engine.signal(peer, name)` returns a free-standing `RBXScriptSignal` and a function that fires it.
`engine.object(typeName, fields, methods?)` makes a read-only value whose `typeof` is `typeName`, for small types that are not instances.

### Peers
`peer.isServer`, `peer.name` (`"server"` or the player name), `peer.game`, `peer.workspace`, `peer.player` (the client's own `Player`), `peer.options` (the table given to
`session:addClient`, with defaults filled in: `name`, `userId`, `friends`, `viewport`, `input`, `fps`, `latency`, `clockSkew`, `busy`, plus any extra fields your service wants to read).

## Pictures of the game

`Shot.take(client, name, options?)` (`sim/lib/shot.luau`) writes what a client sees to `build/shots/<name>.scene.json` and `.gui.json`;
`node tools/render/shot.mjs <name>` draws them.

```luau
local Shot = load("sim/lib/shot.luau")
local game = Game.launch() -- plain parts; the sculpted version: Game.launch({ place = Shot.placeWithArt("build/real_place.json") })
local ana = game:join("Ana", { viewport = { 844, 390 } })
game:run(4)
Shot.take(ana.client, "aiming")
Shot.take(ana.client, "rolling", { trails = 0.5 }) -- lets the game run on for half a second and shows the trails of that time
Shot.take(ana.client, "from_above", { view = { eye = Vector3.new(0, 160, 40), target = Vector3.new(0, 100, -30), fov = 50 } }) -- no interface
```

The scene file holds `client:dumpScene()` plus what `Shot` adds. Lengths are studs, colours `"RRGGBB"`, a `cframe` is the twelve numbers of
`CFrame:GetComponents()`, a sequence is a list of `[time, value]`.

| Field | Content |
|---|---|
| `camera` | `cframe`, `fov`, `viewport` [width, height] in points |
| `parts` | everything visible: `name`, `shape` (`Block Wedge CornerWedge Cylinder Ball Ellipsoid`), `cframe`, `size`, `color`, `material`, `transparency` (with `LocalTransparencyModifier`), `reflectance`, `shadow`; a MeshPart has its name as `mesh` and is looked up in `assets/art/index/` |
| `looks` | the SurfaceAppearance of mesh parts: `mesh`, `at` (position of the part), `picture`, `color` |
| `terrain` | `calls` in order and `materials` by slot number (`material`, `color` as three numbers 0 to 1). A call is `{ op: "voxels", corner, count, material, solid, liquid }` with one byte per voxel in base64 (x fastest, then y; a missing channel stays as it was), a shape `{ op: "block" \| "ball" \| "cylinder" \| "wedge", cframe, size, material }`, or `{ op: "replace", low, high, from, to }`. Slot 0 is air, 1 water |
| `water` | how the water of the terrain looks |
| `lights` | `class`, `cframe` (front = where a spot shines), `Color`, `Brightness`, `Range`, `Angle` |
| `emitters` | settings of every steady emitter and of every burst (`burst` particles, `age` seconds ago) that is still in the air |
| `beams`, `trails` | both ends, curve, width and look; a trail has the `history` of its ends |
| `lighting`, `effects` | properties of Lighting and of the atmosphere, clouds, sky, bloom and colour correction objects |
| `time` | seconds since the session began |

In the interface file every element is what `client:dumpGui()` says. A ViewportFrame has a `scene` of its own (`parts`, `looks`, `camera`,
`ambient`, `lightColor`, `lightDirection`), so that pictures of the shop show the real balls and hats.

Pictures of our own art files have addresses like `bogey://image/icons` and `bogey://look/turf` in a place made by `Shot.placeWithArt`.
