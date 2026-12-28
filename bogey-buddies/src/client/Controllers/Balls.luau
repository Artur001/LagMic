--!strict
--[[
	The balls on the screen: how they roll, what they wear, their trails and names (BallKit does the work for one ball).

	Everything that sits on a ball is drawn here, also what party items do to it: another size, ice, bubbles and odd
	shapes follow the fields of `track.ball`. Other code may ask where a ball is drawn and may hang things on it.
]]

local GuiService = game:GetService("GuiService")

local Art = require(script.Parent.Parent.Art)
local BallView = require(script.Parent.Parent.BallKit.BallView)
local Frame = require(script.Parent.Parent.Frame)
local Holes = require(script.Parent.Holes)
local Marks = require(script.Parent.Helper.Marks)
local Preview = require(script.Parent.Parent.BallKit.Preview)
local Settings = require(script.Parent.Settings)
local State = require(script.Parent.State)
local Tags = require(script.Parent.Parent.BallKit.Tags)

local WORN = { Skin = true, Hat = true, Trail = true, Colour = true }

local Balls = {}

local views: { [number]: BallView.BallView } = {}
local unmarked: { [number]: boolean } = {} -- whose name needs another sign
local folder = Instance.new("Folder")
folder.Name = "Balls"

-- Controllers that build on this one. They are looked up when everything runs, and the balls roll without them, too.
local Camera: any = nil
local Controls: any = nil

-- What has to move in this frame. The same two tables all the time.
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local filled = 0
local edition = 0 -- of the art library

local moment: BallView.Moment = {
	dt = 0,
	time = 0,
	calm = false,
	origin = Vector3.zero,
	world = nil :: any,
	eye = Vector3.zero,
	focus = nil,
	focusId = nil,
	me = nil,
	aim = 0,
	look = -Vector3.zAxis,
}

local eye: Tags.Eye = {
	frame = CFrame.identity,
	screen = Vector2.one,
	focal = 1,
	aiming = false,
	cup = nil,
}

-- Where a ball is drawn, in the world. Nil when it is not in play.
function Balls.position(id: number): Vector3?
	local view = views[id]
	return if view and view.seen then view.centre else nil
end

-- How it moves, in studs per second.
function Balls.velocity(id: number): Vector3
	local view = views[id]
	return if view and view.seen then view.velocity else Vector3.zero
end

-- The parts of a ball with its hat, for a Highlight. The model stays the same as long as the racer is here.
function Balls.model(id: number): Model?
	local view = views[id]
	return if view then view.model else nil
end

--[[
	Something from the catalog as it looks on the player's own ball, turning, for the shop. Parent the returned frame; it
	fills its parent, keeps still while nobody can see it, and is gone for good after Destroy. Set its attribute `Still`
	to true for a picture that does not move.
]]
function Balls.preview(kind: string, id: string): GuiObject
	return Preview.new(kind, id, State.mine("Skin") or "classic", State.mine("Colour") or 1)
end

local function sibling(name: string): any
	local module = script.Parent:FindFirstChild(name)
	if not module then
		return nil
	end
	local ok, result = pcall(require :: any, module)
	return if ok then result else nil -- the client's starter has already said why
end

local function forget(id: number)
	local view = views[id]
	if view then
		views[id] = nil
		BallView.destroy(view)
	end
end

-- The ball everything is about: the own one or the one for practice while it plays, otherwise the one we watch.
local function chooseFocus(hole: Holes.Hole)
	local me = hole.sim.me
	local id = me
	local view = if me then views[me] else nil
	if Camera and (not view or view.grow == 0) then
		id = Camera.watching or me
		view = if id then views[id] else nil
	end
	moment.me = me
	moment.focusId = id
	moment.focus = if view and view.seen then view.centre else nil
end

-- The practice ball looks like the own one; whoever is only waiting for the next hole has a look, too.
local function practiceView(): BallView.BallView?
	local view = views[Holes.PRACTICE]
	if not Holes.practice then
		if view then
			forget(Holes.PRACTICE)
		end
		return nil
	end
	local record = State.me()
	if not view and record then
		view = BallView.new(Holes.PRACTICE, record, folder)
		view.toy = true
		views[Holes.PRACTICE] = view
	end
	return view
end

local function update(dt: number)
	local hole = Holes.current
	if not hole then
		return
	end
	local practice, toy = Holes.practice, practiceView()
	if edition ~= Art.get().edition then
		edition = Art.get().edition
		for _, view in views do
			BallView.remake(view)
		end
	end
	local camera = workspace.CurrentCamera
	moment.dt, moment.time = dt, os.clock()
	moment.calm = GuiService.ReducedMotionEnabled or Settings.get("reduceMotion") == true
	moment.origin, moment.world = hole.origin, hole.world
	moment.eye = camera.CFrame.Position
	moment.aim = if Controls and Controls.aiming then Controls.power or 0 else 0
	moment.look = if Camera then Camera.direction() else hole.data.teeLook
	chooseFocus(practice or hole)

	local tracks = hole.sim.tracks
	for id, view in views do
		if view.seen and view ~= toy and not (tracks[id] and tracks[id].ball) then
			BallView.hide(view)
		end
	end
	local count = 0
	for id, track in tracks do
		local view = views[id]
		if not view then
			local record = State.record(id)
			if not record then
				continue -- its record arrives any moment
			end
			view = BallView.new(id, record, folder)
			views[id] = view
			unmarked[id] = true
		end
		count = BallView.step(view, track, moment, parts, frames, count)
	end
	if practice and toy then
		count = BallView.step(toy, practice.sim.tracks[Holes.PRACTICE], moment, parts, frames, count)
	end
	for index = count + 1, filled do
		parts[index] = nil :: any
		frames[index] = nil :: any
	end
	filled = count
	if count > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- The mitten or the feather behind a name.
local function mark(view: BallView.BallView)
	local tag = view.tag
	if not tag then
		return
	end
	unmarked[view.id] = nil
	local help = Marks.of(view.record)
	local old = tag.pill:FindFirstChild("HelpMark")
	if old then
		for index = #tag.drawn, 1, -1 do
			if tag.drawn[index]:IsDescendantOf(old) then
				table.remove(tag.drawn, index)
			end
		end
		old:Destroy()
	end
	if help then
		local new = Marks.new(help, 14)
		new.LayoutOrder = 2
		for _, piece in new:GetChildren() do
			if piece:IsA("GuiObject") then
				table.insert(tag.drawn, piece)
			end
		end
		new.Parent = tag.pill
	end
	tag.written = -1 -- write its transparency again
end

local function updateTags(dt: number)
	local hole = Holes.current
	if not hole then
		return
	end
	local camera = workspace.CurrentCamera
	eye.frame, eye.screen = camera.CFrame, if Camera then Camera.size() else camera.ViewportSize
	eye.focal = eye.screen.Y / 2 / math.tan(math.rad(camera.FieldOfView) / 2)
	eye.aiming = Controls ~= nil and Controls.aiming == true
	eye.cup = hole.origin + hole.data.cupPos
	for _, view in views do
		if unmarked[view.id] then
			mark(view)
		end
		BallView.label(view, eye, dt)
	end
end

-- Speeds at which a ball gets flat, and how much per stud per second.
local SQUASH: { [string]: { number } } = {
	Land = { 11, 0.0055, 0.32 },
	Bounce = { 20, 0.003, 0.2 },
	Kick = { 0, 0.0065, 0.38 },
	BallHit = { 12, 0.004, 0.22 },
}

local function onEvent(id: number, event: any)
	local view, squash = views[id], SQUASH[event.kind]
	if view and squash and event.speed >= squash[1] and not moment.calm then
		BallView.punch(view, event.normal, math.min(event.speed * squash[2], squash[3]))
	end
end

function Balls.start()
	Art.get() -- waits until the game has arrived; after that nothing here waits any more
	folder.Parent = workspace
	Camera, Controls = sibling("Camera"), sibling("Controls")

	State.racerChanged:connect(function(record: State.Record, attribute: string)
		local view = views[State.idOf(record)]
		local toy = views[Holes.PRACTICE]
		if toy and toy.record == record and WORN[attribute] then
			toy.stale = true
		end
		if view and WORN[attribute] then
			view.stale = true
		elseif view and attribute == "Help" then
			unmarked[view.id] = true
		end
	end)
	State.racerRemoved:connect(function(record: State.Record)
		forget(State.idOf(record))
	end)
	Holes.happened:connect(onEvent)
	Holes.closed:connect(function()
		for _, view in views do
			BallView.hide(view)
		end
	end)
	Frame.on("Balls", update)
	Frame.on("Overlay", updateTags)
end

return Balls
