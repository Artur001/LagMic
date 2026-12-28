--!strict
--[[
	Switches Roblox's own walking controls on and off. The avatars stand still beside the hole while people putt and walk
	around in the clubhouse, so the default player scripts stay in the place.
]]

local GuiService = game:GetService("GuiService")

local Walking = {}

local allowed = true

-- The switch of the player scripts that run on the Input Action System (Workspace.PlayerScriptsUseInputActionSystem).
local function controls(): any
	local ok, module = pcall(require :: any, "@rbx/PlayerModule")
	return if ok and type(module) == "table" then (module :: any).ControlModule else nil
end

function Walking.allow(allow: boolean)
	if allow == allowed then
		return
	end
	allowed = allow
	GuiService.TouchControlsEnabled = allow
	local module = controls()
	if module then
		module.Enabled = allow
	end
end

return Walking
