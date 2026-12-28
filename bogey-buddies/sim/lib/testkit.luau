--!strict
-- A tiny test runner: test(name, fn), check(...) helpers, finish() prints a summary and sets the exit code.

local Testkit = {}

local passed, failed = 0, 0
local filter = host.getenv("TEST_FILTER")

function Testkit.test(name, fn)
	if filter and not string.find(name, filter, 1, true) then
		return
	end
	local start = os.clock()
	local ok, err = xpcall(fn, function(message)
		return `{message}\n{debug.traceback(nil, 2)}`
	end)
	local ms = math.floor((os.clock() - start) * 1000 + 0.5)
	if ok then
		passed += 1
		print(`  ok    {name} ({ms} ms)`)
	else
		failed += 1
		print(`  FAIL  {name} ({ms} ms)\n        {string.gsub(err, "\n", "\n        ")}`)
	end
end

function Testkit.check(condition, message)
	if not condition then
		error(message or "check failed", 2)
	end
end

function Testkit.near(actual, expected, tolerance, label)
	if not (math.abs(actual - expected) <= tolerance) then
		error(`{label or "value"}: expected {expected} +- {tolerance}, got {actual}`, 2)
	end
end

function Testkit.equal(actual, expected, label)
	if actual ~= expected then
		error(`{label or "value"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

function Testkit.finish()
	print(`{passed} passed, {failed} failed`)
	host.exit(if failed > 0 then 1 else 0)
end

return Testkit
