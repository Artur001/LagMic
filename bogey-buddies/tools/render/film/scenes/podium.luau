--!nonstrict
-- The clubhouse after the last hole: the winners on the podium, with the camera of the game.
local Film = assert(host.compile(host.readFile("tools/render/film/film.luau"), "=film"))()

local film = Film.start({
	hole = "nebula_3",
	holes = 1,
	cast = {
		{ "Mia", skin = "melon", hat = "pirate", celebration = "fireworks" },
		{ "Leo", skin = "ladybird", hat = "propeller", celebration = "confetti" },
		{ "Zoe", skin = "disco", hat = "crown", celebration = "balloons" },
		{ "Sam", skin = "sock", hat = "cone", celebration = "hearts" },
	},
})
film:sink("Mia", 349.5, 0.645)
film:hit("Leo", 349.5, 0.645)
film:sink("Zoe", 349.5, 0.645)
film:sink("Sam", 349.5, 0.645)
film:wait(function()
	return film.game:service("Match").phase() == "Podium" and film.eye:controller("Camera").mode == "Show"
end, 60)
film:run(1)
film:cut("winners", 6, {})
film:done()
