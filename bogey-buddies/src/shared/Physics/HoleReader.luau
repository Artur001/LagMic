--!strict
--[[
	Turns a hole model (ordinary parts, as you see them in Studio) into HoleData.

	Any anchored part with CanCollide on is solid. Attributes add behaviour:

	On the hole model
		Par, Gravity (multiplier), KillY (height below the hole's origin where balls are lost)
	On a part inside it
		Surface = "Boost" | "Bumper" | ...   overrides what the material would give, see Surfaces
		Power   = number                     strength for boosts, conveyors, bumpers, wind, cannons
		Zone    = "Water" | "Wind" | "Portal" | "PortalExit" | "Cannon" | "Magnet" | "Gravity" | "Out"
		Link    = string                     a portal sends the ball to the other zone with the same
		                                     Link; a cannon fires from the PortalExit with its Link
	On a model or part that moves
		Mover   = "Spin" | "Swing" | "Slide"
		Axis    = Vector3 rotation axis (default up); for Slide, Travel = Vector3 offset
		Period  = seconds per cycle (negative spins the other way)
		Angle   = swing angle in degrees, Phase = 0..1, Dwell = share of the cycle spent waiting

	Two parts are looked up by name: "Tee" (stand here, its front is the first aim direction) and
	"Cup" (centre of the lip).
]]

local HoleData = require(script.Parent.HoleData)
local PhysicsConfig = require(script.Parent.PhysicsConfig)
local Surfaces = require(script.Parent.Surfaces)

local HoleReader = {}

local function numberAttribute(inst: Instance, name: string, default: number): number
	local value = inst:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function vectorAttribute(inst: Instance, name: string, default: Vector3): Vector3
	local value = inst:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else default
end

local function shapeOf(part: BasePart): number?
	if part:IsA("WedgePart") then
		return HoleData.SHAPE_WEDGE
	elseif part:IsA("Part") then
		if part.Shape == Enum.PartType.Block then
			return HoleData.SHAPE_BOX
		elseif part.Shape == Enum.PartType.Cylinder then
			return HoleData.SHAPE_CYLINDER
		elseif part.Shape == Enum.PartType.Ball then
			return HoleData.SHAPE_BALL
		elseif part.Shape == Enum.PartType.Wedge then
			return HoleData.SHAPE_WEDGE
		end
	end
	return nil
end

local function readMover(inst: Instance, origin: Vector3): HoleData.MoverData?
	local kindName = inst:GetAttribute("Mover")
	local kind = if typeof(kindName) == "string" then HoleData.moverKinds[kindName] else nil
	if not kind then
		return nil
	end
	local pivot = (inst :: PVInstance):GetPivot().Position - origin
	local axis
	if kind == HoleData.MOVE_SLIDE then
		axis = vectorAttribute(inst, "Travel", Vector3.new(0, 0, 0))
	else
		axis = vectorAttribute(inst, "Axis", Vector3.yAxis)
		axis = if axis.Magnitude > 1e-4 then axis.Unit else Vector3.yAxis
	end
	local period = numberAttribute(inst, "Period", 4)
	if math.abs(period) < 0.05 then
		period = 4
	end
	return {
		kind = kind,
		pivot = pivot,
		axis = axis,
		period = period,
		amount = math.rad(numberAttribute(inst, "Angle", 45)),
		phase = numberAttribute(inst, "Phase", 0) % 1,
		dwell = math.clamp(numberAttribute(inst, "Dwell", 0), 0, 0.95),
	}
end

--[[
	Reads the model. Also writes a "MoverIndex" attribute on every moving model, which is how
	clients know which entry of HoleData.movers animates it.
	Returns the data and a list of problems worth showing to whoever built the hole.
]]
function HoleReader.read(model: Model): (HoleData.HoleData, { string })
	local origin = model:GetPivot().Position
	local problems: { string } = {}

	local colliders: { HoleData.ColliderData } = {}
	local movers: { HoleData.MoverData } = {}
	local zones: { HoleData.ZoneData } = {}
	local zoneLinks: { string } = {}
	local moverOf: { [Instance]: number } = {}

	local tee: BasePart? = nil
	local cup: BasePart? = nil
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge

	-- Parents come before their children in GetDescendants, so movers are known in time.
	for _, inst in model:GetDescendants() do
		local parent = inst.Parent
		local moverIndex = if parent then moverOf[parent] or 0 else 0
		if moverIndex == 0 and inst:IsA("PVInstance") then
			local mover = readMover(inst, origin)
			if mover then
				table.insert(movers, mover)
				moverIndex = #movers
				inst:SetAttribute("MoverIndex", moverIndex)
			end
		end
		if moverIndex ~= 0 then
			moverOf[inst] = moverIndex
		end

		if not inst:IsA("BasePart") then
			continue
		end
		local cf = inst.CFrame
		local pos = cf.Position - origin
		local half = inst.Size * 0.5
		if inst.Name == "Tee" and not tee then
			tee = inst
			continue
		elseif inst.Name == "Cup" and not cup then
			cup = inst
			continue
		end

		local zoneName = inst:GetAttribute("Zone")
		if typeof(zoneName) == "string" then
			local kind = HoleData.zoneKinds[zoneName]
			if kind then
				local link = inst:GetAttribute("Link")
				table.insert(zones, {
					kind = kind,
					pos = pos,
					right = cf.RightVector,
					up = cf.UpVector,
					half = half,
					power = numberAttribute(
						inst,
						"Power",
						if kind == HoleData.ZONE_PORTAL_EXIT then 60 else 1
					),
					link = 0,
				})
				table.insert(zoneLinks, if typeof(link) == "string" then link else "")
			else
				table.insert(problems, `{inst:GetFullName()}: unknown Zone "{zoneName}"`)
			end
			continue
		end

		if not inst.CanCollide then
			continue
		end
		local shape = shapeOf(inst)
		if not shape then
			table.insert(
				problems,
				`{inst:GetFullName()}: {inst.ClassName} cannot be solid, use blocks, wedges, cylinders or balls`
			)
			continue
		end

		local surfaceName = inst:GetAttribute("Surface")
		local surface
		if typeof(surfaceName) == "string" then
			if not Surfaces.byName[surfaceName] then
				table.insert(problems, `{inst:GetFullName()}: unknown Surface "{surfaceName}"`)
			end
			surface = Surfaces.idOf(surfaceName)
		else
			surface = Surfaces.fromMaterial(inst.Material.Name)
		end
		table.insert(colliders, {
			shape = shape,
			surface = surface,
			mover = moverIndex,
			pos = pos,
			right = cf.RightVector,
			up = cf.UpVector,
			half = half,
			power = numberAttribute(inst, "Power", 1),
		})
		local reach = Vector3.one * half.Magnitude
		low = low:Min(pos - reach)
		high = high:Max(pos + reach)
	end

	for i, zone in zones do
		if zone.kind == HoleData.ZONE_PORTAL or zone.kind == HoleData.ZONE_CANNON then
			for j, other in zones do
				local isExit = other.kind == HoleData.ZONE_PORTAL_EXIT
					or (zone.kind == HoleData.ZONE_PORTAL and other.kind == HoleData.ZONE_PORTAL)
				if j ~= i and isExit and zoneLinks[i] ~= "" and zoneLinks[j] == zoneLinks[i] then
					zone.link = j
					break
				end
			end
			if zone.link == 0 and zone.kind == HoleData.ZONE_PORTAL then
				table.insert(problems, `{model.Name}: a portal has no partner with the same Link`)
			end
		end
	end

	if not tee then
		table.insert(problems, `{model.Name}: no part named "Tee"`)
	end
	if not cup then
		table.insert(problems, `{model.Name}: no part named "Cup"`)
	end
	if #colliders == 0 then
		table.insert(problems, `{model.Name}: nothing solid`)
		low, high = Vector3.zero, Vector3.zero
	end

	local teeFrame = if tee then tee.CFrame else CFrame.new(origin)
	local cupFrame = if cup then cup.CFrame else CFrame.new(origin + Vector3.new(0, 0, -20))
	local data: HoleData.HoleData = {
		par = math.clamp(math.floor(numberAttribute(model, "Par", 3)), 1, 20),
		gravity = numberAttribute(model, "Gravity", 1),
		tee = teeFrame.Position - origin,
		teeLook = teeFrame.LookVector,
		cupPos = cupFrame.Position - origin,
		cupUp = cupFrame.UpVector,
		cupRadius = PhysicsConfig.CUP_RADIUS,
		killY = numberAttribute(model, "KillY", low.Y - 12),
		boundsMin = low - Vector3.new(40, 60, 40),
		boundsMax = high + Vector3.new(40, 120, 40),
		colliders = colliders,
		movers = movers,
		zones = zones,
	}
	return data, problems
end

return HoleReader
