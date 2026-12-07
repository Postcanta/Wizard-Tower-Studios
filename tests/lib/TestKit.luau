--!strict
-- Minimal test helper for Lune. Collects results and prints a summary.

local TestKit = {}

local passed = 0
local failures: { string } = {}

function TestKit.test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		table.insert(failures, `{name}: {err}`)
	end
end

function TestKit.equal(actual: unknown, expected: unknown, label: string?)
	if actual ~= expected then
		error(`{label or "value"} expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

function TestKit.truthy(value: unknown, label: string?)
	if not value then
		error(`{label or "value"} expected to be truthy`, 2)
	end
end

-- Prints results and returns the number of failures.
function TestKit.report(): number
	for _, failure in failures do
		print(`FAIL {failure}`)
	end
	print(`{passed} passed, {#failures} failed`)
	return #failures
end

return TestKit
