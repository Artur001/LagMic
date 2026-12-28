--!strict
--[[
	The order of work within a frame. Everything that runs every frame registers here, so that
	nothing shows last frame's state: input first, then the balls move, then the world and the
	camera follow, then labels on the screen.
]]

local RunService = game:GetService("RunService")

export type Step = "Input" | "Simulate" | "World" | "Balls" | "Camera" | "Overlay"

local PRIORITY: { [Step]: number } = {
	Input = Enum.RenderPriority.Input.Value + 10,
	Simulate = Enum.RenderPriority.Input.Value + 20,
	World = Enum.RenderPriority.Input.Value + 30,
	Balls = Enum.RenderPriority.Input.Value + 40,
	Camera = Enum.RenderPriority.Camera.Value,
	Overlay = Enum.RenderPriority.Last.Value,
}

local Frame = {}

local names = 0

-- Calls the function every frame at that point. Returns a function that ends it.
function Frame.on(step: Step, callback: (dt: number) -> ()): () -> ()
	names += 1
	local name = `{step}{names}`
	RunService:BindToRenderStep(name, PRIORITY[step], callback)
	return function()
		RunService:UnbindFromRenderStep(name)
	end
end

return Frame
