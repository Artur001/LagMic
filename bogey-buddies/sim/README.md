# rosim: the game without Roblox Studio

`sim/host` is a small command line program (`rosim`) that runs Luau with Roblox's native vectors. `sim/lib/engine` is a
stand-in for the Roblox engine written on top of it: one server and any number of clients in one process, on virtual time.
It runs the place file we really ship, so a whole multiplayer match can be tested in seconds, and wrong API use raises
errors like it would in Studio.

## Extending the engine: `services/` and `gui/`

Status: the engine launches, clients join, scripts, replication, remotes and characters work. Members without behaviour yet
say so when called.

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
`session:addClient`, with defaults filled in: `name`, `userId`, `friends`, `viewport`, `input`, `fps`, `latency`, `clockSkew`, plus any extra fields your service wants to read).
