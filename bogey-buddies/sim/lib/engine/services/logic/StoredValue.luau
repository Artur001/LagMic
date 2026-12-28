--!strict
--[[
	What a Roblox cloud service gives back after saving a Luau value as JSON.

		local copy, report = StoredValue.copy(value, typeof)

	The copy shares nothing with the original and follows the JSON rules: a table is either a list or
	a dictionary, number keys of a dictionary become strings, holes in a list stay empty.
	report.problem names a value that cannot be saved ("function", "Vector3", "nan", ...).
	report.lost is true when keys silently disappear because list and dictionary keys are mixed.
	report.length is the number of characters of the saved text, which the size limits count.

	The engine's own typeof has to be passed in, because only it recognises Instances and datatypes.
]]

local StoredValue = {}

export type Report = { problem: string?, lost: boolean, length: number }
type TypeOf = (any) -> string
type Seen = { [any]: boolean? } -- the tables around the current one

local MAX_DEPTH = 400
-- {"t":"buffer","base64":"..."}
local BUFFER_WRAPPER_LENGTH = 27

local function textLength(text: string): number
	local _, shortEscapes = string.gsub(text, '["\\\n\r\t\b\f]', "")
	local _, controls = string.gsub(text, "%c", "")
	local _, shortControls = string.gsub(text, "[\n\r\t\b\f]", "")
	return #text + 2 + shortEscapes + (controls - shortControls) * 5
end

local visit: (value: any, report: Report, typeOf: TypeOf, seen: Seen, depth: number) -> any

local function visitList(
	value: any,
	count: number,
	report: Report,
	typeOf: TypeOf,
	seen: Seen,
	depth: number
): any
	local copy = table.create(count)
	for index = 1, count do
		copy[index] = visit(value[index], report, typeOf, seen, depth)
	end
	report.length += 1 + count
	for key in value do
		if type(key) ~= "number" or key < 1 or key > count or key % 1 ~= 0 then
			report.lost = true
			break
		end
	end
	return copy
end

local function visitDictionary(value: any, report: Report, typeOf: TypeOf, seen: Seen, depth: number): any
	local copy: { [string]: any } = {}
	local count = 0
	for key: any, item in value do
		local keyType = typeOf(key)
		if keyType == "number" then
			key = tostring(key)
		elseif keyType ~= "string" then
			report.problem = report.problem or `{keyType} as a table key`
			return copy
		elseif not utf8.len(key) then
			report.problem = report.problem or "string that is not valid UTF-8"
			return copy
		end
		copy[key] = visit(item, report, typeOf, seen, depth)
		report.length += textLength(key) + 1
		count += 1
	end
	report.length += 1 + math.max(count, 1)
	return copy
end

local function visitTable(value: any, report: Report, typeOf: TypeOf, seen: Seen, depth: number): any
	if seen[value] or depth > MAX_DEPTH then
		report.problem = report.problem or "table that contains itself"
		return nil
	end
	seen[value] = true
	local count = #value
	local copy = if count > 0
		then visitList(value, count, report, typeOf, seen, depth + 1)
		else visitDictionary(value, report, typeOf, seen, depth + 1)
	seen[value] = nil
	return copy
end

function visit(value: any, report: Report, typeOf: TypeOf, seen: Seen, depth: number): any
	local kind = typeOf(value)
	if kind == "table" then
		return visitTable(value, report, typeOf, seen, depth)
	elseif kind == "string" then
		if not utf8.len(value) then
			report.problem = report.problem or "string that is not valid UTF-8"
		end
		report.length += textLength(value)
	elseif kind == "number" then
		if value ~= value or math.abs(value) == math.huge then
			report.problem = report.problem or tostring(value)
		end
		report.length += #tostring(value)
	elseif kind == "boolean" then
		report.length += if value then 4 else 5
	elseif kind == "nil" then
		report.length += 4
	elseif kind == "buffer" then
		local size = buffer.len(value)
		local copy = buffer.create(size)
		buffer.copy(copy, 0, value)
		report.length += math.ceil(size / 3) * 4 + BUFFER_WRAPPER_LENGTH
		return copy
	else
		report.problem = report.problem or kind
	end
	return value
end

function StoredValue.copy(value: any, typeOf: TypeOf): (any, Report)
	local report: Report = { problem = nil, lost = false, length = 0 }
	return visit(value, report, typeOf, {}, 0), report
end

return StoredValue
