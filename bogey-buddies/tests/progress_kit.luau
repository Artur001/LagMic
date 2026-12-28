-- What tests/data.spec.luau and tests/progress.spec.luau share: a game with empty data stores that remembers what the
-- server told everybody, and ways to look at and change saved profiles.
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Game = load("sim/lib/game.luau")
local check = T.check

local Kit = { Vector3 = Game.Vector3 }

local STORE = "Players_v1"

-- person.news[name] is a list of the payloads the server sent to this person.
local function listen(game)
	game.news = {}
	local Channel = game:service("Channel")
	local tell = Channel.tell
	Channel.tell = function(player, name, payload)
		local news = game.news[player.UserId] or {}
		game.news[player.UserId] = news
		news[name] = news[name] or {}
		table.insert(news[name], payload)
		tell(player, name, payload)
	end
	return game
end

-- `keep`: the data stores still hold what an earlier game saved.
function Kit.launch(options, keep)
	local game = Game.launch(options)
	if not keep then
		game.session:clearCloud()
	end
	return listen(game)
end

function Kit.join(game, name, options)
	local person = game:join(name, options)
	person.news = {}
	game.news[person.userId] = person.news
	game:run(0.1)
	return person
end

function Kit.last(person, name)
	local list = person.news[name]
	return list and list[#list]
end

function Kit.toasted(person, text)
	for _, toast in person.news.Toast or {} do
		if string.find(toast.text, text, 1, true) then
			return true
		end
	end
	return false
end

function Kit.request(person, ...)
	local arguments = table.pack(...)
	local answer
	person.game:runUntil(function()
		return person:started()
	end, 5)
	person.client:exec(function(env)
		env.task.spawn(function()
			local remote = env.game:GetService("ReplicatedStorage").Remotes.Request
			answer = table.pack(remote:InvokeServer(table.unpack(arguments, 1, arguments.n)))
		end)
	end)
	check(
		person.game:runUntil(function()
			return answer ~= nil
		end, 20),
		`no answer to {arguments[1]}`
	)
	return answer[1], answer[2]
end

function Kit.act(person, ...)
	local arguments = table.pack(...)
	person.game:runUntil(function()
		return person:started()
	end, 5)
	person.client:exec(function(env)
		env.game
			:GetService("ReplicatedStorage").Remotes.Action
			:FireServer(table.unpack(arguments, 1, arguments.n))
	end)
end

function Kit.profileOf(person)
	local player = person.game.server.game.Players:GetPlayerByUserId(person.userId)
	return player and person.game:service("Data").get(player), player
end

function Kit.change(person, edit)
	local _, player = Kit.profileOf(person)
	person.game.server:exec(function()
		person.game:service("Data").change(player, edit)
	end)
end

function Kit.loaded(person)
	local _, player = Kit.profileOf(person)
	return player ~= nil and person.game:service("Data").isLoaded(player)
end

function Kit.waitLoaded(person, seconds)
	check(
		person.game:runUntil(function()
			return Kit.loaded(person)
		end, seconds or 5),
		`{person.name}'s profile did not load`
	)
end

-- Reads or writes the data store itself.
function Kit.stored(game, userId, value)
	local result
	game.server:exec(function(env)
		env.task.spawn(function()
			local store = env.game:GetService("DataStoreService"):GetDataStore(STORE)
			if value then
				store:SetAsync(`Player_{userId}`, value)
			end
			result = store:GetAsync(`Player_{userId}`) or false
		end)
	end)
	game:runUntil(function()
		return result ~= nil
	end, 10)
	return result and result.Data
end

function Kit.shutDown(game)
	local open = 0
	game.server:exec(function(env)
		for _, callback in game.server.closeCallbacks or {} do
			open += 1
			env.task.spawn(function()
				callback()
				open -= 1
			end)
		end
	end)
	return game:runUntil(function()
		return open == 0
	end, 30)
end

return Kit
