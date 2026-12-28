--!nonstrict
-- Clover Hills, "The Clockwork Cow": three balls fly into the cow and come out again at the other end.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "clover_9",
	cast = {
		{ "Leo", skin = "cookie", hat = "chef", trail = "ribbon" },
		{ "Mia", skin = "melon", hat = "propeller", trail = "petals" },
		{ "Zoe", skin = "beach", hat = "party", trail = "stars" },
		{ "Sam", skin = "sock", hat = "cone", trail = "bubbles" },
	},
})
local mouth, cup = film:place(V.new(0, 8, -48)), film:place(film.flight.data.cupPos)
-- In the mouth means: it does not come back.
local function eaten(_, _, _, ball): boolean
	return ball.pos.Z < -70
end
film:stand(look(mouth + V.new(14, 3, 26), mouth))
film:sink("Leo", 357.9, 0.8, eaten)
film:run(0.35)
film:sink("Mia", 0, 0.75, eaten)
film:run(0.1)
film:cut("feed", 4, {
	focus = mouth,
	gui = "tags",
	before = function(t)
		if t == 0.2 then
			film:sink("Zoe", 0, 0.65, eaten)
		elseif t == 0.6 then
			film:sink("Sam", 0, 0.85, eaten)
		end
	end,
	camera = function(t)
		return look(mouth + V.new(7 - t * 0.5, 2.6 - t * 0.4, 23 - t * 2.5), mouth + V.new(0.5, 0.6, 0)), 62
	end,
})
film:run(0.35)
film:cut("moo", 3, {
	focus = mouth,
	gui = "tags",
	camera = function(t)
		return look(cup + V.new(5.5 - t, 3.4, -11), cup + V.new(1.5, ease(t, 0, 1.2, 5, 1.5), 16)), 66
	end,
})
film:done()
