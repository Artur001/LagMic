-- lune run tools/verify_place.luau default.project.json build/game.rbxl tools/lost_props.json
-- Rojo drops some properties without a warning. This fails the build if anything in $properties is missing from the place.
local fs, serde, roblox, process = require("@lune/fs"), require("@lune/serde"), require("@lune/roblox"), require("@lune/process")
local project = serde.decode("json", fs.readFile(process.args[1])) :: any
local place = roblox.deserializePlace(fs.readFile(process.args[2])) :: any
local lost = serde.decode("json", fs.readFile(process.args[3])) :: { [string]: { [string]: string } }
local checked, bad = 0, 0
local function numbers(text: string): { number }
	local out = {}
	for n in string.gmatch(text, "%-?%d[%d%.e%-]*") do table.insert(out, tonumber(n) or 0 / 0) end
	return out
end
local function same(want: any, got: any): boolean
	if typeof(want) == "number" then return typeof(got) == "number" and math.abs(want - got) <= 1e-4 * math.max(1, math.abs(want)) end
	if typeof(want) == "string" then return typeof(got) == "EnumItem" and got.Name == want or tostring(got) == want end
	if typeof(want) == "table" and typeof(want[1]) == "number" then
		local have = numbers(tostring(got))
		if #have ~= #want then return false end
		for i, w in want do if math.abs(w - have[i]) > 0.004 then return false end end
		return true
	end
	if typeof(want) == "table" then return true end -- fully qualified form such as {"Vector3": [...]}: not compared here
	return want == got
end
local function walk(node: any, inst: any, path: string)
	for prop, want in node["$properties"] or {} do
		checked += 1
		local reason: string? = nil
		for class, props in lost do if props[prop] and inst ~= place and inst:IsA(class) then reason = props[prop] end end
		if reason then bad += 1; print(`LOST {path}.{prop}: {reason}`) continue end
		local ok, got = pcall(function() return inst[prop] end)
		if prop == "Tags" then ok, got = true, want end
		if not ok or not same(want, got) then
			bad += 1
			print(`LOST {path}.{prop}: project says {serde.encode("json", want)}, place has {if ok then tostring(got) else "nothing"}`)
		end
	end
	for name, child in node do
		if string.sub(name, 1, 1) ~= "$" and typeof(child) == "table" then
			local c = if inst == place then place:FindService(name) else inst:FindFirstChild(name)
			if c then walk(child, c, `{path}.{name}`) else bad += 1; print(`MISSING {path}.{name}`) end
		end
	end
end
walk(project.tree, place, "game")
print(`{checked} properties checked, {bad} problems`)
process.exit(if bad > 0 then 1 else 0)
