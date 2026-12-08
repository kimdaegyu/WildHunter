--!strict

local Assert = {}

local function formatValue(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local function deepEquals(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		if not deepEquals(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function Assert.equal(actual: any, expected: any, message: string?)
	if actual ~= expected then
		local prefix = if message then message .. ": " else ""
		error(string.format("%sexpected %s, got %s", prefix, formatValue(expected), formatValue(actual)), 2)
	end
end

function Assert.deepEqual(actual: any, expected: any, message: string?)
	if not deepEquals(actual, expected) then
		local prefix = if message then message .. ": " else ""
		error(prefix .. "tables are not deeply equal", 2)
	end
end

function Assert.near(actual: number, expected: number, tolerance: number?, message: string?)
	local eps = tolerance or 1e-4
	if math.abs(actual - expected) > eps then
		local prefix = if message then message .. ": " else ""
		error(
			string.format("%sexpected %s +/- %s, got %s", prefix, tostring(expected), tostring(eps), tostring(actual)),
			2
		)
	end
end

function Assert.truthy(value: any, message: string?)
	if not value then
		error(message or "expected truthy value, got falsy", 2)
	end
end

function Assert.falsy(value: any, message: string?)
	if value then
		error(message or ("expected falsy value, got " .. formatValue(value)), 2)
	end
end

function Assert.throws(fn: () -> (), expectedSubstring: string?, message: string?)
	local ok, err = pcall(fn)
	if ok then
		error(message or "expected function to throw, but it succeeded", 2)
	end
	if expectedSubstring and not string.find(tostring(err), expectedSubstring, 1, true) then
		local prefix = if message then message .. ": " else ""
		error(string.format("%sexpected error containing %q, got %q", prefix, expectedSubstring, tostring(err)), 2)
	end
end

return Assert
