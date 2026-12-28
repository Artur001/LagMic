--!strict
--[[
	Turns the plain numbers and texts of content files into Roblox values.
	A frame is a position and three angles in degrees, a colour is "RRGGBB".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtTypes = require(script.Parent.ArtTypes)
local HoleData = require(ReplicatedStorage.Shared.Physics.HoleData)

local WHITE = Color3.new(1, 1, 1)

local Values = {}

function Values.vector(list: { number }): Vector3
	return Vector3.new(list[1], list[2], list[3])
end

function Values.cframe(x: number, y: number, z: number, rx: number?, ry: number?, rz: number?): CFrame
	local place = CFrame.new(x, y, z)
	if (rx or 0) == 0 and (ry or 0) == 0 and (rz or 0) == 0 then
		return place
	end
	return place * CFrame.fromOrientation(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end

function Values.frame(frame: ArtTypes.Frame): CFrame
	return Values.cframe(frame[1], frame[2], frame[3], frame[4], frame[5], frame[6])
end

function Values.color(hex: string?): Color3
	return if hex then Color3.fromHex(hex) else WHITE
end

function Values.mover(mover: ArtTypes.Mover): HoleData.MoverData
	local kind = HoleData.moverKinds[mover.kind]
	if not kind then
		error(`unknown mover "{mover.kind}"`)
	end
	return {
		kind = kind,
		pivot = Values.vector(mover.pivot),
		axis = Values.vector(mover.axis),
		period = mover.period,
		amount = mover.amount or 0,
		phase = mover.phase or 0,
		dwell = mover.dwell or 0,
	}
end

-- A frame on the floor at `position`: up is the floor's direction, the front looks along `direction` as far as it can.
function Values.standing(position: Vector3, up: Vector3, direction: Vector3): CFrame
	local right = direction:Cross(up)
	if right.Magnitude < 1e-3 then
		right = Vector3.xAxis
	end
	return CFrame.fromMatrix(position, right.Unit, up.Unit)
end

return Values
