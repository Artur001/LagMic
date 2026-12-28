--!nonstrict
-- One match on three devices: what a phone, a television and a laptop show at the same moment, with the game's own cameras.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()

local film = Film.start({
	hole = "clover_5",
	cast = {
		{
			"Mia",
			skin = "melon",
			hat = "pirate",
			trail = "comet",
			viewport = { 1366, 768 },
			input = "MouseAndKeyboard",
			films = true,
		},
		{
			"Leo",
			skin = "ladybird",
			hat = "propeller",
			trail = "stars",
			viewport = { 1280, 720 },
			input = "Gamepad",
			films = true,
		},
		{
			"Zoe",
			skin = "disco",
			hat = "duck",
			trail = "rainbow",
			viewport = { 844, 390 },
			input = "Touch",
			films = true,
		},
	},
})
film:cut("together", 6, {
	gui = true,
	eyes = { "Mia", "Leo", "Zoe" },
	before = function(t)
		if t == 0 then
			film:sink("Leo", 14.8, 0.784)
		elseif t == 0.1 then
			film:sink("Mia", 14.8, 0.784)
		elseif t == 0.3 then
			film:sink("Zoe", 14.8, 0.784)
		end
	end,
})
film:done()
