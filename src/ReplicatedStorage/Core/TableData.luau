--!strict
-- Roblox adapter reading Excel-serialized StringValues from ReplicatedStorage.Shared.Table.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CsvParser = require(script.Parent.CsvParser)

export type Row = CsvParser.Row

local TableData = {}

local cache: { [string]: { Row } } = {}
local tableFolder: Instance? = nil

local function getTableFolder(): Instance
	if tableFolder == nil then
		local shared = ReplicatedStorage:WaitForChild("Shared", 10)
		assert(shared ~= nil, "Missing ReplicatedStorage.Shared")
		tableFolder = shared:WaitForChild("Table", 10)
		assert(tableFolder ~= nil, "Missing ReplicatedStorage.Shared.Table")
	end
	return tableFolder :: Instance
end

function TableData.rows(name: string): { Row }
	local cached = cache[name]
	if cached ~= nil then
		return cached
	end

	local folder = getTableFolder()
	local source = folder:WaitForChild(name, 10)
	assert(
		source ~= nil and source:IsA("StringValue"),
		"Missing serialized table: " .. name .. " (run scripts/sync_tables.py)"
	)

	local parsed = CsvParser.parseRows(source.Value)
	cache[name] = parsed
	return parsed
end

function TableData.clearCache(name: string?)
	if name ~= nil then
		cache[name] = nil
	else
		table.clear(cache)
	end
end

return TableData
