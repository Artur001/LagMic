--!strict
--[[
	Finds the holes, courses, props and materials that the course kit made (docs/CONTENT_FORMAT.md).
	The returned tables are shared by everybody: never change them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoleData = require(script.Parent.Physics.HoleData)

export type Hole = {
	id: string,
	course: string,
	index: number,
	name: string,
	par: number,
	hint: string?,
	physics: any,
	terrain: any?,
	path: { { number } },
	gallery: { number },
	flyover: { { number } },
	art: any,
	solver: any?,
	walk: any?, -- clubhouse only
	spots: any?, -- clubhouse only
}

export type Course = {
	id: string,
	name: string,
	tagline: string,
	difficulty: number,
	holes: { string },
	music: string,
	ambience: string,
	air: string,
	cover: string,
	flag: string,
	accent: string,
	titleFont: string,
	lighting: { [string]: { [string]: any } },
	painted: { sky: string, [string]: any }?, -- a sky of our own and the light that goes with it, see Theme.luau
	terrainColors: { [string]: string },
}

local Content = {}

local root = ReplicatedStorage:WaitForChild("Content")

local function load(folder: string, name: string): any
	local module = root:WaitForChild(folder):FindFirstChild(name)
	if not module then
		error(`there is no {folder} file called "{name}"`, 3)
	end
	return require(module) :: any
end

function Content.hole(id: string): Hole
	return load("Holes", id)
end

-- The part of a hole the ball simulation needs.
function Content.physics(id: string): HoleData.HoleData
	return HoleData.parse(load("Holes", id))
end

function Content.course(id: string): Course
	return load("Courses", id)
end

function Content.prop(name: string): any
	return load("Props", name)
end

function Content.hasProp(name: string): boolean
	return root:WaitForChild("Props"):FindFirstChild(name) ~= nil
end

function Content.looks(): any
	return require(root:WaitForChild("Looks")) :: any
end

-- Which mesh and picture is in which art file. There is one index per art file; this is all of them together.
function Content.artIndex(): any
	local index = { files = {}, meshes = {}, looks = {}, images = {} } :: any
	local folder = root:FindFirstChild("ArtIndex")
	for _, module in if folder then folder:GetChildren() else {} do
		local own = require(module) :: any
		for section, entries in index do
			for name, entry in own[section] do
				entries[name] = entry
			end
		end
	end
	return index
end

-- All courses, easiest first.
function Content.courses(): { Course }
	local list = {}
	for _, module in root:WaitForChild("Courses"):GetChildren() do
		table.insert(list, require(module) :: any)
	end
	table.sort(list, function(a: Course, b: Course)
		return if a.difficulty ~= b.difficulty then a.difficulty < b.difficulty else a.id < b.id
	end)
	return list
end

-- Holes float far away from each other: the next one is built while the current one is still played, and must not be
-- seen as an island at the horizon. The numbers stay multiples of 4, the size of a terrain cell.
function Content.origin(slot: number): Vector3
	return Vector3.new(slot * 6000, 100, 0)
end

Content.CLUBHOUSE_ORIGIN = Vector3.new(0, 100, 8000)

return Content
