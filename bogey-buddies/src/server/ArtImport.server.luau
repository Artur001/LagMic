--!strict
--[[
	Collects the art files that were imported in Studio. "Import 3D" leaves them lying in the world; this script moves
	them to ReplicatedStorage.Art before anybody sees them, where every player's game looks for them
	(src/client/World/ArtLibrary).

	An import is recognised by the four small probe cubes in every art file, so it does not matter what it is called or
	where the owner put it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PROBES = { "probe_o", "probe_x", "probe_y", "probe_z" }

-- The names that the imported models usually have: "bogey_core" and one per course.
local function rootNames(): { string }
	local content = ReplicatedStorage:FindFirstChild("Content")
	local module = if content then content:FindFirstChild("ArtIndex") else nil
	local names = {}
	if module and module:IsA("ModuleScript") then
		for _, file in (require(module) :: any).files do
			table.insert(names, file.root)
		end
	end
	return names
end

-- Studio may add an ending to a name, so only the beginning counts.
local function isCalled(instance: Instance, name: string): boolean
	return string.sub(instance.Name, 1, #name) == name
end

local function hasProbes(model: Instance): boolean
	local missing = #PROBES
	local seen = {}
	for _, instance in model:GetDescendants() do
		for _, probe in PROBES do
			if not seen[probe] and isCalled(instance, probe) then
				seen[probe] = true
				missing -= 1
			end
		end
	end
	return missing == 0
end

-- The model that one cube belongs to: the smallest one around it that holds all four cubes.
local function importAround(probe: Instance, place: Instance): Instance?
	local model = probe.Parent
	while model and model ~= place do
		if hasProbes(model) then
			return model
		end
		model = model.Parent
	end
	return nil
end

local art = ReplicatedStorage:FindFirstChild("Art") or Instance.new("Folder")
art.Name = "Art"
art.Parent = ReplicatedStorage

local function collect(model: Instance)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	model.Parent = art
end

local names = rootNames()
for _, place in { workspace, ReplicatedStorage, ServerStorage } :: { Instance } do
	for _, instance in place:GetDescendants() do
		if instance:IsDescendantOf(art) then
			continue
		end
		if isCalled(instance, PROBES[1]) then
			local import = importAround(instance, place)
			if import then
				collect(import)
			end
		elseif instance:IsA("Model") then
			-- Without its cubes a file cannot be used, but it should not stand around either.
			for _, name in names do
				if isCalled(instance, name) then
					collect(instance)
					break
				end
			end
		end
	end
end
art:SetAttribute("Ready", true)
