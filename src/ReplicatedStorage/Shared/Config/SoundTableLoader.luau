--!strict
-- Pure parser for SoundDataSheet rows. Callers pass CSV string rows.
-- Asset ids, volumes, spatial ranges, and pitch stay data-driven.

local SoundTableLoader = {}

export type SoundCategory = "BGM" | "UI" | "Combat" | "System"
export type SoundSpatialMode = "Global2D" | "World3D"

export type SoundRow = {
	Id: number,
	SoundKey: string,
	Category: SoundCategory,
	SpatialMode: SoundSpatialMode,
	AssetId: string,
	Volume: number,
	PlaybackSpeedMin: number,
	PlaybackSpeedMax: number,
	Looped: boolean,
	Cooldown: number,
	MaxConcurrent: number,
	Priority: number,
	RollOffMinDistance: number,
	RollOffMaxDistance: number,
	FadeIn: number,
	FadeOut: number,
	MaxDuration: number,
	Enabled: boolean,
}

export type LoadedSoundCatalog = {
	rowsById: { [number]: SoundRow },
	rowsByKey: { [string]: SoundRow },
	orderedRows: { SoundRow },
	commonRow: SoundRow?,
}

local ASSET_PREFIX = "rbxassetid://"
local SCIENTIFIC_PATTERN = "^[%+%-]?%d+%.?%d*[eE][%+%-]?%d+$"

local function trim(value: string): string
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil then
		return ""
	end
	return trimmed
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function invalid(rowId: string, field: string, detail: string): string
	return string.format("[SoundTableLoader] Invalid %s in row '%s': %s", field, rowId, detail)
end

local function readText(row: { [string]: string }, field: string): string
	local raw = row[field]
	if type(raw) ~= "string" then
		return ""
	end
	return trim(raw)
end

local function readFinite(row: { [string]: string }, field: string, rowId: string): number
	local raw = row[field]
	local text = if type(raw) == "string" then trim(raw) else ""
	local value = tonumber(text)
	if value == nil or not isFinite(value) then
		error(invalid(rowId, field, tostring(raw)))
	end
	return value
end

local function readFlag(row: { [string]: string }, field: string, rowId: string): boolean
	local text = string.lower(readText(row, field))
	if text == "1" or text == "true" then
		return true
	end
	if text == "0" or text == "false" then
		return false
	end
	error(invalid(rowId, field, tostring(row[field])))
end

function SoundTableLoader.parseAssetId(raw: string?): (boolean, string, string?)
	if raw == nil then
		return true, "", nil
	end
	if type(raw) ~= "string" then
		return false, "", "invalid_asset_id"
	end

	local text = trim(raw)
	if text == "" or text == "0" then
		return true, "", nil
	end
	if string.match(text, SCIENTIFIC_PATTERN) ~= nil then
		return false, "", "scientific_notation"
	end

	if string.lower(string.sub(text, 1, #ASSET_PREFIX)) == ASSET_PREFIX then
		text = trim(string.sub(text, #ASSET_PREFIX + 1))
	end
	if string.match(text, "^%d+$") ~= nil and text ~= "0" then
		return true, ASSET_PREFIX .. text, nil
	end
	return false, "", "invalid_asset_id"
end

local function readCategory(row: { [string]: string }, rowId: string): SoundCategory
	local category = readText(row, "Category")
	if category == "BGM" or category == "UI" or category == "Combat" or category == "System" then
		return category
	end
	error(invalid(rowId, "Category", tostring(row.Category)))
end

local function readSpatialMode(row: { [string]: string }, rowId: string): SoundSpatialMode
	local spatialMode = readText(row, "SpatialMode")
	if spatialMode == "Global2D" or spatialMode == "World3D" then
		return spatialMode
	end
	error(invalid(rowId, "SpatialMode", tostring(row.SpatialMode)))
end

local function readId(row: { [string]: string }): (number, string)
	local raw = row.Id
	local text = if type(raw) == "string" then trim(raw) else ""
	local id = tonumber(text)
	local rowLabel = if text ~= "" then text else "unknown"
	if id == nil or not isFinite(id) or id < 1 or math.floor(id) ~= id then
		error(invalid(rowLabel, "Id", tostring(raw)))
	end
	return id, tostring(id)
end

function SoundTableLoader.build(rows: { { [string]: string } }): LoadedSoundCatalog
	local rowsById: { [number]: SoundRow } = {}
	local rowsByKey: { [string]: SoundRow } = {}
	local orderedRows: { SoundRow } = {}

	for _, row in rows do
		local id, rowId = readId(row)
		if rowsById[id] ~= nil then
			error(string.format("[SoundTableLoader] Duplicate Id in row '%s'", rowId))
		end

		local soundKey = readText(row, "SoundKey")
		if soundKey == "" then
			error(invalid(rowId, "SoundKey", "empty"))
		end
		if rowsByKey[soundKey] ~= nil then
			error(string.format("[SoundTableLoader] Duplicate SoundKey in row '%s': %s", rowId, soundKey))
		end

		local category = readCategory(row, rowId)
		local spatialMode = readSpatialMode(row, rowId)
		local assetOk, assetId, assetReason = SoundTableLoader.parseAssetId(row.AssetId)
		if not assetOk then
			local detail = string.format("%s (%s)", tostring(row.AssetId), assetReason or "invalid_asset_id")
			error(invalid(rowId, "AssetId", detail))
		end

		local volume = readFinite(row, "Volume", rowId)
		if volume < 0 or volume > 1 then
			error(invalid(rowId, "Volume", tostring(volume)))
		end

		local playbackSpeedMin = readFinite(row, "PlaybackSpeedMin", rowId)
		local playbackSpeedMax = readFinite(row, "PlaybackSpeedMax", rowId)
		if playbackSpeedMin <= 0 or playbackSpeedMin > playbackSpeedMax then
			local detail = string.format("%s..%s", tostring(playbackSpeedMin), tostring(playbackSpeedMax))
			error(invalid(rowId, "PlaybackSpeed", detail))
		end

		local looped = readFlag(row, "Looped", rowId)
		local cooldown = readFinite(row, "Cooldown", rowId)
		if cooldown < 0 then
			error(invalid(rowId, "Cooldown", tostring(cooldown)))
		end

		local maxConcurrent = readFinite(row, "MaxConcurrent", rowId)
		if maxConcurrent < 1 or math.floor(maxConcurrent) ~= maxConcurrent then
			error(invalid(rowId, "MaxConcurrent", tostring(maxConcurrent)))
		end

		local priority = readFinite(row, "Priority", rowId)
		if priority < 0 or priority > 100 or math.floor(priority) ~= priority then
			error(invalid(rowId, "Priority", tostring(priority)))
		end

		local rollOffMin = readFinite(row, "RollOffMinDistance", rowId)
		local rollOffMax = readFinite(row, "RollOffMaxDistance", rowId)
		if spatialMode == "Global2D" then
			if rollOffMin ~= 0 or rollOffMax ~= 0 then
				error(invalid(rowId, "RollOffMinDistance", "Global2D requires 0"))
			end
		elseif rollOffMin <= 0 or rollOffMin >= rollOffMax then
			local detail = string.format("%s..%s", tostring(rollOffMin), tostring(rollOffMax))
			error(invalid(rowId, "RollOffMinDistance", detail))
		end

		local fadeIn = readFinite(row, "FadeIn", rowId)
		local fadeOut = readFinite(row, "FadeOut", rowId)
		if fadeIn < 0 then
			error(invalid(rowId, "FadeIn", tostring(fadeIn)))
		end
		if fadeOut < 0 then
			error(invalid(rowId, "FadeOut", tostring(fadeOut)))
		end

		local maxDuration = readFinite(row, "MaxDuration", rowId)
		if category == "BGM" then
			if maxDuration < 0 then
				error(invalid(rowId, "MaxDuration", tostring(maxDuration)))
			end
		elseif maxDuration <= 0 then
			error(invalid(rowId, "MaxDuration", tostring(maxDuration) .. " (SFX expected > 0)"))
		end

		local enabled = readFlag(row, "Enabled", rowId)
		local parsed: SoundRow = {
			Id = id,
			SoundKey = soundKey,
			Category = category,
			SpatialMode = spatialMode,
			AssetId = assetId,
			Volume = volume,
			PlaybackSpeedMin = playbackSpeedMin,
			PlaybackSpeedMax = playbackSpeedMax,
			Looped = looped,
			Cooldown = cooldown,
			MaxConcurrent = maxConcurrent,
			Priority = priority,
			RollOffMinDistance = rollOffMin,
			RollOffMaxDistance = rollOffMax,
			FadeIn = fadeIn,
			FadeOut = fadeOut,
			MaxDuration = maxDuration,
			Enabled = enabled,
		}
		rowsById[id] = parsed
		rowsByKey[soundKey] = parsed
		table.insert(orderedRows, parsed)
	end

	table.sort(orderedRows, function(left: SoundRow, right: SoundRow): boolean
		return left.Id < right.Id
	end)

	local catalog: LoadedSoundCatalog = {
		rowsById = rowsById,
		rowsByKey = rowsByKey,
		orderedRows = orderedRows,
		commonRow = nil,
	}
	catalog.commonRow = SoundTableLoader.resolve(catalog, "Common")
	return catalog
end

function SoundTableLoader.resolve(catalog: LoadedSoundCatalog, soundKey: string): SoundRow?
	local row = catalog.rowsByKey[soundKey]
	if row == nil or row.Enabled ~= true then
		return nil
	end
	return row
end

function SoundTableLoader.pickPlaybackSpeed(row: SoundRow, rng: (() -> number)?): number
	if row.PlaybackSpeedMin >= row.PlaybackSpeedMax then
		return row.PlaybackSpeedMin
	end

	local sample = if rng ~= nil then rng() else 0.5
	if type(sample) ~= "number" or not isFinite(sample) then
		sample = 0.5
	else
		sample = math.clamp(sample, 0, 1)
	end
	return row.PlaybackSpeedMin + sample * (row.PlaybackSpeedMax - row.PlaybackSpeedMin)
end

function SoundTableLoader.resolveEffectiveVolume(row: SoundRow, categoryVolume: number, volumeMult: number?): number
	if type(categoryVolume) ~= "number" or not isFinite(categoryVolume) or categoryVolume <= 0 or row.Volume <= 0 then
		return 0
	end

	local category = math.clamp(categoryVolume, 0, 1)
	local multiplier = 1
	if volumeMult ~= nil then
		if type(volumeMult) == "number" and isFinite(volumeMult) then
			multiplier = math.clamp(volumeMult, 0, 2)
		end
	end
	return row.Volume * category * multiplier
end

return SoundTableLoader
