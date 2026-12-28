--!strict
--[[
	Mouse, keyboard, fingers, gamepad and the hands of a headset become shots and camera moves.

	The one rule: a finger that lands on the own ball (or the left mouse button, anywhere) pulls the shot, everything else
	moves the camera. The shot goes where the camera looks, turned by the direction of the pull (Aim/Gesture.luau).
	Without a mouse the space bar loads the shot while it is held; letting go hits. On a trackpad Shift turns the camera.
	The button that hits also starts a ball for practice while one is offered (Practice.luau); that press loads nothing.
	A gamepad pulls with the left stick while A or L2 is held, so the left hand alone is enough. For the right hand alone
	the setting "buttonMode" lets A load the shot like the space bar, as long as nobody touches the left stick.
	While a pull waits for the ball to come to rest it only shows a pale ring; it becomes an aim the moment the ball rests.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserGameSettings = UserSettings():GetService("UserGameSettings")
local UserInputService = game:GetService("UserInputService")

local Aim = script.Parent.Parent.Aim
local Balls = require(script.Parent.Balls)
local BoldLine = require(Aim.BoldLine)
local Camera = require(script.Parent.Camera)
local CupArrow = require(Aim.CupArrow)
local Device = require(script.Parent.Parent.Device)
local Frame = require(script.Parent.Parent.Frame)
local Gesture = require(Aim.Gesture)
local Guide = require(Aim.Guide)
local HandPull = require(Aim.HandPull)
local Haptics = require(Aim.Haptics)
local HitButton = require(Aim.HitButton)
local Holes = require(script.Parent.Holes)
local Line = require(Aim.Line)
local OtherAims = require(Aim.OtherAims)
local Outline = require(Aim.Outline)
local Overlay = require(Aim.Overlay)
local PowerRing = require(Aim.PowerRing)
local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)
local Preview = require(Aim.Preview)
local PreviewEnd = require(Aim.PreviewEnd)
local PreviewGlow = require(Aim.PreviewGlow)
local PreviewGoal = require(Aim.PreviewGoal)
local PreviewLevel = require(Aim.PreviewLevel)
local Practice = require(script.Parent.Practice)
local PreviewPower = require(Aim.PreviewPower)
local Settings = require(script.Parent.Settings)
local Sign = require(Aim.Sign)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)
local View = require(Aim.View)
local screens = require(script.Parent.Parent.UI.Others)

local Controls = {
	aiming = false, -- the aim line is visible and letting go would shoot
	power = 0, -- 0 to 1 while aiming
	locked = false, -- set by menus: no shots, but the camera still turns
	notch = Signal.new(), -- (step 0 to 10): the power passed another tenth
	cancelled = Signal.new(), -- the aim was taken back
}

type Kind = "phone" | "tablet" | "mouse"

local PULLS: { [Kind]: { grab: number, dead: number, full: number, turn: number } } = {
	-- grab: px around the ball that count as "on the ball"; full: share of the shorter screen side; turn: degrees per px
	phone = { grab = 56, dead = 8, full = 0.42, turn = 0.35 },
	tablet = { grab = 72, dead = 10, full = 0.35, turn = 0.25 },
	mouse = { grab = 0, dead = 6, full = 0.3, turn = 0.25 },
}
local PITCH_SHARE = 0.75 -- looking up and down is slower than turning
local JERK = 0.05 -- a finger that is lifted moves; the aim from this long ago is what the player meant
local SHARE = { Classic = 0.6, Party = 0.75, Rush = 0.75 } -- how much of the way the line shows with "a little help"
local BUDGET, GLOW_BUDGET = 0.001, 0.0007
local ACTIVE_EVERY = 10
local HOLD_TIME = 0.4 -- put the ball back
local WHEEL = 0.88
local MOVED = 4 -- px that a mouse moves in one go when somebody really uses it
-- Seconds without a pull until the hand shows how it is done: to somebody who has never hit a ball, and to somebody who
-- asked for a lot of help and may have forgotten.
local HELP_AFTER, REMIND_AFTER = 3, 14
local FAR_BALL = 46
local SIGN_FROM = 14 -- studs between ball and cup from which on a sign hops above the cup

-- Keys start slowly for fine steps and get faster while they are held.
local KEY_SLOW, KEY_FAST, KEY_RAMP = math.rad(10), math.rad(75), 0.9
local STICK_DEAD, STICK_TURN, STICK_AIM = 0.12, math.rad(150), math.rad(55)
local PULL_DEAD, PULL_FULL = 0.2, 0.95
-- The space bar: how long a tap may be that does nothing, and the seconds to full power.
local TAP, LOAD_TIME = 0.12, 2.4
-- In a headset the view turns in steps, never smoothly.
local SNAP, SNAP_AT, SNAP_AGAIN = math.rad(30), 0.6, 0.3

local Code, Type = Enum.KeyCode, Enum.UserInputType
local LEFT, RIGHT = "left button", "right button" -- pointers of the mouse; a finger is its own InputObject

local gesture = Gesture.new()
local dragged: Kind = "mouse" -- what turns the camera at the moment
local keys: { [Enum.KeyCode]: boolean } = {}
local keyTime = 0
local holdTime = 0
local stickLeft, stickRight = Vector3.zero, Vector3.zero
local padPull = false
local padButton: Enum.KeyCode? = nil -- of the gamepad that is held for the shot
local loading: number? = nil -- seconds the space bar or the button of the gamepad loads already
-- Whether the keyboard was used last, not the mouse. nil: neither so far.
local typing: boolean? = if UserInputService.MouseEnabled then nil else true
local snapped = false
local held: { turn: number, power: number }? = nil -- button mode: the aim that waits for the button
-- A shot is let go in the frame after the event. That is not later than doing it at once, and when the window lost the
-- focus, which lifts all buttons first and tells afterwards, there is still time to take it back.
local loose: { turn: number, power: number }? = nil

local wasReady = false
local pulled = false -- the pull has left the dead zone
local step = 0
local lastActive, touched = -math.huge, false
local novice, idle = false, 0
local lastPower: number? = nil

local preview, powerFinder = Preview.new(), PreviewPower.new()
local ending: PreviewEnd.PreviewEnd
local glow: PreviewGlow.PreviewGlow
local goalSign: PreviewGoal.PreviewGoal
local line: Line.Line
local ring: PowerRing.PowerRing
local others: OtherAims.OtherAims
local arrow: CupArrow.CupArrow
local guide: Guide.Guide
local boldLine: BoldLine.BoldLine
local button: HitButton.HitButton
local overlay: Overlay.Overlay
local sign: Sign.Sign?

local function playing(): boolean
	return not Controls.locked
		and State.get("Phase") == "Play"
		and (Practice.active or State.mine("Status") == "Playing")
end

local function screenKind(): Kind
	local size = Camera.size()
	return if math.min(size.X, size.Y) < 520 then "phone" else "tablet"
end

-- Something aims, or will when the ball rests.
local function busy(): boolean
	return gesture.shot ~= nil or padPull or loading ~= nil or held ~= nil
end

-- Shots ----------------------------------------------------------------------------------------------------------------------

local function dropAim(silent: boolean?)
	local had = pulled or held ~= nil or loose ~= nil
	gesture:drop()
	padPull, padButton, loading, held, loose, pulled = false, nil, nil, nil, nil, false
	HandPull.stop()
	if had and not silent then
		Haptics.cancel()
		Controls.cancelled:fire()
	end
end

local function fire(turn: number, power: number)
	dropAim(true)
	if playing() and Holes.shoot(View.level(Camera.yaw + turn), power) then
		Haptics.hit()
		lastPower = power
		novice = false
	end
end

-- The aim of whatever pulls right now: how far to turn from the camera's direction, and power, 0 = none.
local function currentAim(): (number, number)
	local turn, power = 0, 0
	if gesture.shot then
		turn, power = gesture:pull()
	elseif padPull then
		local x, y = stickLeft.X, -stickLeft.Y
		if Settings.get("invert") then
			x, y = -x, -y
		end
		local length = math.sqrt(x * x + y * y)
		if length > PULL_DEAD then
			HandPull.useStick()
			turn = Gesture.bend(x, y)
			power = math.clamp((length - PULL_DEAD) / (PULL_FULL - PULL_DEAD), 0.001, 1)
		elseif Device.vr then
			x, y, power = HandPull.read()
			turn = if power > 0 then Gesture.bend(x, y) else 0
		end
	elseif loading then
		power = math.clamp((loading - TAP) / LOAD_TIME, 0, 1)
	elseif held then
		turn, power = held.turn, held.power
	end
	return turn, power
end

local function note()
	if gesture.shot or padPull then
		gesture:note(os.clock(), currentAim())
	end
end

-- Whether the left stick, or in a headset the arm, draws the shot.
local function drawsBack(): boolean
	if math.sqrt(stickLeft.X * stickLeft.X + stickLeft.Y * stickLeft.Y) > PULL_DEAD then
		return true
	end
	local _, _, power = HandPull.read()
	return Device.vr and power > 0
end

-- The finger, button or stick lets go. `jerk`: seconds to look back.
local function release(jerk: number)
	local turn, power = currentAim()
	-- A stick jumps back to its middle when the thumb leaves it, so there only the moment before counts.
	if jerk > 0 and (power > 0 or padPull) then
		turn, power = gesture:recall(os.clock() - jerk)
	end
	if power <= 0 then
		dropAim()
	elseif Settings.get("buttonMode") and not padButton then
		dropAim(true)
		held = { turn = turn, power = power }
	elseif Holes.canShoot() then
		dropAim(true)
		loose = { turn = turn, power = power }
	else
		dropAim(true) -- the ball still rolls
	end
end

local function hitHeld()
	if held and Holes.canShoot() then
		fire(currentAim())
	end
end

-- Pointers -------------------------------------------------------------------------------------------------------------------

local function press(id: any, x: number, y: number, kind: Kind)
	local spec = PULLS[kind]
	local role: Gesture.Role = "orbit"
	if playing() and not gesture.shot and not padPull and not loading then
		if kind == "mouse" then
			role = "shot"
		else
			local ballX, ballY, radius = Camera.ballOnScreen()
			if ballX and ballY then
				local reach = math.max(spec.grab, radius + 14)
				role = if (x - ballX) ^ 2 + (y - ballY) ^ 2 <= reach * reach then "shot" else "orbit"
			end
		end
	end
	if role == "shot" then
		if Camera.mode == "Free" then
			Camera.play()
		end
		local size = Camera.size()
		local sensitivity = Settings.get("sensitivity")
		local invert = Settings.get("invert") == true
		-- Full power must fit between the finger and the edge of the screen.
		local room = if invert then y else GuiService:GetInsetArea(Enum.ScreenInsets.None).Max.Y - y
		local full = math.min(math.min(size.X, size.Y) * spec.full / math.sqrt(sensitivity), room * 0.92)
		local setup = gesture.setup
		setup.dead, setup.full, setup.invert = spec.dead, math.max(full, spec.dead + 60), invert
		held, pulled = nil, false
	else
		dragged = kind
	end
	gesture:began(id, x, y, role)
end

local function lift(id: any, jerk: number, broken: boolean)
	local pointer = gesture.pointers[id]
	if not pointer then
		return
	end
	if pointer.role == "shot" then
		if broken then
			dropAim()
		else
			release(jerk)
		end
	end
	gesture:ended(id)
end

local function releaseMouse()
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

-- Lets go of everything, for example when the window loses the focus.
local function letGo()
	dropAim()
	gesture:clear()
	table.clear(keys)
	stickLeft, stickRight = Vector3.zero, Vector3.zero
	keyTime, holdTime = 0, 0
	releaseMouse()
end

-- Events ---------------------------------------------------------------------------------------------------------------------

-- A cursor that turns the camera stays where it is.
local function turnWithMouse(x: number, y: number)
	dragged = "mouse"
	gesture:began(RIGHT, x, y, "orbit")
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
end

local function pressKey(code: Enum.KeyCode)
	keys[code] = true
	if code == Code.Escape then
		dropAim()
	elseif code == Code.F then
		Camera.free()
	elseif code == Code.Q and Practice.active then
		Practice.stop()
	elseif code == Code.Q and Camera.mode ~= "Free" then
		Camera.next(-1)
	elseif code == Code.E and Camera.mode ~= "Free" then
		Camera.next(1)
	elseif code == Code.LeftShift or code == Code.RightShift then
		if not busy() then
			turnWithMouse(0, 0)
		end
	elseif code == Code.Space and Practice.offered and not Controls.locked then
		Practice.begin()
	elseif code == Code.Space or code == Code.Return then
		if held then
			hitHeld()
		elseif playing() and not busy() then
			Camera.play()
			loading = 0
		end
	end
end

local function pressPad(code: Enum.KeyCode)
	keys[code] = true
	local watching = Camera.mode == "Watch" or Camera.mode == "Cup"
	if code == Code.ButtonA or code == Code.ButtonL2 then
		if Practice.offered and not Controls.locked then
			Practice.begin()
		elseif playing() and not gesture.shot and not padButton and not loading then
			Camera.play()
			held = nil
			gesture:forget()
			HandPull.begin(code == Code.ButtonL2)
			padButton = code
			if Settings.get("buttonMode") and not drawsBack() then
				loading = 0
			else
				padPull = true
			end
		end
	elseif code == Code.ButtonB then
		if Practice.active and not busy() then
			Practice.stop()
		end
		dropAim()
	elseif code == Code.ButtonY then
		Camera.free()
	elseif code == Code.ButtonL1 then
		if watching then
			Camera.next(-1)
		end
	elseif code == Code.ButtonR1 then
		if watching then
			Camera.next(1)
		end
	end
end

local function onBegan(input: InputObject, processed: boolean)
	touched = true
	if input.UserInputType == Type.Keyboard and Camera.mode ~= "Avatar" then
		typing = true -- also when a button of the game took the key
	end
	if input.KeyCode == Code.Escape then
		dropAim()
	end
	if processed or Camera.mode == "Avatar" then
		return
	end
	if Camera.mode == "Fly" then
		Camera.play()
	end
	local kind = input.UserInputType
	if kind == Type.Touch then
		press(input, input.Position.X, input.Position.Y, screenKind())
	elseif kind == Type.MouseButton1 then
		typing = false
		if not gesture.pointers[RIGHT] then -- the cursor is not locked in place
			press(LEFT, input.Position.X, input.Position.Y, "mouse")
		end
	elseif kind == Type.MouseButton2 then
		if gesture.shot or held then
			dropAim()
		else
			turnWithMouse(input.Position.X, input.Position.Y)
		end
	elseif kind == Type.Keyboard then
		pressKey(input.KeyCode)
	elseif kind == Type.Gamepad1 then
		pressPad(input.KeyCode)
	end
end

local function onChanged(input: InputObject, processed: boolean)
	local kind = input.UserInputType
	if kind == Type.MouseMovement then
		if math.abs(input.Delta.X) + math.abs(input.Delta.Y) > MOVED and next(keys) == nil then
			typing = false
		end
		if gesture.pointers[LEFT] then
			gesture:moved(LEFT, input.Position.X, input.Position.Y)
			note()
		end
		local turning = gesture.pointers[RIGHT]
		if turning then
			-- The cursor is locked in place, only the difference says anything.
			gesture:moved(RIGHT, turning.x + input.Delta.X, turning.y + input.Delta.Y)
		end
	elseif kind == Type.Touch then
		if gesture.pointers[input] then
			gesture:moved(input, input.Position.X, input.Position.Y)
			note()
		end
	elseif kind == Type.MouseWheel then
		if not processed and Camera.mode ~= "Avatar" then
			touched = true
			if Camera.mode == "Fly" then
				Camera.play()
			end
			Camera.zoom(WHEEL ^ input.Position.Z)
		end
	elseif kind == Type.Gamepad1 then
		local free = GuiService.SelectedObject == nil and Camera.mode ~= "Avatar"
		if input.KeyCode == Code.Thumbstick1 then
			stickLeft = if free then input.Position else Vector3.zero
			note()
		elseif input.KeyCode == Code.Thumbstick2 then
			stickRight = if free then input.Position else Vector3.zero
		end
	end
end

local function onEnded(input: InputObject)
	local kind = input.UserInputType
	if kind == Type.Touch then
		lift(input, JERK, input.UserInputState == Enum.UserInputState.Cancel)
	elseif kind == Type.MouseButton1 then
		lift(LEFT, 0, false)
	elseif kind == Type.MouseButton2 then
		gesture:ended(RIGHT)
		releaseMouse()
	elseif kind == Type.Keyboard or kind == Type.Gamepad1 then
		keys[input.KeyCode] = nil
		local code = input.KeyCode
		if code == padButton then
			release(if padPull then JERK else 0)
			padPull, padButton = false, nil
		elseif (code == Code.Space or code == Code.Return) and loading and not padButton then
			release(0)
		elseif code == Code.LeftShift or code == Code.RightShift then
			gesture:ended(RIGHT)
			releaseMouse()
		end
	end
end

-- Every frame ------------------------------------------------------------------------------------------------------------------

local function axis(
	minus: Enum.KeyCode,
	minusToo: Enum.KeyCode,
	plus: Enum.KeyCode,
	plusToo: Enum.KeyCode
): number
	local value = 0
	if keys[minus] or keys[minusToo] then
		value -= 1
	end
	if keys[plus] or keys[plusToo] then
		value += 1
	end
	return value
end

-- A stick answers softly near the middle and has no jump at the edge of its dead zone.
local function curve(value: number): number
	local size = math.clamp((math.abs(value) - STICK_DEAD) / (1 - STICK_DEAD), 0, 1)
	return math.sign(value) * size * size
end

-- Whoever has two hands goes on as usual: as soon as the left stick moves, it draws the shot instead.
local function padTakesOver()
	if padButton and loading and drawsBack() then
		gesture:forget()
		loading, padPull = nil, true
	end
end

local function moveCamera(dt: number)
	local sensitivity = Settings.get("sensitivity")
	local flip = UserGameSettings:GetCameraYInvertValue()
	local free = Camera.mode == "Free"
	if gesture.turnX ~= 0 or gesture.turnY ~= 0 then
		local rate = math.rad(PULLS[dragged].turn) * sensitivity
		Camera.turn(-gesture.turnX * rate, gesture.turnY * rate * PITCH_SHARE * flip)
	end
	if gesture.zoom ~= 1 then
		Camera.zoom(gesture.zoom)
	end
	if free then
		Camera.slide(-gesture.panX * 0.06, gesture.panY * 0.06)
	end
	gesture:settle()

	local side = axis(Code.A, Code.Left, Code.D, Code.Right)
	local ahead = axis(Code.W, Code.Up, Code.S, Code.Down)
	local aimStick = padButton ~= nil
	if free then
		local up = axis(Code.Q, Code.ButtonL1, Code.E, Code.ButtonR1)
		Camera.fly(Vector3.new(side + curve(stickLeft.X), up, ahead - curve(stickLeft.Y)))
	elseif loading then
		-- Holding the key loads, the lower arrow takes power away again; at nothing the shot is taken back.
		loading += if ahead > 0 then -1.5 * dt else dt
		loading = math.min(loading, TAP + LOAD_TIME)
		if loading < 0 then
			dropAim()
		end
		keyTime = if side ~= 0 then keyTime + dt else 0
		Camera.turn(-side * KEY_SLOW * (1 + keyTime) * sensitivity * dt, 0)
	elseif side ~= 0 or ahead ~= 0 then
		keyTime += dt
		local rate = KEY_SLOW + (KEY_FAST - KEY_SLOW) * math.clamp(keyTime / KEY_RAMP - 0.2, 0, 1)
		Camera.turn(-side * rate * sensitivity * dt, -ahead * rate * dt)
	else
		keyTime = 0
	end
	if not free then
		local zoom = axis(Code.ButtonR1, Code.PageUp, Code.ButtonL1, Code.PageDown)
		if zoom ~= 0 and Camera.mode == "Play" then
			Camera.zoom(math.exp(zoom * 1.6 * dt))
		end
	end

	local turnX, turnY = curve(stickRight.X), curve(stickRight.Y)
	if Device.vr and not aimStick then
		local pushed = math.abs(stickRight.X)
		if pushed > SNAP_AT and not snapped then
			snapped = true
			Camera.turn(-math.sign(stickRight.X) * SNAP, 0)
		elseif pushed < SNAP_AGAIN then
			snapped = false
		end
	elseif turnX ~= 0 or turnY ~= 0 then
		local rate = (if aimStick then STICK_AIM else STICK_TURN) * sensitivity * dt
		Camera.turn(-turnX * rate, -turnY * rate * PITCH_SHARE * flip)
	end
end

local function holdToPutBack(dt: number)
	local before = holdTime
	holdTime = if (keys[Code.R] or keys[Code.ButtonX]) and playing() then holdTime + dt else 0
	if before < HOLD_TIME and holdTime >= HOLD_TIME then
		dropAim(true)
		Haptics.cancel()
		if Practice.active then
			Practice.putBack()
		else
			State.act("Reset")
		end
	end
end

-- Tells the server that somebody is here, now and then.
local function signOfLife()
	local time = os.clock()
	touched = touched or gesture:busy()
	if touched and time - lastActive >= ACTIVE_EVERY then
		lastActive, touched = time, false
		State.act("Active")
	end
end

local function update(dt: number)
	if Camera.mode == "Avatar" then
		if gesture:busy() or next(keys) ~= nil then
			letGo()
		end
		Controls.aiming, Controls.power = false, 0
		return
	end
	if busy() and not playing() then
		dropAim()
	end
	if loose then
		fire(loose.turn, loose.power)
	end
	padTakesOver()
	moveCamera(dt)
	holdToPutBack(dt)
	note()
	signOfLife()

	local turn, power = currentAim()
	local ready = Holes.canShoot() and not Controls.locked
	if power > 0 then
		pulled = true
		Camera.hold()
	elseif pulled and gesture.shot then
		-- Back in the dead zone: letting go now does nothing.
		pulled = false
		Haptics.cancel()
		Controls.cancelled:fire()
	end
	Controls.aiming = power > 0 and ready
	Controls.power = if Controls.aiming then power else 0
	Holes.aim(View.level(Camera.yaw + turn), Controls.power)

	local reached = math.floor(Controls.power * 10 + 1e-6)
	if reached ~= step then
		step = reached
		if Controls.aiming then
			Haptics.tick()
			Controls.notch:fire(reached)
		end
	end
end

-- Pictures -----------------------------------------------------------------------------------------------------------------------

local function colourOf(id: number): number
	local record = State.record(id)
	return if record then record:GetAttribute("Colour") :: any or 1 else 1
end

-- How the guide shows it. `shown`: seconds it runs already. As long as nobody has touched mouse or keys, it shows both in turn.
local function device(shown: number): Guide.Device
	if Device.input == "Gamepad" then
		return if Settings.get("buttonMode") and not Device.vr then "PadButton" else "Gamepad"
	elseif Device.input == "Touch" then
		return "Touch"
	elseif typing == nil then
		return if shown // (2 * Guide.LOOP) % 2 == 0 then "Mouse" else "Keys"
	end
	return if typing then "Keys" else "Mouse"
end

-- How much of the way the line shows.
local function share(): number
	local level = PreviewLevel.current
	return if level == "big"
		then Preview.WHOLE
		elseif level == "none" then 0
		else (SHARE :: any)[State.get("Mode")] or SHARE.Classic
end

-- Shows newcomers how to shoot. Returns the power of the demonstration, 0 = none.
local function help(dt: number, ready: boolean, x: number, y: number): number
	local reminds = PreviewLevel.current == "big"
	local scores, helper = screens("Scores"), screens("Helper")
	local covered = Controls.locked
		or (scores ~= nil and scores.isShown())
		or (helper ~= nil and helper.isAsking())
	local wanted = (novice or reminds) and ready and not covered and Camera.mode == "Play" and not busy()
	idle = if wanted then idle + dt else 0
	local shown = idle - (if novice then HELP_AFTER else REMIND_AFTER)
	if not wanted or shown < 0 then
		guide:stop()
		return 0
	end
	local size = Camera.size()
	local kind = device(shown)
	local pull = math.min(size.X, size.Y)
		* (if kind == "Touch" then PULLS[screenKind()].full else PULLS.mouse.full)
	guide:update(dt, kind, x, y, pull / overlay.scale, Settings.get("invert") == true)
	return guide.power
end

local function draw(dt: number)
	local hole = Holes.played()
	local id = if hole then hole.sim.me else nil
	local mine = if hole and id then hole.sim.tracks[id] else nil
	local calm = Settings.get("reduceMotion") == true or GuiService.ReducedMotionEnabled
	if not hole or not mine or Camera.mode == "Avatar" or Camera.mode == "Show" then
		line:update(dt, nil, Vector3.zero, 0, 0, calm, Vector3.zero)
		ending:update(dt, nil, false, false, Vector3.zero, 0, 0, calm)
		glow:update(dt, nil, 0, ring.x, ring.y, ring.radius, calm)
		goalSign:hide()
		ring:hide()
		guide:stop()
		button:show(false)
		if sign then
			sign:hide()
		end
		others:update(dt, nil, Vector3.zero, colourOf)
		arrow:update(dt, false, 0, 0, 1, Camera.size(), 0)
		Outline.update(dt, nil)
		boldLine:update(dt, nil, nil, nil, 0, calm)
		wasReady = false
		return
	end

	local ball = hole.origin + mine.pos
	local x, y, depth = Camera.project(ball)
	local scale = overlay.scale
	x, y = x / scale, y / scale
	local ready = Holes.canShoot() and not Controls.locked
	local active = playing()
	ring:place(x, y, View.pixels(70, Camera.size(), depth) * PhysicsConfig.BALL_RADIUS / scale)
	if ready and not wasReady and Camera.mode == "Play" then
		ring:callOut()
	end
	wasReady = ready

	local turn, power = currentAim()
	local shown = help(dt, ready, x, y)
	if shown > 0 then
		turn, power = 0, shown
	end
	local yaw = Camera.yaw + turn
	local entry = hole.sim.sim.entries[id :: number]
	local level = PreviewLevel.current
	local path: Preview.Path? = nil
	if power > 0 and ready and entry then
		preview:update(hole.world, entry.ball, hole.sim.sim.clock, yaw, power, share(), BUDGET)
		path = preview.path
		line:update(dt, path, hole.origin, yaw, power, calm, Camera.frame().Position)
	else
		line:update(dt, nil, hole.origin, yaw, 0, calm, Vector3.zero)
		if line.inUse == 0 then
			preview:clear()
		end
	end
	ending:update(dt, path, level == "big", level == "none", hole.origin, yaw, power, calm)

	local pulling = active and (busy() or shown > 0)
	if level == "big" and pulling and ready and entry then
		powerFinder:update(hole.world, entry.ball, yaw, hole.doc.path, GLOW_BUDGET)
	end
	local goal = if level == "big" and pulling and ready then powerFinder.power else nil
	glow:update(dt, goal, power, ring.x, ring.y, ring.radius, calm)

	-- Somebody who sees the hole again may see where its bold line begins, until the first stroke. Practice is a good time
	-- to try it, whenever the ball lies on the tee.
	local onTee = if Practice.active
		then vector.magnitude(mine.pos - hole.data.tee) < 1
		else State.mine("Strokes") == 0
	local first = active and ready and entry ~= nil and onTee
	local start = if first then hole.sim.sim.clock else nil
	local bold = boldLine:update(dt, hole, if entry then entry.ball else nil, start, GLOW_BUDGET, calm)
	ring:notch(bold)

	if pulling then
		ring:mark(if Settings.get("lastPower") then lastPower else nil)
		ring:show(power, ready)
	else
		ring:hide()
	end
	ring:update(dt)
	if sign then
		if pulling and ready and power > 0 then
			sign:mark(bold)
			sign:show(ball, power, if shown > 0 then guide.sign.Text else nil)
		else
			sign:hide()
		end
	end
	button:show(held ~= nil and ready)

	local everybody = Holes.current
	others:update(
		dt,
		if everybody and Settings.get("otherAims") then everybody.sim else nil,
		hole.origin,
		colourOf
	)

	local cup = hole.origin + hole.data.cupPos
	-- Close to the cup one can see it, and the sign would stand in the way.
	local far = (cup - ball).Magnitude > SIGN_FROM and (novice or level == "big")
	local size = Camera.size() / scale
	local cupX, cupY, cupDepth = Camera.project(cup)
	cupX, cupY = cupX / scale, cupY / scale
	if far and ready and (Device.vr or CupArrow.sees(cupX, cupY, cupDepth, size)) then
		local cupWidth = View.pixels(70, size, cupDepth) * PhysicsConfig.CUP_RADIUS
		goalSign:update(dt, cup, cupX, cupY, cupWidth, calm)
	else
		goalSign:hide()
	end
	local searching = active and not Controls.aiming and (Camera.mode == "Play" or Camera.mode == "Free")
	arrow:update(dt, searching, cupX, cupY, cupDepth, size, vector.magnitude(cup - ball))

	local lost = active and (Camera.hidden or depth > FAR_BALL or depth < 0)
	Outline.update(dt, if lost then Balls.model(id :: number) else nil)
end

function Controls.start()
	overlay = Overlay.new("Aim", -5, true) -- below the buttons and signs of the game
	local screen, buttons = overlay.root, Overlay.new("AimButtons", 5, false).root
	sign = if Device.vr then Sign.new() else nil

	PreviewLevel.start()
	line = Line.new()
	ending = PreviewEnd.new(line.folder)
	glow = PreviewGlow.new(screen)
	goalSign = PreviewGoal.new(overlay, line.folder)
	ring = PowerRing.new(screen)
	others = OtherAims.new(line.folder)
	arrow = CupArrow.new(overlay)
	guide = Guide.new(overlay)
	boldLine = BoldLine.new()
	button = HitButton.new(buttons, hitHeld, function()
		dropAim()
	end)
	Settings.watch("leftHanded", function(leftHanded)
		button:side(leftHanded == true)
	end)

	State.told:connect(function(name: string, payload: any)
		if name == "Profile" then
			novice = payload.stats.strokes == 0 and lastPower == nil
		end
	end)
	Holes.closed:connect(function()
		dropAim(true)
		gesture:drop()
		preview:clear()
		powerFinder:clear()
	end)
	Holes.opened:connect(function(hole)
		lastPower = nil
		arrow:paint(Color3.fromHex(hole.course.flag))
	end)
	-- A pull never goes over from the practice ball to the real one, nor the other way round.
	Practice.changed:connect(function()
		dropAim(true)
	end)
	-- A pull that began before the shot must never fire a second one.
	Holes.shot:connect(function()
		dropAim(true)
	end)

	UserInputService.InputBegan:Connect(onBegan)
	UserInputService.InputChanged:Connect(onChanged)
	UserInputService.InputEnded:Connect(onEnded)
	UserInputService.WindowFocusReleased:Connect(letGo)
	GuiService.MenuOpened:Connect(letGo)
	Frame.on("Input", update)
	Frame.on("Overlay", draw)
end

return Controls
