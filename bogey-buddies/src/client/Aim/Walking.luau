--!strict
--[[
	Switches Roblox's own walking controls on and off. The avatars stand still beside the hole while people putt and walk
	around in the clubhouse, so the default player scripts stay in the place.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local Walking = {}

local told: boolean? = nil -- what the player scripts were told last
local silent: { InputContext } = {} -- their keys that we switched off

-- The player scripts that run on the Input Action System (Workspace.PlayerScriptsUseInputActionSystem) have a switch,
-- the older ones have functions. If Roblox changes them once more, avatars can walk during play, nothing worse.
local function tell(allow: boolean): boolean
	return pcall(function()
		(require :: any)("@rbx/PlayerModule").ControlModule.Enabled = allow
	end) or pcall(function()
		local scripts = (Players.LocalPlayer :: Player):FindFirstChild("PlayerScripts") :: Instance
		local controls = (require :: any)(scripts:FindFirstChild("PlayerModule")):GetControls()
		if allow then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

-- Space, W, A, S, D, the sticks and buttons of a gamepad and the mouse wheel belong to the ball while nobody walks. After
-- that switch Roblox's input actions still listen to them, and it is not documented whether a key that an action listens
-- to reaches our scripts as unused. So they stop listening.
local function silence()
	local player = Players.LocalPlayer :: Player
	local scripts = player:FindFirstChild("PlayerScripts")
	for _, home in { StarterPlayer :: Instance, player, if scripts then scripts else player } do
		for _, place in { home, home:FindFirstChild("PlayerModule") or home } do
			local contexts = place:FindFirstChild("InputContexts")
			for _, context in if contexts then contexts:GetChildren() else {} do
				if context:IsA("InputContext") and context.Enabled then
					context.Enabled = false
					table.insert(silent, context)
				end
			end
		end
	end
end

-- May be called again and again: the player scripts sometimes load after ours.
function Walking.allow(allow: boolean)
	if GuiService.TouchControlsEnabled ~= allow then
		GuiService.TouchControlsEnabled = allow
	end
	if told ~= allow and tell(allow) then
		told = allow
	end
	if not allow then
		silence()
		return
	end
	for _, context in silent do
		context.Enabled = true
	end
	table.clear(silent)
end

return Walking
