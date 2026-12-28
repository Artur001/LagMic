--!strict
--[[
	Where we look. One mode at a time:

		Fly     over the hole when it begins; any input ends it
		Play    behind the own ball, also the one for practice
		Watch   behind somebody else's ball
		Free    fly around the hole to scout
		Cup     a slow circle around the cup while results are shown
		Show    somebody else scripts the camera, see Camera.show
		Avatar  Roblox's own camera, in the clubhouse

	`yaw` belongs to the player: aiming is relative to it. It turns by itself only after the own ball came to rest, and
	only when the player did not turn the camera since the shot.

	In a headset nothing here glides: Aim/Seat.luau chooses places to sit, the head does the rest.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Aim = script.Parent.Parent.Aim
local Device = require(script.Parent.Parent.Device)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)
local Route = require(Aim.Route)
local Seat = require(Aim.Seat)
local SeeThrough = require(Aim.SeeThrough)
local Settings = require(script.Parent.Settings)
local SightLine = require(Aim.SightLine)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)
local View = require(Aim.View)
local Walking = require(Aim.Walking)

export type Mode = "None" | "Fly" | "Play" | "Watch" | "Free" | "Cup" | "Show" | "Avatar"

local Camera = {
	mode = "None" :: Mode,
	yaw = 0, -- radians, 0 looks along -Z and grows to the left
	watching = nil :: number?, -- number of the ball in Watch
	hidden = false, -- something stands between the camera and the ball
	changed = Signal.new(), -- (mode, watching)
}

local FOV = 70
local NEAREST, FARTHEST = 6, 40
local FLATTEST, STEEPEST = math.rad(8), math.rad(80)
local START_PITCH = math.rad(28)
-- The ball sits a little below the middle, so that more of the way ahead is in the picture. On a phone the pill with the
-- hole's name needs room as well.
local RAISE, RAISE_PHONE = 0.07, 0.125
local FLIGHT, EPOCH_LIMIT = 3.1, 6 -- seconds
local ENOUGH = 30 -- seconds that have to be left for a flight in the middle of a hole
local BLEND = 0.55
local CUT_DISTANCE = 220 -- further than this the picture jumps instead of gliding
local CELEBRATION = 1.2
local AHEAD = 13 -- studs of the way the camera looks at after the ball came to rest
local LIFTS = { math.rad(8), math.rad(16), math.rad(25), math.rad(35) }
local WALLED = 100 -- how much worse a wall in front of what is shown is than something beside it
local ORBIT_SPEED = math.rad(7)
local ORBIT_PITCH = math.rad(35) -- from lower down the back of a stand or a rail fills the picture
local CUP_RIM, CUP_NEAR = 0.4, 1.5 -- a ball lower than this above the cup, and this close to it, has dropped in
local FLY_SPEED = 26 -- studs/s of the free camera
local TURN_SPEED = 5

local size = Vector2.new(1280, 720)
local frame = CFrame.new() -- what is shown
local straight = CFrame.new() -- the same without making room, see Camera.aside
local aside, wantedAside = 0, 0
local fov = FOV

local pitch, distance = START_PITCH, 16
local lift, room = 0, 1 -- extra pitch and share of the distance, to see past land and roofs
local focus = Vector3.zero -- glides after the ball
local glide = 0 -- seconds during which the ball may be far from the focus (it was moved)
local lastBall: Vector3? = nil
local speed = 0

local turned = false -- the player turned the camera since the last shot
local wantedYaw: number? = nil -- where the camera turns by itself
local yawSpeed = 0
local wasReady = false

local route: { Vector3 } = {}
local eyes: { Vector3 }, targets: { Vector3 } = {}, {}
local low, high = Vector3.zero, Vector3.zero -- box around the way, for the free camera
local flightTime = 0
local isNew = true -- on this server, until the first hole has opened
local scenery: SeeThrough.SeeThrough? = nil

local freePlace, freeSpeed = Vector3.zero, Vector3.zero
local freeInput = Vector3.zero

local blendFrom, blendLeft, blendTime = CFrame.new(), 0, BLEND
local trauma, shakeClock = 0, 0

local script_: ((number) -> (CFrame?, number?))? = nil
local scriptTime, scriptEnd = 0, 0
local scriptStar: Vector3? = nil -- what it shows
local pending: thread? = nil

local seat: Seat.Seat? = nil -- only in a headset
local wish: Seat.Wish = { at = Vector3.zero, yaw = 0, size = 1, resting = true, way = nil, clear = nil }
local USUAL_DISTANCE = 16

local function calm(): boolean
	return Device.vr or Settings.get("reduceMotion") == true or GuiService.ReducedMotionEnabled
end

-- What to look at --------------------------------------------------------------------------------------------------------

local function track(id: number?): any
	local hole = Holes.current
	return if hole and id then hole.sim.tracks[id] else nil
end

-- The ball the player plays with.
local function ownTrack(): any
	local hole = Holes.played()
	return if hole and hole.sim.me then hole.sim.tracks[hole.sim.me] else nil
end

local function statusOf(id: number): string?
	local record = State.record(id)
	return if record then record:GetAttribute("Status") :: any else nil
end

-- Everybody whose ball is worth watching, in a fixed order.
local function players(): { number }
	local ids = {}
	local me = State.myId()
	local hole = Holes.current
	if hole then
		for id in hole.sim.tracks do
			if id ~= me and statusOf(id) == "Playing" then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
	end
	return ids
end

local function followed(): any
	return if Camera.mode == "Watch" then track(Camera.watching) else ownTrack()
end

local function cupPlace(): Vector3?
	local hole = Holes.current
	return if hole then hole.origin + hole.data.cupPos else nil
end

-- What has to be seen of a ball. One that dropped into the cup is seen from above the rim, or the lane itself would be in
-- the way and fade.
local function visible(ball: Vector3): Vector3
	local cup = cupPlace()
	if
		cup
		and ball.Y < cup.Y + CUP_RIM
		and vector.magnitude((ball - cup) * Vector3.new(1, 0, 1)) < CUP_NEAR
	then
		return cup + Vector3.yAxis
	end
	return ball
end

-- Changing modes -----------------------------------------------------------------------------------------------------------

local function startBlend(seconds: number)
	blendFrom, blendLeft, blendTime = straight, seconds, seconds
end

local function become(mode: Mode, watching: number?, seconds: number?)
	if Camera.mode == mode and Camera.watching == watching then
		return
	end
	startBlend(seconds or BLEND)
	Camera.mode, Camera.watching = mode, watching
	freeInput, freeSpeed = Vector3.zero, Vector3.zero
	if mode ~= "Free" then
		lastBall = nil
	end
	Walking.allow(mode == "Avatar")
	if seat then
		seat:move()
	end
	Camera.changed:fire(mode, watching)
end

-- Turns to where the hole goes on from the ball.
local function wayAhead(ball: Vector3): number?
	local hole = Holes.current
	if not hole then
		return nil
	end
	local target = if #route > 1 then Route.ahead(route, ball, AHEAD) else hole.data.cupPos
	local way = target - ball
	if way.X * way.X + way.Z * way.Z < 1 then
		way = hole.data.cupPos - ball
	end
	return if way.X * way.X + way.Z * way.Z < 1 then nil else View.yawOf(way)
end

local function watch(id: number)
	local seen = track(id)
	if seen then
		Camera.yaw = wayAhead(seen.pos) or Camera.yaw
		wantedYaw, turned, wasReady = nil, false, false
		become("Watch", id)
	end
end

-- The mode that fits to what is going on.
local function settle()
	local phase = State.get("Phase")
	if not Holes.current then
		return
	elseif phase == "Podium" then
		become("Avatar")
	elseif phase == "Play" and (Holes.practice or State.mine("Status") == "Playing") then
		become("Play")
	else
		local others = if phase == "Play" then players() else {}
		if others[1] then
			watch(others[1])
		else
			become("Cup", nil, 1.1)
		end
	end
end

local function settleSoon(seconds: number)
	if pending then
		task.cancel(pending)
	end
	pending = task.delay(seconds, function()
		pending = nil
		if Camera.mode ~= "Show" and Camera.mode ~= "Free" then
			settle()
		end
	end)
end

-- What others may do ---------------------------------------------------------------------------------------------------------

-- The level direction the camera looks in.
function Camera.direction(): Vector3
	return View.level(Camera.yaw)
end

-- Turns the camera: radians, positive to the left and up into the air.
function Camera.turn(left: number, down: number)
	if left == 0 and down == 0 then
		return
	end
	Camera.yaw += left
	pitch = math.clamp(pitch + down, FLATTEST, STEEPEST)
	turned, wantedYaw = true, nil
end

-- Somebody is aiming: no turning by itself.
function Camera.hold()
	turned, wantedYaw = true, nil
end

-- Changes the distance by a factor. In the free camera it moves forwards instead.
function Camera.zoom(factor: number)
	if Camera.mode == "Free" then
		freePlace += frame.LookVector * ((1 - factor) * 14)
	else
		distance = math.clamp(distance * factor, NEAREST, FARTHEST)
	end
end

-- Moves the free camera: x to the right, y up, z backwards, each -1 to 1. Call it every frame.
function Camera.fly(direction: Vector3)
	freeInput = direction
end

-- Moves the free camera by a distance in studs, for two fingers.
function Camera.slide(right: number, up: number)
	if Camera.mode == "Free" then
		freePlace += frame.RightVector * right + frame.UpVector * up
	end
end

-- Watches somebody else: 1 the next one, -1 the one before. Only when the own ball has finished.
function Camera.next(step: number)
	if Holes.practice or State.mine("Status") == "Playing" or State.get("Phase") ~= "Play" then
		return
	end
	local ids = players()
	if #ids > 0 then
		local index = table.find(ids, Camera.watching or -1)
		watch(ids[if index then (index - 1 + step) % #ids + 1 elseif step > 0 then 1 else #ids])
	end
end

-- The free camera on and off.
function Camera.free()
	if Camera.mode == "Free" then
		settle()
	elseif Camera.mode == "Play" or Camera.mode == "Watch" or Camera.mode == "Cup" then
		freePlace = frame.Position
		local look = frame.LookVector
		Camera.yaw = View.yawOf(look)
		pitch = math.clamp(-math.asin(math.clamp(look.Y, -1, 1)), FLATTEST, STEEPEST)
		become("Free", nil, 0.1)
	end
end

-- Goes where one looks from at this moment of the hole. `tee`: the ball lies on the tee again, so look down the lane.
function Camera.home(tee: boolean?)
	if Camera.mode == "Show" or Camera.mode == "Avatar" then
		return
	end
	local hole = Holes.current
	if tee and hole then
		if Camera.mode == "Play" then
			startBlend(BLEND)
			lastBall = nil
		end
		Camera.yaw = View.yawOf(hole.data.teeLook)
		pitch = START_PITCH
		turned, wantedYaw, wasReady = false, nil, true
	end
	settle()
end

-- Ends the flight over the hole or the free camera, when the player wants to play. Works at once.
function Camera.play()
	if Camera.mode == "Fly" or Camera.mode == "Free" then
		settle()
		blendLeft = math.min(blendLeft, 0.22)
		blendTime = 0.22
	end
end

-- Shakes the picture: 0.2 is a nudge, 1 an earthquake. Several add up.
function Camera.shake(strength: number)
	if not calm() then
		trauma = math.min(trauma + strength, 1)
	end
end

-- Something covers this share of the screen on the right: what we look at moves into the middle of the rest.
function Camera.aside(share: number)
	wantedAside = math.clamp(share, 0, 0.6)
end

--[[
	Hands the camera to a function for a while. It is called every frame with the seconds since the start and returns a
	CFrame and, if wanted, a field of view. It ends after `seconds`, or when the function returns nil. Scenery between the
	camera and `star` becomes see-through.
]]
function Camera.show(shot: (number) -> (CFrame?, number?), seconds: number, star: Vector3?)
	script_, scriptTime, scriptEnd, scriptStar = shot, 0, seconds, star
	become("Show", nil, 0.7)
end

--[[
	Returns a function that tells how much would hide `star` from a camera that goes along a way, a way being a few places of
	the camera: scenery over the whole width of the picture, see SeeThrough, and far worse, a wall or a rail before the star.
]]
function Camera.crowdAround(star: Vector3): (way: { Vector3 }) -> number
	local hole, things = Holes.current, scenery
	if not hole or not things then
		return function()
			return 0
		end
	end
	local crowdOn = things:crowdAround(star)
	return function(way)
		local count = crowdOn(way)
		for _, eye in way do
			local free, rail = SightLine.trace(hole.world, star - hole.origin, eye - hole.origin)
			count += if free < 1 or rail then WALLED else 0
		end
		return count
	end
end

-- Ends Camera.show early.
function Camera.endShow()
	if script_ then
		script_ = nil
		settle()
	end
end

--[[
	The whole picture in pixels. The camera draws behind notches as well, and FieldOfView counts for all of it, while
	ViewportSize ends at a notch. A headset has its own picture for each eye.
]]
local function picture(): Vector2
	if Device.vr then
		return workspace.CurrentCamera.ViewportSize
	end
	local whole = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	return Vector2.new(whole.Width, whole.Height)
end

-- What the camera looks at to have the ball in the picture.
local function above(ball: Vector3, away: number): Vector3
	return ball + Vector3.new(0, away * (if Device.screen == "Phone" then RAISE_PHONE else RAISE), 0)
end

-- Where the camera would stand in Play, whatever is shown now.
local function playFrame(at: Vector3): CFrame
	local away = distance * room
	return View.behind(above(at, away), Camera.yaw, math.clamp(pitch + lift, FLATTEST, STEEPEST), away)
end

-- The own ball on the screen in the coordinates of InputObject.Position, and its radius in pixels. While the camera
-- still glides back to the ball this is where the ball will be.
function Camera.ballOnScreen(): (number?, number?, number)
	local hole, mine = Holes.current, ownTrack()
	if not hole or not mine then
		return nil, nil, 0
	end
	local at = hole.origin + mine.pos
	local gliding = Camera.mode == "Play" and blendLeft > 0
	local x, y, depth = View.project(if gliding then playFrame(at) else frame, fov, size, at)
	if depth <= 0 then
		return nil, nil, 0
	end
	local corner = GuiService:GetInsetArea(Enum.ScreenInsets.None).Min
	return x + corner.X, y + corner.Y, View.pixels(fov, size, depth) * PhysicsConfig.BALL_RADIUS
end

-- Where a point is on the whole screen in pixels, and how far in front of the camera.
function Camera.project(point: Vector3): (number, number, number)
	return View.project(frame, fov, size, point)
end

function Camera.size(): Vector2
	return size
end

function Camera.frame(): CFrame
	return frame
end

-- Every frame ----------------------------------------------------------------------------------------------------------------

local function follow(ball: Vector3, dt: number)
	local before = lastBall
	if not before then
		focus = ball
	else
		local moved = vector.magnitude(ball - before)
		if moved > math.max(8, speed * dt * 3) then
			glide = 0.7 -- a portal, a cannon, or it was put back
		else
			speed += (moved / math.max(dt, 1e-3) - speed) * (1 - math.exp(-10 * dt))
		end
		local grip = if glide > 0 then 7 elseif speed > 40 then 9 else 12
		focus += (ball - focus) * (1 - math.exp(-grip * dt))
		glide = math.max(glide - dt, 0)
		local gap = ball - focus
		local reach = distance * 0.6
		if glide == 0 and vector.magnitude(gap) > reach then
			focus = ball - gap * (reach / vector.magnitude(gap))
		end
	end
	lastBall = ball
	-- A ball that falls off the hole is not followed into the depths.
	focus = Vector3.new(focus.X, math.max(focus.Y, low.Y - 6), focus.Z)
end

-- Looks for a place from which the ball can be seen: from higher up if possible, otherwise closer.
local function findRoom(hole: Holes.Hole, dt: number)
	local ball = visible(focus) - hole.origin
	local rail = false
	local function free(extra: number): number
		local steep = math.clamp(pitch + extra, FLATTEST, STEEPEST)
		local eye = View.behind(above(ball, distance), Camera.yaw, steep, distance).Position
		local share, low_ = SightLine.trace(hole.world, ball, eye)
		rail = rail or low_
		return share
	end
	local bestLift, bestRoom = 0, free(0)
	rail = rail and bestRoom >= 1
	local hidesBall = rail
	if bestRoom < 1 then
		hidesBall = true
		for _, extra in LIFTS do
			local share = free(extra)
			if share >= 1 then
				bestLift, bestRoom = extra, 1
				break
			elseif share > bestRoom + 0.1 then
				bestLift, bestRoom = extra, share
			end
		end
	end
	if bestRoom < 1 then
		bestRoom = math.clamp(bestRoom - 0.6 / distance, 3 / distance, 1)
	end
	lift += (bestLift - lift) * (1 - math.exp(-6 * dt))
	room += (bestRoom - room) * (1 - math.exp(-(if bestRoom < room then 14 else 3) * dt))
	return rail, hidesBall
end

-- After the own ball came to rest the camera turns to where the hole goes on.
local function turnAhead(ball: any, dt: number)
	local ready = ball ~= nil and ball.ready
	if ready and not wasReady and not turned then
		wantedYaw = wayAhead(ball.pos)
		yawSpeed = 0
	elseif not ready then
		wantedYaw = nil
	end
	wasReady = ready
	if wantedYaw and seat then
		Camera.yaw = wantedYaw
		wantedYaw = nil
	elseif wantedYaw then
		-- A critically damped spring: starts softly and arrives without swinging.
		local gap = View.turn(wantedYaw, Camera.yaw)
		local push = (yawSpeed + TURN_SPEED * gap) * dt
		local decay = math.exp(-TURN_SPEED * dt)
		yawSpeed = (yawSpeed - TURN_SPEED * push) * decay
		local left = (gap + push) * decay
		Camera.yaw = wantedYaw + left
		if math.abs(left) < 0.002 and math.abs(yawSpeed) < 0.01 then
			wantedYaw = nil
		end
	end
end

local function behindBall(hole: Holes.Hole, dt: number): (CFrame?, number)
	local seen = followed()
	if not seen then
		return nil, FOV
	end
	follow(hole.origin + seen.pos, dt)
	turnAhead(seen.ball, dt)
	local fast = if calm() then 0 else math.clamp((speed - 35) / 60, 0, 1)
	return playFrame(focus), FOV + 9 * fast
end

local function flight(hole: Holes.Hole, dt: number): (CFrame, number)
	flightTime += dt
	local t = math.clamp(flightTime / FLIGHT, 0, 1)
	local u = t * t * (3 - 2 * t)
	local eye, target = Route.curve(eyes, u), Route.curve(targets, u)
	if t >= 1 then
		settle()
	end
	return CFrame.lookAt(hole.origin + eye, hole.origin + target), FOV - 4
end

local function flyFree(hole: Holes.Hole, dt: number): (CFrame, number)
	local rotation = CFrame.fromOrientation(-pitch, Camera.yaw, 0)
	local wanted = Vector3.zero
	if freeInput ~= Vector3.zero then
		wanted = View.level(Camera.yaw) * -freeInput.Z
			+ rotation.RightVector * freeInput.X
			+ Vector3.yAxis * freeInput.Y
		wanted *= FLY_SPEED
	end
	freeSpeed += (wanted - freeSpeed) * (1 - math.exp(-8 * dt))
	freePlace += freeSpeed * dt
	local x = math.clamp(freePlace.X, low.X - 40, high.X + 40)
	local z = math.clamp(freePlace.Z, low.Z - 40, high.Z + 40)
	local ground = SightLine.land(hole.world, x - hole.origin.X, z - hole.origin.Z) + hole.origin.Y
	freePlace = Vector3.new(x, math.clamp(freePlace.Y, math.max(ground + 1.5, low.Y - 4), high.Y + 60), z)
	return rotation + freePlace, FOV
end

local function aroundCup(hole: Holes.Hole, dt: number): (CFrame, number)
	if not calm() then
		Camera.yaw += ORBIT_SPEED * dt
	end
	local cup = hole.origin + hole.data.cupPos + Vector3.new(0, 1.5, 0)
	return View.behind(cup, Camera.yaw, math.max(pitch, ORBIT_PITCH), math.max(distance, 13)), FOV
end

local function scripted(dt: number): (CFrame?, number?)
	local shot = script_
	if not shot then
		return nil, nil
	end
	scriptTime += dt
	local ok, place, angle = pcall(shot, scriptTime)
	if not ok then
		warn(`[Camera] {place}`)
	end
	if not ok or not place or scriptTime >= scriptEnd then
		Camera.endShow()
		return nil, nil
	end
	return place :: any, angle
end

local function shaken(place: CFrame, dt: number): CFrame
	if trauma <= 0 then
		return place
	end
	trauma = math.max(trauma - 1.4 * dt, 0)
	shakeClock += dt * 22
	local amount = trauma * trauma
	return place
		* CFrame.fromOrientation(
			math.noise(shakeClock, 0.3) * amount * 0.09,
			math.noise(shakeClock, 7.7) * amount * 0.09,
			math.noise(shakeClock, 13.1) * amount * 0.12
		)
end

-- The engine makes a new camera now and then; ours has to stay in charge.
local function camera(): Camera
	return workspace.CurrentCamera
end

-- Whether nothing stands between this place and the ball.
local function seesBall(eye: Vector3): boolean
	local hole = Holes.current
	return hole == nil or SightLine.trace(hole.world, focus - hole.origin, eye - hole.origin) >= 1
end

-- In a headset: what the player sits in front of.
local function seated(sitting: Seat.Seat, hole: Holes.Hole?, dt: number)
	local mode = Camera.mode
	local ball: Vector3? = nil
	wish.yaw, wish.size, wish.resting, wish.way, wish.clear =
		Camera.yaw, distance / USUAL_DISTANCE, true, nil, nil
	if mode == "Show" then
		-- One still picture out of the scene instead of a flight.
		scriptTime += dt
		local shot = script_
		local place = if shot then shot(math.min(1, scriptEnd / 2)) else nil
		if not place or scriptTime >= scriptEnd then
			Camera.endShow()
			return
		end
		wish.yaw = View.yawOf(place.LookVector)
		wish.at = place.Position + place.LookVector * 24
	elseif not hole then
		return
	elseif mode == "Free" then
		-- From further away the whole hole lies on the table.
		local wide = high - low
		wish.at = (low + high) / 2
		wish.size = 1 + math.max(wide.X, wide.Z) / 45
	elseif mode == "Cup" then
		wish.at = cupPlace() or focus
	else
		local seen = followed()
		if not seen then
			return
		end
		follow(hole.origin + seen.pos, dt)
		turnAhead(seen.ball, dt)
		wish.yaw = Camera.yaw
		focus = hole.origin + seen.pos
		ball = focus
		wish.at = focus
		wish.resting = seen.ball ~= nil and seen.ball.ready
		wish.way = if seen.ball then seen.ball.vel else nil
		wish.clear = seesBall
	end
	local object = camera()
	straight = sitting:update(dt, wish, object)
	frame = straight
	Camera.hidden = false
	if scenery then
		scenery:update(dt, visible(ball or wish.at), frame.Position, false)
		Camera.hidden = ball ~= nil and scenery.hidden
	end
	if object.CameraType ~= Enum.CameraType.Scriptable then
		object.CameraType = Enum.CameraType.Scriptable
	end
	if object.HeadScale ~= Seat.SCALE then
		Seat.toy(object, true)
	end
	if object.CFrame ~= frame then
		object.CFrame = frame
		object.Focus = CFrame.new(wish.at)
	end
end

local function present(place: CFrame, angle: number)
	local object = camera()
	if object.CameraType ~= Enum.CameraType.Scriptable then
		object.CameraType = Enum.CameraType.Scriptable
	end
	if object.CFrame ~= place then
		object.CFrame = place
		object.Focus = CFrame.new(focus)
	end
	if math.abs(object.FieldOfView - angle) > 0.02 then
		object.FieldOfView = angle
	end
end

local function update(dt: number)
	dt = math.min(dt, 0.1)
	size = picture()
	if Camera.mode == "Cup" and State.get("Phase") == "Play" and not pending then
		settle() -- the balls of the others came after the hole, or somebody plays again: there is something to watch
	end
	local hole, mode = Holes.current, Camera.mode
	if mode == "Avatar" or mode == "None" or not (hole or mode == "Show") then
		return
	elseif seat then
		seated(seat, hole, dt)
		return
	end

	local place, angle: number?
	if mode == "Show" then
		place, angle = scripted(dt)
	elseif hole then
		if mode == "Fly" then
			place, angle = flight(hole, dt)
		elseif mode == "Free" then
			place, angle = flyFree(hole, dt)
		elseif mode == "Cup" then
			place, angle = aroundCup(hole, dt)
		else
			place, angle = behindBall(hole, dt)
		end
	end
	if not place then
		return
	end

	local rail = false
	local ball: Vector3? = nil
	if hole and scenery then
		Camera.hidden = false
		if mode == "Play" or mode == "Watch" then
			ball = visible(focus)
			rail, Camera.hidden = findRoom(hole, dt)
		elseif mode == "Cup" then
			local cup = cupPlace()
			ball = if cup then cup + Vector3.yAxis else nil -- above the rim, or the lane itself would be in the way
		elseif mode == "Show" then
			ball = scriptStar
		end
		-- A little below its middle: a rail that hides the lower half of the ball is in the way, too.
		scenery:update(dt, if ball then ball - Vector3.new(0, 0.25, 0) else nil, place.Position, rail)
		Camera.hidden = Camera.hidden or (ball ~= nil and scenery.hidden)
	end

	if blendLeft > 0 then
		blendLeft -= dt
		local t = math.clamp(1 - blendLeft / blendTime, 0, 1)
		if vector.magnitude(place.Position - blendFrom.Position) > CUT_DISTANCE then
			blendLeft = 0
		else
			place = blendFrom:Lerp(place, t * t * (3 - 2 * t))
		end
	end
	fov += ((angle or FOV) - fov) * (1 - math.exp(-5 * dt))
	straight = place :: CFrame
	aside += (wantedAside - aside) * (1 - math.exp(-9 * dt))
	if aside > 0.002 then
		local half = math.tan(math.rad(fov / 2)) * size.X / size.Y
		frame = straight * CFrame.fromOrientation(0, -math.atan(aside * half), 0)
	else
		frame = straight
	end
	present(shaken(frame, dt), fov)
end

-- What makes the camera change ---------------------------------------------------------------------------------------------

local function flyover(hole: Holes.Hole): boolean
	local rows = hole.doc.flyover
	if not rows or #rows < 2 or calm() then
		return false
	elseif State.get("Phase") ~= "Play" then
		return false
	elseif Holes.clock(hole) / PhysicsConfig.TICK_RATE > EPOCH_LIMIT then
		-- The others play already. Whoever has only just joined does not know the hole yet, if there is time for that.
		if not isNew or (State.timeLeft() or math.huge) < ENOUGH then
			return false
		end
	end
	table.clear(eyes)
	table.clear(targets)
	for index, row in rows do
		eyes[index] = Vector3.new(row[1], row[2], row[3])
		targets[index] = Vector3.new(row[4], row[5], row[6])
	end
	return true
end

local function begin(hole: Holes.Hole)
	if pending then
		task.cancel(pending)
		pending = nil
	end
	route = Route.points(hole.doc.path or {})
	low, high = hole.origin + hole.data.tee, hole.origin + hole.data.tee
	for _, point in route do
		low, high = vector.min(low, hole.origin + point), vector.max(high, hole.origin + point)
	end
	scenery = SeeThrough.new(hole.built)
	Camera.yaw = View.yawOf(hole.data.teeLook)
	pitch, lift, room = START_PITCH, 0, 1
	focus = hole.origin + hole.data.tee + Vector3.new(0, PhysicsConfig.BALL_RADIUS, 0)
	lastBall, glide, speed, trauma = nil, 0, 0, 0
	turned, wantedYaw, wasReady = false, nil, true
	local flies = flyover(hole)
	isNew = false
	if Camera.mode == "Show" then
		return
	elseif flies then
		flightTime = 0
		become("Fly")
		blendLeft = 0
	else
		Camera.mode = "None" -- also when the last hole ended in the same mode, this is a new place
		settle()
		blendLeft = 0
	end
end

-- Roblox's own camera goes with this character while the player walks. Its body may arrive a little later.
local function walkWith(character: Model)
	local body = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if body and Camera.mode == "Avatar" and Players.LocalPlayer.Character == character then
		camera().CameraSubject = body :: Humanoid
	end
end

function Camera.start()
	distance = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then 14
		else USUAL_DISTANCE
	seat = if Device.vr then Seat.new() else nil
	size = picture()
	Holes.opened:connect(begin)
	Holes.rebuilt:connect(function(hole)
		scenery = SeeThrough.new(hole.built)
	end)
	Holes.shot:connect(function()
		turned, wantedYaw = false, nil
	end)
	State.watch("Phase", function(phase)
		if Camera.mode ~= "Show" and (phase == "HoleResult" or phase == "Podium") then
			settle()
		end
	end)
	State.racerChanged:connect(function(record, attribute)
		if attribute ~= "Status" or Camera.mode == "Fly" then
			return
		end
		local id = State.idOf(record)
		if id == State.myId() then
			settleSoon(
				if State.get("Phase") == "Play" and record:GetAttribute("Status") ~= "Playing"
					then CELEBRATION
					else 0
			)
		elseif id == Camera.watching then
			settleSoon(CELEBRATION)
		end
	end)
	State.racerRemoved:connect(function(record)
		if State.idOf(record) == Camera.watching then
			settleSoon(0)
		end
	end)
	Players.LocalPlayer.CharacterAdded:Connect(walkWith)
	Camera.changed:connect(function(mode)
		if mode == "Avatar" then
			local character = Players.LocalPlayer.Character
			if character then
				task.spawn(walkWith, character)
			end
			local object = camera()
			object.CameraType = Enum.CameraType.Custom
			if seat then
				Seat.toy(object, false)
			else
				object.FieldOfView = FOV
			end
		end
	end)
	Frame.on("Camera", update)
	if Holes.current then
		begin(Holes.current)
	end
end

return Camera
