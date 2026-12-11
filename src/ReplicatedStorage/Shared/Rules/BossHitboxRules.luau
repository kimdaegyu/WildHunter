--!strict
-- Pure 3D boss-part priority. One overlapped hit tick resolves to exactly one part.
-- Proximity to the strike and the facing ray decides the winner. Weak/breakable
-- bonuses only settle ties closer than about one stud.

local BossHitboxRules = {}

export type Vec3 = { x: number, y: number, z: number }

export type PartHitCandidate = {
	partId: string,
	partPos: Vec3,
	hitZone: "Weak" | "Normal" | "Armored",
	isBreakable: boolean,
	isBroken: boolean,
}

export type PartSelectResult = {
	partId: string,
	score: number,
}

local FALLBACK_DIR: Vec3 = { x = 0, y = 0, z = -1 }
local BEHIND_PENALTY = 1
local SCORE_EPSILON = 1e-9

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function sanitizeScalar(value: number?): number
	if isFinite(value) then
		return value :: number
	end
	return 0
end

local function sanitizeVec(value: Vec3?): Vec3
	if value == nil then
		return { x = 0, y = 0, z = 0 }
	end
	return {
		x = sanitizeScalar(value.x),
		y = sanitizeScalar(value.y),
		z = sanitizeScalar(value.z),
	}
end

local function normalizeDir(value: Vec3?): Vec3
	local dir = sanitizeVec(value)
	local length = math.sqrt(dir.x * dir.x + dir.y * dir.y + dir.z * dir.z)
	if length < 1e-8 then
		return { x = FALLBACK_DIR.x, y = FALLBACK_DIR.y, z = FALLBACK_DIR.z }
	end
	return {
		x = dir.x / length,
		y = dir.y / length,
		z = dir.z / length,
	}
end

local function distance3D(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function rayPenalty(partPos: Vec3, attackerPos: Vec3, attackDir: Vec3): number
	local vx = partPos.x - attackerPos.x
	local vy = partPos.y - attackerPos.y
	local vz = partPos.z - attackerPos.z
	local along = vx * attackDir.x + vy * attackDir.y + vz * attackDir.z
	local px = vx - along * attackDir.x
	local py = vy - along * attackDir.y
	local pz = vz - along * attackDir.z
	local penalty = math.sqrt(px * px + py * py + pz * pz)
	if along < 0 then
		penalty += BEHIND_PENALTY
	end
	return penalty
end

local function tieBreakBonus(candidate: PartHitCandidate): number
	local bonus = 0
	if candidate.isBreakable == true and candidate.isBroken ~= true then
		bonus += 0.55
	end
	if candidate.hitZone == "Weak" then
		bonus += 0.35
	end
	return bonus
end

function BossHitboxRules.selectBestPart(
	candidates: { PartHitCandidate },
	attackerPos: Vec3,
	attackDir: Vec3,
	strikeCenter: Vec3
): PartSelectResult?
	if candidates == nil or #candidates == 0 then
		return nil
	end
	local origin = sanitizeVec(attackerPos)
	local facing = normalizeDir(attackDir)
	local strike = sanitizeVec(strikeCenter)
	local bestId: string? = nil
	local bestScore = 0
	for _, candidate in candidates do
		if type(candidate) == "table" and type(candidate.partId) == "string" and candidate.partId ~= "" then
			local partPos = sanitizeVec(candidate.partPos)
			local distToCenter = distance3D(partPos, strike)
			local spatialCost = distToCenter * 0.70 + rayPenalty(partPos, origin, facing) * 0.30
			local score = -spatialCost + tieBreakBonus(candidate)
			local replace = bestId == nil or score > (bestScore + SCORE_EPSILON)
			if
				not replace
				and bestId ~= nil
				and math.abs(score - bestScore) <= SCORE_EPSILON
				and candidate.partId < bestId
			then
				replace = true
			end
			if replace then
				bestId = candidate.partId
				bestScore = score
			end
		end
	end
	if bestId == nil then
		return nil
	end
	return {
		partId = bestId,
		score = bestScore,
	}
end

function BossHitboxRules.computeHitTickTimes(hitStartSec: number, hitEndSec: number, hitCount: number): { number }
	local startSec = if isFinite(hitStartSec) then hitStartSec else 0
	local endSec = if isFinite(hitEndSec) then hitEndSec else startSec
	local count = if isFinite(hitCount) then hitCount else 1
	count = math.max(1, math.floor(count))
	if count == 1 or endSec <= startSec then
		return { startSec }
	end
	local span = endSec - startSec
	local ticks: { number } = {}
	for index = 1, count do
		ticks[index] = startSec + ((index - 1) / count) * span
	end
	return ticks
end

return BossHitboxRules
