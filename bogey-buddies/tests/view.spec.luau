-- What the camera shows of the real courses: the lane is always there, and signs can be read beside the notch of a phone.
-- Run from the project root:
--   tools/test_place.sh --real && rosim tests/view.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local Shot = load("sim/lib/shot.luau")
local test, check, equal, Vector3 = T.test, T.check, T.equal, Game.Vector3

local PLACE = host.getenv("REAL_PLACE") or "build/real_place.json"

-- A match on this one hole. isArt: with the sculpted meshes, otherwise with the plain parts that stand in for them.
local function open(id, isArt, options)
	local game = Game.launch({ place = if isArt then Shot.placeWithArt(PLACE) else PLACE, seed = 3 })
	local course = string.match(id, "^%a+")
	game.server:exec(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		local holes = env.require(shared.Content).course(course).holes
		for index = 1, #holes do
			holes[index] = id
		end
	end)
	game:service("Match").chosen = { course = course, mode = "Classic" }
	local ana = game:join("Ana", options)
	game:reach("Play")
	check(
		game:runUntil(function()
			return ana:canShoot() and ana:controller("Camera").mode == "Play"
		end, 30),
		"Ana can play, and the flight over the hole has ended"
	)
	game:run(1.5)
	equal(ana:hole().id, id)
	return game, ana
end

local function place(game, person, position)
	local Racers, Balls = game:service("Racers"), game:service("Balls")
	game.server:exec(function(env)
		local player = env.game:GetService("Players"):FindFirstChild(person.name)
		Balls.act(Racers.of(player), "Place", { pos = position })
	end)
end

-- Names of the parts of the hole that are see-through now, props left out.
local function seeThrough(person, isMeant)
	local found = {}
	for _, batch in person:hole().built.model:GetChildren() do
		for _, part in batch:GetChildren() do
			if part:IsA("BasePart") and part.LocalTransparencyModifier > 0.05 and isMeant(part) then
				table.insert(found, part.Name)
			end
		end
	end
	return found
end

local function isLane(part)
	return string.find(part.Name, "deck%d") ~= nil or string.find(part.Name, "inlay") ~= nil
end

local function isLaneOrRail(part)
	return isLane(part) or string.find(part.Name, "rail") ~= nil
end

local function nothing(found, when)
	check(#found == 0, `{when}: {#found} parts are see-through, such as {found[1]}`)
end

for _, case in
	{
		{ "clover_1", true },
		{ "frost_1", true },
		{ "cove_1", true },
		{ "manor_1", true },
		{ "nebula_1", true },
		{ "clover_1", false },
	}
do
	local id, isArt = case[1], case[2]
	test(
		`{id}{if isArt then "" else " from plain parts"}: the lane is there while the ball drops in`,
		function()
			local game, ana = open(id, isArt)
			local data = ana:hole().data
			local back = (data.tee - data.cupPos) * Vector3.new(1, 0, 1)
			place(game, ana, data.cupPos + back.Unit * 3 + Vector3.new(0, 0.55, 0))
			game:run(0.5)
			check(
				game:runUntil(function()
					return ana:canShoot()
				end, 8),
				"the ball lies before the cup"
			)
			game:run(1)
			check(ana:shoot(-back.Unit, 0.12), "a tap")
			local lowest = math.huge
			for _ = 1, 50 do
				game:run(0.05)
				local ball = ana:ball()
				if ball then
					lowest = math.min(lowest, ball.pos.Y - data.cupPos.Y)
				end
				nothing(seeThrough(ana, isLaneOrRail), `{lowest} above the cup`)
			end
			check(lowest < 0.2, `the ball has dropped: {lowest}`)
		end
	)
end

for _, id in { "cove_9", "cove_6", "frost_5" } do
	test(`{id}: a ball that comes to rest lies on something`, function()
		local game, ana = open(id, true)
		local path = ana:hole().doc.path
		local tried = 0
		for index = 2, #path do
			for _, share in { 0.35, 0.7 } do
				local a, b = path[index - 1], path[index]
				local at = Vector3.new(a[1], a[2], a[3]):Lerp(Vector3.new(b[1], b[2], b[3]), share)
				place(game, ana, at + Vector3.new(0, 0.55, 0))
				game:run(0.3)
				for _ = 1, 12 do
					game:run(0.1)
					nothing(seeThrough(ana, isLane), `ball near {at}`)
				end
				tried += 1
			end
		end
		check(tried >= 4, "a few places")
	end)
end

test("what stands around the whole hole hides nothing: the rim of the bath tub", function()
	local _, ana = open("cove_1", true)
	local wide = 0
	for _, batch in ana:hole().built.model:GetChildren() do
		for _, part in batch:GetDescendants() do
			if part:IsA("BasePart") and math.min(part.Size.X, part.Size.Z) > 120 then
				wide += 1
				equal(part.LocalTransparencyModifier, 0, part.Name)
			end
		end
	end
	check(wide > 0, "there is a bath tub")
	equal(ana:controller("Camera").hidden, false)
end)

test("the sentence that explains the shot is never behind the notch", function()
	local notch = { left = 59, right = 59, bottom = 21 }
	for _, id in { "clover_1", "frost_1", "cove_1", "manor_1" } do
		local game, ana = open(id, false, { viewport = { 734, 372 }, input = "Touch", safeArea = notch })
		local seen = 0
		for _ = 1, 24 do
			game:run(0.25)
			local from, to = ana:act(function(env)
				local service = env.game:GetService("GuiService")
				local area = service:GetInsetArea(env.Enum.ScreenInsets.DeviceSafeInsets)
				local gui = env.game:GetService("Players").LocalPlayer.PlayerGui
				local guide = gui.Aim.Root:FindFirstChild("Guide")
				local sign = guide and guide.Visible and guide:FindFirstChild("Sign")
				-- It waits outside of the picture until its length is known.
				if not sign or sign.AbsolutePosition.X + sign.AbsoluteSize.X < 0 then
					return nil, nil
				end
				local left = sign.AbsolutePosition.X - area.Min.X
				return left, area.Max.X - sign.AbsolutePosition.X - sign.AbsoluteSize.X
			end)
			if from then
				seen += 1
				check(from >= 0 and to >= 0, `{id}: {from} left of it and {to} right of it`)
			end
		end
		check(seen > 4, `{id}: the sentence is there`)
	end
end)

T.finish()
