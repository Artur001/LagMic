--!strict
-- RunService: the frame events, functions bound to the render step, and "where am I running" questions.

return function(engine, Instances, options)
	local RunService = {}
	local fail = engine.fail

	function RunService.fire(peer, name, ...)
		Instances.fire(peer.services.RunService, name, ...)
	end

	-- Bound functions run in order of priority, right before the PreRender handlers.
	function RunService.beforeRender(peer, dt)
		for _, step in table.clone(peer.renderSteps) do
			if not step.removed then
				engine.spawn(peer, step.callback, dt)
			end
		end
		RunService.fire(peer, "PreRender", dt)
		RunService.fire(peer, "RenderStepped", dt)
	end

	local function clientOnly(what)
		return function(peer)
			if peer.isServer then
				fail(`{what} can only be used from local scripts`)
			end
		end
	end
	engine.connected("RunService", {
		RenderStepped = clientOnly("RenderStepped event"),
		PreRender = clientOnly("PreRender event"),
	})

	engine.methods("RunService", {
		IsServer = function(peer)
			return peer.isServer
		end,
		IsClient = function(peer)
			return not peer.isServer
		end,
		IsStudio = function()
			return options.studio ~= false
		end,
		IsRunning = function()
			return true
		end,
		IsRunMode = function()
			return options.studio ~= false
		end,
		IsResimulating = function()
			return false
		end,
		BindToRenderStep = function(peer, _, name, priority, callback)
			if peer.isServer then
				fail("RunService:BindToRenderStep can only be called from a local script")
			end
			local steps = peer.renderSteps
			for _, step in steps do
				if step.name == name then
					engine.warn(
						peer,
						`RunService:BindToRenderStep was called with the name "{name}" twice without UnbindFromRenderStep`
					)
				end
			end
			local position = #steps + 1
			while position > 1 and steps[position - 1].priority > priority do
				position -= 1
			end
			table.insert(steps, position, { name = name, priority = priority, callback = callback })
		end,
		UnbindFromRenderStep = function(peer, _, name)
			for index = #peer.renderSteps, 1, -1 do
				if peer.renderSteps[index].name == name then
					peer.renderSteps[index].removed = true
					table.remove(peer.renderSteps, index)
				end
			end
		end,
	})

	return RunService
end
