--[[
	Is the sign that says "there it goes" completely visible on every tee? Somebody who cannot read has nothing else.
	Run from the project root after tools/test_place.sh --real:

		rosim tests/goal_sign.luau [small,notch,tablet,computer,tv] [clover,frost,...]

	Goes to every tee as a newcomer with that device and prints where neither the sign at the cup nor, when the cup is not
	in the picture, the one at the edge of the screen can be seen whole. Exit code 1 when there is such a tee.
]]
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local Game = load("sim/lib/game.luau")

local PLACE = host.getenv("REAL_PLACE") or "build/real_place.json"
local DEVICES = {
	small = { input = "Touch", viewport = { 667, 375 } },
	notch = {
		input = "Touch",
		viewport = { 851, 392 },
		safeArea = { left = 47, right = 47, bottom = 21 },
	},
	tablet = { input = "Touch", viewport = { 1180, 820 } },
	computer = { input = "MouseAndKeyboard", viewport = { 1366, 768 } },
	tv = { input = "Gamepad", viewport = { 1920, 1080 }, tenFoot = true },
}
local COURSES = { "clover", "frost", "cove", "manor", "nebula" }
local LOOKS = 6 -- in the course of a hop

local function box(object)
	local at, size = object.AbsolutePosition, object.AbsoluteSize
	return { at.X, at.Y, at.X + size.X, at.Y + size.Y }
end

local function meet(a, b)
	return a[1] < b[3] and a[3] > b[1] and a[2] < b[4] and a[4] > b[2]
end

-- What lies over the sign or cuts it off, nil when it can be seen whole.
local function trouble(gui, sign)
	local mine, screen = box(sign), box(gui.Aim.Root)
	if mine[1] < screen[1] or mine[2] < screen[2] or mine[3] > screen[3] or mine[4] > screen[4] then
		return "the edge of the screen"
	end
	for _, layer in { "HudTop", "Hud" } do
		for _, object in gui[layer].Root:GetDescendants() do
			local solid = object:IsA("GuiButton")
				or (object:IsA("Frame") and object.BackgroundTransparency < 1)
			local parent, seen = object, solid
			while seen and parent.Name ~= "Root" do
				seen = parent.Visible
				parent = parent.Parent
			end
			if seen and meet(mine, box(object)) then
				return object.Name
			end
		end
	end
	return nil
end

local function look(game, person)
	local gui = person.client.player.PlayerGui
	local goal, edge = gui.Aim.Root.GoalSign, gui.Aim.Root.CupArrow
	for _ = 1, LOOKS do
		local sign = if goal.Visible then goal elseif edge.Visible then edge else nil
		local problem = if sign then trouble(gui, sign) else "there is none"
		if problem then
			return `{if sign then sign.Name else "no sign"}: {problem}`
		end
		game:run(0.15)
	end
	return nil
end

local function visit(device, course)
	local game = Game.launch({ place = PLACE, latency = 0, jitter = 0, loss = 0 })
	local holes = game.server:exec(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		return env.require(shared.Content).course(course).holes
	end)
	game:service("Match").chosen = { course = course, mode = "Classic" }
	local ana = game:join("Ana", DEVICES[device])
	local bad, edges = {}, 0
	for number, id in holes do
		local there = game:runUntil(function()
			return game:state("HoleNumber") == number and ana:canShoot()
		end, 40)
		if not there then
			table.insert(bad, `{id}: does not begin`)
			break
		end
		ana:controller("Camera").play()
		game:run(1.2)
		local problem = look(game, ana)
		if problem then
			table.insert(bad, `{id}: {problem}`)
		end
		edges += if ana.client.player.PlayerGui.Aim.Root.GoalSign.Visible then 0 else 1
		ana:controller("State").act("Skip")
	end
	return bad, edges
end

local function list(text, all)
	return if text then string.split(text, ",") else all
end

local failed = false
for _, device in list(host.args[1], { "small", "notch", "tablet", "computer", "tv" }) do
	for _, course in list(host.args[2], COURSES) do
		local bad, edges = visit(device, course)
		failed = failed or #bad > 0
		print(
			string.format(
				"%-9s %-7s %s",
				device,
				course,
				if #bad > 0 then table.concat(bad, "; ") else `all visible, {edges} at the edge`
			)
		)
	end
end
host.exit(if failed then 1 else 0)
