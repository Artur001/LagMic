--!strict
-- Interface and input of the clients. The parts build on each other, so they are loaded in this order. For tests: sim/README.md.

return function(engine)
	local function part(name: string, ...)
		return engine.include(`gui/parts/{name}.luau`)(engine, ...)
	end

	local Screens = part("screens")
	local Elements = part("elements", Screens)
	local Devices = part("devices", Screens)
	local Pointer = part("pointer", Elements, Devices)
	local Typing = part("typing", Screens, Devices, Pointer)
	part("input", {
		Devices = Devices,
		Pointer = Pointer,
		Gestures = part("gestures", Elements, Devices),
		Typing = Typing,
		Navigation = part("navigation", Elements, Devices, Pointer, Typing),
		Actions = part("actions", Devices, Pointer),
		Bindings = part("bindings", Devices, Pointer),
		Mouse = part("mouse", Screens, Devices),
	})
	part("hands", Screens, Elements, Devices, Pointer, part("checks", Screens, Elements, Pointer))
end
