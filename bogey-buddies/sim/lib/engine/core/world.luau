--!strict
--[[
	Looking into the world: rays, overlap queries, moving many parts at once, and dumpScene() for pictures.
	Balls and cylinders are exact; wedges, meshes and everything else count as their boxes. Collision groups are ignored.
]]

return function(engine, Instances, Parts, Terrain, Space)
	local RAW = "\0raw"
	local fail = engine.fail
	local datatypes = engine.datatypes
	local CFrame = datatypes.CFrame
	local Enum = engine.Enum

	local function isPart(raw)
		return raw.class.ancestors.BasePart ~= nil
	end

	local function visit(raw, visitor)
		for _, child in raw.children do
			visitor(child)
			visit(child, visitor)
		end
	end

	local function visitParts(root, visitor)
		visit(root, function(raw)
			if isPart(raw) and raw.className ~= "Terrain" then
				visitor(raw)
			end
		end)
	end

	-- ------------------------------------------------------------ filters

	local function isWithin(raw, roots)
		local at = raw
		while at do
			if roots[at] then
				return true
			end
			at = at.parent
		end
		return false
	end

	local function rootsOf(list)
		if not list then
			return nil
		end
		local roots = {}
		for _, instance in list do
			roots[instance[RAW]] = true
		end
		return roots
	end

	-- Returns a function that says whether a part takes part in the query, and the same for terrain.
	local function filterOf(params)
		if not params then
			return function(raw)
				return raw.props.CanQuery or raw.props.CanCollide
			end
		end
		local listed = rootsOf(params.FilterDescendantsInstances)
		local onlyListed = params.FilterType == Enum.RaycastFilterType.Include
		local excluded, included = rootsOf(params.ExcludeInstances), rootsOf(params.IncludeInstances)
		return function(raw)
			local props = raw.props
			if raw.className ~= "Terrain" and not params.BruteForceAllSlow then
				local counts = if params.RespectCanCollide
					then props.CanCollide
					else props.CanQuery or props.CanCollide
				if not counts then
					return false
				end
			end
			if onlyListed then
				if not isWithin(raw, listed) then
					return false
				end
			elseif next(listed) and isWithin(raw, listed) then
				return false
			end
			return not (excluded and isWithin(raw, excluded))
				and not (included and not isWithin(raw, included))
		end
	end

	-- ------------------------------------------------------------ shapes

	local AXES = { "x", "y", "z" }

	local function shapeOf(raw)
		local shape = raw.props.Shape
		return if shape == Enum.PartType.Ball
			then "Ball"
			elseif shape == Enum.PartType.Cylinder then "Cylinder"
			else "Box"
	end

	-- All of these work in the part's own space: fraction of the ray, normal. Rays that start inside do not hit.
	local function rayBox(origin, direction, half): (number?, any)
		local enter, leave, normal = -math.huge, math.huge, vector.zero
		for _, axis in AXES do
			local from, along, limit = (origin :: any)[axis], (direction :: any)[axis], half[axis]
			if math.abs(along) < 1e-12 then
				if math.abs(from) > limit then
					return nil
				end
			else
				local side = -math.sign(along)
				local near, far = (side * limit - from) / along, (-side * limit - from) / along
				if near > enter then
					enter = near
					normal = vector.create(
						if axis == "x" then side else 0,
						if axis == "y" then side else 0,
						if axis == "z" then side else 0
					)
				end
				leave = math.min(leave, far)
			end
		end
		return if enter >= 0 and enter <= leave and enter <= 1 then enter else nil, normal
	end

	-- Smaller root of |from + t * along| = radius, or nil.
	local function rayRound(from, along, radius): number?
		local a, b, c =
			vector.dot(along, along), vector.dot(from, along), vector.dot(from, from) - radius * radius
		local root = b * b - a * c
		if a < 1e-12 or root < 0 then
			return nil
		end
		return (-b - math.sqrt(root)) / a
	end

	local function rayPart(raw, origin, direction, grow): (number?, any)
		local cframe, size = raw.props.CFrame, raw.props.Size
		local from, along = cframe:PointToObjectSpace(origin), cframe:VectorToObjectSpace(direction)
		local shape = shapeOf(raw)
		local at, normal
		if shape == "Ball" then
			at = rayRound(from, along, math.min(size.x, size.y, size.z) / 2 + grow)
			if not at or at < 0 or at > 1 then
				return nil
			end
			normal = vector.normalize(from + along * at)
		elseif shape == "Cylinder" then
			local radius, half = math.min(size.y, size.z) / 2 + grow, size.x / 2 + grow
			local flat = vector.create(0, 1, 1)
			local side = rayRound(from * flat, along * flat, radius)
			if side and side >= 0 and side <= 1 and math.abs(from.x + along.x * side) <= half then
				at = side
				normal = vector.normalize((from + along * side) * flat)
			end
			if math.abs(along.x) > 1e-12 then
				local cap = -math.sign(along.x)
				local time = (cap * half - from.x) / along.x
				if time >= 0 and time <= 1 and (not at or time < at) then
					local point = (from + along * time) * flat
					if vector.magnitude(point) <= radius then
						at, normal = time, vector.create(cap, 0, 0)
					end
				end
			end
		else
			at, normal = rayBox(from, along, size / 2 + vector.one * grow)
		end
		if not at then
			return nil
		end
		return at, cframe:VectorToWorldSpace(normal)
	end

	-- ------------------------------------------------------------ rays

	local MAX_LENGTH = 15000

	local function cast(self, origin, direction, params, radius)
		if vector.magnitude(direction) > MAX_LENGTH then
			fail(`The length of the ray is greater than {MAX_LENGTH} studs`)
		end
		local accepts = filterOf(params)
		local best, bestNormal, bestPart = math.huge, nil, nil
		local function try(raw): number
			if accepts(raw) then
				local at, normal = rayPart(raw, origin, direction, radius)
				if at and at < best then
					best, bestNormal, bestPart = at, normal, raw
				end
			end
			return best
		end
		if self[RAW].className == "Workspace" then
			Space.along(self[RAW].peer, origin, direction, radius, try)
		else
			visitParts(self[RAW], try)
		end
		local material = bestPart and bestPart.props.Material
		local terrain = self[RAW].peer.services.Workspace and engine.raw(self.Terrain)
		if terrain and accepts(terrain) then
			local at, normal, found =
				Terrain.raycast(terrain, origin, direction, params ~= nil and params.IgnoreWater)
			if at and at < best then
				best, bestNormal, bestPart, material = at, normal, terrain, found
			end
		end
		if not bestPart then
			return nil
		end
		return engine.object("RaycastResult", {
			Distance = best * vector.magnitude(direction),
			Instance = bestPart.instance,
			Material = material,
			Position = origin + direction * best - bestNormal * radius,
			Normal = bestNormal,
		})
	end

	-- ------------------------------------------------------------ overlap

	local function halfExtent(cframe, half, axis)
		return math.abs(vector.dot(cframe.RightVector, axis)) * half.x
			+ math.abs(vector.dot(cframe.UpVector, axis)) * half.y
			+ math.abs(vector.dot(cframe.LookVector, axis)) * half.z
	end

	-- Separating axis test for two boxes.
	local function boxesTouch(a, halfA, b, halfB)
		local offset = b.Position - a.Position
		local sidesA = { a.RightVector, a.UpVector, a.LookVector }
		local sidesB = { b.RightVector, b.UpVector, b.LookVector }
		local function apart(axis)
			return math.abs(vector.dot(offset, axis))
				> halfExtent(a, halfA, axis) + halfExtent(b, halfB, axis) + 1e-5
		end
		for i = 1, 3 do
			if apart(sidesA[i]) or apart(sidesB[i]) then
				return false
			end
		end
		for i = 1, 3 do
			for j = 1, 3 do
				local axis = vector.cross(sidesA[i], sidesB[j])
				if vector.magnitude(axis) > 1e-4 and apart(vector.normalize(axis)) then
					return false
				end
			end
		end
		return true
	end

	local function ballTouchesBox(center, radius, cframe, half)
		local point = cframe:PointToObjectSpace(center)
		return vector.magnitude(point - vector.clamp(point, -half, half)) <= radius
	end

	-- Parts inside the box around `center` (`half`: half its size) for which touches(raw) holds.
	local function overlapping(self, params, center, half, touches)
		local accepts = filterOf(params)
		local limit = if params and params.MaxParts > 0 then params.MaxParts else math.huge
		local found = {}
		local function try(raw)
			if #found < limit and accepts(raw) and touches(raw) then
				table.insert(found, raw.instance)
			end
		end
		if self[RAW].className == "Workspace" then
			Space.near(self[RAW].peer, center - half, center + half, try)
		else
			visitParts(self[RAW], try)
		end
		return found
	end

	local function touchesBox(cframe, half)
		return function(raw)
			local other = raw.props
			if shapeOf(raw) == "Ball" then
				return ballTouchesBox(
					other.CFrame.Position,
					math.min(other.Size.x, other.Size.y, other.Size.z) / 2,
					cframe,
					half
				)
			end
			return boxesTouch(cframe, half, other.CFrame, other.Size / 2)
		end
	end

	engine.methods("WorldRoot", {
		Raycast = function(_, self, origin, direction, params)
			return cast(self, origin, direction, params, 0)
		end,
		Spherecast = function(_, self, origin, radius, direction, params)
			return cast(self, origin, direction, params, radius)
		end,
		GetPartBoundsInBox = function(_, self, cframe, size, params)
			local around = vector.one * (vector.magnitude(size) / 2)
			return overlapping(self, params, cframe.Position, around, touchesBox(cframe, size / 2))
		end,
		GetPartBoundsInRadius = function(_, self, position, radius, params)
			return overlapping(self, params, position, vector.one * radius, function(raw)
				return ballTouchesBox(position, radius, raw.props.CFrame, raw.props.Size / 2)
			end)
		end,
		GetPartsInPart = function(_, self, part, params)
			local own = part[RAW]
			local touches = touchesBox(own.props.CFrame, own.props.Size / 2)
			local around = vector.one * (vector.magnitude(own.props.Size) / 2)
			return overlapping(self, params, own.props.CFrame.Position, around, function(raw)
				return raw ~= own and touches(raw)
			end)
		end,
		BulkMoveTo = function(_, _, partList, cframeList, eventMode)
			if #partList ~= #cframeList then
				fail("BulkMoveTo: partList and cframeList must have the same length")
			end
			local quiet = eventMode == Enum.BulkMoveMode.FireCFrameChanged
			for index, part in partList do
				if not isPart(part[RAW]) then
					fail(`BulkMoveTo: {part:GetFullName()} is not a BasePart`)
				elseif typeof(cframeList[index]) ~= "CFrame" then
					fail(`BulkMoveTo: CFrame expected at index {index}, got {typeof(cframeList[index])}`)
				end
				Parts.move(part[RAW], cframeList[index], quiet)
			end
		end,
	})

	-- ------------------------------------------------------------ dumpScene

	local function numbers(value)
		return { value.x, value.y, value.z }
	end

	local function hex(color)
		return string.upper(color:ToHex())
	end

	local MESH_SHAPES =
		{ Sphere = "Ball", Cylinder = "Cylinder", Wedge = "Wedge", Brick = "Block", Head = "Cylinder" }

	-- What a part looks like: shape, size and place, taking an old style mesh object into account.
	local function describePart(raw)
		local props = raw.props
		local shape, size, cframe, mesh = "Block", props.Size, props.CFrame, nil
		if raw.className == "WedgePart" then
			shape = "Wedge"
		elseif raw.className == "CornerWedgePart" then
			shape = "CornerWedge"
		elseif raw.className == "MeshPart" then
			mesh = raw.name
		elseif props.Shape then
			shape = props.Shape.Name
		end
		for _, child in raw.children do
			if child.className == "SpecialMesh" then
				shape = MESH_SHAPES[child.props.MeshType.Name] or shape
				cframe *= CFrame.new(child.props.Offset)
				size *= child.props.Scale
				if shape == "Ball" then
					shape = "Ellipsoid" -- a stretched sphere, unlike a ball part
				end
			end
		end
		return {
			name = raw.name,
			shape = shape,
			mesh = mesh,
			cframe = { cframe:GetComponents() },
			size = numbers(size),
			color = hex(props.Color),
			material = props.Material.Name,
			reflectance = props.Reflectance,
			shadow = props.CastShadow,
		}
	end

	-- What a ViewportFrame shows, in the words of dumpScene(); nil when nobody looks into it.
	engine.describeViewport = function(raw)
		local props = raw.props
		local camera = props.CurrentCamera
		if not camera then
			return nil
		end
		local parts, looks = {}, {}
		visitParts(raw, function(partRaw)
			if partRaw.props.Transparency >= 0.995 then
				return
			end
			local part: any = describePart(partRaw)
			part.transparency = partRaw.props.Transparency
			table.insert(parts, part)
			for _, child in partRaw.children do
				if child.className == "SurfaceAppearance" then
					table.insert(looks, {
						mesh = partRaw.name,
						at = numbers(partRaw.props.CFrame.Position),
						picture = child.props.ColorMapContent.Uri,
						color = hex(child.props.Color),
					})
				end
			end
		end)
		return {
			parts = parts,
			looks = looks,
			camera = { cframe = { camera.CFrame:GetComponents() }, fov = camera.FieldOfView },
			ambient = hex(props.Ambient),
			lightColor = hex(props.LightColor),
			lightDirection = numbers(props.LightDirection),
			transparency = props.ImageTransparency,
		}
	end

	local LIGHTS = { PointLight = true, SpotLight = true, SurfaceLight = true }

	-- Where an attachment or a part that carries something is.
	local function placeOf(raw)
		if raw.className == "Attachment" then
			return Parts.attachmentCFrame(raw)
		end
		return raw.props.CFrame
	end

	local function plain(props, names)
		local out = {}
		for _, name in names do
			local value = props[name]
			local kind = typeof(value)
			if kind == "Color3" then
				out[name] = hex(value)
			elseif kind == "number" or kind == "boolean" or kind == "string" then
				out[name] = value
			elseif kind == "EnumItem" then
				out[name] = value.Name
			end
		end
		return out
	end

	--[[
		Everything a client sees right now as plain data, for tools/render/scene.mjs: camera, parts, terrain calls, lights,
		particles (their settings only), sky and light. The format is in sim/README.md.
	]]
	engine.clientMethods({
		dumpScene = function(client)
			local workspace = engine.raw(client.workspace)
			local scene: any = { parts = {}, lights = {}, emitters = {}, trails = {}, gui = {} }
			visit(workspace, function(raw)
				local props = raw.props
				if raw.className == "Terrain" then
					scene.terrain = Terrain.describe(raw)
				elseif isPart(raw) then
					local transparency = 1
						- (1 - props.Transparency) * (1 - (props.LocalTransparencyModifier or 0))
					if transparency < 0.995 then
						local part: any = describePart(raw)
						part.transparency = transparency
						table.insert(scene.parts, part)
					end
				elseif LIGHTS[raw.className] and props.Enabled and raw.parent then
					local light: any = plain(props, { "Brightness", "Range", "Color", "Angle", "Shadows" })
					light.class = raw.className
					light.cframe = { placeOf(raw.parent):GetComponents() }
					table.insert(scene.lights, light)
				elseif raw.className == "ParticleEmitter" and props.Enabled and raw.parent then
					table.insert(scene.emitters, {
						name = raw.name,
						texture = props.Texture,
						rate = props.Rate,
						at = numbers(placeOf(raw.parent).Position),
					})
				elseif (raw.className == "Trail" or raw.className == "Beam") and props.Enabled then
					table.insert(scene.trails, { class = raw.className, name = raw.name })
				elseif raw.className == "BillboardGui" and props.Enabled then
					table.insert(scene.gui, raw.name)
				end
			end)
			local camera = client.workspace.CurrentCamera
			scene.camera = {
				cframe = { camera.CFrame:GetComponents() },
				fov = camera.FieldOfView,
				viewport = client.options.viewport or { camera.ViewportSize.X, camera.ViewportSize.Y }, -- the whole window
			}
			local service: any = engine.service(client, "Lighting")
			local lighting = engine.raw(service)
			scene.lighting = plain(lighting.props, {
				"Ambient",
				"OutdoorAmbient",
				"Brightness",
				"GeographicLatitude",
				"ExposureCompensation",
				"ColorShift_Top",
				"ColorShift_Bottom",
				"EnvironmentDiffuseScale",
				"EnvironmentSpecularScale",
				"FogColor",
				"FogStart",
				"FogEnd",
			})
			scene.lighting.ClockTime = service.ClockTime
			scene.effects = {}
			for _, child in lighting.children do
				local names = {}
				for name in child.class.properties or child.props do
					table.insert(names, name)
				end
				local effect: any = plain(child.props, names)
				effect.class = child.className
				table.insert(scene.effects, effect)
			end
			return scene
		end,
	})
end
