--!strict
-- Pure rules for B1F-B15F Boss Arena Downed/Revive and 3-Minute Encounter Timer.
-- 100% pure Luau (zero Roblox engine globals).

local BossReviveRules = {}

export type ReviveConfig = {
	cooldownSec: number,
	freeMaxCount: number,
	invulnSec: number,
	decisionTimeoutSec: number,
	timeLimitSec: number,
	timeWarnThresholdSec: number,
}

export type DownedPlayerState = {
	downedAt: number,
	reviveReadyAt: number,
	autoOutsideAt: number,
}

export type ReviveReason = "Ready" | "Cooldown" | "NoRevivesLeft" | "NotDowned"

export type ReviveEligibility = {
	canReviveInDungeon: boolean,
	reason: ReviveReason,
	cooldownRemainingSec: number,
	autoOutsideRemainingSec: number,
	usedCount: number,
	remainingFreeCount: number,
	isUnlimited: boolean,
}

export type PointXZ = {
	x: number,
	z: number,
}

local DEFAULT_COOLDOWN_SEC = 10
local DEFAULT_FREE_MAX_COUNT = 2
local DEFAULT_INVULN_SEC = 3
local DEFAULT_DECISION_TIMEOUT_SEC = 30
local DEFAULT_TIME_LIMIT_SEC = 180
local DEFAULT_TIME_WARN_THRESHOLD_SEC = 10
local SAFE_REVIVE_RADIUS_RATIO = 0.72
local SAFE_REVIVE_WALL_MARGIN = 6

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function nonNegativeNumber(value: any, fallback: number): number
	if not isFinite(value) or (value :: number) < 0 then
		return fallback
	end
	return value :: number
end

local function positiveNumber(value: any, fallback: number): number
	if not isFinite(value) or (value :: number) <= 0 then
		return fallback
	end
	return value :: number
end

local function nonNegativeInt(value: any, fallback: number): number
	if not isFinite(value) or (value :: number) < 0 then
		return fallback
	end
	return math.floor(value :: number)
end

function BossReviveRules.normalizeConfig(raw: any?): ReviveConfig
	if type(raw) ~= "table" then
		return {
			cooldownSec = DEFAULT_COOLDOWN_SEC,
			freeMaxCount = DEFAULT_FREE_MAX_COUNT,
			invulnSec = DEFAULT_INVULN_SEC,
			decisionTimeoutSec = DEFAULT_DECISION_TIMEOUT_SEC,
			timeLimitSec = DEFAULT_TIME_LIMIT_SEC,
			timeWarnThresholdSec = DEFAULT_TIME_WARN_THRESHOLD_SEC,
		}
	end
	return {
		cooldownSec = nonNegativeNumber(raw.cooldownSec or raw.bossReviveCooldownSec, DEFAULT_COOLDOWN_SEC),
		freeMaxCount = nonNegativeInt(raw.freeMaxCount or raw.bossFreeReviveMaxCount, DEFAULT_FREE_MAX_COUNT),
		invulnSec = nonNegativeNumber(raw.invulnSec or raw.bossReviveInvulnSec, DEFAULT_INVULN_SEC),
		decisionTimeoutSec = nonNegativeNumber(
			raw.decisionTimeoutSec or raw.bossReviveDecisionTimeoutSec,
			DEFAULT_DECISION_TIMEOUT_SEC
		),
		timeLimitSec = positiveNumber(raw.timeLimitSec or raw.bossTimeLimitSec, DEFAULT_TIME_LIMIT_SEC),
		timeWarnThresholdSec = nonNegativeNumber(
			raw.timeWarnThresholdSec or raw.bossTimeWarnThresholdSec,
			DEFAULT_TIME_WARN_THRESHOLD_SEC
		),
	}
end

function BossReviveRules.createDownedState(now: number, cfg: ReviveConfig?): DownedPlayerState
	local norm = BossReviveRules.normalizeConfig(cfg)
	local clock = nonNegativeNumber(now, 0)
	local readyAt = clock + norm.cooldownSec
	return {
		downedAt = clock,
		reviveReadyAt = readyAt,
		autoOutsideAt = readyAt + norm.decisionTimeoutSec,
	}
end

function BossReviveRules.evaluateRevive(
	downed: DownedPlayerState?,
	usedCount: number,
	hasMonthlyBoost: boolean,
	now: number,
	cfg: ReviveConfig?
): ReviveEligibility
	local norm = BossReviveRules.normalizeConfig(cfg)
	local clock = nonNegativeNumber(now, 0)
	local used = nonNegativeInt(usedCount, 0)
	local unlimited = hasMonthlyBoost == true
	local remainingFree = math.max(0, norm.freeMaxCount - used)

	if downed == nil then
		return {
			canReviveInDungeon = false,
			reason = "NotDowned",
			cooldownRemainingSec = 0,
			autoOutsideRemainingSec = 0,
			usedCount = used,
			remainingFreeCount = remainingFree,
			isUnlimited = unlimited,
		}
	end

	local readyAt = nonNegativeNumber(downed.reviveReadyAt, clock)
	local autoAt = nonNegativeNumber(downed.autoOutsideAt, readyAt)
	local cdRem = math.max(0, readyAt - clock)
	local autoRem = math.max(0, autoAt - clock)

	if not unlimited and remainingFree <= 0 then
		return {
			canReviveInDungeon = false,
			reason = "NoRevivesLeft",
			cooldownRemainingSec = cdRem,
			autoOutsideRemainingSec = autoRem,
			usedCount = used,
			remainingFreeCount = 0,
			isUnlimited = false,
		}
	end

	if cdRem > 0 then
		return {
			canReviveInDungeon = false,
			reason = "Cooldown",
			cooldownRemainingSec = cdRem,
			autoOutsideRemainingSec = autoRem,
			usedCount = used,
			remainingFreeCount = remainingFree,
			isUnlimited = unlimited,
		}
	end

	return {
		canReviveInDungeon = true,
		reason = "Ready",
		cooldownRemainingSec = 0,
		autoOutsideRemainingSec = autoRem,
		usedCount = used,
		remainingFreeCount = remainingFree,
		isUnlimited = unlimited,
	}
end

function BossReviveRules.isAutoOutsideExpired(downed: DownedPlayerState?, now: number): boolean
	if downed == nil or not isFinite(now) or not isFinite(downed.autoOutsideAt) then
		return false
	end
	return now >= downed.autoOutsideAt
end

function BossReviveRules.computeSafeRevivePosition(
	bossPos: PointXZ,
	arenaCenter: PointXZ,
	arenaRadius: number,
	entrancePos: PointXZ
): PointXZ
	local cx = if isFinite(arenaCenter.x) then arenaCenter.x else 0
	local cz = if isFinite(arenaCenter.z) then arenaCenter.z else 0
	local radius = positiveNumber(arenaRadius, 60)
	local safeDist = math.max(0, math.min(radius * SAFE_REVIVE_RADIUS_RATIO, radius - SAFE_REVIVE_WALL_MARGIN))

	local bx = if isFinite(bossPos.x) then bossPos.x else cx
	local bz = if isFinite(bossPos.z) then bossPos.z else cz
	local dx = cx - bx
	local dz = cz - bz
	local len = math.sqrt(dx * dx + dz * dz)

	if len < 1.0 then
		-- Boss is near arena center: fall back toward entrance side.
		local ex = if isFinite(entrancePos.x) then entrancePos.x else cx
		local ez = if isFinite(entrancePos.z) then entrancePos.z else cz + radius
		dx = ex - cx
		dz = ez - cz
		len = math.sqrt(dx * dx + dz * dz)
	end

	if len < 1e-4 then
		return { x = cx, z = cz + safeDist }
	end

	local nx = dx / len
	local nz = dz / len
	return {
		x = cx + nx * safeDist,
		z = cz + nz * safeDist,
	}
end

function BossReviveRules.computeTimerRemaining(
	expiresAt: number?,
	now: number,
	warnThresholdSec: number?
): (number, boolean, boolean)
	if not isFinite(expiresAt) or not isFinite(now) then
		return 0, false, false
	end
	local warn = nonNegativeNumber(warnThresholdSec, DEFAULT_TIME_WARN_THRESHOLD_SEC)
	local remaining = math.max(0, (expiresAt :: number) - now)
	local isExpired = remaining <= 0
	local isWarning = not isExpired and remaining <= warn
	return remaining, isWarning, isExpired
end

function BossReviveRules.formatTimerMMSS(remainingSec: number): string
	if not isFinite(remainingSec) or remainingSec <= 0 then
		return "00:00"
	end
	local whole = math.ceil(remainingSec - 1e-4)
	if whole < 0 then
		whole = 0
	end
	local minutes = math.floor(whole / 60)
	local seconds = whole % 60
	return string.format("%02d:%02d", minutes, seconds)
end

return BossReviveRules
