--!strict
-- Pure resource manifest selection: normalize asset ids, match exact scopes, and dedupe by key.
-- No engine globals and no runtime reads of audit inventories.

local ResourceManifestRules = {}

export type Asset = { kind: string, id: string, priority: number }
export type Entry = { asset: Asset, scopes: { string } }
export type Assets = { [string]: Asset }

local ALLOWED_KINDS: { [string]: boolean } = {
	Image = true,
	Mesh = true,
	Animation = true,
	Sound = true,
}

local ASSET_PREFIX = "rbxassetid://"

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isPriority(value: any): boolean
	return type(value) == "number" and isFinite(value) and value == math.floor(value) and value >= 0 and value <= 2
end

local function trim(value: string): string
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil then
		return ""
	end
	return trimmed
end

local function normalizeDigits(raw: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = trim(raw)
	if trimmed == "" then
		return nil
	end
	local body = trimmed
	if string.sub(trimmed, 1, #ASSET_PREFIX) == ASSET_PREFIX then
		body = string.sub(trimmed, #ASSET_PREFIX + 1)
	end
	if string.match(body, "^[0-9]+$") == nil then
		return nil
	end
	return string.match(body, "^0*([1-9][0-9]*)$")
end

local function copyAsset(kind: string, digits: string, priority: number): Asset
	return {
		kind = kind,
		id = digits,
		priority = priority,
	}
end

function ResourceManifestRules.key(asset: Asset): string?
	if type(asset) ~= "table" then
		return nil
	end
	if type(asset.kind) ~= "string" or ALLOWED_KINDS[asset.kind] ~= true then
		return nil
	end
	if not isPriority(asset.priority) then
		return nil
	end
	local digits = normalizeDigits(asset.id)
	if digits == nil then
		return nil
	end
	return asset.kind .. "/" .. digits
end

function ResourceManifestRules.select(entries: { Entry }, scopes: { string }): Assets
	local selected: Assets = {}
	if type(entries) ~= "table" or type(scopes) ~= "table" then
		return selected
	end

	local wanted: { [string]: boolean } = {}
	for _, scope in scopes do
		if type(scope) == "string" and scope ~= "" then
			wanted[scope] = true
		end
	end
	if next(wanted) == nil then
		return selected
	end

	for _, entry in entries do
		if type(entry) == "table" and type(entry.asset) == "table" and type(entry.scopes) == "table" then
			local matched = false
			for _, scope in entry.scopes do
				if type(scope) == "string" and scope ~= "" and wanted[scope] == true then
					matched = true
					break
				end
			end
			if matched then
				local assetKey = ResourceManifestRules.key(entry.asset)
				local digits = normalizeDigits(entry.asset.id)
				if assetKey ~= nil and digits ~= nil then
					local existing = selected[assetKey]
					if existing == nil or entry.asset.priority < existing.priority then
						selected[assetKey] = copyAsset(entry.asset.kind, digits, entry.asset.priority)
					end
				end
			end
		end
	end

	return selected
end

return ResourceManifestRules
