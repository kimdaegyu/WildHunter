--!strict
-- Pure first-entry preload math: unique asset ids, batching, weighted progress, timeout, and fade.

export type PreloadStage = "Init" | "Audio" | "Animations" | "Ready"

export type ProgressSnapshot = {
	ratio: number, -- clamped [0, 1]
	percent: number, -- integer [0, 100]
	stage: PreloadStage,
}

local PreloadRules = {
	DEFAULT_TIMEOUT_SEC = 12,
	DEFAULT_BATCH_SIZE = 6,
	AUDIO_WEIGHT = 0.70,
	ANIMATION_WEIGHT = 0.30,
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function nonNegative(value: number): number
	if not isFinite(value) or value < 0 then
		return 0
	end
	return value
end

local function trimId(value: string): string
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil then
		return ""
	end
	return trimmed
end

-- Deduplicates and trims asset id strings, discarding non-strings, empty strings, and "0".
-- Preserves first-seen order. Never mutates input.
function PreloadRules.collectUniqueAssetIds(ids: { string }): { string }
	local unique: { string } = {}
	if type(ids) ~= "table" then
		return unique
	end
	local seen: { [string]: boolean } = {}
	for _, raw in ids do
		if type(raw) == "string" then
			local trimmed = trimId(raw)
			if trimmed ~= "" and trimmed ~= "0" and seen[trimmed] ~= true then
				seen[trimmed] = true
				table.insert(unique, trimmed)
			end
		end
	end
	return unique
end

-- Splits a list into contiguous batches of size batchSize (clamped integer >= 1, default DEFAULT_BATCH_SIZE).
-- Returns an empty array for empty input. Never mutates input.
function PreloadRules.chunkIds(ids: { string }, batchSize: number?): { { string } }
	local batches: { { string } } = {}
	if type(ids) ~= "table" or #ids == 0 then
		return batches
	end
	local size = PreloadRules.DEFAULT_BATCH_SIZE
	if batchSize ~= nil and isFinite(batchSize) then
		size = math.max(1, math.floor(batchSize))
	end
	local index = 1
	while index <= #ids do
		local batch: { string } = {}
		local last = math.min(#ids, index + size - 1)
		for cursor = index, last do
			batch[#batch + 1] = ids[cursor]
		end
		table.insert(batches, batch)
		index = last + 1
	end
	return batches
end

-- Computes weighted progress across Audio (70%) and Animations (30%).
-- Rules:
--   * If both audioTotal <= 0 and animTotal <= 0 -> ratio = 1, percent = 100, stage = "Ready".
--   * If one category has total <= 0, the other category receives 100% of the weight.
--   * Non-finite or negative done/total values are treated as 0; done is clamped to [0, total].
--   * Stage selection:
--       - ratio >= 1 -> "Ready"
--       - audioTotal > 0 and audioDone < audioTotal -> "Audio"
--       - animTotal > 0 and animDone < animTotal -> "Animations"
--       - otherwise -> "Ready"
--   * percent = math.clamp(math.floor(ratio * 100 + 0.5), 0, 100).
function PreloadRules.computeProgress(
	audioDone: number,
	audioTotal: number,
	animDone: number,
	animTotal: number
): ProgressSnapshot
	local safeAudioTotal = nonNegative(audioTotal)
	local safeAnimTotal = nonNegative(animTotal)
	local safeAudioDone = math.clamp(nonNegative(audioDone), 0, safeAudioTotal)
	local safeAnimDone = math.clamp(nonNegative(animDone), 0, safeAnimTotal)

	if safeAudioTotal <= 0 and safeAnimTotal <= 0 then
		return {
			ratio = 1,
			percent = 100,
			stage = "Ready",
		}
	end

	local audioWeight = PreloadRules.AUDIO_WEIGHT
	local animWeight = PreloadRules.ANIMATION_WEIGHT
	if safeAudioTotal <= 0 then
		audioWeight = 0
		animWeight = 1
	elseif safeAnimTotal <= 0 then
		audioWeight = 1
		animWeight = 0
	end

	local audioRatio = if safeAudioTotal > 0 then safeAudioDone / safeAudioTotal else 1
	local animRatio = if safeAnimTotal > 0 then safeAnimDone / safeAnimTotal else 1
	local ratio = math.clamp(audioRatio * audioWeight + animRatio * animWeight, 0, 1)
	local percent = math.clamp(math.floor(ratio * 100 + 0.5), 0, 100)

	local stage: PreloadStage = "Ready"
	if ratio >= 1 then
		stage = "Ready"
	elseif safeAudioTotal > 0 and safeAudioDone < safeAudioTotal then
		stage = "Audio"
	elseif safeAnimTotal > 0 and safeAnimDone < safeAnimTotal then
		stage = "Animations"
	end

	return {
		ratio = ratio,
		percent = percent,
		stage = stage,
	}
end

-- Returns true if elapsedSec is finite and >= effectiveMaxSec (default DEFAULT_TIMEOUT_SEC).
-- Non-finite elapsedSec or effectiveMaxSec <= 0 returns true (fail-open so loading never hangs).
function PreloadRules.isTimedOut(elapsedSec: number, maxSec: number?): boolean
	if not isFinite(elapsedSec) then
		return true
	end
	local effectiveMax = PreloadRules.DEFAULT_TIMEOUT_SEC
	if maxSec ~= nil then
		if not isFinite(maxSec) or maxSec <= 0 then
			return true
		end
		effectiveMax = maxSec
	end
	if effectiveMax <= 0 then
		return true
	end
	return elapsedSec >= effectiveMax
end

-- Computes fade-out visibility alpha in [0, 1] (1 = fully opaque at elapsed == 0, 0 = fully hidden at elapsed >= duration).
-- Non-finite or durationSec <= 0 returns 0 immediately.
function PreloadRules.computeFadeAlpha(elapsedSec: number, durationSec: number): number
	if not isFinite(durationSec) or durationSec <= 0 then
		return 0
	end
	if not isFinite(elapsedSec) then
		return 0
	end
	if elapsedSec <= 0 then
		return 1
	end
	if elapsedSec >= durationSec then
		return 0
	end
	return math.clamp(1 - (elapsedSec / durationSec), 0, 1)
end

return PreloadRules
