--!strict
--[[
	A cloth patch (Services/Rewards/Patches): the embroidered picture of a course, or of the party ball for "friends". Shows
	nothing before the pictures were uploaded; lists say the same in words.
]]

local Art = require(script.Parent.Parent.Art)
local Kit = require(script.Parent.Kit)

export type Patch = {
	gui: ImageLabel,
	set: (earned: boolean) -> (), -- the place of a missing one is a piece of paper with a faint print
}

local function patch(id: string, size: number, props: Kit.Props?): Patch
	local gui = Kit.make("ImageLabel", {
		Name = `Patch_{id}`,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		ScaleType = Enum.ScaleType.Fit,
	}, { Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	for name, value in props or {} do
		(gui :: any)[name] = value
	end
	task.spawn(function()
		local image = Art.get():image(if id == "friends" then "emblem_clubhouse" else `emblem_{id}`)
		if image then
			gui.Image = image
		end
	end)
	return {
		gui = gui,
		set = function(earned: boolean)
			gui.BackgroundColor3 = Kit.theme.paper
			gui.BackgroundTransparency = if earned then 1 else 0.1
			gui.ImageTransparency = if earned then 0 else 0.75
		end,
	}
end

return patch
