--!strict
--[[
	Everything that moves: windmills, drawbridges, trains, and scenery that only sways.

	A joint is one mover in the world. Parts and markers hang on joints, and joints may hang on other joints (a flag on
	a moving ship). Where a joint is depends only on the time (Motion.luau), so the scenery always agrees with the ball
	simulation. All parts are moved with a single engine call per frame.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)
local Motion = require(ReplicatedStorage.Shared.Physics.Motion)

-- On weak devices scenery stands still beyond this distance, and outside a cone around the view direction. The cone is
-- wide enough for the corners of a very long screen: 60 degrees to each side.
local FAR = 160 -- studs
local CONE_COS, CONE_SIN = 0.5, 0.866

-- Something without a part that rides along: other systems read its cframe.
export type Marker = { cframe: CFrame }

export type Joint = {
	mover: HoleData.MoverData,
	parent: Joint?,
	rest: CFrame, -- the pivot in the world while the mover is at rest
	frame: CFrame, -- the same, seen from the parent
	now: CFrame,
	placed: CFrame?, -- where the pivot was when the parts were moved the last time
	marked: CFrame?, -- the same for the markers
	scale: number,
	optional: boolean, -- nobody plays on it, so it may stand still out of sight
	radius: number, -- everything on the joint is this close to the pivot
	parts: { BasePart },
	partFrames: { CFrame },
	markers: { Marker },
	markerFrames: { CFrame },
}

type Data = {
	joints: { Joint }, -- parents stand before their children
	parts: { BasePart }, -- reused every frame
	cframes: { CFrame },
	count: number,
}

local Rig = {}
Rig.__index = Rig

export type Rig = typeof(setmetatable({} :: Data, Rig))

function Rig.new(): Rig
	return setmetatable({ joints = {}, parts = {}, cframes = {}, count = 0 } :: Data, Rig)
end

-- frame: the world frame of the hole or prop that the mover's pivot and axis belong to, at rest.
function Rig.joint(
	self: Rig,
	mover: HoleData.MoverData,
	parent: Joint?,
	frame: CFrame,
	scale: number,
	optional: boolean
): Joint
	local rest = frame * CFrame.new(mover.pivot * scale)
	local joint: Joint = {
		mover = mover,
		parent = parent,
		rest = rest,
		frame = if parent then parent.rest:ToObjectSpace(rest) else rest,
		now = rest,
		scale = scale,
		optional = optional,
		radius = 0,
		parts = {},
		partFrames = {},
		markers = {},
		markerFrames = {},
	}
	table.insert(self.joints, joint)
	return joint
end

-- Hangs a part on a joint. It must stand at its rest position in the world.
function Rig.attach(joint: Joint, part: BasePart)
	local frame = joint.rest:ToObjectSpace(part.CFrame)
	table.insert(joint.parts, part)
	table.insert(joint.partFrames, frame)
	joint.placed = nil
	joint.radius = math.max(joint.radius, frame.Position.Magnitude + part.Size.Magnitude / 2)
end

function Rig.attachMarker(joint: Joint, marker: Marker)
	local frame = joint.rest:ToObjectSpace(marker.cframe)
	table.insert(joint.markers, marker)
	table.insert(joint.markerFrames, frame)
	joint.marked = nil
end

local function outOfSight(joint: Joint, eye: CFrame): boolean
	local toJoint = joint.now.Position - eye.Position
	if toJoint.Magnitude > FAR + joint.radius then
		return true
	end
	local ahead = toJoint:Dot(eye.LookVector)
	local aside = (toJoint - eye.LookVector * ahead).Magnitude
	return aside * CONE_COS - ahead * CONE_SIN > joint.radius
end

-- Moves everything to where it is at `time`, in seconds since the hole started. With an eye (the camera), scenery that
-- cannot be seen from there is left alone.
function Rig.update(self: Rig, time: number, eye: CFrame?)
	local parts, cframes = self.parts, self.cframes
	local count = 0
	for _, joint in self.joints do
		local parent = joint.parent
		local offset, angle = Motion.sample(joint.mover, time)
		local now = if parent then parent.now * joint.frame else joint.frame
		if angle ~= 0 then
			now *= CFrame.fromAxisAngle(joint.mover.axis, angle)
		else
			now *= CFrame.new(offset * joint.scale)
		end
		joint.now = now
		-- Drawbridges and the like wait at the ends of their way: nothing to do then.
		if now ~= joint.marked then
			joint.marked = now
			for index, marker in joint.markers do
				marker.cframe = now * joint.markerFrames[index]
			end
		end
		if now ~= joint.placed and not (eye and joint.optional and outOfSight(joint, eye)) then
			joint.placed = now
			local frames = joint.partFrames
			for index, part in joint.parts do
				count += 1
				parts[count] = part
				cframes[count] = now * frames[index]
			end
		end
	end
	for index = count + 1, self.count do
		parts[index] = nil :: any
		cframes[index] = nil :: any
	end
	self.count = count
	if count > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Rig
