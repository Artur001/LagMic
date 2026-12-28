--!strict
--[[
	Fetches the meshes and pictures of a hole before anybody looks at them. Whatever is missing when it is needed appears
	one piece after the other, and that looks broken. A piece that cannot be fetched is no reason to wait for it.
]]

local ContentProvider = game:GetService("ContentProvider")

local ArtLibrary = require(script.Parent.World.ArtLibrary)

local Preload = {}

local SIDES = { "up", "dn", "ft", "bk", "lf", "rt" }

-- Every mesh once, however often the hole uses it.
local function meshes(model: Instance): { Instance }
	local list, known = {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part.MeshId ~= "" and not known[part.MeshId] then
			known[part.MeshId] = true
			table.insert(list, part)
		end
	end
	return list
end

-- Waits until everything is there. `names` are further pictures of our own, `progress` hears about it from 0 to 1.
function Preload.hole(
	model: Instance,
	course: string,
	library: ArtLibrary.ArtLibrary,
	names: { string }?,
	progress: ((share: number) -> ())?
)
	local list = meshes(model)
	local function add(name: string)
		local image = library:image(name)
		if image then
			local label = Instance.new("ImageLabel")
			label.Image = image
			table.insert(list, 1, label) -- the first ones are fetched first
		end
	end
	for _, side in SIDES do
		add(`sky_{course}_{side}`)
	end
	for _, name in names or {} do
		add(name)
	end
	if #list == 0 then
		return
	end
	local arrived = 0
	ContentProvider:PreloadAsync(list, function()
		arrived += 1
		if progress then
			progress(math.min(arrived / #list, 1))
		end
	end)
end

return Preload
