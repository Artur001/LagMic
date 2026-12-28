--!strict
--[[
	The arithmetic behind imported art files.

	Studio may turn, move and scale everything it imports, and it may do so by turning the parts or by turning the
	corners inside the meshes. Each art file therefore contains four small cubes at known places. Where they ended up
	tells how the file as a whole was placed (fromProbes); comparing one MeshPart with the place and size it should have
	tells how its mesh is turned inside the part (check).
]]

local TOLERANCE = 0.03 -- share of the size
local SMALLEST = 0.06 -- studs; Studio does not keep very thin sizes exactly
local LARGEST = 2048 -- Studio cuts bigger parts down to this

-- How one art file lies in the world: a point p of the file is at frame * (p * scale).
export type Fit = { frame: CFrame, scale: number }

export type Probes = { o: Vector3, x: Vector3, y: Vector3, z: Vector3 }

-- One MeshPart as the game wants to use it, for scale 1.
export type Shape = {
	offset: CFrame, -- the part as seen from the mesh's own origin
	size: Vector3, -- the part's size, along the part's own axes
}

local ImportFit = {}

local function near(a: number, b: number, tolerance: number): boolean
	return math.abs(a - b) <= tolerance
end

local function nearVector(a: Vector3, b: Vector3, tolerance: Vector3): boolean
	return near(a.X, b.X, tolerance.X) and near(a.Y, b.Y, tolerance.Y) and near(a.Z, b.Z, tolerance.Z)
end

local function rotationOf(right: Vector3, up: Vector3): CFrame
	return CFrame.fromMatrix(Vector3.zero, right, up)
end

-- expected: places of the cubes in the file, along its x, y and z axis from o. found: where they are now.
-- Nothing comes back when they do not form three equally scaled right angles any more.
function ImportFit.fromProbes(expected: Probes, found: Probes): Fit?
	local right = (found.x - found.o) / (expected.x - expected.o).Magnitude
	local up = (found.y - found.o) / (expected.y - expected.o).Magnitude
	local back = (found.z - found.o) / (expected.z - expected.o).Magnitude
	local scale = (right.Magnitude + up.Magnitude + back.Magnitude) / 3
	if scale < 1e-4 then
		return nil
	end
	right, up, back = right / scale, up / scale, back / scale

	-- Right x up gives back only if nothing was mirrored, stretched or bent.
	if
		not nearVector(right:Cross(up), back, Vector3.one * TOLERANCE) or not near(up.Magnitude, 1, TOLERANCE)
	then
		return nil
	end
	-- The cube furthest away gives the most precise direction.
	local exactBack = back.Unit
	local exactRight = up:Cross(exactBack).Unit
	local rotation = rotationOf(exactRight, exactBack:Cross(exactRight))
	return { frame = rotation + (found.o - rotation * (expected.o * scale)), scale = scale }
end

-- Meshes are only ever turned in quarter turns against their part. Returns that turn exactly, or nil.
local function quarterTurn(rotation: CFrame): CFrame?
	local right, up = rotation.XVector, rotation.YVector
	local roundRight = Vector3.new(math.round(right.X), math.round(right.Y), math.round(right.Z))
	local roundUp = Vector3.new(math.round(up.X), math.round(up.Y), math.round(up.Z))
	if (right - roundRight).Magnitude > TOLERANCE or (up - roundUp).Magnitude > TOLERANCE then
		return nil
	end
	return rotationOf(roundRight, roundUp)
end

-- at: the mesh's own origin in the file. center, size: its bounding box around that origin.
-- cframe, partSize: the MeshPart. Nothing comes back when the part is not where the mesh should be, or not that big.
function ImportFit.check(
	fit: Fit,
	at: Vector3,
	center: Vector3,
	size: Vector3,
	cframe: CFrame,
	partSize: Vector3
): Shape?
	local scale = fit.scale
	local largest = math.max(size.X, size.Y, size.Z)
	local slack = SMALLEST + TOLERANCE * largest * scale
	if (cframe.Position - fit.frame * ((at + center) * scale)).Magnitude > slack then
		return nil
	end

	local turn = quarterTurn(fit.frame.Rotation:Inverse() * cframe.Rotation)
	if not turn then
		return nil
	end
	local sizeInPart = turn:VectorToObjectSpace(size):Abs()
	local expected = (sizeInPart * scale):Min(Vector3.one * LARGEST)
	if not nearVector(partSize, expected, expected * TOLERANCE + Vector3.one * SMALLEST) then
		return nil
	end
	return { offset = turn + center, size = sizeInPart }
end

return ImportFit
