--!strict
-- Pure Luau RFC-4180 CSV parser (zero Roblox dependency).
-- Keeps quoted commas, doubled quotes, and embedded newlines.

local CsvParser = {}

export type Row = { [string]: string }

function CsvParser.parseRows(content: string): { Row }
	local result: { Row } = {}
	if content == "" then
		return result
	end

	-- Strip UTF-8 BOM if present
	if string.byte(content, 1) == 0xEF and string.byte(content, 2) == 0xBB and string.byte(content, 3) == 0xBF then
		content = string.sub(content, 4)
	end

	local headers: { string }? = nil
	local fields: { string } = {}
	local parts: { string } = {}
	local quoted = false
	local start = 1

	local function endField()
		table.insert(fields, table.concat(parts))
		table.clear(parts)
	end

	local function endRow()
		endField()
		if headers then
			local row: Row = {}
			for i, key in ipairs(headers) do
				row[key] = fields[i] or ""
			end
			table.insert(result, row)
		else
			headers = table.clone(fields)
		end
		table.clear(fields)
	end

	while start <= #content do
		local pos = string.find(content, '[,"\r\n]', start)
		if not pos then
			table.insert(parts, string.sub(content, start))
			break
		end
		table.insert(parts, string.sub(content, start, pos - 1))
		local char = string.sub(content, pos, pos)
		start = pos + 1
		if char == '"' then
			if quoted and string.sub(content, start, start) == '"' then
				table.insert(parts, '"')
				start += 1
			else
				quoted = not quoted
			end
		elseif quoted then
			table.insert(parts, char)
		elseif char == "," then
			endField()
		else
			endRow()
			if char == "\r" and string.sub(content, start, start) == "\n" then
				start += 1
			end
		end
	end

	if #parts > 0 or #fields > 0 then
		endRow()
	end

	return result
end

return CsvParser
