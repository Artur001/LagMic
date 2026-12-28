--!strict
--[[
	ContextActionService: actions bound to inputs. The highest priority goes first, the newest first among equals; an
	action that does not return Enum.ContextActionResult.Pass keeps the input from the others and from UserInputService
	(gameProcessed). Input that the interface took never starts an action.
]]

return function(engine, Devices, Pointer)
	local datatypes, Enum = engine.datatypes, engine.Enum
	local UDim2, Vector2 = datatypes.UDim2, datatypes.Vector2
	local KeyCode, UserInputType, UserInputState = Enum.KeyCode, Enum.UserInputType, Enum.UserInputState
	local Actions = {}

	local DEFAULT_PRIORITY = Enum.ContextActionPriority.Medium.Value
	local MOST_BUTTONS = 7

	local PLAYER_ACTIONS = {
		CharacterForward = { KeyCode.W, KeyCode.Up },
		CharacterBackward = { KeyCode.S, KeyCode.Down },
		CharacterLeft = { KeyCode.A },
		CharacterRight = { KeyCode.D },
		CharacterJump = { KeyCode.Space },
	}

	-- stack: bound actions, first asked first. running: inputs that go on, with the action that got their Begin.
	local states: { [any]: { stack: { any }, running: { { input: any, action: any } }, bound: number } } = {}
	local function stateOf(peer)
		states[peer] = states[peer] or { stack = {}, running = {}, bound = 0 }
		return states[peer]
	end
	engine.onPeerRemoved(function(peer)
		states[peer] = nil
	end)

	-- ------------------------------------------------------------ calling

	-- Returns whether the action kept the input. One that waits or fails keeps it too.
	local function call(peer, action, inputState, input): boolean
		local result, isDone = nil, false
		engine.spawn(peer, function()
			result = action.callback(action.name, inputState, input)
			isDone = true
		end)
		return not (isDone and result == Enum.ContextActionResult.Pass)
	end

	local function runningIndex(state, input): number?
		for index, entry in state.running do
			if entry.input == input then
				return index
			end
		end
		return nil
	end

	-- Ends the inputs of actions for which `isOver(action, input)` is true.
	local function cancel(peer, isOver)
		local state = stateOf(peer)
		for _, entry in table.clone(state.running) do
			if isOver(entry.action, entry.input) then
				table.remove(state.running, table.find(state.running, entry))
				local none, zero = UserInputType.None, vector.zero
				local nothing = Devices.newInput(peer, none, KeyCode.None, UserInputState.Cancel, zero, zero)
				call(peer, entry.action, UserInputState.Cancel, nothing)
			end
		end
	end

	local function isBoundTo(action, input): boolean
		return action.inputs[input.KeyCode] or action.inputs[input.UserInputType] or false
	end

	-- Offers an input to the bound actions. Returns whether one of them kept it.
	function Actions.handle(peer, input, inputState, processed: boolean): boolean
		local state = states[peer]
		if not state or (processed and not runningIndex(state, input)) then
			return false
		end
		local isOver = inputState == UserInputState.End
		for _, action in table.clone(state.stack) do
			if isBoundTo(action, input) and call(peer, action, inputState, input) then
				local index = runningIndex(state, input)
				if index then
					table.remove(state.running, index)
				end
				if not isOver and action.isBound then
					table.insert(state.running, { input = input, action = action })
				end
				return true
			end
		end
		return false
	end

	-- ------------------------------------------------------------ touch buttons

	local BUTTON_SIZE = 55
	-- From the lower right corner, in the order of use; leaves room for the jump button.
	local BUTTON_SPOTS = {
		Vector2.new(-150, -90),
		Vector2.new(-120, -150),
		Vector2.new(-60, -180),
		Vector2.new(-215, -90),
		Vector2.new(-185, -160),
		Vector2.new(-125, -215),
		Vector2.new(-60, -245),
	}

	local function buttonFrame(peer)
		local playerGui = peer.player.PlayerGui
		local gui = playerGui:FindFirstChild("ContextActionGui")
		if not gui then
			gui = engine.new(peer, "ScreenGui", playerGui)
			gui.Name = "ContextActionGui"
			gui.ResetOnSpawn = false
			local frame = engine.new(peer, "Frame", gui)
			frame.Name = "ContextButtonFrame"
			frame.BackgroundTransparency = 1
			frame.Size = UDim2.fromScale(1, 1)
		end
		return gui.ContextButtonFrame
	end

	local function addButton(peer, action)
		local taken = {}
		for _, other in stateOf(peer).stack do
			if other.spot then
				taken[other.spot] = true
			end
		end
		for spot = 1, MOST_BUTTONS do
			if not taken[spot] then
				action.spot = spot
				break
			end
		end
		if not action.spot then
			return
		end
		local offset = BUTTON_SPOTS[action.spot]
		local button = engine.new(peer, "ImageButton", buttonFrame(peer))
		button.Name = "ContextActionButton"
		button.BackgroundColor3 = datatypes.Color3.fromRGB(0, 0, 0)
		button.BackgroundTransparency = 0.5
		button.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
		button.Position = UDim2.new(1, offset.X, 1, offset.Y)
		local corner = engine.new(peer, "UICorner", button)
		corner.CornerRadius = datatypes.UDim.new(0.5, 0)
		local title = engine.new(peer, "TextLabel", button)
		title.Name = "ActionTitle"
		title.BackgroundTransparency = 1
		title.Size = UDim2.fromScale(1, 1)
		title.Font = Enum.Font.SourceSansBold
		title.TextSize = 18
		title.TextWrapped = true
		title.TextColor3 = datatypes.Color3.new(1, 1, 1)
		title.Text = ""
		action.button = button
	end

	-- The button stands for the action itself, whatever else is bound to touches.
	table.insert(Pointer.buttonListeners, function(peer, button, isDown, input)
		local state = states[peer]
		for _, action in if state then state.stack else {} do
			if action.button == button.instance then
				call(peer, action, if isDown then UserInputState.Begin else UserInputState.End, input)
				return
			end
		end
	end)

	-- ------------------------------------------------------------ binding

	local function find(peer, name: string): (any, number?)
		for index, action in stateOf(peer).stack do
			if action.name == name then
				return action, index
			end
		end
		return nil
	end

	local function unbind(peer, name: string)
		local action, index = find(peer, name)
		if not action then
			return
		end
		local state = stateOf(peer)
		table.remove(state.stack, index)
		action.isBound = false
		if action.button then
			action.button:Destroy()
		end
		cancel(peer, function(running)
			return running == action
		end)
	end

	local function inputSet(inputTypes)
		local set = {}
		for index, item in inputTypes do
			if typeof(item) ~= "EnumItem" then
				engine.fail(`Unable to cast {typeof(item)} to an input type (input #{index} of BindAction)`)
			elseif item.EnumType == Enum.PlayerActions then
				for _, keyCode in PLAYER_ACTIONS[item.Name] do
					set[keyCode] = true
				end
			elseif item.EnumType == KeyCode or item.EnumType == UserInputType then
				set[item] = true
			else
				engine.fail(`{item} is not a KeyCode, UserInputType or PlayerActions item`)
			end
		end
		return set
	end

	local function bind(peer, name: string, callback, hasButton: boolean, priority: number, inputTypes)
		if peer.isServer then
			engine.fail("ContextActionService can only bind actions on a client")
		end
		local inputs = inputSet(inputTypes) -- before anything changes: it may fail
		unbind(peer, name)
		local state = stateOf(peer)
		state.bound += 1
		local action = {
			name = name,
			callback = callback,
			priority = priority,
			order = state.bound,
			inputs = inputs,
			inputTypes = inputTypes,
			hasButton = hasButton,
			isBound = true,
		}
		if hasButton and Devices.setting(peer, "TouchEnabled") then
			addButton(peer, action)
		end
		table.insert(state.stack, action)
		table.sort(state.stack, function(a, b)
			return a.priority > b.priority or (a.priority == b.priority and a.order > b.order)
		end)
		-- What is held down right now belongs to the new action if it comes first.
		cancel(peer, function(running, input)
			return isBoundTo(action, input)
				and table.find(state.stack, action) < table.find(state.stack, running)
		end)
	end

	local function describe(action)
		return {
			stackOrder = action.order,
			priorityLevel = action.priority,
			createTouchButton = action.hasButton,
			inputTypes = table.clone(action.inputTypes),
			description = action.description,
			title = action.title,
			image = action.image,
		}
	end

	-- SetTitle and the like: remembered, and shown on the button if there is one.
	local function decorate(field: string, show)
		return function(peer, _, name, value)
			local action = find(peer, name)
			if action then
				action[field] = value
				if action.button then
					show(action.button, value)
				end
			end
		end
	end

	engine.methods("ContextActionService", {
		BindAction = function(peer, _, name, callback, hasButton, ...)
			bind(peer, name, callback, hasButton, DEFAULT_PRIORITY, { ... })
		end,
		BindActionAtPriority = function(peer, _, name, callback, hasButton, priority, ...)
			bind(peer, name, callback, hasButton, priority, { ... })
		end,
		UnbindAction = function(peer, _, name)
			unbind(peer, name)
		end,
		UnbindAllActions = function(peer)
			for _, action in table.clone(stateOf(peer).stack) do
				unbind(peer, action.name)
			end
		end,
		GetBoundActionInfo = function(peer, _, name)
			local action = find(peer, name)
			return if action then describe(action) else {}
		end,
		GetAllBoundActionInfo = function(peer)
			local info = {}
			for _, action in stateOf(peer).stack do
				info[action.name] = describe(action)
			end
			return info
		end,
		GetButton = function(peer, _, name)
			local action = find(peer, name)
			return if action then action.button else nil
		end,
		SetTitle = decorate("title", function(button, text)
			button.ActionTitle.Text = text
		end),
		SetImage = decorate("image", function(button, image)
			button.Image = image
		end),
		SetPosition = decorate("position", function(button, position)
			button.Position = position
		end),
		SetDescription = decorate("description", function() end),
	})

	return Actions
end
