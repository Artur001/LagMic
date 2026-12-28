--[[
	Proves that holes can be played, and shows what is wrong with them. tools/solver/README.md explains the report.

		rosim tools/solve.luau <hole.json ...> [--quick] [--write] [--json] [--out folder] [--seed n]
		rosim tools/solve.luau <hole.json ...> --bold [--write]

	--quick  fewer shots and rounds, for a first look while building
	--write  puts the result into the hole file (field "solver"), where the game and the bots find it
	--bold   works out only the bold line of holes that have been solved before, in a few seconds
	--json   prints the whole result as one line of JSON per hole
	--out    writes the reports to <folder>/<hole>.txt and prints one line per hole

	Run it from the project root. Exit code 1: a hole cannot be finished or is not safe, 2: wrong use.
]]

local function run(path)
	return assert(host.compile(host.readFile(path), `={path}`))()
end

local Modules = run("sim/lib/modules.luau")
local shared = Modules.mount("src/shared", "Shared")
local solver = Modules.mount("tools/solver", "Solver", { shared = shared, host = host })
local Judge = solver("Judge")
local Report = solver("Report")

local function fail(message)
	host.writeErr(`solve: {message}\n`)
	host.exit(2)
end

local function readArguments()
	local options, files = {}, {}
	local flags = { ["--quick"] = "quick", ["--write"] = "write", ["--json"] = "json", ["--bold"] = "bold" }
	local i = 1
	while i <= #host.args do
		local word = host.args[i]
		if flags[word] then
			options[flags[word]] = true
		elseif word == "--seed" or word == "--out" then
			i += 1
			local value = host.args[i]
			if word == "--seed" then
				value = tonumber(value)
			end
			if not value then
				fail(`{word} needs a value`)
			end
			options[string.sub(word, 3)] = value
		elseif string.sub(word, 1, 2) == "--" then
			fail(`unknown option {word}`)
		else
			table.insert(files, word)
		end
		i += 1
	end
	if #files == 0 then
		fail(
			"which hole? Usage: rosim tools/solve.luau <hole.json ...> [--quick] [--write] [--json] [--out folder]"
		)
	end
	return options, files
end

-- Puts a block into the hole file, unless somebody has built the hole again in the meantime.
local function save(path, text, block)
	if host.readFile(path) ~= text then
		host.writeErr(`solve: {path} has changed while it was checked, nothing written\n`)
		return false
	end
	host.writeFile(path, Judge.intoFile(text, block))
	return true
end

local options, files = readArguments()
local allFine = true
for _, path in files do
	if not host.exists(path) then
		fail(`cannot find {path}`)
	end
	local text = host.readFile(path)
	local file = host.jsonDecode(text)
	if not file.physics then
		continue -- the clubhouse is not a hole
	end
	if options.bold then
		if not file.solver then
			host.writeErr(`solve: {path} has to be solved first, without --bold\n`)
			allFine = false
			continue
		end
		local bold, block = Judge.bold(file)
		host.write(string.format("%-9s %s\n", file.id, Report.bold(bold)))
		if options.write then
			allFine = save(path, text, block) and allFine
		end
		continue
	end
	local started = os.clock()
	local result = Judge.hole(file, options)
	local seconds = os.clock() - started
	allFine = allFine and result.ok

	if options.write then
		allFine = save(path, text, result.block) and allFine
	end
	if options.out then
		host.writeFile(`{options.out}/{result.id}.txt`, Report.full(result, seconds))
	end
	if options.json then
		host.write(host.jsonEncode(result) .. "\n")
	elseif options.out then
		host.write(Report.brief(result))
	else
		host.write(Report.full(result, seconds) .. "\n")
	end
end
host.exit(if allFine then 0 else 1)
