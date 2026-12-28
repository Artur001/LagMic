--!strict
--[[
	Props that react: a bumper that swells when a ball hits it, a cannon that jumps back. The prop is scaled and shoved
	around its own origin for a moment and then stands exactly where it stood. Props that move keep moving meanwhile.
]]

export type Marker = { prop: string, model: Model, cframe: CFrame, moving: boolean }

type Entry = { part: BasePart, frame: CFrame, size: Vector3 }
type Pop = {
	marker: Marker,
	entries: { Entry },
	reach: Vector3, -- half the size of the prop
	middle: Vector3,
	age: number,
	seconds: number,
	swell: number, -- share of the size
	shove: Vector3, -- studs, in the frame of the prop
	running: boolean,
}

local SECONDS = 0.42
local Pops = {}

-- What is known about a prop stays as long as its model does.
local known: { [Model]: Pop } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function study(marker: Marker): Pop
	local entries: { Entry } = {}
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	-- What turns or slides inside a prop has a folder of its own and is left alone.
	for _, part in marker.model:GetChildren() do
		if part:IsA("BasePart") then
			local frame = marker.cframe:ToObjectSpace(part.CFrame)
			table.insert(entries, { part = part, frame = frame, size = part.Size })
			local half = part.Size / 2
			local right, up, back =
				frame.RightVector * half.X, frame.UpVector * half.Y, frame.LookVector * half.Z
			local reach = right:Abs() + up:Abs() + back:Abs()
			low = vector.min(low, frame.Position - reach)
			high = vector.max(high, frame.Position + reach)
		end
	end
	if #entries == 0 then
		low, high = Vector3.zero, Vector3.zero
	end
	local pop: Pop = {
		marker = marker,
		entries = entries,
		reach = (high - low) / 2,
		middle = (high + low) / 2,
		age = 0,
		seconds = SECONDS,
		swell = 0,
		shove = Vector3.zero,
		running = false,
	}
	known[marker.model] = pop
	return pop
end

--[[
	The prop that a point on its surface belongs to. `fits` may refuse by name; `slack`: how far outside the point may be.
	Small props win, because big ones often stand around others.
]]
function Pops.find(
	markers: { Marker },
	position: Vector3,
	slack: number,
	fits: ((string) -> boolean)?
): Marker?
	local best: Marker?, bestSize = nil, math.huge
	for _, marker in markers do
		if (marker.cframe.Position - position).Magnitude < 14 and (not fits or fits(marker.prop)) then
			local pop = known[marker.model]
			if not pop then
				pop = study(marker)
			end
			local inside = marker.cframe:PointToObjectSpace(position) - pop.middle
			local out = inside:Abs() - pop.reach
			local size = pop.reach.Magnitude
			if math.max(out.X, out.Y, out.Z) < slack and size < bestSize then
				best, bestSize = marker, size
			end
		end
	end
	return best
end

-- The colour that the hole gave to the prop, or nil.
function Pops.colour(marker: Marker): Color3?
	for _, part in marker.model:GetChildren() do
		if part:IsA("BasePart") and string.find(part.Name, "tint", 1, true) then
			return part.Color
		end
	end
	return nil
end

-- swell: how much larger, 0.18 is a good bump. shove: which way it jumps, in the world, in studs.
function Pops.play(marker: Marker, swell: number, shove: Vector3?)
	local pop = known[marker.model] or study(marker)
	pop.age, pop.running = 0, true
	pop.swell = swell
	pop.shove = if shove then marker.cframe:VectorToObjectSpace(shove) else Vector3.zero
end

-- Up fast, then a wobble that dies out; starts and ends at 0.
local function bump(t: number): number
	return if t >= 1 then 0 else math.sin(t * math.pi * 3) * (1 - t) ^ 2 * 1.35
end

function Pops.update(dt: number)
	local count = 0
	for model, pop in known do
		if not model.Parent then
			known[model] = nil
		elseif pop.running then
			pop.age += dt
			local amount = bump(pop.age / pop.seconds)
			local wide, tall = 1 + pop.swell * amount, 1 + pop.swell * 0.7 * amount
			-- A shove goes there at once and comes back slowly.
			local back = math.clamp(pop.age / 0.05, 0, 1) * math.clamp(1 - (pop.age - 0.05) / 0.36, 0, 1)
			local shift = pop.shove * back * back
			if pop.age >= pop.seconds then
				pop.running = false
				wide, tall, shift = 1, 1, Vector3.zero
			end
			local stretch = Vector3.new(wide, tall, wide)
			for _, entry in pop.entries do
				entry.part.Size = entry.size * (wide + tall) / 2
				count += 1
				parts[count] = entry.part
				frames[count] = pop.marker.cframe
					* (entry.frame.Rotation + entry.frame.Position * stretch + shift)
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

function Pops.clear()
	table.clear(known)
end

return Pops
