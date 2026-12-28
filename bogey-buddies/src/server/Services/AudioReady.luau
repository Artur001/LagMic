--!strict
--[[
	Finds our own sound files and puts them where every client looks for them: ReplicatedStorage.OwnAudio.

	The owner uploads the files of audio/out once and inserts them into the place (docs/SETUP.md, step 5). Studio then leaves them
	somewhere in the world, named like the files, perhaps with ".ogg" or a number at the end. Ids written into
	Shared/Config count more than what is found. Without either the clients play sounds from Roblox's library.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)

local AudioReady = {}

-- File name to the id from Config ("" = none).
local function files(): { [string]: string }
	local list: { [string]: string } = {
		sfx_main = Config.OWN_SOUNDS.main,
		sfx_loops = Config.OWN_SOUNDS.loops,
		ambience = Config.OWN_SOUNDS.ambience,
	}
	for name, id in Config.OWN_MUSIC :: { [string]: string } do
		list[`music_{name}`] = id
	end
	return list
end

-- "Audio/sfx_main.ogg", "SFX main (2)" and "sfx_main1" are all sfx_main.
local function fileName(name: string): string
	local short = string.lower(string.match(name, "[^/\\]+$") or name)
	short = string.gsub(short, "%.%a[%a%d]+", "")
	short = string.gsub(short, "[%s%-]+", "_")
	return (string.gsub(short, "[_%d%(%)]+$", ""))
end

-- An id as people write it: with or without the address in front.
local function contentId(text: any): string?
	local digits = string.match(tostring(text), "(%d+)%s*$")
	return if digits then `rbxassetid://{digits}` else nil
end

local function idOf(instance: Instance): string
	if instance:IsA("Sound") then
		return instance.SoundId
	elseif instance:IsA("AudioPlayer") then
		return instance.Asset
	end
	return ""
end

-- What the owner reads in Studio's Output.
local function report(wanted: { [string]: string }, folder: Folder): string
	local count, missing = 0, {}
	for name in wanted do
		if folder:FindFirstChild(name) then
			count += 1
		else
			table.insert(missing, name)
		end
	end
	if count == 0 then
		return "Audio: none of our own sound files are in the place, the game plays Roblox's (docs/SETUP.md explains the import)"
	end
	local text = `Audio: {count} of our {count + #missing} sound and music files are in the place`
	if #missing > 0 then
		table.sort(missing)
		text ..= `, missing: {table.concat(missing, ", ")}`
	end
	return text
end

function AudioReady.init()
	local wanted = files()
	local folder = Instance.new("Folder")
	folder.Name = "OwnAudio"

	local function keep(name: string, id: string)
		if folder:FindFirstChild(name) then
			return
		end
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = id
		sound.Parent = folder
	end

	for name, text in wanted do
		if text ~= "" then
			local id = contentId(text)
			if id then
				keep(name, id)
			else
				warn(
					`Audio: "{text}" in Shared/Config is not an asset id, {name} is looked for in the place instead`
				)
			end
		end
	end
	for _, container in { workspace, SoundService, ServerStorage, ReplicatedStorage } :: { Instance } do
		for _, instance in container:GetDescendants() do
			if instance:IsA("Sound") or instance:IsA("AudioPlayer") then
				local name, id = fileName(instance.Name), idOf(instance)
				if wanted[name] and id ~= "" then
					keep(name, id)
					instance:Destroy()
				end
			end
		end
	end
	folder.Parent = ReplicatedStorage
	print(report(wanted, folder))
end

return AudioReady
