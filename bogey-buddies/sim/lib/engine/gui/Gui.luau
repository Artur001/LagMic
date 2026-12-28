--!strict
-- Interface and input of the clients. The parts build on each other, so they are loaded in this order; see README.md.

return function(engine)
	local Screens = engine.include("gui/parts/screens.luau")(engine)
	local Elements = engine.include("gui/parts/elements.luau")(engine, Screens)
end
