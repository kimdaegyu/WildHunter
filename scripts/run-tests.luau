--!strict
-- Lune integrated test runner for WildHunter
-- Usage: lune run scripts/run-tests [-- <filter>] [--verbose]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Assert = require("../tests/harness/assert")

type Failure = {
	file: string,
	name: string,
	err: string,
}

local filter: string? = nil
local verbose = false

for _, arg in ipairs(process.args) do
	if arg == "--verbose" or arg == "-v" then
		verbose = true
	elseif string.sub(arg, 1, 1) ~= "-" then
		filter = string.lower(arg)
	end
end

local function collectSpecs(dir: string, out: { string })
	if not fs.isDir(dir) then
		return
	end
	local entries = fs.readDir(dir)
	table.sort(entries)
	for _, entry in ipairs(entries) do
		local fullPath = dir .. "/" .. entry
		if fs.isDir(fullPath) then
			collectSpecs(fullPath, out)
		elseif string.sub(entry, -10) == ".spec.luau" then
			if filter == nil or string.find(string.lower(fullPath), filter, 1, true) ~= nil then
				table.insert(out, fullPath)
			end
		end
	end
end

local specFiles: { string } = {}
collectSpecs("tests", specFiles)

if #specFiles == 0 then
	print("WARN: no *.spec.luau files matched" .. (if filter then " filter '" .. filter .. "'" else ""))
	process.exit(0)
end

local startTime = os.clock()
local totalTests = 0
local passedTests = 0
local failures: { Failure } = {}

for _, specPath in ipairs(specFiles) do
	local requirePath = "../" .. string.sub(specPath, 1, -6)
	local okLoad, suiteFn = pcall(function()
		return require(requirePath)
	end)
	if not okLoad or type(suiteFn) ~= "function" then
		totalTests += 1
		table.insert(failures, {
			file = specPath,
			name = "<load>",
			err = if okLoad then "spec must return function(t)" else tostring(suiteFn),
		})
		continue
	end

	local runner = {
		assert = Assert,
		test = function(name: string, fn: () -> ())
			totalTests += 1
			local okRun, errRun = pcall(fn)
			if okRun then
				passedTests += 1
				if verbose then
					print(string.format("  OK   %s :: %s", specPath, name))
				end
			else
				table.insert(failures, {
					file = specPath,
					name = name,
					err = tostring(errRun),
				})
				if verbose then
					print(string.format("  FAIL %s :: %s -> %s", specPath, name, tostring(errRun)))
				end
			end
		end,
	}

	local okSuite, errSuite = pcall(suiteFn, runner)
	if not okSuite then
		totalTests += 1
		table.insert(failures, {
			file = specPath,
			name = "<suite>",
			err = tostring(errSuite),
		})
	end
end

local elapsedMs = math.floor((os.clock() - startTime) * 1000 + 0.5)

if #failures > 0 then
	for _, failure in ipairs(failures) do
		print(string.format("FAIL [%s] %s\n  %s", failure.file, failure.name, failure.err))
	end
	print(string.format("FAIL %d/%d tests failed (%d files, %dms)", #failures, totalTests, #specFiles, elapsedMs))
	process.exit(1)
end

print(string.format("PASS %d/%d tests (%d files, %dms)", passedTests, totalTests, #specFiles, elapsedMs))
process.exit(0)
