--!strict
--[[
	Where the others are aiming: a thin faint line in the colour of each player. Only a hint, it goes straight on and says
	nothing about walls.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colours = require(ReplicatedStorage.Shared.Colours)
local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)
local SimClient = require(ReplicatedStorage.Shared.Netcode.SimClient)

type Ray = {
	from: Attachment,
	to: Attachment,
	beam: Beam,
	yaw: number,
	length: number,
	colour: number,
}

type Data = { holder: Part, rays: { [number]: Ray } }

local OtherAims = {}
OtherAims.__index = OtherAims

export type OtherAims = typeof(setmetatable({} :: Data, OtherAims))

local START = 0.8
local FAINT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.35),
	NumberSequenceKeypoint.new(0.6, 0.6),
	NumberSequenceKeypoint.new(1, 1),
})

function OtherAims.new(parent: Instance): OtherAims
	local holder = Instance.new("Part")
	holder.Name = "OtherAims"
	holder.Size = Vector3.one * 0.1
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.CastShadow = false
	holder.CFrame = CFrame.identity -- attachments can use world positions
	holder.Parent = parent
	return setmetatable({ holder = holder, rays = {} } :: Data, OtherAims)
end

local function newRay(self: OtherAims, yaw: number): Ray
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.Parent, to.Parent = self.holder, self.holder
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = from, to
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0, beam.Width1 = 0.26, 0.1
	beam.LightInfluence = 0
	beam.LightEmission = 0.2
	beam.Transparency = FAINT
	beam.Enabled = false
	beam.Parent = self.holder
	return { from = from, to = to, beam = beam, yaw = yaw, length = 0, colour = 0 }
end

local function remove(self: OtherAims, id: number)
	local ray = self.rays[id]
	if ray then
		ray.beam:Destroy()
		ray.from:Destroy()
		ray.to:Destroy()
		self.rays[id] = nil
	end
end

-- Call every frame. `colourOf` gives the colour number of a racer. Without `client` everything disappears.
function OtherAims.update(
	self: OtherAims,
	dt: number,
	client: SimClient.Client?,
	origin: Vector3,
	colourOf: (number) -> number
)
	for id in self.rays do
		if not client or not client.tracks[id] then
			remove(self, id)
		end
	end
	if not client then
		return
	end
	local ease = 1 - math.exp(-12 * dt)
	for id, track in client.tracks do
		local aim = track.aim
		local ray = self.rays[id]
		if not aim and (not ray or not ray.beam.Enabled) then
			continue
		end
		local yaw = if aim then aim.yaw / 65536 * 2 * math.pi else (ray :: Ray).yaw
		if not ray then
			ray = newRay(self, yaw)
			self.rays[id] = ray
		end
		local mine = ray :: Ray
		local length = if aim then 2 + 11 * (aim.power / 255) else 0
		if mine.length < 0.1 then
			mine.yaw = yaw
		end
		mine.yaw += ((yaw - mine.yaw + math.pi) % (2 * math.pi) - math.pi) * ease
		mine.length += (length - mine.length) * ease
		local visible = mine.length > 0.3
		if mine.beam.Enabled ~= visible then
			mine.beam.Enabled = visible
		end
		if visible then
			local colour = colourOf(id)
			if colour ~= mine.colour then
				mine.colour = colour
				mine.beam.Color = ColorSequence.new(Colours.of(colour))
			end
			local way = Vector3.new(-math.sin(mine.yaw), 0, -math.cos(mine.yaw))
			local ball = origin + track.pos - Vector3.new(0, PhysicsConfig.BALL_RADIUS - 0.15, 0)
			mine.from.Position = ball + way * START
			mine.to.Position = ball + way * (START + mine.length)
		end
	end
end

return OtherAims
