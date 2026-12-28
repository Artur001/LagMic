--!strict
--[[
	Saved progress and the shop.

	Nobody waits for a data store: a player starts with a fresh profile at once. Everything that changes it is remembered
	and done again on the saved profile when that arrives, so coins from the first hole are not lost, however late it is.
	A profile belongs to one server at a time (Vendor/ProfileStore); if another server takes it, this one goes on with a
	copy that is not saved and asks for it again a while later.

		Data.get(player)                       the profile. Read it, but change it only like this:
		Data.change(player, function(profile) profile.stats.holes += 1 end)

	The function given to `change` may run a second time on another profile, so it must do nothing but change it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local Channel = require(script.Parent.Channel)
local Clean = require(script.Clean)
local Config = require(Shared.Config)
local Profile = require(Shared.Profile)
local ProfileStore = require(script.Parent.Parent.Vendor.ProfileStore)
local Racers = require(script.Parent.Racers)
local Rules = require(Shared.Rules)
local Signal = require(Shared.Signal)

type Profile = Profile.Profile
type Edit = (Profile) -> ()

type Entry = {
	player: Player,
	profile: Profile,
	session: any?, -- of ProfileStore, nil while the saved profile is not here
	early: { Edit }, -- what happened in the meantime
	changed: boolean, -- the client has to hear about it
	shown: boolean, -- the client has got a profile already
	late: boolean, -- was told that loading takes long
	gone: boolean,
	worn: { [string]: any }, -- what the racer's record says already
}

local Data = {
	loaded = Signal.new(), -- (player, profile): the saved profile is here
}

local PATIENCE = 12 -- seconds of loading before the player hears about it
local RETRY = 5 -- after another server insisted on the profile
local REJOIN_RETRY = 0.5
local LOST_RETRY = 60 -- after another server took the profile
local LOADING = "Your progress is still loading. Try again in a moment."

local entries: { [Player]: Entry } = {}
local store: any = nil

local function toast(player: Player, text: string, icon: string, tone: string)
	Channel.tell(player, "Toast", { text = text, icon = icon, tone = tone })
end

-- What everybody can see of a profile.
local function dress(entry: Entry)
	local racer = Racers.of(entry.player)
	if racer then
		local look: { [string]: any } = table.clone(entry.profile.equipped)
		look.Level = Rules.level(entry.profile.xp)
		look.Help = entry.profile.settings.help
		for name, value in look do
			if entry.worn[name] ~= value then
				entry.worn[name] = value
				Racers.set(racer, name, value)
			end
		end
	end
end

-- At most once per frame, however much happens in it.
local function show()
	for player, entry in entries do
		if entry.changed then
			entry.changed = false
			dress(entry)
			-- The client keeps its own idea of the settings until it hears from us, so wait for the real ones.
			if entry.session or entry.late or entry.shown then
				entry.shown = true
				Channel.tell(player, "Profile", entry.profile)
			end
		end
	end
end

function Data.get(player: Player): Profile?
	local entry = entries[player]
	return if entry then entry.profile else nil
end

-- Whether this is the saved profile, not the stand-in.
function Data.isLoaded(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.session ~= nil
end

-- Whether saving is possible at all in this place. False in Studio without access to the data stores.
function Data.saves(): boolean
	return ProfileStore.DataStoreState == "Access"
end

function Data.change(player: Player, edit: Edit)
	local entry = entries[player]
	if entry then
		edit(entry.profile)
		entry.changed = true
		if not entry.session then
			table.insert(entry.early, edit)
		end
	end
end

-- Coins that were earned also count as experience.
function Data.earn(player: Player, coins: number)
	Data.change(player, function(profile)
		profile.coins += coins
		profile.xp += coins
	end)
end

-- Loading ---------------------------------------------------------------------------------------------------------

local load: (Entry) -> ()

-- Another server has the profile now.
local function lose(entry: Entry)
	entry.session = nil
	entry.profile = Clean.profile(entry.profile)
	entry.early = {}
	task.delay(LOST_RETRY, load, entry)
end

local function accept(entry: Entry, session: any)
	local player = entry.player
	local profile = Clean.profile(session.Data)
	profile.visits += 1
	for _, edit in entry.early do
		edit(profile)
	end
	session.Data = profile
	session:AddUserId(player.UserId)
	session.OnSessionEnd:Connect(function()
		if entry.session == session and not entry.gone and not ProfileStore.IsClosing then
			lose(entry)
		end
	end)
	entry.profile = profile
	entry.session = session
	entry.early = {}
	entry.changed = true

	if not Data.saves() then
		toast(player, "Just for fun: progress is not saved in this game.", "info", "info")
	elseif entry.late then
		entry.late = false
		toast(player, "Your progress is back!", "check", "good")
	end
	Data.loaded:fire(player, profile)
end

function load(entry: Entry)
	local player = entry.player
	task.delay(PATIENCE, function()
		if not entry.gone and not entry.session and not entry.late then
			entry.late = true
			entry.changed = true
			toast(player, "Your progress is a bit slow today. Just play, it will catch up.", "clock", "info")
		end
	end)
	while not entry.gone and not ProfileStore.IsClosing do
		-- Tries again by itself as long as the data stores fail.
		local ok, session = pcall(function()
			return store:StartSessionAsync(`Player_{player.UserId}`, {
				Cancel = function()
					return entry.gone
				end,
			})
		end)
		if not ok and string.find(tostring(session), "already loaded", 1, true) then
			-- They were here a moment ago, and that profile is still being saved.
			task.wait(REJOIN_RETRY)
			continue
		elseif not ok then
			warn(`[Data] loading the profile of {player.UserId} failed: {session}`)
		elseif session and entry.gone then
			session:EndSession()
		elseif session then
			accept(entry, session)
			return
		end
		task.wait(RETRY)
	end
end

-- Shop ------------------------------------------------------------------------------------------------------------

local function buy(player: Player, key: unknown): (boolean, any)
	local entry = entries[player]
	local thing = if type(key) == "string" then Catalog.byKey(key) else nil
	if not entry or not thing then
		return false, "This is not for sale"
	elseif not entry.session then
		return false, LOADING
	end
	local profile = entry.profile
	if not Catalog.owned(thing, profile) then
		if thing.price == 0 then
			return false, if thing.unlock then thing.unlock.text else "This is not for sale"
		elseif Rules.level(profile.xp) < thing.level then
			return false, `You can get this at level {thing.level}`
		elseif profile.coins < thing.price then
			return false, `You need {thing.price - profile.coins} more coins`
		end
	end
	Data.change(player, function(mine)
		if not Catalog.owned(thing, mine) then
			mine.coins -= thing.price
			mine.owned[thing.key] = true
		end
		mine.equipped[thing.kind] = thing.id
	end)
	return true, nil
end

local function equip(player: Player, kind: unknown, id: unknown): (boolean, any)
	local entry = entries[player]
	if not entry or type(kind) ~= "string" or not table.find(Catalog.KINDS :: { string }, kind) then
		return false, "This does not exist"
	elseif not entry.session then
		return false, LOADING
	elseif Clean.equipped(entry.profile, kind, id) ~= id then
		return false, "You do not have this yet"
	end
	Data.change(player, function(mine)
		mine.equipped[kind] = id :: string
	end)
	return true, nil
end

local function changeSettings(player: Player, wishes: unknown)
	if type(wishes) ~= "table" then
		return
	end
	local valid: { [string]: any } = {}
	for name, value in wishes :: { [any]: any } do
		valid[name] = Clean.setting(name, value)
	end
	if next(valid) then
		Data.change(player, function(profile)
			for name, value in valid do
				(profile.settings :: any)[name] = value
			end
		end)
	end
end

function Data.init()
	Racers.added:connect(function(racer: Racers.Racer)
		local player = racer.player
		if player then
			local entry: Entry = {
				player = player,
				profile = Profile.new(),
				session = nil,
				early = {},
				changed = false,
				shown = false,
				late = false,
				gone = false,
				worn = {},
			}
			entries[player] = entry
			store = store or ProfileStore.New(Config.DATA_STORE, Profile.new() :: any)
			load(entry)
		end
	end)
	Racers.removed:connect(function(racer: Racers.Racer)
		local entry = racer.player and entries[racer.player]
		if entry then
			entry.gone = true
			entries[entry.player] = nil
			if entry.session then
				entry.session:EndSession()
			end
		end
	end)
	Channel.onRequest("Buy", buy)
	Channel.onRequest("Equip", equip)
	Channel.onAction("Settings", changeSettings)
	RunService.Heartbeat:Connect(show)
end

return Data
