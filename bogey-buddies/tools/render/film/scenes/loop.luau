--!nonstrict
-- Neon Nebula, "Loop the Loop": a train of balls through the loop, and a hole in one.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "nebula_3",
	cast = {
		{ "Mia", skin = "planet", hat = "antenna", trail = "rainbow", celebration = "fireworks" },
		{ "Leo", skin = "lava", hat = "propeller", trail = "comet", celebration = "starburst" },
		{ "Zoe", skin = "disco", hat = "crown", trail = "aurora", celebration = "fountain" },
		{ "Sam", skin = "galaxy", hat = "wizard", trail = "stars", celebration = "confetti" },
	},
})
local cup, middle = film:place(film.flight.data.cupPos), film:place(V.new(5, 6, -21))
local order = { { "Mia", 0 }, { "Leo", 0.2 }, { "Zoe", 0.4 }, { "Sam", 0.6 } }
film:stand(look(middle + V.new(20, 0, 2), middle))
film:cut("loop", 4, {
	focus = (cup + middle) / 2,
	gui = "tags",
	before = function(t)
		for _, turn in order do
			if t == turn[2] then
				film:sink(turn[1], 349.5, 0.645)
			end
		end
	end,
	camera = function(t)
		return look(middle + V.new(20 - t, 0, 1 - t * 2), middle + V.new(0, -0.5, ease(t, 0.8, 1.9, 0, -4))),
			60
	end,
})
film:cut("ace", 3, {
	focus = (cup + middle) / 2,
	gui = "tags",
	camera = function(t)
		return look(cup + V.new(-5 + t, 4 + t * 0.5, -10), cup + V.new(0, 1.5, 3)), 66
	end,
})
film:done()
