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

test("manor_6: the giant pumpkin is there for whoever plays in it, and see-through from behind", function()
	local game, ana = open("manor_6", true)
	local function fades()
		for _, marker in ana:hole().built.props do
			if marker.prop == "haunt_pumpkin_hall" then
				local most = 0
				for _, part in marker.model:GetDescendants() do
					if part:IsA("BasePart") then
						most = math.max(most, part.LocalTransparencyModifier)
					end
				end
				return most
			end
		end
		return error("there is no pumpkin")
	end
	local cup = ana:hole().data.cupPos
	place(game, ana, cup + Vector3.new(-5, 0.55, 2))
	game:run(3)
	local Camera = ana:controller("Camera")
	for turn = -60, 60, 30 do
		ana:act(function()
			Camera.yaw = math.rad(turn)
		end)
		game:run(1)
		check(fades() < 0.05, `turned by {turn} degrees it fades: {fades()}`)
	end
	ana:act(function()
		Camera.yaw = math.rad(180)
	end)
	game:run(1)
	check(fades() < 0.05, `the camera is still inside, and it fades: {fades()}`)
	ana:act(function()
		Camera.zoom(2)
	end)
	game:run(1.5)
	check(fades() > 0.5, `from behind it hides the ball: {fades()}`)
	game:finish()
end)

-- Share of the picture, a grid of lines through its middle part, that something of the scenery close to the camera fills.
local function covered(person)
	local camera = person.client.workspace.CurrentCamera
	local frame = camera.CFrame
	local high = math.tan(math.rad(camera.FieldOfView / 2))
	local wide = high * camera.ViewportSize.X / camera.ViewportSize.Y
	local boxes = {}
	for _, marker in person:hole().built.props do
		for _, part in marker.model:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.Transparency < 0.5
				and part.LocalTransparencyModifier < 0.3
				and part.Size.X < 100 -- not the bath tub, everything is in its box
			then
				table.insert(boxes, part)
			end
		end
	end
	local hit, all = 0, 0
	for right = -0.7, 0.71, 0.2 do
		for up = -0.5, 0.31, 0.2 do
			all += 1
			local way = frame:VectorToWorldSpace(Vector3.new(right * wide, up * high, -1).Unit)
			for _, part in boxes do
				local inside = false
				for reach = 1, 9, 0.5 do
					local at = part.CFrame:PointToObjectSpace(frame.Position + way * reach)
					local half = part.Size * 0.35
					if math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z then
						inside = true
						break
					end
				end
				if inside then
					hit += 1
					break
				end
			end
		end
	end
	return hit / all
end

-- Is the cup in sight of the camera, past land, walls, rails and everything of the scenery that is not see-through?
local function seesCup(person)
	local eye = person.client.workspace.CurrentCamera.CFrame.Position
	local hole = person:hole()
	local low = hole.data.cupPos + Vector3.new(0, 0.1, 0)
	local free, rail = person:act(function(env)
		local client = env.game:GetService("Players").LocalPlayer.PlayerScripts.Client
		return env.require(client.Aim.SightLine).trace(hole.world, low, eye - hole.origin)
	end)
	if free < 1 or rail then
		return false, "a wall"
	end
	for _, marker in hole.built.props do
		for _, part in marker.model:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.Size.Magnitude > 2
				and part.Size.X < 100
				and part.Transparency < 0.5
				and part.LocalTransparencyModifier < 0.3
			then
				local a = part.CFrame:PointToObjectSpace(eye)
				local b = part.CFrame:PointToObjectSpace(hole.origin + low)
				-- A wall fills its box, a little house with a chimney does not.
				local isWall = math.min(part.Size.X, part.Size.Y, part.Size.Z) < 2.5
				local half = part.Size * (if isWall then 0.47 else 0.42)
				for step = 0, 1, 0.01 do
					local at = a:Lerp(b, step)
					if math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z then
						return false, marker.prop
					end
				end
			end
		end
	end
	return true
end

for _, id in
	{ "cove_1", "cove_2", "manor_1", "manor_2", "clover_1", "clover_6", "manor_3", "manor_8", "frost_1" }
do
	test(`{id}: nothing stands in front of the camera after a hole in one`, function()
		local game, ana = open(id, true)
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
		local Camera = ana:controller("Camera")
		check(
			game:runUntil(function()
				return Camera.mode == "Show"
			end, 8),
			"the camera shows it"
		)
		local worst = 0
		for quarter = 1, 9 do
			game:run(0.25)
			if Camera.mode == "Show" then
				worst = math.max(worst, covered(ana))
				-- The camera glides there first.
				if quarter > 4 then
					local isSeen, before = seesCup(ana)
					check(isSeen, `after {quarter * 0.25} s {before} hides the cup`)
				end
			end
		end
		check(worst < 0.2, `{math.round(worst * 100)} % of the picture is covered`)
		game:finish()
	end)
end

test("manor_9: rails and doors do not blink while a ball rolls along them", function()
	local game, ana = open("manor_9", true)
	local hole = ana:hole()
	local way, long = {}, { 0 }
	for index, point in hole.doc.path do
		way[index] = Vector3.new(point[1], point[2], point[3])
		if index > 1 then
			long[index] = long[index - 1] + (way[index] - way[index - 1]).Magnitude
		end
	end
	local function along(distance)
		for index = 2, #way do
			if long[index] >= distance then
				local share = (distance - long[index - 1]) / math.max(long[index] - long[index - 1], 1e-3)
				return way[index - 1]:Lerp(way[index], share)
			end
		end
		return way[#way]
	end
	local watched = {}
	for _, batch in hole.built.model:GetChildren() do
		for _, part in batch:GetChildren() do
			if part:IsA("BasePart") then
				table.insert(watched, { part = part, name = part.Name, last = 0, way = 0, turns = {} })
			end
		end
	end
	local clock, rolled, faded = 0, 0, 0
	for distance = 2, long[#long] - 2, 7 do
		place(game, ana, along(distance) + Vector3.new(0, 0.55, 0))
		game:run(0.5)
		game:runUntil(function()
			return ana:canShoot()
		end, 5)
		game:run(0.8)
		if ana:canShoot() then
			rolled += 1
			local aim = (along(distance + 6) - ana:ball().pos) * Vector3.new(1, 0, 1)
			ana:shoot(aim.Unit, 0.28 + 0.1 * math.sin(distance))
			for _ = 1, 180 do
				game:run(1 / 60)
				clock += 1 / 60
				for _, thing in watched do
					local now = thing.part.LocalTransparencyModifier
					if math.abs(now - thing.last) > 1e-4 then
						local turn = if now > thing.last then 1 else -1
						if turn ~= thing.way then
							thing.way = turn
							faded += 1
							table.insert(thing.turns, clock)
							local count = 0
							for _, at in thing.turns do
								count += if clock - at < 1 then 1 else 0
							end
							check(count < 5, `{thing.name} blinks: {count} turns within a second`)
						end
						thing.last = now
					end
				end
			end
		end
	end
	check(rolled >= 6 and faded >= 6, `{rolled} balls, {faded} fades`)
	game:finish()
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
