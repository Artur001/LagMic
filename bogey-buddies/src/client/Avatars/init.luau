--!strict
--[[
	The avatars as this player sees them: their heads follow the balls, they cheer when somebody holes out, and they do
	what their players ask for with a reaction (action `React`). Where they stand is decided by the server (Services/Gallery).

	Emotes run on the player's own avatar and Roblox shows them to everybody; the turning heads and clapping hands are
	made on every machine by itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balls = require(script.Parent.Controllers.Balls)
local Bubbles = require(script.Bubbles)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Emotes = require(script.Emotes)
local Fading = require(script.Fading)
local Frame = require(script.Parent.Frame)
local Holes = require(script.Parent.Controllers.Holes)
local Puppet = require(script.Puppet)
local Quality = require(script.Parent.Quality)
local Signs = require(script.Signs)
local State = require(script.Parent.Controllers.State)

local Avatars = {}

type Emote = { names: { string }, seconds: number }

local EMOTES: { [string]: Emote } = {
	confetti = { names = { "cheer" }, seconds = 3 },
	horn = { names = { "laugh", "cheer" }, seconds = 3 },
	wave = { names = { "wave" }, seconds = 3 },
	dance = { names = { "dance" }, seconds = 5 },
}
local DANCES = { "dance", "dance2", "dance3" }
local CHEER: Emote = { names = { "cheer" }, seconds = 2.5 }
local ACE_SECONDS = 5
local NEAR = 150 -- studs: further away nobody sees a head turn
local LOOK_AGAIN = 3 -- seconds until an avatar without joints is looked at once more
local LOOK_ABOVE = 2 -- from the feet to where the bubble starts, in halves of the body

-- The platform must not move like one man, so some clap (Puppet) while the others cheer (Emotes).
local dolls: { [Player]: Puppet.Doll } = {}
local bodies: { [Player]: Fading.Body } = {}
local turn = 0
local random = Random.new()

local records: { [number]: State.Record } = {} -- by number of the ball
local ids: { [number]: number } = {} -- the other way round, by UserId; practice opponents have none

local function isMe(record: State.Record): boolean
	return record:GetAttribute("UserId") == Players.LocalPlayer.UserId
end

local function know(record: State.Record)
	local id, userId = State.idOf(record), record:GetAttribute("UserId") :: number
	records[id] = record
	if userId ~= 0 then
		ids[userId] = id
	end
end

function Avatars.root(player: Player?): BasePart?
	local character = if player then player.Character else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Bodies ------------------------------------------------------------------------------------------------------------------

-- Accessories are many small shapes; their shadows cost a phone more than they show.
local function dress(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part:FindFirstAncestorOfClass("Accessory") then
			part.CastShadow = Quality.level >= 3
		end
	end
end

local function doll(player: Player): Puppet.Doll?
	local character = player.Character
	local known = dolls[player]
	if
		known
		and known.character == character
		and known.root:IsDescendantOf(workspace)
		and (known.neck or os.clock() - known.made < LOOK_AGAIN)
	then
		return known
	end
	dolls[player] = nil
	local root = Avatars.root(player)
	-- The head comes last, or a little later when the connection is slow.
	if not character or not root or not character:FindFirstChild("Head") then
		return nil
	end
	local new = Puppet.new(character, root)
	dolls[player] = new
	bodies[player] = Fading.new(character)
	dress(character)
	return new
end

-- Everybody follows the own ball, and whoever has finished looks at the ball we look at.
local function targetOf(player: Player, busiest: Vector3?): Vector3?
	local id = ids[player.UserId]
	local record = if id then records[id] else nil
	return if record and record:GetAttribute("Status") == "Playing"
		then Balls.position(id) or busiest
		else busiest
end

-- The ball that is worth looking at: the fastest one.
local function busiestBall(): Vector3?
	local best, speed = nil, -1
	for id in records do
		local at = Balls.position(id)
		if at then
			local own = vector.magnitude(Balls.velocity(id))
			if own > speed then
				best, speed = at, own
			end
		end
	end
	return best
end

local function podium(): boolean
	return State.get("Phase") == "Podium"
end

-- Two avatars per frame on a weak device, all of them on a strong one. Each step covers the time since its last one.
local lastStep: { [Player]: number } = {}
local everybody: { Player } = {}

local function update()
	local count = #everybody
	if count == 0 then
		return
	elseif podium() then
		Signs.step(os.clock())
	end
	local camera = workspace.CurrentCamera
	local eye = camera.CFrame.Position
	local now = os.clock()
	local busiest = if podium() then nil else busiestBall()
	for _ = 1, math.min(if Quality.level == 1 then 2 else 6, count) do
		turn = turn % count + 1
		local player = everybody[turn]
		local puppet = doll(player)
		if puppet and vector.magnitude(puppet.root.Position - eye) < NEAR then
			local dt = math.min(now - (lastStep[player] or now), 0.25)
			lastStep[player] = now
			Puppet.step(puppet, if podium() then nil else targetOf(player, busiest), dt)
			local body = bodies[player]
			if body then
				Fading.step(
					body,
					puppet.root.Position,
					eye,
					if podium() then nil else camera.Focus.Position,
					dt
				)
			end
		end
	end
end

-- Doing something -----------------------------------------------------------------------------------------------------------

local function perform(emote: Emote)
	local character = Players.LocalPlayer.Character
	if character then
		Emotes.play(character, emote.names, emote.seconds)
	end
end

local function bubblePlace(record: State.Record): () -> Vector3?
	local id = State.idOf(record)
	local userId = record:GetAttribute("UserId") :: number
	return function()
		local hole = Holes.current
		if not podium() then
			local at = Balls.position(id)
			if at then
				return at + Vector3.new(0, 1, 0)
			elseif hole and record:GetAttribute("Status") == "Holed" then
				-- The ball is in the cup, and that is where everybody looks.
				local aside = (id % 5 - 2) * 0.8
				return hole.origin + hole.data.cupPos + Vector3.new(aside, 1.5, 0)
			end
		end
		local root = Avatars.root(if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil)
		return if root then root.Position + Vector3.new(0, root.Size.Y / 2 * LOOK_ABOVE + 1, 0) else nil
	end
end

function Avatars.react(id: number, kind: string)
	local record = State.record(id)
	if not record then
		return
	end
	local colour = Colours.of(record:GetAttribute("Colour") :: number? or 1)
	Bubbles.show(id, kind, colour, bubblePlace(record))

	local player = Players:GetPlayerByUserId(record:GetAttribute("UserId") :: number)
	if player and (kind == "clap" or kind == "aww") then
		local puppet = doll(player)
		if puppet then
			Puppet.feel(puppet, kind :: any)
		end
	end
	local emote = EMOTES[kind]
	if player == Players.LocalPlayer then
		if kind == "dance" then
			perform({ names = { DANCES[random:NextInteger(1, #DANCES)], "dance" }, seconds = emote.seconds })
		elseif emote then
			perform(emote)
		end
	end
end

-- Somebody holed out: whoever stands on the platform is happy for them, one a little sooner than the other.
local function celebrate(record: State.Record)
	local ace = record:GetAttribute("Strokes") == 1
	if ace and isMe(record) then
		perform({ names = { "dance2", "dance" }, seconds = ACE_SECONDS })
		return
	end
	local id, serial = State.idOf(record), State.get("HoleSerial") or 0
	task.wait(random:NextNumber(0.1, 0.6))
	if podium() then
		return
	end
	for _, player in everybody do
		-- Hands are moved by every machine for itself, so all of them have to agree on who claps. The others cheer.
		local claps = (ids[player.UserId] or 0) ~= id and (player.UserId + id + serial) % 5 < 2
		if claps then
			local puppet = doll(player)
			if puppet then
				Puppet.feel(puppet, "clap")
			end
		elseif player == Players.LocalPlayer then
			perform(CHEER)
		end
	end
end

-- For the winners on the podium.
function Avatars.cheer(place: number)
	if place == 1 then
		perform({ names = { "dance", "cheer" }, seconds = 7 })
	else
		perform({ names = { "cheer" }, seconds = 4 })
	end
end

-- Everybody who does not stand on the podium claps for those who do.
function Avatars.applaud()
	for _, player in everybody do
		local id = ids[player.UserId]
		local record = if id then records[id] else nil
		local puppet = if record and (record:GetAttribute("Podium") or 0) == 0 then doll(player) else nil
		if puppet then
			Puppet.feel(puppet, "clap")
		end
	end
end

function Avatars.start()
	local function join(player: Player)
		table.insert(everybody, player)
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local index = table.find(everybody, player)
		if index then
			table.remove(everybody, index)
		end
		dolls[player], bodies[player] = nil, nil
		lastStep[player] = nil
	end)
	Quality.changed:connect(function()
		for _, puppet in dolls do
			dress(puppet.character)
		end
	end)
	State.racerChanged:connect(function(record, attribute)
		if attribute == "Status" and record:GetAttribute("Status") == "Holed" then
			celebrate(record)
		end
	end)
	State.racerAdded:connect(know)
	for _, record in State.records() do
		know(record)
	end
	State.racerRemoved:connect(function(record)
		local id = State.idOf(record)
		Bubbles.forget(id)
		records[id] = nil
		for userId, known in ids do
			if known == id then
				ids[userId] = nil
			end
		end
	end)
	State.told:connect(function(name: string, payload: any)
		if name == "React" then
			Avatars.react(payload.id, payload.kind)
		end
	end)
	State.watch("Phase", function(phase)
		if phase ~= "Podium" then
			Signs.clear()
		end
	end)
	Frame.on("Overlay", update)
end

return Avatars
