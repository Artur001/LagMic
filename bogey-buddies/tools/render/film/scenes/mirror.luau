--!nonstrict
-- Midnight Manor, "Mirror, Mirror": into one mirror and out of its twin.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "manor_3",
	cast = {
		{ "Sam", skin = "peeper", hat = "wizard", trail = "ghost", celebration = "butterflies" },
		{ "Mia", skin = "candy", hat = "tophat", trail = "sparks", celebration = "hearts" },
		{ "Leo", skin = "ladybird", hat = "propeller", trail = "comet", celebration = "confetti" },
	},
})
local cup, twin = film:place(film.flight.data.cupPos), film:place(V.new(18, 7, -6))
film:stand(look(film:place(V.new(-4, 5, -8)), film:place(V.new(0, 2, -27))))
film:cut("in", 2, {
	focus = cup,
	gui = "tags",
	before = function(t)
		if t == 0.1 then
			film:sink("Sam", 0, 0.795)
		elseif t == 0.5 then
			film:sink("Mia", 21.1, 0.813)
		end
	end,
	camera = function(t)
		return look(film:place(V.new(-3.4, 4.2, -6 - t * 4)), film:place(V.new(0.5, 2.6, -27))), 68
	end,
})
film:cut("out", 5, {
	focus = cup,
	gui = "tags",
	before = function(t)
		if t == 0 then
			film:sink("Leo", 0, 0.795)
		end
	end,
	camera = function(t)
		local eye = cup:Lerp(twin, 0.42) + V.new(-9, 5.5, -9 + t * 1.5)
		return look(eye, (twin + V.new(0, 0, -7)):Lerp(cup + V.new(2, 0.5, 0), ease(t, 0.15, 1.3, 0, 1))), 70
	end,
})
film:done()
