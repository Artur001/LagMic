--!strict
--[[
	The flag in the cup. Its cloth waves in a gentle wind, and the whole flag rises out of the way when a ball is near.

	The cloth may be one mesh or several strips. Every part swings around the pole; strips further out follow a little
	later, which makes a wave run through them.
]]

local LIFT = 4.5 -- studs
local LIFT_SPEED = 9 -- share of the remaining way per second

type Data = {
	base: CFrame,
	parts: { BasePart },
	frames: { CFrame }, -- as seen from the cup
	reaches: { number }, -- distance from the pole; 0 for the pole itself
	cframes: { CFrame }, -- reused every frame
	wanted: number,
	lift: number,
	time: number,
}

local Flag = {}
Flag.__index = Flag

export type Flag = typeof(setmetatable({} :: Data, Flag))

-- model: a copy of the prop "flag", standing in the cup; what waves has "cloth" in its name. base: the frame of the cup.
function Flag.new(model: Model, base: CFrame): Flag
	local parts, frames, reaches = {}, {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local frame = base:ToObjectSpace(part.CFrame)
			table.insert(parts, part)
			table.insert(frames, frame)
			local fromPole = Vector3.new(frame.X, 0, frame.Z).Magnitude
			table.insert(reaches, if string.find(part.Name, "cloth") then fromPole else 0)
		end
	end
	return setmetatable(
		{
			base = base,
			parts = parts,
			frames = frames,
			reaches = reaches,
			cframes = table.clone(frames),
			wanted = 0,
			lift = 0,
			time = 0,
		} :: Data,
		Flag
	)
end

-- 0: in the cup, 1: out of the way.
function Flag.setLift(self: Flag, amount: number)
	self.wanted = math.clamp(amount, 0, 1)
end

function Flag.update(self: Flag, time: number)
	local step = math.clamp(time - self.time, 0, 0.1)
	self.time = time
	self.lift += (self.wanted - self.lift) * (1 - math.exp(-LIFT_SPEED * step))
	local base = self.base * CFrame.new(0, self.lift * LIFT, 0)
	local sway = 0.16 * math.sin(time * 0.8) + 0.07 * math.sin(time * 1.9 + 1)
	for index, frame in self.frames do
		local reach = self.reaches[index]
		if reach > 0 then
			local flutter = 0.12 * math.min(reach / 2, 1) * math.sin(time * 5 - reach * 1.5)
			self.cframes[index] = base * CFrame.Angles(0, sway + flutter, 0) * frame
		else
			self.cframes[index] = base * frame
		end
	end
	workspace:BulkMoveTo(self.parts, self.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return Flag
