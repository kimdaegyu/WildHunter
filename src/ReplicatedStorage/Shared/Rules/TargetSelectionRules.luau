--!strict
-- Weighted random target selection. Higher threat and closer players are more likely,
-- and the injected rng keeps the pick deterministic in tests.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local TargetSelectionRules = {}

export type TargetCandidate = {
	userId: number,
	distance: number,
	recentThreat: number,
	alive: boolean?,
}

export type TargetWeightProfile = {
	baseWeight: number?,
	threatWeight: number,
	distWeight: number,
	maxRange: number?,
}

local function finiteOr(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

function TargetSelectionRules.computeWeight(candidate: TargetCandidate, profile: TargetWeightProfile): number
	if candidate.alive == false then
		return 0
	end

	local baseWeight = if profile.baseWeight ~= nil then finiteOr(profile.baseWeight, 10) else 10
	local maxRange = if profile.maxRange ~= nil then finiteOr(profile.maxRange, 60) else 60
	local range = math.max(1, maxRange)
	local distance = math.max(0, finiteOr(candidate.distance, 0))
	local proximityScore = math.max(0, 1 - (distance / range)) * 100
	local threat = math.max(0, finiteOr(candidate.recentThreat, 0))
	local threatWeight = finiteOr(profile.threatWeight, 0)
	local distWeight = finiteOr(profile.distWeight, 0)
	return math.max(0.01, baseWeight + threat * threatWeight + proximityScore * distWeight)
end

function TargetSelectionRules.selectTarget(
	candidates: { TargetCandidate },
	profile: TargetWeightProfile,
	rng: () -> number
): number?
	local entries: { WeightedRollRules.WeightedEntry } = {}
	local seen: { [number]: boolean } = {}
	for _, candidate in candidates do
		if candidate.alive ~= false and not seen[candidate.userId] then
			seen[candidate.userId] = true
			table.insert(entries, {
				id = candidate.userId,
				weight = TargetSelectionRules.computeWeight(candidate, profile),
			})
		end
	end
	if #entries == 0 then
		return nil
	end
	return WeightedRollRules.roll(entries, rng)
end

return TargetSelectionRules
