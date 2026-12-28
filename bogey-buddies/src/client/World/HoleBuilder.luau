--!strict
--[[
	Puts a hole into the world: its pieces, props, lights, land and water, and the game's own cup, flag and tee marker.
	All of it exists on this player's machine only and is for looking at. Balls roll on the hole's physics data, and the
	places where avatars stand are made elsewhere.

		local built = HoleBuilder.build(hole, CFrame.new(Content.origin(1)), library, { course = course })
		if built:wait() then -- false when it was destroyed before it was finished
			...
		end
		built:update(seconds) -- every frame, with the time since the hole started
		built:destroy()

	Building is spread over frames, so a hole can be prepared while another one is played.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtLibrary = require(script.Parent.ArtLibrary)
local ArtTypes = require(script.Parent.ArtTypes)
local Content = require(ReplicatedStorage.Shared.Content)
local Flag = require(script.Parent.Flag)
local PieceBuilder = require(script.Parent.PieceBuilder)
local PropCache = require(script.Parent.PropCache)
local Rig = require(script.Parent.Rig)
local TerrainBuilder = require(script.Parent.TerrainBuilder)
local Theme = require(script.Parent.Theme)
local Values = require(script.Parent.Values)

local BUDGET = 4 -- milliseconds of work per frame
local WEAK_LIGHTS = 4 -- a slow device shows only this many lights

export type Options = {
	course: Content.Course?, -- gives the flag, the tee marker and the sea their colours
	weak: boolean?, -- for slow devices: no small extras, fewer lights, unseen scenery stands still
	budgetMs: number?, -- math.huge builds everything at once
}

-- What other systems need to know about the scenery. cframe is always up to date, `moving` tells whether it changes.
export type SoundMarker = { sound: string, range: number, cframe: CFrame, moving: boolean }
export type EffectMarker = { effect: string, scale: number, color: Color3?, cframe: CFrame, moving: boolean }
-- A prop where the hole wants it. Parts that do not move are left alone from now on, so anybody may play with them.
export type PropMarker = { prop: string, model: Model, cframe: CFrame, moving: boolean }

type Data = {
	hole: Content.Hole,
	origin: CFrame,
	library: ArtLibrary.ArtLibrary,
	options: Options,

	model: Model,
	cup: Model?,
	flag: Model?,
	teeMarker: Model?,
	sounds: { SoundMarker },
	effects: { EffectMarker },
	props: { PropMarker },
	done: boolean,

	_thread: thread?,
	_heir: any, -- the same hole, while it is built again
	_waiting: { thread },
	_destroyed: boolean,
	_pauseAt: number,
	_batch: Folder, -- finished things that are not in the world yet
	_rig: Rig.Rig,
	_joints: { [string]: Rig.Joint },
	_cloth: Flag.Flag?,
	_land: TerrainBuilder.TerrainBuilder?,
	_seaFloor: Part?, -- until the hole is shown for the first time
	_lights: number,
}

local HoleBuilder = {}

local BuiltHole = {}
BuiltHole.__index = BuiltHole

export type BuiltHole = typeof(setmetatable({} :: Data, BuiltHole))

-- Lights need a part to sit on.
local lampPrototype = Instance.new("Part")
lampPrototype.Name = "Light"
lampPrototype.Size = Vector3.one * 0.1
lampPrototype.Transparency = 1
lampPrototype.Anchored = true
lampPrototype.CanCollide = false
lampPrototype.CanTouch = false
lampPrototype.CanQuery = false
lampPrototype.CastShadow = false

-- Working in frames ---------------------------------------------------------------------------------------------------

-- Called after every bit of work: waits for the next frame once this one's time is used up.
function BuiltHole._step(self: BuiltHole)
	if os.clock() < self._pauseAt then
		return
	end
	self:_showBatch()
	task.wait()
	self:_startSlice()
end

function BuiltHole._startSlice(self: BuiltHole)
	self._pauseAt = os.clock() + (self.options.budgetMs or BUDGET) / 1000
end

-- Everything built in one frame enters the world together, which is much cheaper than part by part.
function BuiltHole._showBatch(self: BuiltHole)
	self._batch.Parent = self.model
	self._batch = Instance.new("Folder")
end

-- Scenery --------------------------------------------------------------------------------------------------------------

-- What a piece or prop with these numbers rides on: a mover of the hole's physics, a motion of its scenery, or one
-- riding on the other.
function BuiltHole._joint(self: BuiltHole, mover: number?, decor: number?): Rig.Joint?
	if not mover and not decor then
		return nil
	end
	local key = `{mover or 0} {decor or 0}`
	local joint = self._joints[key]
	if not joint then
		local record = if decor then self.hole.art.movers[decor] else self.hole.physics.movers[mover]
		local parent = if decor then self:_joint(mover) else nil
		joint = self._rig:joint(Values.mover(record), parent, self.origin, 1, decor ~= nil)
		self._joints[key] = joint
	end
	return joint
end

function BuiltHole._piece(
	self: BuiltHole,
	piece: ArtTypes.Piece,
	asMesh: boolean,
	paints: { PieceBuilder.Paint }
)
	local joint = self:_joint(piece.mover, piece.decor)
	PieceBuilder.build(piece, asMesh, paints, self.origin, nil, self.library, function(part)
		part.Parent = self._batch
		if joint then
			Rig.attach(joint, part)
		end
		self:_step()
	end)
end

-- Lights, sounds and effects of a hole or prop. frame: its place in the world. jointOf: what an entry rides on.
function BuiltHole._extras(
	self: BuiltHole,
	art: ArtTypes.Art,
	frame: CFrame,
	scale: number,
	jointOf: (entry: any) -> Rig.Joint?
)
	local function place(at: ArtTypes.Frame): CFrame
		local inside = Values.frame(at)
		return frame * (inside.Rotation + inside.Position * scale)
	end
	for _, light in art.lights or {} do
		if self.options.weak and self._lights >= WEAK_LIGHTS then
			break
		end
		self._lights += 1
		local part = lampPrototype:Clone()
		part.CFrame = place(light.at)
		local lamp = Instance.new("PointLight")
		lamp.Color = Values.color(light.color)
		lamp.Range = light.range * scale
		lamp.Brightness = light.brightness
		lamp.Parent = part
		part.Parent = self._batch
		local joint = jointOf(light)
		if joint then
			Rig.attach(joint, part)
		end
	end
	for _, entry in art.sounds or {} do
		local joint = jointOf(entry)
		local marker: SoundMarker = {
			sound = entry.sound,
			range = entry.range * scale,
			cframe = place(entry.at),
			moving = joint ~= nil,
		}
		table.insert(self.sounds, marker)
		if joint then
			Rig.attachMarker(joint, marker)
		end
	end
	for _, entry in art.effects or {} do
		local joint = jointOf(entry)
		local marker: EffectMarker = {
			effect = entry.effect,
			scale = (entry.scale or 1) * scale,
			color = if entry.color then Values.color(entry.color) else nil,
			cframe = place(entry.at),
			moving = joint ~= nil,
		}
		table.insert(self.effects, marker)
		if joint then
			Rig.attachMarker(joint, marker)
		end
	end
end

-- Puts a copy of a prop into the current batch. Nothing comes back when there is no such prop.
function BuiltHole._prop(
	self: BuiltHole,
	name: string,
	frame: CFrame,
	scale: number,
	tint: string?,
	carrier: Rig.Joint?
): Model?
	if not Content.hasProp(name) then
		warn(`{self.hole.id}: there is no prop called "{name}"`)
		return nil
	end
	local template = PropCache.get(self.library, name, tint)
	local model = template.model:Clone()
	local function settle(parts: { Instance }, joint: Rig.Joint?)
		for _, part in parts do
			if part:IsA("BasePart") then
				local inside = part.CFrame
				part.Size *= scale
				part.CFrame = frame * (inside.Rotation + inside.Position * scale)
				if joint then
					Rig.attach(joint, part)
				end
			end
		end
	end
	settle(model:GetChildren(), carrier)
	local joints: { Rig.Joint } = {}
	for number, mover in template.movers do
		joints[number] = self._rig:joint(mover, carrier, frame, scale, true)
		settle((model :: any)[PropCache.groupName(number)]:GetChildren(), joints[number])
	end
	model.WorldPivot = frame -- whoever makes a prop bounce scales it around its own origin
	self:_extras(template.art, frame, scale, function(entry)
		return if entry.decor then joints[entry.decor] else carrier
	end)
	model.Parent = self._batch
	return model
end

function BuiltHole._placement(self: BuiltHole, placement: ArtTypes.Placement)
	local joint = self:_joint(placement.mover, placement.decor)
	local frame = self.origin * Values.frame(placement.at)
	local model = self:_prop(placement.prop, frame, placement.scale or 1, placement.tint, joint)
	if model then
		local marker: PropMarker =
			{ prop = placement.prop, model = model, cframe = frame, moving = joint ~= nil }
		table.insert(self.props, marker)
		if joint then
			Rig.attachMarker(joint, marker)
		end
	end
end

-- Cup, flag and tee marker are the same on all holes, so the hole files do not mention them.
function BuiltHole._furniture(self: BuiltHole)
	local physics = self.hole.physics
	if not physics then
		return -- the clubhouse
	end
	local course = self.options.course
	local ahead = -Vector3.zAxis
	local cup = self.origin
		* Values.standing(Values.vector(physics.cup), Values.vector(physics.cupUp or { 0, 1, 0 }), ahead)
	self.cup = self:_prop("cup", cup, 1)
	local flag = self:_prop("flag", cup, 1, if course then course.flag else nil)
	self.flag = flag
	self._cloth = if flag then Flag.new(flag, cup) else nil
	local tee = Values.standing(Values.vector(physics.tee), Vector3.yAxis, Values.vector(physics.look))
	self.teeMarker = self:_prop("tee_marker", self.origin * tee, 1, if course then course.accent else nil)
end

-- Land ----------------------------------------------------------------------------------------------------------------

function BuiltHole._terrain(self: BuiltHole, sculpted: boolean)
	local terrain: ArtTypes.Terrain? = self.hole.terrain
	if not terrain then
		return
	end
	local land = TerrainBuilder.new(terrain, self.origin, sculpted)
	self._land = land
	self._seaFloor = land:seaFloor(Theme.waterColor(self.options.course))
	land:write(function()
		self:_step()
	end)
end

-- Life of a hole ------------------------------------------------------------------------------------------------------

-- A mistake in one entry of a file must not cost the players the rest of the hole: report it and go on.
function BuiltHole._try(self: BuiltHole, what: string, work: () -> ())
	local problem: string? = nil
	xpcall(work, function(message)
		problem = debug.traceback(tostring(message))
	end)
	if problem then
		task.spawn(error, `{self.hole.id}: {what} could not be built: {problem}`, 0)
	end
	self:_step()
end

function BuiltHole._build(self: BuiltHole)
	self:_startSlice()
	local art: ArtTypes.Art = self.hole.art
	local paints = PieceBuilder.paints(art.paints)
	local pieces = art.pieces or {}
	local sculpted = PieceBuilder.sculpted(pieces, self.library)
	local sculptedLand = false
	for _, piece in pieces do
		sculptedLand = sculptedLand or (sculpted[piece] and PieceBuilder.isLand(piece))
		self:_try(piece.name, function()
			self:_piece(piece, sculpted[piece], paints)
		end)
	end
	self:_try("the cup", function()
		self:_furniture()
	end)
	self:_try("a light, sound or effect", function()
		self:_extras(art, self.origin, 1, function(entry)
			return self:_joint(entry.mover, entry.decor)
		end)
	end)
	for _, placement in art.props or {} do
		if not (placement.detail and self.options.weak) then
			self:_try(placement.prop, function()
				self:_placement(placement)
			end)
		end
	end
	self:_try("the land", function()
		self:_terrain(sculptedLand)
	end)
	self:_showBatch()
end

-- Starts building and returns at once. origin: where the hole's own zero lies; holes with land need an upright one
-- whose x and z are multiples of 4.
function HoleBuilder.build(
	hole: Content.Hole,
	origin: CFrame,
	library: ArtLibrary.ArtLibrary,
	options: Options?
): BuiltHole
	local model = Instance.new("Model")
	model.Name = hole.id
	model.WorldPivot = origin
	model.Parent = workspace
	local self = setmetatable(
		{
			hole = hole,
			origin = origin,
			library = library,
			options = options or {},
			model = model,
			sounds = {},
			effects = {},
			props = {},
			done = false,
			_waiting = {},
			_destroyed = false,
			_pauseAt = 0,
			_batch = Instance.new("Folder"),
			_rig = Rig.new(),
			_joints = {},
			_lights = 0,
		} :: Data,
		BuiltHole
	)
	self._thread = task.spawn(function()
		self:_build()
		self.done = true
		self:_wake()
	end)
	return self
end

function BuiltHole._wake(self: BuiltHole)
	local waiting = self._waiting
	self._waiting = {}
	for _, thread in waiting do
		task.spawn(thread, self.done)
	end
end

-- Waits until everything is there. Returns false when the hole was destroyed before that.
function BuiltHole.wait(self: BuiltHole): boolean
	if self.done or self._destroyed then
		return self.done
	end
	table.insert(self._waiting, coroutine.running())
	local complete: boolean = coroutine.yield()
	return complete
end

-- Whether it was destroyed.
function BuiltHole.isGone(self: BuiltHole): boolean
	return self._destroyed
end

-- Moves windmills, bridges, scenery and the flag to where they are `time` seconds after the hole started.
function BuiltHole.update(self: BuiltHole, time: number)
	local camera = workspace.CurrentCamera
	self._rig:update(time, if self.options.weak and camera then camera.CFrame else nil)
	local cloth = self._cloth
	if cloth then
		cloth:update(time)
	end
	-- The bottom of the sea reaches to the horizon, so it would show up under the hole that is played while this one
	-- is still being prepared. Nobody updates a hole before it is its turn.
	local floor = self._seaFloor
	if floor then
		floor.Parent = self.model
		self._seaFloor = nil
	end
end

-- Raises the flag when a ball is near: 0 leaves it in the cup, 1 takes it out of the way. It glides there by itself.
function BuiltHole.setFlagLift(self: BuiltHole, amount: number)
	local cloth = self._cloth
	if cloth then
		cloth:setLift(amount)
	end
end

--[[
	Builds the same hole once more in the same place, because something in the library has changed, and returns it when it is
	finished. Until this one is destroyed, both stand there. `step` is called every frame meanwhile. Returns nil when this
	hole was destroyed before that: then the other one is gone, too. Also when it is being built again already: nobody would
	take a third one away.
]]
function BuiltHole.again(self: BuiltHole, step: (second: BuiltHole) -> ()): BuiltHole?
	if self._destroyed or self._heir then
		return nil
	end
	local second = HoleBuilder.build(self.hole, self.origin, self.library, self.options)
	self._heir = second
	while not second.done and not self._destroyed do
		step(second)
		task.wait()
	end
	self._heir = nil
	return if self._destroyed then nil else second
end

-- Removes the hole; also stops building it if that is still going on. keepsLand: another build of the same hole has written
-- its land and water into the same place, so they stay.
function BuiltHole.destroy(self: BuiltHole, keepsLand: boolean?)
	if self._destroyed then
		return
	end
	self._destroyed = true
	local heir = self._heir
	if heir then
		heir:destroy() -- at the same moment, because this place may be needed for another hole
	end
	local thread = self._thread
	if thread and not self.done then
		task.cancel(thread)
	end
	self.model:Destroy()
	self._batch:Destroy()
	local floor = self._seaFloor
	if floor then
		floor:Destroy()
	end
	local land = self._land
	if land and not keepsLand then
		land:clear()
	end
	self:_wake()
end

return HoleBuilder
