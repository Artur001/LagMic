--!strict
-- Player:GetMouse(), the old way to ask for the mouse. On touch clients it is where the last finger was.

return function(engine, Screens, Devices)
	local datatypes, NormalId = engine.datatypes, engine.Enum.NormalId
	local rawOf, setInternal = engine.raw, engine.setInternal
	local Mouse = {}

	local RAY_LENGTH = 10000
	local mice: { [any]: any } = {}
	engine.onPeerRemoved(function(peer)
		mice[peer] = nil
	end)

	-- Where the mouse points: origin and unit direction.
	local function ray(peer)
		local state = Devices.of(peer)
		return peer.workspace.CurrentCamera:ViewportPointToRay(state.x, state.y)
	end

	local function cast(peer, self)
		local filter = {}
		for _, ignored in { peer.player.Character or false, rawOf(self).props.TargetFilter or false } do
			if ignored then
				table.insert(filter, ignored)
			end
		end
		local params = datatypes.RaycastParams.new()
		params.FilterDescendantsInstances = filter
		params.FilterType = engine.Enum.RaycastFilterType.Exclude
		local line = ray(peer)
		return line, peer.workspace:Raycast(line.Origin, line.Direction * RAY_LENGTH, params)
	end

	engine.getters("Mouse", {
		X = function(peer)
			local insetX = Screens.inset(peer)
			return Devices.of(peer).x - insetX
		end,
		Y = function(peer)
			local _, insetY = Screens.inset(peer)
			return Devices.of(peer).y - insetY
		end,
		ViewSizeX = function(peer)
			return (Screens.size(peer))
		end,
		ViewSizeY = function(peer)
			return (select(2, Screens.size(peer)))
		end,
		UnitRay = function(peer)
			local line = ray(peer)
			return datatypes.Ray.new(line.Origin, line.Direction)
		end,
		Origin = function(peer)
			local line = ray(peer)
			return datatypes.CFrame.lookAt(line.Origin, line.Origin + line.Direction)
		end,
		Target = function(peer, self)
			local _, hit = cast(peer, self)
			return if hit then hit.Instance else nil
		end,
		TargetSurface = function(peer, self)
			local _, hit = cast(peer, self)
			local normal = if hit then hit.Instance.CFrame:VectorToObjectSpace(hit.Normal) else vector.zero
			local best, bestDot = NormalId.Right, -math.huge
			for _, side in NormalId:GetEnumItems() do
				local dot = vector.dot(datatypes.Vector3.fromNormalId(side), normal)
				if dot > bestDot then
					best, bestDot = side, dot
				end
			end
			return best
		end,
		Hit = function(peer, self)
			local line, hit = cast(peer, self)
			local point = if hit then hit.Position else line.Origin + line.Direction * RAY_LENGTH
			return datatypes.CFrame.lookAt(point, point + line.Direction)
		end,
	})

	engine.methods("Player", {
		GetMouse = function(peer, self)
			if self ~= peer.player then
				engine.fail("GetMouse can only be called on the LocalPlayer")
			end
			if not mice[peer] then
				mice[peer] = engine.new(peer, "PlayerMouse")
				setInternal(mice[peer], "Icon", "")
			end
			return mice[peer]
		end,
	})

	-- Tells the mouse object, if a script ever asked for one. Clicks on the interface do not reach it.
	function Mouse.fire(peer, event: string, processed: boolean)
		if mice[peer] and not processed then
			engine.fire(mice[peer], event)
		end
	end

	return Mouse
end
