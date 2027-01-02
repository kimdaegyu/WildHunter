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
local REAR_TAIL_BONUS = 2.20
local DEFAULT_REAR_HALF_ANGLE_DEG = 60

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

local function isFiniteVec(value: Vec3?): boolean
	return type(value) == "table"
		and isFinite((value :: Vec3).x)
		and isFinite((value :: Vec3).y)
		and isFinite((value :: Vec3).z)
end

-- True when the attacker stands inside the rear arc (default 120 degrees wide) on the XZ plane.
function BossHitboxRules.isAttackerBehindBoss(
	attackerPos: Vec3,
	bossPos: Vec3,
	bossForward: Vec3,
	rearHalfAngleDeg: number?
): boolean
	if not isFiniteVec(attackerPos) or not isFiniteVec(bossPos) or not isFiniteVec(bossForward) then
		return false
	end
	local halfAngle = DEFAULT_REAR_HALF_ANGLE_DEG
	if rearHalfAngleDeg ~= nil then
		if not isFinite(rearHalfAngleDeg) then
			return false
		end
		halfAngle = math.clamp(rearHalfAngleDeg, 0, 180)
	end
	local toX = attackerPos.x - bossPos.x
	local toZ = attackerPos.z - bossPos.z
	local toLen = math.sqrt(toX * toX + toZ * toZ)
	local fwdLen = math.sqrt(bossForward.x * bossForward.x + bossForward.z * bossForward.z)
	if not isFinite(toLen) or not isFinite(fwdLen) or toLen < 1e-6 or fwdLen < 1e-6 then
		return false
	end
	local dot = (toX / toLen) * (bossForward.x / fwdLen) + (toZ / toLen) * (bossForward.z / fwdLen)
	return dot <= -math.cos(math.rad(halfAngle))
end

-- Called only for a tail candidate. A broad skill box can overlap the tail through the torso.
-- Preserve rear melee assistance (including hunters between the hips and tail tip).
function BossHitboxRules.canStrikeTail(
	attacker: Vec3,
	body: Vec3,
	forward: Vec3,
	tail: Vec3,
	aim: Vec3,
	down: boolean
): boolean
	if not isFiniteVec(attacker) or not isFiniteVec(body) or not isFiniteVec(tail) or not isFiniteVec(aim) then
		return false
	end
	local len = math.sqrt(aim.x * aim.x + aim.z * aim.z)
	if not isFinite(len) or len < 1e-6 then
		return false
	end
	local ax, az = aim.x / len, aim.z / len
	local tx, tz = tail.x - attacker.x, tail.z - attacker.z
	local bx, bz = body.x - attacker.x, body.z - attacker.z
	local tailAlong, bodyAlong = tx * ax + tz * az, bx * ax + bz * az
	if not down then
		return BossHitboxRules.isAttackerBehindBoss(attacker, body, forward) and math.max(tailAlong, bodyAlong) >= 0
	end
	-- When prone, yaw is unreliable. Require a tail-side approach or an unobstructed aim
	-- closer to the tail than the torso. Directly above the tail counts as contact.
	local dist = math.sqrt(tx * tx + tz * tz)
	local bodyDist = math.sqrt(bx * bx + bz * bz)
	if dist <= 1 and dist < bodyDist then
		return true
	end
	if tailAlong <= 0 then
		return false
	end
	local miss = math.abs(tx * az - tz * ax)
	local bodyMiss = math.abs(bx * az - bz * ax)
	if bodyAlong > 0 and bodyAlong < tailAlong and bodyMiss <= miss + 0.5 then
		return false
	end
	return miss <= 2.5 and (dist < bodyDist or bodyMiss > miss + 0.5)
end

local function tieBreakBonus(candidate: PartHitCandidate, preferRearTail: boolean?): number
	local bonus = 0
	if preferRearTail == true and candidate.partId == "Tail" and candidate.isBroken ~= true then
		bonus += REAR_TAIL_BONUS
	end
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
	strikeCenter: Vec3,
	preferRearTail: boolean?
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
			local score = -spatialCost + tieBreakBonus(candidate, preferRearTail)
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

-- Samples points along the live blade segment (hilt -> tip) weighted toward mid-blade and tip so handle motion
-- does not create false elbow hits.
function BossHitboxRules.sampleBladePoints(hilt: Vec3, tip: Vec3, sampleCount: number?): { Vec3 }
	local startPos = sanitizeVec(hilt)
	local endPos = sanitizeVec(tip)
	local count = if isFinite(sampleCount) then math.clamp(math.floor(sampleCount :: number), 1, 5) else 3
	if count == 1 then
		return {
			{
				x = (startPos.x + endPos.x) * 0.5,
				y = (startPos.y + endPos.y) * 0.5,
				z = (startPos.z + endPos.z) * 0.5,
			},
		}
	end
	local minFraction = 0.25
	local span = 1 - minFraction
	local points: { Vec3 } = {}
	for index = 1, count do
		local fraction = minFraction + ((index - 1) / (count - 1)) * span
		points[index] = {
			x = startPos.x + (endPos.x - startPos.x) * fraction,
			y = startPos.y + (endPos.y - startPos.y) * fraction,
			z = startPos.z + (endPos.z - startPos.z) * fraction,
		}
	end
	return points
end

-- Forgiving spherecast sweep radius proportional to blade length so fast frame-to-frame swings never tunnel.
function BossHitboxRules.computeBladeSweepRadius(bladeLength: number, hitCount: number?): number
	local length = if isFinite(bladeLength) and bladeLength > 0 then bladeLength else 5
	local base = math.clamp(length * 0.24, 1.1, 2.4)
	if isFinite(hitCount) and (hitCount :: number) > 1 then
		return math.clamp(base * 0.9, 1.0, 2.2)
	end
	return base
end

return BossHitboxRules
