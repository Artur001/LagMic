-- Prints the particle recipes of the game as JSON for fx.mjs: rosim tools/render/lib/recipes.luau
-- They are plain data, so the files run without the game.
local function data(name)
	local path = `src/client/Fx/{name}.luau`
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local scenery = data("Scenery")
host.write(host.jsonEncode({
	bursts = data("Recipes"),
	markers = scenery.markers,
	usual = scenery.usual,
	air = scenery.air,
}))
