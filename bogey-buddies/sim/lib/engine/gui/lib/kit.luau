--!strict
-- Loads the parts of the interface simulation that know nothing about the engine: they work on plain tables.
-- A module gets the modules it needs as arguments (`local Fonts = ...`).

local function load(name: string, ...: any): any
	local path = `sim/lib/engine/gui/lib/{name}.luau`
	return assert(host.compile(host.readFile(path), `={path}`, nil, { native = true }))(...)
end

local Fonts = load("fonts")
local RichText = load("richText")
local Text = load("text", Fonts, RichText)
local Layout = load("layout", Text)
local Paint = load("paint", Text, Layout)

return {
	Fonts = Fonts,
	RichText = RichText,
	Text = Text,
	Layout = Layout,
	Paint = Paint,
}
