-- The promises of the simulated engine, one small check each: values worked out by hand or taken from the Roblox
-- documentation. Functions given to on(peer, ...) are written like normal Roblox scripts. Run from the project root:
--   rosim tests/engine.spec.luau
local function load(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end
local T = load("sim/lib/testkit.luau")
local Engine = load("sim/lib/engine/init.luau")
local test, check, near, equal = T.test, T.check, T.near, T.equal

-- Runs a function as that peer, with the globals its scripts have.
local function on(peer, callback, ...)
	return peer:exec(function(env, ...)
		return setfenv(callback, env)(...)
	end, ...)
end

local function expectError(pattern, callback, ...)
	local ok, message = pcall(callback, ...)
	check(not ok, `expected an error with "{pattern}"`)
	check(string.find(tostring(message), pattern, 1, true), `expected "{pattern}", got "{message}"`)
end

-- Everything a script reported, for sessions that must stay silent.
local function silent(session)
	for _, list in { session.errors, session.warnings } do
		if list[1] then
			error(`{list[1].peer}: {list[1].message}`, 2)
		end
	end
end

local function hasWarning(session, pattern)
	for _, entry in session.warnings do
		if string.find(entry.message, pattern, 1, true) then
			return true
		end
	end
	return false
end

-- A place with one script on each side. Options: server, client, module (sources) and those of Engine.launch.
local function launch(options)
	options = options or {}
	local scripts, clientScripts, shared = {}, {}, {}
	if options.server then
		table.insert(scripts, { c = "Script", n = "Main", p = { Source = options.server } })
	end
	if options.client then
		table.insert(clientScripts, { c = "LocalScript", n = "Client", p = { Source = options.client } })
	end
	for name, source in options.modules or {} do
		table.insert(shared, { c = "ModuleScript", n = name, p = { Source = source } })
	end
	options.latency = options.latency or 0.05
	options.place = {
		k = {
			{ c = "ServerScriptService", k = scripts },
			{ c = "ReplicatedStorage", k = shared },
			{ c = "StarterPlayer", k = { { c = "StarterPlayerScripts", k = clientScripts } } },
			{
				c = "Workspace",
				k = {
					{ c = "Part", n = "Floor", p = { Size = { "Vector3", 100, 1, 100 }, Anchored = true } },
					{
						c = "SpawnLocation",
						p = { CFrame = { "CFrame", 5, 1, 5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Anchored = true },
					},
				},
			},
		},
	}
	return Engine.launch(options)
end

local plain = launch() -- shared by the tests that only need a server
local server = plain.server

local function close(actual, x, y, z, label)
	check(
		math.abs(actual.X - x) < 1e-4 and math.abs(actual.Y - y) < 1e-4 and math.abs(actual.Z - z) < 1e-4,
		`{label or "vector"}: expected {x}, {y}, {z}, got {actual}`
	)
end

----------------------------------------------------------------------------------------------------------------------
-- Datatypes

test("typeof returns Roblox's names", function()
	on(server, function()
		for name, value in
			{
				Vector3 = Vector3.new(),
				Vector2 = Vector2.new(),
				CFrame = CFrame.new(),
				Color3 = Color3.new(),
				UDim = UDim.new(),
				UDim2 = UDim2.new(),
				Rect = Rect.new(0, 0, 1, 1),
				Ray = Ray.new(Vector3.zero, Vector3.zAxis),
				Region3 = Region3.new(Vector3.zero, Vector3.one),
				NumberRange = NumberRange.new(1),
				NumberSequence = NumberSequence.new(1),
				NumberSequenceKeypoint = NumberSequenceKeypoint.new(0, 1),
				ColorSequence = ColorSequence.new(Color3.new()),
				ColorSequenceKeypoint = ColorSequenceKeypoint.new(0, Color3.new()),
				BrickColor = BrickColor.new("Bright red"),
				TweenInfo = TweenInfo.new(),
				Font = Font.fromEnum(Enum.Font.Gotham),
				DateTime = DateTime.now(),
				Random = Random.new(1),
				PhysicalProperties = PhysicalProperties.new(Enum.Material.Ice),
				RaycastParams = RaycastParams.new(),
				OverlapParams = OverlapParams.new(),
				Content = Content.none,
				EnumItem = Enum.Material.Grass,
				Enum = Enum.Material,
				Enums = Enum,
				Instance = Instance.new("Folder"),
				RBXScriptSignal = workspace.ChildAdded,
				RBXScriptConnection = workspace.ChildAdded:Connect(print),
				table = {},
				number = 1,
			}
		do
			equal(typeof(value), name)
		end
	end)
end)

test("Vector3 and Vector2", function()
	on(server, function()
		local a = Vector3.new(3, 4, 0)
		equal(a.Magnitude, 5)
		close(a.Unit, 0.6, 0.8, 0)
		equal(a:Dot(Vector3.new(1, 2, 3)), 11)
		equal(Vector3.xAxis:Cross(Vector3.yAxis), Vector3.zAxis)
		equal(a:Lerp(Vector3.zero, 0.5), Vector3.new(1.5, 2, 0))
		equal(a * 2 + Vector3.one - Vector3.new(1, 0, 0) / 1, Vector3.new(6, 9, 1))
		equal(tostring(Vector3.new(1, 2.5, -3)), "1, 2.5, -3")
		check(a:FuzzyEq(Vector3.new(3, 4, 1e-6)), "FuzzyEq")
		near(Vector3.xAxis:Angle(Vector3.yAxis), math.pi / 2, 1e-6, "angle")
		near(Vector3.xAxis:Angle(Vector3.zAxis, Vector3.yAxis), -math.pi / 2, 1e-6, "signed angle")
		equal(Vector3.new(-1.5, 2.5, 0):Abs(), Vector3.new(1.5, 2.5, 0))
		equal(Vector3.new(1, 5, 3):Min(Vector3.new(2, 4, 9)), Vector3.new(1, 4, 3))
		equal(Vector3.fromNormalId(Enum.NormalId.Front), Vector3.new(0, 0, -1))
		local b = Vector2.new(6, 8)
		equal(b.Magnitude, 10)
		equal(b:Cross(Vector2.new(1, 0)), -8)
		equal(b:Lerp(Vector2.zero, 0.25), Vector2.new(4.5, 6))
		equal(tostring(b * Vector2.new(2, 0.5)), "12, 4")
		check(rawequal(a, a) and a == Vector3.new(3, 4, 0) and b == Vector2.new(6, 8), "equality")
	end)
end)

test("CFrame: turning, composing, spaces", function()
	on(server, function()
		local quarter = CFrame.Angles(0, math.pi / 2, 0)
		close(quarter * Vector3.new(0, 0, -1), -1, 0, 0, "a left turn")
		close(quarter.LookVector, -1, 0, 0)
		close(quarter.RightVector, 0, 0, -1)
		local at = CFrame.new(10, 0, 0) * quarter
		close((at * CFrame.new(0, 0, -5)).Position, 5, 0, 0, "five studs ahead")
		close(at:PointToObjectSpace(Vector3.new(5, 0, 0)), 0, 0, -5)
		close(at:PointToWorldSpace(Vector3.new(0, 0, -5)), 5, 0, 0)
		close(at:VectorToWorldSpace(Vector3.new(0, 0, -5)), -5, 0, 0)
		close(at:VectorToObjectSpace(Vector3.new(-5, 0, 0)), 0, 0, -5)
		check((at * at:Inverse()):FuzzyEq(CFrame.identity), "inverse")
		check(at:ToWorldSpace(at:ToObjectSpace(CFrame.new(1, 2, 3))):FuzzyEq(CFrame.new(1, 2, 3)), "spaces")
		equal((at + Vector3.new(0, 1, 0)).Y, 1)
		-- XYZ applies Z first, then Y, then X; YXZ (fromOrientation) Z, X, Y.
		close(CFrame.Angles(math.pi / 2, math.pi / 2, 0) * Vector3.zAxis, 1, 0, 0, "order XYZ")
		close(CFrame.fromOrientation(math.pi / 2, math.pi / 2, 0) * Vector3.zAxis, 0, -1, 0, "order YXZ")
		check(CFrame.fromEulerAnglesXYZ(1, 2, 3):FuzzyEq(CFrame.Angles(1, 2, 3)), "XYZ")
		check(
			CFrame.fromEulerAngles(1, 2, 3, Enum.RotationOrder.YXZ):FuzzyEq(CFrame.fromOrientation(1, 2, 3)),
			"named order"
		)
	end)
end)

test("CFrame: constructors and taking apart", function()
	on(server, function()
		local look = CFrame.lookAt(Vector3.new(1, 2, 3), Vector3.new(11, 2, 3))
		close(look.LookVector, 1, 0, 0)
		close(look.RightVector, 0, 0, 1)
		close(look.UpVector, 0, 1, 0)
		close(CFrame.lookAlong(Vector3.zero, Vector3.new(0, 0, 2)).RightVector, -1, 0, 0)
		local half = math.sqrt(0.5)
		check(CFrame.new(0, 0, 0, 0, half, 0, half):FuzzyEq(CFrame.Angles(0, math.pi / 2, 0)), "quaternion")
		check(
			CFrame.fromAxisAngle(Vector3.yAxis, math.pi / 2):FuzzyEq(CFrame.Angles(0, math.pi / 2, 0)),
			"axis and angle"
		)
		check(
			CFrame.fromMatrix(Vector3.zero, look.XVector, look.YVector):FuzzyEq(look.Rotation),
			"fromMatrix works out Z"
		)
		local axis, angle = CFrame.Angles(0, 1.2, 0):ToAxisAngle()
		close(axis, 0, 1, 0)
		near(angle, 1.2, 1e-5, "angle")
		local x, y, z = CFrame.fromOrientation(0.3, -2, 1):ToOrientation()
		close(Vector3.new(x, y, z), 0.3, -2, 1, "ToOrientation")
		x, y, z = CFrame.Angles(0.3, -1, 2):ToEulerAnglesXYZ()
		close(Vector3.new(x, y, z), 0.3, -1, 2, "ToEulerAnglesXYZ")
		equal(tostring(CFrame.new(1, 2, 3)), "1, 2, 3, 1, 0, 0, 0, 1, 0, 0, 0, 1")
		equal(select("#", look:GetComponents()), 12)
		equal(CFrame.new(1, 2, 3), CFrame.new(Vector3.new(1, 2, 3)))
		local middle = CFrame.new():Lerp(CFrame.new(10, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), 0.5)
		close(middle.Position, 5, 0, 0)
		close(middle.LookVector, -half, 0, -half, "half of the turn")
	end)
end)

test("Color3, UDim2, Rect, ranges and sequences", function()
	on(server, function()
		local orange = Color3.fromRGB(255, 128, 0)
		near(orange.G, 128 / 255, 1e-6, "green")
		equal(orange:ToHex(), "ff8000")
		equal(Color3.fromHex("#FF8000"), orange)
		equal(Color3.fromHSV(1 / 3, 1, 1), Color3.new(0, 1, 0))
		local hue, saturation, value = Color3.fromRGB(0, 0, 128):ToHSV()
		near(hue, 2 / 3, 1e-5, "hue")
		equal(saturation, 1)
		near(value, 128 / 255, 1e-5, "value")
		equal(Color3.new(0, 0, 0):Lerp(Color3.new(1, 0.5, 0), 0.5), Color3.new(0.5, 0.25, 0))

		equal(UDim2.new(0.5, 10, 1, -20) + UDim2.fromOffset(5, 5), UDim2.new(0.5, 15, 1, -15))
		equal(tostring(UDim2.new(0.5, 10, 0, 20)), "{0.5, 10}, {0, 20}")
		equal(UDim2.fromScale(0, 1):Lerp(UDim2.fromOffset(100, 0), 0.5), UDim2.new(0, 50, 0.5, 0))
		equal(UDim2.new(UDim.new(1, 2), UDim.new(3, 4)).Height, UDim.new(3, 4))
		equal(Rect.new(10, 20, 40, 100).Width, 30)
		equal(Rect.new(Vector2.new(0, 0), Vector2.new(4, 2)).Max, Vector2.new(4, 2))

		equal(NumberRange.new(5).Max, 5)
		expectError("invalid range", NumberRange.new, 2, 1)
		equal(#NumberSequence.new(0, 1).Keypoints, 2)
		equal(NumberSequence.new(3).Keypoints[2].Value, 3)
		expectError(
			"must",
			NumberSequence.new,
			{ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 1) }
		)
		equal(ColorSequence.new(orange).Keypoints[2].Value, orange)
		equal(Region3.new(Vector3.zero, Vector3.new(4, 6, 8)).CFrame.Position, Vector3.new(2, 3, 4))
		equal(Region3.new(Vector3.one, Vector3.new(5, 5, 5)):ExpandToGrid(4).Size, Vector3.new(8, 8, 8))
	end)
end)

test("BrickColor, TweenInfo, Font, DateTime, Random, materials", function()
	on(server, function()
		equal(BrickColor.new("Bright red").Color, Color3.fromRGB(196, 40, 28))
		equal(BrickColor.new("Bright red").Number, 21)
		local info = TweenInfo.new()
		equal(`{info.Time} {info.EasingStyle.Name} {info.EasingDirection.Name}`, "1 Quad Out")
		equal(`{info.RepeatCount} {info.Reverses} {info.DelayTime}`, "0 false 0")
		equal(Font.fromEnum(Enum.Font.GothamBold).Weight, Enum.FontWeight.Bold)
		equal(Font.fromName("Montserrat").Family, "rbxasset://fonts/families/Montserrat.json")
		equal(DateTime.fromUnixTimestamp(0):ToIsoDate(), "1970-01-01T00:00:00Z")
		equal(DateTime.fromUniversalTime(2027, 1, 1).UnixTimestamp, 1798761600)
		equal(DateTime.fromIsoDate("2027-01-01T12:30:00Z"):ToUniversalTime().Minute, 30)
		local first, second = Random.new(7), Random.new(7)
		local seen = {}
		for _ = 1, 200 do
			local number = first:NextInteger(1, 3)
			equal(number, second:NextInteger(1, 3), "same seed, same numbers")
			seen[number] = true
		end
		check(seen[1] and seen[2] and seen[3] and not seen[0] and not seen[4], "both ends are included")
		equal(first:Clone():NextNumber(), first:NextNumber(), "clone")
		near(first:NextUnitVector().Magnitude, 1, 1e-5, "unit vector")
		equal(PhysicalProperties.new(0.5, 5, 0.25).Friction, 2, "limited to 0..2")
	end)
end)

test("enums", function()
	on(server, function()
		equal(tostring(Enum.Material.Grass), "Enum.Material.Grass")
		equal(Enum.Material.Grass.Value, 1280)
		equal(Enum.Material.Grass.EnumType, Enum.Material)
		equal(Enum.Material:FromValue(1280), Enum.Material.Grass)
		equal(Enum.Material:FromName("Grass"), Enum.Material.Grass)
		equal(Enum.Material:FromName("Pudding"), nil)
		check(Enum.Material.Grass:IsA("Material"), "IsA")
		check(#Enum.KeyCode:GetEnumItems() > 100, "items")
		expectError('Pudding is not a valid member of "Enum.Material"', function()
			return Enum.Material.Pudding
		end)
		expectError("Puddings is not a valid member of", function()
			return Enum.Puddings
		end)
	end)
end)

----------------------------------------------------------------------------------------------------------------------
-- Instances

test("properties: types are checked, some are converted", function()
	on(server, function()
		local part = Instance.new("Part")
		part.Parent = workspace
		equal(part.Size, Vector3.new(4, 1.2, 2), "the size of a new part")
		equal(part.Material, Enum.Material.Plastic)
		part.Material = "Grass" :: any
		equal(part.Material, Enum.Material.Grass)
		part.Material = 1536 :: any
		equal(part.Material, Enum.Material.Ice == part.Material and part.Material)
		local label = Instance.new("TextLabel")
		label.Text = 12 :: any
		equal(label.Text, "12", "a number becomes a text")
		label.ZIndex = 2.6
		equal(label.ZIndex % 1, 0, "whole numbers")
		part.Position = Vector3.new(1, 2, 3)
		equal(part.CFrame.Position, Vector3.new(1, 2, 3))
		part.Orientation = Vector3.new(0, 90, 0)
		close(part.CFrame.LookVector, -1, 0, 0)
		expectError('Foo is not a valid member of Part "Workspace.Part"', function()
			return part.Foo
		end)
		expectError('Foo is not a valid member of Part "Workspace.Part"', function()
			part.Foo = 1
		end)
		expectError("Vector3 expected, got number", function()
			part.Size = 5
		end)
		expectError("ClassName", function()
			part.ClassName = "Seat"
		end)
		expectError("Unable to create an Instance of type", Instance.new, "Pudding")
		expectError("Unable to create an Instance of type", Instance.new, "BasePart")
		expectError("not a valid Service name", game.GetService, game, "PuddingService")
		part:Destroy()
	end)
end)

test("every class that scripts may create has readable defaults", function()
	local names = {}
	for name, class in host.jsonDecode(host.readFile("sim/data/api.json")).classes do
		if not string.find(class.t or "", "N", 1, true) then
			table.insert(names, name)
		end
	end
	check(#names > 100, "the list of classes looks too short")
	on(server, function()
		for _, name in names do
			local ok, message = pcall(Instance.new, name)
			check(ok, `{name}: {message}`)
		end
		equal(Instance.new("UISizeConstraint").MaxSize, Vector2.new(math.huge, math.huge), "no limit")
	end)
end)

test("the tree: finding, order, names, cycles", function()
	on(server, function()
		local root = Instance.new("Folder")
		root.Name = "Root"
		for _, name in { "B", "A", "B" } do
			local child = Instance.new("Folder")
			child.Name = name
			child.Parent = root
		end
		local part = Instance.new("Part", root.A)
		equal(root:GetChildren()[1].Name .. root:GetChildren()[2].Name, "BA", "in the order they came")
		equal(#root:GetDescendants(), 4)
		equal(root:FindFirstChild("B"), root:GetChildren()[1])
		equal(root:FindFirstChild("Part"), nil)
		equal(root:FindFirstChild("Part", true), part)
		equal(root:FindFirstChildOfClass("BasePart"), nil)
		equal(root:FindFirstChildWhichIsA("BasePart", true), part)
		equal(part:FindFirstAncestor("Root"), root)
		equal(part:FindFirstAncestorOfClass("Folder"), root.A)
		equal(part:GetFullName(), "Root.A.Part")
		check(part:IsDescendantOf(root) and root:IsAncestorOf(part) and part:IsA("PVInstance"), "relations")
		expectError("circular", function()
			root.Parent = root.A
		end)
		expectError("own parent", function()
			root.Parent = root
		end)
		local a = root.A
		a:Destroy()
		equal(a.Parent, nil)
		equal(part.Parent, nil, "descendants are destroyed too")
		expectError("The Parent property of A is locked", function()
			a.Parent = workspace
		end)
		root:ClearAllChildren()
		equal(#root:GetChildren(), 0)
	end)
end)

test("Clone keeps what belongs together", function()
	on(server, function()
		local model = Instance.new("Model")
		local inside, outside = Instance.new("Part", model), Instance.new("Part")
		local weld = Instance.new("WeldConstraint", model)
		weld.Part0, weld.Part1 = inside, outside
		inside:SetAttribute("Kind", "cup")
		inside:AddTag("Hole")
		local secret = Instance.new("Folder", model)
		secret.Archivable = false
		model.PrimaryPart = inside
		local copy = model:Clone()
		equal(copy.Parent, nil)
		equal(#copy:GetChildren(), 2, "not Archivable stays behind")
		equal(copy.WeldConstraint.Part0, copy.Part, "references inside follow")
		equal(copy.WeldConstraint.Part1, outside, "references outside stay")
		equal(copy.PrimaryPart, copy.Part)
		equal(copy.Part:GetAttribute("Kind"), "cup")
		check(copy.Part:HasTag("Hole"), "tags")
		equal(secret:Clone(), nil)
	end)
end)

test("attributes and tags", function()
	local session = launch()
	on(session.server, function()
		local folder = Instance.new("Folder", workspace)
		folder:SetAttribute("Speed", 5)
		folder:SetAttribute("Color", Color3.new(1, 0, 0))
		equal(folder:GetAttribute("Speed"), 5)
		equal(folder:GetAttribute("Nothing"), nil)
		folder:SetAttribute("Speed", nil)
		equal(next(folder:GetAttributes()), "Color")
		expectError("not a supported attribute type", folder.SetAttribute, folder, "List", {})
		expectError("name", folder.SetAttribute, folder, "bad name!", 1)
		local CollectionService = game:GetService("CollectionService")
		local log = {}
		CollectionService:GetInstanceAddedSignal("Coin"):Connect(function(object)
			table.insert(log, `+{object.Name}`)
		end)
		CollectionService:GetInstanceRemovedSignal("Coin"):Connect(function(object)
			table.insert(log, `-{object.Name}`)
		end)
		folder:AddTag("Coin")
		equal(CollectionService:GetTagged("Coin")[1], folder)
		folder:RemoveTag("Coin")
		local loose = Instance.new("Folder")
		loose:AddTag("Coin")
		equal(#CollectionService:GetTagged("Coin"), 0, "only what is in the game")
		task.wait()
		equal(table.concat(log, " "), "+Folder -Folder")
	end)
	silent(session)
end)

test("signals are deferred, in order, and stop on Disconnect", function()
	on(server, function()
		local log = {}
		local folder = Instance.new("Folder")
		local connection = folder.ChildAdded:Connect(function(child)
			table.insert(log, child.Name)
		end)
		folder:GetPropertyChangedSignal("Name"):Connect(function()
			table.insert(log, folder.Name)
		end)
		folder:GetAttributeChangedSignal("Score"):Once(function()
			table.insert(log, `score {folder:GetAttribute("Score")}`)
		end)
		Instance.new("Folder", folder).Name = "First"
		folder.Name = "Box"
		folder:SetAttribute("Score", 1)
		folder:SetAttribute("Score", 2)
		equal(#log, 0, "nothing runs before this thread waits")
		task.wait()
		equal(table.concat(log, ", "), "First, Box, score 2", "Once runs once and sees the present")
		Instance.new("Folder", folder)
		connection:Disconnect()
		check(not connection.Connected, "disconnected")
		task.wait()
		equal(#log, 3, "Disconnect drops what was still waiting")

		local child = Instance.new("Folder", folder)
		child.Destroying:Connect(function()
			table.insert(log, "destroying")
		end)
		child:Destroy()
		task.wait()
		equal(log[4], "destroying")

		local bindable = Instance.new("BindableEvent")
		task.delay(0.1, function()
			bindable:Fire(1, "two", { 3 })
		end)
		local one, two, three = bindable.Event:Wait()
		equal(`{one} {two} {three[1]}`, "1 two 3")
	end)
end)

test("models: pivots, bounding box, scaling", function()
	on(server, function()
		local model = Instance.new("Model")
		local a, b = Instance.new("Part", model), Instance.new("Part", model)
		a.Size, b.Size = Vector3.new(2, 2, 2), Vector3.new(2, 2, 2)
		a.Position, b.Position = Vector3.new(0, 0, 0), Vector3.new(10, 0, 0)
		local frame, size = model:GetBoundingBox()
		close(frame.Position, 5, 0, 0)
		close(size, 12, 2, 2)
		close(model:GetPivot().Position, 5, 0, 0, "the pivot starts in the middle")
		model.PrimaryPart = a
		close(model:GetPivot().Position, 0, 0, 0, "the primary part leads")
		model:PivotTo(CFrame.new(0, 5, 0) * CFrame.Angles(0, math.pi / 2, 0))
		close(a.Position, 0, 5, 0)
		close(b.Position, 0, 5, -10, "the rest turns along")
		model:ScaleTo(2)
		close(a.Size, 4, 4, 4)
		close(b.Position, 0, 5, -20)
		equal(model:GetScale(), 2)
		a.PivotOffset = CFrame.new(0, -1, 0)
		close(a:GetPivot().Position, 0, 4, 0)
	end)
end)

----------------------------------------------------------------------------------------------------------------------
-- Time and scripts

test("the scheduler runs on virtual time", function()
	on(server, function()
		local log = {}
		local start = os.clock()
		task.delay(0.2, table.insert, log, "delay")
		task.defer(table.insert, log, "defer")
		task.spawn(function()
			table.insert(log, "spawn")
			local waited = task.wait(0.1)
			check(waited >= 0.1 and waited < 0.1 + 1 / 30, `waited {waited}`)
			table.insert(log, "waited")
		end)
		local cancelled = task.delay(0.05, table.insert, log, "never")
		task.cancel(cancelled)
		table.insert(log, "end")
		task.wait(0.3)
		equal(table.concat(log, " "), "spawn end defer waited delay")
		near(os.clock() - start, 0.3, 1 / 30, "os.clock")
		local now = workspace:GetServerTimeNow()
		near(now, DateTime.now().UnixTimestampMillis / 1000, 0.01, "server time")
	end)
end)

test("RunService: the order of a frame", function()
	local session = launch()
	local client = session:addClient({ name = "Ana", fps = 30 })
	session:run(1)
	on(client, function()
		local RunService = game:GetService("RunService")
		check(RunService:IsClient() and not RunService:IsServer() and RunService:IsStudio(), "where")
		local log = {}
		RunService:BindToRenderStep("Late", Enum.RenderPriority.Last.Value, function()
			table.insert(log, "last")
		end)
		RunService:BindToRenderStep("Early", 1, function()
			table.insert(log, "first")
		end)
		for _, name in { "Heartbeat", "PreSimulation", "PreRender", "PostSimulation", "PreAnimation" } do
			RunService[name]:Connect(function()
				table.insert(log, name)
			end)
		end
		RunService.Heartbeat:Wait()
		table.clear(log)
		local dt = RunService.Heartbeat:Wait()
		near(dt, 1 / 30, 1e-6, "time since the last frame")
		local all = table.concat(log, " ")
		local expected = "first last PreRender PreAnimation PreSimulation PostSimulation Heartbeat"
		equal(all, expected)
	end)
	silent(session)
end)

test("scripts and modules", function()
	local session = launch({
		modules = {
			Counter = [[local Counter = { value = 0 } task.wait(0.1) _G.loads = (_G.loads or 0) + 1 return Counter]],
			Left = [[return require(script.Parent.Right)]],
			Right = [[return require(script.Parent.Left)]],
			Two = [[return 1, 2]],
			Broken = [[error("no luck")]],
		},
		server = [[
			local Counter = require(game.ReplicatedStorage.Counter)
			Counter.value += 1
			assert(require(game.ReplicatedStorage.Counter).value == 1 and _G.loads == 1)
			assert(script.Name == "Main" and script.Parent == game.ServerScriptService)
			workspace:SetAttribute("Done", true)
			task.spawn(function() local nothing = nil; print(nothing.field) end)
			workspace:SetAttribute("StillRunning", true)
		]],
	})
	local client = session:addClient({ name = "Ana" })
	session:run(2)
	equal(session.server.game.Workspace:GetAttribute("StillRunning"), true)
	equal(#session.errors, 1)
	check(
		string.find(session.errors[1].message, "attempt to index nil with 'field'", 1, true),
		session.errors[1].message
	)
	check(string.find(session.errors[1].script, "Main", 1, true), "the error names its script")
	on(client, function()
		equal(require(game.ReplicatedStorage.Counter).value, 0, "every peer has its own modules")
		expectError("experienced an error while loading", require, game.ReplicatedStorage.Left)
	end)
	check(string.find(session.errors[2].message, "required recursively", 1, true), session.errors[2].message)
	on(session.server, function()
		expectError("Module code did not return exactly one value", require, game.ReplicatedStorage.Two)
		expectError(
			"Requested module experienced an error while loading",
			require,
			game.ReplicatedStorage.Broken
		)
	end)
end)

test("a script that never waits is stopped, the others go on", function()
	local session = launch({ server = "while true do end", scriptTimeout = 0.2 })
	session:run(0.5)
	equal(#session.errors, 1)
	check(string.find(session.errors[1].message, "Script timeout", 1, true), session.errors[1].message)
end)

test("WaitForChild", function()
	local session = launch()
	on(session.server, function()
		task.delay(1, function()
			Instance.new("Folder", workspace).Name = "Later"
		end)
		equal(workspace:WaitForChild("Later").Name, "Later")
		local start = os.clock()
		equal(workspace:WaitForChild("Never", 0.5), nil)
		near(os.clock() - start, 0.5, 0.05, "timeout")
		task.spawn(workspace.WaitForChild, workspace, "Never")
		task.wait(5.5)
	end)
	check(
		hasWarning(session, "Infinite yield possible on 'Workspace:WaitForChild(\"Never\")'"),
		"the well known warning"
	)
end)

test("tweens", function()
	on(server, function()
		local TweenService = game:GetService("TweenService")
		local part = Instance.new("Part", workspace)
		part.Transparency = 0
		local tween =
			TweenService:Create(part, TweenInfo.new(1, Enum.EasingStyle.Linear), { Transparency = 1 })
		tween:Play()
		task.wait(0.5)
		near(part.Transparency, 0.5, 0.05, "half way")
		equal(tween.Completed:Wait(), Enum.PlaybackState.Completed)
		equal(part.Transparency, 1)
		near(TweenService:GetValue(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), 0.75, 1e-6, "Quad")
		near(TweenService:GetValue(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), 0.25, 1e-6, "Quad")
		near(
			TweenService:GetValue(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
			0.146447,
			1e-5,
			"Sine"
		)
		near(
			TweenService:GetValue(0.25, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			0.472656,
			1e-4,
			"Bounce"
		)
		near(
			TweenService:GetValue(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			-0.046451,
			1e-4,
			"Back"
		)

		local long = TweenInfo.new(1, Enum.EasingStyle.Linear)
		local first = TweenService:Create(part, long, { Transparency = 0 })
		first:Play()
		task.wait(0.2)
		local ended = nil
		first.Completed:Once(function(state)
			ended = state
		end)
		TweenService:Create(part, long, { Transparency = 0.5 }):Play()
		task.wait(0.1)
		equal(ended, Enum.PlaybackState.Cancelled, "a newer tween of the same property wins")
		local back = TweenService:Create(
			part,
			TweenInfo.new(0.1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 1, true),
			{
				Size = Vector3.new(8, 8, 8),
			}
		)
		local size = part.Size
		local start = os.clock()
		back:Play()
		back.Completed:Wait()
		near(os.clock() - start, 0.4, 0.05, "there and back, twice")
		equal(part.Size, size)
		expectError(
			"no property named 'Pudding'",
			TweenService.Create,
			TweenService,
			part,
			long,
			{ Pudding = 1 }
		)
		part:Destroy()
	end)
end)

----------------------------------------------------------------------------------------------------------------------
-- Several peers

test("replication: order, delay, one way", function()
	local session = launch({ latency = 0.1 })
	local ana = session:addClient({ name = "Ana", latency = 0.1 })
	session:run(1)
	on(session.server, function()
		local folder = Instance.new("Folder")
		folder.Name = "Box"
		folder:SetAttribute("Size", 3)
		Instance.new("IntValue", folder).Value = 7
		folder.Parent = workspace
		folder:AddTag("Seen")
		Instance.new("Folder", game.ServerStorage).Name = "Secret"
	end)
	equal(ana.game.Workspace:FindFirstChild("Box"), nil, "not at once")
	session:run(0.2)
	local box = ana.game.Workspace:FindFirstChild("Box")
	check(box and box:FindFirstChild("Value") and box.Value.Value == 7, "arrives with its children")
	check(box:GetAttribute("Size") == 3 and box:HasTag("Seen"), "attributes and tags")
	equal(ana.game:GetService("ServerStorage"):FindFirstChild("Secret"), nil, "the server keeps its secrets")

	on(ana, function()
		workspace.Box.Value.Value = 99
		Instance.new("Folder", workspace).Name = "Mine"
	end)
	session:run(0.3)
	equal(session.server.game.Workspace.Box.Value.Value, 7, "clients change only their own copy")
	equal(session.server.game.Workspace:FindFirstChild("Mine"), nil)

	-- A property that changes together with an event has arrived when the event does.
	on(session.server, function()
		local event = Instance.new("RemoteEvent", game.ReplicatedStorage)
		event.Name = "News"
		workspace.Box.Value.Value = 8
		event:FireAllClients("ready")
		workspace.Box.Parent = game.ReplicatedStorage
	end)
	local seen
	on(ana, function()
		game.ReplicatedStorage:WaitForChild("News").OnClientEvent:Connect(function()
			local value = game:FindFirstChild("Box", true).Value.Value
			seen = value
		end)
	end)
	session:run(0.3)
	equal(seen, 8)
	equal(box.Parent, ana.game.ReplicatedStorage, "moves along")
	on(session.server, function()
		game.ReplicatedStorage.Box:Destroy()
	end)
	session:run(0.3)
	equal(box.Parent, nil, "is destroyed along")
	silent(session)
end)

test("a client that joins late finds everything as it is", function()
	local session = launch({
		client = [[
			assert(game:IsLoaded() or game.Loaded:Wait() == nil)
			script:SetAttribute("Saw", workspace.State:GetAttribute("Phase") .. #game.Players:GetPlayers())
		]],
	})
	session:addClient({ name = "Ana" })
	on(session.server, function()
		local state = Instance.new("Folder", workspace)
		state.Name = "State"
		state:SetAttribute("Phase", "Loading")
	end)
	session:run(5)
	on(session.server, function()
		workspace.State:SetAttribute("Phase", "Podium")
		workspace.Floor.Color = Color3.new(1, 0, 0)
		workspace.Floor.CFrame *= CFrame.new(0, 3, 0)
	end)
	session:run(1)
	local bo = session:addClient({ name = "Bo" })
	session:run(2)
	equal(bo.player.PlayerScripts.Client:GetAttribute("Saw"), "Podium2")
	equal(bo.game.Workspace.Floor.Position.Y, 3)
	equal(bo.game.Workspace.Floor.Color.R, 1)
	silent(session)
end)

test("remotes: how arguments travel", function()
	local session = launch()
	local ana = session:addClient({ name = "Ana" })
	local got
	on(session.server, function()
		local event = Instance.new("RemoteEvent", game.ReplicatedStorage)
		event.OnServerEvent:Connect(function(player, ...)
			got = table.pack(player, ...)
		end)
		local ask = Instance.new("RemoteFunction", game.ReplicatedStorage)
		ask.OnServerInvoke = function(player, number)
			if number == 0 then
				error("zero!")
			end
			return number * 2, player.Name
		end
	end)
	session:run(1)
	local function send(...)
		got = nil
		on(ana, function(...)
			game.ReplicatedStorage.RemoteEvent:FireServer(...)
		end, ...)
		session:run(0.3)
		return got
	end
	local sent = { list = { 1, 2 } }
	local result = send(sent, "text", nil, 5)
	equal(result[1], session.server.game.Players.Ana, "the player comes first")
	check(result[2] ~= sent and result[2].list[2] == 2, "tables are copied")
	equal(`{result.n} {result[4]} {result[5]}`, "5 nil 5", "nil in between stays")
	equal(send(function() end)[2], nil, "functions become nil")
	local class = setmetatable({ name = "x" }, { __index = { hidden = 1 } })
	equal(send(class)[2].hidden, nil, "metatables are lost")
	equal(next(send({ [ana.game.Workspace.Floor] = 1 })[2]), "Workspace.Floor" and next(got[2]), "keys")
	equal(type(next(got[2])), "string", "keys become strings")
	equal(send(ana.game.Workspace.Floor)[2], session.server.game.Workspace.Floor, "instances meet their twin")
	local unknown = on(ana, function()
		return Instance.new("Folder", workspace)
	end)
	equal(send(unknown)[2], nil, "what only the client has becomes nil")
	equal(buffer.readu8(send(buffer.fromstring("A"))[2], 0), 65)
	check(not hasWarning(session, "mixed table"), "nothing wrong yet")
	equal(#send({ 1, 2, name = "mixed" })[2], 2)
	check(hasWarning(session, "mixed table"), "mixed tables are reported")

	on(ana, function()
		local ask = game.ReplicatedStorage.RemoteFunction
		local start = os.clock()
		local double, name = ask:InvokeServer(21)
		equal(`{double} {name}`, "42 Ana")
		check(os.clock() - start >= 0.1, "there and back takes time")
		expectError("zero!", ask.InvokeServer, ask, 0)
		expectError("can only be called from the server", function()
			game.ReplicatedStorage.RemoteEvent:FireAllClients()
		end)
	end)
	on(session.server, function()
		expectError("can only be called from the client", function()
			game.ReplicatedStorage.RemoteEvent:FireServer()
		end)
	end)
end)

test("remotes: waiting for a listener, limits", function()
	local session = launch({ loss = 0 })
	local ana = session:addClient({ name = "Ana" })
	on(session.server, function()
		Instance.new("RemoteEvent", game.ReplicatedStorage)
		Instance.new("UnreliableRemoteEvent", game.ReplicatedStorage)
	end)
	session:run(1)
	on(session.server, function()
		for number = 1, 3 do
			game.ReplicatedStorage.RemoteEvent:FireAllClients(number)
		end
	end)
	session:run(0.5)
	local list, small, large = {}, 0, 0
	on(ana, function()
		game.ReplicatedStorage.RemoteEvent.OnClientEvent:Connect(function(number)
			table.insert(list, number)
		end)
		game.ReplicatedStorage.UnreliableRemoteEvent.OnClientEvent:Connect(function(data)
			if buffer.len(data) > 900 then
				large += 1
			else
				small += 1
			end
		end)
	end)
	session:run(0.1)
	equal(table.concat(list, " "), "1 2 3", "events wait for their listener, in order")
	on(session.server, function()
		local event = game.ReplicatedStorage.UnreliableRemoteEvent
		event:FireAllClients(buffer.create(800))
		event:FireAllClients(buffer.create(1100))
	end)
	session:run(0.3)
	equal(`{small} {large}`, "1 0", "nothing above 1000 bytes gets through")
	check(hasWarning(session, "exceeds the limit of 1000 bytes"), "and it is said")
	on(ana, function()
		for _ = 1, 600 do
			game.ReplicatedStorage.RemoteEvent:FireServer()
		end
	end)
	session:run(1)
	check(hasWarning(session, "more than 500 times"), "too many calls a second")
end)

test("unreliable events get lost, the others never", function()
	local session = launch({ loss = 0.3, seed = 3 })
	local ana = session:addClient({ name = "Ana" })
	local counts = { RemoteEvent = 0, UnreliableRemoteEvent = 0 }
	on(session.server, function()
		for class in counts do
			Instance.new(class, game.ReplicatedStorage)
		end
	end)
	session:run(1)
	on(ana, function()
		for class in counts do
			game.ReplicatedStorage[class].OnClientEvent:Connect(function()
				counts[class] += 1
			end)
		end
	end)
	on(session.server, function()
		for _ = 1, 200 do
			for class in counts do
				game.ReplicatedStorage[class]:FireAllClients()
			end
			task.wait()
		end
	end)
	session:run(1)
	equal(counts.RemoteEvent, 200)
	near(counts.UnreliableRemoteEvent, 140, 25, "about 30 % are lost")
end)

test("players and characters", function()
	local session = launch({
		server = [[
			local Players = game:GetService("Players")
			Players.PlayerAdded:Connect(function(player)
				local stats = Instance.new("Folder", player)
				stats.Name = "leaderstats"
				player.CharacterAdded:Connect(function(character)
					player:SetAttribute("Spawns", (player:GetAttribute("Spawns") or 0) + 1)
				end)
			end)
			Players.PlayerRemoving:Connect(function(player)
				workspace:SetAttribute("Left", player.Name)
			end)
		]],
	})
	local ana = session:addClient({ name = "Ana", userId = 101 })
	local bo = session:addClient({ name = "Bo", userId = 102 })
	session:run(2)
	on(session.server, function()
		local Players = game:GetService("Players")
		local player = Players:GetPlayerByUserId(101)
		equal(player, Players.Ana)
		equal(player:GetAttribute("Spawns"), 1)
		local character = player.Character
		equal(Players:GetPlayerFromCharacter(character), player)
		check(
			character.Humanoid:IsA("Humanoid") and character.PrimaryPart.Name == "HumanoidRootPart",
			"a body"
		)
		equal(character.Humanoid.RigType, Enum.HumanoidRigType.R15)
		check(character:FindFirstChild("LeftUpperArm") ~= nil, "R15 parts")
		equal(Players.LocalPlayer, nil)
		character:PivotTo(CFrame.new(20, 5, 20))
		player:LoadCharacterAsync()
		check(player.Character ~= character, "a new body")
	end)
	session:run(0.5)
	on(ana, function()
		local Players = game:GetService("Players")
		equal(Players.LocalPlayer.Name, "Ana")
		equal(#Players:GetPlayers(), 2)
		check(Players.Bo.Character ~= nil, "sees the others")
		check(Players.LocalPlayer:FindFirstChild("PlayerGui") ~= nil, "PlayerGui")
		equal(Players.Bo:FindFirstChild("PlayerGui"), nil, "that of others is hidden")
		check(Players.Bo:FindFirstChild("leaderstats") ~= nil, "leaderstats")
		local humanoid = Players.LocalPlayer.Character.Humanoid
		local from = humanoid.RootPart.Position
		humanoid:MoveTo(from + Vector3.new(16, 0, 0))
		check(humanoid.MoveToFinished:Wait(), "arrived")
		near(humanoid.RootPart.Position.X - from.X, 16, 1, "walked")
	end)
	session:removeClient(bo)
	session:run(0.5)
	equal(session.server.game.Workspace:GetAttribute("Left"), "Bo")
	on(ana, function()
		equal(#game.Players:GetPlayers(), 1)
		equal(workspace:FindFirstChild("Bo"), nil)
	end)
	on(session.server, function()
		game.Players.Ana:Kick("bye")
	end)
	session:run(1)
	equal(#session.clients, 0)
	silent(session)
end)

test("clocks: every client is a little off, GetServerTimeNow is not", function()
	local session = launch()
	local ana = session:addClient({ name = "Ana", clockSkew = 0.004 })
	session:run(3)
	local mine = on(ana, function()
		return workspace:GetServerTimeNow()
	end)
	local theirs = on(session.server, function()
		return workspace:GetServerTimeNow()
	end)
	near(mine - theirs, 0.004, 0.003, "difference")
end)

----------------------------------------------------------------------------------------------------------------------
-- The world

test("rays and overlaps", function()
	on(server, function()
		local folder = Instance.new("Folder", workspace)
		local function part(shape, position, size)
			local new = Instance.new("Part")
			new.Shape, new.Position, new.Size, new.Anchored = shape, position, size, true
			new.Parent = folder
			return new
		end
		local block = part(Enum.PartType.Block, Vector3.new(0, 105, 0), Vector3.new(4, 2, 4))
		local ball = part(Enum.PartType.Ball, Vector3.new(20, 105, 0), Vector3.new(4, 4, 4))
		local down = Vector3.new(0, -50, 0)
		local hit = workspace:Raycast(Vector3.new(1, 120, 1), down)
		equal(hit.Instance, block)
		close(hit.Position, 1, 106, 1)
		close(hit.Normal, 0, 1, 0)
		near(hit.Distance, 14, 1e-4, "distance")
		equal(hit.Material, Enum.Material.Plastic)
		hit = workspace:Raycast(Vector3.new(21, 120, 0), down)
		near(hit.Position.Y, 105 + math.sqrt(3), 1e-3, "a ball is round")
		equal(workspace:Raycast(Vector3.new(21.8, 120, 1.8), down), nil, "beside the ball")
		equal(workspace:Raycast(Vector3.new(0, 105, 0), down), nil, "a ray does not see what it starts in")

		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { folder }
		params.FilterType = Enum.RaycastFilterType.Exclude
		equal(workspace:Raycast(Vector3.new(1, 120, 1), down, params), nil)
		params.FilterType = Enum.RaycastFilterType.Include
		equal(workspace:Raycast(Vector3.new(1, 120, 1), down, params).Instance, block)
		block.CanQuery = false
		equal(
			workspace:Raycast(Vector3.new(1, 120, 1), down, params).Instance,
			block,
			"only without CanCollide"
		)
		block.CanCollide = false
		equal(workspace:Raycast(Vector3.new(1, 120, 1), down, params), nil, "CanQuery")
		block.CanQuery = true

		equal(workspace:GetPartBoundsInBox(CFrame.new(3, 105, 0), Vector3.new(4, 1, 1))[1], block)
		equal(#workspace:GetPartBoundsInBox(CFrame.new(10, 105, 0), Vector3.new(4, 1, 1)), 0)
		equal(workspace:GetPartBoundsInRadius(Vector3.new(24, 105, 0), 3)[1], ball)
		local probe = part(Enum.PartType.Block, Vector3.new(0, 107, 0), Vector3.new(1, 3, 1))
		equal(workspace:GetPartsInPart(probe)[1], block)
		local cast = workspace:Spherecast(Vector3.new(-10, 105, 0), 1, Vector3.new(20, 0, 0))
		near(cast.Distance, 7, 0.05, "spherecast")

		local above = Vector3.new(300.5, 120, 0)
		probe.Position = Vector3.new(300, 100, 0)
		equal(workspace:Raycast(above, down).Instance, probe, "a part that was moved")
		probe.Size = Vector3.new(0.5, 3, 1)
		equal(workspace:Raycast(above, down), nil, "and made smaller")
		probe.Size = Vector3.new(900, 3, 1)
		equal(workspace:Raycast(above, down).Instance, probe, "and very large")
		probe.Parent = nil
		equal(workspace:Raycast(above, down), nil, "and taken away")
		folder:Destroy()
	end)
end)

test("terrain", function()
	on(server, function()
		local terrain = workspace.Terrain
		terrain:FillBlock(CFrame.new(0, -100, 0), Vector3.new(40, 8, 40), Enum.Material.Grass)
		local region = Region3.new(Vector3.new(-4, -104, -4), Vector3.new(4, -92, 4))
		local materials, occupancy = terrain:ReadVoxels(region, 4)
		equal(materials.Size, Vector3.new(2, 3, 2))
		equal(materials[1][1][1], Enum.Material.Grass)
		equal(materials[1][3][1], Enum.Material.Air)
		equal(occupancy[1][1][1], 1)
		local hit = workspace:Raycast(Vector3.new(0, -50, 0), Vector3.new(0, -100, 0))
		equal(hit.Instance, terrain)
		equal(hit.Material, Enum.Material.Grass)
		near(hit.Position.Y, -96, 2.1, "the ground")
		materials[1][1][1] = Enum.Material.Sand
		terrain:WriteVoxels(region, 4, materials, occupancy)
		equal(terrain:ReadVoxels(region, 4)[1][1][1], Enum.Material.Sand)
		expectError("Resolution", terrain.ReadVoxels, terrain, region, 3)
		expectError("aligned", terrain.ReadVoxels, terrain, Region3.new(Vector3.zero, Vector3.one), 4)
		terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(1, 2, 3))
		equal(terrain:GetMaterialColor(Enum.Material.Grass), Color3.fromRGB(1, 2, 3))
		terrain:Clear()
		equal(workspace:Raycast(Vector3.new(0, -50, 0), Vector3.new(0, -100, 0)), nil)
	end)
end)

test("the camera", function()
	local session = launch()
	local ana = session:addClient({ name = "Ana", viewport = { 1000, 500 } })
	session:run(1)
	on(ana, function()
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 90
		camera.CFrame = CFrame.new(0, 50, 0)
		equal(camera.ViewportSize, Vector2.new(1000, 500))
		-- With 90 degrees the upper edge at a distance of 10 is 10 studs up.
		local at, visible = camera:WorldToViewportPoint(Vector3.new(0, 59, -10))
		close(at, 500, 25, 10)
		check(visible, "in the picture")
		at, visible = camera:WorldToViewportPoint(Vector3.new(5, 50, -10))
		close(at, 625, 250, 10)
		check(not select(2, camera:WorldToViewportPoint(Vector3.new(0, 50, 10))), "behind")
		local ray = camera:ViewportPointToRay(500, 0)
		close(ray.Direction, 0, math.sqrt(0.5), -math.sqrt(0.5))
		close(camera:ScreenPointToRay(500, 250 - 58).Direction, 0, 0, -1, "without the top bar")
	end)
	silent(session)
end)

test("the camera of a phone with a notch draws behind it, but its viewport leaves the notch out", function()
	local session = launch()
	local ana = session:addClient({
		name = "Ana",
		input = "Touch",
		viewport = { 844, 390 },
		safeArea = { left = 47, right = 47, bottom = 21 },
	})
	session:run(1)
	on(ana, function()
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 90
		camera.CFrame = CFrame.new(0, 50, 0)
		equal(camera.ViewportSize, Vector2.new(844 - 47 - 47, 390 - 21))
		local GuiService = game:GetService("GuiService")
		local whole = GuiService:GetInsetArea(Enum.ScreenInsets.None)
		equal(whole.Width, 844, "the whole screen")
		equal(whole.Height, 390, "the whole screen")
		equal(whole.Min.X, -47, "it begins to the left of what buttons count from")
		-- Straight ahead is the middle of the whole screen, and the 90 degrees reach from its upper to its lower edge.
		local at = camera:WorldToViewportPoint(Vector3.new(0, 50, -10))
		close(at, 422 - 47, 195, 10)
		at = camera:WorldToViewportPoint(Vector3.new(0, 59, -10))
		close(at, 422 - 47, 195 - 0.9 * 195, 10)
		close(camera:ViewportPointToRay(422 - 47, 195).Direction, 0, 0, -1, "and back")
	end)
	silent(session)
end)

test("HttpService", function()
	on(server, function()
		local HttpService = game:GetService("HttpService")
		equal(HttpService:JSONDecode('{"a":[1,2,{"b":null}]}').a[2], 2)
		equal(HttpService:JSONEncode({ 1, "x", true }), '[1,"x",true]')
		expectError("parse JSON", HttpService.JSONDecode, HttpService, "{")
		equal(#HttpService:GenerateGUID(false), 36)
		check(HttpService:GenerateGUID() ~= HttpService:GenerateGUID(), "all different")
	end)
end)

test("what is missing or forbidden says so", function()
	on(server, function()
		expectError("is not implemented in rosim", function()
			game:GetService("GroupService"):GetGroupInfoAsync(1)
		end)
		local mesh = Instance.new("MeshPart")
		expectError("MeshId", function()
			mesh.MeshId = "rbxassetid://1"
		end)
		local appearance = Instance.new("SurfaceAppearance")
		expectError("ColorMap", function()
			appearance.ColorMap = "rbxassetid://1"
		end)
	end)
end)

test("dumpScene shows what the client sees", function()
	local session = launch()
	local ana = session:addClient({ name = "Ana" })
	session:run(1)
	on(ana, function()
		workspace.Floor.LocalTransparencyModifier = 0.5
		local part = Instance.new("Part")
		part.Name, part.Transparency = "Hidden", 1
		part.Parent = workspace
	end)
	local scene = host.jsonDecode(host.jsonEncode(ana:dumpScene()))
	local names = {}
	for _, part in scene.parts do
		names[part.name] = part
	end
	near(names.Floor.transparency, 0.5, 1e-6, "transparency")
	equal(names.Hidden, nil)
	equal(scene.camera.fov, 70)
end)

test("the same seed gives the same session", function()
	local function play()
		local session = launch({ seed = 5, loss = 0.2, jitter = 0.02 })
		local ana = session:addClient({ name = "Ana" })
		local log = {}
		on(session.server, function()
			Instance.new("UnreliableRemoteEvent", game.ReplicatedStorage)
		end)
		session:run(1)
		on(ana, function()
			game.ReplicatedStorage.UnreliableRemoteEvent.OnClientEvent:Connect(function(number)
				table.insert(log, `{number}@{os.clock()}`)
			end)
		end)
		on(session.server, function()
			for number = 1, 60 do
				game.ReplicatedStorage.UnreliableRemoteEvent:FireAllClients(number)
				task.wait()
			end
		end)
		return table.concat(log, " ")
	end
	equal(play(), play())
end)

T.finish()
