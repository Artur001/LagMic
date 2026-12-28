--!strict
--[[
	The heart of the menu: everybody one could play with, nearest first. One list for all: friends who play somewhere else
	(join them), people in this game (add them), friends who are online (invite them).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent.Parent.Controllers
local Colours = require(ReplicatedStorage.Shared.Colours)
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.Parent.Kit)
local Parts = require(script.Parent.Parts)
local Racer = require(script.Parent.Parent.Racer)
local Social = require(Controllers.Social)
local State = require(Controllers.State)
local ask = require(script.Parent.Ask)

local theme = Kit.theme

type Deed = "join" | "add" | "invite"
type Person = {
	userId: number,
	name: string,
	player: Player?,
	friend: boolean,
	where: string,
	deed: Deed?,
}
type Row = {
	gui: Frame,
	avatar: Kit.Avatar,
	name: TextLabel,
	mark: Kit.Icon,
	where: TextLabel,
	button: Kit.Button,
	person: Person?,
}

type View = {
	gui: Frame,
	active: boolean, -- the player is looking at it
	bonus: TextLabel,
	trip: Frame,
	tripText: TextLabel,
	list: Kit.List,
	empty: Frame,
	arrange: () -> (),
}

local DEEDS: { [Deed]: { text: string, icon: string, kind: any } } = {
	join = { text = "Join", icon = "play", kind = "good" },
	add = { text = "Friend", icon = "add_friend", kind = "plain" },
	invite = { text = "Invite", icon = "invite", kind = "main" },
}

local me = Players.LocalPlayer
local view: View? = nil
local busy: { [number]: boolean } = {} -- by user id: rows are used again for other people while a request is on its way

local function colourOf(userId: number): Color3
	for _, record in State.records() do
		if record:GetAttribute("UserId") == userId then
			return Racer.colour(record)
		end
	end
	return Colours.of(userId % 12 + 1)
end

local function people(): { Person }
	local list: { Person } = {}
	local listed: { [number]: boolean } = {}
	local function add(person: Person)
		if not listed[person.userId] then
			listed[person.userId] = true
			table.insert(list, person)
		end
	end
	local friends = Social.friends()
	for _, friend in friends do
		if friend.state == "playing" then
			add({
				userId = friend.userId,
				name = friend.name,
				friend = true,
				where = "Plays in another game",
				deed = "join",
			})
		end
	end
	for _, friend in friends do
		if friend.state == "here" then
			add({
				userId = friend.userId,
				name = friend.name,
				player = friend.player,
				friend = true,
				where = "Plays here with you",
			})
		end
	end
	local others = Players:GetPlayers()
	table.sort(others, function(a, b)
		return string.lower(a.DisplayName) < string.lower(b.DisplayName)
	end)
	for _, player in others do
		if player ~= me then
			add({
				userId = player.UserId,
				name = player.DisplayName,
				player = player,
				friend = false,
				where = "Plays here with you",
				deed = "add",
			})
		end
	end
	for _, friend in friends do
		if friend.state == "online" then
			add({
				userId = friend.userId,
				name = friend.name,
				friend = true,
				where = "Is online",
				deed = "invite",
			})
		end
	end
	return list
end

local function act(person: Person)
	if busy[person.userId] then
		return
	end
	busy[person.userId] = true
	if person.deed == "join" then
		ask("JoinFriend", person.userId)
	elseif person.deed == "invite" then
		Social.invite(person.userId)
	elseif person.player then
		Social.addFriend(person.player)
	end
	busy[person.userId] = nil
	if view then
		view.list.refresh()
	end
end

local function newRow(): Row
	local avatar = Kit.avatar(nil, 40, { Position = UDim2.fromOffset(8, 7) })
	local name = Kit.text("strong", "", {
		Name = "Name",
		AutoLocalize = false,
		TextSize = 17,
		Position = UDim2.fromOffset(60, 6),
		Size = UDim2.new(1, -188, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local mark = Kit.icon(
		"friends",
		{ size = 16, colour = theme.muted, cut = theme.shade },
		{ Position = UDim2.fromOffset(60, 29) }
	)
	local where = Kit.text("body", "", {
		Name = "Where",
		TextSize = 14,
		TextColor3 = theme.muted,
		Position = UDim2.fromOffset(81, 26),
		Size = UDim2.new(1, -209, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local row: Row
	local button = Kit.button({
		text = "Join",
		icon = "play",
		size = "small",
		onClick = function()
			if row.person then
				act(row.person)
			end
		end,
		props = {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 5),
			Size = UDim2.fromOffset(112, 46),
		},
	})
	row = {
		gui = Kit.card({ Name = "Person" }, { avatar.gui, name, mark.gui, where, button.gui }),
		avatar = avatar,
		name = name,
		mark = mark,
		where = where,
		button = button,
		person = nil,
	} :: any
	return row
end

local function fillRow(row: Row, person: Person)
	row.person = person
	row.avatar.set({ userId = person.userId, name = person.name, colour = colourOf(person.userId) })
	row.name.Text = person.name
	row.where.Text = person.where
	row.mark.set(if person.friend then "friends" else "flag")
	local deed = person.deed
	row.button.gui.Visible = deed ~= nil
	if deed then
		local look = DEEDS[deed]
		row.button.setText(look.text)
		row.button.setIcon(look.icon)
		row.button.setKind(look.kind)
		row.button.gui.Name = deed
	end
	row.button.setBusy(busy[person.userId] == true)
end

local function bonusText(): string
	local each = math.round(Config.FRIEND_BONUS * 100)
	local here = State.mine("FriendsHere") or 0
	if here > 0 then
		local now = math.round(math.min(here * Config.FRIEND_BONUS, Config.FRIEND_BONUS_LIMIT) * 100)
		return if here == 1
			then `+{now} % coins, because a friend is playing with you!`
			else `+{now} % coins, because {here} friends are playing with you!`
	end
	return `+{each} % coins for every friend in your match`
end

local function refresh()
	local current = view
	if not current or not current.active then
		return
	end
	current.bonus.Text = bonusText()
	current.tripText.Text = Social.trip or ""
	current.trip.Visible = Social.trip ~= nil
	current.arrange()
	local list = people()
	current.list.set(list)
	current.empty.Visible = #list == 0
	Parts.keepSelection(current.gui)
end

local Friends = {}

function Friends.new(parent: Frame, host: Parts.Host): Parts.Page
	local gui = Parts.page("Friends", parent)
	local top = if host.narrow then 62 else 76
	Kit.button({
		text = "Invite friends",
		icon = "invite",
		kind = "main",
		size = if host.narrow then "normal" else "large",
		onClick = function()
			Social.invite()
		end,
		props = {
			Name = "InviteFriends",
			Size = UDim2.new(0.52, -4, 0, top - 8),
			Parent = gui,
		},
	})
	local bonus = Kit.text("strong", bonusText(), {
		Name = "Words",
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -52, 1, 0),
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.card({
		Name = "Bonus",
		Position = UDim2.fromScale(0.52, 0) + UDim2.fromOffset(4, 0),
		Size = UDim2.new(0.48, -4, 0, top - 8),
		Parent = gui,
	}, {
		Kit.icon("coin", { size = 28, cut = theme.shade }, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}).gui,
		bonus,
	})

	local tripText = Kit.text("strong", "", {
		Name = "Words",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -130, 1, 0),
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local trip = Kit.card({
		Name = "Trip",
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 0, 56),
		Visible = false,
		Parent = gui,
	}, { tripText })
	Kit.button({
		text = "Cancel",
		size = "small",
		onClick = Social.cancelTrip,
		props = {
			Name = "CancelTrip",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 5),
			Size = UDim2.fromOffset(104, 46),
			Parent = trip,
		},
	})

	local list: Kit.List = (Kit.list :: any)({
		rowHeight = 56,
		gap = 6,
		create = newRow,
		fill = fillRow,
		props = { Name = "People", Parent = gui },
	})
	local empty =
		Parts.notice("friends", "Nobody else is here yet. Invite a friend, it is twice the fun together!", {
			Name = "Empty",
			Position = UDim2.fromOffset(0, top),
			Size = UDim2.new(1, 0, 1, -top),
			Visible = false,
			Parent = gui,
		})
	local function arrange()
		local from = if trip.Visible then top + 62 else top
		list.gui.Position = UDim2.fromOffset(0, from)
		list.gui.Size = UDim2.new(1, 0, 1, -from)
	end
	arrange()
	local mine: View = {
		gui = gui,
		active = false,
		bonus = bonus,
		trip = trip,
		tripText = tripText,
		list = list,
		empty = empty,
		arrange = arrange,
	}
	view = mine
	return {
		gui = gui,
		show = function()
			mine.active = true
			refresh()
		end,
		hide = function()
			mine.active = false
		end,
	}
end

Social.changed:connect(refresh)
State.racerAdded:connect(refresh)
State.racerRemoved:connect(refresh)
State.racerChanged:connect(function(_, attribute: string)
	if attribute == "FriendsHere" or attribute == "Colour" then
		refresh()
	end
end)
Players.PlayerAdded:Connect(refresh)
Players.PlayerRemoving:Connect(function()
	task.defer(refresh) -- the one who leaves is still in the list now
end)

return Friends
