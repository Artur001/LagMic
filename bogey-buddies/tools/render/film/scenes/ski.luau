--!nonstrict
-- Frosty Hollow, "Ski Jump": over the ramp, off the pole, against the wall behind the cup and in after all.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "frost_4",
	cast = {
		{ "Zoe", skin = "snowglobe", hat = "beanie", trail = "rainbow", celebration = "starburst" },
		{ "Leo", skin = "ladybird", hat = "umbrella", trail = "comet", celebration = "fountain" },
		{ "Mia", skin = "candy", hat = "birdie", trail = "stars", celebration = "hearts" },
		{ "Sam", skin = "sock", hat = "cone", trail = "bubbles", celebration = "confetti" },
	},
})
local lip, cup = film:place(V.new(0, 7, -32)), film:place(film.flight.data.cupPos)
local function slowly(ending, seconds): boolean
	return ending == "sunk" and seconds > 1.8 and seconds < 2.3
end
film:stand(look(film:place(V.new(1.5, 13, 8)), lip))
film:sink("Zoe", 0, 0.72, slowly)
local follow = Film.follower(0.03)
film:cut("jump", 3, {
	focus = (lip + cup) / 2,
	gui = "tags",
	before = function(t)
		if t == 0.4 then
			film:hit("Mia", 359, 0.8)
		end
	end,
	camera = function()
		local ball = film:ball("Zoe")
		return look(follow(ball + V.new(1.6, 2.6, 6)), ball + V.new(0, -1.5, -14)), 72
	end,
})
film:cut("snow", 4, {
	focus = (lip + cup) / 2,
	gui = "tags",
	before = function(t)
		if t == 0.2 then
			film:hit("Leo", 0, 0.945)
		end
	end,
	camera = function(t)
		return look(cup + V.new(6.5 - t * 0.8, 3.4, -5.5 - t * 0.4), cup + V.new(-0.5, 1.6, 4)), 68
	end,
})
film:done()
