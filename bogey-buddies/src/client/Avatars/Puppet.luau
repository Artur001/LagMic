--!strict
--[[
	Small movements on top of Roblox's animations: heads turn after the balls, hang when something went wrong, and hands
	clap. It turns the joints of the body a little, on this player's machine only, so it costs no network and works for
	every avatar with ordinary joints. Others just stand there.
]]

export type Doll = {
	character: Model,
	root: BasePart,
	neck: Motor6D?,
	neckRest: CFrame,
	arms: { { joint: Motor6D, rest: CFrame, side: number } },
	yaw: number, -- of the head, in radians
	pitch: number,
	writtenYaw: number,
	writtenPitch: number,
	mood: "clap" | "aww" | nil,
	moodTime: number, -- seconds since it began
	armsUp: number, -- 0 to 1
	made: number, -- os.clock()
}

local Puppet = {}

local MOST_YAW, MOST_DOWN, MOST_UP = math.rad(70), math.rad(35), math.rad(25)
local BEHIND = math.rad(130) -- what is behind somebody is not worth a stiff neck
local HEAD_SPEED = 6
local SMALLEST = math.rad(0.6) -- a joint is only written when that can be seen
local MOOD_SECONDS = { clap = 1.9, aww = 2.1 }
local CLAPS = 5.2 -- per second
local ARM_UP, HANDS_TOGETHER, HANDS_APART = math.rad(78), math.rad(33), math.rad(8)

local function joint(character: Model, names: { string }): Motor6D?
	for _, name in names do
		local found = character:FindFirstChild(name, true)
		if found and found:IsA("Motor6D") then
			return found
		end
	end
	return nil
end

local SHOULDERS = {
	{ names = { "LeftShoulder", "Left Shoulder" }, side = -1 },
	{ names = { "RightShoulder", "Right Shoulder" }, side = 1 },
}

function Puppet.new(character: Model, root: BasePart): Doll
	local neck = joint(character, { "Neck" })
	return {
		character = character,
		root = root,
		neck = neck,
		neckRest = if neck then neck.C0 else CFrame.identity,
		arms = {},
		yaw = 0,
		pitch = 0,
		writtenYaw = 0,
		writtenPitch = 0,
		mood = nil,
		moodTime = 0,
		armsUp = 0,
		made = os.clock(),
	}
end

function Puppet.feel(doll: Doll, mood: "clap" | "aww")
	doll.mood, doll.moodTime = mood, 0
	-- Avatars arrive bit by bit, so the arms are looked up when they are needed.
	if mood == "clap" and #doll.arms == 0 then
		for _, shoulder in SHOULDERS do
			local found = joint(doll.character, shoulder.names)
			if found then
				table.insert(doll.arms, { joint = found, rest = found.C0, side = shoulder.side })
			end
		end
	end
end

-- Turns a joint in the space of the body part it hangs on.
local function turned(rest: CFrame, turn: CFrame): CFrame
	return CFrame.new(rest.Position) * turn * rest.Rotation
end

local function moveArms(doll: Doll, dt: number)
	local wanted = if doll.mood == "clap" then 1 else 0
	if doll.armsUp == wanted and wanted == 0 then
		return
	end
	doll.armsUp += (wanted - doll.armsUp) * (1 - math.exp(-14 * dt))
	if wanted == 0 and doll.armsUp < 0.01 then
		doll.armsUp = 0
	end
	local beat = 0.5 - 0.5 * math.cos(doll.moodTime * CLAPS * 2 * math.pi)
	local inward = HANDS_APART + (HANDS_TOGETHER - HANDS_APART) * beat
	for _, arm in doll.arms do
		local turn = CFrame.fromOrientation(ARM_UP * doll.armsUp, arm.side * inward * doll.armsUp, 0)
		arm.joint.C0 = turned(arm.rest, turn)
	end
end

-- Every frame, or less often for somebody far away. `target`: what the avatar looks at, nil = straight ahead.
function Puppet.step(doll: Doll, target: Vector3?, dt: number)
	local mood = doll.mood
	if mood then
		doll.moodTime += dt
		if doll.moodTime > MOOD_SECONDS[mood] then
			doll.mood = nil
		end
	end
	moveArms(doll, dt)

	local neck = doll.neck
	if not neck then
		return
	end
	local yaw, pitch = 0, 0
	if mood == "aww" then
		-- Looks at the floor and shakes the head slowly.
		yaw, pitch = 0.32 * math.sin(doll.moodTime * 6), -MOST_DOWN
	elseif target then
		local way = doll.root.CFrame:PointToObjectSpace(target) - Vector3.new(0, 1.5, 0)
		local angle = math.atan2(-way.X, -way.Z)
		if math.abs(angle) < BEHIND then
			yaw = math.clamp(angle, -MOST_YAW, MOST_YAW)
			pitch = math.clamp(math.atan2(way.Y, math.sqrt(way.X ^ 2 + way.Z ^ 2)), -MOST_DOWN, MOST_UP)
		end
	end
	local share = 1 - math.exp(-HEAD_SPEED * dt)
	doll.yaw += (yaw - doll.yaw) * share
	doll.pitch += (pitch - doll.pitch) * share
	if
		math.abs(doll.yaw - doll.writtenYaw) > SMALLEST
		or math.abs(doll.pitch - doll.writtenPitch) > SMALLEST
	then
		doll.writtenYaw, doll.writtenPitch = doll.yaw, doll.pitch
		neck.C0 = turned(doll.neckRest, CFrame.fromOrientation(doll.pitch, doll.yaw, 0))
	end
end

return Puppet
