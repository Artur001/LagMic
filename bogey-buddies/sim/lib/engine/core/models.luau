--!strict
-- Models: pivots, bounding boxes and scaling (PVInstance and Model).

return function(engine, Instances, parts)
	local Models = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local CFrame = engine.datatypes.CFrame

	local function isPart(raw)
		return raw.class.ancestors.BasePart ~= nil
	end

	-- ------------------------------------------------------------ bounding boxes

	-- Half the extent of a rotated box along the axes of the frame it is given in.
	local function halfExtent(cframe, size)
		local _, _, _, a, b, c, d, e, f, g, h, i = cframe:GetComponents()
		local x, y, z = size.x / 2, size.y / 2, size.z / 2
		return vector.create(
			math.abs(a) * x + math.abs(b) * y + math.abs(c) * z,
			math.abs(d) * x + math.abs(e) * y + math.abs(f) * z,
			math.abs(g) * x + math.abs(h) * y + math.abs(i) * z
		)
	end

	-- The box around all parts below `raw`, aligned to the rotation of `basis`: its CFrame and size.
	local function boundingBox(raw, basis)
		local rotation = basis.Rotation
		local low, high = nil, nil
		for _, item in Instances.descendants(raw) do
			if isPart(item) and item.className ~= "Terrain" then
				local cframe = rotation:ToObjectSpace(item.props.CFrame)
				local half = halfExtent(cframe, item.props.Size)
				local center = cframe.Position
				low = if low then vector.min(low, center - half) else center - half
				high = if high then vector.max(high, center + half) else center + half
			end
		end
		if not low or not high then
			return basis, vector.zero
		end
		return rotation * CFrame.new((low + high) / 2), high - low
	end
	Models.boundingBox = boundingBox

	-- ------------------------------------------------------------ pivots

	local function primaryPart(raw)
		local part = raw.props.PrimaryPart
		if part and part:IsDescendantOf(raw.instance) then
			return part[RAW]
		end
		return nil
	end

	local function pivotOf(raw)
		if isPart(raw) then
			return raw.props.CFrame * raw.props.PivotOffset
		end
		local primary = primaryPart(raw)
		if primary then
			return pivotOf(primary)
		end
		-- a new model has its pivot in the middle until it is set for the first time
		return rawget(raw.props, "WorldPivot") or CFrame.new(boundingBox(raw, CFrame.identity).Position)
	end
	Models.pivotOf = pivotOf

	local function setWorldPivot(raw, value)
		raw.props.WorldPivot = value
		raw.view.WorldPivot = value
		Instances.changed(raw, "WorldPivot", true)
	end

	-- What moves together with a model, and where it sits relative to the pivot. Kept between calls, so that a model
	-- that is moved every frame neither drifts apart nor gets collected again every time.
	local function rigidContent(raw, pivot)
		local rigid = raw.rigid
		if not rigid or rigid.treeVersion ~= raw.peer.treeVersion then
			rigid = { treeVersion = raw.peer.treeVersion, parts = {}, offsets = {}, placed = {}, models = {} }
			for _, item in Instances.descendants(raw) do
				if isPart(item) then
					table.insert(rigid.parts, item)
				elseif item.className == "Model" then
					table.insert(rigid.models, item)
				end
			end
			raw.rigid = rigid
		end
		local samePivot = rigid.pivot == pivot
		local fromPivot = nil
		for index, item in rigid.parts do
			local current = item.props.CFrame
			if not samePivot or rigid.placed[index] ~= current then
				fromPivot = fromPivot or pivot:Inverse()
				rigid.offsets[index] = fromPivot * current
			end
		end
		return rigid
	end

	local function pivotTo(raw, target)
		if isPart(raw) then
			parts.move(raw, target * raw.props.PivotOffset:Inverse(), true)
			return
		end
		local pivot = pivotOf(raw)
		local rigid = rigidContent(raw, pivot)
		local placed = rigid.placed
		for index, offset in rigid.offsets do
			placed[index] = target * offset
		end
		parts.moveAll(rigid.parts, placed)
		for _, model in rigid.models do
			local own = rawget(model.props, "WorldPivot")
			if own then
				setWorldPivot(model, target * (pivot:Inverse() * own))
			end
		end
		if not primaryPart(raw) then
			setWorldPivot(raw, target)
		end
		rigid.pivot = pivotOf(raw)
	end
	Models.pivotTo = pivotTo

	engine.methods("PVInstance", {
		GetPivot = function(_, self)
			return pivotOf(self[RAW])
		end,
		PivotTo = function(_, self, target)
			pivotTo(self[RAW], target)
		end,
	})

	engine.getters("Model", {
		PrimaryPart = function(_, self)
			local primary = primaryPart(self[RAW])
			return if primary then primary.instance else nil
		end,
		WorldPivot = function(_, self)
			local raw = self[RAW]
			return rawget(raw.props, "WorldPivot") or pivotOf(raw)
		end,
	})

	-- ------------------------------------------------------------ scaling

	local function scalePosition(raw, name, factor)
		local value = raw.props[name]
		engine.setInternal(raw.instance, name, value.Rotation + value.Position * factor)
	end

	local function scaleBy(raw, factor)
		local pivot = pivotOf(raw)
		local function fromPivot(cframe)
			local relative = pivot:ToObjectSpace(cframe)
			return pivot * (relative.Rotation + relative.Position * factor)
		end
		local joints = {}
		local items = Instances.descendants(raw)
		-- joints would pull parts around while they are being resized
		for _, item in items do
			if item.active then
				item.active = false
				table.insert(joints, item)
			end
		end
		for _, item in items do
			local ancestors = item.class.ancestors
			if ancestors.BasePart then
				engine.setInternal(item.instance, "Size", item.props.Size * factor)
				parts.move(item, fromPivot(item.props.CFrame), false)
				scalePosition(item, "PivotOffset", factor)
			elseif ancestors.Attachment then
				scalePosition(item, "CFrame", factor)
			elseif ancestors.JointInstance then
				scalePosition(item, "C0", factor)
				scalePosition(item, "C1", factor)
			elseif item.className == "Model" then
				if rawget(item.props, "WorldPivot") then
					setWorldPivot(item, fromPivot(item.props.WorldPivot))
				end
			elseif
				ancestors.FileMesh
				and not (item.className == "SpecialMesh" and item.props.MeshType.Name ~= "FileMesh")
			then
				engine.setInternal(item.instance, "Scale", item.props.Scale * factor)
				engine.setInternal(item.instance, "Offset", item.props.Offset * factor)
			elseif ancestors.Light then
				engine.setInternal(item.instance, "Range", item.props.Range * factor)
			end
		end
		for _, joint in joints do
			joint.active = true
			if joint.className == "WeldConstraint" then
				joint.relative = joint.part0.props.CFrame:ToObjectSpace(joint.part1.props.CFrame)
			end
		end
	end

	-- ------------------------------------------------------------ methods of models

	local function box(raw)
		return boundingBox(raw, pivotOf(raw))
	end

	local function boxSize(raw)
		local _, size = box(raw)
		return size
	end

	engine.methods("Model", {
		GetBoundingBox = function(_, self)
			return box(self[RAW])
		end,
		GetExtentsSize = function(_, self)
			return boxSize(self[RAW])
		end,
		GetScale = function(_, self)
			return self[RAW].scale or 1
		end,
		ScaleTo = function(_, self, scale)
			if not (scale > 0) then
				fail("Scale must be greater than 0")
			end
			local raw = self[RAW]
			local factor = scale / (raw.scale or 1)
			raw.scale = scale
			if factor ~= 1 then
				scaleBy(raw, factor)
			end
		end,
		-- the real engine also moves the model up until nothing is in the way
		MoveTo = function(_, self, position)
			local raw = self[RAW]
			pivotTo(raw, CFrame.new(position))
		end,
		TranslateBy = function(_, self, delta)
			local raw = self[RAW]
			pivotTo(raw, pivotOf(raw) + delta)
		end,
		BreakJoints = function(_, self)
			for _, item in Instances.descendants(self[RAW]) do
				if item.class.ancestors.JointInstance then
					Instances.destroy(item)
				end
			end
		end,
		MakeJoints = function() end,
		AddPersistentPlayer = function() end,
		RemovePersistentPlayer = function() end,
		GetPersistentPlayers = function()
			return {}
		end,
	})

	return Models
end
