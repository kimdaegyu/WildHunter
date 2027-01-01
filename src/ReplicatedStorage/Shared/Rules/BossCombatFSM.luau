--!strict
-- Boss action FSM: four damage channels, one-time part breaks, and pattern timelines.
-- Phase timings come from BossPatternDataSheet. Stun and knockdown lengths are status windows.

local loadModule = require :: any
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local BossCombatFSM = {}

export type BossPhase =
	"Idle"
	| "Approach"
	| "Telegraph"
	| "Active"
	| "Recovery"
	| "Stunned"
	| "KnockedDown"
	| "PartBreak"
	| "Flinch"
	| "Dead"

export type HitZone = "Weak" | "Normal" | "Armored"

export type BossPartConfig = {
	breakPartId: string,
	hitZone: HitZone,
	hitZoneMult: number,
	breakThresholdRatio: number,
	breakRewardItemId: number,
	breakRewardCount: number,
	brokenHitZoneMult: number?,
	stunMult: number?,
	knockdownMult: number?,
	partBreakFlinchSec: number?,
	breakFxStyle: string?,
	breakRewardDrops: string?,
}

export type PatternCategory = "Melee" | "Charge" | "LeapSlam" | "AoE" | "Roar" | "Combo"
export type TelegraphShape =
	"Circle"
	| "Cone"
	| "Rect"
	| "Line"
	| "Donut"
	| "Cross"
	| "Star"
	| "Pizza"
	| "ExpandingJumpRing"
	| "Ring"
export type BossImpactType = "Flinch" | "Knockback" | "Launch" | "Knockdown" | "RoarStun" | "Stun"
export type BossCameraShakePreset = "None" | "Light" | "Medium" | "Heavy" | "Ultra"
export type BossDamageState = "Vulnerable" | "HyperArmor" | "SuperArmorHard" | "Invulnerable" | "Reflect" | "GroggyExpose"
export type PendingStatusBreak = "Knockdown" | "Stun" | "PartBreak"
export type AttackOutcome = "AllMissed" | "HitAny" | "WallCrash"

export type ExposureResolution = {
	baseRecoverySec: number,
	bonusExposureSec: number,
	totalRecoverySec: number,
	outcome: AttackOutcome,
}

export type BossPatternConfig = {
	id: number,
	patternCode: string,
	weight: number,
	minRange: number,
	maxRange: number,
	telegraphSec: number,
	hitStartSec: number,
	hitEndSec: number,
	recoveryEndSec: number,
	damageMult: number,
	targetThreatWeight: number,
	targetDistWeight: number,
	animClipName: string,
	-- MHW precision extension (all optional so legacy synthetic rows stay valid).
	patternCategory: PatternCategory?,
	moveDist: number?,
	moveStartSec: number?,
	moveEndSec: number?,
	trackStopSec: number?,
	telegraphShape: TelegraphShape?,
	hitboxRange: number?,
	hitboxWidth: number?,
	impactType: BossImpactType?,
	knockbackDist: number?,
	launchHeight: number?,
	downDurationSec: number?,
	hitstopSec: number?,
	cameraShakePreset: BossCameraShakePreset?,
	cooldownSec: number?,
	minHpRatio: number?,
	maxHpRatio: number?,
	enrageWeightMult: number?,
	requiredUnbrokenPart: string?,
	requiredBrokenPart: string?,
	weakenedByBrokenPart: string?,
	brokenDamageMult: number?,
	brokenRangeMult: number?,
	castDamageState: BossDamageState?,
	activeDamageState: BossDamageState?,
	recoveryDamageState: BossDamageState?,
	superArmorHardDmgMult: number?,
	reflectDamageRatio: number?,
	targetRule: string?,
	preserveTimingFloors: boolean?,
	moveDist2: number?,
	moveStartSec2: number?,
	moveEndSec2: number?,
}

export type PatternEffectiveStats = {
	damageMult: number,
	hitboxRange: number,
	moveDist: number,
}

export type BossTuningOptions = {
	stunDurationSec: number?,
	knockdownDurationSec: number?,
	enrageHpRatio: number?,
	enrageSpeedMult: number?,
	enrageDamageMult: number?,
	headHitHeightStuds: number?,
	flinchDamageRatio: number?,
	flinchDurationSec: number?,
}

export type PatternSelectContext = {
	hpRatio: number?,
	isEnraged: boolean?,
	brokenParts: { [string]: boolean }?,
	cooldownUntil: { [number]: number }?,
	now: number?,
	strictRange: boolean?,
	lastMajorPatternCode: string?,
	excludedPatternCodes: { [string]: boolean }?,
	validateCandidate: ((BossPatternConfig) -> boolean)?,
	weightMultiplier: ((BossPatternConfig) -> number)?,
}

export type BossPartRuntime = {
	breakPartId: string,
	threshold: number,
	accumulated: number,
	broken: boolean,
}

export type BossState = {
	phase: BossPhase,
	hp: number,
	maxHp: number,
	stunAccum: number,
	stunThreshold: number,
	knockdownAccum: number,
	knockdownThreshold: number,
	phaseElapsed: number,
	statusDuration: number,
	activePattern: BossPatternConfig?,
	parts: { [string]: BossPartRuntime },
	stunDurationSec: number,
	knockdownDurationSec: number,
	enrageHpRatio: number,
	enrageSpeedMult: number,
	enrageDamageMult: number,
	headHitHeightStuds: number,
	isEnraged: boolean,
	facingLocked: boolean,
	movedDistInPattern: number,
	flinchAccum: number,
	flinchDamageRatio: number,
	flinchDurationSec: number,
	damageStateOverride: BossDamageState?,
	reflectActive: boolean?,
	damageReductionRatio: number?,
	reflectStartedAt: number?,
	reflectedAttackSerials: { [string]: boolean }?,
	pendingStatusBreak: PendingStatusBreak?,
}

export type BossHitInput = {
	damage: number,
	suppressFlinch: boolean?,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?,
	attackSerial: number?,
	attackerUserId: number?,
	attackStartedAt: number?,
	now: number?,
}

export type BonusDrop = {
	itemId: number,
	count: number,
}

export type BossHitResult = {
	state: BossState,
	appliedHpDamage: number,
	triggeredStun: boolean,
	triggeredKnockdown: boolean,
	brokenPartId: string?,
	bonusDrop: BonusDrop?,
	bossKilled: boolean,
	triggeredEnrage: boolean,
	triggeredPartBreakStagger: boolean,
	triggeredFlinch: boolean,
	damageState: BossDamageState,
	grantHitRewards: boolean,
	reflectedDamage: number,
}

BossCombatFSM.APPROACH_ENTER_DIST = 16
BossCombatFSM.APPROACH_EXIT_DIST = 13
BossCombatFSM.APPROACH_MIDRANGE_EXIT_DIST = 32
BossCombatFSM.APPROACH_TIMEOUT_SEC = 3.0
BossCombatFSM.WALL_CRASH_STUN_SEC = 3.0

local STUN_SEC = 3
local KNOCKDOWN_SEC = 3.5
local FLINCH_SEC = 1.5
local DEFAULT_HEAD_HIT_HEIGHT = 5
local THRESHOLD_GROWTH = 1.25
local DEFAULT_SUPER_ARMOR_HARD_MULT = 0.85
local DEFAULT_REFLECT_RATIO = 0.35
local GROGGY_DAMAGE_MULT = 1.50
local GROGGY_STUN_MULT = 1.5
local NIL_SERIAL_KEY = -1
local TAIL_PART_ID = "Tail"
local TAIL_BREAK_MIN_DOWN_SEC = 5.5

local HEAVY_TURN_RATE = 1.8
local AGILE_TURN_RATE = 2.8
local DEFAULT_TURN_RATE = 2.2
local TURN_RATE_BY_MONSTER: { [number]: number } = {
	[104] = HEAVY_TURN_RATE,
	[105] = HEAVY_TURN_RATE,
	[106] = HEAVY_TURN_RATE,
	[107] = HEAVY_TURN_RATE,
	[110] = HEAVY_TURN_RATE,
	[111] = HEAVY_TURN_RATE,
	[113] = HEAVY_TURN_RATE,
	[114] = HEAVY_TURN_RATE,
	[101] = AGILE_TURN_RATE,
	[102] = AGILE_TURN_RATE,
	[103] = AGILE_TURN_RATE,
	[108] = AGILE_TURN_RATE,
	[109] = AGILE_TURN_RATE,
	[115] = AGILE_TURN_RATE,
}
local HEAVY_RECOVERY_CATEGORIES: { [string]: boolean } = {
	Melee = true,
	Charge = true,
	LeapSlam = true,
	AoE = true,
}
local POST_RECOVERY_TURN_DELAY = 0.55
local HEAVY_POST_RECOVERY_TURN_DELAY = 0.70
local TAIL_BROKEN_TURN_DELAY_BONUS = 0.15
local MIN_POST_RECOVERY_TURN_DELAY = 0.45
local MAX_POST_RECOVERY_TURN_DELAY = 0.95

local function nonNegative(value: number): number
	if value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

local function finiteMult(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 1
	end
	return value
end

local function usableWeight(weight: number): boolean
	return weight == weight and weight > 0 and weight < math.huge
end

local function copyPattern(pattern: BossPatternConfig): BossPatternConfig
	return {
		id = pattern.id,
		patternCode = pattern.patternCode,
		weight = pattern.weight,
		minRange = pattern.minRange,
		maxRange = pattern.maxRange,
		telegraphSec = pattern.telegraphSec,
		hitStartSec = pattern.hitStartSec,
		hitEndSec = pattern.hitEndSec,
		recoveryEndSec = pattern.recoveryEndSec,
		damageMult = pattern.damageMult,
		targetThreatWeight = pattern.targetThreatWeight,
		targetDistWeight = pattern.targetDistWeight,
		animClipName = pattern.animClipName,
		patternCategory = pattern.patternCategory,
		moveDist = pattern.moveDist,
		moveStartSec = pattern.moveStartSec,
		moveEndSec = pattern.moveEndSec,
		trackStopSec = pattern.trackStopSec,
		telegraphShape = pattern.telegraphShape,
		hitboxRange = pattern.hitboxRange,
		hitboxWidth = pattern.hitboxWidth,
		impactType = pattern.impactType,
		knockbackDist = pattern.knockbackDist,
		launchHeight = pattern.launchHeight,
		downDurationSec = pattern.downDurationSec,
		hitstopSec = pattern.hitstopSec,
		cameraShakePreset = pattern.cameraShakePreset,
		cooldownSec = pattern.cooldownSec,
		minHpRatio = pattern.minHpRatio,
		maxHpRatio = pattern.maxHpRatio,
		enrageWeightMult = pattern.enrageWeightMult,
		requiredUnbrokenPart = pattern.requiredUnbrokenPart,
		requiredBrokenPart = pattern.requiredBrokenPart,
		weakenedByBrokenPart = pattern.weakenedByBrokenPart,
		brokenDamageMult = pattern.brokenDamageMult,
		brokenRangeMult = pattern.brokenRangeMult,
		castDamageState = pattern.castDamageState,
		activeDamageState = pattern.activeDamageState,
		recoveryDamageState = pattern.recoveryDamageState,
		superArmorHardDmgMult = pattern.superArmorHardDmgMult,
		reflectDamageRatio = pattern.reflectDamageRatio,
		targetRule = pattern.targetRule,
		preserveTimingFloors = pattern.preserveTimingFloors,
		moveDist2 = pattern.moveDist2,
		moveStartSec2 = pattern.moveStartSec2,
		moveEndSec2 = pattern.moveEndSec2,
	}
end

local function copySerials(serials: { [string]: boolean }?): { [string]: boolean }
	local copy: { [string]: boolean } = {}
	if serials ~= nil then
		for serial, flag in serials do
			copy[serial] = flag
		end
	end
	return copy
end

local function copyParts(parts: { [string]: BossPartRuntime }): { [string]: BossPartRuntime }
	local copy: { [string]: BossPartRuntime } = {}
	for partId, part in parts do
		copy[partId] = {
			breakPartId = part.breakPartId,
			threshold = part.threshold,
			accumulated = part.accumulated,
			broken = part.broken,
		}
	end
	return copy
end

local function copyState(state: BossState): BossState
	return {
		phase = state.phase,
		hp = state.hp,
		maxHp = state.maxHp,
		stunAccum = state.stunAccum,
		stunThreshold = state.stunThreshold,
		knockdownAccum = state.knockdownAccum,
		knockdownThreshold = state.knockdownThreshold,
		phaseElapsed = state.phaseElapsed,
		statusDuration = state.statusDuration,
		activePattern = if state.activePattern ~= nil then copyPattern(state.activePattern) else nil,
		parts = copyParts(state.parts),
		stunDurationSec = state.stunDurationSec,
		knockdownDurationSec = state.knockdownDurationSec,
		enrageHpRatio = state.enrageHpRatio,
		enrageSpeedMult = state.enrageSpeedMult,
		enrageDamageMult = state.enrageDamageMult,
		headHitHeightStuds = state.headHitHeightStuds,
		isEnraged = state.isEnraged,
		facingLocked = state.facingLocked,
		movedDistInPattern = state.movedDistInPattern,
		flinchAccum = state.flinchAccum,
		flinchDamageRatio = state.flinchDamageRatio,
		flinchDurationSec = state.flinchDurationSec,
		damageStateOverride = state.damageStateOverride,
		reflectActive = state.reflectActive,
		damageReductionRatio = state.damageReductionRatio,
		reflectStartedAt = state.reflectStartedAt,
		reflectedAttackSerials = copySerials(state.reflectedAttackSerials),
		pendingStatusBreak = state.pendingStatusBreak,
	}
end

local function enterStatus(state: BossState, phase: BossPhase, duration: number)
	state.phase = phase
	state.phaseElapsed = 0
	state.statusDuration = duration
	state.activePattern = nil
	state.facingLocked = false
	state.movedDistInPattern = 0
end

local function positiveOr(value: number?, fallback: number): number
	if value == nil or value ~= value or value <= 0 or value == math.huge then
		return fallback
	end
	return value
end

function BossCombatFSM.createInitial(
	maxHp: number,
	stunThreshold: number,
	knockdownThreshold: number,
	parts: { BossPartConfig },
	tuning: BossTuningOptions?
): BossState
	local hp = nonNegative(maxHp)
	local options: BossTuningOptions = tuning or {}
	local enrageRatio = 0
	local rawRatio = options.enrageHpRatio
	if rawRatio ~= nil and rawRatio == rawRatio and rawRatio > 0 then
		enrageRatio = math.min(1, rawRatio)
	end
	local flinchRatio = 0
	local rawFlinchRatio = options.flinchDamageRatio
	if
		rawFlinchRatio ~= nil
		and rawFlinchRatio == rawFlinchRatio
		and rawFlinchRatio > 0
		and rawFlinchRatio < math.huge
	then
		flinchRatio = math.min(1, rawFlinchRatio)
	end
	local runtime: { [string]: BossPartRuntime } = {}
	for _, part in parts do
		local ratio = part.breakThresholdRatio
		if ratio ~= ratio or ratio < 0 or ratio == math.huge then
			ratio = 0
		end
		local threshold = 0
		if ratio > 0 then
			threshold = math.max(1, math.floor(hp * ratio + 0.5))
		end
		runtime[part.breakPartId] = {
			breakPartId = part.breakPartId,
			threshold = threshold,
			accumulated = 0,
			broken = false,
		}
	end
	return {
		phase = "Idle",
		hp = hp,
		maxHp = hp,
		stunAccum = 0,
		stunThreshold = nonNegative(stunThreshold),
		knockdownAccum = 0,
		knockdownThreshold = nonNegative(knockdownThreshold),
		phaseElapsed = 0,
		statusDuration = 0,
		activePattern = nil,
		parts = runtime,
		stunDurationSec = positiveOr(options.stunDurationSec, STUN_SEC),
		knockdownDurationSec = positiveOr(options.knockdownDurationSec, KNOCKDOWN_SEC),
		enrageHpRatio = enrageRatio,
		enrageSpeedMult = positiveOr(options.enrageSpeedMult, 1),
		enrageDamageMult = positiveOr(options.enrageDamageMult, 1),
		headHitHeightStuds = positiveOr(options.headHitHeightStuds, DEFAULT_HEAD_HIT_HEIGHT),
		isEnraged = false,
		facingLocked = false,
		movedDistInPattern = 0,
		flinchAccum = 0,
		flinchDamageRatio = flinchRatio,
		flinchDurationSec = positiveOr(options.flinchDurationSec, FLINCH_SEC),
		damageStateOverride = nil,
		reflectActive = false,
		damageReductionRatio = 0,
		reflectStartedAt = nil,
		reflectedAttackSerials = {},
		pendingStatusBreak = nil,
	}
end

function BossCombatFSM.resolveDamageState(state: BossState): BossDamageState
	if state.damageStateOverride == "Invulnerable" then
		return "Invulnerable"
	end
	if state.reflectActive == true or state.damageStateOverride == "Reflect" then
		return "Reflect"
	end
	if state.damageStateOverride ~= nil then
		return state.damageStateOverride
	end
	if state.phase == "Approach" then
		return "Vulnerable"
	end
	local pattern = state.activePattern
	if pattern ~= nil then
		if state.phase == "Telegraph" and pattern.castDamageState ~= nil then
			return pattern.castDamageState
		end
		if state.phase == "Active" and pattern.activeDamageState ~= nil then
			return pattern.activeDamageState
		end
		if state.phase == "Recovery" and pattern.recoveryDamageState ~= nil then
			return pattern.recoveryDamageState
		end
	end
	return "Vulnerable"
end

local function pendingPriority(kind: PendingStatusBreak?): number
	if kind == "Knockdown" then
		return 3
	end
	if kind == "Stun" then
		return 2
	end
	if kind == "PartBreak" then
		return 1
	end
	return 0
end

local function higherPending(current: PendingStatusBreak?, candidate: PendingStatusBreak): PendingStatusBreak
	if pendingPriority(candidate) > pendingPriority(current) then
		return candidate
	end
	return current :: PendingStatusBreak
end

local function patternNumber(
	pattern: BossPatternConfig?,
	field: "superArmorHardDmgMult" | "reflectDamageRatio",
	fallback: number
): number
	if pattern == nil then
		return fallback
	end
	local value = if field == "superArmorHardDmgMult" then pattern.superArmorHardDmgMult else pattern.reflectDamageRatio
	if value == nil or value ~= value or value < 0 or value == math.huge then
		return fallback
	end
	return value
end

local function emptyHitResult(state: BossState, damageState: BossDamageState, grantHitRewards: boolean): BossHitResult
	return {
		state = copyState(state),
		appliedHpDamage = 0,
		triggeredStun = false,
		triggeredKnockdown = false,
		brokenPartId = nil,
		bonusDrop = nil,
		bossKilled = false,
		triggeredEnrage = false,
		triggeredPartBreakStagger = false,
		triggeredFlinch = false,
		damageState = damageState,
		grantHitRewards = grantHitRewards,
		reflectedDamage = 0,
	}
end

local function channelMult(value: number?): number
	if value == nil or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

local function flinchDuration(value: number?): number
	if value == nil or value ~= value or value <= 0 or value == math.huge then
		return 0
	end
	return value
end

local function partsUseConditional(partsById: { [string]: BossPartConfig }): boolean
	for _, part in partsById do
		if part.stunMult ~= nil or part.knockdownMult ~= nil then
			return true
		end
	end
	return false
end

function BossCombatFSM.applyHit(
	state: BossState,
	hit: BossHitInput,
	partsById: { [string]: BossPartConfig }
): BossHitResult
	local damageState = BossCombatFSM.resolveDamageState(state)
	if state.phase == "Dead" or state.hp <= 0 then
		return emptyHitResult(state, damageState, false)
	end

	if damageState == "Invulnerable" then
		return emptyHitResult(state, damageState, false)
	end

	if damageState == "Reflect" then
		local nextState = copyState(state)
		local reflected = 0
		local startedBefore = hit.attackStartedAt ~= nil
			and state.reflectStartedAt ~= nil
			and (hit.attackStartedAt :: number) < (state.reflectStartedAt :: number)
		if not startedBefore then
			local uid = if hit.attackerUserId ~= nil then hit.attackerUserId else 0
			local serial = if hit.attackSerial ~= nil then hit.attackSerial else NIL_SERIAL_KEY
			local serialKey = tostring(uid) .. ":" .. tostring(serial)
			local serials = nextState.reflectedAttackSerials
			if serials == nil then
				serials = {}
				nextState.reflectedAttackSerials = serials
			end
			if serials[serialKey] ~= true then
				serials[serialKey] = true
				local ratio = patternNumber(state.activePattern, "reflectDamageRatio", DEFAULT_REFLECT_RATIO)
				reflected = nonNegative(hit.damage) * ratio
			end
		end
		return {
			state = nextState,
			appliedHpDamage = 0,
			triggeredStun = false,
			triggeredKnockdown = false,
			brokenPartId = nil,
			bonusDrop = nil,
			bossKilled = false,
			triggeredEnrage = false,
			triggeredPartBreakStagger = false,
			triggeredFlinch = false,
			damageState = damageState,
			grantHitRewards = false,
			reflectedDamage = reflected,
		}
	end

	local partConfig = if hit.partId ~= nil then partsById[hit.partId] else nil
	local alreadyBroken = false
	if hit.partId ~= nil then
		local runtimePart = state.parts[hit.partId]
		alreadyBroken = runtimePart ~= nil and runtimePart.broken
	end
	local mult = 1
	if partConfig ~= nil then
		local zone = partConfig.hitZoneMult
		if alreadyBroken and partConfig.brokenHitZoneMult ~= nil then
			zone = partConfig.brokenHitZoneMult
		end
		mult = finiteMult(zone)
	end

	local conditional = partsUseConditional(partsById)
	local stunChannel = 1
	local knockdownChannel = 1
	if conditional then
		if partConfig ~= nil then
			stunChannel = channelMult(partConfig.stunMult)
			knockdownChannel = channelMult(partConfig.knockdownMult)
		else
			stunChannel = 0
			knockdownChannel = 0
		end
	end

	local nextState = copyState(state)
	local applied = nonNegative(hit.damage) * mult
	if damageState == "SuperArmorHard" then
		applied *= patternNumber(state.activePattern, "superArmorHardDmgMult", DEFAULT_SUPER_ARMOR_HARD_MULT)
	elseif damageState == "GroggyExpose" then
		applied *= GROGGY_DAMAGE_MULT
	end
	local reduction = state.damageReductionRatio
	if reduction ~= nil and reduction == reduction and reduction > 0 and reduction < 1 then
		applied *= (1 - reduction)
	end
	local hp = state.hp - applied
	local bossKilled = false
	if hp ~= hp or hp <= 0 then
		hp = 0
		bossKilled = true
	end
	nextState.hp = hp

	local holdPattern = damageState == "SuperArmorHard"
	local canReleasePending = damageState == "Vulnerable"
		or damageState == "HyperArmor"
		or damageState == "GroggyExpose"
	local stunScale = if damageState == "GroggyExpose" then GROGGY_STUN_MULT else 1

	local triggeredStun = false
	local triggeredKnockdown = false
	local triggeredEnrage = false
	if bossKilled then
		nextState.phase = "Dead"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
		nextState.facingLocked = false
		nextState.movedDistInPattern = 0
		nextState.pendingStatusBreak = nil
	else
		local allowStun = nextState.stunThreshold > 0 and not (conditional and state.phase == "Stunned")
		if allowStun then
			nextState.stunAccum += nonNegative(hit.stunDamage) * stunChannel * stunScale
			if nextState.stunAccum >= nextState.stunThreshold then
				nextState.stunAccum = 0
				nextState.stunThreshold *= THRESHOLD_GROWTH
				triggeredStun = true
			end
		end
		local allowKnockdown = nextState.knockdownThreshold > 0 and not (conditional and state.phase == "KnockedDown")
		if allowKnockdown then
			nextState.knockdownAccum += nonNegative(hit.knockdownDamage) * knockdownChannel
			if nextState.knockdownAccum >= nextState.knockdownThreshold then
				nextState.knockdownAccum = 0
				nextState.knockdownThreshold *= THRESHOLD_GROWTH
				triggeredKnockdown = true
			end
		end
		if holdPattern then
			if triggeredKnockdown then
				nextState.pendingStatusBreak = higherPending(nextState.pendingStatusBreak, "Knockdown")
			elseif triggeredStun then
				nextState.pendingStatusBreak = higherPending(nextState.pendingStatusBreak, "Stun")
			end
			triggeredStun = false
			triggeredKnockdown = false
		elseif canReleasePending and nextState.pendingStatusBreak ~= nil then
			local pending = nextState.pendingStatusBreak
			nextState.pendingStatusBreak = nil
			if pending == "Knockdown" then
				triggeredKnockdown = true
			elseif pending == "Stun" then
				triggeredStun = true
			end
		end
		if triggeredKnockdown then
			enterStatus(nextState, "KnockedDown", nextState.knockdownDurationSec)
		elseif triggeredStun then
			enterStatus(nextState, "Stunned", nextState.stunDurationSec)
		end
		if
			not nextState.isEnraged
			and nextState.enrageHpRatio > 0
			and nextState.maxHp > 0
			and nextState.hp / nextState.maxHp <= nextState.enrageHpRatio
		then
			nextState.isEnraged = true
			triggeredEnrage = true
		end
	end

	local brokenPartId: string? = nil
	local bonusDrop: BonusDrop? = nil
	if hit.partId ~= nil then
		local part = nextState.parts[hit.partId]
		if part ~= nil and not part.broken and part.threshold > 0 then
			part.accumulated += nonNegative(hit.partBreakDamage)
			if part.accumulated >= part.threshold then
				part.broken = true
				brokenPartId = part.breakPartId
				if partConfig ~= nil then
					bonusDrop = {
						itemId = partConfig.breakRewardItemId,
						count = partConfig.breakRewardCount,
					}
				end
			end
		end
	end

	local pendingPartBreak = false
	if holdPattern and brokenPartId ~= nil and not bossKilled then
		nextState.pendingStatusBreak = higherPending(nextState.pendingStatusBreak, "PartBreak")
	elseif
		not holdPattern
		and canReleasePending
		and state.pendingStatusBreak == "PartBreak"
		and not bossKilled
		and not triggeredKnockdown
		and not triggeredStun
	then
		pendingPartBreak = true
		nextState.pendingStatusBreak = nil
	end

	local triggeredPartBreakStagger = false
	if
		(brokenPartId ~= nil or pendingPartBreak)
		and not bossKilled
		and not triggeredKnockdown
		and not triggeredStun
		and not holdPattern
	then
		local flinch = flinchDuration(if partConfig ~= nil then partConfig.partBreakFlinchSec else nil)
		local tailRuntime = nextState.parts[TAIL_PART_ID]
		local isTailBreak = brokenPartId == TAIL_PART_ID
			or (pendingPartBreak and tailRuntime ~= nil and tailRuntime.broken)
		if isTailBreak then
			-- Tail break opens an immediate burst window. Normal knockdown buildup and threshold stay untouched.
			local tailConfig = partsById[TAIL_PART_ID]
			local tailFlinch = flinchDuration(if tailConfig ~= nil then tailConfig.partBreakFlinchSec else nil)
			enterStatus(nextState, "KnockedDown", math.max(TAIL_BREAK_MIN_DOWN_SEC, tailFlinch))
			nextState.damageStateOverride = "GroggyExpose"
			triggeredPartBreakStagger = true
			triggeredKnockdown = true
		else
			if flinch <= 0 and pendingPartBreak then
				flinch = nextState.flinchDurationSec or FLINCH_SEC
			end
			if flinch > 0 then
				enterStatus(nextState, "PartBreak", flinch)
				triggeredPartBreakStagger = true
			end
		end
	end

	-- Armor banks damage for later. Explicit suppression leaves the pre-hit buildup untouched.
	local armorBanksFlinch = damageState == "HyperArmor" or damageState == "SuperArmorHard"
	local flinchRatioNow = nextState.flinchDamageRatio or 0
	local flinchAccumNow = nextState.flinchAccum or 0
	local flinchDurNow = nextState.flinchDurationSec or FLINCH_SEC
	local triggeredFlinch = false
	if
		not bossKilled
		and not triggeredKnockdown
		and not triggeredStun
		and not triggeredPartBreakStagger
		and not hit.suppressFlinch
		and not armorBanksFlinch
		and flinchRatioNow > 0
		and nextState.maxHp > 0
		and state.phase ~= "Stunned"
		and state.phase ~= "KnockedDown"
		and state.phase ~= "PartBreak"
		and state.phase ~= "Flinch"
	then
		flinchAccumNow += applied
		local threshold = nextState.maxHp * flinchRatioNow
		if threshold > 0 and flinchAccumNow >= threshold then
			nextState.flinchAccum = 0
			enterStatus(nextState, "Flinch", flinchDurNow)
			triggeredFlinch = true
		else
			nextState.flinchAccum = flinchAccumNow
		end
	elseif armorBanksFlinch and not hit.suppressFlinch and not bossKilled and flinchRatioNow > 0 then
		nextState.flinchAccum = flinchAccumNow + applied
	end

	return {
		state = nextState,
		appliedHpDamage = applied,
		triggeredStun = triggeredStun,
		triggeredKnockdown = triggeredKnockdown,
		brokenPartId = brokenPartId,
		bonusDrop = bonusDrop,
		bossKilled = bossKilled,
		triggeredEnrage = triggeredEnrage,
		triggeredPartBreakStagger = triggeredPartBreakStagger,
		triggeredFlinch = triggeredFlinch,
		damageState = damageState,
		grantHitRewards = true,
		reflectedDamage = 0,
	}
end

local function finiteRatio(value: number?, fallback: number): number
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function effectiveWeight(pattern: BossPatternConfig, isEnraged: boolean): number
	if not isEnraged then
		return pattern.weight
	end
	local mult = pattern.enrageWeightMult
	if mult == nil or mult ~= mult or mult < 0 or mult == math.huge then
		return pattern.weight
	end
	return pattern.weight * mult
end

local function rollWeighted(
	pool: { BossPatternConfig },
	isEnraged: boolean,
	rng: () -> number,
	weightMultiplier: ((BossPatternConfig) -> number)?
): BossPatternConfig?
	local entries: { WeightedRollRules.WeightedEntry } = {}
	local byId: { [number]: BossPatternConfig } = {}
	for _, pattern in pool do
		local weight = effectiveWeight(pattern, isEnraged)
		if weightMultiplier ~= nil then
			local mult = weightMultiplier(pattern)
			if mult == mult and mult >= 0 and mult < math.huge then
				weight *= mult
			end
		end
		if usableWeight(weight) and byId[pattern.id] == nil then
			table.insert(entries, {
				id = pattern.id,
				weight = weight,
			})
			byId[pattern.id] = pattern
		end
	end
	if #entries == 0 then
		return nil
	end
	return byId[WeightedRollRules.roll(entries, rng)]
end

-- Yaw turn rate (1/s) by boss weight class. Unknown, nil, and non-finite ids use the medium default.
function BossCombatFSM.resolveTurnRate(monsterId: number?): number
	if type(monsterId) ~= "number" or monsterId ~= monsterId or math.abs(monsterId) == math.huge then
		return DEFAULT_TURN_RATE
	end
	return TURN_RATE_BY_MONSTER[monsterId] or DEFAULT_TURN_RATE
end

-- Remaining aim time after lock, measured back from hit start. Full roster is recorded.
local AIM_LEAD_TIME_SEC_BY_MONSTER: { [number]: number } = {
	[101] = 0.65,
	[102] = 0.40,
	[103] = 0.40,
	[104] = 0.55,
	[105] = 0.55,
	[106] = 0.60,
	[107] = 0.45,
	[108] = 0.35,
	[109] = 0.40,
	[110] = 0.50,
	[111] = 0.55,
	[112] = 0.50,
	[113] = 0.50,
	[114] = 0.70,
	[115] = 0.30,
}
local PILOT_AIM_LEAD_MONSTER: { [number]: boolean } = {
	[102] = true,
	[107] = true,
	[110] = true,
	[115] = true,
}
local ROSTER_AIM_LEAD_MONSTER: { [number]: boolean } = {
	[101] = true,
	[102] = true,
	[103] = true,
	[104] = true,
	[105] = true,
	[106] = true,
	[107] = true,
	[108] = true,
	[109] = true,
	[110] = true,
	[111] = true,
	[112] = true,
	[113] = true,
	[114] = true,
	[115] = true,
}

local function finiteNumber(value: number?): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function positiveFiniteMult(value: number?): number
	if not finiteNumber(value) or (value :: number) <= 0 then
		return 1
	end
	return value :: number
end

function BossCombatFSM.resolveAimLeadTimeSec(monsterId: number?): number?
	if type(monsterId) ~= "number" or monsterId ~= monsterId or math.abs(monsterId) == math.huge then
		return nil
	end
	return AIM_LEAD_TIME_SEC_BY_MONSTER[monsterId]
end

function BossCombatFSM.shouldApplyPilotAimLeadTime(monsterId: number?): boolean
	if type(monsterId) ~= "number" or monsterId ~= monsterId or math.abs(monsterId) == math.huge then
		return false
	end
	return PILOT_AIM_LEAD_MONSTER[monsterId] == true
end

-- Full B1..B15 roster rewrites live lock times. Tutorial (100) stays on sheet TrackStopSec.
function BossCombatFSM.shouldApplyAimLeadTime(monsterId: number?): boolean
	if type(monsterId) ~= "number" or monsterId ~= monsterId or math.abs(monsterId) == math.huge then
		return false
	end
	return ROSTER_AIM_LEAD_MONSTER[monsterId] == true
end

-- lockAt = clamp(hitStart - leadTime, stageStart, hitStart). Times share one clock base.
function BossCombatFSM.computeLockAtFromLeadTime(
	hitStartSec: number,
	leadTimeSec: number,
	stageStartSec: number
): number
	if not finiteNumber(hitStartSec) then
		return if finiteNumber(stageStartSec) then stageStartSec else 0
	end
	local hitStart = hitStartSec
	local stageStart = if finiteNumber(stageStartSec) then stageStartSec else 0
	local leadTime = if finiteNumber(leadTimeSec) and leadTimeSec > 0 then leadTimeSec else 0
	if stageStart > hitStart then
		stageStart = hitStart
	end
	return math.clamp(hitStart - leadTime, stageStart, hitStart)
end

-- Post-recovery idle wait. Distinct from per-pattern CooldownSec.
function BossCombatFSM.computeAttackIntervalWait(baseIdleWait: number, attackIntervalMult: number?): number
	local wait = if finiteNumber(baseIdleWait) and baseIdleWait > 0 then baseIdleWait else 0
	return wait * positiveFiniteMult(attackIntervalMult)
end

-- finalRecovery = max(patternGuaranteedRecovery, baseRecovery * recoveryMult).
function BossCombatFSM.computeFinalRecovery(
	baseRecovery: number,
	recoveryMult: number?,
	patternGuaranteedRecovery: number
): number
	local base = if finiteNumber(baseRecovery) and baseRecovery > 0 then baseRecovery else 0
	local guarantee = if finiteNumber(patternGuaranteedRecovery) and patternGuaranteedRecovery > 0
		then patternGuaranteedRecovery
		else 0
	return math.max(guarantee, base * positiveFiniteMult(recoveryMult))
end

local function nonNegativeFiniteSec(value: number): number
	if not finiteNumber(value) or value < 0 then
		return 0
	end
	return value
end

-- Resolves post-attack exposure from party hit outcome. WallCrash never stacks with the whiff bonus.
function BossCombatFSM.resolveAttackOutcomeExposure(
	outcome: AttackOutcome,
	baseRecoverySec: number,
	whiffBonusSec: number,
	wallCrashBonusSec: number
): ExposureResolution
	local base = nonNegativeFiniteSec(baseRecoverySec)
	local whiff = nonNegativeFiniteSec(whiffBonusSec)
	local wall = nonNegativeFiniteSec(wallCrashBonusSec)
	local resolved: AttackOutcome = "HitAny"
	local bonus = 0
	if outcome == "WallCrash" then
		resolved = "WallCrash"
		bonus = wall
	elseif outcome == "AllMissed" then
		resolved = "AllMissed"
		bonus = whiff
	elseif outcome == "HitAny" then
		resolved = "HitAny"
		bonus = 0
	end
	return {
		baseRecoverySec = base,
		bonusExposureSec = bonus,
		totalRecoverySec = base + bonus,
		outcome = resolved,
	}
end

local function shortestYawDelta(currentYaw: number, targetYaw: number): number
	local delta = targetYaw - currentYaw
	return math.atan2(math.sin(delta), math.cos(delta))
end

-- Strict turn-rate cap during tracking. After lock, rotation is zero.
function BossCombatFSM.computeTrackingTurnDelta(
	currentYaw: number,
	targetYaw: number,
	turnRate: number,
	dt: number,
	facingLocked: boolean?
): number
	if facingLocked == true then
		return 0
	end
	if not finiteNumber(currentYaw) or not finiteNumber(targetYaw) then
		return 0
	end
	local rate = if finiteNumber(turnRate) and turnRate > 0 then turnRate else 0
	local stepDt = if finiteNumber(dt) and dt > 0 then dt else 0
	local maxStep = rate * stepDt
	return math.clamp(shortestYawDelta(currentYaw, targetYaw), -maxStep, maxStep)
end

-- Seconds the boss holds its facing after Recovery ends, giving hunters time to reach the Tail.
function BossCombatFSM.computePostRecoveryTurnDelay(patternCategory: string?, tailBroken: boolean?): number
	local heavy = type(patternCategory) == "string" and HEAVY_RECOVERY_CATEGORIES[patternCategory] == true
	local delay = if heavy then HEAVY_POST_RECOVERY_TURN_DELAY else POST_RECOVERY_TURN_DELAY
	if tailBroken == true then
		delay += TAIL_BROKEN_TURN_DELAY_BONUS
	end
	return math.clamp(delay, MIN_POST_RECOVERY_TURN_DELAY, MAX_POST_RECOVERY_TURN_DELAY)
end

function BossCombatFSM.shouldEnterApproach(targetDistance: number): boolean
	return targetDistance == targetDistance
		and targetDistance ~= math.huge
		and targetDistance ~= -math.huge
		and targetDistance > BossCombatFSM.APPROACH_ENTER_DIST
end

function BossCombatFSM.shouldExitApproach(targetDistance: number, hasReadyMidRangePattern: boolean?): boolean
	if targetDistance ~= targetDistance or targetDistance == math.huge or targetDistance == -math.huge then
		return false
	end
	local exitDist = if hasReadyMidRangePattern == true
		then BossCombatFSM.APPROACH_MIDRANGE_EXIT_DIST
		else BossCombatFSM.APPROACH_EXIT_DIST
	return targetDistance <= exitDist
end

function BossCombatFSM.startApproach(state: BossState, timeoutSec: number?): BossState
	if state.phase == "Dead" then
		return copyState(state)
	end
	local nextState = copyState(state)
	nextState.phase = "Approach"
	nextState.phaseElapsed = 0
	nextState.statusDuration = positiveOr(timeoutSec, BossCombatFSM.APPROACH_TIMEOUT_SEC)
	nextState.activePattern = nil
	nextState.facingLocked = false
	nextState.movedDistInPattern = 0
	return nextState
end

function BossCombatFSM.stopApproach(state: BossState): BossState
	local nextState = copyState(state)
	if state.phase == "Approach" then
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
	end
	return nextState
end

-- Applies a forced wall-crash stun when a charging boss slams into the arena outer wall.
-- Grants GroggyExpose (1.5x damage) for the full stun window without consuming stun threshold buildup.
function BossCombatFSM.applyWallCrashStun(state: BossState, durationSec: number?): (BossState, boolean)
	local nextState = copyState(state)
	if state.phase == "Dead" or state.phase == "Stunned" or state.phase == "KnockedDown" then
		return nextState, false
	end
	enterStatus(nextState, "Stunned", positiveOr(durationSec, BossCombatFSM.WALL_CRASH_STUN_SEC))
	nextState.damageStateOverride = "GroggyExpose"
	return nextState, true
end

-- Applies a forced knockdown from a successfully disrupted gym comedy pattern (e.g. G02 Ego Mirror shatter).
-- Grants GroggyExpose (1.5x damage) for the knockdown window without consuming normal knockdown threshold buildup.
function BossCombatFSM.applyComedyKnockdown(state: BossState, durationSec: number?): (BossState, boolean)
	local nextState = copyState(state)
	if state.phase == "Dead" or state.phase == "KnockedDown" then
		return nextState, false
	end
	enterStatus(nextState, "KnockedDown", positiveOr(durationSec, nextState.knockdownDurationSec))
	nextState.damageStateOverride = "GroggyExpose"
	return nextState, true
end

local function collectStrictEligible(
	patterns: { BossPatternConfig },
	distance: number,
	isEnraged: boolean,
	context: PatternSelectContext
): { BossPatternConfig }
	local hpRatio = finiteRatio(context.hpRatio, 1)
	local brokenParts = context.brokenParts or {}
	local cooldownUntil = context.cooldownUntil or {}
	local now = context.now
	local excluded = context.excludedPatternCodes
	local validateCandidate = context.validateCandidate
	local eligible: { BossPatternConfig } = {}
	for _, pattern in patterns do
		local weight = effectiveWeight(pattern, isEnraged)
		local part = pattern.requiredUnbrokenPart
		local brokenNeed = pattern.requiredBrokenPart
		local hpOk = hpRatio >= (pattern.minHpRatio or 0) and hpRatio <= (pattern.maxHpRatio or 1)
		local unbrokenOk = part == nil or part == "" or brokenParts[part] ~= true
		local brokenOk = brokenNeed == nil or brokenNeed == "" or brokenParts[brokenNeed] == true
		local inRange = distance >= pattern.minRange and distance <= pattern.maxRange
		local readyAt = cooldownUntil[pattern.id]
		local cooldownOk = readyAt == nil or now == nil or now >= readyAt
		local notExcluded = excluded == nil or excluded[pattern.patternCode] ~= true
		local validOk = validateCandidate == nil or validateCandidate(pattern) == true
		if
			usableWeight(weight)
			and hpOk
			and unbrokenOk
			and brokenOk
			and inRange
			and cooldownOk
			and notExcluded
			and validOk
		then
			table.insert(eligible, pattern)
		end
	end
	return eligible
end

function BossCombatFSM.hasEligiblePattern(
	patterns: { BossPatternConfig },
	targetDistance: number,
	context: PatternSelectContext
): boolean
	local distance = targetDistance
	if distance ~= distance or distance == math.huge or distance == -math.huge then
		distance = 0
	end
	local isEnraged = context.isEnraged == true
	return #collectStrictEligible(patterns, distance, isEnraged, context) > 0
end

function BossCombatFSM.choosePattern(
	patterns: { BossPatternConfig },
	targetDistance: number,
	rng: () -> number,
	context: PatternSelectContext?
): BossPatternConfig?
	local distance = targetDistance
	if distance ~= distance or distance == math.huge or distance == -math.huge then
		distance = 0
	end
	local isEnraged = context ~= nil and context.isEnraged == true

	local weightMultFn = if context ~= nil then context.weightMultiplier else nil

	local function pickFrom(list: { BossPatternConfig }): BossPatternConfig?
		local matching: { BossPatternConfig } = {}
		for _, pattern in list do
			if distance >= pattern.minRange and distance <= pattern.maxRange then
				table.insert(matching, pattern)
			end
		end
		local pool = if #matching > 0 then matching else list
		return rollWeighted(pool, isEnraged, rng, weightMultFn)
	end

	if context ~= nil and context.strictRange == true then
		local eligible = collectStrictEligible(patterns, distance, isEnraged, context)
		local lastMajor = context.lastMajorPatternCode
		if lastMajor ~= nil and #eligible >= 2 then
			local withoutRepeat: { BossPatternConfig } = {}
			for _, pattern in eligible do
				if pattern.patternCode ~= lastMajor then
					table.insert(withoutRepeat, pattern)
				end
			end
			if #withoutRepeat >= 1 then
				eligible = withoutRepeat
			end
		end
		return rollWeighted(eligible, isEnraged, rng, weightMultFn)
	end

	if context ~= nil then
		local hpRatio = finiteRatio(context.hpRatio, 1)
		local brokenParts = context.brokenParts or {}
		local cooldownUntil = context.cooldownUntil or {}
		local now = context.now
		local eligible: { BossPatternConfig } = {}
		local eligibleIgnoringCooldown: { BossPatternConfig } = {}
		for _, pattern in patterns do
			local part = pattern.requiredUnbrokenPart
			local brokenNeed = pattern.requiredBrokenPart
			local hpOk = hpRatio >= (pattern.minHpRatio or 0) and hpRatio <= (pattern.maxHpRatio or 1)
			local unbrokenOk = part == nil or part == "" or brokenParts[part] ~= true
			local brokenOk = brokenNeed == nil or brokenNeed == "" or brokenParts[brokenNeed] == true
			if hpOk and unbrokenOk and brokenOk then
				table.insert(eligibleIgnoringCooldown, pattern)
				local readyAt = cooldownUntil[pattern.id]
				if readyAt == nil or now == nil or now >= readyAt then
					table.insert(eligible, pattern)
				end
			end
		end
		local picked = pickFrom(eligible)
		if picked == nil then
			picked = pickFrom(eligibleIgnoringCooldown)
		end
		if picked ~= nil then
			return picked
		end
	end

	return pickFrom(patterns)
end

local function nonNegativeStat(value: number?, fallback: number): number
	if value == nil or value ~= value or value < 0 or value == math.huge then
		return fallback
	end
	return value
end

function BossCombatFSM.resolvePatternEffectiveStats(
	pattern: BossPatternConfig,
	brokenParts: { [string]: boolean }
): PatternEffectiveStats
	local flags = brokenParts or {}
	local damageMult = finiteMult(pattern.damageMult)
	local hitboxRange = pattern.hitboxRange
	if hitboxRange == nil or hitboxRange ~= hitboxRange or hitboxRange < 0 or hitboxRange == math.huge then
		hitboxRange = pattern.maxRange
	end
	local moveDist = nonNegativeStat(pattern.moveDist, 0)
	local weakenedBy = pattern.weakenedByBrokenPart
	if weakenedBy ~= nil and weakenedBy ~= "" and flags[weakenedBy] == true then
		damageMult *= nonNegativeStat(pattern.brokenDamageMult, 1)
		local rangeMult = nonNegativeStat(pattern.brokenRangeMult, 1)
		hitboxRange *= rangeMult
		moveDist *= rangeMult
	end
	return {
		damageMult = damageMult,
		hitboxRange = hitboxRange,
		moveDist = moveDist,
	}
end

local function segmentDistanceAt(total: number?, moveStart: number, moveEnd: number, elapsed: number): number
	if total == nil or total ~= total or total == 0 or total == math.huge or total == -math.huge then
		return 0
	end
	if moveEnd <= moveStart then
		return if elapsed >= moveStart then total else 0
	end
	return total * math.clamp((elapsed - moveStart) / (moveEnd - moveStart), 0, 1)
end

local function lungeDistanceAt(pattern: BossPatternConfig, elapsed: number): number
	local seg1 = segmentDistanceAt(
		pattern.moveDist,
		pattern.moveStartSec or pattern.hitStartSec,
		pattern.moveEndSec or pattern.hitEndSec,
		elapsed
	)
	local seg2 = 0
	if pattern.moveDist2 ~= nil and pattern.moveDist2 ~= 0 then
		seg2 = segmentDistanceAt(
			pattern.moveDist2,
			pattern.moveStartSec2 or pattern.hitStartSec,
			pattern.moveEndSec2 or pattern.hitEndSec,
			elapsed
		)
	end
	return seg1 + seg2
end

-- Studs the boss lunges while the pattern clock moves from oldElapsed to newElapsed (pattern-time seconds).
function BossCombatFSM.computePatternMoveDelta(
	pattern: BossPatternConfig,
	oldElapsed: number,
	newElapsed: number
): number
	if oldElapsed ~= oldElapsed or newElapsed ~= newElapsed or newElapsed <= oldElapsed then
		return 0
	end
	return lungeDistanceAt(pattern, newElapsed) - lungeDistanceAt(pattern, oldElapsed)
end

function BossCombatFSM.startPattern(state: BossState, pattern: BossPatternConfig): BossState
	if state.phase == "Dead" then
		return copyState(state)
	end
	local nextState = copyState(state)
	nextState.phase = "Telegraph"
	nextState.phaseElapsed = 0
	nextState.statusDuration = 0
	nextState.activePattern = copyPattern(pattern)
	nextState.facingLocked = false
	nextState.movedDistInPattern = 0
	return nextState
end

local function advanceStatus(state: BossState, dt: number): BossState
	local nextState = copyState(state)
	local duration = state.statusDuration
	if duration <= 0 or state.phaseElapsed + dt >= duration then
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
		if nextState.damageStateOverride == "GroggyExpose" then
			nextState.damageStateOverride = nil
		end
		return nextState
	end
	nextState.phaseElapsed = state.phaseElapsed + dt
	return nextState
end

local function advancePattern(state: BossState, dt: number, externalSpeedMult: number?): (BossState, { string })
	local pattern = state.activePattern
	if pattern == nil then
		local nextState = copyState(state)
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.facingLocked = false
		nextState.movedDistInPattern = 0
		return nextState, {}
	end

	local speedMult: number
	if
		type(externalSpeedMult) == "number"
		and externalSpeedMult == externalSpeedMult
		and externalSpeedMult > 0
		and externalSpeedMult < math.huge
	then
		speedMult = externalSpeedMult
	else
		speedMult = if state.isEnraged and pattern.preserveTimingFloors ~= true then state.enrageSpeedMult else 1
	end
	local events: { string } = {}
	local oldElapsed = state.phaseElapsed
	local newElapsed = oldElapsed + dt * speedMult
	local trackStopSec = pattern.trackStopSec or pattern.telegraphSec
	local crossedTrackStop = oldElapsed < trackStopSec and newElapsed >= trackStopSec
	if crossedTrackStop then
		table.insert(events, "TrackStop")
	end
	if oldElapsed < pattern.hitStartSec and newElapsed >= pattern.hitStartSec then
		table.insert(events, "HitStart")
	end
	if oldElapsed < pattern.hitEndSec and newElapsed >= pattern.hitEndSec then
		table.insert(events, "HitEnd")
	end

	local nextState = copyState(state)
	if newElapsed >= pattern.recoveryEndSec then
		nextState.phase = "Idle"
		nextState.phaseElapsed = 0
		nextState.statusDuration = 0
		nextState.activePattern = nil
		nextState.facingLocked = false
		nextState.movedDistInPattern = 0
		return nextState, events
	end

	if crossedTrackStop then
		nextState.facingLocked = true
	end
	nextState.movedDistInPattern = state.movedDistInPattern
		+ BossCombatFSM.computePatternMoveDelta(pattern, oldElapsed, newElapsed)
	nextState.phaseElapsed = newElapsed
	if newElapsed < pattern.hitStartSec then
		nextState.phase = "Telegraph"
	elseif newElapsed < pattern.hitEndSec then
		nextState.phase = "Active"
	else
		nextState.phase = "Recovery"
	end
	return nextState, events
end

function BossCombatFSM.step(state: BossState, dt: number, externalSpeedMult: number?): (BossState, { string })
	local elapsed = dt
	if elapsed ~= elapsed or elapsed < 0 or elapsed == math.huge then
		elapsed = 0
	end
	if state.phase == "Dead" or state.phase == "Idle" then
		return copyState(state), {}
	end
	if state.phase == "Approach" then
		local nextState = copyState(state)
		nextState.phaseElapsed = state.phaseElapsed + elapsed
		if nextState.statusDuration <= 0 or nextState.phaseElapsed >= nextState.statusDuration then
			nextState.phase = "Idle"
			nextState.phaseElapsed = 0
			nextState.statusDuration = 0
			return nextState, { "ApproachTimeout" }
		end
		return nextState, {}
	end
	if
		state.phase == "Stunned"
		or state.phase == "KnockedDown"
		or state.phase == "PartBreak"
		or state.phase == "Flinch"
	then
		return advanceStatus(state, elapsed), {}
	end
	return advancePattern(state, elapsed, externalSpeedMult)
end

return BossCombatFSM
