--!strict
-- Small hand-made holes for tests: testhole.hole({ colliders = {...}, movers = {...} }) returns parsed hole data.

return function(shared, Vector3)
	local HoleData = shared("Physics/HoleData")
	local v3 = Vector3.new
	local TestHole = {}

	-- A primitive with yaw around Y, then pitch around its own X axis.
	function TestHole.solid(props)
		local pitch, yaw = props.pitch or 0, props.yaw or 0
		local cy, sy = math.cos(yaw), math.sin(yaw)
		local right = v3(cy, 0, -sy)
		local back = v3(sy, 0, cy)
		local cp, sp = math.cos(pitch), math.sin(pitch)
		local up = v3(0, 1, 0) * cp + back * sp
		return {
			shape = props.shape or "Box",
			surface = props.surface or "Turf",
			mover = props.mover or 0,
			pos = props.pos,
			right = right,
			up = up,
			half = props.size * 0.5,
			power = props.power or 1,
		}
	end

	-- Vectors become {x, y, z}, as in a real hole document.
	local function plain(value)
		if typeof(value) == "Vector3" then
			return { value.X, value.Y, value.Z }
		elseif type(value) == "table" then
			local out = {}
			for key, item in value do
				out[key] = plain(item)
			end
			return out
		end
		return value
	end

	function TestHole.document(props)
		local mesh = props.mesh or { verts = {}, tris = {}, surfaces = { "Turf" } }
		local physics = {
			gravity = props.gravity or 1,
			tee = props.tee or v3(0, 0, 0),
			look = v3(0, 0, -1),
			cup = props.cup or v3(400, 0, 400),
			cupUp = v3(0, 1, 0),
			killY = -20,
			boundsMin = v3(-450, -50, -450),
			boundsMax = v3(450, 200, 450),
			verts = mesh.verts,
			tris = mesh.tris,
			surfaces = mesh.surfaces,
			solids = props.colliders or {},
			movers = props.movers or {},
			zones = props.zones or {},
		}
		return { par = 3, physics = plain(physics), terrain = props.terrain }
	end

	function TestHole.hole(props)
		return HoleData.parse(host.jsonDecode(host.jsonEncode(TestHole.document(props))))
	end

	function TestHole.floor(surface)
		return TestHole.solid({ pos = v3(0, -1, 0), size = v3(400, 2, 400), surface = surface })
	end

	return TestHole
end
