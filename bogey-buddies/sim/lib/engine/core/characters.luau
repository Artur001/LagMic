--!strict
--[[
	Characters: spawning, a simple blocky R15 body, dying, and walking.

	There is no physics. The body has the usual part names, sizes and joints and stands on its spawn point; Humanoid:Move()
	and MoveTo() slide it over the ground at WalkSpeed. As in Roblox, a player's own client decides where its character is:
	what it does to the root part goes to the server and from there to the others.
]]

return function(engine, Instances, parts, models)
	local Characters = {}
	local RAW = "\0raw"
	local fail = engine.fail
	local session = engine.session
	local CFrame, Color3 = engine.datatypes.CFrame, engine.datatypes.Color3
	local Enum = engine.Enum

	-- ------------------------------------------------------------ the body

	local HIP_HEIGHT = 2
	local ROOT_HEIGHT = HIP_HEIGHT + 1 -- root centre above the ground

	-- name, size, joint: { name, parent part, position in the parent, position in the part }
	local BODY = {
		{ "LowerTorso", { 2, 0.4, 1 }, { "Root", "HumanoidRootPart", { 0, -1, 0 }, { 0, -0.2, 0 } } },
		{ "UpperTorso", { 2, 1.6, 1 }, { "Waist", "LowerTorso", { 0, 0.2, 0 }, { 0, -0.8, 0 } } },
		{ "Head", { 1.2, 1.2, 1.2 }, { "Neck", "UpperTorso", { 0, 0.8, 0 }, { 0, -0.6, 0 } } },
		{
			"LeftUpperArm",
			{ 1, 1.169, 1 },
			{ "LeftShoulder", "UpperTorso", { -1, 0.563, 0 }, { 0.5, 0.394, 0 } },
		},
		{
			"LeftLowerArm",
			{ 1, 1.052, 1 },
			{ "LeftElbow", "LeftUpperArm", { 0, -0.334, 0 }, { 0, 0.259, 0 } },
		},
		{ "LeftHand", { 1, 0.3, 1 }, { "LeftWrist", "LeftLowerArm", { 0, -0.501, 0 }, { 0, 0.125, 0 } } },
		{
			"RightUpperArm",
			{ 1, 1.169, 1 },
			{ "RightShoulder", "UpperTorso", { 1, 0.563, 0 }, { -0.5, 0.394, 0 } },
		},
		{
			"RightLowerArm",
			{ 1, 1.052, 1 },
			{ "RightElbow", "RightUpperArm", { 0, -0.334, 0 }, { 0, 0.259, 0 } },
		},
		{ "RightHand", { 1, 0.3, 1 }, { "RightWrist", "RightLowerArm", { 0, -0.501, 0 }, { 0, 0.125, 0 } } },
		{ "LeftUpperLeg", { 1, 1.217, 1 }, { "LeftHip", "LowerTorso", { -0.5, -0.2, 0 }, { 0, 0.421, 0 } } },
		{
			"LeftLowerLeg",
			{ 1, 1.193, 1 },
			{ "LeftKnee", "LeftUpperLeg", { 0, -0.401, 0 }, { 0, 0.379, 0 } },
		},
		{ "LeftFoot", { 1, 0.3, 1 }, { "LeftAnkle", "LeftLowerLeg", { 0, -0.547, 0 }, { 0, 0.101, 0 } } },
		{ "RightUpperLeg", { 1, 1.217, 1 }, { "RightHip", "LowerTorso", { 0.5, -0.2, 0 }, { 0, 0.421, 0 } } },
		{
			"RightLowerLeg",
			{ 1, 1.193, 1 },
			{ "RightKnee", "RightUpperLeg", { 0, -0.401, 0 }, { 0, 0.379, 0 } },
		},
		{ "RightFoot", { 1, 0.3, 1 }, { "RightAnkle", "RightLowerLeg", { 0, -0.547, 0 }, { 0, 0.101, 0 } } },
	}

	-- skin, shirt, trousers: so that players can be told apart in pictures
	local LOOKS = {
		{ { 234, 184, 146 }, { 64, 125, 210 }, { 52, 58, 84 } },
		{ { 141, 85, 54 }, { 236, 122, 62 }, { 74, 82, 92 } },
		{ { 255, 219, 172 }, { 82, 168, 98 }, { 96, 76, 60 } },
		{ { 98, 63, 44 }, { 240, 200, 70 }, { 60, 70, 110 } },
		{ { 198, 134, 94 }, { 190, 80, 150 }, { 70, 70, 74 } },
	}

	local function colorOf(partName, look)
		if string.find(partName, "Leg") or partName == "LowerTorso" then
			return look[3]
		elseif partName == "UpperTorso" or string.find(partName, "UpperArm") then
			return look[2]
		elseif string.find(partName, "Foot") then
			return { 40, 40, 44 }
		end
		return look[1]
	end

	local function add(peer, className, name, parent, props)
		local raw = Instances.create(peer, className)
		raw.name = name
		raw.view.Name = name
		for property, value in props or {} do
			raw.props[property] = value
		end
		Instances.applySetters(raw)
		Instances.setParent(raw, parent)
		return raw
	end

	local function position(list)
		return CFrame.new(list[1], list[2], list[3])
	end

	-- A character model without a parent; `look` picks the colours.
	function Characters.build(peer, name, look)
		local colors = LOOKS[look % #LOOKS + 1]
		local model = Instances.create(peer, "Model")
		model.name = name
		model.view.Name = name
		local built = {}
		built.HumanoidRootPart = add(peer, "Part", "HumanoidRootPart", model, {
			Size = vector.create(2, 2, 1),
			Transparency = 1,
			CanCollide = false,
		})
		for _, entry in BODY do
			local partName, size, joint = entry[1], entry[2], entry[3]
			local parent = built[joint[2]]
			local c0, c1 = position(joint[3]), position(joint[4])
			local rgb = colorOf(partName, colors)
			local part = add(peer, "Part", partName, model, {
				Size = vector.create(size[1], size[2], size[3]),
				Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
				CFrame = parent.props.CFrame * c0 * c1:Inverse(),
			})
			built[partName] = part
			add(peer, "Motor6D", joint[1], part, {
				C0 = c0,
				C1 = c1,
				Part0 = parent.instance,
				Part1 = part.instance,
			})
		end
		add(peer, "SpecialMesh", "Mesh", built.Head, {
			MeshType = Enum.MeshType.Head,
			Scale = vector.create(1.25, 1.25, 1.25),
		})
		add(
			peer,
			"Decal",
			"face",
			built.Head,
			{ Texture = "rbxasset://textures/face.png", Face = Enum.NormalId.Front }
		)
		local humanoid = add(peer, "Humanoid", "Humanoid", model, {
			HipHeight = HIP_HEIGHT,
			RigType = Enum.HumanoidRigType.R15,
			DisplayName = name,
		})
		add(peer, "Animator", "Animator", humanoid)
		model.props.PrimaryPart = built.HumanoidRootPart.instance
		return model
	end

	-- ------------------------------------------------------------ spawning (server)

	local function groundCFrame(point, size)
		return point * CFrame.new(0, size.y / 2 + ROOT_HEIGHT, 0)
	end

	local function spawnPoint(player)
		local server = session.server
		local wanted = player.props.RespawnLocation
		local points = {}
		for _, item in Instances.descendants(server.services.Workspace) do
			if item.className == "SpawnLocation" and item.props.Enabled then
				local own = item.props.Neutral or item.props.TeamColor == player.props.TeamColor
				if own then
					table.insert(points, item)
				end
			end
		end
		local chosen = if wanted then wanted[RAW] else points[math.floor(engine.random() * #points) + 1]
		if not chosen then
			return CFrame.new(0, 100, 0) -- no SpawnLocation: Roblox drops characters near the origin
		end
		-- several characters do not stand inside each other
		local spread = CFrame.new((engine.random() - 0.5) * 4, 0, (engine.random() - 0.5) * 4)
		return groundCFrame(chosen.props.CFrame, chosen.props.Size) * spread
	end

	function Characters.remove(playerInstance)
		local player = playerInstance[RAW]
		local character = player.props.Character
		if character then
			Instances.fire(player, "CharacterRemoving", character)
			engine.setInternal(playerInstance, "Character", nil)
			Instances.destroy(character[RAW])
		end
	end

	local function copyChildren(from, to, skip)
		for _, child in table.clone(from.children) do
			if not (skip and skip(child)) then
				local copy = Instances.clone(child)
				if copy then
					Instances.setParent(copy, to)
				end
			end
		end
	end

	local function clearChildren(raw)
		for _, child in table.clone(raw.children) do
			Instances.destroy(child)
		end
	end

	local function findOfClass(raw, className)
		for _, child in raw.children do
			if child.className == className then
				return child
			end
		end
		return nil
	end

	local function isLeaving(player)
		return player.destroyed or player.client.disconnected
	end

	-- Player:LoadCharacterAsync(). Order of events as documented.
	function Characters.load(playerInstance)
		local player = playerInstance[RAW]
		local server = session.server
		local starterPlayer = server.services.StarterPlayer
		engine.yieldFor(server, 0.05) -- the avatar comes from the web
		if isLeaving(player) then
			return
		end
		Characters.remove(playerInstance)
		local custom = Instances.findChild(starterPlayer, "StarterCharacter")
		local model
		if custom then
			model = Instances.clone(custom)
			model.name = player.name
			model.view.Name = player.name
		else
			model = Characters.build(server, player.name, player.props.UserId)
			engine.setInternal(
				findOfClass(model, "Humanoid").instance,
				"DisplayName",
				player.props.DisplayName
			)
		end
		copyChildren(findOfClass(starterPlayer, "StarterCharacterScripts"), model)
		local humanoid = findOfClass(model, "Humanoid")
		if humanoid then
			local settings = starterPlayer.props
			humanoid.props.WalkSpeed = settings.CharacterWalkSpeed
			humanoid.props.JumpPower = settings.CharacterJumpPower
			humanoid.props.JumpHeight = settings.CharacterJumpHeight
			humanoid.props.UseJumpPower = settings.CharacterUseJumpPower
			humanoid.props.MaxSlopeAngle = settings.CharacterMaxSlopeAngle
		end
		local root = Instances.findChild(model, "HumanoidRootPart")
		if root then
			root.isCharacterRoot = true
			root.client = player.client
		end
		local backpack = findOfClass(player, "Backpack")
		if backpack then
			clearChildren(backpack)
			copyChildren(server.services.StarterPack, backpack)
		end
		engine.setInternal(playerInstance, "Character", model.instance)
		models.pivotTo(model, spawnPoint(player))
		model.arrivesInParts = true -- clients see the model before they see what is in it
		Instances.fire(player, "CharacterAppearanceLoaded", model.instance)
		Instances.setParent(model, server.services.Workspace)
	end

	function Characters.clientLoaded(client)
		local player = client.serverPlayer
		if not player or client.disconnected then
			return
		end
		engine.setInternal(player, "Presence", Enum.PlayerPresence.Connected)
		if session.server.services.Players.props.CharacterAutoLoads then
			engine.spawn(session.server, Characters.load, player)
		end
	end

	local function loadCharacter(peer, self)
		if not peer.isServer then
			fail("Player:LoadCharacterAsync can only be called from a server script")
		end
		Characters.load(self)
	end
	engine.methods("Player", {
		LoadCharacterAsync = loadCharacter,
		LoadCharacterWithHumanoidDescriptionAsync = loadCharacter,
		HasAppearanceLoaded = function(_, self)
			return self.Character ~= nil
		end,
		ClearCharacterAppearance = function() end,
		ClearCachedAvatarAppearance = function() end,
		Move = function(_, self, direction, relativeToCamera)
			local character = self.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid then
				humanoid:Move(direction, relativeToCamera)
			end
		end,
	})

	-- ------------------------------------------------------------ on the player's own client

	-- StarterGui is copied into PlayerGui when the character spawns; what has ResetOnSpawn = false only once.
	local function resetGui(peer)
		local gui = peer.byId[`{peer.playerId}.PlayerGui`]
		local starterGui = peer.services.StarterGui
		local isFirst = not peer.guiCopied
		if not isFirst and starterGui.props.ResetPlayerGuiOnSpawn == false then
			return
		end
		peer.guiCopied = true
		for _, child in table.clone(gui.children) do
			if child.fromStarterGui and child.props.ResetOnSpawn ~= false then
				Instances.destroy(child)
			end
		end
		for _, child in table.clone(starterGui.children) do
			if isFirst or child.props.ResetOnSpawn ~= false then
				local copy = Instances.clone(child)
				if copy then
					copy.fromStarterGui = true
					Instances.setParent(copy, gui)
				end
			end
		end
	end

	-- The model, its root part and its humanoid arrive one after the other; each time this looks what is there.
	local function takeOver(peer)
		local character = peer.player.Character
		if not character then
			return
		end
		local model = character[RAW]
		if not model.inWorld then
			return
		end
		if not model.isTaken then
			model.isTaken = true
			resetGui(peer)
		end
		local root = Instances.findChild(model, "HumanoidRootPart")
		if root and not root.isCharacterRoot then
			root.isCharacterRoot = true
			root.fromServer = root.props.CFrame
			root.lastSent = root.props.CFrame
			peer.ownRoot = root
		end
		local humanoid = findOfClass(model, "Humanoid")
		local camera = peer.workspace.CurrentCamera
		if humanoid and camera and peer.followed ~= humanoid then
			peer.followed = humanoid
			engine.setInternal(camera, "CameraSubject", humanoid.instance)
		end
	end

	for _, className in { "Model", "BasePart", "Humanoid" } do
		engine.onEnterWorld(className, function(peer, self)
			local raw = self[RAW]
			if
				not peer.isServer
				and peer.player
				and (raw.name == "HumanoidRootPart" or not raw.class.ancestors.BasePart)
			then
				takeOver(peer)
			end
		end)
	end

	engine.setters("Player", {
		Character = function(peer, self, value, old)
			if old and not peer.isServer then
				engine.fire(self, "CharacterRemoving", old)
			end
			if value then
				engine.fire(self, "CharacterAdded", value)
				if self == peer.player then
					takeOver(peer)
				end
			end
		end,
	})

	-- The server only listens to a client that has seen the last teleport, otherwise old positions would undo it.
	local function moveFromClient(client, id, basedOn, cframe)
		local root = session.server.byId[id]
		if root and root.client == client and root.lastWrite == basedOn then
			root.movingClient = client
			parts.move(root, cframe, true)
			root.movingClient = nil
		end
	end

	-- Called for every new CFrame of a character's root part.
	function Characters.rootMoved(root, cframe)
		if root.peer.isServer and not root.movingClient then
			root.lastWrite = cframe
		elseif root.peer.replicating then
			root.fromServer = cframe
			root.lastSent = cframe
		end
	end

	-- At the end of every frame of a client.
	function Characters.sendOwnMovement(client)
		local root = client.ownRoot
		if root and not root.destroyed and root.props.CFrame ~= root.lastSent then
			root.lastSent = root.props.CFrame
			engine.network.deliver(
				client,
				session.server,
				"physics",
				moveFromClient,
				client,
				root.id,
				root.fromServer,
				root.lastSent
			)
		end
	end

	-- ------------------------------------------------------------ walking

	local ARRIVED = 1 -- studs from the goal of MoveTo()
	local MOVE_TIMEOUT = 8 -- seconds

	engine.onPeer(function(peer)
		peer.walkers = {} -- humanoids that are on their way
	end)

	local function rootOf(humanoid)
		local model = humanoid.parent
		return if model then Instances.findChild(model, "HumanoidRootPart") else nil
	end

	local function setMoveDirection(humanoid, direction)
		if humanoid.props.MoveDirection ~= direction then
			engine.setInternal(humanoid.instance, "MoveDirection", direction)
			engine.fire(humanoid.instance, "Running", vector.magnitude(direction) * humanoid.props.WalkSpeed)
		end
	end

	local function stopWalk(humanoid, reached)
		humanoid.goal = nil
		setMoveDirection(humanoid, vector.zero)
		humanoid.peer.walkers[humanoid] = nil
		if reached ~= nil then
			engine.fire(humanoid.instance, "MoveToFinished", reached)
		end
	end

	local function flat(value)
		return vector.create(value.x, 0, value.z)
	end

	local function step(humanoid, dt)
		local root = rootOf(humanoid)
		if humanoid.destroyed or not root or humanoid.props.Health <= 0 then
			stopWalk(humanoid)
			return
		end
		local from = root.props.CFrame.Position
		local distance = humanoid.props.WalkSpeed * dt
		local direction = humanoid.props.MoveDirection
		if humanoid.goal then
			local way = flat(humanoid.goal - from)
			local length = vector.magnitude(way)
			if length <= ARRIVED then
				stopWalk(humanoid, true)
				return
			elseif session.now > humanoid.goalUntil then
				stopWalk(humanoid, false)
				return
			end
			direction = way / length
			distance = math.min(distance, length)
			setMoveDirection(humanoid, direction)
		end
		local to = from + direction * distance
		local target = CFrame.new(to) * root.props.CFrame.Rotation
		if humanoid.props.AutoRotate and vector.magnitude(direction) > 0 then
			target = CFrame.lookAlong(to, direction)
		end
		parts.move(root, target, true)
	end

	engine.onPhase("PreSimulation", function(peer, dt)
		for humanoid in table.clone(peer.walkers) do
			step(humanoid, dt)
		end
	end)

	engine.methods("Humanoid", {
		Move = function(peer, self, direction, relativeToCamera)
			local humanoid = self[RAW]
			local camera = peer.workspace.CurrentCamera
			if relativeToCamera and camera then
				local look = flat(camera.CFrame.LookVector)
				if vector.magnitude(look) > 0 then
					direction = CFrame.lookAlong(vector.zero, look):VectorToWorldSpace(direction)
				end
			end
			direction = flat(direction)
			if vector.magnitude(direction) > 1 then
				direction = vector.normalize(direction)
			end
			humanoid.goal = nil
			if vector.magnitude(direction) == 0 then
				stopWalk(humanoid)
			else
				peer.walkers[humanoid] = true
				setMoveDirection(humanoid, direction)
			end
		end,
		MoveTo = function(peer, self, location, part)
			local humanoid = self[RAW]
			humanoid.goal = location
			humanoid.goalUntil = session.now + MOVE_TIMEOUT
			self.WalkToPoint = location
			if part then
				self.WalkToPart = part
			end
			peer.walkers[humanoid] = true
		end,
		TakeDamage = function(_, self, amount)
			self.Health = math.max(self.Health - amount, 0)
		end,
		GetMoveVelocity = function(_, self)
			return self.MoveDirection * self.WalkSpeed
		end,
	})

	-- ------------------------------------------------------------ states and health

	local function stateOf(humanoid)
		return humanoid.state or Enum.HumanoidStateType.Running
	end

	local function changeState(humanoid, state)
		local old = stateOf(humanoid)
		if old ~= state and not (humanoid.disabledStates and humanoid.disabledStates[state]) then
			humanoid.state = state
			engine.fire(humanoid.instance, "StateChanged", old, state)
		end
	end

	local function die(peer, humanoid)
		if humanoid.dead or not humanoid.inWorld then
			return
		end
		humanoid.dead = true
		changeState(humanoid, Enum.HumanoidStateType.Dead)
		engine.fire(humanoid.instance, "Died")
		local players = peer.services.Players
		local player = if peer.isServer
			then players.instance:GetPlayerFromCharacter(humanoid.parent.instance)
			else nil
		if player and players.props.CharacterAutoLoads then
			engine.delay(peer, players.props.RespawnTime, function()
				if player.Character and player.Character[RAW] == humanoid.parent then
					Characters.load(player)
				end
			end)
		end
	end

	engine.methods("Humanoid", {
		GetState = function(_, self)
			return stateOf(self[RAW])
		end,
		ChangeState = function(_, self, state)
			changeState(self[RAW], state)
		end,
		SetStateEnabled = function(_, self, state, enabled)
			local humanoid = self[RAW]
			humanoid.disabledStates = humanoid.disabledStates or {}
			humanoid.disabledStates[state] = if enabled then nil else true
			engine.fire(self, "StateEnabledChanged", state, enabled)
		end,
		GetStateEnabled = function(_, self, state)
			local disabled = self[RAW].disabledStates
			return not (disabled and disabled[state])
		end,
		EquipTool = function(_, self, tool)
			tool.Parent = self.Parent
		end,
		UnequipTools = function(peer, self)
			local player = peer.services.Players.instance:GetPlayerFromCharacter(self.Parent)
			for _, child in self.Parent:GetChildren() do
				if child:IsA("Tool") then
					child.Parent = if player then player:FindFirstChildOfClass("Backpack") else nil
				end
			end
		end,
		GetAccessories = function(_, self)
			local out = {}
			for _, child in self.Parent:GetChildren() do
				if child:IsA("Accoutrement") then
					table.insert(out, child)
				end
			end
			return out
		end,
	})
	engine.getters("Humanoid", {
		RootPart = function(_, self)
			local root = rootOf(self[RAW])
			return if root then root.instance else nil
		end,
	})
	engine.onCreate("Humanoid", function(_, self)
		self[RAW].props.Health = 100
	end)
	engine.writers("Humanoid", {
		Health = function(humanoid, value)
			Instances.store(
				humanoid,
				humanoid.class.members.Health,
				math.clamp(value, 0, humanoid.props.MaxHealth)
			)
		end,
	})
	engine.setters("Humanoid", {
		Health = function(peer, self, value)
			engine.fire(self, "HealthChanged", value)
			if value <= 0 then
				die(peer, self[RAW])
			end
		end,
	})

	return Characters
end
