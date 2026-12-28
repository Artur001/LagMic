--!strict
--[[
	Where interface layers are on the screen of a client: the platform's top bar, cutouts of a phone, and the projection of
	BillboardGuis and SurfaceGuis through the camera.

	Two coordinate systems are in use, as on the platform. "Absolute" coordinates (AbsolutePosition, InputObject.Position,
	Mouse.X) start below the top bar and right of a cutout. "Viewport" coordinates (GetMouseLocation, MouseEnter, the
	client methods for tests) start at the corner of the whole screen. The difference is Screens.inset(peer).
]]

return function(engine)
	local Vector2, Vector3, Rect = engine.datatypes.Vector2, engine.datatypes.Vector3, engine.datatypes.Rect
	local ScreenInsets = engine.Enum.ScreenInsets
	local Screens = {}

	local TOP_BAR_HEIGHT = 58
	-- The platform's own buttons at the left end of the top bar: the menu, then a pill with chat and "more".
	local MENU_BUTTON = { x = 16, width = 44 }
	local PILL_X, PILL_ICON_WIDTH = 72, 46
	local GAP_AFTER_BUTTONS = 8

	function Screens.size(peer): (number, number)
		local viewport = peer.options.viewport
		if not viewport then
			return 1280, 720
		end
		return viewport.X or viewport[1], viewport.Y or viewport[2]
	end

	-- Cutouts and rounded corners of the device: left, top, right, bottom.
	local function safeArea(peer): (number, number, number, number)
		local area = peer.options.safeArea
		if not area then
			return 0, 0, 0, 0
		end
		return area.left or 0, area.top or 0, area.right or 0, area.bottom or 0
	end

	local function topBarHeight(peer): number
		return if peer.options.tenFoot then 0 else TOP_BAR_HEIGHT
	end

	-- Viewport position of the absolute coordinates 0, 0.
	function Screens.inset(peer): (number, number)
		local left, top = safeArea(peer)
		return left, top + topBarHeight(peer)
	end

	-- What occupies the top bar, in viewport coordinates. Hiding the chat takes its icon away.
	function Screens.topBar(peer)
		local height = topBarHeight(peer)
		if height == 0 then
			return nil
		end
		local left, top = safeArea(peer)
		local starterGui = engine.service(peer, "StarterGui")
		local ok, hasChat = pcall(function()
			return starterGui:GetCoreGuiEnabled(engine.Enum.CoreGuiType.Chat)
		end)
		local icons = if ok and not hasChat then { "more" } else { "chat", "more" }
		return {
			height = height,
			y = top,
			menu = { x = left + MENU_BUTTON.x, width = MENU_BUTTON.width },
			pill = { x = left + PILL_X, width = #icons * PILL_ICON_WIDTH, icons = icons },
		}
	end

	-- The rectangle that a ScreenInsets value stands for, in absolute coordinates: x, y, width, height.
	function Screens.area(peer, insets): (number, number, number, number)
		local width, height = Screens.size(peer)
		local left, top, right, bottom = safeArea(peer)
		local bar = topBarHeight(peer)
		if insets == ScreenInsets.None then
			return -left, -top - bar, width, height
		end
		local safeWidth = width - left - right
		if insets == ScreenInsets.DeviceSafeInsets then
			return 0, -bar, safeWidth, height - top - bottom
		elseif insets == ScreenInsets.TopbarSafeInsets then
			local topBar = Screens.topBar(peer)
			local start = if topBar then topBar.pill.x + topBar.pill.width + GAP_AFTER_BUTTONS - left else 0
			return start, -bar, math.max(0, safeWidth - start), bar
		end
		return 0, 0, safeWidth, height - top - bottom - bar
	end

	-- ------------------------------------------------------------ the 3D world

	-- Position of the camera and pixels per stud at a distance of one stud, or nil without a camera.
	local function cameraOf(peer): (any, number)
		local camera = peer.workspace.CurrentCamera
		if not camera then
			return nil, 0
		end
		local _, height = Screens.size(peer)
		return camera.CFrame, height / 2 / math.tan(math.rad(camera.FieldOfView) / 2)
	end

	-- Viewport position and distance along the view direction. Behind the camera the distance is negative.
	local function project(peer, cameraFrame, pixels: number, point): (number, number, number)
		local width, height = Screens.size(peer)
		local offset = cameraFrame:PointToObjectSpace(point)
		local depth = -offset.Z
		local perStud = pixels / math.max(depth, 1e-3)
		return width / 2 + offset.X * perStud, height / 2 - offset.Y * perStud, depth
	end

	-- Centre and half size of what a gui is attached to, as CFrame and Vector3.
	local function adorneeOf(root): (any, any)
		local adornee = root.props.Adornee or (root.parent and root.parent.instance)
		if engine.isA(adornee, "Attachment") then
			return engine.datatypes.CFrame.new(adornee.WorldPosition), Vector3.zero
		elseif engine.isA(adornee, "BasePart") then
			return adornee.CFrame, adornee.Size / 2
		elseif engine.isA(adornee, "Model") then
			local frame, size = adornee:GetBoundingBox()
			return frame, size / 2
		end
		return nil, nil
	end

	export type Projection = {
		x: number, -- absolute coordinates of the layer's canvas
		y: number,
		width: number,
		height: number,
		depth: number, -- how far away it is, for the drawing order
		corners: { { number } }?, -- SurfaceGui: viewport positions of the canvas corners, clockwise from top left
		unproject: ((x: number, y: number) -> (number?, number?))?, -- SurfaceGui: viewport position to canvas
	}

	local function projectBillboard(peer, root): Projection?
		local props = root.props
		local frame, half = adorneeOf(root)
		local cameraFrame, pixels = cameraOf(peer)
		if not frame or not cameraFrame or props.PlayerToHideFrom == peer.player then
			return nil
		end
		-- Offsets are given along the axes of the camera or, "WorldSpace", along those of the world.
		local facing = cameraFrame.Rotation
		local seenHalf = Vector3.new(
			math.abs(facing.RightVector.X * half.X)
				+ math.abs(facing.RightVector.Y * half.Y)
				+ math.abs(facing.RightVector.Z * half.Z),
			math.abs(facing.UpVector.X * half.X)
				+ math.abs(facing.UpVector.Y * half.Y)
				+ math.abs(facing.UpVector.Z * half.Z),
			math.abs(facing.LookVector.X * half.X)
				+ math.abs(facing.LookVector.Y * half.Y)
				+ math.abs(facing.LookVector.Z * half.Z)
		)
		local point = frame.Position
			+ props.StudsOffsetWorldSpace
			+ props.ExtentsOffsetWorldSpace * half
			+ facing:VectorToWorldSpace(props.StudsOffset + props.ExtentsOffset * seenHalf)
		local x, y, depth = project(peer, cameraFrame, pixels, point)
		root.distance = (frame.Position - cameraFrame.Position).Magnitude
		if depth <= 0.1 or root.distance > props.MaxDistance then
			return nil
		end
		local size = props.Size
		local perStud = pixels / depth
		local width = size.X.Scale * perStud + size.X.Offset
		local height = size.Y.Scale * perStud + size.Y.Offset
		local insetX, insetY = Screens.inset(peer)
		return {
			x = x - insetX + (props.SizeOffset.X - 0.5) * width,
			y = y - insetY - (props.SizeOffset.Y + 0.5) * height,
			width = width,
			height = height,
			depth = depth,
		}
	end

	-- For each face: its normal, the direction to the right and the direction down as seen from outside.
	local FACES = {
		Front = { -Vector3.zAxis, -Vector3.xAxis, -Vector3.yAxis },
		Back = { Vector3.zAxis, Vector3.xAxis, -Vector3.yAxis },
		Right = { Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis },
		Left = { -Vector3.xAxis, Vector3.zAxis, -Vector3.yAxis },
		Top = { Vector3.yAxis, Vector3.xAxis, Vector3.zAxis },
		Bottom = { -Vector3.yAxis, Vector3.xAxis, -Vector3.zAxis },
	}

	local function projectSurface(peer, root): Projection?
		local props = root.props
		local frame, half = adorneeOf(root)
		local cameraFrame, pixels = cameraOf(peer)
		if not frame or not cameraFrame or half == Vector3.zero then
			return nil
		end
		local face = FACES[props.Face.Name]
		local normal, right, down =
			frame:VectorToWorldSpace(face[1]),
			frame:VectorToWorldSpace(face[2]),
			frame:VectorToWorldSpace(face[3])
		local studsWide, studsHigh = 2 * math.abs(face[2]:Dot(half)), 2 * math.abs(face[3]:Dot(half))
		local center = frame.Position + normal * (math.abs(face[1]:Dot(half)) + props.ZOffset)
		local toCamera = cameraFrame.Position - center
		if
			toCamera:Dot(normal) <= 0 or (props.MaxDistance > 0 and toCamera.Magnitude > props.MaxDistance)
		then
			return nil
		end
		local width, height = props.CanvasSize.X, props.CanvasSize.Y
		if props.SizingMode == engine.Enum.SurfaceGuiSizingMode.PixelsPerStud then
			width, height = studsWide * props.PixelsPerStud, studsHigh * props.PixelsPerStud
		end
		local corners = {}
		for index, corner in { { -0.5, -0.5 }, { 0.5, -0.5 }, { 0.5, 0.5 }, { -0.5, 0.5 } } do
			local point = center + right * (studsWide * corner[1]) + down * (studsHigh * corner[2])
			local x, y, depth = project(peer, cameraFrame, pixels, point)
			if depth <= 0.1 then
				return nil
			end
			corners[index] = { x, y }
		end
		local viewWidth, viewHeight = Screens.size(peer)
		return {
			x = 0,
			y = 0,
			width = width,
			height = height,
			depth = toCamera.Magnitude,
			corners = corners,
			unproject = function(x, y)
				local direction = cameraFrame:VectorToWorldSpace(
					Vector3.new((x - viewWidth / 2) / pixels, (viewHeight / 2 - y) / pixels, -1)
				)
				local along = direction:Dot(normal)
				if along >= 0 then
					return nil, nil
				end
				local hit = cameraFrame.Position - direction * (toCamera:Dot(normal) / along) - center
				return (hit:Dot(right) / studsWide + 0.5) * width, (hit:Dot(down) / studsHigh + 0.5) * height
			end,
		}
	end

	-- Rectangle of a layer and the edges that cut it off, in absolute coordinates, or nil if it is nowhere to be seen.
	function Screens.place(peer, root): (Projection?, { number }?)
		local width, height = Screens.size(peer)
		local insetX, insetY = Screens.inset(peer)
		local wholeScreen = { -insetX, -insetY, width - insetX, height - insetY }
		if root.className == "ScreenGui" then
			local insets = root.props.ScreenInsets
			local x, y, areaWidth, areaHeight = Screens.area(peer, insets)
			local clip = wholeScreen
			if root.props.ClipToDeviceSafeArea and insets ~= ScreenInsets.None then
				local safeX, safeY, safeWidth, safeHeight = Screens.area(peer, ScreenInsets.DeviceSafeInsets)
				clip = { safeX, safeY, safeX + safeWidth, safeY + safeHeight }
			end
			return { x = x, y = y, width = areaWidth, height = areaHeight, depth = 0 }, clip
		elseif root.className == "BillboardGui" then
			return projectBillboard(peer, root), wholeScreen
		end
		local projection = projectSurface(peer, root)
		return projection, if projection then { 0, 0, projection.width, projection.height } else nil
	end

	-- ------------------------------------------------------------ GuiService

	engine.methods("GuiService", {
		-- Only the top bar: "GetInsetArea also accounts for device cutouts", this one does not.
		GetGuiInset = function(peer)
			return Vector2.new(0, topBarHeight(peer)), Vector2.zero
		end,
		GetInsetArea = function(peer, _, insets)
			local x, y, width, height = Screens.area(peer, insets)
			return Rect.new(x, y, x + width, y + height)
		end,
	})
	engine.getters("GuiService", {
		TopbarInset = function(peer)
			local x, _, width, height = Screens.area(peer, ScreenInsets.TopbarSafeInsets)
			return Rect.new(x, 0, x + width, height)
		end,
	})

	return Screens
end
