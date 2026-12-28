--!strict
--[[
	A gust: white ribbons sweep over the lane and turn a loop in the middle, the way wind is drawn in a picture book.
	They fly around whatever the camera looks at, because that is where the wind matters.
]]

local Quality = require(script.Parent.Parent.Quality)

type Ribbon = {
	part: Part,
	trail: Trail,
	start: number, -- seconds after the gust began
	side: number,
	height: number,
	loop: number, -- radius
}

local NUMBER = { 4, 6, 9 } -- by quality level
local LIFE = 1.3 -- of one ribbon
local BACK, LENGTH = 24, 54
local WIDTH = 0.34

local Wind = {}

local folder = Instance.new("Folder")
folder.Name = "Wind"

local ribbons: { Ribbon } = {}
local random = Random.new()
local age, ends = 0, 0
local frame = CFrame.identity

local function newRibbon(): Ribbon
	local part = Instance.new("Part")
	part.Name = "Ribbon"
	part.Size = Vector3.one * 0.1
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(0, WIDTH / 2, 0), Vector3.new(0, -WIDTH / 2, 0)
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Color = ColorSequence.new(Color3.fromHex("F4F8FF"))
	trail.LightEmission = 0.25
	trail.FaceCamera = true
	trail.Lifetime = 0.42
	trail.MinLength = 0.05
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.15)
	trail.Enabled = false
	top.Parent, bottom.Parent, trail.Parent = part, part, part
	return { part = part, trail = trail, start = 0, side = 0, height = 0, loop = 0 }
end

local function send(ribbon: Ribbon, start: number, calm: boolean)
	ribbon.start = start
	ribbon.side = random:NextNumber(-13, 13)
	ribbon.height = random:NextNumber(1.4, 5)
	ribbon.loop = if calm then 0 else random:NextNumber(0.9, 1.9)
	ribbon.trail.Enabled = false
end

-- `direction`: where it blows to. `centre`: what the camera looks at.
function Wind.blow(centre: Vector3, direction: Vector3, seconds: number, calm: boolean)
	frame = CFrame.lookAlong(centre, direction)
	age, ends = 0, seconds
	folder.Parent = workspace
	local number = if calm then 3 else NUMBER[Quality.level]
	for i = 1, number do
		local ribbon = ribbons[i] or newRibbon()
		ribbons[i] = ribbon
		send(ribbon, (i - 1) * LIFE / number, calm)
		ribbon.part.Parent = folder
	end
end

function Wind.clear()
	ends = 0
	folder.Parent = nil
	for _, ribbon in ribbons do
		ribbon.part.Parent = nil
		ribbon.trail.Enabled = false
	end
end

-- Along the wind with one loop in the middle.
local function place(ribbon: Ribbon, share: number): CFrame
	local forward, height = share * LENGTH - BACK, ribbon.height
	local turn = math.clamp((share - 0.4) / 0.25, 0, 1) * 2 * math.pi
	forward += math.sin(turn) * ribbon.loop * 1.4
	height += (1 - math.cos(turn)) * ribbon.loop + math.sin(share * 7 + ribbon.side) * 0.5
	return frame * CFrame.new(ribbon.side + math.sin(share * 4 + ribbon.height) * 1.2, height, -forward)
end

function Wind.update(dt: number, calm: boolean)
	if ends == 0 then
		return
	end
	age += dt
	local flying = false
	for _, ribbon in ribbons do
		if not ribbon.part.Parent then
			continue
		end
		local share = (age - ribbon.start) / LIFE
		if share > 1.35 and age < ends - LIFE then
			send(ribbon, age, calm) -- its trail has faded, off again somewhere else
			ribbon.part.CFrame = place(ribbon, 0)
		elseif share >= 0 and share <= 1 then
			ribbon.part.CFrame = place(ribbon, share)
			if share > 0.03 and not ribbon.trail.Enabled then
				ribbon.trail.Enabled = true
			end
		elseif share > 1 and ribbon.trail.Enabled then
			ribbon.trail.Enabled = false
		end
		flying = flying or share < 1.4
	end
	if not flying then
		Wind.clear()
	end
end

return Wind
