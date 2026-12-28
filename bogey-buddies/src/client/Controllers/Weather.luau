--!strict
--[[
	What is in the air: pollen, snow, sea spray, fireflies or stardust around the camera, as the course wants it, and the
	steady effects of the scenery such as torches, smoke, mist and fountains. The recipes are in Fx/Scenery.

	The hole that is played is dressed by itself. Another scene that was made by the HoleBuilder, like the clubhouse:

		local undress = Weather.dress(built)
		Weather.air("pollen")     -- nil: whatever the course has
		undress()
]]

local GuiService = game:GetService("GuiService")

local Art = require(script.Parent.Parent.Art)
local Emitters = require(script.Parent.Parent.Fx.Emitters)
local Frame = require(script.Parent.Parent.Frame)
local HoleBuilder = require(script.Parent.Parent.World.HoleBuilder)
local Holes = require(script.Parent.Holes)
local Pops = require(script.Parent.Parent.Fx.Pops)
local Quality = require(script.Parent.Parent.Quality)
local Scenery = require(script.Parent.Parent.Fx.Scenery)
local Settings = require(script.Parent.Settings)
local others = require(script.Parent.Parent.UI.Others)

type Stream = Scenery.Stream
type Rig =
	{ part: Part, emitters: { ParticleEmitter }, layers: { Emitters.Layer }, on: boolean, share: number }
type Dressed = {
	built: HoleBuilder.BuiltHole,
	seen: number, -- how many markers are done; the scenery may still be growing
	rigs: { { rig: Rig, marker: HoleBuilder.EffectMarker, turn: CFrame } },
}

local SHARE = { 0.34, 0.67, 1 } -- of the particles, by quality level
local REACH = { 75, 120, 170 } -- studs from the camera to which steady effects run
local CHECK = 0.3 -- seconds between looks at what is near
local AHEAD = 24 -- the box of air is a bit in front of the camera
local STEP = 5 -- it follows in steps of this many studs
local JUMP = 45 -- further than this, the air there has to be filled at once
local FRONT = CFrame.Angles(-math.pi / 2, 0, 0) -- turns up to the front

local Weather = {}

local folder = Instance.new("Folder")
folder.Name = "Weather"

local dressed: { Dressed } = {}
local asked: string? = nil -- air that somebody wants instead of the course's
local blowing: { [string]: Rig } = {}
local current: Rig? = nil
local lastCheck = 0
local calm = false
local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function newRig(name: string, stream: Stream, scale: number, tint: Color3?): Rig
	local box = stream.box
	local part = Instance.new("Part")
	part.Name = name
	part.Size = if box then Vector3.new(box[1], box[2], box[3]) * scale else Vector3.one * 0.05
	if box and stream.front then
		part.Size = Vector3.new(box[1], box[3], box[2]) * scale -- the part is tipped over
	end
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	local emitters = {}
	for index, layer in stream.layers do
		local emitter = Emitters.new(layer, scale, tint)
		emitter.Parent = part
		emitters[index] = emitter
	end
	return { part = part, emitters = emitters, layers = stream.layers, on = false, share = 1 }
end

local function switch(rig: Rig, on: boolean, share: number)
	if on and rig.share ~= share then
		rig.share = share
		for index, layer in rig.layers do
			rig.emitters[index].Rate = (layer.rate or 1) * share
		end
	end
	if rig.on ~= on then
		rig.on = on
		for _, emitter in rig.emitters do
			emitter.Enabled = on
		end
	end
end

-- The markers of the scenery ---------------------------------------------------------------------------------------------------

-- A portal glows in the colour that the hole gave to its frame.
local function colourOf(built: HoleBuilder.BuiltHole, marker: HoleBuilder.EffectMarker): Color3?
	if marker.color then
		return marker.color
	elseif marker.effect == "portal" then
		for _, prop in built.props do
			if (prop.cframe.Position - marker.cframe.Position).Magnitude < 4 * marker.scale then
				local colour = Pops.colour(prop :: any)
				if colour then
					return colour
				end
			end
		end
	end
	local usual = Scenery.usual[marker.effect]
	return if usual then Color3.fromHex(usual) else nil
end

local function addMarkers(scene: Dressed)
	local built = scene.built
	-- Props are listed after their markers, and a portal needs its prop: so wait until all is there.
	if not built.done then
		return
	end
	while scene.seen < #built.effects do
		scene.seen += 1
		local marker = built.effects[scene.seen]
		local stream = Scenery.markers[marker.effect]
		if stream then
			local rig = newRig(marker.effect, stream, marker.scale, colourOf(built, marker))
			local turn = if stream.front then FRONT else CFrame.identity
			rig.part.CFrame = marker.cframe * turn
			rig.part.Parent = folder
			table.insert(scene.rigs, { rig = rig, marker = marker, turn = turn })
		else
			warn(`{built.hole.id}: there is no effect called "{marker.effect}"`)
		end
	end
end

function Weather.dress(built: HoleBuilder.BuiltHole): () -> ()
	local scene: Dressed = { built = built, seen = 0, rigs = {} }
	table.insert(dressed, scene)
	return function()
		local index = table.find(dressed, scene)
		if index then
			table.remove(dressed, index)
			for _, entry in scene.rigs do
				entry.rig.part:Destroy()
			end
		end
	end
end

-- The air ----------------------------------------------------------------------------------------------------------------------

local function wantedAir(): string?
	local hole = Holes.current
	return asked or if hole then hole.course.air else nil
end

-- Another air than the course's, nil goes back to it.
function Weather.air(name: string?)
	asked = name
end

local function airShare(): number
	return SHARE[Quality.level] * (if calm then 0.4 else 1)
end

local function followCamera(camera: Camera)
	local name = wantedAir()
	local stream = if name then Scenery.air[name] else nil
	local rig = if name then blowing[name] else nil
	if name and stream and not rig then
		rig = newRig(`Air_{name}`, stream, 1, nil)
		blowing[name] = rig
	end
	if current ~= rig then
		if current then
			switch(current, false, current.share)
			current.part.Parent = nil
		end
		current = rig
		if rig then
			rig.part.CFrame = CFrame.new(0, 5000, 0) -- so that the air counts as empty
			rig.part.Parent = folder
			return -- filled at the next look: the engine may lose particles of an emitter it has not seen yet
		end
	end
	if not rig then
		return
	end
	switch(rig, true, airShare())
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, look.Y * 0.4, look.Z)
	local centre = camera.CFrame.Position + flat * AHEAD
	local moved = (centre - rig.part.Position).Magnitude
	if moved > STEP then
		rig.part.CFrame = CFrame.new(centre)
		if moved > JUMP then
			-- Half of what would be in the air by now; the rest comes by itself.
			for index, layer in rig.layers do
				local usual = (layer.rate or 1) * rig.share * layer.life[2]
				rig.emitters[index]:Emit(math.ceil(usual * 0.5))
			end
		end
	end
end

-- Emitters keep the picture they were made with. When others are to be used, all of them are made again at the next look.
local function changePictures(pictures: number)
	if pictures == 0 then
		return
	end
	for _, scene in dressed do
		for _, entry in scene.rigs do
			entry.rig.part:Destroy()
		end
		scene.seen = 0
		table.clear(scene.rigs)
	end
	for _, rig in blowing do
		rig.part:Destroy()
	end
	table.clear(blowing)
	current = nil
end

-- Every frame ------------------------------------------------------------------------------------------------------------------

local function update(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	lastCheck += dt
	local look = lastCheck >= CHECK
	if look then
		lastCheck = 0
		calm = GuiService.ReducedMotionEnabled or Settings.get("reduceMotion") == true
		followCamera(camera)
	end
	local count = 0
	local eye, reach, share = camera.CFrame.Position, REACH[Quality.level], SHARE[Quality.level]
	for _, scene in dressed do
		if look then
			addMarkers(scene)
		end
		for _, entry in scene.rigs do
			local rig, marker = entry.rig, entry.marker
			if look then
				switch(rig, (marker.cframe.Position - eye).Magnitude < reach, share)
			end
			if marker.moving and rig.on then
				count += 1
				parts[count] = rig.part
				frames[count] = marker.cframe * entry.turn
			end
		end
	end
	for index = count + 1, #parts do
		parts[index] = nil :: any
		frames[index] = nil :: any
	end
	if count > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Weather.start()
	Art.get().changed:connect(changePictures)
	folder.Parent = workspace
	local undress: (() -> ())? = nil
	local function open(hole: Holes.Hole)
		if undress then
			undress()
		end
		undress = Weather.dress(hole.built)
	end
	Holes.opened:connect(open)
	Holes.rebuilt:connect(open)
	Holes.closed:connect(function()
		if undress then
			undress()
			undress = nil
		end
	end)
	if Holes.current then
		open(Holes.current)
	end
	local clubhouse = others("Clubhouse")
	if clubhouse then
		local leave: (() -> ())? = nil
		local function enter(built)
			if leave then
				leave()
			end
			leave = Weather.dress(built)
		end
		clubhouse.opened:connect(function(built)
			enter(built)
			Weather.air(clubhouse.course.air)
		end)
		clubhouse.rebuilt:connect(enter)
		clubhouse.closed:connect(function()
			if leave then
				leave()
				leave = nil
			end
			Weather.air(nil)
		end)
	end
	Frame.on("Camera", update)
end

return Weather
