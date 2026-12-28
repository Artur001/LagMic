--[[
	First half of tools/showcase.sh: plays the real game until the given hole stands in the world and writes down what it
	consists of.

		SHOWCASE_HOLE=clover_1 TEST_PLACE=build/real_place.json rosim tools/showcase/scene.luau > parts.json
]]

local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Game = load("sim/lib/game.luau")

local HOLE = host.getenv("SHOWCASE_HOLE") or "clover_1"
local OUTPUT = host.getenv("SHOWCASE_OUT") or "build/showcase.json"

local game = Game.launch()
local match = game:service("Match")
match.chosen = { course = string.match(HOLE, "^%a+"), mode = "Classic" }
local visitor = game:join("Visitor")

local function standing()
	return visitor.client.workspace:FindFirstChild(HOLE) ~= nil and visitor:state("Phase") == "Play"
end
if not game:runUntil(standing, 60) then
	error(`{HOLE} was not played, the match is at {game:state("HoleId")}`)
end
game:run(4)

local rows = visitor:act(function(env)
	local model = env.workspace:FindFirstChild(HOLE)
	local home = model.WorldPivot:Inverse()
	local list = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local stretched = part:FindFirstChildOfClass("SpecialMesh")
			table.insert(list, {
				name = part.Name,
				class = part.ClassName,
				shape = if part:IsA("Part") then part.Shape.Name else nil,
				frame = { (home * part.CFrame):GetComponents() },
				size = { part.Size.X, part.Size.Y, part.Size.Z },
				color = part.Color:ToHex(),
				material = part.Material.Name,
				transparency = part.Transparency,
				reflectance = part.Reflectance,
				shadow = part.CastShadow,
				stretched = stretched ~= nil,
			})
		end
	end
	return list
end)
host.writeFile(OUTPUT, host.jsonEncode({ hole = HOLE, parts = rows }))
print(`{HOLE}: {#rows} parts`)
