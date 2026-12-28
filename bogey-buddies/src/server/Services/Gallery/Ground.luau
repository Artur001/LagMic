--!strict
--[[
	Invisible ground for the avatars. The scenery exists only on the players' machines and nobody can stand on it, so the
	server puts simple blocks where a platform or the clubhouse has something to stand on or to bump into.
]]

local PhysicsService = game:GetService("PhysicsService")

local Ground = {
	AVATARS = "Avatars", -- collision group of all body parts
	grouped = false, -- whether the groups exist
}

local GROUND = "AvatarGround"
local WALL_HEIGHT, WALL = 14, 1
local FLOOR = 2 -- thick, so that nobody falls through when a computer stutters

-- Avatars walk through each other, so nobody can push anybody around. The camera and other rays ignore the ground.
Ground.grouped = pcall(function()
	PhysicsService:RegisterCollisionGroup(Ground.AVATARS)
	PhysicsService:RegisterCollisionGroup(GROUND)
	PhysicsService:CollisionGroupSetCollidable(Ground.AVATARS, Ground.AVATARS, false)
	PhysicsService:CollisionGroupSetCollidable(GROUND, "Default", false)
end)

local folder = Instance.new("Folder")
folder.Name = "AvatarGround"
folder.Parent = workspace

local function block(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Transparency = 1
	part.CastShadow = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if Ground.grouped then
		part.CollisionGroup = GROUND
	end
	return part
end

local platform: { Part } = {}

-- Puts the one platform there is beside a hole: a floor with walls around it. `frame`: middle of the floor.
function Ground.gallery(frame: CFrame, width: number, depth: number)
	if #platform == 0 then
		for _, name in { "Floor", "Front", "Back", "Left", "Right" } do
			table.insert(platform, block(name))
		end
	end
	local sizes = {
		Vector3.new(width + 2 * WALL, FLOOR, depth + 2 * WALL),
		Vector3.new(width + 2 * WALL, WALL_HEIGHT, WALL),
		Vector3.new(width + 2 * WALL, WALL_HEIGHT, WALL),
		Vector3.new(WALL, WALL_HEIGHT, depth),
		Vector3.new(WALL, WALL_HEIGHT, depth),
	}
	local places = {
		Vector3.new(0, -FLOOR / 2, 0),
		Vector3.new(0, WALL_HEIGHT / 2, -(depth + WALL) / 2),
		Vector3.new(0, WALL_HEIGHT / 2, (depth + WALL) / 2),
		Vector3.new(-(width + WALL) / 2, WALL_HEIGHT / 2, 0),
		Vector3.new((width + WALL) / 2, WALL_HEIGHT / 2, 0),
	}
	for index, part in platform do
		part.Size = sizes[index]
		part.CFrame = frame * CFrame.new(places[index])
		part.Parent = folder
	end
end

-- The ground of the clubhouse: blocks as the course kit writes them ({ "B", x, y, z, rx, ry, rz, sx, sy, sz }).
function Ground.clubhouse(walk: { { any } }, origin: Vector3)
	for _, row in walk do
		local part = block("Clubhouse")
		part.Size = Vector3.new(row[8], row[9], row[10])
		part.CFrame = CFrame.new(origin) * Ground.frame(row, 2)
		part.Parent = folder
	end
end

-- Six numbers of a content file as a CFrame, starting at `first`: x, y, z and three angles in degrees.
function Ground.frame(row: { any }, first: number?): CFrame
	local i = first or 1
	return CFrame.new(row[i], row[i + 1], row[i + 2])
		* CFrame.fromOrientation(math.rad(row[i + 3]), math.rad(row[i + 4]), math.rad(row[i + 5]))
end

return Ground
