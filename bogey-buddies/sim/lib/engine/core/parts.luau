--!strict
--[[
	Parts, joints and attachments. CFrame is what is stored; Position, Orientation and Rotation are views of it.

	There is no physics: parts stay where they are put. Joints (Weld, Motor6D, WeldConstraint...) are rigid links, so moving
	one part by its CFrame moves everything joined to it, and setting only Position re-forms the joints, as documented.
	Only the part that was moved is sent to the clients; their own joints do the rest.
]]

return function(engine, Instances, Space)
	local Parts = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local datatypes = engine.datatypes
	local CFrame = datatypes.CFrame
	local Color3 = datatypes.Color3
	local changed = Instances.changed
	local identity = CFrame.identity

	-- ------------------------------------------------------------ CFrame of one part

	local function orientationOf(cframe)
		local x, y, z = cframe:ToOrientation()
		return vector.create(math.deg(x), math.deg(y), math.deg(z))
	end

	-- quiet: moved together with a model or a joined part, so Position and Orientation report no change.
	local function storeCFrame(raw, value, replicate, quiet)
		local props, view = raw.props, raw.view
		local old = props.CFrame
		if old == value then
			return
		end
		props.CFrame = value
		view.CFrame = value
		view.Position = nil
		view.Orientation = nil
		view.Rotation = nil
		Space.moved(raw)
		changed(raw, "CFrame", replicate)
		if not quiet and (raw.propertySignals or (raw.events and raw.events.Changed)) then
			if old.Position ~= value.Position then
				changed(raw, "Position", false)
			end
			if old.Rotation ~= value.Rotation then
				changed(raw, "Orientation", false)
				changed(raw, "Rotation", false)
			end
		end
		if raw.isCharacterRoot then
			engine.characters.rootMoved(raw, value)
		end
	end

	-- ------------------------------------------------------------ joints
	-- part.joints[joint] exists for every joint that names the part; joint.active when it holds two parts of the world.

	local moveStamp = 0

	-- Where Part1 sits, seen from Part0.
	local function relation(joint)
		local relative = joint.relative
		if not relative then
			local props = joint.props
			relative = props.C0 * (props.Transform or identity) * props.C1:Inverse()
			joint.relative = relative
		end
		return relative
	end

	local function moveJoined(raw, stamp)
		raw.moveStamp = stamp
		local cframe = raw.props.CFrame
		for joint in raw.joints do
			if joint.active then
				local isFirst = joint.part0 == raw
				local other = if isFirst then joint.part1 else joint.part0
				if other.moveStamp ~= stamp then
					local relative = relation(joint)
					local target = if isFirst then cframe * relative else cframe * relative:Inverse()
					if not target:FuzzyEq(other.props.CFrame, 1e-5) then
						storeCFrame(other, target, false, true)
					end
					moveJoined(other, stamp)
				end
			end
		end
	end

	-- Moves a part and whatever is joined to it.
	function Parts.move(raw, value, quiet)
		storeCFrame(raw, value, true, quiet)
		if raw.joints then
			moveStamp += 1
			moveJoined(raw, moveStamp)
		end
	end
	local move = Parts.move

	-- Moves many parts at once, for models. Parts that are joined to them but not in the list follow.
	-- Clients are told about one part of each assembly.
	function Parts.moveAll(items, cframes)
		moveStamp += 1
		local stamp = moveStamp
		for _, item in items do
			item.moveStamp = stamp
		end
		for _, item in items do
			if item.joints and item.assemblyStamp ~= stamp then
				local sender = item
				for _, part in Parts.assembly(item) do
					part.assemblyStamp = stamp
					if part.isCharacterRoot and part.moveStamp == stamp then
						sender = part
					end
				end
				sender.senderStamp = stamp
			end
		end
		for index, item in items do
			storeCFrame(item, cframes[index], not item.joints or item.senderStamp == stamp, true)
		end
		for _, item in items do
			if item.joints then
				moveJoined(item, stamp)
			end
		end
	end

	-- The part was moved on its own: the joints get new offsets.
	local function reform(raw)
		for joint in raw.joints do
			if joint.active then
				local first, second = joint.part0.props.CFrame, joint.part1.props.CFrame
				if joint.className == "WeldConstraint" then
					joint.relative = first:ToObjectSpace(second)
				elseif joint.part0 == raw then
					Instances.store(joint, joint.class.members.C0, first:Inverse() * second * joint.props.C1)
				else
					Instances.store(joint, joint.class.members.C1, second:Inverse() * first * joint.props.C0)
				end
			end
		end
	end

	-- Puts the second part of a joint into its place, or the first one if only the second is anchored.
	local function align(joint)
		local first, second = joint.part0, joint.part1
		local relative = relation(joint)
		if second.props.Anchored and not first.props.Anchored then
			move(first, second.props.CFrame * relative:Inverse(), true)
		else
			move(second, first.props.CFrame * relative, true)
		end
	end

	local function considerJoint(joint)
		local first, second = joint.part0, joint.part1
		local active = joint.inWorld
			and joint.props.Enabled ~= false
			and first ~= nil
			and second ~= nil
			and first ~= second
			and first.inWorld
			and second.inWorld
		if active and not joint.active then
			joint.active = true
			if joint.className == "WeldConstraint" then
				joint.relative = first.props.CFrame:ToObjectSpace(second.props.CFrame)
			else
				align(joint)
			end
		elseif not active then
			joint.active = false
		end
	end

	local function attach(joint, slot, part)
		local old = joint[slot]
		if old and old.joints then
			old.joints[joint] = nil
			if next(old.joints) == nil then
				old.joints = nil
			end
		end
		joint[slot] = part
		if part then
			part.joints = part.joints or {}
			part.joints[joint] = true
		end
		-- both parts may be the same one, or the other slot may still name the old part
		for _, name in { "part0", "part1" } do
			local named = joint[name]
			if named then
				named.joints = named.joints or {}
				named.joints[joint] = true
			end
		end
		joint.active = false
		considerJoint(joint)
	end

	local function worldChanged(_, self)
		considerJoint(self[RAW])
	end

	for _, className in { "JointInstance", "WeldConstraint" } do
		engine.setters(className, {
			Part0 = function(_, self, value)
				attach(self[RAW], "part0", if value then value[RAW] else nil)
			end,
			Part1 = function(_, self, value)
				attach(self[RAW], "part1", if value then value[RAW] else nil)
			end,
			Enabled = worldChanged,
		})
		engine.getters(className, {
			Active = function(_, self)
				return self[RAW].active == true
			end,
		})
		engine.onEnterWorld(className, worldChanged)
		engine.onLeaveWorld(className, worldChanged)
		engine.onDestroy(className, function(_, self)
			attach(self[RAW], "part0", nil)
			attach(self[RAW], "part1", nil)
		end)
	end

	local function offsetChanged(_, self)
		local joint = self[RAW]
		joint.relative = nil
		if joint.active then
			align(joint)
		end
	end
	engine.setters("JointInstance", { C0 = offsetChanged, C1 = offsetChanged })
	engine.setters("Motor6D", { Transform = offsetChanged })

	local function partWorldChanged(_, self)
		local raw = self[RAW]
		if raw.joints then
			for joint in table.clone(raw.joints) do
				considerJoint(joint)
			end
		end
	end
	engine.onEnterWorld("BasePart", partWorldChanged)
	engine.onLeaveWorld("BasePart", partWorldChanged)

	-- All parts that are rigidly joined to this one, itself included.
	local function assembly(raw)
		local seen, list = { [raw] = true }, { raw }
		local index = 1
		while list[index] do
			for joint in list[index].joints or {} do
				if joint.active then
					for _, other in { joint.part0, joint.part1 } do
						if not seen[other] then
							seen[other] = true
							table.insert(list, other)
						end
					end
				end
			end
			index += 1
		end
		return list
	end
	Parts.assembly = assembly

	-- ------------------------------------------------------------ properties

	local MIN_SIZE, MAX_SIZE = 0.001, 2048

	local function moveAlone(raw, value)
		storeCFrame(raw, value, true, false)
		if raw.joints then
			reform(raw)
		end
	end

	local function writeOrientation(raw, degrees)
		local rotation = CFrame.fromOrientation(math.rad(degrees.x), math.rad(degrees.y), math.rad(degrees.z))
		moveAlone(raw, rotation + raw.props.CFrame.Position)
	end

	-- Colours of parts are stored with 8 bits per channel.
	local function writeColor(raw, value)
		local r, g, b = math.round(value.R * 255), math.round(value.G * 255), math.round(value.B * 255)
		local old = raw.props.Color
		Instances.store(raw, raw.class.members.Color, Color3.fromRGB(r, g, b))
		if raw.props.Color ~= old then
			Instances.touch(raw, "BrickColor")
		end
	end

	engine.writers("BasePart", {
		CFrame = function(raw, value)
			move(raw, value, false)
		end,
		Position = function(raw, value)
			moveAlone(raw, raw.props.CFrame.Rotation + value)
		end,
		Orientation = writeOrientation,
		Rotation = writeOrientation,
		Size = function(raw, value)
			local size = vector.clamp(value, vector.one * MIN_SIZE, vector.one * MAX_SIZE)
			Instances.store(raw, raw.class.members.Size, size)
			Space.moved(raw)
		end,
		Color = writeColor,
		BrickColor = function(raw, value)
			writeColor(raw, value.Color)
		end,
	})
	engine.derived("BasePart", {
		Position = function(raw)
			return raw.props.CFrame.Position
		end,
		Orientation = function(raw)
			return orientationOf(raw.props.CFrame)
		end,
		Rotation = function(raw)
			return orientationOf(raw.props.CFrame)
		end,
		BrickColor = function(raw)
			return datatypes.nearestBrickColor(raw.props.Color)
		end,
	})

	-- ------------------------------------------------------------ mass

	local DENSITY = 0.7 -- Plastic; other materials are not told apart
	local defaultPhysical = datatypes.PhysicalProperties.new(DENSITY, 0.3, 0.5)

	local function volume(raw)
		local size = raw.props.Size
		local box = size.x * size.y * size.z
		local shape = if raw.className == "Part" then raw.props.Shape.Name else raw.className
		if shape == "Ball" then
			return math.pi / 6 * math.min(size.x, size.y, size.z) ^ 3
		elseif shape == "Cylinder" then
			return math.pi / 4 * size.x * math.min(size.y, size.z) ^ 2
		elseif shape == "Wedge" or shape == "WedgePart" then
			return box / 2
		elseif shape == "CornerWedge" or shape == "CornerWedgePart" then
			return box / 3
		end
		return box
	end

	local function massOf(raw)
		local custom = raw.props.CustomPhysicalProperties
		return volume(raw) * (if custom then custom.Density else DENSITY)
	end

	local function assemblyMass(raw)
		local total = 0
		for _, part in assembly(raw) do
			total += massOf(part)
		end
		return total
	end

	-- An anchored part if there is one, else the heaviest: close enough to the engine's rule.
	local function rootOf(raw)
		local best = raw
		for _, part in assembly(raw) do
			if part.isCharacterRoot then
				return part
			end
			local anchored, bestAnchored = part.props.Anchored, best.props.Anchored
			if anchored ~= bestAnchored then
				best = if anchored then part else best
			elseif massOf(part) > massOf(best) then
				best = part
			end
		end
		return best
	end

	local function extentsSize(raw)
		return raw.props.Size
	end

	engine.getters("BasePart", {
		Mass = function(_, self)
			return massOf(self[RAW])
		end,
		AssemblyMass = function(_, self)
			return assemblyMass(self[RAW])
		end,
		AssemblyRootPart = function(_, self)
			return rootOf(self[RAW]).instance
		end,
		AssemblyCenterOfMass = function(_, self)
			local sum, total = vector.zero, 0
			for _, part in assembly(self[RAW]) do
				local mass = massOf(part)
				sum += part.props.CFrame.Position * mass
				total += mass
			end
			return sum / total
		end,
		CurrentPhysicalProperties = function(_, self)
			return self[RAW].props.CustomPhysicalProperties or defaultPhysical
		end,
		ExtentsCFrame = function(_, self)
			return self[RAW].props.CFrame
		end,
		ExtentsSize = function(_, self)
			return extentsSize(self[RAW])
		end,
		ResizeIncrement = function()
			return 1
		end,
	})

	-- ------------------------------------------------------------ methods

	local function instancesOf(raws)
		local out = {}
		for _, raw in raws do
			table.insert(out, raw.instance)
		end
		return out
	end

	local function push(raw, impulse)
		local root = rootOf(raw)
		local velocity = root.props.AssemblyLinearVelocity + impulse / assemblyMass(raw)
		engine.setInternal(root.instance, "AssemblyLinearVelocity", velocity)
	end

	local function onlyUnanchored(peer, raw)
		if not peer.isServer then
			fail("Network Ownership API can only be called from the Server")
		elseif raw.props.Anchored then
			fail(
				"Network Ownership API cannot be called on Anchored parts or parts welded to Anchored parts."
			)
		end
	end

	engine.methods("BasePart", {
		GetMass = function(_, self)
			return massOf(self[RAW])
		end,
		GetJoints = function(_, self)
			local out = {}
			for joint in self[RAW].joints or {} do
				if joint.active then
					table.insert(out, joint)
				end
			end
			table.sort(out, function(a, b)
				return a.localId < b.localId
			end)
			return instancesOf(out)
		end,
		GetConnectedParts = function(_, self, recursive)
			local raw = self[RAW]
			if recursive then
				return instancesOf(assembly(raw))
			end
			local out = { self }
			for joint in raw.joints or {} do
				if joint.active then
					table.insert(out, (if joint.part0 == raw then joint.part1 else joint.part0).instance)
				end
			end
			return out
		end,
		IsGrounded = function(_, self)
			for _, part in assembly(self[RAW]) do
				if part.props.Anchored then
					return true
				end
			end
			return false
		end,
		Resize = function(_, self, face, amount)
			local direction = vector.abs(datatypes.Vector3.fromNormalId(face))
			local raw = self[RAW]
			local before = raw.props.Size
			self.Size = before + direction * amount
			self.CFrame *= CFrame.new(datatypes.Vector3.fromNormalId(face) * amount / 2)
			return raw.props.Size ~= before
		end,
		CanCollideWith = function(_, self, other)
			return self.CanCollide and other.CanCollide
		end,
		GetClosestPointOnSurface = function(_, self, position)
			local cframe, half = self.CFrame, self.Size / 2
			local point = cframe:PointToObjectSpace(position)
			return cframe * vector.clamp(point, -half, half)
		end,
		GetVelocityAtPosition = function(_, self)
			return self.AssemblyLinearVelocity
		end,
		-- without physics an impulse only changes what AssemblyLinearVelocity reads
		ApplyImpulse = function(_, self, impulse)
			push(self[RAW], impulse)
		end,
		ApplyImpulseAtPosition = function(_, self, impulse)
			push(self[RAW], impulse)
		end,
		ApplyAngularImpulse = function() end,
		BreakJoints = function(_, self)
			for joint in table.clone(self[RAW].joints or {}) do
				if joint.className ~= "WeldConstraint" then
					Instances.destroy(joint)
				end
			end
		end,
		MakeJoints = function() end,
		CanSetNetworkOwnership = function(peer, self)
			if not peer.isServer then
				return false, "Network Ownership API can only be called from the Server"
			end
			return not self.Anchored,
				if self.Anchored then "Network Ownership API cannot be called on Anchored parts" else nil
		end,
		SetNetworkOwner = function(peer, self, player)
			onlyUnanchored(peer, self[RAW])
			rootOf(self[RAW]).networkOwner = player
		end,
		SetNetworkOwnershipAuto = function(peer, self)
			onlyUnanchored(peer, self[RAW])
			rootOf(self[RAW]).networkOwner = nil
		end,
		GetNetworkOwner = function(peer, self)
			onlyUnanchored(peer, self[RAW])
			return rootOf(self[RAW]).networkOwner
		end,
		GetNetworkOwnershipAuto = function(peer, self)
			onlyUnanchored(peer, self[RAW])
			return rootOf(self[RAW]).networkOwner == nil
		end,
		GetNoCollisionConstraints = function(_, self)
			local out = {}
			for _, item in Instances.descendants(self[RAW]) do
				if item.className == "NoCollisionConstraint" then
					table.insert(out, item.instance)
				end
			end
			return out
		end,
	})
	engine.methods("MeshPart", {
		ApplyMesh = function(_, self, other)
			if not engine.isA(other, "MeshPart") then
				fail("Argument 1 must be a MeshPart")
			end
			for _, name in { "MeshId", "MeshContent" } do
				engine.setInternal(self, name, other[RAW].props[name])
			end
		end,
	})
	engine.getters("TriangleMeshPart", {
		-- the real size of the mesh is not known here; place files may carry it
		MeshSize = function(_, self)
			local raw = self[RAW]
			return rawget(raw.props, "MeshSize") or raw.props.Size
		end,
	})

	-- ------------------------------------------------------------ attachments

	local function worldCFrame(raw)
		local parent = raw.parent
		local own = raw.props.CFrame
		if parent and parent.class.ancestors.BasePart then
			return parent.props.CFrame * own
		elseif parent and parent.class.ancestors.Attachment then
			return worldCFrame(parent) * own
		end
		return own
	end
	Parts.attachmentCFrame = worldCFrame

	local function parentFrame(raw)
		return worldCFrame(raw) * raw.props.CFrame:Inverse()
	end

	local function writeAttachment(raw, value)
		local member = raw.class.members.CFrame
		local old = raw.props.CFrame
		Instances.store(raw, member, value)
		if raw.props.CFrame ~= old then
			for _, name in { "Position", "Orientation", "Axis", "SecondaryAxis" } do
				Instances.touch(raw, name)
			end
		end
	end

	local function oriented(degrees)
		return CFrame.fromOrientation(math.rad(degrees.x), math.rad(degrees.y), math.rad(degrees.z))
	end

	-- Axis is the X axis of the attachment, SecondaryAxis its Y axis.
	local function axesFrame(position, axis, secondary)
		local x = vector.normalize(axis)
		local y = secondary - x * vector.dot(secondary, x)
		if vector.magnitude(y) < 1e-4 then
			y = if math.abs(x.y) < 0.9 then vector.create(0, 1, 0) else vector.create(0, 0, 1)
			y -= x * vector.dot(y, x)
		end
		return CFrame.fromMatrix(position, x, vector.normalize(y))
	end

	engine.derived("Attachment", {
		Position = function(raw)
			return raw.props.CFrame.Position
		end,
		Orientation = function(raw)
			return orientationOf(raw.props.CFrame)
		end,
		Axis = function(raw)
			return raw.props.CFrame.XVector
		end,
		SecondaryAxis = function(raw)
			return raw.props.CFrame.YVector
		end,
	})
	engine.getters("Attachment", {
		WorldCFrame = function(_, self)
			return worldCFrame(self[RAW])
		end,
		WorldPosition = function(_, self)
			return worldCFrame(self[RAW]).Position
		end,
		WorldOrientation = function(_, self)
			return orientationOf(worldCFrame(self[RAW]))
		end,
		WorldAxis = function(_, self)
			return worldCFrame(self[RAW]).XVector
		end,
		WorldSecondaryAxis = function(_, self)
			return worldCFrame(self[RAW]).YVector
		end,
	})
	engine.writers("Attachment", {
		CFrame = writeAttachment,
		Position = function(raw, value)
			writeAttachment(raw, raw.props.CFrame.Rotation + value)
		end,
		Orientation = function(raw, value)
			writeAttachment(raw, oriented(value) + raw.props.CFrame.Position)
		end,
		Axis = function(raw, value)
			local cframe = raw.props.CFrame
			writeAttachment(raw, axesFrame(cframe.Position, value, cframe.YVector))
		end,
		SecondaryAxis = function(raw, value)
			local cframe = raw.props.CFrame
			writeAttachment(raw, axesFrame(cframe.Position, cframe.XVector, value))
		end,
		WorldCFrame = function(raw, value)
			writeAttachment(raw, parentFrame(raw):ToObjectSpace(value))
		end,
		WorldPosition = function(raw, value)
			writeAttachment(raw, raw.props.CFrame.Rotation + parentFrame(raw):PointToObjectSpace(value))
		end,
		WorldOrientation = function(raw, value)
			local rotation = parentFrame(raw).Rotation:ToObjectSpace(oriented(value))
			writeAttachment(raw, rotation + raw.props.CFrame.Position)
		end,
	})

	return Parts
end
