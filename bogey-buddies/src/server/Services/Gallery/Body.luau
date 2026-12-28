--!strict
--[[
	What the server does to a player's avatar: put it somewhere, hold it there, let it walk. Works for R6 and R15 and for
	tiny and tall avatars, because it measures the body.
]]

local PhysicsService = game:GetService("PhysicsService")
local StarterPlayer = game:GetService("StarterPlayer")

local Body = {}

-- Avatars walk through each other, so nobody can push anybody around. If the group cannot be made, they bump.
local GROUP = "Avatars"
local grouped = pcall(function()
	PhysicsService:RegisterCollisionGroup(GROUP)
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
end)

local TALLEST = 7.5 -- studs; taller avatars shrink a little so that they fit under the bunting
local SETTLE = 1 -- seconds in which an avatar finds its feet before it is held

-- The body scales a humanoid of today's avatars follows by itself.
local SCALES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }

export type Parts = { model: Model, humanoid: Humanoid, root: BasePart }

-- Nil when something important is missing: then the avatar is no good and has to be loaded again.
function Body.of(character: Model?): Parts?
	if not character or not character.Parent then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return { model = character, humanoid = humanoid, root = root }
	end
	return nil
end

-- From the soles to the middle of the root part.
function Body.rise(parts: Parts): number
	local humanoid = parts.humanoid
	local rise = parts.root.Size.Y / 2 + humanoid.HipHeight
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = parts.model:FindFirstChild("Left Leg")
		rise += if leg and leg:IsA("BasePart") then leg.Size.Y else 2
	end
	return rise
end

local function height(parts: Parts): number
	local head = parts.model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position.Y + head.Size.Y / 2 - parts.root.Position.Y + Body.rise(parts)
	end
	return 2 * Body.rise(parts)
end

local function join(part: Instance)
	if part:IsA("BasePart") then
		part.CollisionGroup = GROUP
	end
end

-- Once for every new avatar.
function Body.prepare(parts: Parts)
	if grouped then
		for _, part in parts.model:GetDescendants() do
			join(part)
		end
		parts.model.DescendantAdded:Connect(join)
	end
	parts.humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local tall = height(parts)
	if tall > TALLEST then
		for _, name in SCALES do
			local scale = parts.humanoid:FindFirstChild(name)
			if scale and scale:IsA("NumberValue") then
				scale.Value *= TALLEST / tall
			end
		end
	end
end

-- Stands the avatar on a frame, looking along its front.
function Body.stand(parts: Parts, frame: CFrame)
	local root = parts.root
	local fromRoot = root.CFrame:ToObjectSpace(parts.model:GetPivot())
	parts.humanoid.Sit = false
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	parts.model:PivotTo(frame * CFrame.new(0, Body.rise(parts), 0) * fromRoot)
end

--[[
	No walking and jumping. The root part is anchored a moment later: an avatar that was running or falling needs the time
	to come to a stop, otherwise it would run on the spot. `still`: whether it should still be held then.
]]
function Body.hold(parts: Parts, still: () -> boolean)
	local humanoid = parts.humanoid
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
	if not parts.root.Anchored then
		task.delay(SETTLE, function()
			if still() and parts.root.Parent then
				parts.root.Anchored = true
			end
		end)
	end
end

function Body.release(parts: Parts)
	local humanoid = parts.humanoid
	parts.root.Anchored = false
	humanoid.WalkSpeed = StarterPlayer.CharacterWalkSpeed
	humanoid.JumpHeight = StarterPlayer.CharacterJumpHeight
	humanoid.JumpPower = StarterPlayer.CharacterJumpPower
end

return Body
