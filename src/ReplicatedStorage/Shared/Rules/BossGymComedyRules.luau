--!strict
-- Pure boss gym-comedy scheduler, G02 Ego Mirror, G03 Overhead Squat, and G01 Protein Rush state machines.
-- Zero Roblox engine globals. Callers inject clocks, HP, and arena samples.

local BossGymComedyRules = {}

export type ComedyPatternId = "G02" | "G03" | "G01"

export type ComedyConfig = {
	minElapsedSec: number,
	hpGateRatio: number,
	fallbackElapsedSec: number,
	minHpRatio: number,
	cooldownSec: number,
	maxPerEncounter: number,
	g02MirrorHpRatio: number,
	g02SpottedSec: number,
	g02RunTimeoutSec: number,
	g02FlexDurationSec: number,
	g02ShockFreezeSec: number,
	g02ShatterDownSec: number,
	g02TailBreakMult: number,
	g03TotalReps: number,
	g03DropSec: number,
	g03RunTimeoutSec: number,
	g03LegKnockdownMult: number,
	g03ToppleThresholdRatio: number,
	g03ToppleFallSec: number,
	g03ToppleDownSec: number,
	g03ExhaustedSec: number,
	g03ShockwaveDamageMult: number,
	g01SpottedSec: number,
	g01RunTimeoutSec: number,
	g01DrinkDurationSec: number,
	g01TargetClearSec: number,
	g01InterruptDpsSec: number,
	g01SpitTakeSec: number,
	g01InterruptDownSec: number,
	g01TossFlexSec: number,
	g01RageDurationSec: number,
	g01RageDamageMult: number,
	g01RageSpeedMult: number,
	g01RageExhaustedSec: number,
	g01MaxCombinedSpeedMult: number,
}

export type SchedulerState = {
	monsterId: number,
	usedCount: number,
	usedPatterns: { [string]: boolean },
	lastEndedAt: number?,
}

export type ComedySelectContext = {
	now: number,
	elapsedSec: number,
	hpRatio: number,
	bossPhase: string,
	introFrozen: boolean?,
	hasActiveComedy: boolean?,
	hasReadySignatureSlot: boolean?,
	b15ClimaxConsumed: boolean?,
	candidateRoll: number?,
}

export type ForbiddenCircle = {
	x: number,
	z: number,
	radius: number,
}

export type ArenaDoorwaySample = {
	x: number,
	z: number,
	widthStuds: number?,
}

export type MirrorPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type MirrorPlacement = {
	mirrorX: number,
	mirrorZ: number,
	mirrorFaceX: number,
	mirrorFaceZ: number,
	mirrorScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
}

export type G02SubPhase =
	"Spotted"
	| "RunningToMirror"
	| "Flexing"
	| "ShockFreeze"
	| "Resolved_MirrorShattered"
	| "Resolved_Expired"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G02StepEvent = "RunStarted" | "FlexStarted" | "FlexSparkleBeat" | "MirrorShatterKnockdown" | "MirrorExpired"

export type MirrorState = {
	patternId: "G02",
	instanceId: number,
	subPhase: G02SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	mirrorX: number,
	mirrorZ: number,
	mirrorFaceX: number,
	mirrorFaceZ: number,
	mirrorScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	mirrorHp: number,
	mirrorMaxHp: number,
	tailAlreadyBrokenAtStart: boolean,
	showTailHint: boolean,
	flexCycleElapsed: number,
	nextBeatIndex: number,
	flexBeatCount: number,
	resolved: boolean,
	grantMirrorDownReward: boolean,
	downDurationSec: number,
}

export type BarbellPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type BarbellPlacement = {
	barbellX: number,
	barbellZ: number,
	barAxisX: number,
	barAxisZ: number,
	barbellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
	halfLengthStuds: number,
}

export type SquatWaveTier = "Slow" | "Fast" | "Finisher"

export type SquatWaveProfile = {
	tier: SquatWaveTier,
	ringSpeed: number,
	damageMult: number,
	telegraphLeadSec: number,
	defenseTag: "JumpOrDodge",
	isFinisher: boolean,
}

export type G03SubPhase =
	"BarbellDrop"
	| "RunningToBarbell"
	| "Squatting"
	| "ToppleFall"
	| "Exhausted"
	| "Resolved_Toppled"
	| "Resolved_Completed"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G03StepEvent =
	"SquatRunStarted"
	| "SquatLiftStarted"
	| "SquatRepStarted"
	| "SquatShockwave"
	| "SquatFinisherSlam"
	| "SquatExhaustedStarted"
	| "SquatToppleKnockdown"
	| "SquatCompleted"

export type SquatState = {
	patternId: "G03",
	instanceId: number,
	subPhase: G03SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	barbellX: number,
	barbellZ: number,
	barAxisX: number,
	barAxisZ: number,
	barbellScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	repIndex: number,
	totalReps: number,
	platePairs: number,
	repElapsed: number,
	repShockwaveFired: boolean,
	shockwavesEmitted: number,
	finisherEmitted: boolean,
	legBuildup: number,
	legToppleThreshold: number,
	resolved: boolean,
	grantToppleDownReward: boolean,
	downDurationSec: number,
}

export type ShakerGripSpec = {
	posX: number,
	posY: number,
	posZ: number,
	rotXDeg: number,
	rotYDeg: number,
	rotZDeg: number,
	isOverride: boolean,
}

export type ShakerPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossScale: number?,
	monsterId: number?,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?,
	baseAngleRad: number?,
}

export type ShakerPlacement = {
	shakerX: number,
	shakerZ: number,
	shakerScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	standOffsetStuds: number,
}

export type G01SubPhase =
	"Spotted"
	| "RunningToShaker"
	| "Drinking"
	| "SpitTake"
	| "TossAndFlex"
	| "Resolved_Interrupted"
	| "Resolved_Enraged"
	| "Cancelled_TailBroken"
	| "Cancelled_Aborted"

export type G01StepEvent =
	"ProteinRunStarted"
	| "ProteinDrinkStarted"
	| "ProteinGulpBeat"
	| "ProteinLiquidDrained"
	| "ProteinDrinkCompleted"
	| "ProteinBottleTossed"
	| "ProteinInterruptKnockdown"
	| "ProteinRageGranted"

export type ProteinState = {
	patternId: "G01",
	instanceId: number,
	subPhase: G01SubPhase,
	startedAt: number,
	subPhaseElapsed: number,
	shakerX: number,
	shakerZ: number,
	shakerScale: number,
	standX: number,
	standZ: number,
	bossFaceX: number,
	bossFaceZ: number,
	liquidStage: number,
	drinkCycleElapsed: number,
	nextGulpBeatIndex: number,
	gulpBeatCount: number,
	damageDealt: number,
	interruptThreshold: number,
	tossReleased: boolean,
	resolved: boolean,
	grantInterruptDownReward: boolean,
	downDurationSec: number,
	grantProteinRageBuff: boolean,
	rageDurationSec: number,
	rageExhaustedSec: number,
}

export type ProteinBuffPhase = "Rage" | "Exhausted" | "Ended"
export type ProteinBuffEvent = "ProteinExhaustedStarted" | "ProteinBuffEnded"

export type ProteinBuffState = {
	phase: ProteinBuffPhase,
	remainingSec: number,
	exhaustedSec: number,
	damageMult: number,
	speedMult: number,
}

export type ProteinCombatModifiers = {
	damageMult: number,
	speedMult: number,
	isRageActive: boolean,
	isExhausted: boolean,
}

export type ActiveComedyState = MirrorState | SquatState | ProteinState

BossGymComedyRules.MIRROR_DIST_RATIO = 0.72
BossGymComedyRules.FLEX_CLIP_NAME = "Boss_Gym_Intro_Flex"
BossGymComedyRules.FLEX_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.FLEX_POSE_BEATS_SEC = { 0.0, 1.2 }
BossGymComedyRules.FLEX_VFX_DELAY_SEC = 0.20
BossGymComedyRules.MIRROR_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_MIRROR_HP = 100
BossGymComedyRules.B15_CLIMAX_HP_THRESHOLD = 0.30
BossGymComedyRules.SQUAT_CLIP_NAME = "Boss_Gym_Exercise_OverheadSquat"
BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC = 56 / 30
BossGymComedyRules.SQUAT_WINDOW_START_SEC = 0
BossGymComedyRules.SQUAT_BOTTOM_SEC = 27 / 30
BossGymComedyRules.SQUAT_WINDOW_END_SEC = 53 / 30
BossGymComedyRules.FALLBACK_CLIP_NAME = "Boss_Gym_Defeat_FallBack"
BossGymComedyRules.FALLBACK_CLIP_LENGTH_SEC = 59 / 30
BossGymComedyRules.FALLBACK_BLEND_OUT_SEC = 1.15
BossGymComedyRules.BARBELL_DIST_RATIO = 38 / 75
BossGymComedyRules.BARBELL_STAND_OFFSET_STUDS = 15
BossGymComedyRules.BARBELL_BASE_HALF_LENGTH_STUDS = 13.05
BossGymComedyRules.BARBELL_PLATE_RADII = { 1.65, 1.94, 2.22, 2.52, 3.00 }
BossGymComedyRules.BARBELL_FLOOR_LIFT_MARGIN = 0.05
BossGymComedyRules.BARBELL_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.MIN_TOPPLE_THRESHOLD = 50
BossGymComedyRules.PROTEIN_DRINK_CLIP_NAME = "Boss_Gym_Comedy_ProteinDrink"
BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC = 1.8
BossGymComedyRules.PROTEIN_GULP_BEATS_SEC = { 0.65, 1.10 }
BossGymComedyRules.PROTEIN_THROW_CLIP_NAME = "Boss_Common_Throw_Dumbbell"
BossGymComedyRules.PROTEIN_THROW_RELEASE_SEC = 31 / 30
BossGymComedyRules.SHAKER_REST_OFFSET_Y = 2.20
BossGymComedyRules.SHAKER_DIST_RATIO = 51 / 75
BossGymComedyRules.SHAKER_STAND_OFFSET_STUDS = 10
BossGymComedyRules.SHAKER_ARRIVAL_TOLERANCE_STUDS = 2.5
BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE = 4
BossGymComedyRules.SHAKER_SPOUT_LOCAL = { x = 0, y = 3.36, z = 0.69 }
BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE = 100

local PILOT_B13 = 113
local PILOT_B15 = 115
local ANGLE_SAMPLES = 16
local TWO_PI = math.pi * 2
local WALL_CLEARANCE_STUDS = 12
local STAND_INSET_STUDS = 8
local DOORWAY_PAD_STUDS = 8
local DEFAULT_DOORWAY_WIDTH = 16
local FORBIDDEN_PAD_STUDS = 10
local PREFERRED_DIST_MIN = 14
local PREFERRED_DIST_MAX = 58
local PREFERRED_DIST_TARGET = 32
local BARBELL_WALL_CLEARANCE_STUDS = 10
local BARBELL_PREFERRED_DIST_MIN = 12
local BARBELL_PREFERRED_DIST_MAX = 56
local BARBELL_PREFERRED_DIST_TARGET = 28
local SHAKER_PREFERRED_DIST_MIN = 16
local SHAKER_PREFERRED_DIST_MAX = 56
local SHAKER_PREFERRED_DIST_TARGET = 34
local DEFAULT_BOSS_SCALE = 1
local BEAT_EPS = 1e-9
local CANDIDATE_ROLL_MAX = 1 - 1e-9
local FLEX_VFX_BEATS_SEC = {
	BossGymComedyRules.FLEX_POSE_BEATS_SEC[1] + BossGymComedyRules.FLEX_VFX_DELAY_SEC,
	BossGymComedyRules.FLEX_POSE_BEATS_SEC[2] + BossGymComedyRules.FLEX_VFX_DELAY_SEC,
}

local DEFAULT_CONFIG: ComedyConfig = {
	minElapsedSec = 12,
	hpGateRatio = 0.65,
	fallbackElapsedSec = 35,
	minHpRatio = 0.15,
	cooldownSec = 40,
	maxPerEncounter = 3,
	g02MirrorHpRatio = 0.04,
	g02SpottedSec = 0.75,
	g02RunTimeoutSec = 3.0,
	g02FlexDurationSec = 7.5,
	g02ShockFreezeSec = 0.55,
	g02ShatterDownSec = 5.5,
	g02TailBreakMult = 3.0,
	g03TotalReps = 5,
	g03DropSec = 0.80,
	g03RunTimeoutSec = 3.0,
	g03LegKnockdownMult = 3.0,
	g03ToppleThresholdRatio = 0.75,
	g03ToppleFallSec = 1.15,
	g03ToppleDownSec = 5.0,
	g03ExhaustedSec = 2.5,
	g03ShockwaveDamageMult = 0.85,
	g01SpottedSec = 1.0,
	g01RunTimeoutSec = 3.0,
	g01DrinkDurationSec = 5.0,
	g01TargetClearSec = 55.0,
	g01InterruptDpsSec = 3.0,
	g01SpitTakeSec = 0.65,
	g01InterruptDownSec = 5.0,
	g01TossFlexSec = 1.65,
	g01RageDurationSec = 8.0,
	g01RageDamageMult = 1.40,
	g01RageSpeedMult = 1.30,
	g01RageExhaustedSec = 2.0,
	g01MaxCombinedSpeedMult = 1.45,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: any, fallback: number): number
	if isFinite(value) then
		return value
	end
	return fallback
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function copyConfig(config: ComedyConfig): ComedyConfig
	return {
		minElapsedSec = config.minElapsedSec,
		hpGateRatio = config.hpGateRatio,
		fallbackElapsedSec = config.fallbackElapsedSec,
		minHpRatio = config.minHpRatio,
		cooldownSec = config.cooldownSec,
		maxPerEncounter = config.maxPerEncounter,
		g02MirrorHpRatio = config.g02MirrorHpRatio,
		g02SpottedSec = config.g02SpottedSec,
		g02RunTimeoutSec = config.g02RunTimeoutSec,
		g02FlexDurationSec = config.g02FlexDurationSec,
		g02ShockFreezeSec = config.g02ShockFreezeSec,
		g02ShatterDownSec = config.g02ShatterDownSec,
		g02TailBreakMult = config.g02TailBreakMult,
		g03TotalReps = config.g03TotalReps,
		g03DropSec = config.g03DropSec,
		g03RunTimeoutSec = config.g03RunTimeoutSec,
		g03LegKnockdownMult = config.g03LegKnockdownMult,
		g03ToppleThresholdRatio = config.g03ToppleThresholdRatio,
		g03ToppleFallSec = config.g03ToppleFallSec,
		g03ToppleDownSec = config.g03ToppleDownSec,
		g03ExhaustedSec = config.g03ExhaustedSec,
		g03ShockwaveDamageMult = config.g03ShockwaveDamageMult,
		g01SpottedSec = config.g01SpottedSec,
		g01RunTimeoutSec = config.g01RunTimeoutSec,
		g01DrinkDurationSec = config.g01DrinkDurationSec,
		g01TargetClearSec = config.g01TargetClearSec,
		g01InterruptDpsSec = config.g01InterruptDpsSec,
		g01SpitTakeSec = config.g01SpitTakeSec,
		g01InterruptDownSec = config.g01InterruptDownSec,
		g01TossFlexSec = config.g01TossFlexSec,
		g01RageDurationSec = config.g01RageDurationSec,
		g01RageDamageMult = config.g01RageDamageMult,
		g01RageSpeedMult = config.g01RageSpeedMult,
		g01RageExhaustedSec = config.g01RageExhaustedSec,
		g01MaxCombinedSpeedMult = config.g01MaxCombinedSpeedMult,
	}
end

local function copyScheduler(scheduler: SchedulerState): SchedulerState
	local usedPatterns: { [string]: boolean } = {}
	if type(scheduler.usedPatterns) == "table" then
		for patternId, used in scheduler.usedPatterns do
			usedPatterns[patternId] = used
		end
	end
	return {
		monsterId = scheduler.monsterId,
		usedCount = scheduler.usedCount,
		usedPatterns = usedPatterns,
		lastEndedAt = scheduler.lastEndedAt,
	}
end

local function copyMirror(state: MirrorState): MirrorState
	return {
		patternId = "G02",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		mirrorX = state.mirrorX,
		mirrorZ = state.mirrorZ,
		mirrorFaceX = state.mirrorFaceX,
		mirrorFaceZ = state.mirrorFaceZ,
		mirrorScale = state.mirrorScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		mirrorHp = state.mirrorHp,
		mirrorMaxHp = state.mirrorMaxHp,
		tailAlreadyBrokenAtStart = state.tailAlreadyBrokenAtStart == true,
		showTailHint = state.showTailHint == true,
		flexCycleElapsed = state.flexCycleElapsed,
		nextBeatIndex = state.nextBeatIndex,
		flexBeatCount = state.flexBeatCount,
		resolved = state.resolved == true,
		grantMirrorDownReward = state.grantMirrorDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copySquat(state: SquatState): SquatState
	return {
		patternId = "G03",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		barbellX = state.barbellX,
		barbellZ = state.barbellZ,
		barAxisX = state.barAxisX,
		barAxisZ = state.barAxisZ,
		barbellScale = state.barbellScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		repIndex = state.repIndex,
		totalReps = state.totalReps,
		platePairs = state.platePairs,
		repElapsed = state.repElapsed,
		repShockwaveFired = state.repShockwaveFired == true,
		shockwavesEmitted = state.shockwavesEmitted,
		finisherEmitted = state.finisherEmitted == true,
		legBuildup = state.legBuildup,
		legToppleThreshold = state.legToppleThreshold,
		resolved = state.resolved == true,
		grantToppleDownReward = state.grantToppleDownReward == true,
		downDurationSec = state.downDurationSec,
	}
end

local function copyProtein(state: ProteinState): ProteinState
	return {
		patternId = "G01",
		instanceId = state.instanceId,
		subPhase = state.subPhase,
		startedAt = state.startedAt,
		subPhaseElapsed = state.subPhaseElapsed,
		shakerX = state.shakerX,
		shakerZ = state.shakerZ,
		shakerScale = state.shakerScale,
		standX = state.standX,
		standZ = state.standZ,
		bossFaceX = state.bossFaceX,
		bossFaceZ = state.bossFaceZ,
		liquidStage = state.liquidStage,
		drinkCycleElapsed = state.drinkCycleElapsed,
		nextGulpBeatIndex = state.nextGulpBeatIndex,
		gulpBeatCount = state.gulpBeatCount,
		damageDealt = state.damageDealt,
		interruptThreshold = state.interruptThreshold,
		tossReleased = state.tossReleased == true,
		resolved = state.resolved == true,
		grantInterruptDownReward = state.grantInterruptDownReward == true,
		downDurationSec = state.downDurationSec,
		grantProteinRageBuff = state.grantProteinRageBuff == true,
		rageDurationSec = state.rageDurationSec,
		rageExhaustedSec = state.rageExhaustedSec,
	}
end

local function copyProteinBuff(buff: ProteinBuffState): ProteinBuffState
	return {
		phase = buff.phase,
		remainingSec = buff.remainingSec,
		exhaustedSec = buff.exhaustedSec,
		damageMult = buff.damageMult,
		speedMult = buff.speedMult,
	}
end

local function clampTotalReps(value: any, fallback: number): number
	local raw = finiteOr(value, fallback)
	return math.clamp(math.floor(raw), 1, 5)
end

local function resolveActiveConfig(config: ComedyConfig?): ComedyConfig
	if config == nil then
		return copyConfig(DEFAULT_CONFIG)
	end
	return BossGymComedyRules.resolveConfig(config :: any)
end

local function unusedCandidate(scheduler: SchedulerState, pool: { ComedyPatternId }): ComedyPatternId?
	for _, patternId in pool do
		if scheduler.usedPatterns[patternId] ~= true then
			return patternId
		end
	end
	return nil
end

local function unusedCandidates(scheduler: SchedulerState, pool: { ComedyPatternId }): { ComedyPatternId }
	local remaining: { ComedyPatternId } = {}
	for _, patternId in pool do
		if scheduler.usedPatterns[patternId] ~= true then
			table.insert(remaining, patternId)
		end
	end
	return remaining
end

local function doorwayClearance(doorway: ArenaDoorwaySample): number
	local width = DEFAULT_DOORWAY_WIDTH
	if isFinite(doorway.widthStuds) and (doorway.widthStuds :: number) > 0 then
		width = doorway.widthStuds :: number
	end
	return width * 0.5 + DOORWAY_PAD_STUDS
end

local function minObstacleClearance(
	mirrorX: number,
	mirrorZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	mirrorDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - mirrorDist
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				local mirrorGap = dist(mirrorX, mirrorZ, doorway.x, doorway.z) - required
				local standGap = dist(standX, standZ, doorway.x, doorway.z) - required
				if mirrorGap < minClearance then
					minClearance = mirrorGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				local mirrorGap = dist(mirrorX, mirrorZ, circle.x, circle.z) - required
				local standGap = dist(standX, standZ, circle.x, circle.z) - required
				if mirrorGap < minClearance then
					minClearance = mirrorGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	return minClearance
end

local function candidateBlocked(
	mirrorX: number,
	mirrorZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	mirrorDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius - mirrorDist < WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				if
					dist(mirrorX, mirrorZ, doorway.x, doorway.z) < required
					or dist(standX, standZ, doorway.x, doorway.z) < required
				then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				if
					dist(mirrorX, mirrorZ, circle.x, circle.z) < required
					or dist(standX, standZ, circle.x, circle.z) < required
				then
					return true
				end
			end
		end
	end
	return false
end

local function beatTimeSec(beatIndex: number): number
	local zeroBased = beatIndex - 1
	local cycle = math.floor(zeroBased / 2)
	local slot = (zeroBased % 2) + 1
	return cycle * BossGymComedyRules.FLEX_CLIP_LENGTH_SEC + FLEX_VFX_BEATS_SEC[slot]
end

local function emitFlexBeats(state: MirrorState, flexElapsed: number, events: { G02StepEvent })
	while true do
		local nextBeat = beatTimeSec(state.nextBeatIndex)
		if nextBeat <= flexElapsed + BEAT_EPS then
			table.insert(events, "FlexSparkleBeat")
			state.flexBeatCount += 1
			state.nextBeatIndex += 1
		else
			break
		end
	end
end

local function enterFlexing(state: MirrorState, events: { G02StepEvent })
	state.subPhase = "Flexing"
	state.subPhaseElapsed = 0
	state.flexCycleElapsed = 0
	state.nextBeatIndex = 1
	table.insert(events, "FlexStarted")
end

function BossGymComedyRules.getDefaultConfig(): ComedyConfig
	return copyConfig(DEFAULT_CONFIG)
end

function BossGymComedyRules.resolveConfig(overrides: { [string]: any }?): ComedyConfig
	local resolved = copyConfig(DEFAULT_CONFIG)
	if type(overrides) ~= "table" then
		return resolved
	end
	local source = overrides :: { [string]: any }
	resolved.minElapsedSec = finiteOr(source.minElapsedSec, DEFAULT_CONFIG.minElapsedSec)
	resolved.hpGateRatio = finiteOr(source.hpGateRatio, DEFAULT_CONFIG.hpGateRatio)
	resolved.fallbackElapsedSec = finiteOr(source.fallbackElapsedSec, DEFAULT_CONFIG.fallbackElapsedSec)
	resolved.minHpRatio = finiteOr(source.minHpRatio, DEFAULT_CONFIG.minHpRatio)
	resolved.cooldownSec = finiteOr(source.cooldownSec, DEFAULT_CONFIG.cooldownSec)
	resolved.maxPerEncounter = finiteOr(source.maxPerEncounter, DEFAULT_CONFIG.maxPerEncounter)
	resolved.g02MirrorHpRatio = finiteOr(source.g02MirrorHpRatio, DEFAULT_CONFIG.g02MirrorHpRatio)
	resolved.g02SpottedSec = finiteOr(source.g02SpottedSec, DEFAULT_CONFIG.g02SpottedSec)
	resolved.g02RunTimeoutSec = finiteOr(source.g02RunTimeoutSec, DEFAULT_CONFIG.g02RunTimeoutSec)
	resolved.g02FlexDurationSec = finiteOr(source.g02FlexDurationSec, DEFAULT_CONFIG.g02FlexDurationSec)
	resolved.g02ShockFreezeSec = finiteOr(source.g02ShockFreezeSec, DEFAULT_CONFIG.g02ShockFreezeSec)
	resolved.g02ShatterDownSec = finiteOr(source.g02ShatterDownSec, DEFAULT_CONFIG.g02ShatterDownSec)
	resolved.g02TailBreakMult = finiteOr(source.g02TailBreakMult, DEFAULT_CONFIG.g02TailBreakMult)
	resolved.g03TotalReps = clampTotalReps(source.g03TotalReps, DEFAULT_CONFIG.g03TotalReps)
	resolved.g03DropSec = finiteOr(source.g03DropSec, DEFAULT_CONFIG.g03DropSec)
	resolved.g03RunTimeoutSec = finiteOr(source.g03RunTimeoutSec, DEFAULT_CONFIG.g03RunTimeoutSec)
	resolved.g03LegKnockdownMult = finiteOr(source.g03LegKnockdownMult, DEFAULT_CONFIG.g03LegKnockdownMult)
	resolved.g03ToppleThresholdRatio = finiteOr(source.g03ToppleThresholdRatio, DEFAULT_CONFIG.g03ToppleThresholdRatio)
	resolved.g03ToppleFallSec = finiteOr(source.g03ToppleFallSec, DEFAULT_CONFIG.g03ToppleFallSec)
	resolved.g03ToppleDownSec = finiteOr(source.g03ToppleDownSec, DEFAULT_CONFIG.g03ToppleDownSec)
	resolved.g03ExhaustedSec = finiteOr(source.g03ExhaustedSec, DEFAULT_CONFIG.g03ExhaustedSec)
	resolved.g03ShockwaveDamageMult = finiteOr(source.g03ShockwaveDamageMult, DEFAULT_CONFIG.g03ShockwaveDamageMult)
	resolved.g01SpottedSec = finiteOr(source.g01SpottedSec, DEFAULT_CONFIG.g01SpottedSec)
	resolved.g01RunTimeoutSec = finiteOr(source.g01RunTimeoutSec, DEFAULT_CONFIG.g01RunTimeoutSec)
	resolved.g01DrinkDurationSec = finiteOr(source.g01DrinkDurationSec, DEFAULT_CONFIG.g01DrinkDurationSec)
	resolved.g01TargetClearSec = finiteOr(source.g01TargetClearSec, DEFAULT_CONFIG.g01TargetClearSec)
	resolved.g01InterruptDpsSec = finiteOr(source.g01InterruptDpsSec, DEFAULT_CONFIG.g01InterruptDpsSec)
	resolved.g01SpitTakeSec = finiteOr(source.g01SpitTakeSec, DEFAULT_CONFIG.g01SpitTakeSec)
	resolved.g01InterruptDownSec = finiteOr(source.g01InterruptDownSec, DEFAULT_CONFIG.g01InterruptDownSec)
	resolved.g01TossFlexSec = finiteOr(source.g01TossFlexSec, DEFAULT_CONFIG.g01TossFlexSec)
	resolved.g01RageDurationSec = finiteOr(source.g01RageDurationSec, DEFAULT_CONFIG.g01RageDurationSec)
	resolved.g01RageDamageMult = finiteOr(source.g01RageDamageMult, DEFAULT_CONFIG.g01RageDamageMult)
	resolved.g01RageSpeedMult = finiteOr(source.g01RageSpeedMult, DEFAULT_CONFIG.g01RageSpeedMult)
	resolved.g01RageExhaustedSec = finiteOr(source.g01RageExhaustedSec, DEFAULT_CONFIG.g01RageExhaustedSec)
	resolved.g01MaxCombinedSpeedMult = finiteOr(source.g01MaxCombinedSpeedMult, DEFAULT_CONFIG.g01MaxCombinedSpeedMult)
	return resolved
end

function BossGymComedyRules.getCandidatePool(monsterId: number): { ComedyPatternId }
	if monsterId == PILOT_B13 or monsterId == PILOT_B15 then
		return { "G02", "G03", "G01" }
	end
	return {}
end

function BossGymComedyRules.createSchedulerState(monsterId: number): SchedulerState
	return {
		monsterId = monsterId,
		usedCount = 0,
		usedPatterns = {},
		lastEndedAt = nil,
	}
end

function BossGymComedyRules.resetScheduler(monsterId: number): SchedulerState
	return BossGymComedyRules.createSchedulerState(monsterId)
end

function BossGymComedyRules.canSelectComedy(
	scheduler: SchedulerState,
	ctx: ComedySelectContext,
	config: ComedyConfig?
): boolean
	if type(scheduler) ~= "table" or type(ctx) ~= "table" then
		return false
	end
	local active = resolveActiveConfig(config)
	local pool = BossGymComedyRules.getCandidatePool(scheduler.monsterId)
	if unusedCandidate(scheduler, pool) == nil then
		return false
	end
	if not isFinite(scheduler.usedCount) or scheduler.usedCount >= active.maxPerEncounter then
		return false
	end
	if ctx.bossPhase ~= "Idle" then
		return false
	end
	if ctx.introFrozen == true or ctx.hasActiveComedy == true or ctx.hasReadySignatureSlot == true then
		return false
	end
	if not isFinite(ctx.hpRatio) or ctx.hpRatio < 0 or ctx.hpRatio <= active.minHpRatio then
		return false
	end
	if
		scheduler.monsterId == PILOT_B15
		and ctx.hpRatio <= BossGymComedyRules.B15_CLIMAX_HP_THRESHOLD
		and ctx.b15ClimaxConsumed ~= true
	then
		return false
	end
	if not isFinite(ctx.elapsedSec) or ctx.elapsedSec < active.minElapsedSec then
		return false
	end
	if ctx.hpRatio > active.hpGateRatio and ctx.elapsedSec < active.fallbackElapsedSec then
		return false
	end
	if scheduler.lastEndedAt ~= nil then
		if not isFinite(scheduler.lastEndedAt) or not isFinite(ctx.now) then
			return false
		end
		if (ctx.now - (scheduler.lastEndedAt :: number)) < active.cooldownSec then
			return false
		end
	end
	return true
end

function BossGymComedyRules.trySelectComedy(
	scheduler: SchedulerState,
	ctx: ComedySelectContext,
	config: ComedyConfig?
): ComedyPatternId?
	if not BossGymComedyRules.canSelectComedy(scheduler, ctx, config) then
		return nil
	end
	local remaining = unusedCandidates(scheduler, BossGymComedyRules.getCandidatePool(scheduler.monsterId))
	if #remaining == 0 then
		return nil
	end
	if not isFinite(ctx.candidateRoll) then
		return remaining[1]
	end
	local roll = math.clamp(ctx.candidateRoll :: number, 0, CANDIDATE_ROLL_MAX)
	return remaining[math.floor(roll * #remaining) + 1]
end

function BossGymComedyRules.markComedyStarted(scheduler: SchedulerState, patternId: ComedyPatternId): SchedulerState
	local nextState = copyScheduler(scheduler)
	nextState.usedCount += 1
	nextState.usedPatterns[patternId] = true
	return nextState
end

function BossGymComedyRules.markComedyEnded(scheduler: SchedulerState, now: number): SchedulerState
	local nextState = copyScheduler(scheduler)
	if isFinite(now) then
		nextState.lastEndedAt = now
	end
	return nextState
end

function BossGymComedyRules.computeStandOffset(bossScale: number?): number
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round(11 * scale + 3), 8, 24)
end

function BossGymComedyRules.computeMirrorScale(bossScale: number?): number
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.max(1.4, math.round(15 * scale) / 10)
end

function BossGymComedyRules.computeMirrorMaxHp(scaledBossMaxHp: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(scaledBossMaxHp) or scaledBossMaxHp <= 0 then
		return BossGymComedyRules.MIN_MIRROR_HP
	end
	return math.max(BossGymComedyRules.MIN_MIRROR_HP, math.floor(scaledBossMaxHp * active.g02MirrorHpRatio + 0.5))
end

function BossGymComedyRules.resolveMirrorPlacement(ctx: MirrorPlacementContext): MirrorPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local mirrorDist = arenaRadius * BossGymComedyRules.MIRROR_DIST_RATIO
	local standOffset = BossGymComedyRules.computeStandOffset(ctx.bossScale)
	local mirrorScale = BossGymComedyRules.computeMirrorScale(ctx.bossScale)
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: MirrorPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local mirrorX = ctx.arenaCenterX + math.cos(angle) * mirrorDist
		local mirrorZ = ctx.arenaCenterZ + math.sin(angle) * mirrorDist
		local toCenterX = ctx.arenaCenterX - mirrorX
		local toCenterZ = ctx.arenaCenterZ - mirrorZ
		local toCenterLen = math.sqrt(toCenterX * toCenterX + toCenterZ * toCenterZ)
		if toCenterLen <= 1e-9 then
			continue
		end
		local mirrorFaceX = toCenterX / toCenterLen
		local mirrorFaceZ = toCenterZ / toCenterLen
		local standX = mirrorX + mirrorFaceX * standOffset
		local standZ = mirrorZ + mirrorFaceZ * standOffset
		if
			candidateBlocked(
				mirrorX,
				mirrorZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				mirrorDist,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				mirrorX = mirrorX,
				mirrorZ = mirrorZ,
				mirrorFaceX = mirrorFaceX,
				mirrorFaceZ = mirrorFaceZ,
				mirrorScale = mirrorScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -mirrorFaceX,
				bossFaceZ = -mirrorFaceZ,
				standOffsetStuds = standOffset,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = minObstacleClearance(
				mirrorX,
				mirrorZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				mirrorDist,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if candidate.bossStandDist >= PREFERRED_DIST_MIN and candidate.bossStandDist <= PREFERRED_DIST_MAX then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.createMirrorState(
	instanceId: number,
	placement: MirrorPlacement,
	mirrorMaxHp: number,
	tailBroken: boolean,
	startedAt: number,
	_config: ComedyConfig?
): MirrorState
	local maxHp = BossGymComedyRules.MIN_MIRROR_HP
	if isFinite(mirrorMaxHp) and mirrorMaxHp > 0 then
		maxHp = mirrorMaxHp
	end
	local startTime = finiteOr(startedAt, 0)
	local alreadyBroken = tailBroken == true
	return {
		patternId = "G02",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "Spotted",
		startedAt = startTime,
		subPhaseElapsed = 0,
		mirrorX = finiteOr(placement.mirrorX, 0),
		mirrorZ = finiteOr(placement.mirrorZ, 0),
		mirrorFaceX = finiteOr(placement.mirrorFaceX, 0),
		mirrorFaceZ = finiteOr(placement.mirrorFaceZ, -1),
		mirrorScale = finiteOr(placement.mirrorScale, 1.4),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		mirrorHp = maxHp,
		mirrorMaxHp = maxHp,
		tailAlreadyBrokenAtStart = alreadyBroken,
		showTailHint = not alreadyBroken,
		flexCycleElapsed = 0,
		nextBeatIndex = 1,
		flexBeatCount = 0,
		resolved = false,
		grantMirrorDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepMirror(
	state: MirrorState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (MirrorState, { G02StepEvent })
	local nextState = copyMirror(state)
	local events: { G02StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)

	local guard = 0
	while guard < 16 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "Spotted" then
			local need = active.g02SpottedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToMirror"
				nextState.subPhaseElapsed = 0
				table.insert(events, "RunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToMirror" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.MIRROR_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterFlexing(nextState, events)
			else
				local need = active.g02RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterFlexing(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Flexing" then
			local need = active.g02FlexDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.subPhaseElapsed += step
				nextState.flexCycleElapsed += step
				emitFlexBeats(nextState, nextState.flexCycleElapsed, events)
				remaining = math.max(0, remaining - step)
				nextState.subPhase = "Resolved_Expired"
				nextState.resolved = true
				nextState.grantMirrorDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "MirrorExpired")
			else
				nextState.subPhaseElapsed += remaining
				nextState.flexCycleElapsed += remaining
				emitFlexBeats(nextState, nextState.flexCycleElapsed, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "ShockFreeze" then
			local need = active.g02ShockFreezeSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_MirrorShattered"
				nextState.subPhaseElapsed = active.g02ShockFreezeSec
				nextState.resolved = true
				nextState.grantMirrorDownReward = true
				nextState.downDurationSec = active.g02ShatterDownSec
				table.insert(events, "MirrorShatterKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.damageMirror(state: MirrorState, damage: number): (MirrorState, boolean)
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState, false
	end
	if
		nextState.subPhase ~= "Spotted"
		and nextState.subPhase ~= "RunningToMirror"
		and nextState.subPhase ~= "Flexing"
	then
		return nextState, false
	end
	if not isFinite(damage) or damage <= 0 then
		return nextState, false
	end
	nextState.mirrorHp = math.max(0, nextState.mirrorHp - damage)
	if nextState.mirrorHp <= 0 then
		nextState.mirrorHp = 0
		nextState.subPhase = "ShockFreeze"
		nextState.subPhaseElapsed = 0
		return nextState, true
	end
	return nextState, false
end

function BossGymComedyRules.onBossTailBroken(state: MirrorState): (MirrorState, boolean)
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantMirrorDownReward = false
	nextState.showTailHint = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelMirror(state: MirrorState): MirrorState
	local nextState = copyMirror(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantMirrorDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.getTailBreakMultiplier(
	state: ActiveComedyState?,
	tailBroken: boolean,
	config: ComedyConfig?
): number
	if state == nil then
		return 1.0
	end
	if state.patternId ~= "G02" then
		return 1.0
	end
	local mirrorState = state :: MirrorState
	if mirrorState.subPhase ~= "Flexing" then
		return 1.0
	end
	if tailBroken == true or mirrorState.tailAlreadyBrokenAtStart == true then
		return 1.0
	end
	local active = resolveActiveConfig(config)
	return active.g02TailBreakMult
end

function BossGymComedyRules.isTerminal(state: ActiveComedyState?): boolean
	if state == nil then
		return false
	end
	return state.subPhase == "Resolved_MirrorShattered"
		or state.subPhase == "Resolved_Expired"
		or state.subPhase == "Resolved_Toppled"
		or state.subPhase == "Resolved_Completed"
		or state.subPhase == "Resolved_Interrupted"
		or state.subPhase == "Resolved_Enraged"
		or state.subPhase == "Cancelled_TailBroken"
		or state.subPhase == "Cancelled_Aborted"
end

local function barbellPointBlockedByDoorways(x: number, z: number, doorways: { ArenaDoorwaySample }?): boolean
	if type(doorways) ~= "table" then
		return false
	end
	for _, doorway in doorways do
		if isFinite(doorway.x) and isFinite(doorway.z) then
			if dist(x, z, doorway.x, doorway.z) < doorwayClearance(doorway) then
				return true
			end
		end
	end
	return false
end

local function barbellPointBlockedByCircles(x: number, z: number, forbiddenCircles: { ForbiddenCircle }?): boolean
	if type(forbiddenCircles) ~= "table" then
		return false
	end
	for _, circle in forbiddenCircles do
		if isFinite(circle.x) and isFinite(circle.z) then
			local radius = 0
			if isFinite(circle.radius) then
				radius = math.max(0, circle.radius)
			end
			if dist(x, z, circle.x, circle.z) < radius + FORBIDDEN_PAD_STUDS then
				return true
			end
		end
	end
	return false
end

local function barbellCandidateBlocked(
	barbellX: number,
	barbellZ: number,
	leftX: number,
	leftZ: number,
	rightX: number,
	rightZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius <= 0 then
		return true
	end
	if dist(leftX, leftZ, arenaCenterX, arenaCenterZ) > arenaRadius - BARBELL_WALL_CLEARANCE_STUDS then
		return true
	end
	if dist(rightX, rightZ, arenaCenterX, arenaCenterZ) > arenaRadius - BARBELL_WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	local points = {
		{ barbellX, barbellZ },
		{ leftX, leftZ },
		{ rightX, rightZ },
		{ standX, standZ },
	}
	for _, point in points do
		if barbellPointBlockedByDoorways(point[1], point[2], doorways) then
			return true
		end
		if barbellPointBlockedByCircles(point[1], point[2], forbiddenCircles) then
			return true
		end
	end
	return false
end

local function barbellMinClearance(
	barbellX: number,
	barbellZ: number,
	leftX: number,
	leftZ: number,
	rightX: number,
	rightZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = (arenaRadius - BARBELL_WALL_CLEARANCE_STUDS) - dist(leftX, leftZ, arenaCenterX, arenaCenterZ)
	local rightWall = (arenaRadius - BARBELL_WALL_CLEARANCE_STUDS) - dist(rightX, rightZ, arenaCenterX, arenaCenterZ)
	if rightWall < minClearance then
		minClearance = rightWall
	end
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	local points = {
		{ barbellX, barbellZ },
		{ leftX, leftZ },
		{ rightX, rightZ },
		{ standX, standZ },
	}
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				for _, point in points do
					local gap = dist(point[1], point[2], doorway.x, doorway.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				for _, point in points do
					local gap = dist(point[1], point[2], circle.x, circle.z) - required
					if gap < minClearance then
						minClearance = gap
					end
				end
			end
		end
	end
	return minClearance
end

local function emitSquatBeat(state: SquatState, events: { G03StepEvent })
	if state.repShockwaveFired then
		return
	end
	if state.repElapsed + BEAT_EPS < BossGymComedyRules.SQUAT_BOTTOM_SEC then
		return
	end
	state.repShockwaveFired = true
	if state.repIndex < state.totalReps then
		state.shockwavesEmitted += 1
		table.insert(events, "SquatShockwave")
	else
		state.finisherEmitted = true
		table.insert(events, "SquatFinisherSlam")
	end
end

local function enterSquatting(state: SquatState, events: { G03StepEvent })
	state.subPhase = "Squatting"
	state.subPhaseElapsed = 0
	state.repIndex = 1
	state.platePairs = 1
	state.repElapsed = 0
	state.repShockwaveFired = false
	table.insert(events, "SquatLiftStarted")
	table.insert(events, "SquatRepStarted")
end

function BossGymComedyRules.computeBarbellScale(bossScale: number?, monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.24
	end
	if monsterId == PILOT_B15 then
		return 0.78
	end
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round((1.02 * scale - 0.09) * 100) / 100, 0.65, 1.80)
end

function BossGymComedyRules.computeBarbellRestY(floorY: number, platePairs: number, barbellScale: number): number
	local idx = math.clamp(math.floor(finiteOr(platePairs, 1)), 1, 5)
	local safeScale = if isFinite(barbellScale) and barbellScale > 0 then barbellScale else 1
	return finiteOr(floorY, 0)
		+ BossGymComedyRules.BARBELL_PLATE_RADII[idx] * safeScale
		+ BossGymComedyRules.BARBELL_FLOOR_LIFT_MARGIN
end

function BossGymComedyRules.computeSquatToppleThreshold(baseKnockdownThreshold: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(baseKnockdownThreshold) or baseKnockdownThreshold <= 0 then
		return BossGymComedyRules.MIN_TOPPLE_THRESHOLD
	end
	return math.max(BossGymComedyRules.MIN_TOPPLE_THRESHOLD, baseKnockdownThreshold * active.g03ToppleThresholdRatio)
end

function BossGymComedyRules.resolveBarbellPlacement(ctx: BarbellPlacementContext): BarbellPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local barbellDist = arenaRadius * BossGymComedyRules.BARBELL_DIST_RATIO
	local barbellScale = BossGymComedyRules.computeBarbellScale(ctx.bossScale, ctx.monsterId)
	local halfLen = BossGymComedyRules.BARBELL_BASE_HALF_LENGTH_STUDS * barbellScale
	local standOffset = BossGymComedyRules.BARBELL_STAND_OFFSET_STUDS
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: BarbellPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local barbellX = ctx.arenaCenterX + math.cos(angle) * barbellDist
		local barbellZ = ctx.arenaCenterZ + math.sin(angle) * barbellDist
		local inwardX = -math.cos(angle)
		local inwardZ = -math.sin(angle)
		local barAxisX = -math.sin(angle)
		local barAxisZ = math.cos(angle)
		local leftX = barbellX - barAxisX * halfLen
		local leftZ = barbellZ - barAxisZ * halfLen
		local rightX = barbellX + barAxisX * halfLen
		local rightZ = barbellZ + barAxisZ * halfLen
		local standX = barbellX + inwardX * standOffset
		local standZ = barbellZ + inwardZ * standOffset
		if
			barbellCandidateBlocked(
				barbellX,
				barbellZ,
				leftX,
				leftZ,
				rightX,
				rightZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				barbellX = barbellX,
				barbellZ = barbellZ,
				barAxisX = barAxisX,
				barAxisZ = barAxisZ,
				barbellScale = barbellScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -inwardX,
				bossFaceZ = -inwardZ,
				standOffsetStuds = standOffset,
				halfLengthStuds = halfLen,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = barbellMinClearance(
				barbellX,
				barbellZ,
				leftX,
				leftZ,
				rightX,
				rightZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossStandDist >= BARBELL_PREFERRED_DIST_MIN
			and candidate.bossStandDist <= BARBELL_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - BARBELL_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - BARBELL_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.getSquatWaveProfile(
	repIndex: number,
	totalReps: number?,
	config: ComedyConfig?
): SquatWaveProfile
	local active = resolveActiveConfig(config)
	local safeTotal = math.clamp(math.floor(finiteOr(totalReps, active.g03TotalReps)), 1, 5)
	local safeRep = math.clamp(math.floor(finiteOr(repIndex, 1)), 1, safeTotal)
	local baseMult = active.g03ShockwaveDamageMult
	if safeRep == safeTotal then
		return {
			tier = "Finisher",
			ringSpeed = 38,
			damageMult = baseMult * 1.6,
			telegraphLeadSec = 0.90,
			defenseTag = "JumpOrDodge",
			isFinisher = true,
		}
	end
	if safeRep <= 2 then
		return {
			tier = "Slow",
			ringSpeed = 24,
			damageMult = baseMult,
			telegraphLeadSec = 0.90,
			defenseTag = "JumpOrDodge",
			isFinisher = false,
		}
	end
	return {
		tier = "Fast",
		ringSpeed = 34,
		damageMult = baseMult * 1.18,
		telegraphLeadSec = 0.70,
		defenseTag = "JumpOrDodge",
		isFinisher = false,
	}
end

function BossGymComedyRules.createSquatState(
	instanceId: number,
	placement: BarbellPlacement,
	baseKnockdownThreshold: number,
	startedAt: number,
	config: ComedyConfig?
): SquatState
	local active = resolveActiveConfig(config)
	return {
		patternId = "G03",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "BarbellDrop",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		barbellX = finiteOr(placement.barbellX, 0),
		barbellZ = finiteOr(placement.barbellZ, 0),
		barAxisX = finiteOr(placement.barAxisX, 1),
		barAxisZ = finiteOr(placement.barAxisZ, 0),
		barbellScale = finiteOr(placement.barbellScale, 1),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		repIndex = 0,
		totalReps = active.g03TotalReps,
		platePairs = 1,
		repElapsed = 0,
		repShockwaveFired = false,
		shockwavesEmitted = 0,
		finisherEmitted = false,
		legBuildup = 0,
		legToppleThreshold = BossGymComedyRules.computeSquatToppleThreshold(baseKnockdownThreshold, active),
		resolved = false,
		grantToppleDownReward = false,
		downDurationSec = 0,
	}
end

function BossGymComedyRules.stepSquat(
	state: SquatState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (SquatState, { G03StepEvent })
	local nextState = copySquat(state)
	local events: { G03StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)
	local clipLength = BossGymComedyRules.SQUAT_CLIP_LENGTH_SEC

	local guard = 0
	while guard < 32 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "BarbellDrop" then
			local need = active.g03DropSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToBarbell"
				nextState.subPhaseElapsed = 0
				table.insert(events, "SquatRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToBarbell" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.BARBELL_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterSquatting(nextState, events)
			else
				local need = active.g03RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterSquatting(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Squatting" then
			emitSquatBeat(nextState, events)
			local need = clipLength - nextState.repElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.repElapsed += step
				nextState.subPhaseElapsed += step
				emitSquatBeat(nextState, events)
				remaining = math.max(0, remaining - step)
				if nextState.repIndex < nextState.totalReps then
					nextState.repIndex += 1
					nextState.platePairs = math.clamp(nextState.repIndex, 1, 5)
					nextState.repElapsed = 0
					nextState.repShockwaveFired = false
					table.insert(events, "SquatRepStarted")
				else
					nextState.subPhase = "Exhausted"
					nextState.subPhaseElapsed = 0
					table.insert(events, "SquatExhaustedStarted")
				end
			else
				nextState.repElapsed += remaining
				nextState.subPhaseElapsed += remaining
				emitSquatBeat(nextState, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "Exhausted" then
			local need = active.g03ExhaustedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Completed"
				nextState.resolved = true
				nextState.grantToppleDownReward = false
				nextState.downDurationSec = 0
				table.insert(events, "SquatCompleted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "ToppleFall" then
			local need = active.g03ToppleFallSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Toppled"
				nextState.subPhaseElapsed = active.g03ToppleFallSec
				nextState.resolved = true
				nextState.grantToppleDownReward = true
				nextState.downDurationSec = active.g03ToppleDownSec
				table.insert(events, "SquatToppleKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.isInSquatVulnerabilityWindow(state: SquatState?): boolean
	if state == nil or state.resolved == true or state.subPhase ~= "Squatting" then
		return false
	end
	return state.repElapsed >= BossGymComedyRules.SQUAT_WINDOW_START_SEC
		and state.repElapsed < BossGymComedyRules.SQUAT_WINDOW_END_SEC
end

function BossGymComedyRules.getSquatKnockdownMultiplier(state: SquatState?, config: ComedyConfig?): number
	if BossGymComedyRules.isInSquatVulnerabilityWindow(state) then
		local active = resolveActiveConfig(config)
		return active.g03LegKnockdownMult
	end
	return 1.0
end

function BossGymComedyRules.applySquatKnockdownBuildup(
	state: SquatState,
	rawKnockdownDamage: number,
	config: ComedyConfig?
): (SquatState, boolean, number)
	local nextState = copySquat(state)
	if nextState.resolved or nextState.subPhase ~= "Squatting" then
		return nextState, false, 0
	end
	if not isFinite(rawKnockdownDamage) or rawKnockdownDamage <= 0 then
		return nextState, false, 0
	end
	local applied = rawKnockdownDamage * BossGymComedyRules.getSquatKnockdownMultiplier(nextState, config)
	nextState.legBuildup = math.min(nextState.legToppleThreshold, nextState.legBuildup + applied)
	if nextState.legBuildup >= nextState.legToppleThreshold then
		nextState.subPhase = "ToppleFall"
		nextState.subPhaseElapsed = 0
		return nextState, true, applied
	end
	return nextState, false, applied
end

function BossGymComedyRules.onSquatBossTailBroken(state: SquatState): (SquatState, boolean)
	local nextState = copySquat(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelSquat(state: SquatState): SquatState
	local nextState = copySquat(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantToppleDownReward = false
	nextState.downDurationSec = 0
	return nextState
end

export type MirrorVfxCounts = {
	sparkleHearts: number,
	shatterShards: number,
}

local HIGH_PRIORITY_CALLOUTS: { [string]: boolean } = {
	BossClimaxCombo = true,
	BossPartBreak = true,
	BossTimerExpired = true,
}

local LOW_PRIORITY_COMEDY_CALLOUTS: { [string]: boolean } = {
	BossG02Mirror = true,
	BossG02MirrorNoTail = true,
	BossG03Squat = true,
	BossG03FinalRep = true,
	BossG03Exhausted = true,
	BossG01Protein = true,
	BossG01Drink = true,
	BossG01Rage = true,
	BossG01Exhausted = true,
}

-- Returns false when an incoming low-priority comedy callout
-- (BossG02Mirror / BossG02MirrorNoTail / BossG03Squat / BossG03FinalRep / BossG03Exhausted
-- / BossG01Protein / BossG01Drink / BossG01Rage / BossG01Exhausted)
-- would overwrite a higher-priority active callout (BossClimaxCombo, BossPartBreak, BossTimerExpired).
-- BossG02Shatter, BossG03Topple, and BossG01Interrupt remain allowed to preempt.
function BossGymComedyRules.shouldPreemptCallout(activeName: string?, incomingName: string): boolean
	if type(incomingName) ~= "string" or incomingName == "" then
		return false
	end
	if activeName == nil or activeName == "" then
		return true
	end
	if LOW_PRIORITY_COMEDY_CALLOUTS[incomingName] == true and HIGH_PRIORITY_CALLOUTS[activeName] == true then
		return false
	end
	return true
end

-- Normal: { sparkleHearts = 6, shatterShards = 12 }; reducedVfx = true: { sparkleHearts = 3, shatterShards = 6 }.
function BossGymComedyRules.resolveMirrorVfxCounts(reducedVfx: boolean?): MirrorVfxCounts
	if reducedVfx == true then
		return {
			sparkleHearts = 3,
			shatterShards = 6,
		}
	end
	return {
		sparkleHearts = 6,
		shatterShards = 12,
	}
end

export type SquatVfxCounts = {
	sweatDrops: number,
	scatterPlates: number,
}

-- Normal: { sweatDrops = 6, scatterPlates = math.clamp(pairs * 2, 2, 10) }
-- reducedVfx = true: { sweatDrops = 3, scatterPlates = math.clamp(pairs, 1, 5) }
-- Non-finite or nil platePairs defaults to 1.
function BossGymComedyRules.resolveSquatVfxCounts(reducedVfx: boolean?, platePairs: number?): SquatVfxCounts
	local pairCount = 1
	if isFinite(platePairs) then
		pairCount = platePairs :: number
	end
	if reducedVfx == true then
		return {
			sweatDrops = 3,
			scatterPlates = math.clamp(pairCount, 1, 5),
		}
	end
	return {
		sweatDrops = 6,
		scatterPlates = math.clamp(pairCount * 2, 2, 10),
	}
end

export type ProteinVfxCounts = {
	spitDroplets: number,
	gulpSplashes: number,
	chaseDustPuffs: number,
}

-- Normal: { spitDroplets = 10, gulpSplashes = 4, chaseDustPuffs = 5 }
-- reducedVfx = true: { spitDroplets = 5, gulpSplashes = 2, chaseDustPuffs = 2 }
function BossGymComedyRules.resolveProteinVfxCounts(reducedVfx: boolean?): ProteinVfxCounts
	if reducedVfx == true then
		return {
			spitDroplets = 5,
			gulpSplashes = 2,
			chaseDustPuffs = 2,
		}
	end
	return {
		spitDroplets = 10,
		gulpSplashes = 4,
		chaseDustPuffs = 5,
	}
end

local function wrapDrinkCycle(elapsed: number): number
	local length = BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC
	if length <= 0 then
		return 0
	end
	local wrapped = elapsed % length
	if wrapped < 0 then
		wrapped += length
	end
	if wrapped >= length then
		return 0
	end
	return wrapped
end

local function proteinGulpTimeSec(beatIndex: number): number
	local zeroBased = beatIndex - 1
	local cycle = math.floor(zeroBased / 2)
	local slot = (zeroBased % 2) + 1
	return cycle * BossGymComedyRules.PROTEIN_DRINK_CLIP_LENGTH_SEC + BossGymComedyRules.PROTEIN_GULP_BEATS_SEC[slot]
end

local function emitProteinGulps(
	state: ProteinState,
	drinkElapsed: number,
	durationSec: number,
	events: { G01StepEvent }
)
	while true do
		local nextBeat = proteinGulpTimeSec(state.nextGulpBeatIndex)
		if nextBeat <= drinkElapsed + BEAT_EPS and nextBeat < durationSec then
			table.insert(events, "ProteinGulpBeat")
			state.gulpBeatCount += 1
			state.nextGulpBeatIndex += 1
		else
			break
		end
	end
end

local function applyProteinLiquid(
	state: ProteinState,
	drinkElapsed: number,
	durationSec: number,
	events: { G01StepEvent }
)
	local nextLiquid = BossGymComedyRules.computeProteinLiquidStage(drinkElapsed, durationSec)
	if nextLiquid < state.liquidStage then
		state.liquidStage = nextLiquid
		table.insert(events, "ProteinLiquidDrained")
	end
end

local function enterDrinking(state: ProteinState, events: { G01StepEvent })
	state.subPhase = "Drinking"
	state.subPhaseElapsed = 0
	state.liquidStage = BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE
	state.drinkCycleElapsed = 0
	state.nextGulpBeatIndex = 1
	table.insert(events, "ProteinDrinkStarted")
end

local function shakerCandidateBlocked(
	shakerX: number,
	shakerZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): boolean
	if arenaRadius <= 0 then
		return true
	end
	if dist(shakerX, shakerZ, arenaCenterX, arenaCenterZ) > arenaRadius - WALL_CLEARANCE_STUDS then
		return true
	end
	if not (dist(standX, standZ, arenaCenterX, arenaCenterZ) < arenaRadius - STAND_INSET_STUDS) then
		return true
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				if
					dist(shakerX, shakerZ, doorway.x, doorway.z) < required
					or dist(standX, standZ, doorway.x, doorway.z) < required
				then
					return true
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				if
					dist(shakerX, shakerZ, circle.x, circle.z) < required
					or dist(standX, standZ, circle.x, circle.z) < required
				then
					return true
				end
			end
		end
	end
	return false
end

local function shakerMinClearance(
	shakerX: number,
	shakerZ: number,
	standX: number,
	standZ: number,
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	shakerDist: number,
	doorways: { ArenaDoorwaySample }?,
	forbiddenCircles: { ForbiddenCircle }?
): number
	local minClearance = arenaRadius - shakerDist
	local standWall = (arenaRadius - STAND_INSET_STUDS) - dist(standX, standZ, arenaCenterX, arenaCenterZ)
	if standWall < minClearance then
		minClearance = standWall
	end
	if type(doorways) == "table" then
		for _, doorway in doorways do
			if isFinite(doorway.x) and isFinite(doorway.z) then
				local required = doorwayClearance(doorway)
				local shakerGap = dist(shakerX, shakerZ, doorway.x, doorway.z) - required
				local standGap = dist(standX, standZ, doorway.x, doorway.z) - required
				if shakerGap < minClearance then
					minClearance = shakerGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	if type(forbiddenCircles) == "table" then
		for _, circle in forbiddenCircles do
			if isFinite(circle.x) and isFinite(circle.z) then
				local radius = 0
				if isFinite(circle.radius) then
					radius = math.max(0, circle.radius)
				end
				local required = radius + FORBIDDEN_PAD_STUDS
				local shakerGap = dist(shakerX, shakerZ, circle.x, circle.z) - required
				local standGap = dist(standX, standZ, circle.x, circle.z) - required
				if shakerGap < minClearance then
					minClearance = shakerGap
				end
				if standGap < minClearance then
					minClearance = standGap
				end
			end
		end
	end
	return minClearance
end

function BossGymComedyRules.computeShakerScale(bossScale: number?, monsterId: number?): number
	if monsterId == PILOT_B13 then
		return 1.29
	end
	if monsterId == PILOT_B15 then
		return 0.92
	end
	local scale = finiteOr(bossScale, DEFAULT_BOSS_SCALE)
	return math.clamp(math.round((0.92 + (scale - 0.85) * 0.37 / 0.45) * 100) / 100, 0.92, 1.29)
end

function BossGymComedyRules.computeShakerRestY(floorY: number, shakerScale: number): number
	local safeScale = if isFinite(shakerScale) and shakerScale > 0 then shakerScale else 1
	return finiteOr(floorY, 0) + BossGymComedyRules.SHAKER_REST_OFFSET_Y * safeScale
end

function BossGymComedyRules.getShakerGripSpec(monsterId: number?): ShakerGripSpec
	if monsterId == PILOT_B15 then
		return {
			posX = 0,
			posY = 0.19,
			posZ = 1.36,
			rotXDeg = -31.10,
			rotYDeg = 62.22,
			rotZDeg = 63.14,
			isOverride = true,
		}
	end
	return {
		posX = 0,
		posY = 0.17,
		posZ = 0.69,
		rotXDeg = -25.85,
		rotYDeg = 57.83,
		rotZDeg = 57.40,
		isOverride = false,
	}
end

function BossGymComedyRules.computeProteinInterruptThreshold(scaledBossMaxHp: number, config: ComedyConfig?): number
	local active = resolveActiveConfig(config)
	if not isFinite(scaledBossMaxHp) or scaledBossMaxHp <= 0 then
		return BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE
	end
	local clearSec = active.g01TargetClearSec
	if not isFinite(clearSec) or clearSec <= 0 then
		clearSec = DEFAULT_CONFIG.g01TargetClearSec
	end
	local refPartyDps = scaledBossMaxHp / clearSec
	local raw = math.ceil(refPartyDps * active.g01InterruptDpsSec)
	return math.max(BossGymComedyRules.MIN_PROTEIN_INTERRUPT_DAMAGE, raw)
end

function BossGymComedyRules.computeProteinLiquidStage(elapsedSec: number, durationSec: number): number
	if not isFinite(durationSec) or durationSec <= 0 then
		return 0
	end
	local progress = math.clamp(finiteOr(elapsedSec, 0) / durationSec, 0, 1)
	if progress + BEAT_EPS >= 1 then
		return 0
	end
	return BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE
		- math.floor(progress * BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE)
end

function BossGymComedyRules.resolveShakerPlacement(ctx: ShakerPlacementContext): ShakerPlacement?
	if type(ctx) ~= "table" then
		return nil
	end
	if
		not isFinite(ctx.arenaCenterX)
		or not isFinite(ctx.arenaCenterZ)
		or not isFinite(ctx.arenaRadius)
		or not isFinite(ctx.bossX)
		or not isFinite(ctx.bossZ)
		or ctx.arenaRadius <= 0
	then
		return nil
	end

	local arenaRadius = ctx.arenaRadius
	local shakerDist = arenaRadius * BossGymComedyRules.SHAKER_DIST_RATIO
	local shakerScale = BossGymComedyRules.computeShakerScale(ctx.bossScale, ctx.monsterId)
	local standOffset = BossGymComedyRules.SHAKER_STAND_OFFSET_STUDS
	local baseAngle = finiteOr(ctx.baseAngleRad, 0)
	local doorways = ctx.doorways
	local forbiddenCircles = ctx.forbiddenCircles

	type Candidate = {
		index: number,
		placement: ShakerPlacement,
		bossStandDist: number,
		minClearance: number,
	}

	local valid: { Candidate } = {}
	for i = 0, ANGLE_SAMPLES - 1 do
		local angle = baseAngle + i * (TWO_PI / ANGLE_SAMPLES)
		local shakerX = ctx.arenaCenterX + math.cos(angle) * shakerDist
		local shakerZ = ctx.arenaCenterZ + math.sin(angle) * shakerDist
		local inwardX = -math.cos(angle)
		local inwardZ = -math.sin(angle)
		local standX = shakerX + inwardX * standOffset
		local standZ = shakerZ + inwardZ * standOffset
		if
			shakerCandidateBlocked(
				shakerX,
				shakerZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				doorways,
				forbiddenCircles
			)
		then
			continue
		end
		table.insert(valid, {
			index = i,
			placement = {
				shakerX = shakerX,
				shakerZ = shakerZ,
				shakerScale = shakerScale,
				standX = standX,
				standZ = standZ,
				bossFaceX = -inwardX,
				bossFaceZ = -inwardZ,
				standOffsetStuds = standOffset,
			},
			bossStandDist = dist(ctx.bossX, ctx.bossZ, standX, standZ),
			minClearance = shakerMinClearance(
				shakerX,
				shakerZ,
				standX,
				standZ,
				ctx.arenaCenterX,
				ctx.arenaCenterZ,
				arenaRadius,
				shakerDist,
				doorways,
				forbiddenCircles
			),
		})
	end

	if #valid == 0 then
		return nil
	end

	local preferred: { Candidate } = {}
	for _, candidate in valid do
		if
			candidate.bossStandDist >= SHAKER_PREFERRED_DIST_MIN
			and candidate.bossStandDist <= SHAKER_PREFERRED_DIST_MAX
		then
			table.insert(preferred, candidate)
		end
	end

	local chosen: Candidate? = nil
	if #preferred > 0 then
		for _, candidate in preferred do
			local replace = chosen == nil
			if chosen ~= nil then
				local bestDelta = math.abs(chosen.bossStandDist - SHAKER_PREFERRED_DIST_TARGET)
				local candDelta = math.abs(candidate.bossStandDist - SHAKER_PREFERRED_DIST_TARGET)
				replace = candDelta < bestDelta - 1e-9
					or (math.abs(candDelta - bestDelta) <= 1e-9 and candidate.index < chosen.index)
			end
			if replace then
				chosen = candidate
			end
		end
	else
		for _, candidate in valid do
			local replace = chosen == nil
			if chosen ~= nil then
				replace = candidate.minClearance > chosen.minClearance + 1e-9
					or (
						math.abs(candidate.minClearance - chosen.minClearance) <= 1e-9
						and candidate.index < chosen.index
					)
			end
			if replace then
				chosen = candidate
			end
		end
	end

	if chosen == nil then
		return nil
	end
	return chosen.placement
end

function BossGymComedyRules.createProteinState(
	instanceId: number,
	placement: ShakerPlacement,
	scaledBossMaxHp: number,
	startedAt: number,
	config: ComedyConfig?
): ProteinState
	local active = resolveActiveConfig(config)
	return {
		patternId = "G01",
		instanceId = if isFinite(instanceId) then instanceId else 0,
		subPhase = "Spotted",
		startedAt = finiteOr(startedAt, 0),
		subPhaseElapsed = 0,
		shakerX = finiteOr(placement.shakerX, 0),
		shakerZ = finiteOr(placement.shakerZ, 0),
		shakerScale = finiteOr(placement.shakerScale, 1),
		standX = finiteOr(placement.standX, 0),
		standZ = finiteOr(placement.standZ, 0),
		bossFaceX = finiteOr(placement.bossFaceX, 0),
		bossFaceZ = finiteOr(placement.bossFaceZ, 1),
		liquidStage = BossGymComedyRules.SHAKER_LIQUID_MAX_STAGE,
		drinkCycleElapsed = 0,
		nextGulpBeatIndex = 1,
		gulpBeatCount = 0,
		damageDealt = 0,
		interruptThreshold = BossGymComedyRules.computeProteinInterruptThreshold(scaledBossMaxHp, active),
		tossReleased = false,
		resolved = false,
		grantInterruptDownReward = false,
		downDurationSec = 0,
		grantProteinRageBuff = false,
		rageDurationSec = 0,
		rageExhaustedSec = 0,
	}
end

function BossGymComedyRules.stepProtein(
	state: ProteinState,
	dt: number,
	bossX: number,
	bossZ: number,
	config: ComedyConfig?
): (ProteinState, { G01StepEvent })
	local nextState = copyProtein(state)
	local events: { G01StepEvent } = {}
	if nextState.resolved or BossGymComedyRules.isTerminal(nextState) then
		return nextState, events
	end

	local active = resolveActiveConfig(config)
	local remaining = 0
	if isFinite(dt) and dt > 0 then
		remaining = dt
	end
	local safeBossX = finiteOr(bossX, nextState.standX)
	local safeBossZ = finiteOr(bossZ, nextState.standZ)

	local guard = 0
	while guard < 32 do
		guard += 1
		if nextState.resolved then
			break
		end

		if nextState.subPhase == "Spotted" then
			local need = active.g01SpottedSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "RunningToShaker"
				nextState.subPhaseElapsed = 0
				table.insert(events, "ProteinRunStarted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "RunningToShaker" then
			local arrived = dist(safeBossX, safeBossZ, nextState.standX, nextState.standZ)
				<= BossGymComedyRules.SHAKER_ARRIVAL_TOLERANCE_STUDS
			if arrived then
				enterDrinking(nextState, events)
			else
				local need = active.g01RunTimeoutSec - nextState.subPhaseElapsed
				if remaining + BEAT_EPS >= need then
					remaining = math.max(0, remaining - math.max(0, need))
					enterDrinking(nextState, events)
				else
					nextState.subPhaseElapsed += remaining
					remaining = 0
					break
				end
			end
		elseif nextState.subPhase == "Drinking" then
			local need = active.g01DrinkDurationSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				local step = math.max(0, need)
				nextState.subPhaseElapsed += step
				nextState.drinkCycleElapsed = wrapDrinkCycle(nextState.drinkCycleElapsed + step)
				emitProteinGulps(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				remaining = math.max(0, remaining - step)
				nextState.liquidStage = 0
				nextState.subPhase = "TossAndFlex"
				nextState.subPhaseElapsed = 0
				nextState.tossReleased = false
				table.insert(events, "ProteinDrinkCompleted")
			else
				nextState.subPhaseElapsed += remaining
				nextState.drinkCycleElapsed = wrapDrinkCycle(nextState.drinkCycleElapsed + remaining)
				emitProteinGulps(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				applyProteinLiquid(nextState, nextState.subPhaseElapsed, active.g01DrinkDurationSec, events)
				remaining = 0
				break
			end
		elseif nextState.subPhase == "SpitTake" then
			local need = active.g01SpitTakeSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				nextState.subPhase = "Resolved_Interrupted"
				nextState.subPhaseElapsed = active.g01SpitTakeSec
				nextState.resolved = true
				nextState.grantInterruptDownReward = true
				nextState.downDurationSec = active.g01InterruptDownSec
				nextState.grantProteinRageBuff = false
				table.insert(events, "ProteinInterruptKnockdown")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		elseif nextState.subPhase == "TossAndFlex" then
			if
				nextState.tossReleased ~= true
				and nextState.subPhaseElapsed + remaining + BEAT_EPS >= BossGymComedyRules.PROTEIN_THROW_RELEASE_SEC
			then
				nextState.tossReleased = true
				table.insert(events, "ProteinBottleTossed")
			end
			local need = active.g01TossFlexSec - nextState.subPhaseElapsed
			if remaining + BEAT_EPS >= need then
				remaining = math.max(0, remaining - math.max(0, need))
				if nextState.tossReleased ~= true then
					nextState.tossReleased = true
					table.insert(events, "ProteinBottleTossed")
				end
				nextState.subPhase = "Resolved_Enraged"
				nextState.resolved = true
				nextState.grantInterruptDownReward = false
				nextState.downDurationSec = 0
				nextState.grantProteinRageBuff = true
				nextState.rageDurationSec = active.g01RageDurationSec
				nextState.rageExhaustedSec = active.g01RageExhaustedSec
				table.insert(events, "ProteinRageGranted")
			else
				nextState.subPhaseElapsed += remaining
				remaining = 0
				break
			end
		else
			break
		end

		if remaining <= BEAT_EPS then
			break
		end
	end

	return nextState, events
end

function BossGymComedyRules.applyProteinDamage(
	state: ProteinState,
	validDamage: number,
	_config: ComedyConfig?
): (ProteinState, boolean, number)
	local nextState = copyProtein(state)
	if nextState.resolved or nextState.subPhase ~= "Drinking" then
		return nextState, false, 0
	end
	if not isFinite(validDamage) or validDamage <= 0 then
		return nextState, false, 0
	end
	local applied = validDamage
	nextState.damageDealt = math.min(nextState.interruptThreshold, nextState.damageDealt + applied)
	if nextState.damageDealt >= nextState.interruptThreshold then
		nextState.subPhase = "SpitTake"
		nextState.subPhaseElapsed = 0
		return nextState, true, applied
	end
	return nextState, false, applied
end

function BossGymComedyRules.onProteinBossTailBroken(state: ProteinState): (ProteinState, boolean)
	local nextState = copyProtein(state)
	if nextState.resolved then
		return nextState, false
	end
	nextState.subPhase = "Cancelled_TailBroken"
	nextState.resolved = true
	nextState.grantInterruptDownReward = false
	nextState.grantProteinRageBuff = false
	nextState.downDurationSec = 0
	return nextState, true
end

function BossGymComedyRules.cancelProtein(state: ProteinState): ProteinState
	local nextState = copyProtein(state)
	if nextState.resolved then
		return nextState
	end
	nextState.subPhase = "Cancelled_Aborted"
	nextState.resolved = true
	nextState.grantInterruptDownReward = false
	nextState.grantProteinRageBuff = false
	nextState.downDurationSec = 0
	return nextState
end

function BossGymComedyRules.createProteinBuffState(config: ComedyConfig?): ProteinBuffState
	local active = resolveActiveConfig(config)
	return {
		phase = "Rage",
		remainingSec = active.g01RageDurationSec,
		exhaustedSec = active.g01RageExhaustedSec,
		damageMult = active.g01RageDamageMult,
		speedMult = active.g01RageSpeedMult,
	}
end

function BossGymComedyRules.stepProteinBuff(
	buff: ProteinBuffState,
	dt: number
): (ProteinBuffState, { ProteinBuffEvent })
	local nextBuff = copyProteinBuff(buff)
	local events: { ProteinBuffEvent } = {}
	if not isFinite(dt) or dt <= 0 then
		return nextBuff, events
	end
	if nextBuff.phase == "Ended" then
		return nextBuff, events
	end

	local remaining = dt
	if nextBuff.phase == "Rage" then
		if remaining + BEAT_EPS >= nextBuff.remainingSec then
			remaining = math.max(0, remaining - math.max(0, nextBuff.remainingSec))
			nextBuff.phase = "Exhausted"
			nextBuff.remainingSec = nextBuff.exhaustedSec
			table.insert(events, "ProteinExhaustedStarted")
		else
			nextBuff.remainingSec -= remaining
			return nextBuff, events
		end
	end
	if nextBuff.phase == "Exhausted" then
		if remaining + BEAT_EPS >= nextBuff.remainingSec then
			nextBuff.phase = "Ended"
			nextBuff.remainingSec = 0
			table.insert(events, "ProteinBuffEnded")
		else
			nextBuff.remainingSec -= remaining
		end
	end
	return nextBuff, events
end

function BossGymComedyRules.resolveProteinCombatModifiers(
	baseEnrageSpeedMult: number?,
	baseEnrageDamageMult: number?,
	isEnraged: boolean?,
	buff: ProteinBuffState?,
	config: ComedyConfig?
): ProteinCombatModifiers
	local active = resolveActiveConfig(config)
	local enrageSpd = 1.0
	if isEnraged == true and isFinite(baseEnrageSpeedMult) and (baseEnrageSpeedMult :: number) > 0 then
		enrageSpd = baseEnrageSpeedMult :: number
	end
	local enrageDmg = 1.0
	if isEnraged == true and isFinite(baseEnrageDamageMult) and (baseEnrageDamageMult :: number) > 0 then
		enrageDmg = baseEnrageDamageMult :: number
	end
	local isRage = buff ~= nil and buff.phase == "Rage" and isFinite(buff.remainingSec) and buff.remainingSec > 0
	local isExhausted = buff ~= nil
		and buff.phase == "Exhausted"
		and isFinite(buff.remainingSec)
		and buff.remainingSec > 0
	local rageSpd = 1.0
	local rageDmg = 1.0
	if isRage and buff ~= nil then
		rageSpd = buff.speedMult
		rageDmg = buff.damageMult
	end
	local rawSpeed = enrageSpd * rageSpd
	local cappedSpeed = if isRage then math.min(active.g01MaxCombinedSpeedMult, rawSpeed) else enrageSpd
	return {
		damageMult = enrageDmg * rageDmg,
		speedMult = cappedSpeed,
		isRageActive = isRage,
		isExhausted = isExhausted,
	}
end

return BossGymComedyRules
