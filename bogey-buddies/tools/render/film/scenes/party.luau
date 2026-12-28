--!nonstrict
-- Party mode in Clover Hills: Leo lies next to the cup, Mia turns his ball into something that does not roll straight.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "clover_3",
	mode = "Party",
	cast = {
		{ "Mia", skin = "melon", hat = "pirate", trail = "comet", celebration = "fireworks" },
		{ "Zoe", skin = "disco", hat = "duck", trail = "rainbow" },
		{ "Leo", skin = "ladybird", trail = "stars" },
		{ "Sam", skin = "sock", hat = "cone", trail = "bubbles" },
	},
})
local cup = film.flight.data.cupPos
local hole = film:place(cup)
local function near(ending, _, _, ball): boolean
	local gap = (ball.pos - cup).Magnitude
	return ending == "rests" and gap > 6 and gap < 11
end
local function toCup(name): (any, number)
	local way = ((hole - film:ball(name)) * V.new(1, 0, 1)).Unit
	return way, math.deg(math.atan2(way.X, -way.Z))
end
-- One after the other: balls bump into each other in this mode.
film:sink("Mia", 3.5, 0.6, near)
film:run(4)
film:sink("Leo", -25.5, 0.5, near)
film:wait(function()
	return film.people.Leo:canShoot() and film.people.Mia:canShoot()
end)
local ball = film:ball("Leo")
local line, straight = toCup("Leo")
local aside = V.new(-line.Z, 0, line.X)
film:stand(look(ball + aside * 5 - line * 4 + V.new(0, 3, 0), ball))
film:run(1.2)
film:give("Mia", "shape")
film:run(0.3)
film:cut("swap", 3, {
	focus = hole,
	gui = "tags",
	before = function(t)
		if t == 0.3 then
			film:use("Mia")
		end
	end,
	camera = function(t)
		local eye = ball
			+ aside * ease(t, 0, 1.4, 5.5, 3.6)
			- line * ease(t, 0, 1.4, 4, 2.4)
			+ V.new(0, 2.2, 0)
		return look(eye, ball + V.new(0, 0.6, 0) + line * 0.7), 52
	end,
})
local follow = Film.follower(0.12)
film:cut("miss", 5, {
	focus = hole,
	gui = "tags",
	before = function(t)
		if t == 0.1 then
			film:hit("Leo", straight + 5, 0.45)
		elseif t == 1 then
			local _, heading = toCup("Mia")
			film:hit("Mia", heading, 0.3)
		end
	end,
	camera = function()
		local eye = hole + line * 7 + aside * 3 + V.new(0, 3.4, 0)
		return look(eye, follow(hole:Lerp(film:ball("Leo"), 0.25))), 58
	end,
})
film:done()
