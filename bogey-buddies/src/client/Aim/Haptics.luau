--!strict
--[[
	Tiny ticks and thumps in the hand, on phones and gamepads that can do it. Where they cannot, nothing happens.
]]

local Haptics = {}

local effects: { [string]: HapticEffect } = {}

local function play(name: string, kind: Enum.HapticEffectType)
	local effect = effects[name]
	if not effect then
		effect = Instance.new("HapticEffect")
		effect.Name = name
		effect.Type = kind
		effect.Parent = workspace
		effects[name] = effect
	end
	effect:Play()
end

-- One notch of power.
function Haptics.tick()
	play("AimTick", Enum.HapticEffectType.UIHover)
end

-- The aim was taken back.
function Haptics.cancel()
	play("AimCancel", Enum.HapticEffectType.UIClick)
end

function Haptics.hit()
	play("Hit", Enum.HapticEffectType.GameplayCollision)
end

return Haptics
