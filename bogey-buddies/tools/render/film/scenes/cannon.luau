--!nonstrict
-- Cannonball Cove, "Broadside": bounced into the golden cannon and shot straight into the cup, one friend after the other.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V, look, ease = Film.Vector3, Film.look, Film.ease

local film = Film.start({
	hole = "cove_7",
	cast = {
		{ "Mia", skin = "melon", hat = "pirate", trail = "comet", celebration = "fireworks" },
		{ "Leo", skin = "ladybird", hat = "propeller", trail = "stars", celebration = "confetti" },
		{ "Zoe", skin = "disco", hat = "duck", trail = "rainbow", celebration = "starburst" },
	},
})
local cup, muzzle = film:place(film.flight.data.cupPos), film:place(V.new(-14, 6, -26))

film:stand(look(cup + V.new(8, 6, -14), muzzle))
local _, events = film:sink("Mia", 225.1, 0.771)
local fire = 1.2
for _, event in events do
	fire = if event.kind == "CannonFire" then event.at else fire
end
film:run(0.4)
film:sink("Leo", 294.9, 0.704)
film:run(fire - 0.4 - 0.1)
film:cut("boom", 2, {
	focus = (cup + muzzle) / 2,
	gui = "tags",
	camera = function(t)
		return look(
			muzzle + V.new(7, -1.2, -9 - t),
			muzzle + V.new(0, ease(t, 0.05, 0.7, 0.5, 5), ease(t, 0.05, 0.7, 1, -7))
		),
			62
	end,
})
local follow = Film.follower(0.05)
film:cut("splash", 6, {
	focus = (cup + muzzle) / 2,
	gui = "tags",
	camera = function(t)
		local ball = film:ball("Mia")
		local target = follow(cup:Lerp(ball, ease(t, 0.3, 0.9, 0.75, 0)) + V.new(0, 1, 0))
		return look(cup + V.new(8 - t, 4.6 + t * 0.4, -11 + t), target), 52
	end,
})
film:done()
