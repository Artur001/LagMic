--[[
	"There it goes" on all 45 real holes: from the tee, on every kind of screen, the sign that hops at the cup
	(or the arrow at the edge, when the cup is out of the picture) must be completely visible. Run from the project root:
	  tools/test_place.sh --real && rosim tests/goal.spec.luau
	  TEST_FILTER=cove rosim tests/goal.spec.luau

	Two minutes for all courses, so this is for whoever changes holes, the camera or the interface above the picture.
]]
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local test, check, equal = T.test, T.check, T.equal

local PLACE = host.getenv("REAL_PLACE") or "build/real_place.json"
local SCREENS = {
	Small = { input = "Touch", viewport = { 667, 375 } },
	Notch = { input = "Touch", viewport = { 851, 392 }, safeArea = { left = 47, right = 47, bottom = 21 } },
	Tablet = { input = "Touch", viewport = { 1180, 820 } },
	Computer = { input = "MouseAndKeyboard", viewport = { 1366, 768 } },
	Television = { input = "Gamepad", viewport = { 1920, 1080 }, tenFoot = true },
}

local function shows(object)
	local textual = object:IsA("TextLabel") or object:IsA("TextButton")
	return object.BackgroundTransparency < 0.95
		or (textual and object.Text ~= "" and object.TextTransparency < 0.95)
		or (object:IsA("ImageLabel") and object.Image ~= "" and object.ImageTransparency < 0.95)
end

-- The name of something above the picture that lies over this box, in pixels of the screen.
local function above(gui, order, left, top, right, bottom)
	local found
	local function visit(object)
		if found or not object:IsA("GuiObject") or not object.Visible then
			return
		end
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		local over = left < at.X + size.X and right > at.X and top < at.Y + size.Y and bottom > at.Y
		if over and shows(object) and not string.find(object:GetFullName(), "Shade") then
			found = object:GetFullName()
		end
		for _, child in object:GetChildren() do
			visit(child)
		end
	end
	for _, screen in gui:GetChildren() do
		if screen:IsA("ScreenGui") and screen.Enabled and screen.DisplayOrder > order then
			for _, child in screen:GetChildren() do
				visit(child)
			end
		end
	end
	return found
end

-- What is wrong with the sign of this player, or nil.
local function problem(person)
	local gui = person.client.player.PlayerGui
	local root = gui.Aim.Root
	local sign = root.GoalSign
	if not sign.Visible then
		sign = root.CupArrow
		if not sign.Visible then
			return "neither sign nor arrow"
		end
	end
	local at, size = sign.AbsolutePosition, sign.AbsoluteSize
	local screen, corner = root.AbsoluteSize, root.AbsolutePosition
	local left, top, right, bottom = at.X, at.Y, at.X + size.X, at.Y + size.Y
	if left < corner.X or top < corner.Y or right > corner.X + screen.X or bottom > corner.Y + screen.Y then
		return `{sign.Name} is not on the screen`
	end
	local cover = above(gui, gui.Aim.DisplayOrder, left, top, right, bottom)
	return if cover then `{sign.Name} at {math.round(left)}, {math.round(top)} lies below {cover}` else nil
end

local function look(course, first)
	local game = Game.launch({ place = PLACE, latency = 0, jitter = 0, loss = 0 })
	game.server:exec(function(env)
		local shared = env.game:GetService("ReplicatedStorage").Shared
		local config = env.require(shared.Config)
		config.FIRST_COURSE, config.BOTS_FOR_ONE_PLAYER = course, 0
		-- Every hole can be the first one.
		local holes = env.require(shared.Content).course(course).holes
		holes[1], holes[first] = holes[first], holes[1]
	end)
	game:service("Match").house.bots = false
	local people = {}
	for name, options in SCREENS do
		people[name] = game:join(name, options)
	end
	local problems = {}
	for name, person in people do
		check(
			game:runUntil(function()
				return person:canShoot() and person:controller("Camera").mode == "Play"
			end, 30),
			`{name} cannot play {course}_{first}`
		)
	end
	equal(game:state("HoleId"), `{course}_{first}`)
	game:run(0.5) -- the buttons come in while the camera lands
	for _ = 1, 6 do
		game:run(0.25)
		for name, person in people do
			problems[name] = problems[name] or problem(person)
		end
	end
	local list = {}
	for name, text in problems do
		table.insert(list, `{course}_{first} {name}: {text}`)
	end
	return list
end

for _, course in { "clover", "cove", "manor", "frost", "nebula" } do
	test(`the goal is shown on every hole of {course}`, function()
		local all = {}
		for hole = 1, 9 do
			table.move(look(course, hole), 1, 5, #all + 1, all)
		end
		check(#all == 0, table.concat(all, "\n"))
	end)
end

T.finish()
