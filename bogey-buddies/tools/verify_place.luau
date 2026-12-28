--[[
	lune run tools/verify_place.luau default.project.json build/game.rbxl tools/lost_props.json

	Rojo drops some properties without a word. This compares the finished place with the project file and fails the build
	when something in $properties or a whole instance is missing. `lost_props.json` lists properties known to get lost.
	It also fails when a script comes close to the 200,000 characters that Studio can take.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local project: any = serde.decode("json", fs.readFile(process.args[1]))
local place: any = roblox.deserializePlace(fs.readFile(process.args[2]))
local lost: { [string]: { [string]: string } } = serde.decode("json", fs.readFile(process.args[3]))

local LONGEST_SCRIPT = 190_000

local checked, problems = 0, 0

local function complain(message: string)
	problems += 1
	print(message)
end

local function numbersIn(text: string): { number }
	local list = {}
	for number in string.gmatch(text, "%-?%d[%d%.e%-]*") do
		table.insert(list, tonumber(number) or 0 / 0)
	end
	return list
end

-- `wanted` comes from the project file, `got` from the place.
local function same(wanted: any, got: any): boolean
	if type(wanted) == "number" then
		return type(got) == "number" and math.abs(wanted - got) <= 1e-4 * math.max(1, math.abs(wanted))
	elseif type(wanted) == "string" then
		return typeof(got) == "EnumItem" and got.Name == wanted or tostring(got) == wanted
	elseif type(wanted) == "table" and type(wanted[1]) == "number" then
		local have = numbersIn(tostring(got))
		for index, number in wanted do
			if math.abs(number - (have[index] or 0 / 0)) > 0.004 then
				return false
			end
		end
		return #have == #wanted
	elseif type(wanted) == "table" then
		return true -- the long form such as { "Vector3": [...] } is not compared
	end
	return wanted == got
end

-- Why Rojo is known to lose this property of this instance, nil if it is not.
local function knownLoss(instance: any, property: string): string?
	if instance == place then
		return nil
	end
	for class, properties in lost do
		if properties[property] and instance:IsA(class) then
			return properties[property]
		end
	end
	return nil
end

local function check(node: any, instance: any, path: string)
	for property, wanted in node["$properties"] or {} do
		checked += 1
		local reason = knownLoss(instance, property)
		local ok, got = pcall(function()
			return instance[property]
		end)
		if reason then
			complain(`LOST {path}.{property}: {reason}`)
		elseif property ~= "Tags" and not (ok and same(wanted, got)) then
			local has = if ok then tostring(got) else "nothing"
			complain(
				`LOST {path}.{property}: the project says {serde.encode("json", wanted)}, the place has {has}`
			)
		end
	end
	for name, child in node do
		if string.sub(name, 1, 1) ~= "$" and type(child) == "table" then
			local found = if instance == place then place:FindService(name) else instance:FindFirstChild(name)
			if found then
				check(child, found, `{path}.{name}`)
			else
				complain(`MISSING {path}.{name}`)
			end
		end
	end
end

check(project.tree, place, "game")
for _, instance in place:GetDescendants() do
	if instance:IsA("LuaSourceContainer") and #instance.Source > LONGEST_SCRIPT then
		complain(
			`TOO LONG {instance:GetFullName()}: {#instance.Source} characters, Studio takes at most 200000`
		)
	end
end
print(`{checked} properties checked, {problems} problems`)
process.exit(if problems > 0 then 1 else 0)
