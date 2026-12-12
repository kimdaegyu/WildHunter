--!strict
-- Pure voice admission: per-row caps, priority steal, cooldown, and failed-asset fallback.
-- No Roblox globals. Callers pass the active voice list, clocks, and the failure cache.

export type VoiceRef = {
	RowId: number,
	Priority: number,
	StartedAt: number,
}

export type PlayableRow = {
	Id: number,
	AssetId: string,
}

export type AdmitAction = "play" | "steal" | "drop"

export type AdmitResult = {
	Action: AdmitAction,
	VictimIndex: number?,
}

local SoundVoiceBudget = {}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function SoundVoiceBudget.allowCooldown(lastPlayClock: number?, now: number, cooldown: number): boolean
	if type(cooldown) == "number" and cooldown <= 0 then
		return true
	end
	if not isFinite(now) or not isFinite(cooldown) then
		return false
	end
	if lastPlayClock == nil then
		return true
	end
	if not isFinite(lastPlayClock) then
		return false
	end
	return now - lastPlayClock >= cooldown
end

function SoundVoiceBudget.isCurrentGeneration(current: number, captured: number): boolean
	return current == captured
end

local function readField(row: unknown, key: string): unknown
	if type(row) ~= "table" then
		return nil
	end
	local record = row :: { [string]: unknown }
	return record[key]
end

-- Preferred rows that already failed fall back once to a different common row.
function SoundVoiceBudget.pickPlayable<T>(preferred: T?, common: T?, failedAssets: { [string]: boolean }): T?
	local preferredAsset = readField(preferred, "AssetId")
	local preferredAssetId = if type(preferredAsset) == "string" then preferredAsset else ""
	if preferred ~= nil and preferredAssetId ~= "" and failedAssets[preferredAssetId] ~= true then
		return preferred
	end

	local commonAsset = readField(common, "AssetId")
	local commonAssetId = if type(commonAsset) == "string" then commonAsset else ""
	if common == nil or commonAssetId == "" then
		return nil
	end

	local preferredId = readField(preferred, "Id")
	local commonId = readField(common, "Id")
	if preferred ~= nil and (commonId == preferredId or commonAssetId == preferredAssetId) then
		return nil
	end

	if failedAssets[commonAssetId] == true then
		return nil
	end

	return common
end

local function lowerOrOlder(active: { VoiceRef }, currentIndex: number, candidateIndex: number): boolean
	local current = active[currentIndex]
	local candidate = active[candidateIndex]
	if candidate.Priority < current.Priority then
		return true
	end
	return candidate.Priority == current.Priority and candidate.StartedAt < current.StartedAt
end

function SoundVoiceBudget.admit(
	active: { VoiceRef },
	request: VoiceRef,
	maxActive: number,
	maxPerRow: number,
	priorityRowCap: boolean?
): AdmitResult
	if not isFinite(maxActive) or maxActive <= 0 or not isFinite(maxPerRow) or maxPerRow <= 0 then
		return {
			Action = "drop",
		}
	end

	local rowCount = 0
	local oldestRowIndex: number? = nil
	local rowVictimIndex: number? = nil
	for index, voice in active do
		if voice.RowId == request.RowId then
			rowCount += 1
			if oldestRowIndex == nil or voice.StartedAt < active[oldestRowIndex].StartedAt then
				oldestRowIndex = index
			end
			if priorityRowCap == true and voice.Priority <= request.Priority then
				if rowVictimIndex == nil or lowerOrOlder(active, rowVictimIndex, index) then
					rowVictimIndex = index
				end
			end
		end
	end

	if rowCount >= maxPerRow then
		if priorityRowCap == true then
			if rowVictimIndex == nil then
				return {
					Action = "drop",
				}
			end
			return {
				Action = "steal",
				VictimIndex = rowVictimIndex,
			}
		end
		return {
			Action = "steal",
			VictimIndex = oldestRowIndex,
		}
	end

	if #active < maxActive then
		return {
			Action = "play",
		}
	end

	local victimIndex: number? = nil
	for index, voice in active do
		if voice.Priority <= request.Priority then
			if victimIndex == nil or lowerOrOlder(active, victimIndex, index) then
				victimIndex = index
			end
		end
	end

	if victimIndex == nil then
		return {
			Action = "drop",
		}
	end

	return {
		Action = "steal",
		VictimIndex = victimIndex,
	}
end

return SoundVoiceBudget
