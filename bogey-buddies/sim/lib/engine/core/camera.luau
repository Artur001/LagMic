--!strict
--[[
	Workspace.CurrentCamera: projection, and a plain follow camera while a script does not take over (CameraType.Scriptable).

	The picture fills the whole window, and the fields of view count for all of it. ViewportSize and viewport coordinates
	leave out the cutouts of a phone, screen coordinates also Roblox's top bar.
]]

return function(engine, Instances)
	local Camera = {}
	local RAW = "\0raw"
	local datatypes = engine.datatypes
	local CFrame, Vector2, Ray = datatypes.CFrame, datatypes.Vector2, datatypes.Ray
	local Enum = engine.Enum

	local SERVER_VIEWPORT = { 1, 1 } -- a server has a camera object but no screen

	local function windowOf(peer)
		local viewport = peer.options.viewport or SERVER_VIEWPORT
		return viewport[1], viewport[2]
	end

	-- The window without the cutouts of a phone, and its top left corner in the window.
	local function viewportOf(peer)
		local width, height = windowOf(peer)
		local safe = peer.options.safeArea or {}
		local left, top = safe.left or 0, safe.top or 0
		return width - left - (safe.right or 0), height - top - (safe.bottom or 0), left, top
	end

	-- Top left corner of the area below the top bar in the window.
	local function insetOf(peer)
		local whole = engine.service(peer, "GuiService"):GetInsetArea(Enum.ScreenInsets.None)
		return -whole.Min.X, -whole.Min.Y
	end

	function Camera.create(peer)
		local raw = Instances.create(peer, "Camera")
		Instances.setParent(raw, peer.services.Workspace)
		engine.setInternal(peer.workspace, "CurrentCamera", raw.instance)
	end

	-- The server gets its camera with the place (datamodel.luau).
	engine.onPeer(function(peer)
		if not peer.isServer then
			Camera.create(peer)
		end
	end)

	-- ------------------------------------------------------------ field of view

	-- FieldOfView is vertical; the other two describe the same view and depend on the shape of the window.
	local function horizontalTangent(raw)
		local width, height = windowOf(raw.peer)
		return math.tan(math.rad(raw.props.FieldOfView) / 2) * width / height
	end

	local function diagonalOf(raw)
		local vertical = math.tan(math.rad(raw.props.FieldOfView) / 2)
		return math.deg(2 * math.atan(math.sqrt(vertical ^ 2 + horizontalTangent(raw) ^ 2)))
	end

	local function maxAxisOf(raw)
		return math.max(raw.props.FieldOfView, math.deg(2 * math.atan(horizontalTangent(raw))))
	end

	local function writeFieldOfView(raw, degrees)
		Instances.store(raw, raw.class.members.FieldOfView, math.clamp(degrees, 1, 120))
	end

	engine.getters("Camera", {
		ViewportSize = function(peer)
			local width, height = viewportOf(peer)
			return Vector2.new(width, height)
		end,
		DiagonalFieldOfView = function(_, self)
			return diagonalOf(self[RAW])
		end,
		MaxAxisFieldOfView = function(_, self)
			return maxAxisOf(self[RAW])
		end,
		NearPlaneZ = function()
			return -0.1
		end,
	})
	engine.writers("Camera", {
		FieldOfView = writeFieldOfView,
		DiagonalFieldOfView = function(raw, degrees)
			local width, height = windowOf(raw.peer)
			local vertical = math.tan(math.rad(degrees) / 2) * height / math.sqrt(width ^ 2 + height ^ 2)
			writeFieldOfView(raw, math.deg(2 * math.atan(vertical)))
		end,
		MaxAxisFieldOfView = function(raw, degrees)
			local width, height = windowOf(raw.peer)
			local vertical = math.tan(math.rad(degrees) / 2) * math.min(1, height / width)
			writeFieldOfView(raw, math.deg(2 * math.atan(vertical)))
		end,
	})

	-- ------------------------------------------------------------ projection

	-- Where a world point is in the window, its distance along the view direction, and whether it is visible.
	local function project(raw, point)
		local width, height = windowOf(raw.peer)
		local relative = raw.props.CFrame:PointToObjectSpace(point)
		local depth = -relative.z
		local scale = height
			/ 2
			/ math.tan(math.rad(raw.props.FieldOfView) / 2)
			/ (if depth == 0 then 1e-6 else depth)
		local x, y = width / 2 + relative.x * scale, height / 2 - relative.y * scale
		return x, y, depth, depth > 0 and x >= 0 and x <= width and y >= 0 and y <= height
	end

	local function rayThrough(raw, x, y, depth)
		local width, height = windowOf(raw.peer)
		local tangent = math.tan(math.rad(raw.props.FieldOfView) / 2)
		local direction =
			vector.create((x / width * 2 - 1) * tangent * width / height, (1 - y / height * 2) * tangent, -1)
		local cframe = raw.props.CFrame
		local unit = cframe:VectorToWorldSpace(vector.normalize(direction))
		return Ray.new(cframe.Position + unit * depth, unit)
	end

	engine.methods("Camera", {
		WorldToViewportPoint = function(peer, self, point)
			local x, y, depth, visible = project(self[RAW], point)
			local _, _, left, top = viewportOf(peer)
			return vector.create(x - left, y - top, depth), visible
		end,
		WorldToScreenPoint = function(peer, self, point)
			local x, y, depth, visible = project(self[RAW], point)
			local left, top = insetOf(peer)
			return vector.create(x - left, y - top, depth), visible
		end,
		ViewportPointToRay = function(peer, self, x, y, depth)
			local _, _, left, top = viewportOf(peer)
			return rayThrough(self[RAW], x + left, y + top, depth)
		end,
		ScreenPointToRay = function(peer, self, x, y, depth)
			local left, top = insetOf(peer)
			return rayThrough(self[RAW], x + left, y + top, depth)
		end,
		GetRenderCFrame = function(_, self)
			return self.CFrame
		end,
		GetRoll = function(_, self)
			local _, _, roll = self.CFrame:ToOrientation()
			return roll
		end,
		ZoomToExtents = function(_, self, center, size)
			local radius = vector.magnitude(size) / 2
			local distance = radius / math.sin(math.rad(math.min(self.FieldOfView, 90)) / 2)
			local look = self.CFrame.LookVector
			self.CFrame = CFrame.lookAlong(center.Position - look * distance, look)
			self.Focus = CFrame.new(center.Position)
		end,
	})

	-- ------------------------------------------------------------ following the character

	local DISTANCE = 12.5 -- studs, where Roblox's camera script starts
	local HEAD_HEIGHT = vector.create(0, 1.5, 0)
	local START_LOOK = vector.normalize(vector.create(0, -0.3, -1))

	local function subjectPosition(subject)
		if engine.isA(subject, "Humanoid") then
			local root = subject.RootPart
			return if root then root.Position + HEAD_HEIGHT else nil
		elseif engine.isA(subject, "PVInstance") then
			return subject:GetPivot().Position
		end
		return nil
	end

	engine.onPhase("PreRender", function(peer)
		local camera = peer.workspace.CurrentCamera
		if not camera then
			return
		end
		local raw = camera[RAW]
		local subject = raw.props.CameraSubject
		local cameraType = raw.props.CameraType
		if not subject or cameraType == Enum.CameraType.Scriptable or cameraType == Enum.CameraType.Fixed then
			raw.followed = nil
			return
		end
		local position = subjectPosition(subject)
		if not position or position == raw.followed then
			return
		end
		local look = if raw.followed then raw.props.CFrame.LookVector else START_LOOK
		raw.followed = position
		camera.CFrame = CFrame.lookAlong(position - look * DISTANCE, look)
		camera.Focus = CFrame.new(position)
	end)

	-- Tests may change peer.options.viewport at any time.
	engine.onPhase("Input", function(peer)
		local width, height = viewportOf(peer)
		if width ~= peer.viewportWidth or height ~= peer.viewportHeight then
			local isFirst = peer.viewportWidth == nil
			peer.viewportWidth, peer.viewportHeight = width, height
			local camera = peer.workspace.CurrentCamera
			if camera and not isFirst then
				Instances.touch(camera[RAW], "ViewportSize")
			end
		end
	end)

	return Camera
end
