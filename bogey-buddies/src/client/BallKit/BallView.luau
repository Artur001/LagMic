--!strict
--[[
	One ball as the player sees it: it rolls the way it moves, squashes when it hits something hard, carries a hat that
	stays upright, leaves a trail and has a name. Only looks: where the ball is comes from the simulation.

	Everything that moves is only written down here (BallView.step); the controller moves the parts of all balls at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BallSim = require(ReplicatedStorage.Shared.Physics.BallSim)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Colours = require(ReplicatedStorage.Shared.Colours)
local Figures = require(script.Parent.Figures)
local Floor = require(script.Parent.Floor)
local HoleSim = require(ReplicatedStorage.Shared.Netcode.HoleSim)
local PhysicsConfig = require(ReplicatedStorage.Shared.Physics.PhysicsConfig)
local Shadow = require(script.Parent.Shadow)
local SimClient = require(ReplicatedStorage.Shared.Netcode.SimClient)
local Tags = require(script.Parent.Tags)
local Trails = require(script.Parent.Trails)
local Values = require(script.Parent.Parent.World.Values)
local World = require(ReplicatedStorage.Shared.Physics.World)

export type BallView = {
	id: number,
	record: any,
	toy: boolean, -- only for practice: a little see-through, in a ring of paper that does not roll
	model: Model, -- the ball and its hat
	folder: Folder, -- what is not part of the ball itself
	carrier: Part, -- follows the ball without rolling; trail and name hang on it
	stale: boolean, -- something was put on or off
	worn: { [string]: any }, -- what is built now
	skin: Figures.Figure?,
	hat: Figures.Figure?,
	hatTop: number,
	shell: Figures.Figure?, -- ice or a bubble around the ball
	shellName: string,
	ring: Figures.Figure?, -- of a toy
	shape: Figures.Figure?, -- shown instead of the ball
	shapeName: string,
	trail: Trails.BallTrail?,
	tag: Tags.Tag?,
	shadow: Shadow.Shadow?,

	seen: boolean, -- was shown in the frame before
	centre: Vector3, -- where it is drawn, in the world
	velocity: Vector3,
	state: number,
	since: number, -- seconds in this state
	roll: CFrame,
	way: Vector3, -- the direction it moves in
	facing: Vector3, -- the hat's front
	up: Vector3, -- the hat's up
	lean: Vector3, -- the hat's tilt, a spring
	leanSpeed: Vector3,
	hop: number, -- the hat's height above the ball, a spring
	hopSpeed: number,
	grow: number, -- 0 = gone, 1 = there, a spring when it comes back
	growSpeed: number,
	size: number, -- 1 for a ball of the usual size
	hit: number, -- seconds since the last squash began
	hitStrength: number, -- how flat it gets; negative = longer instead
	hitNormal: Vector3,
	hitAxis: Vector3, -- the ball's own axis that points along hitNormal
	together: boolean, -- lies where the ball lies that everything is about
	turning: number, -- the clock of propellers, faster when the ball is
	fade: number,
}

-- What is the same for all balls in this frame.
export type Moment = {
	dt: number,
	time: number,
	calm: boolean, -- reduced motion
	origin: Vector3,
	world: World.World,
	eye: Vector3, -- the camera
	focus: Vector3?, -- the ball everything is about: the own one, or the one we watch
	focusId: number?,
	me: number?, -- the own ball
	aim: number, -- power of the own shot that is being aimed, 0 to 1
	look: Vector3, -- where the player looks, for the own hat
}

local REST, MOVING, HAZARD, HELD, SUNK, FROZEN =
	BallSim.REST, BallSim.MOVING, BallSim.HAZARD, BallSim.HELD, BallSim.SUNK, BallSim.FROZEN

local ZERO, ONE, UP = Vector3.zero, Vector3.one, Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local SHAPES = { "shape_cube", "shape_egg", "shape_star" }

local SUNK_SECONDS = 0.9 -- how long a ball is seen lying in the cup
local SQUASH_SECONDS = 0.45
local HARD_SHIVER = 0.55 -- aiming harder than this makes the ball nervous
local FADE_STEP = 0.1
local SEE_THROUGH = 0.65
local TOY_FADE = 0.4
local WAITS = 1.2 -- so long after the ball has come to rest its hat turns to the owner
local RING_FRONT = -Vector3.zAxis
local GLANCE = CFrame.Angles(0, math.rad(24), 0)

local BallView = {}

local function carrierPart(parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Carrier"
	part.Size = Vector3.one * 0.05
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

function BallView.new(id: number, record: Configuration, parent: Instance): BallView
	local folder = Instance.new("Folder")
	folder.Name = `Ball{id}`
	local model = Instance.new("Model")
	model.Name = "Ball"
	model.Parent = folder
	folder.Parent = parent
	return {
		id = id,
		record = record,
		toy = false,
		model = model,
		folder = folder,
		carrier = carrierPart(folder),
		stale = true,
		worn = {},
		skin = nil,
		hat = nil,
		hatTop = 0,
		shell = nil,
		shellName = "",
		ring = nil,
		shape = nil,
		shapeName = "",
		trail = nil,
		tag = nil,
		shadow = nil,
		seen = false,
		centre = ZERO,
		velocity = ZERO,
		state = REST,
		since = 0,
		roll = CFrame.identity,
		way = -Vector3.zAxis,
		facing = -Vector3.zAxis,
		up = UP,
		lean = ZERO,
		leanSpeed = ZERO,
		hop = 0,
		hopSpeed = 0,
		grow = 0,
		growSpeed = 0,
		size = 1,
		hit = math.huge,
		hitStrength = 0,
		hitNormal = UP,
		hitAxis = UP,
		together = false,
		turning = 0,
		fade = 0,
	}
end

function BallView.destroy(view: BallView)
	view.folder:Destroy()
end

-- The art library has changed. What would look different now is made again in the next frame; `pictures`: whatever shows one.
function BallView.refresh(view: BallView, pictures: boolean)
	if view.skin and not Figures.isCurrent(view.skin) then
		view.worn.Skin, view.stale = nil, true
	end
	if view.hat and not Figures.isCurrent(view.hat) then
		view.worn.Hat, view.stale = nil, true
	end
	if pictures then
		view.worn.Trail, view.stale = nil, true
		if view.shadow then
			Shadow.destroy(view.shadow)
			view.shadow = nil
		end
		if view.tag then
			Tags.destroy(view.tag)
			view.tag = nil
		end
	end
end

-- Says whether an attribute of the record differs from what is built, and remembers it.
local function changed(view: BallView, name: string): boolean
	local value = view.record:GetAttribute(name)
	if view.worn[name] == value then
		return false
	end
	view.worn[name] = value
	return true
end

-- Puts on what the racer's record says. Rebuilds only what is different.
local function dress(view: BallView, mine: boolean)
	view.stale = false
	local recoloured = changed(view, "Colour")
	local colour = Colours.of(view.record:GetAttribute("Colour") or 1)

	local newSkin, newHat, newTrail = changed(view, "Skin"), changed(view, "Hat"), changed(view, "Trail")
	local entry = Catalog.get("Skin", view.worn.Skin or "") or Catalog.list("Skin")[1]
	if newSkin or view.skin == nil or (recoloured and entry.tint) then
		if view.skin then
			Figures.destroy(view.skin)
		end
		view.skin = Figures.new(`ball_{entry.id}`, if entry.tint then colour else nil, view.model)
	end
	if newHat then
		if view.hat then
			Figures.destroy(view.hat)
		end
		local hat = Catalog.get("Hat", view.worn.Hat or "")
		view.hat = if hat then Figures.new(`hat_{hat.id}`, nil, view.model) else nil
		view.hatTop = if view.hat then Figures.top(view.hat) else 0
	end
	local trail = Catalog.get("Trail", view.worn.Trail or "")
	if newTrail or (recoloured and trail and trail.tint) then
		if view.trail then
			Trails.destroy(view.trail)
		end
		view.trail = if trail then Trails.new(trail.id, colour, view.carrier, view.folder) else nil
	end

	if mine and view.tag then
		Tags.destroy(view.tag)
		view.tag = nil
	elseif not mine then
		local tag = view.tag or Tags.new(view.record, view.carrier)
		view.tag = tag
		Tags.colour(tag, view.record:GetAttribute("Colour") or 1)
	end
	if view.seen and (newSkin or newHat) then
		-- A new look pops up instead of just being there.
		view.grow, view.growSpeed = math.min(view.grow, 0.75), 4
	end
	view.seen = false
end

--[[
	The ball hit something: it gets flat along `normal` for a moment (`strength` 0 to 0.4), or longer when the strength is
	negative. A round thing can turn unnoticed, so the ball's nearest own axis is turned into the direction first: then
	flattening it is only a matter of its size.
]]
function BallView.punch(view: BallView, normal: Vector3, strength: number)
	if normal.Magnitude < 0.5 or (view.hit < 0.1 and math.abs(strength) < math.abs(view.hitStrength)) then
		return
	end
	normal = normal.Unit
	local own = view.roll:VectorToObjectSpace(normal)
	local best, most = AXES[1], 0
	for _, axis in AXES do
		local share = own:Dot(axis)
		if math.abs(share) > math.abs(most) then
			best, most = axis, share
		end
	end
	local direction = view.roll:VectorToWorldSpace(best) * math.sign(most)
	local axis = direction:Cross(normal)
	if axis.Magnitude > 1e-3 then
		view.roll = CFrame.fromAxisAngle(axis.Unit, math.asin(math.min(axis.Magnitude, 1))) * view.roll
	end
	view.hit, view.hitStrength, view.hitNormal, view.hitAxis = 0, strength, normal, best
	if normal.Y > 0.5 then
		view.hopSpeed = math.min(view.hopSpeed + math.abs(strength) * 16, 6)
	end
end

-- How flat the ball is right now.
local function flatness(view: BallView, dt: number): number
	if view.hit > SQUASH_SECONDS then
		return 0
	end
	view.hit += dt
	if view.hit > SQUASH_SECONDS then
		return 0
	end
	return view.hitStrength * math.exp(-9 * view.hit) * math.cos(20 * view.hit)
end

local function wrap(view: BallView, slot: "shell" | "shape", name: string)
	local slots: any = view
	if slots[`{slot}Name`] == name then
		return
	end
	slots[`{slot}Name`] = name
	if slots[slot] then
		Figures.destroy(slots[slot])
	end
	slots[slot] = if name ~= "" then Figures.new(name, nil, view.model) else nil
end

-- Moves `value` towards 1 like a jelly, or straight down to 0.
local function growTowards(view: BallView, target: number, dt: number, calm: boolean)
	if target == 0 then
		view.grow, view.growSpeed = math.max(view.grow - dt / 0.16, 0), 0
	elseif calm then
		view.grow, view.growSpeed = math.min(view.grow + dt / 0.16, 1), 0
	elseif view.grow ~= 1 then
		view.growSpeed += ((1 - view.grow) * 420 - view.growSpeed * 22) * dt
		view.grow = math.max(view.grow + view.growSpeed * dt, 0)
		if math.abs(view.grow - 1) < 0.004 and math.abs(view.growSpeed) < 0.05 then
			view.grow, view.growSpeed = 1, 0
		end
	end
end

-- The hat leans back in the wind, and swings when the ball changes its mind.
local function swingHat(view: BallView, dt: number, calm: boolean): boolean
	if calm then
		view.lean, view.leanSpeed, view.hop, view.hopSpeed = ZERO, ZERO, 0, 0
		return false
	end
	local wind = view.velocity * FLAT * -0.0065
	if wind.Magnitude > 0.42 then
		wind = wind.Unit * 0.42
	end
	view.leanSpeed += ((wind - view.lean) * 190 - view.leanSpeed * 13) * dt
	view.lean += view.leanSpeed * dt
	view.hopSpeed -= (view.hop * 60 + 22) * dt
	view.hop += view.hopSpeed * dt
	if view.hop <= 0 then
		view.hop, view.hopSpeed = 0, if view.hopSpeed < -2.5 then view.hopSpeed * -0.3 else 0
	end
	if wind == ZERO and view.hop == 0 and view.lean.Magnitude < 0.004 and view.leanSpeed.Magnitude < 0.04 then
		view.lean, view.leanSpeed = ZERO, ZERO
		return false
	end
	return true
end

-- How close another ball is when it covers the one that counts.
local function reachOf(view: BallView): number
	return view.size + 0.15
end

local function isTogether(view: BallView, moment: Moment): boolean
	local focus = moment.focus
	return focus ~= nil and view.id ~= moment.focusId and (view.centre - focus).Magnitude < reachOf(view)
end

-- Others are see-through where they cover the ball that counts, or the way we look at it.
local function fadeFor(view: BallView, moment: Moment): number
	local focus = moment.focus
	if view.toy then
		return TOY_FADE
	elseif not focus or view.id == moment.focusId then
		return 0
	elseif view.together then
		return SEE_THROUGH
	end
	local reach = reachOf(view)
	local sight = focus - moment.eye
	local length = sight.Magnitude
	if length < 1 then
		return 0
	end
	local along = (view.centre - moment.eye):Dot(sight) / length
	if along <= 0 or along >= length then
		return 0
	end
	local beside = (moment.eye + sight * (along / length) - view.centre).Magnitude
	return if beside < reach then SEE_THROUGH else 0
end

local function setFade(view: BallView, wanted: number, dt: number)
	view.fade += math.clamp(wanted - view.fade, -4 * dt, 4 * dt)
	local shown = math.round(view.fade / FADE_STEP) * FADE_STEP
	local gone = view.grow <= 0.02
	if view.skin then
		Figures.fade(view.skin, if gone or view.shape then 1 else shown)
	end
	if view.hat then
		Figures.fade(view.hat, if gone then 1 else shown)
	end
	if view.shape then
		Figures.fade(view.shape, if gone then 1 else shown)
	end
	if view.shell then
		Figures.fade(view.shell, if gone then 1 else shown)
	end
	if view.ring then
		Figures.fade(view.ring, if gone then 1 else 0)
	end
end

-- Another hole, or the racer is gone: nothing of the ball stays visible.
function BallView.hide(view: BallView)
	view.seen, view.state, view.grow, view.growSpeed = false, REST, 0, 0
	view.velocity = ZERO
	setFade(view, view.fade, 0)
	if view.shadow then
		Shadow.hide(view.shadow)
	end
	if view.trail then
		Trails.wipe(view.trail)
	end
end

local stride: Trails.Step = {
	dt = 0,
	time = 0,
	travelled = 0,
	grounded = false,
	floor = ZERO,
	normal = UP,
	heading = UP,
	scale = 1,
}

-- One frame. Adds everything that has to move to the lists for BulkMoveTo and returns the new number of entries.
function BallView.step(
	view: BallView,
	track: SimClient.Track,
	moment: Moment,
	parts: { BasePart },
	frames: { CFrame },
	count: number
): number
	local ball = track.ball
	if not ball then
		return count
	end
	local mine = view.toy or view.id == moment.me
	if view.toy and not view.ring then
		view.ring = Figures.new("paper_ring", nil, view.model)
	end
	if view.stale then
		dress(view, mine)
	end
	local dt = math.min(moment.dt, 0.05)
	local centre = moment.origin + track.pos
	local state = ball.state
	local radius = ball.radius
	local normal = ball.groundNormal
	local grounded = ball.airTicks < 3

	-- The first sight of a ball, a portal, or a ball put back: nothing in between is shown.
	local delta = centre - view.centre
	local jumped = not view.seen or delta.Magnitude > PhysicsConfig.SPEED_LIMIT * 1.5 * moment.dt + 1
	if jumped then
		delta = ZERO
		if view.trail then
			Trails.jump(view.trail)
		end
	end
	local travelled = delta.Magnitude

	if state ~= view.state then
		if view.seen and state == MOVING then
			local speed = ball.vel.Magnitude
			if (view.state == REST or view.state == HELD) and speed > 12 and not moment.calm then
				BallView.punch(view, ball.vel, -math.min(speed / 330, 0.3))
			end
			if view.state == HELD then
				view.grow = 1
			end
		end
		view.state, view.since = state, 0
	end
	if not view.seen then
		view.since = if state == SUNK then SUNK_SECONDS else 0
	end
	view.since += dt
	view.seen, view.centre = true, centre
	view.velocity = if state == MOVING then ball.vel else ZERO

	-- Size
	local gone = state == HAZARD or state == HELD or (state == SUNK and view.since > SUNK_SECONDS)
	local grow, size = view.grow, view.size
	growTowards(view, if gone then 0 else 1, dt, moment.calm)
	local wantedSize = radius / PhysicsConfig.BALL_RADIUS
	view.size += (wantedSize - view.size) * (1 - math.exp(-10 * dt))
	if math.abs(view.size - wantedSize) < 0.005 then
		view.size = wantedSize
	end
	local flat = flatness(view, dt)
	local scale = math.max(view.size * view.grow, 0.05)

	-- Rolling. Balls that ride on something that moves lie still on it.
	local rolls = travelled > 1e-4 and (state == MOVING or state == SUNK)
	if rolls then
		view.way = if (delta * FLAT).Magnitude > travelled * 0.2 then (delta * FLAT).Unit else view.way
		local axis = normal:Cross(delta)
		if axis.Magnitude > 1e-5 and math.abs(flat) < 0.05 then
			view.roll = (CFrame.fromAxisAngle(axis.Unit, axis.Magnitude / radius) * view.roll):Orthonormalize()
		end
	end

	-- What wraps the ball
	wrap(
		view,
		"shell",
		if state == FROZEN then "ice_shell" elseif ball.bubble > 0 then "bubble_shell" else ""
	)
	wrap(view, "shape", if ball.wobble > 0 then SHAPES[view.id % #SHAPES + 1] else "")
	local dressed = view.shell ~= nil or view.shape ~= nil

	-- The hat
	local hat = view.hat
	local swinging, turns = false, false
	if hat then
		swinging = swingHat(view, dt, moment.calm)
		turns = #hat.movers > 0 and not moment.calm
		view.turning += dt * (1 + view.velocity.Magnitude * 0.05)
		local ahead = view.way
		if state ~= MOVING then
			local aim = track.aim
			ahead = if mine then moment.look elseif aim then HoleSim.direction(aim.yaw) else view.facing
		end
		local blend = 1 - math.exp(-10 * dt)
		if mine and state == REST and view.since > WAITS and moment.aim <= 0 and not moment.calm then
			-- While the ball waits for its owner the hat looks at them, a little from the side.
			ahead = GLANCE * -moment.look
			blend = 1 - math.exp(-4 * dt)
		end
		if ahead:Dot(view.facing) < 0.9999 then
			local facing = view.facing:Lerp(ahead, blend)
			-- Exactly the other way round there is no shortest way to turn: take any.
			view.facing = if facing.Magnitude > 0.05 then facing.Unit else ahead
			swinging = true
		end
		local up = if grounded and normal.Y < 0.5 then normal else UP
		if up:Dot(view.up) < 0.9999 then
			local new = view.up:Lerp(up, blend)
			view.up = if new.Magnitude > 0.05 then new.Unit else up
			swinging = true
		else
			view.up = up
		end
	end

	-- A ball about to be hit hard cannot hold still.
	local power = if mine then moment.aim elseif track.aim then track.aim.power / 255 else 0
	local shiver = if moment.calm or state == MOVING then 0 else math.max(power - HARD_SHIVER, 0)
	local shown = centre
	local spin = view.roll
	if shiver > 0 then
		local strength, time = shiver * shiver * 0.3, moment.time * 60
		shown += Vector3.new(math.sin(time * 1.3), 0, math.cos(time * 1.7)) * strength
		spin = CFrame.Angles(math.sin(time * 0.9) * strength * 3, 0, math.cos(time * 1.1) * strength * 3)
			* spin
	end
	if flat ~= 0 then
		shown -= view.hitNormal * (radius * flat)
	end

	local alive = jumped
		or travelled > 1e-5
		or flat ~= 0
		or shiver > 0
		or swinging
		or turns
		or dressed
		or view.grow ~= grow
		or view.size ~= size
		or view.hit < SQUASH_SECONDS + 0.1
	if alive and view.grow > 0.02 then
		local squash = if flat == 0 then ONE else ONE * (1 + flat / 2) - view.hitAxis * (flat * 1.5)
		local base = spin + shown
		local skin = view.skin
		if skin and not view.shape then
			Figures.shape(skin, scale, squash)
			count = Figures.place(skin, base, 0, parts, frames, count)
		end
		local shape = view.shape
		if shape then
			Figures.shape(shape, scale, squash)
			count = Figures.place(shape, base, 0, parts, frames, count)
		end
		local shell = view.shell
		if shell then
			Figures.shape(shell, scale, ONE)
			count =
				Figures.place(shell, CFrame.Angles(0, moment.time * 0.6, 0) + shown, 0, parts, frames, count)
		end
		local ring = view.ring
		if ring then
			Figures.shape(ring, scale, ONE)
			local up = if grounded and normal.Y > 0.5 then normal else UP
			count = Figures.place(ring, Values.standing(shown, up, RING_FRONT), 0, parts, frames, count)
		end
		if hat then
			local up = (view.up + view.lean).Unit
			local top = shown
				+ up * (radius / PhysicsConfig.BALL_RADIUS * 0.5 * view.grow * (1 - flat) + view.hop)
			Figures.shape(hat, scale, ONE)
			count =
				Figures.place(hat, Values.standing(top, up, view.facing), view.turning, parts, frames, count)
		end
	end

	-- Trail and name hang on the carrier.
	if jumped or travelled > 1e-5 then
		count += 1
		parts[count] = view.carrier
		frames[count] = Values.standing(centre, if grounded then normal else UP, view.way)
	end
	local trail = view.trail
	if trail and (rolls or Trails.busy(trail)) then
		stride.dt, stride.time = dt, moment.time
		stride.travelled = if rolls and state == MOVING then travelled else 0
		stride.grounded, stride.normal = grounded and not ball.riding, normal
		stride.floor = centre - normal * radius
		stride.heading, stride.scale = view.way, view.size
		count = Trails.step(trail, stride, parts, frames, count)
	end

	-- The spot below a flying ball
	local flying = (state == MOVING and not grounded) or state == FROZEN
	local floor, slope = nil, UP
	if flying then
		floor, slope = Floor.below(moment.world, track.pos)
	end
	if floor and track.pos.Y - floor > radius + 0.05 then
		local shadow = view.shadow or Shadow.new(view.folder)
		view.shadow = shadow
		count = Shadow.show(
			shadow,
			moment.origin + Vector3.new(track.pos.X, floor, track.pos.Z),
			slope,
			track.pos.Y - floor - radius,
			radius,
			parts,
			frames,
			count
		)
	elseif view.shadow then
		Shadow.hide(view.shadow)
	end

	view.together = isTogether(view, moment)
	setFade(view, fadeFor(view, moment), moment.dt)
	return count
end

-- After the camera has moved: the name.
function BallView.label(view: BallView, eye: Tags.Eye, dt: number)
	local tag = view.tag
	if tag then
		local height = 0.62 * view.size + view.hatTop * view.size + 0.25
		if math.abs(tag.gui.StudsOffsetWorldSpace.Y - height) > 0.02 then
			Tags.lift(tag, height)
		end
		local hidden = not view.seen or view.grow < 0.5 or view.together
		Tags.update(tag, eye, view.centre + UP * height, hidden, dt)
	end
end

return BallView
