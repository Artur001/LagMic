--!nonstrict
-- Cannonball Cove, "Broadside": bounced into the golden cannon and shot straight into the cup.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()
local V = Film.Vector3

local film = Film.start({
	hole = "cove_7",
	cast = {
		{ "Mia", skin = "melon", hat = "pirate", trail = "comet", celebration = "fireworks" },
		{ "Leo", skin = "ladybird", hat = "propeller", trail = "stars" },
		{ "Zoe", skin = "disco", hat = "duck", trail = "rainbow" },
	},
})
local seconds, events = film:sink("Mia", 225.1, 0.771)
local fire = 1.2
for _, event in events do
	if event.kind == "CannonFire" then
		fire = event.at
	end
end
print("sinks after", seconds, "fires after", fire)
film:run(fire - 0.35)
local cup = film:place(film.flight.data.cupPos)
local muzzle = film:place(V.new(-14, 6, -26))
film:cut("boom", 8, {
	gui = "tags",
	focus = (cup + muzzle) / 2,
	camera = function(t)
		return Film.look(muzzle + V.new(12, 5, 14), muzzle:Lerp(cup, 0.4)), 65
	end,
})
film:done()
