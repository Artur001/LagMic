--!strict
--[[
	What the server says about the match, ready to use: the attributes of ReplicatedStorage.Match and
	of the racers' records (docs/ARCHITECTURE.md lists them all).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

local match: any = ReplicatedStorage:WaitForChild("Match")
local records: any = match:WaitForChild("Racers")

export type Record = Configuration

local State = {
	racerAdded = Signal.new(), -- (record)
	racerRemoved = Signal.new(), -- (record)
	racerChanged = Signal.new(), -- (record, attribute)
	told = Signal.new(), -- (name, payload): messages of the server's Channel.tell
}

-- An attribute of the match, for example State.get("Phase").
function State.get(name: string): any
	return match:GetAttribute(name)
end

-- Calls the function now and whenever the attribute changes.
function State.watch(name: string, callback: (value: any) -> ())
	match:GetAttributeChangedSignal(name):Connect(function()
		callback(match:GetAttribute(name))
	end)
	task.spawn(callback, match:GetAttribute(name))
end

function State.now(): number
	return workspace:GetServerTimeNow()
end

-- Seconds until the phase ends, nil when there is no clock.
function State.timeLeft(): number?
	local ends = State.get("PhaseEnds") or 0
	return if ends > 0 then math.max(ends - State.now(), 0) else nil
end

function State.records(): { Record }
	return records:GetChildren()
end

function State.record(id: number): Record?
	return records:FindFirstChild(tostring(id))
end

function State.idOf(record: Record): number
	return tonumber(record.Name) :: number
end

function State.me(): Record?
	for _, record in records:GetChildren() do
		if record:GetAttribute("UserId") == Players.LocalPlayer.UserId then
			return record
		end
	end
	return nil
end

function State.myId(): number?
	local record = State.me()
	return if record then State.idOf(record) else nil
end

-- An attribute of the own record.
function State.mine(name: string): any
	local record = State.me()
	return if record then record:GetAttribute(name) else nil
end

-- Nobody else is here: restart and skip are allowed.
function State.alone(): boolean
	return #Players:GetPlayers() == 1
end

function State.act(name: string, ...: any)
	Remotes.Action:FireServer(name, ...)
end

-- Asks the server for something. Returns true and the answer, or false and the reason.
function State.request(name: string, ...: any): (boolean, any)
	local ok, done, result = pcall(Remotes.Request.InvokeServer, Remotes.Request, name, ...)
	if not ok then
		return false, "No connection"
	end
	return done, result
end

local function track(record: Record)
	record.AttributeChanged:Connect(function(attribute)
		State.racerChanged:fire(record, attribute)
	end)
	State.racerAdded:fire(record)
end

function State.start()
	records.ChildAdded:Connect(track)
	records.ChildRemoved:Connect(function(record)
		State.racerRemoved:fire(record)
	end)
	for _, record in records:GetChildren() do
		track(record)
	end
	Remotes.Notify.OnClientEvent:Connect(function(name: string, payload: any)
		State.told:fire(name, payload)
	end)
end

return State
