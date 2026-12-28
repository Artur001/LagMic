--!strict
--[[
	Switches Roblox's own walking controls on and off. The avatars stand still beside the hole while people putt and walk
	around in the clubhouse, so the default player scripts stay in the place.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Walking = {}

local allowed = true

-- The player scripts that run on the Input Action System (Workspace.PlayerScriptsUseInputActionSystem) have a switch,
-- the older ones have functions. If Roblox changes them once more, avatars can walk during play, nothing worse.
local function switch(allow: boolean)
	local ok = pcall(function()
		(require :: any)("@rbx/PlayerModule").ControlModule.Enabled = allow
	end)
	if ok then
		return
	end
	pcall(function()
		local scripts = (Players.LocalPlayer :: Player):FindFirstChild("PlayerScripts") :: Instance
		local controls = (require :: any)(scripts:FindFirstChild("PlayerModule")):GetControls()
		if allow then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

function Walking.allow(allow: boolean)
	if allow == allowed then
		return
	end
	allowed = allow
	GuiService.TouchControlsEnabled = allow
	switch(allow)
end

return Walking
