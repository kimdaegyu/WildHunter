--!strict
-- Deterministic weighted picks. `rng` is injected and returns a float in [0, 1).

local WeightedRollRules = {}

export type WeightedEntry = {
	id: number,
	weight: number,
}

local R_MAX = 0.999999999999

function WeightedRollRules.parseWeightList(raw: string): { WeightedEntry }
	if type(raw) ~= "string" then
		error("malformed weight token", 2)
	end

	local entries: { WeightedEntry } = {}
	local length = #raw
	local cursor = 1
	while cursor <= length do
		local semicolon = string.find(raw, ";", cursor, true)
		local stop = if semicolon then semicolon - 1 else length
		if stop >= cursor then
			local segment = string.sub(raw, cursor, stop)
			local idText, weightText = string.match(segment, "^(%-?%d+):(%-?%d+%.?%d*)$")
			if idText == nil or weightText == nil then
				error("malformed weight token: " .. segment, 2)
			end
			local id = tonumber(idText)
			local weight = tonumber(weightText)
			if id == nil or weight == nil or weight <= 0 or weight ~= weight or weight == math.huge then
				error("non-positive weight", 2)
			end
			table.insert(entries, {
				id = id,
				weight = weight,
			})
		end
		if semicolon == nil then
			break
		end
		cursor = semicolon + 1
	end
	return entries
end

function WeightedRollRules.roll(entries: { WeightedEntry }, rng: () -> number): number
	if #entries == 0 then
		error("empty weight list", 2)
	end

	local total = 0
	for _, entry in entries do
		total += entry.weight
	end
	if total <= 0 or total ~= total then
		error("empty weight list", 2)
	end

	local sample = rng()
	if type(sample) ~= "number" or sample ~= sample then
		sample = 0
	end
	local cursor = math.clamp(sample, 0, R_MAX) * total
	local accum = 0
	for _, entry in entries do
		accum += entry.weight
		if cursor < accum then
			return entry.id
		end
	end
	return entries[#entries].id
end

return WeightedRollRules
