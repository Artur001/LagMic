--!strict
--[[
	Starts the real game in the simulated engine and gives tests hands and eyes:

		local Game = load("sim/lib/game.luau")
		local game = Game.launch({ latency = 0.05 })
		local ana = game:join("Ana")
		game:run(3)
		ana:shoot(Vector3.new(0, 0, -1), 0.5)
		game:runUntil(function() return ana:mine("Status") == "Holed" end, 60)
		game:finish() -- fails when any script raised an error or a warning

	The place is built from our real scripts and the small courses in tests/content: run tools/test_place.sh first
	(tools/check.sh does it).
]]

local function load(path: string): any
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local Vector3 = load("sim/lib/vector3.luau")
local Engine = load("sim/lib/engine/init.luau")

local PLACE = host.getenv("TEST_PLACE") or "build/test_place.json"

local Game = { Vector3 = Vector3 }
Game.__index = Game
local Person = {}
Person.__index = Person

-- options: those of Engine.launch, plus `place` for another place file.
function Game.launch(options: any?): any
	local settings: any = {
		place = PLACE,
		studio = true,
		latency = 0.05,
		jitter = 0.005,
		loss = 0.02,
		seed = 1,
		assetLengths = { ["rbxassetid://9112766203"] = 80 }, -- the cheering crowd; we use a part of it
	}
	for key, value in options or {} do
		settings[key] = value
	end
	local session = Engine.launch(settings)
	return setmetatable({ session = session, server = session.server, people = {}, nextUserId = 100 }, Game)
end

-- options: those of session:addClient (friends, viewport, input, fps, latency, clockSkew, busy ...). The environment
-- variable BUSY makes every device a slow one, for example BUSY=0.0005 rosim tests/match.spec.luau.
function Game:join(name: string, options: any?): any
	self.nextUserId += 1
	local settings: any =
		{ name = name, userId = self.nextUserId, busy = tonumber(host.getenv("BUSY") or "") }
	for key, value in options or {} do
		settings[key] = value
	end
	local client = self.session:addClient(settings)
	local person =
		setmetatable({ game = self, client = client, name = name, userId = settings.userId }, Person)
	table.insert(self.people, person)
	return person
end

function Game:run(seconds: number)
	self.session:run(seconds)
end

-- Runs until the condition holds. Says whether it did within `timeout` seconds (default 30).
function Game:runUntil(condition: () -> boolean, timeout: number?): boolean
	return self.session:runUntil(condition, timeout or 30)
end

-- A module of the server, for example game:service("Match").
function Game:service(name: string): any
	return self.server:exec(function(env)
		return env.require(env.game:GetService("ServerScriptService").Server.Services[name])
	end)
end

-- An attribute of the match as the server has it.
function Game:state(name: string): any
	return self.server.game.ReplicatedStorage.Match:GetAttribute(name)
end

-- Runs until the match is in this phase and nobody looks at the loading screen any more.
function Game:reach(phase: string, timeout: number?): boolean
	return self:runUntil(function()
		if self:state("Phase") ~= phase then
			return false
		end
		for _, person in self.people do
			if person:arrives() then
				return false
			end
		end
		return true
	end, timeout)
end

-- What went wrong in the scripts so far, as readable lines. `allowed`: patterns of messages that are fine.
function Game:problems(allowed: { string }?): { string }
	local lines = {}
	for _, list in { self.session.errors, self.session.warnings } do
		for _, entry in list do
			local fine = false
			for _, pattern in allowed or {} do
				fine = fine or string.find(entry.message, pattern) ~= nil
			end
			if not fine then
				table.insert(lines, `[{string.format("%.2f", entry.time)} {entry.peer}] {entry.message}`)
			end
		end
	end
	return lines
end

function Game:finish(allowed: { string }?)
	local problems = self:problems(allowed)
	if #problems > 0 then
		error(
			`{#problems} problems in the log:\n{table.concat(problems, "\n", 1, math.min(#problems, 12))}`,
			2
		)
	end
end

-- People --------------------------------------------------------------------

-- A controller of this client, for example ana:controller("Holes").
function Person:controller(name: string): any
	return self.client:exec(function(env)
		local player = env.game:GetService("Players").LocalPlayer
		return env.require(player.PlayerScripts.Client.Controllers[name])
	end)
end

-- An attribute of the match as this client sees it.
function Person:state(name: string): any
	return self.client.game.ReplicatedStorage.Match:GetAttribute(name)
end

-- An attribute of the own record as this client sees it.
function Person:mine(name: string): any
	return if self:started() then self:controller("State").mine(name) else nil
end

-- Does something as this client: person:act(function(env) ... end)
function Person:act(callback: (any) -> ...any): ...any
	return self.client:exec(callback)
end

-- Whether the scripts of this client have arrived and started.
function Person:started(): boolean
	local scripts = self.client.player and self.client.player:FindFirstChild("PlayerScripts")
	return scripts ~= nil and scripts:FindFirstChild("Client") ~= nil
end

-- Whether this client still sees the loading screen.
function Person:arrives(): boolean
	local gui = self.client.player and self.client.player:FindFirstChild("PlayerGui")
	return not self.client.disconnected
		and (not self:started() or (gui ~= nil and gui:FindFirstChild("Loading") ~= nil))
end

function Person:hole(): any
	return if self:started() then self:controller("Holes").current else nil
end

-- The own ball as this client simulates it (a BallSim.Ball), nil without one.
function Person:ball(): any
	local hole = self:hole()
	local entry = hole and hole.sim.me and hole.sim.sim.entries[hole.sim.me]
	return entry and entry.ball
end

-- Where the own ball is in the window, for touchStart and other methods of the client.
function Person:ballAt(): (number, number)
	local x, y = self:controller("Camera").ballOnScreen()
	local whole = self.client:exec(function(env)
		return env.game:GetService("GuiService"):GetInsetArea(env.Enum.ScreenInsets.None)
	end)
	return x - whole.Min.X, y - whole.Min.Y
end

function Person:canShoot(): boolean
	return self:started() and self:controller("Holes").canShoot()
end

function Person:shoot(direction: Vector3, power: number): boolean
	local Holes = self:controller("Holes")
	return self.client:exec(function()
		return Holes.shoot(direction, power)
	end)
end

-- Launch speed needed to roll this far on level turf and still arrive with some speed, as a power from 0 to 1.
local ROLL, DRAG, MIN_SPEED, MAX_SPEED, CURVE = 7, 0.55, 2.5, 105, 1.4
local function powerFor(distance: number, arrive: number): number
	local low, high = arrive, MAX_SPEED
	for _ = 1, 24 do
		local speed = (low + high) / 2
		local function reach(v: number): number
			return v / DRAG - ROLL / DRAG ^ 2 * math.log(1 + DRAG * v / ROLL)
		end
		if reach(speed) - reach(arrive) < distance then
			low = speed
		else
			high = speed
		end
	end
	return math.clamp((high - MIN_SPEED) / (MAX_SPEED - MIN_SPEED), 0, 1) ^ (1 / CURVE)
end

-- Plays straight at the cup if the ball can be hit. `care` below 1 misses more often.
function Person:putt(care: number?): boolean
	if not self:canShoot() then
		return false
	end
	local hole, ball = self:hole(), self:ball()
	local way = (hole.data.cupPos - ball.pos) * Vector3.new(1, 0, 1)
	local skill = care or 1
	local angle = (1 - skill) * 0.3 * math.sin(hole.serial * 7.3 + self.userId * 1.7 + ball.shotTicks)
	local direction = way.Unit
	direction = Vector3.new(
		direction.X * math.cos(angle) - direction.Z * math.sin(angle),
		0,
		direction.X * math.sin(angle) + direction.Z * math.cos(angle)
	)
	return self:shoot(direction, powerFor(way.Magnitude, 9))
end

function Person:leave()
	local index = table.find(self.game.people, self)
	if index then
		table.remove(self.game.people, index)
	end
	self.game.session:removeClient(self.client)
end

return Game
