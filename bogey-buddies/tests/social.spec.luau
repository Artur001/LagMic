-- Friends, private rooms and trips between servers in the simulated engine. Run from the project root:
--   tools/test_place.sh && rosim tests/social.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local test, check, equal = T.test, T.check, T.equal
local Kit = load("tests/progress_kit.luau")
local request, act, toasted = Kit.request, Kit.act, Kit.toasted

-- Several servers of the same game that run side by side; whoever is teleported arrives on the other side.
local World = {}
World.__index = World

local function newWorld()
	return setmetatable({ games = {}, lost = {}, first = true }, World)
end

function World:server(options)
	local settings = { studio = false, jobId = `job{#self.games + 1}`, people = {} }
	for key, value in options or {} do
		settings[key] = value
	end
	-- As Roblox does it: the trip begins, then it turns out that there is no place.
	settings.teleport = settings.teleport
		or {
			initFailed = function(trip)
				local target = trip.route and self:destination(trip, nil)
				local full = target and #target.people >= target.server.game:GetService("Players").MaxPlayers
				return if full then "GameFull" else nil
			end,
		}
	local game = Kit.launch(settings, not self.first)
	self.first = false
	game.world = self
	game.trips = 0
	game.vip = settings.privateServerOwnerId ~= nil
	game.privateId = settings.privateServerId or ""
	table.insert(self.games, game)
	return game
end

-- Where a trip ends: the open server with that id, or the private one, which starts if it does not run.
function World:destination(trip, from)
	for _, game in self.games do
		if trip.route == "ServerInstanceId" and game.server.game.JobId == trip.target then
			return game
		elseif trip.route and trip.route ~= "ServerInstanceId" and game.privateId == trip.privateServerId then
			return game
		elseif not trip.route and game.privateId == "" and game ~= from then
			return game
		end
	end
	return if trip.privateServerId ~= "" then self:server({ privateServerId = trip.privateServerId }) else nil
end

function World:run(seconds)
	for _ = 1, math.ceil(seconds / 0.25) do
		for _, game in table.clone(self.games) do
			game:run(0.25)
			local trip = game.session.teleports[game.trips + 1]
			if trip and not trip.failed then
				local gone = true
				for _, client in game.session.clients do
					gone = gone and not table.find(trip.userIds, client.options.userId)
				end
				if gone then
					game.trips += 1
					local target = self:destination(trip, game)
					for _, userId in trip.userIds do
						local person = self:person(userId)
						local index = table.find(game.people, person)
						if index then
							table.remove(game.people, index)
						end
						if target then
							self:arrive(person, target, trip.joinData)
						end
					end
				end
			elseif trip then
				game.trips += 1
			end
		end
	end
end

function World:person(userId)
	return self.lost[userId]
end

function World:arrive(person, game, joinData)
	local options = table.clone(person.options)
	options.joinData = joinData
	options.followUserId = nil
	person.now = Kit.join(game, person.name, options)
	person.now.options = options
end

-- A person whose `now` is the client they play with at the moment.
function World:join(game, name, options)
	local person = { name = name }
	person.now = Kit.join(game, name, options)
	person.userId = person.now.userId
	person.options = table.clone(options or {})
	person.options.userId = person.userId
	self.lost[person.userId] = person
	return person
end

function World:finish(allowed)
	for _, game in self.games do
		game:finish(allowed)
	end
end

local function reads(person, text)
	return person.now.client:findText(text) ~= nil
end

local function hosted(person)
	return person.now.game:state("HostId")
end

-- Ana opens a room; returns the server it runs on.
local function openRoom(world, person, wish)
	local ok, problem = request(person.now, "CreateRoom", wish)
	equal(problem, nil, "why there is no room")
	check(ok, "no room")
	world:run(8)
	local game = person.now.game
	check(game.privateId ~= "", "still in the open game")
	check(string.match(game:state("RoomCode"), "^[2-9]+$") ~= nil, `code "{game:state("RoomCode")}"`)
	return game, game:state("RoomCode")
end

test("friends in a server know of each other, and say hello", function()
	local world = newWorld()
	local game = world:server()
	local ana = world:join(game, "Ana", { userId = 11, friends = { 12 } })
	local cleo = world:join(game, "Cleo", { userId = 13 })
	world:run(6)
	equal(ana.now:mine("FriendsHere"), 0, "nobody yet")
	local ben = world:join(game, "Ben", { userId = 12 })
	world:run(6)
	equal(ana.now:mine("FriendsHere"), 1, "Ana")
	equal(ben.now:mine("FriendsHere"), 1, "Ben")
	equal(cleo.now:mine("FriendsHere"), 0, "Cleo")
	check(toasted(ana.now, "Ben is here!"), "Ana was not told")
	check(toasted(ben.now, "You are playing with Ana!"), "Ben was not told")
	check(not toasted(cleo.now, "is here"), "strangers are not announced")

	local Friends, Racers = game:service("Friends"), game:service("Racers")
	local names = {}
	for _, racer in Friends.order(Racers.list) do
		if racer.player then
			table.insert(names, racer.name)
		end
	end
	equal(table.concat(names, " "), "Ana Ben Cleo", "friends stand together")

	local Social = ana.now:controller("Social")
	local list = ana.now:act(Social.friends)
	equal(#list, 1, "friends of Ana")
	equal(list[1].state, "here", "where Ben is")
	-- One of them alone cannot claim it.
	act(cleo.now, "Friend", ana.userId, true)
	act(cleo.now, "Friend", "nonsense", 5)
	act(cleo.now, "Friend", 0 / 0, true)
	world:run(1)
	equal(ana.now:mine("FriendsHere"), 1, "a claim")
	game.session:setFriends(ana.userId, cleo.userId, true)
	world:run(1)
	equal(ana.now:mine("FriendsHere"), 2, "a new friend")
	equal(#ana.now:act(Social.friends), 2, "on the list, too")
	game.session:setFriends(ana.userId, ben.userId, false)
	world:run(1)
	equal(ben.now:mine("FriendsHere"), 0, "friends no more")
	cleo.now:leave()
	world:run(2)
	equal(ana.now:mine("FriendsHere"), 0, "after Cleo left")
	equal(#ana.now:act(Social.friends), 0, "nobody left on the list")
	world:finish()
end)

test("no answer from Roblox about friends: the game goes on, and asks again", function()
	local world = newWorld()
	local game = world:server({ friends = { fail = true } })
	local ana = world:join(game, "Ana", { friends = { 102 } })
	local ben = world:join(game, "Ben", { userId = 102 })
	world:run(3)
	equal(ana.now:mine("FriendsHere"), 0, "unknown")
	equal(
		select(2, request(ana.now, "JoinFriend", 999)),
		"Roblox does not answer right now. Try again in a moment."
	)
	game.session.options.friends = {}
	world:run(12)
	equal(ana.now:mine("FriendsHere"), 1, "found out later")
	equal(ben.now:mine("FriendsHere"), 1, "both")
	world:finish()
end)

test("the friends list shows who plays elsewhere and who is online; invites and requests", function()
	local world = newWorld()
	local game = world:server({
		people = {
			[500] = { name = "Ola", friends = { 21 }, online = true, placeId = 1, jobId = "x" },
			[501] = { name = "Pia", friends = { 21 }, online = true },
			[502] = { name = "Quin", friends = { 21 } },
		},
	})
	local ana = world:join(game, "Ana", { userId = 21 })
	local ben = world:join(game, "Ben")
	world:run(4)
	local Social = ana.now:controller("Social")
	local list = ana.now:act(Social.friends)
	equal(#list, 2, "friends online")
	equal(`{list[1].name} {list[1].state}`, "Ola playing")
	equal(`{list[2].name} {list[2].state}`, "Pia online")
	check(ana.now:act(Social.canInvite), "may invite")

	local function invite(userId)
		ana.now:act(function(env)
			env.task.spawn(Social.invite, userId)
		end)
		world:run(1)
	end
	invite(501)
	equal(#game.session.invites, 1, "invite window")
	equal(game.session.invites[1].inviteUser, 501)
	equal(game.session.invites[1].launchData, "", "an open game needs no code")
	game.session.options.social = { canInvite = false }
	invite()
	equal(#game.session.invites, 1, "not allowed to invite")
	check(reads(ana, "Invites do not work here"), "says so")

	ana.now:act(function(env)
		env.task.spawn(Social.addFriend, env.game.Players:GetPlayerByUserId(ben.userId))
	end)
	world:run(0.5)
	equal(#game.session.friendRequests, 1, "friend request")

	-- The last good list stays when Roblox does not answer.
	game.session.options.friends = { fail = true }
	world:run(50)
	equal(#ana.now:act(Social.friends), 2, "list during an outage")
	world:run(12)
	equal(#ana.now:act(Social.friends), 2, "list during an outage")
	world:finish()
end)

test("joining a friend in another server", function()
	local world = newWorld()
	local here = world:server({
		people = {
			[32] = { name = "Ben", online = true, friends = { 31 }, placeId = 1, jobId = "job2" },
			[33] = { name = "Eve" },
		},
	})
	here.session.options.people[32].placeId = here.server.game.PlaceId
	local there = world:server()
	local ana = world:join(here, "Ana", { userId = 31, friends = { 32 } })
	world:join(there, "Ben", { userId = 32, friends = { 31 } })
	world:run(3)
	for _, wrong in { 0, -4, 1.5, 0 / 0, math.huge, "32", 31 } do
		equal(select(2, request(ana.now, "JoinFriend", wrong)), "Pick one of your friends.", tostring(wrong))
	end
	equal(request(ana.now, "JoinFriend"), false, "nobody")
	equal(
		select(2, request(ana.now, "JoinFriend", 33)),
		"You can only visit friends. Send a friend request first!"
	)
	equal(request(ana.now, "JoinFriend", 32), true, "joining Ben")
	world:run(1)
	check(toasted(ana.now, "") or ana.now.news.Trip, "news of the trip")
	world:run(8)
	equal(ana.now.game, there, "where Ana is")
	equal(ana.now:mine("FriendsHere"), 1, "together")
	equal(select(2, request(ana.now, "JoinFriend", 32)), "Ben is right here with you!")
	world:finish()
end)

test("a friend's game is full: wait, cancel, get in, or give up kindly", function()
	local world = newWorld()
	local here = world:server({ people = { [42] = { name = "Ben", online = true, jobId = "job2" } } })
	here.session.options.people[42].placeId = here.server.game.PlaceId
	local there = world:server()
	local ana = world:join(here, "Ana", { userId = 41, friends = { 42 }, viewport = { 851, 392 } })
	world:run(4)
	here.session.options.teleport = { initFailed = "GameFull" }
	local Social = ana.now:controller("Social")
	equal(request(ana.now, "JoinFriend", 42), true)
	world:run(4)
	local shot = host.getenv("SHOT")
	if shot then
		host.writeFile(shot, host.jsonEncode(ana.now.client:dumpGui()))
	end
	check(reads(ana, "Ben's game is full. We will try again when someone leaves."), "the question")
	check(Social.trip ~= nil, "waiting")
	for _, problem in ana.now.client:checkLayout() do
		-- The backdrop lies under everything, that is how it should be.
		check(string.find(problem.path, "Backdrop"), `{problem.kind} {problem.path}: {problem.message}`)
	end
	ana.now.client:tap("Cancel")
	world:run(1)
	check(not reads(ana, "is full"), "question closed")
	equal(Social.trip, nil, "not waiting any more")
	local asked = #here.session.teleports
	world:run(10)
	equal(#here.session.teleports, asked, "no more tries after cancelling")

	asked = #here.session.teleports
	equal(request(ana.now, "JoinFriend", 42), true)
	world:run(90)
	check(toasted(ana.now, "Ben's game is still full. Try again a little later!"), "gave up")
	local windows = #here.session.teleports - asked
	check(windows <= 3, `{windows} times Roblox's window "Teleport Failed"`)
	equal(ana.now.game, here, "still playing here")
	check(not reads(ana, "We will try again"), "question closed by itself")

	equal(request(ana.now, "JoinFriend", 42), true)
	world:run(4)
	ana.now.client:tap("Keep playing here")
	here.trips = #here.session.teleports
	here.session.options.teleport = {}
	world:run(30)
	equal(ana.now.game, there, "a place became free")
	world:finish()
end)

test("a full server says so: nobody travels there in vain, and off they go when a place is free", function()
	local world = newWorld()
	local here = world:server({ people = { [45] = { name = "Ben", online = true, jobId = "job2" } } })
	here.session.options.people[45].placeId = here.server.game.PlaceId
	local there = world:server({ maxPlayers = 2 })
	local cem = world:join(there, "Cem", { userId = 46 })
	world:join(there, "Dan", { userId = 47 })
	local ana = world:join(here, "Ana", { userId = 44, friends = { 45 } })
	world:run(6)
	equal(request(ana.now, "JoinFriend", 45), true)
	world:run(40)
	check(reads(ana, "Ben's game is full. We will try again when someone leaves."), "the question")
	equal(#here.session.teleports, 0, "trips that Roblox would have reported as failed")
	cem.now:leave()
	world:run(12)
	equal(ana.now.game, there, "a place became free")
	equal(#here.session.teleports, 1, "trips")

	-- The server went down without a word: its entry ends by itself.
	local eve = world:join(here, "Eve", { userId = 48, friends = { 45 } })
	world:run(4)
	table.remove(world.games, table.find(world.games, there))
	world:run(90)
	local listed = here.server:exec(function(env)
		return env.require(env.game:GetService("ServerScriptService").Server.Services.Rooms.Registry)
			.isFull("job2")
	end)
	check(not listed, "still in the list")
	equal(eve.now.game, here)
	world:finish()
end)

test("a full private room starts again: nobody reads that it is full", function()
	local world = newWorld()
	local full = world:server({ maxPlayers = 2, privateServerId = "room-1" })
	world:join(full, "Cem", { userId = 56 })
	world:join(full, "Dan", { userId = 57 })
	world:run(5)
	local function listed(game)
		return game.server:exec(function(env)
			return env.require(env.game:GetService("ServerScriptService").Server.Services.Rooms.Registry)
				.isFull("room-1")
		end)
	end
	local other = world:server()
	world:run(1)
	check(listed(other), "a full room is not in the list")
	-- The owner publishes an update: the server goes down, and the next guest starts a new one with the same id.
	table.remove(world.games, table.find(world.games, full))
	world:join(world:server({ privateServerId = "room-1" }), "Eve", { userId = 58 })
	world:run(12)
	check(not listed(other), "the empty room is still in the list of full ones")
	world:finish()
end)

test("teleports that fail: tried again, then a kind word, never stranded", function()
	local world = newWorld()
	local here = world:server({ people = { [52] = { name = "Ben", online = true, jobId = "job2" } } })
	here.session.options.people[52].placeId = here.server.game.PlaceId
	local ana = world:join(here, "Ana", { userId = 51, friends = { 52 } })
	world:run(3)
	for _, case in
		{
			{ teleport = { initFailed = "Unauthorized" }, says = "That game is private." },
			{ teleport = { initFailed = "GameEnded" }, says = "That game has just ended." },
			{ teleport = { initFailed = "Failure" }, says = "The trip did not work this time." },
		}
	do
		here.session.options.teleport = case.teleport
		equal(request(ana.now, "JoinFriend", 52), true)
		world:run(35)
		check(toasted(ana.now, case.says), case.says)
		equal(ana.now.game, here)
	end
	-- The call itself fails; only looking for the friend works.
	local tries = 0
	here.session.options.teleport = {
		fail = function(api)
			if string.find(api, "TeleportAsync") then
				tries += 1
				return tries < 3
			end
			return nil
		end,
	}
	world:server()
	equal(request(ana.now, "JoinFriend", 52), true)
	world:run(10)
	equal(tries, 3, "calls until it worked")
	check(ana.now.game ~= here, "Ana arrived")
	world:finish()
end)

test("a room from its creation to the last one leaving", function()
	local world = newWorld()
	local open = world:server({ people = { [64] = { name = "Dan", friends = { 62 } } } })
	local ana = world:join(open, "Ana", { userId = 61, friends = { 62 } })
	local ben = world:join(open, "Ben", { userId = 62, input = "Gamepad" })
	local cleo = world:join(open, "Cleo", { userId = 63 })
	world:run(6)
	equal(open:state("RoomCode"), "", "open game")
	equal(open:state("HostId"), 0, "open game")
	equal(select(2, request(ana.now, "House", { holes = 3 })), "Only the host of the room can do that.")

	local room, code = openRoom(world, ana, { course = "frost", mode = "Party" })
	equal(hosted(ana), ana.userId, "host")
	check(toasted(ana.now, `Your room is open! The code is {string.sub(code, 1, 3)} {string.sub(code, 4)}.`))
	check(not toasted(ana.now, "You are the host now"), "no news for the host")
	equal(room:state("HouseVoting"), false, "the host picks")
	equal(room:state("HouseStrokes"), "mode")

	-- The friend in the open game is asked, the stranger is not.
	check(reads(ben, "Ana is opening a private room. Do you want to come along?"), "Ben is asked")
	check(not reads(cleo, "private room"), "Cleo is not asked")
	ben.now.client:tap("Come along")
	world:run(8)
	equal(ben.now.game, room, "Ben came along")
	check(toasted(ana.now, "Ben is here!"), "hello")
	equal(room:state("HostId"), ana.userId, "Ana stays the host")

	-- By code, with the blanks people type.
	for _, wrong in { "", "12345", "abcdef", 482735, "1234567", string.rep("1", 5000) } do
		equal(select(2, request(cleo.now, "JoinRoom", wrong)), "A room code has 6 digits.")
	end
	equal(request(cleo.now, "JoinRoom", `{string.sub(code, 1, 3)} {string.sub(code, 4)}`), true)
	world:run(8)
	equal(cleo.now.game, room, "Cleo came by code")
	equal(select(2, request(cleo.now, "JoinRoom", code)), "You are in this room already!")

	-- A friend of a friend comes without the code, until the host closes the door.
	local dan = world:join(open, "Dan", { userId = 64, friends = { 62 } })
	world:run(3)
	open.session.options.people[62] = nil
	equal(request(ana.now, "House", { friends = false }), true)
	world:run(4)
	equal(select(2, request(dan.now, "JoinFriend", 62)), "Ben is in a private room. Ask for the code!")
	equal(request(ana.now, "House", { friends = true }), true)
	world:run(4)
	equal(request(dan.now, "JoinFriend", 62), true)
	world:run(8)
	equal(dan.now.game, room, "Dan followed Ben")

	-- The host leaves and comes back.
	ana.now:leave()
	world:run(2)
	equal(room:state("HostId"), ben.userId, "the next one in line")
	check(toasted(ben.now, "You are the host now."), "Ben knows")
	equal(request(ben.now, "House", { clock = 0 }), true, "Ben may change things")
	world:arrive(ana, open, nil)
	world:run(3)
	equal(request(ana.now, "JoinRoom", code), true)
	world:run(8)
	equal(room:state("HostId"), ana.userId, "Ana is back")
	check(toasted(ben.now, "Ana is the host again."), "Ben knows")
	equal(select(2, request(ben.now, "House", { clock = 1 })), "Only the host of the room can do that.")

	-- Back to an open game, everybody else goes home.
	equal(request(ben.now, "LeaveRoom"), true)
	world:run(8)
	equal(ben.now.game, open, "Ben is back in the open game")
	for _, person in { ana, cleo, dan } do
		person.now:leave()
	end
	world:run(10)

	-- The room stays reachable for a while and opens again with the same code and host.
	table.remove(world.games, table.find(world.games, room))
	equal(request(ben.now, "JoinRoom", code), true)
	world:run(8)
	local again = ben.now.game
	check(again ~= room and again.privateId == room.privateId, "the same room on a new server")
	equal(again:state("RoomCode"), code, "the same code")
	world:run(35)
	equal(again:state("HostId"), ben.userId, "Ben looks after it meanwhile")
	world:finish()
	room:finish()
end)

test("codes: wrong ones are limited, old ones expire, living ones do not", function()
	local world = newWorld()
	local open = world:server()
	local ana = world:join(open, "Ana", { userId = 71 })
	local eve = world:join(open, "Eve", { userId = 72 })
	world:run(3)
	local room, code = openRoom(world, ana)
	for guess = 1, 5 do
		equal(
			select(2, request(eve.now, "JoinRoom", `22334{guess + 1}`)),
			"No room has this code. Check the numbers with your friend."
		)
	end
	equal(
		select(2, request(eve.now, "JoinRoom", code)),
		"That was a lot of tries. Wait a minute, then try again."
	)
	world:run(61)

	-- Twenty-five minutes later the server has renewed the code, although the list was down for a while.
	room.session.options.memoryStore = { fail = true }
	world:run(20)
	room.session.options.memoryStore = {}
	for _, game in world.games do
		game.session.epoch += 25 * 60
	end
	room:run(301)
	for _, game in world.games do
		game.session.epoch += 25 * 60
	end
	equal(request(eve.now, "JoinRoom", code), true, "a living room")
	world:run(8)
	equal(eve.now.game, room, "Eve is in")
	ana.now:leave()
	eve.now:leave()
	world:run(3)
	eve = world:join(open, "Eve", { userId = 73 })
	open.session.epoch += 60 * 60
	world:run(2)
	equal(
		select(2, request(eve.now, "JoinRoom", code)),
		"No room has this code. Check the numbers with your friend."
	)
	world:finish()
end)

test("codes: many guesses in the same moment are many guesses", function()
	local world = newWorld()
	local open = world:server()
	local eve = world:join(open, "Eve", { userId = 74 })
	world:run(3)
	local answers = {}
	eve.now.client:exec(function(env)
		local remote = env.game:GetService("ReplicatedStorage").Remotes.Request
		for guess = 1, 30 do
			env.task.spawn(function()
				local _, problem = remote:InvokeServer("JoinRoom", tostring(222222 + guess))
				table.insert(answers, problem or "in")
			end)
		end
	end)
	world:run(5)
	local tried = 0
	for _, answer in answers do
		tried += if string.find(answer, "No room has this code") then 1 else 0
	end
	check(tried >= 1 and tried <= 5, `{tried} of {#answers} guesses were answered`)
	world:finish()
end)

test("whoever is sent away cannot stay by pressing cancel, or travelling somewhere else", function()
	local world = newWorld()
	local open = world:server({ people = { [84] = { name = "Cem", online = true, jobId = "job1" } } })
	open.session.options.people[84].placeId = open.server.game.PlaceId
	local ana = world:join(open, "Ana", { userId = 83 })
	local ben = world:join(open, "Ben", { userId = 85, friends = { 84 } })
	world:run(4)
	local room, code = openRoom(world, ana)
	equal(request(ben.now, "JoinRoom", code), true)
	world:run(8)
	equal(ben.now.game, room, "Ben is in the room")
	-- No open game has a place at the moment.
	room.session.options.teleport = { initFailed = "GameFull" }
	equal(request(ana.now, "Host", "Kick", ben.userId), true)
	for _ = 1, 40 do
		if ben.now.client.kickMessage then
			break
		end
		act(ben.now, "CancelTrip")
		ben.now.client:exec(function(env)
			env.task.spawn(function()
				env.game:GetService("ReplicatedStorage").Remotes.Request:InvokeServer("JoinFriend", 84)
			end)
		end)
		world:run(0.75)
	end
	check(string.find(ben.now.client.kickMessage or "", "closed for you"), "Ben is still in the room")
	check(#room.session.teleports <= 8, `{#room.session.teleports} teleports in half a minute`)
	equal(#room.server.game:GetService("Players"):GetPlayers(), 1, "only Ana is left")
	world:finish()
end)

test("pressing join again and again asks Roblox only now and then", function()
	local world = newWorld()
	local here = world:server({ people = { [87] = { name = "Ben", online = true, jobId = "job2" } } })
	here.session.options.people[87].placeId = here.server.game.PlaceId
	here.session.options.teleport = { initFailed = "Failure" }
	local ana = world:join(here, "Ana", { userId = 86, friends = { 87 } })
	world:run(3)
	local before = #here.session.teleports
	for _ = 1, 30 do
		ana.now.client:exec(function(env)
			env.task.spawn(function()
				env.game:GetService("ReplicatedStorage").Remotes.Request:InvokeServer("JoinFriend", 87)
			end)
		end)
		world:run(0.4)
	end
	local tries = #here.session.teleports - before
	check(tries >= 1 and tries <= 5, `{tries} teleports in twelve seconds`)
	world:finish()
end)

test("the host's settings and commands", function()
	local world = newWorld()
	local open = world:server()
	local ana = world:join(open, "Ana", { userId = 81, friends = { 82 } })
	local ben = world:join(open, "Ben", { userId = 82 })
	world:run(4)
	local room, code = openRoom(world, ana)
	equal(request(ben.now, "JoinRoom", code), true)
	world:run(8)
	local Match = room:service("Match")

	for _, wrong in { 5, "holes", {}, { holes = 7 }, { holes = 1e9, clock = -1 }, { house = true } } do
		equal(select(2, request(ana.now, "House", wrong)), "That setting does not exist.")
	end
	equal(
		request(
			ana.now,
			"House",
			{ holes = 3, clock = 2, strokes = 20, bumps = true, bots = true, voting = true }
		),
		true
	)
	world:run(0.5)
	equal(Match.house.holes, 3)
	equal(Match.house.strokeLimit, 20)
	equal(Match.house.collisions, true)
	equal(Match.house.voting, true)
	equal(ben.now:state("HouseClock"), 2, "guests see it")
	equal(request(ana.now, "House", { strokes = "mode", bumps = "mode", voting = false }), true)
	equal(Match.house.strokeLimit, nil)
	equal(Match.house.collisions, nil)

	equal(select(2, request(ben.now, "Host", "SkipHole")), "Only the host of the room can do that.")
	equal(select(2, request(ana.now, "Host", "Explode")), "Unknown command")
	equal(select(2, request(ana.now, "Host", { 1 })), "Unknown command")
	equal(select(2, request(ana.now, "Host", "Next", "moon", "Party")), "Pick a course and a mode.")
	equal(select(2, request(ana.now, "Host", "Next", "frost", {})), "Pick a course and a mode.")
	equal(room:state("HoleNumber"), 1)
	equal(request(ana.now, "Host", "SkipHole"), true)
	check(
		room:runUntil(function()
			return room:state("HoleNumber") == 2 and room:state("Phase") == "Play"
		end, 20),
		"next hole"
	)

	-- Chosen during the match: the results are still shown before it starts.
	equal(request(ana.now, "Host", "Next", "frost", "Party"), true)
	room:run(0.5)
	equal(ben.now:state("NextCourse"), "frost", "everybody sees what comes next")
	equal(request(ana.now, "Host", "EndMatch"), true)
	check(room:reach("Podium", 20), "podium")
	room:run(5)
	equal(room:state("Phase"), "Podium", "time for the results")
	check(
		room:runUntil(function()
			return room:state("Phase") == "Play" and room:state("Course") == "frost"
		end, 20),
		"frost"
	)
	equal(room:state("Mode"), "Party")
	equal(room:state("HoleCount"), 3, "short match")
	equal(room:state("NextCourse"), "", "nothing chosen yet")

	-- Chosen during the podium: at once.
	request(ana.now, "Host", "EndMatch")
	check(room:reach("Podium", 20), "podium")
	equal(select(2, request(ana.now, "Host", "EndMatch")), "This match is over already.")
	equal(select(2, request(ana.now, "Host", "SkipHole")), "The next hole is about to start.")
	equal(request(ana.now, "Host", "Next", "cove", "Classic"), true)
	check(
		room:runUntil(function()
			return room:state("Phase") == "Play" and room:state("Course") == "cove"
		end, 10),
		"cove"
	)

	-- With voting on, everybody may be faster than the choice of the host. Then it waits for the next podium, and does not cut
	-- that one short.
	equal(request(ana.now, "House", { voting = true }), true)
	equal(request(ana.now, "Host", "Next", "frost", "Classic"), true)
	request(ana.now, "Host", "EndMatch")
	check(room:reach("Podium", 20), "podium")
	room:run(2)
	act(ana.now, "Vote", 1)
	act(ben.now, "Vote", 1)
	local voted = room:state("Card1Course")
	check(
		room:runUntil(function()
			return room:state("Phase") == "Play"
		end, 10),
		"the next match"
	)
	equal(room:state("Course"), voted, "what everybody wanted")
	room:run(7)
	equal(room:state("NextCourse"), "frost", "still chosen")
	request(ana.now, "Host", "EndMatch")
	check(room:reach("Podium", 20), "podium")
	room:run(5)
	equal(room:state("Phase"), "Podium", "time for the results")
	check(
		room:runUntil(function()
			return room:state("Phase") == "Play"
		end, 20),
		"the next match"
	)
	equal(room:state("Course"), "frost", "the choice of the host")
	equal(room:state("NextCourse"), "", "used up")

	-- Sent away: to an open game, and the code does not help.
	equal(request(ana.now, "Host", "Kick", ana.userId), false, "not oneself")
	equal(request(ana.now, "Host", "Kick", "Ben"), false)
	equal(request(ana.now, "Host", "Kick", ben.userId), true)
	world:run(8)
	equal(ben.now.game, open, "Ben is in the open game")
	-- Whoever comes back all the same is put out, and reads why.
	equal(request(ben.now, "JoinRoom", code), true)
	world:run(20)
	equal(#room.server.game:GetService("Players"):GetPlayers(), 1, "only Ana is in the room")
	check(string.find(ben.now.client.kickMessage or "", "closed for you"), "a kind reason")

	-- The next room of the same host begins with the same settings and the course they want.
	ana.now:leave()
	world:arrive(ana, open, nil)
	world:run(4)
	table.remove(world.games, table.find(world.games, room))
	local second = openRoom(world, ana)
	check(second ~= room, "another room")
	equal(second:state("HouseHoles"), 3, "remembered")
	equal(second:state("HoleCount"), 3, "from the first match on")
	world:finish()
	room:finish()
end)

test("an invite with a code leads into the room, and never in circles", function()
	local world = newWorld()
	local open = world:server()
	local ana = world:join(open, "Ana", { userId = 91 })
	world:run(3)
	local room, code = openRoom(world, ana)
	local Social = ana.now:controller("Social")
	ana.now:act(function(env)
		env.task.spawn(Social.invite)
	end)
	world:run(1)
	local launchData = room.session.invites[1].launchData
	equal(launchData, `room={code}`)

	local ben = world:join(
		open,
		"Ben",
		{ userId = 92, joinData = { LaunchData = launchData, ReferredByPlayerId = 91 } }
	)
	world:run(15)
	equal(ben.now.game, room, "Ben took the invite")
	check(toasted(ben.now, "Ana"), "and is told who is there")
	-- Roblox may repeat the launch data after a teleport.
	equal(request(ben.now, "LeaveRoom"), true)
	world:run(3)
	ben.now.client.options.joinData.LaunchData = launchData
	world:run(20)
	equal(ben.now.game, open, "Ben stays out")

	local cleo = world:join(open, "Cleo", { joinData = { LaunchData = "room=234567" } })
	world:join(open, "Dan", { joinData = { LaunchData = "room=<b>;DROP" } })
	world:run(6)
	check(toasted(cleo.now, "That room is closed now. Have fun here!"), "an old invite")
	equal(cleo.now.game, open)
	world:finish()
end)

test("an invite that ends in the wrong server catches up with the friend", function()
	local world = newWorld()
	local here = world:server({
		people = { [96] = { name = "Ben", online = true, jobId = "job2" }, [97] = { name = "Eve" } },
	})
	here.session.options.people[96].placeId = here.server.game.PlaceId
	local there = world:server()
	world:join(there, "Ben", { userId = 96, friends = { 95 } })
	local ana =
		world:join(here, "Ana", { userId = 95, friends = { 96 }, joinData = { ReferredByPlayerId = 96 } })
	local dan = world:join(here, "Dan", { userId = 98, followUserId = 97 })
	world:run(14)
	equal(ana.now.game, there, "Ana is with Ben")
	equal(dan.now.game, here, "a stranger is not followed")
	check(not toasted(dan.now, "friend"), "and that is not worth a word")
	world:finish()
end)

test("the list of rooms is down", function()
	local world = newWorld()
	local open = world:server({ memoryStore = { fail = true } })
	local ana = world:join(open, "Ana")
	world:run(3)
	local NO_ANSWER = "The rooms do not answer right now. Try again in a moment."
	equal(select(2, request(ana.now, "CreateRoom")), NO_ANSWER)
	equal(select(2, request(ana.now, "JoinRoom", "234567")), NO_ANSWER)
	-- A private server without a code still has a host, and gets its code later.
	local vip =
		world:server({ privateServerId = "vip1", privateServerOwnerId = 103, memoryStore = { fail = true } })
	local ben = world:join(vip, "Ben", { userId = 104 })
	world:run(3)
	equal(vip:state("HostId"), 103, "the owner may still be on the way")
	world:run(32)
	equal(vip:state("HostId"), 104, "Ben is here, the owner is not")
	equal(vip:state("RoomCode"), "")
	vip.session.options.memoryStore = {}
	open.session.options.memoryStore = {}
	world:run(40)
	check(vip:state("RoomCode") ~= "", "code")
	equal(request(ana.now, "JoinRoom", vip:state("RoomCode")), true)
	world:run(6)
	equal(ana.now.game, vip, "into a player's own private server")
	world:join(vip, "Owner", { userId = 103 })
	world:run(3)
	equal(vip:state("HostId"), 103, "the owner is the host")
	check(toasted(ben.now, "Owner is the host again."))
	world:finish()
end)

test("in Studio everything says that it needs the published game", function()
	local world = newWorld()
	local game = world:server({ studio = true })
	local ana = world:join(game, "Ana", { friends = { 5 } })
	world:run(3)
	local STUDIO = "This works in the published game, not in Studio."
	equal(select(2, request(ana.now, "CreateRoom")), STUDIO)
	equal(select(2, request(ana.now, "JoinRoom", "234567")), STUDIO)
	equal(select(2, request(ana.now, "JoinFriend", 5)), STUDIO)
	equal(select(2, request(ana.now, "LeaveRoom")), STUDIO)
	world:finish()

	-- The owner can still try out the menus of a room.
	world = newWorld()
	game = world:server({ studio = true })
	game.server.game.Workspace:SetAttribute("PrivateRoom", true)
	ana = world:join(game, "Ana")
	world:run(4)
	equal(game:state("HostId"), ana.userId, "host")
	equal(#game:state("RoomCode"), 6, "code")
	equal(request(ana.now, "House", { holes = 3 }), true)
	world:finish()
end)

T.finish()
