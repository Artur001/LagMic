--[[
	A long evening on one server: match after match, with people on all kinds of devices. Shows whether anything piles up.
	  tools/test_place.sh --real && rosim tests/evening.luau <matches> <holes per match> <people> [go]

	With "go" a third of the people leaves after every match and others come. One line per match: objects on the server, at the
	first person's device and in their interface have to stay about the same, and there must be no errors. Memory is that of all
	peers together; it goes up and down with the garbage collector, and with "go" it grows, because the simulator remembers
	everybody who has left (the game does not).
]]
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Game = load("sim/lib/game.luau")

local matches, holes, count =
	tonumber(host.args[1]) or 6, tonumber(host.args[2]) or 1, tonumber(host.args[3]) or 4
local changing = host.args[4] == "go"
local DEVICES = {
	{ input = "Touch", viewport = { 851, 392 } },
	{ input = "Gamepad", viewport = { 1920, 1080 }, tenFoot = true },
	{ input = "MouseAndKeyboard", viewport = { 1366, 768 } },
}

local game = Game.launch({ place = host.getenv("REAL_PLACE") or "build/real_place.json", loss = 0.01 })
game.server:exec(function()
	game:service("Match").house.holes = holes
end)

local people, visits = {}, 0
local function come(slot)
	visits += 1
	local options = table.clone(DEVICES[(slot - 1) % #DEVICES + 1])
	options.fps = if slot <= 2 then 30 else 10
	people[slot] = game:join(`P{slot}_{visits}`, options)
end

local function objects(root)
	return #root:GetDescendants()
end

-- The lowest of a few looks: what is left when the garbage has just been collected.
local function memory()
	local best = math.huge
	for _ = 1, 12 do
		game:run(0.25)
		best = math.min(best, gcinfo())
	end
	return best / 1024
end

local problems = 0
local function report(label)
	local first = people[1].client
	print(
		string.format(
			"%-10s after %5.0f s  server %5d objects, device %5d, interface %5d  memory %4.0f MB  errors %d, warnings %d",
			label,
			game.session.now,
			objects(game.server.game),
			objects(first.game),
			objects(first.player.PlayerGui),
			memory(),
			#game.session.errors,
			#game.session.warnings
		)
	)
	for _, list in { game.session.errors, game.session.warnings } do
		for index = #list, math.max(#list - 4, 1), -1 do
			if list[index].time > problems then
				print("  ", list[index].peer, string.sub(list[index].message, 1, 200))
			end
		end
	end
	problems = game.session.now
end

for slot = 1, count do
	come(slot)
end
game:run(5)
report("start")
for match = 1, matches do
	local finish = game.session.now + 200 * holes
	while game:state("Phase") ~= "Podium" and game.session.now < finish do
		game:run(0.25)
		for slot, person in people do
			if (slot + math.floor(game.session.now * 4)) % 3 == 0 then
				person:putt()
			end
		end
	end
	assert(game:state("Phase") == "Podium", `match {match} hangs in {game:state("Phase")}`)
	game:run(6)
	report(`podium {match}`)
	if changing then
		for slot = 3, count, 3 do
			people[slot]:leave()
			game:run(0.3)
			come(slot)
		end
	end
	game:runUntil(function()
		return game:state("Phase") == "Play"
	end, 60)
end
