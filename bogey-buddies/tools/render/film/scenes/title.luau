--!nonstrict
-- The last picture: a slow flight around the ship, while friends keep shooting over to the island.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "cove_7",
	cast = {
		{ "Mia", skin = "melon", hat = "pirate", trail = "comet", celebration = "fireworks" },
		{ "Leo", skin = "ladybird", hat = "propeller", trail = "rainbow", celebration = "confetti" },
		{ "Zoe", skin = "disco", hat = "duck", trail = "aurora", celebration = "starburst" },
	},
})
local middle = film:place(V.new(-8, 6, -48))
film:stand(look(middle + V.new(48, 14, 0), middle))
film:sink("Mia", 225.1, 0.771)
film:run(0.6)
film:sink("Leo", 294.9, 0.704)
film:run(0.4)
film:cut("title", 8, {
	focus = middle,
	before = function(t)
		if t == 0.3 then
			film:hit("Zoe", 208.3, 0.768)
		end
	end,
	camera = function(t)
		local angle = math.rad(ease(t, -2, 6, 75, 50))
		return look(middle + V.new(math.sin(angle) * 52, 15, math.cos(angle) * 52), middle + V.new(0, 9, 0)),
			60
	end,
})
film:done()
