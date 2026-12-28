--!strict
--[[
	The sounds of a place: the air of the course around the player, the fans, windmills and streams on it, and what
	swings or closes across the lane. Looping sounds are marked in the holes and props (docs/CONTENT_FORMAT.md) or come with
	a prop from the list below; swings and gates are found by the way they move.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local HoleBuilder = require(script.Parent.Parent.World.HoleBuilder)
local HoleData = require(Shared.Physics.HoleData)
local Holes = require(script.Parent.Parent.Controllers.Holes)
local Loops = require(script.Parent.Loops)
local Motion = require(Shared.Physics.Motion)
local PhysicsConfig = require(Shared.Physics.PhysicsConfig)
local State = require(script.Parent.Parent.Controllers.State)
local Voices = require(script.Parent.Voices)

-- marker: whatever knows its place and whether it moves
type Heard = {
	marker: HoleBuilder.SoundMarker | HoleBuilder.PropMarker,
	sound: string,
	range: number,
	loop: Loops.Loop?,
	distance: number,
}

type Mover = {
	data: HoleData.MoverData,
	sound: string,
	last: number, -- swing: the side it is on; gate: 1 while it moves, 0 while it waits; -1 = not looked at yet
}

local Scenery = {
	limit = 5, -- marked sounds at the same time
}

local AIR_FADE = 2.5

-- Props that sound like something although their file does not say so: sound, range in studs.
local PROPS: { [string]: { any } } = {
	windmill_blades = { "windmill", 60 },
	conveyor = { "conveyor", 35 },
	conveyor_8 = { "conveyor", 35 },
	turntable = { "clockwork", 34 },
	turntable_small = { "clockwork", 28 },
	spinner = { "clockwork", 34 },
	spinner_small = { "clockwork", 28 },
	spinner_cross = { "clockwork", 34 },
	spinner_cross_small = { "clockwork", 28 },
	windup_key = { "clockwork", 30 },
	haunt_cogs = { "clockwork", 34 },
}

local heard: { Heard } = {}
local markersSeen, propsSeen = 0, 0
local movers: { Mover } = {}
local air: Loops.Loop? = nil
local airName = ""
local arrived = false -- until the first scene stands there is only our loading screen

local function setAir(name: string)
	if name ~= airName then
		airName = name
		if air then
			air:stop()
		end
		air = Loops.start(name, { fade = AIR_FADE })
	end
end

function Scenery.updateAir()
	local hole, inside = Holes.current, State.get("Phase") == "Podium"
	arrived = arrived or hole ~= nil or inside
	if arrived then
		setAir(if hole and not inside then hole.course.ambience else "clubhouse")
	end
end

function Scenery.close()
	for _, one in heard do
		if one.loop then
			one.loop:stop()
		end
	end
	table.clear(heard)
	table.clear(movers)
	markersSeen, propsSeen = 0, 0
end

function Scenery.open(hole: Holes.Hole)
	for _, data in hole.data.movers do
		local axis = data.axis
		if data.kind == HoleData.MOVE_SWING then
			table.insert(movers, { data = data, sound = "swoosh_heavy", last = -1 })
		elseif
			data.kind == HoleData.MOVE_SLIDE and math.abs(axis.Y) > math.abs(axis.X) + math.abs(axis.Z)
		then
			table.insert(movers, { data = data, sound = "gate", last = -1 })
		end
	end
end

local function byDistance(a: Heard, b: Heard): boolean
	return a.distance < b.distance
end

-- The nearest marked sounds play, the others wait. A few times per second is enough.
function Scenery.updateMarkers()
	local hole, camera = Holes.current, workspace.CurrentCamera
	if not hole or not camera then
		return
	end
	-- The scenery is still growing when a hole opens.
	local markers, props = hole.built.sounds, hole.built.props
	while markersSeen < #markers do
		markersSeen += 1
		local marker = markers[markersSeen]
		table.insert(
			heard,
			{ marker = marker, sound = marker.sound, range = marker.range, loop = nil, distance = 0 }
		)
	end
	while propsSeen < #props do
		propsSeen += 1
		local marker = props[propsSeen]
		local noise = PROPS[marker.prop]
		if noise then
			table.insert(
				heard,
				{ marker = marker, sound = noise[1], range = noise[2], loop = nil, distance = 0 }
			)
		end
	end
	if #heard == 0 then
		return
	end
	local eye = camera.CFrame.Position
	for _, one in heard do
		one.distance = (one.marker.cframe.Position - eye).Magnitude / one.range
	end
	if #heard > Scenery.limit then
		table.sort(heard, byDistance)
	end
	for index, one in heard do
		if index <= Scenery.limit and one.distance < 1 then
			if not one.loop then
				one.loop =
					Loops.start(one.sound, { at = one.marker.cframe.Position, reach = one.range, fade = 0.5 })
			end
		elseif one.loop and (one.distance > 1.05 or index > Scenery.limit + 1) then
			one.loop:stop()
			one.loop = nil
		end
	end
end

local options: Voices.Options = {}

-- A swing is fastest in the middle, that is where it swooshes. A gate rattles when it starts to move.
local function updateMovers(hole: Holes.Hole)
	local time = Holes.clock(hole) / PhysicsConfig.TICK_RATE
	for _, mover in movers do
		local offset, angle, velocity, spin = Motion.sample(mover.data, time)
		local gate = mover.data.kind == HoleData.MOVE_SLIDE
		local state = if gate
			then (if velocity.Magnitude > 0.01 then 1 else 0)
			else (if angle > 0 then 1 else 0)
		if state ~= mover.last then
			local first = mover.last == -1
			mover.last = state
			if not first and (not gate or state == 1) then
				local speed = spin.Magnitude
				options.at = hole.origin + mover.data.pivot + offset
				options.volume = if gate then 0.7 else math.clamp(speed / 3, 0.35, 1)
				options.pitch = if gate then 1 else math.clamp(0.7 + speed * 0.15, 0.7, 1.4)
				Voices.play(mover.sound, options)
			end
		end
	end
end

function Scenery.update()
	local hole = Holes.current
	if hole then
		updateMovers(hole)
	end
	for _, one in heard do
		if one.loop and one.marker.moving then
			one.loop:move(one.marker.cframe.Position)
		end
	end
end

return Scenery
