--!strict
-- Phase 2/3/4A/4B/4C/4D/5 multi-stage boss pattern planner: P065/P045/P041/P010/P001 plus P002/P015/P036/P047
-- plus P023/P030/P042/P051 plus P056/P048/P058/P055 plus P046/P059/P044/P054
-- plus P062/P038/P028/P032/P034/P008/P014 plus P022/P031/P006/P025/P061/P035.
-- Zero Roblox engine globals.

local loadModule = require :: any
local BossPatternStageRules = if script
	then require((script.Parent :: any).BossPatternStageRules)
	else loadModule("./BossPatternStageRules")
local BossHazardRules = if script
	then require((script.Parent :: any).BossHazardRules)
	else loadModule("./BossHazardRules")
local BossCombatFSM = if script then require((script.Parent :: any).BossCombatFSM) else loadModule("./BossCombatFSM")
local BossGimmickRules = if script
	then require((script.Parent :: any).BossGimmickRules)
	else loadModule("./BossGimmickRules")
local BossPoseRules = if script then require((script.Parent :: any).BossPoseRules) else loadModule("./BossPoseRules")

local BossMultiStageRules = {}

BossMultiStageRules.PLAYER_WALK_SPEED = 16
BossMultiStageRules.DEFAULT_REACTION_BUFFER_SEC = 0.30
BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC = 1.30
BossMultiStageRules.DEFAULT_ARENA_REACH_MARGIN = 4.0

export type Phase2PatternCode = "P065" | "P045" | "P041" | "P010" | "P001" | "P001_RingDonut" | "P001_Cross"

export type CastPlanContext = {
	resetSeq: number,
	castId: number,
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	floorY: number,
	startServerTime: number,
	baseDamage: number,
	speedMult: number?,
	arenaShape: string?,
	arenaRadius: number?,
	arenaCenterX: number?,
	arenaCenterZ: number?,
	isTutorialFirstCast: boolean?,
	isEnraged: boolean?,
	waveCount: number?,
	useCrossVariant: boolean?,
	brokenParts: { [string]: boolean }?,
	isFirstCast: boolean?,
	burstCount: number?,
	targetPositions: { { userId: number, x: number, z: number } }?,
	p047Threshold: number?,
	sweepDir: number?,
	groggyThreshold: number?,
	poisonZones: { { x: number, z: number, radius: number } }?,
	bossBodyRadius: number?,
	hpRatio: number?,
	pillarWeakened: boolean?,
	mainTargetUserId: number?,
	activePrisons: { BossGimmickRules.StonePrisonState }?,
	prisonWallMaxHp: number?,
	gazeMode: BossGimmickRules.GazeMode?,
	leapSlamRadius: number?,
	p065Variant: ("LeftSwipe" | "RightSwipe" | "FlankCheck")?,
	basicAttackVariant: BasicAttackVariant?,
	monsterId: number?,
}

export type BasicAttackVariant = "Jab" | "RightCross" | "LeftHook" | "OneTwo" | "TwoHandSlam" | "OneTwoSlam"

export type BasicAttackTiming = {
	telegraphSec: number,
	hitStartSec: number,
	hitEndSec: number,
	recoveryEndSec: number,
	postAttackDelaySec: number,
	moveDist: number,
	moveStartSec: number,
	moveEndSec: number,
	trackStopSec: number,
}

export type DamageMode = "Fixed" | "MaxHpRatio" | "LethalCurrentHp"

export type StageBlueprint = {
	stageId: number,
	stage: BossPatternStageRules.ResolvedStageState,
	damage: number,
	damageMode: DamageMode?,
	damageRatio: number?,
	impactType: string,
	knockbackDist: number,
	launchHeight: number?,
	downDurationSec: number,
	stunDurationSec: number?,
	noInterrupt: boolean?,
	damageOnly: boolean?,
	playHitVfx: boolean?,
	hideTelegraph: boolean?,
	hitstopSec: number?,
	cameraShakePreset: BossCombatFSM.BossCameraShakePreset?,
	requiresUnbrokenPart: string?,
	spawnsHazardSpec: BossHazardRules.HazardSpec?,
	sequenceIndex: number?,
	dedupeGroup: string?,
}

export type MagmaTrailDrop = {
	x: number,
	z: number,
	radius: number,
	spawnAtServerTime: number,
	expiresAtServerTime: number,
	damage: number,
}

export type DumbbellSpawn = { targetUserId: number, x: number, z: number, damage: number, armedAt: number? }

export type CastPlan = {
	patternCode: string,
	resolvedVariant: string,
	castDamageState: BossCombatFSM.BossDamageState,
	activeDamageState: BossCombatFSM.BossDamageState,
	recoveryDamageState: BossCombatFSM.BossDamageState,
	recoveryEndServerTime: number,
	stages: { StageBlueprint },
	postLandingGroggyStartServerTime: number?,
	postLandingGroggyDurationSec: number?,
	groggyBreakThreshold: number?,
	groggyBreakDurationSec: number?,
	flowerSpawns: { { x: number, z: number } }?,
	coverRocks: { BossGimmickRules.CoverRock }?,
	arenaPillars: { BossGimmickRules.ArenaPillar }?,
	dumbbellSpawns: { DumbbellSpawn }?,
	requiresCoverCheck: boolean?,
	reflectWindowStartServerTime: number?,
	reflectWindowEndServerTime: number?,
	reflectDamageRatio: number?,
	invulnWindowStartServerTime: number?,
	invulnWindowEndServerTime: number?,
	cloneOrigin: { x: number, z: number }?,
	prisonSpawn: {
		targetUserId: number,
		x: number,
		z: number,
		weakDirX: number,
		weakDirZ: number,
		wallHp: number,
		detonateAt: number,
	}?,
	chainTetherSpawn: { userIds: { number }, expiresAt: number }?,
	spearBarrierSpawn: { hitsRequired: number, expiresAt: number }?,
	gazeCheck: { mode: BossGimmickRules.GazeMode, checkAtServerTime: number }?,
	safeDomeSpawn: BossGimmickRules.SafeDomeState?,
	brazierSpawns: { BossGimmickRules.BrazierState }?,
	crossBoomerangSpawns: { BossGimmickRules.CrossBoomerangState }?,
	frostShrinkStartServerTime: number?,
	movingSafeRing: BossGimmickRules.MovingSafeRingState?,
	p061CloneCount: number?,
	leapArcStartServerTime: number?,
	leapArcEndServerTime: number?,
	leapPeakHeight: number?,
	lockedChargeEndX: number?,
	lockedChargeEndZ: number?,
	magmaTrailDrops: { MagmaTrailDrop }?,
	p044HyperCloneCount: number?,
	exhaustedStartServerTime: number?,
	exhaustedDurationSec: number?,
	damageStateOverride: BossCombatFSM.BossDamageState?,
	syncFsmTiming: boolean?,
	chargeHitsWall: boolean?,
}

local PHASE2_CODES: { [string]: boolean } = {
	BasicAttack = true,
	P065 = true,
	P066_LeapSlam = true,
	P045 = true,
	P041 = true,
	P010 = true,
	P001 = true,
	P001_RingDonut = true,
	P001_Cross = true,
}

local PHASE3_CODES: { [string]: boolean } = {
	P002 = true,
	P015 = true,
	P036 = true,
	P047 = true,
}

local PHASE4A_CODES: { [string]: boolean } = {
	P023 = true,
	P030 = true,
	P042 = true,
	P051 = true,
}

local PHASE4B_CODES: { [string]: boolean } = {
	P056 = true,
	P048 = true,
	P058 = true,
	P055 = true,
}

local PHASE4C_CODES: { [string]: boolean } = {
	P046 = true,
	P059 = true,
	P044 = true,
	P054 = true,
}

local PHASE4D_CODES: { [string]: boolean } = {
	P062 = true,
	P038 = true,
	P028 = true,
	P032 = true,
	P034 = true,
	P008 = true,
	P014 = true,
}

local PHASE5_CODES: { [string]: boolean } = {
	P022 = true,
	P031 = true,
	P006 = true,
	P025 = true,
	P061 = true,
	P035 = true,
}

local V3_NEUTRAL_CODES: { [string]: boolean } = {
	N01 = true,
	N02 = true,
	N03 = true,
	N04 = true,
	N05 = true,
	N06 = true,
	N07 = true,
	N08 = true,
	N09 = true,
	N10 = true,
}

local V3_SUPPLEMENT_CODES: { [string]: boolean } = {
	P002_Magma = true,
	P044_Hyper = true,
}

local P006_RING_START_R = 5.0
local P006_RING_SPEED = 48.0
local P035_RING_START_R = 5.0
local P035_RING_SPEED = 64.0
local P035_BEAM_TICK_SEC = 0.30

local P062_SAFE_V_MASK: { [number]: boolean } = {
	[1] = false,
	[2] = false,
	[3] = true,
	[4] = true,
	[5] = true,
	[6] = true,
	[7] = true,
	[8] = true,
	[9] = true,
	[10] = true,
	[11] = true,
	[12] = true,
}

local P044_ARENA_PAD = 8
local P054_EMPTY_TARGET_DIST = 14

local P023_CHARGE_DIST = 36
local P023_WALL_PAD = 20
local P023_BREATH_DURATION_SEC = 2.40
local P023_ANGULAR_SPEED = (2 * math.pi) / P023_BREATH_DURATION_SEC

local P010_MIN_WAVE_GAP_SEC = 1.50
local P048_MIN_WAVE_GAP_SEC = 1.50
local RING_SPEED = 32
local P048_RING_SPEED = 30
local RING_START_R = 4.0
local RING_THICKNESS = 4.5
local WAVE_HEIGHT = 4.0

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyGeometry(geo: BossPatternStageRules.StageGeometry): BossPatternStageRules.StageGeometry
	local mask: { [number]: boolean }? = nil
	if geo.activeMask ~= nil then
		mask = {}
		for index, flag in geo.activeMask do
			mask[index] = flag
		end
	end
	return {
		shape = geo.shape,
		radius = geo.radius,
		innerRadius = geo.innerRadius,
		outerRadius = geo.outerRadius,
		length = geo.length,
		width = geo.width,
		halfAngleDeg = geo.halfAngleDeg,
		angleRad = geo.angleRad,
		rayCount = geo.rayCount,
		sliceCount = geo.sliceCount,
		activeMask = mask,
		ringThickness = geo.ringThickness,
		waveHeight = geo.waveHeight,
		isSafeArea = geo.isSafeArea,
	}
end

local function copyStage(stage: BossPatternStageRules.ResolvedStageState): BossPatternStageRules.ResolvedStageState
	return {
		resetSeq = stage.resetSeq,
		castId = stage.castId,
		stageId = stage.stageId,
		patternCode = stage.patternCode,
		originRef = stage.originRef,
		defenseTag = stage.defenseTag,
		hitMode = stage.hitMode,
		geometry = copyGeometry(stage.geometry),
		originX = stage.originX,
		originZ = stage.originZ,
		dirX = stage.dirX,
		dirZ = stage.dirZ,
		floorY = stage.floorY,
		startServerTime = stage.startServerTime,
		lockAtServerTime = stage.lockAtServerTime,
		hitStartServerTime = stage.hitStartServerTime,
		hitEndServerTime = stage.hitEndServerTime,
		locked = stage.locked,
		seq = stage.seq,
		tickIntervalSec = stage.tickIntervalSec,
	}
end

local function copyHazard(spec: BossHazardRules.HazardSpec): BossHazardRules.HazardSpec
	local hitUsers: { [number]: boolean }? = nil
	if spec.hitUsers ~= nil then
		hitUsers = {}
		for userId, flag in spec.hitUsers do
			hitUsers[userId] = flag
		end
	end
	local lastHitAtByUser: { [number]: number }? = nil
	if spec.lastHitAtByUser ~= nil then
		lastHitAtByUser = {}
		for userId, at in spec.lastHitAtByUser do
			lastHitAtByUser[userId] = at
		end
	end
	return {
		hazardId = spec.hazardId,
		resetSeq = spec.resetSeq,
		castId = spec.castId,
		groupId = spec.groupId,
		dedupeGroup = spec.dedupeGroup,
		isSafeArea = spec.isSafeArea,
		hitMode = spec.hitMode,
		defenseTag = spec.defenseTag,
		geometry = copyGeometry(spec.geometry),
		originX = spec.originX,
		originZ = spec.originZ,
		dirX = spec.dirX,
		dirZ = spec.dirZ,
		floorY = spec.floorY,
		damage = spec.damage,
		startTime = spec.startTime,
		hitStartTime = spec.hitStartTime,
		expiresAt = spec.expiresAt,
		tickIntervalSec = spec.tickIntervalSec,
		ringStartR = spec.ringStartR,
		ringSpeed = spec.ringSpeed,
		ringMaxR = spec.ringMaxR,
		fired = spec.fired,
		lastTickAt = spec.lastTickAt,
		lastRingR = spec.lastRingR,
		persistOnCancel = spec.persistOnCancel,
		hitUsers = hitUsers,
		angularSpeedRadPerSec = spec.angularSpeedRadPerSec,
		sweepDir = spec.sweepDir,
		sweptAngleRad = spec.sweptAngleRad,
		innerSafeRadius = spec.innerSafeRadius,
		hitCooldownSec = spec.hitCooldownSec,
		lastHitAtByUser = lastHitAtByUser,
	}
end

local function copyBlueprint(blueprint: StageBlueprint): StageBlueprint
	return {
		stageId = blueprint.stageId,
		stage = copyStage(blueprint.stage),
		damage = blueprint.damage,
		damageMode = blueprint.damageMode,
		damageRatio = blueprint.damageRatio,
		impactType = blueprint.impactType,
		knockbackDist = blueprint.knockbackDist,
		launchHeight = blueprint.launchHeight,
		downDurationSec = blueprint.downDurationSec,
		stunDurationSec = blueprint.stunDurationSec,
		noInterrupt = blueprint.noInterrupt,
		damageOnly = blueprint.damageOnly,
		playHitVfx = blueprint.playHitVfx,
		hideTelegraph = blueprint.hideTelegraph,
		hitstopSec = blueprint.hitstopSec,
		cameraShakePreset = blueprint.cameraShakePreset,
		requiresUnbrokenPart = blueprint.requiresUnbrokenPart,
		spawnsHazardSpec = if blueprint.spawnsHazardSpec ~= nil then copyHazard(blueprint.spawnsHazardSpec) else nil,
		sequenceIndex = blueprint.sequenceIndex,
		dedupeGroup = blueprint.dedupeGroup,
	}
end

local function copyFlowerSpawns(spawns: { { x: number, z: number } }): { { x: number, z: number } }
	local copy: { { x: number, z: number } } = {}
	for _, spawn in spawns do
		table.insert(copy, { x = spawn.x, z = spawn.z })
	end
	return copy
end

local function copyCoverRocks(rocks: { BossGimmickRules.CoverRock }): { BossGimmickRules.CoverRock }
	local copy: { BossGimmickRules.CoverRock } = {}
	for _, rock in rocks do
		table.insert(copy, {
			rockId = rock.rockId,
			x = rock.x,
			z = rock.z,
			radius = rock.radius,
		})
	end
	return copy
end

local function copyArenaPillars(pillars: { BossGimmickRules.ArenaPillar }): { BossGimmickRules.ArenaPillar }
	local copy: { BossGimmickRules.ArenaPillar } = {}
	for _, pillar in pillars do
		table.insert(copy, {
			pillarId = pillar.pillarId,
			x = pillar.x,
			z = pillar.z,
			radius = pillar.radius,
		})
	end
	return copy
end

local function copyDumbbellSpawns(spawns: { DumbbellSpawn }): { DumbbellSpawn }
	local copy: { DumbbellSpawn } = {}
	for _, spawn in spawns do
		table.insert(copy, {
			targetUserId = spawn.targetUserId,
			x = spawn.x,
			z = spawn.z,
			damage = spawn.damage,
			armedAt = spawn.armedAt,
		})
	end
	return copy
end

local function copyBrazierSpawns(spawns: { BossGimmickRules.BrazierState }): { BossGimmickRules.BrazierState }
	local copy: { BossGimmickRules.BrazierState } = {}
	for _, spawn in spawns do
		table.insert(copy, {
			brazierId = spawn.brazierId,
			x = spawn.x,
			z = spawn.z,
			radius = spawn.radius,
			lit = spawn.lit,
		})
	end
	return copy
end

local function copyCrossBoomerangSpawns(
	spawns: { BossGimmickRules.CrossBoomerangState }
): { BossGimmickRules.CrossBoomerangState }
	local copy: { BossGimmickRules.CrossBoomerangState } = {}
	for _, spawn in spawns do
		table.insert(copy, {
			boomId = spawn.boomId,
			targetUserId = spawn.targetUserId,
			x = spawn.x,
			z = spawn.z,
			damage = spawn.damage,
			armedAt = spawn.armedAt,
			expiresAt = spawn.expiresAt,
			destroyed = spawn.destroyed,
		})
	end
	return copy
end

local function copyMovingSafeRing(ring: BossGimmickRules.MovingSafeRingState): BossGimmickRules.MovingSafeRingState
	return {
		centerX = ring.centerX,
		centerZ = ring.centerZ,
		orbitRadius = ring.orbitRadius,
		ringRadius = ring.ringRadius,
		startAngleRad = ring.startAngleRad,
		angularSpeedRad = ring.angularSpeedRad,
		startServerTime = ring.startServerTime,
		expiresAt = ring.expiresAt,
	}
end

local function copyUserIds(userIds: { number }): { number }
	local copy: { number } = {}
	for _, userId in userIds do
		table.insert(copy, userId)
	end
	return copy
end

local function copyPlan(plan: CastPlan): CastPlan
	local stages: { StageBlueprint } = {}
	for _, blueprint in plan.stages do
		table.insert(stages, copyBlueprint(blueprint))
	end
	return {
		patternCode = plan.patternCode,
		resolvedVariant = plan.resolvedVariant,
		castDamageState = plan.castDamageState,
		activeDamageState = plan.activeDamageState,
		recoveryDamageState = plan.recoveryDamageState,
		recoveryEndServerTime = plan.recoveryEndServerTime,
		stages = stages,
		postLandingGroggyStartServerTime = plan.postLandingGroggyStartServerTime,
		postLandingGroggyDurationSec = plan.postLandingGroggyDurationSec,
		groggyBreakThreshold = plan.groggyBreakThreshold,
		groggyBreakDurationSec = plan.groggyBreakDurationSec,
		flowerSpawns = if plan.flowerSpawns ~= nil then copyFlowerSpawns(plan.flowerSpawns) else nil,
		coverRocks = if plan.coverRocks ~= nil then copyCoverRocks(plan.coverRocks) else nil,
		arenaPillars = if plan.arenaPillars ~= nil then copyArenaPillars(plan.arenaPillars) else nil,
		dumbbellSpawns = if plan.dumbbellSpawns ~= nil then copyDumbbellSpawns(plan.dumbbellSpawns) else nil,
		requiresCoverCheck = plan.requiresCoverCheck,
		reflectWindowStartServerTime = plan.reflectWindowStartServerTime,
		reflectWindowEndServerTime = plan.reflectWindowEndServerTime,
		reflectDamageRatio = plan.reflectDamageRatio,
		invulnWindowStartServerTime = plan.invulnWindowStartServerTime,
		invulnWindowEndServerTime = plan.invulnWindowEndServerTime,
		cloneOrigin = if plan.cloneOrigin ~= nil then { x = plan.cloneOrigin.x, z = plan.cloneOrigin.z } else nil,
		prisonSpawn = if plan.prisonSpawn ~= nil
			then {
				targetUserId = plan.prisonSpawn.targetUserId,
				x = plan.prisonSpawn.x,
				z = plan.prisonSpawn.z,
				weakDirX = plan.prisonSpawn.weakDirX,
				weakDirZ = plan.prisonSpawn.weakDirZ,
				wallHp = plan.prisonSpawn.wallHp,
				detonateAt = plan.prisonSpawn.detonateAt,
			}
			else nil,
		chainTetherSpawn = if plan.chainTetherSpawn ~= nil
			then {
				userIds = copyUserIds(plan.chainTetherSpawn.userIds),
				expiresAt = plan.chainTetherSpawn.expiresAt,
			}
			else nil,
		spearBarrierSpawn = if plan.spearBarrierSpawn ~= nil
			then {
				hitsRequired = plan.spearBarrierSpawn.hitsRequired,
				expiresAt = plan.spearBarrierSpawn.expiresAt,
			}
			else nil,
		gazeCheck = if plan.gazeCheck ~= nil
			then {
				mode = plan.gazeCheck.mode,
				checkAtServerTime = plan.gazeCheck.checkAtServerTime,
			}
			else nil,
		safeDomeSpawn = if plan.safeDomeSpawn ~= nil
			then {
				x = plan.safeDomeSpawn.x,
				z = plan.safeDomeSpawn.z,
				radius = plan.safeDomeSpawn.radius,
				expiresAt = plan.safeDomeSpawn.expiresAt,
			}
			else nil,
		brazierSpawns = if plan.brazierSpawns ~= nil then copyBrazierSpawns(plan.brazierSpawns) else nil,
		crossBoomerangSpawns = if plan.crossBoomerangSpawns ~= nil
			then copyCrossBoomerangSpawns(plan.crossBoomerangSpawns)
			else nil,
		frostShrinkStartServerTime = plan.frostShrinkStartServerTime,
		movingSafeRing = if plan.movingSafeRing ~= nil then copyMovingSafeRing(plan.movingSafeRing) else nil,
		p061CloneCount = plan.p061CloneCount,
		leapArcStartServerTime = plan.leapArcStartServerTime,
		leapArcEndServerTime = plan.leapArcEndServerTime,
		leapPeakHeight = plan.leapPeakHeight,
		lockedChargeEndX = plan.lockedChargeEndX,
		lockedChargeEndZ = plan.lockedChargeEndZ,
		magmaTrailDrops = if plan.magmaTrailDrops ~= nil then table.clone(plan.magmaTrailDrops) else nil,
		p044HyperCloneCount = plan.p044HyperCloneCount,
		exhaustedStartServerTime = plan.exhaustedStartServerTime,
		exhaustedDurationSec = plan.exhaustedDurationSec,
		damageStateOverride = plan.damageStateOverride,
		syncFsmTiming = plan.syncFsmTiming,
		chargeHitsWall = plan.chargeHitsWall,
	}
end

local function normalizeDir(dirX: number, dirZ: number): (number, number)
	if not isFiniteNumber(dirX) or not isFiniteNumber(dirZ) then
		return 0, 1
	end
	local lenSq = dirX * dirX + dirZ * dirZ
	if lenSq <= 1e-12 then
		return 0, 1
	end
	local len = math.sqrt(lenSq)
	return dirX / len, dirZ / len
end

local function positiveSpeed(speedMult: number?): number
	if speedMult == nil or not isFiniteNumber(speedMult) or speedMult <= 0 then
		return 1
	end
	return speedMult
end

local function shiftBlueprint(blueprint: StageBlueprint, delta: number)
	if delta == 0 then
		return
	end
	local stage = blueprint.stage
	stage.startServerTime += delta
	stage.lockAtServerTime += delta
	stage.hitStartServerTime += delta
	stage.hitEndServerTime += delta
	local hazard = blueprint.spawnsHazardSpec
	if hazard ~= nil then
		hazard.startTime += delta
		hazard.hitStartTime += delta
		hazard.expiresAt += delta
	end
end

local function makeStage(
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	stageId: number,
	patternCode: string,
	defenseTag: BossPatternStageRules.DefenseTag,
	hitMode: BossPatternStageRules.HitMode,
	geometry: BossPatternStageRules.StageGeometry,
	startServerTime: number,
	lockAtServerTime: number,
	hitStartServerTime: number,
	hitEndServerTime: number,
	tickIntervalSec: number?
): BossPatternStageRules.ResolvedStageState
	return {
		resetSeq = ctx.resetSeq,
		castId = ctx.castId,
		stageId = stageId,
		patternCode = patternCode,
		originRef = "BossStart",
		defenseTag = defenseTag,
		hitMode = hitMode,
		geometry = geometry,
		originX = ctx.originX,
		originZ = ctx.originZ,
		dirX = dirX,
		dirZ = dirZ,
		floorY = ctx.floorY,
		startServerTime = startServerTime,
		lockAtServerTime = lockAtServerTime,
		hitStartServerTime = hitStartServerTime,
		hitEndServerTime = hitEndServerTime,
		locked = false,
		seq = 0,
		tickIntervalSec = tickIntervalSec,
	}
end

local function makeHazard(
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	hitMode: BossPatternStageRules.HitMode,
	defenseTag: BossPatternStageRules.DefenseTag,
	geometry: BossPatternStageRules.StageGeometry,
	damage: number,
	startTime: number,
	hitStartTime: number,
	expiresAt: number,
	tickIntervalSec: number?,
	persistOnCancel: boolean,
	dedupeGroup: string,
	ringStartR: number?,
	ringSpeed: number?,
	ringMaxR: number?
): BossHazardRules.HazardSpec
	return {
		hazardId = 0,
		resetSeq = ctx.resetSeq,
		castId = ctx.castId,
		dedupeGroup = dedupeGroup,
		hitMode = hitMode,
		defenseTag = defenseTag,
		geometry = geometry,
		originX = ctx.originX,
		originZ = ctx.originZ,
		dirX = dirX,
		dirZ = dirZ,
		floorY = ctx.floorY,
		damage = damage,
		startTime = startTime,
		hitStartTime = hitStartTime,
		expiresAt = expiresAt,
		tickIntervalSec = tickIntervalSec,
		ringStartR = ringStartR,
		ringSpeed = ringSpeed,
		ringMaxR = ringMaxR,
		persistOnCancel = persistOnCancel,
	}
end

local function makePlan(
	patternCode: string,
	resolvedVariant: string,
	recoveryEndServerTime: number,
	stages: { StageBlueprint }
): CastPlan
	return {
		patternCode = patternCode,
		resolvedVariant = resolvedVariant,
		castDamageState = "HyperArmor",
		activeDamageState = "HyperArmor",
		recoveryDamageState = "Vulnerable",
		recoveryEndServerTime = recoveryEndServerTime,
		stages = stages,
	}
end

local function validateStages(stages: { StageBlueprint }): (boolean, string?)
	for _, blueprint in stages do
		local ok, err = BossPatternStageRules.validateGeometry(blueprint.stage.geometry)
		if not ok then
			return false, err
		end
		local hazard = blueprint.spawnsHazardSpec
		if hazard ~= nil then
			local hazardOk, hazardErr = BossPatternStageRules.validateGeometry(hazard.geometry)
			if not hazardOk then
				return false, hazardErr
			end
		end
	end
	return true, nil
end

local function applyHitStartGaps(stages: { StageBlueprint }, minGapSec: number)
	local hitTimes: { number } = {}
	for _, blueprint in stages do
		table.insert(hitTimes, blueprint.stage.hitStartServerTime)
	end
	local shifted = BossMultiStageRules.enforceMinDodgeGap(hitTimes, minGapSec)
	for index, blueprint in stages do
		shiftBlueprint(blueprint, shifted[index] - hitTimes[index])
	end
end

function BossMultiStageRules.isPhase2Pattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE2_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase3Pattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE3_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase4APattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE4A_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase4BPattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE4B_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase4CPattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE4C_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase4DPattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE4D_CODES[patternCode] == true
end

function BossMultiStageRules.isPhase5Pattern(patternCode: string): boolean
	return type(patternCode) == "string" and PHASE5_CODES[patternCode] == true
end

function BossMultiStageRules.isV3NeutralPattern(patternCode: string): boolean
	return type(patternCode) == "string" and V3_NEUTRAL_CODES[patternCode] == true
end

function BossMultiStageRules.isV3SupplementPattern(patternCode: string): boolean
	return type(patternCode) == "string" and V3_SUPPLEMENT_CODES[patternCode] == true
end

function BossMultiStageRules.isStructuredPattern(patternCode: string): boolean
	return BossMultiStageRules.isPhase2Pattern(patternCode)
		or BossMultiStageRules.isPhase3Pattern(patternCode)
		or BossMultiStageRules.isPhase4APattern(patternCode)
		or BossMultiStageRules.isPhase4BPattern(patternCode)
		or BossMultiStageRules.isPhase4CPattern(patternCode)
		or BossMultiStageRules.isPhase4DPattern(patternCode)
		or BossMultiStageRules.isPhase5Pattern(patternCode)
		or BossMultiStageRules.isV3NeutralPattern(patternCode)
		or BossMultiStageRules.isV3SupplementPattern(patternCode)
end

function BossMultiStageRules.resolveP047Threshold(
	hpRatio: number,
	triggered70: boolean,
	triggered35: boolean
): (number?, boolean, boolean)
	local ratio = if isFiniteNumber(hpRatio) then hpRatio else 1
	if ratio <= 0.35 and triggered35 ~= true then
		return 3, true, true
	elseif ratio <= 0.70 and triggered70 ~= true then
		return 1, true, triggered35 == true
	end
	return nil, triggered70 == true, triggered35 == true
end

function BossMultiStageRules.computeMaxArenaReach(
	arenaShape: string?,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	centerX: number?,
	centerZ: number?
): number
	local cx = if isFiniteNumber(centerX) then centerX :: number else 0
	local cz = if isFiniteNumber(centerZ) then centerZ :: number else 0
	local radius = if isFiniteNumber(arenaRadius) then arenaRadius else 1
	local r = math.max(1, radius)
	local bx = if isFiniteNumber(bossX) then bossX else 0
	local bz = if isFiniteNumber(bossZ) then bossZ else 0
	local eccentricity = math.sqrt((bx - cx) * (bx - cx) + (bz - cz) * (bz - cz))
	local baseReach = if arenaShape == "SquareCourt" then r * math.sqrt(2) else r
	return baseReach + eccentricity + BossMultiStageRules.DEFAULT_ARENA_REACH_MARGIN
end

function BossMultiStageRules.computeWalkEscapeMargin(
	walkSpeed: number,
	timeToHitSec: number,
	lockDurationSec: number,
	reactionBufferSec: number?
): number
	if not isFiniteNumber(walkSpeed) or not isFiniteNumber(timeToHitSec) or not isFiniteNumber(lockDurationSec) then
		return 0
	end
	local buffer = BossMultiStageRules.DEFAULT_REACTION_BUFFER_SEC
	if reactionBufferSec ~= nil then
		if not isFiniteNumber(reactionBufferSec) then
			return 0
		end
		buffer = reactionBufferSec
	end
	return math.max(0, walkSpeed) * math.max(0, timeToHitSec - lockDurationSec - buffer)
end

function BossMultiStageRules.enforceMinDodgeGap(hitTimes: { number }, minGapSec: number?): { number }
	local minGap = BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC
	if minGapSec ~= nil and isFiniteNumber(minGapSec) and minGapSec > 0 then
		minGap = minGapSec
	end
	local out: { number } = {}
	if type(hitTimes) ~= "table" then
		return out
	end
	for index, hitTime in hitTimes do
		local value = if isFiniteNumber(hitTime) then hitTime else 0
		if index == 1 then
			out[index] = value
		else
			local floorTime = out[index - 1] + minGap
			out[index] = if value < floorTime then floorTime else value
		end
	end
	return out
end

local function resolveVariant(patternCode: string, ctx: CastPlanContext): string?
	if patternCode == "P001" then
		if ctx.useCrossVariant == true then
			return "P001_Cross"
		end
		return "P001_RingDonut"
	end
	if
		PHASE2_CODES[patternCode] == true
		or PHASE3_CODES[patternCode] == true
		or PHASE4A_CODES[patternCode] == true
		or PHASE4B_CODES[patternCode] == true
		or PHASE4C_CODES[patternCode] == true
		or PHASE4D_CODES[patternCode] == true
		or PHASE5_CODES[patternCode] == true
		or V3_NEUTRAL_CODES[patternCode] == true
		or V3_SUPPLEMENT_CODES[patternCode] == true
	then
		return patternCode
	end
	return nil
end

local function rotateDir2D(dirX: number, dirZ: number, angleRad: number): (number, number)
	local c = math.cos(angleRad)
	local s = math.sin(angleRad)
	return dirX * c - dirZ * s, dirX * s + dirZ * c
end

local BASIC_ATTACK_ROTATION: { BasicAttackVariant } = {
	"OneTwo",
	"Jab",
	"TwoHandSlam",
	"LeftHook",
	"OneTwoSlam",
	"RightCross",
}

local BASIC_ATTACK_TIMINGS: { [BasicAttackVariant]: BasicAttackTiming } = {
	Jab = {
		telegraphSec = 0.325,
		hitStartSec = 0.325,
		hitEndSec = 0.50,
		recoveryEndSec = 0.90,
		postAttackDelaySec = 0.44,
		moveDist = 2.0,
		moveStartSec = 0.14,
		moveEndSec = 0.325,
		trackStopSec = 0.24,
	},
	RightCross = {
		telegraphSec = 0.325,
		hitStartSec = 0.325,
		hitEndSec = 0.50,
		recoveryEndSec = 0.90,
		postAttackDelaySec = 0.52,
		moveDist = 3.5,
		moveStartSec = 0.14,
		moveEndSec = 0.325,
		trackStopSec = 0.24,
	},
	LeftHook = {
		telegraphSec = 0.23,
		hitStartSec = 0.23,
		hitEndSec = 0.38,
		recoveryEndSec = 1.08,
		postAttackDelaySec = 0.56,
		moveDist = 3.0,
		moveStartSec = 0.10,
		moveEndSec = 0.26,
		trackStopSec = 0.18,
	},
	OneTwo = {
		telegraphSec = 0.30,
		hitStartSec = 0.30,
		hitEndSec = 0.94,
		recoveryEndSec = 1.55,
		postAttackDelaySec = 0.68,
		moveDist = 4.5,
		moveStartSec = 0.15,
		moveEndSec = 0.78,
		trackStopSec = 0.62,
	},
	TwoHandSlam = {
		telegraphSec = 0.92,
		hitStartSec = 0.92,
		hitEndSec = 1.08,
		recoveryEndSec = 2.08,
		postAttackDelaySec = 1.00,
		moveDist = 3.5,
		moveStartSec = 0.32,
		moveEndSec = 0.88,
		trackStopSec = 0.62,
	},
	OneTwoSlam = {
		telegraphSec = 0.23,
		hitStartSec = 0.23,
		hitEndSec = 1.84,
		recoveryEndSec = 2.84,
		postAttackDelaySec = 1.16,
		moveDist = 5.5,
		moveStartSec = 0.12,
		moveEndSec = 1.64,
		trackStopSec = 1.38,
	},
}

BossMultiStageRules.BASIC_ATTACK_ROTATION = BASIC_ATTACK_ROTATION

function BossMultiStageRules.pickBasicAttackVariant(swingIndex: number): BasicAttackVariant
	local n = #BASIC_ATTACK_ROTATION
	local idx = (math.floor(math.max(0, swingIndex)) % n) + 1
	return BASIC_ATTACK_ROTATION[idx]
end

function BossMultiStageRules.getBasicAttackTiming(variant: BasicAttackVariant): BasicAttackTiming
	return BASIC_ATTACK_TIMINGS[variant] or BASIC_ATTACK_TIMINGS.Jab
end

local function makeForwardCircleStage(
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	stageId: number,
	forwardDist: number,
	radius: number,
	telegraphStart: number,
	lockAt: number,
	hitStart: number,
	hitEnd: number
): BossPatternStageRules.ResolvedStageState
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		stageId,
		"BasicAttack",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = radius },
		telegraphStart,
		lockAt,
		hitStart,
		hitEnd,
		nil
	)
	stage.originX += dirX * forwardDist
	stage.originZ += dirZ * forwardDist
	return stage
end

local function buildBasicAttack(
	patternCode: string,
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	ts: number
): CastPlan
	local startTime = ctx.startServerTime
	local basicVariant = ctx.basicAttackVariant
	if basicVariant == "Jab" then
		local useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(-10))
		local stage = makeStage(
			ctx,
			useDirX,
			useDirZ,
			1,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 15.0, halfAngleDeg = 48 },
			startTime,
			startTime + 0.24 * ts,
			startTime + 0.325 * ts,
			startTime + 0.50 * ts,
			nil
		)
		return makePlan(patternCode, "BasicAttack_Jab", startTime + 0.90 * ts, {
			{
				stageId = 1,
				stage = stage,
				damage = ctx.baseDamage * 0.45,
				impactType = "Flinch",
				knockbackDist = 0,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.02,
				cameraShakePreset = "Light",
			},
		})
	elseif basicVariant == "RightCross" then
		local useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(10))
		local stage = makeStage(
			ctx,
			useDirX,
			useDirZ,
			1,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 16.0, halfAngleDeg = 50 },
			startTime,
			startTime + 0.24 * ts,
			startTime + 0.325 * ts,
			startTime + 0.50 * ts,
			nil
		)
		return makePlan(patternCode, "BasicAttack_RightCross", startTime + 0.90 * ts, {
			{
				stageId = 1,
				stage = stage,
				damage = ctx.baseDamage * 0.60,
				impactType = "Flinch",
				knockbackDist = 4,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.03,
				cameraShakePreset = "Light",
			},
		})
	elseif basicVariant == "LeftHook" then
		local useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(-22))
		local stage = makeStage(
			ctx,
			useDirX,
			useDirZ,
			1,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 16.0, halfAngleDeg = 62 },
			startTime,
			startTime + 0.18 * ts,
			startTime + 0.23 * ts,
			startTime + 0.38 * ts,
			nil
		)
		return makePlan(patternCode, "BasicAttack_LeftHook", startTime + 1.08 * ts, {
			{
				stageId = 1,
				stage = stage,
				damage = ctx.baseDamage * 0.75,
				impactType = "Flinch",
				knockbackDist = 6,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.04,
				cameraShakePreset = "Medium",
			},
		})
	elseif basicVariant == "OneTwo" then
		local jabDirX, jabDirZ = rotateDir2D(dirX, dirZ, math.rad(-12))
		local crossDirX, crossDirZ = rotateDir2D(dirX, dirZ, math.rad(12))
		local stage1 = makeStage(
			ctx,
			jabDirX,
			jabDirZ,
			1,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 15.0, halfAngleDeg = 50 },
			startTime,
			startTime + 0.22 * ts,
			startTime + 0.30 * ts,
			startTime + 0.42 * ts,
			nil
		)
		local stage2 = makeStage(
			ctx,
			crossDirX,
			crossDirZ,
			2,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 16.0, halfAngleDeg = 54 },
			startTime + 0.42 * ts,
			startTime + 0.64 * ts,
			startTime + 0.78 * ts,
			startTime + 0.94 * ts,
			nil
		)
		return makePlan(patternCode, "BasicAttack_OneTwo", startTime + 1.55 * ts, {
			{
				stageId = 1,
				stage = stage1,
				damage = ctx.baseDamage * 0.40,
				impactType = "Flinch",
				knockbackDist = 0,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.02,
				cameraShakePreset = "Light",
			},
			{
				stageId = 2,
				stage = stage2,
				damage = ctx.baseDamage * 0.65,
				impactType = "Flinch",
				knockbackDist = 6,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.04,
				cameraShakePreset = "Medium",
			},
		})
	elseif basicVariant == "TwoHandSlam" then
		local stage = makeForwardCircleStage(
			ctx,
			dirX,
			dirZ,
			1,
			6,
			15.0,
			startTime,
			startTime + 0.62 * ts,
			startTime + 0.92 * ts,
			startTime + 1.08 * ts
		)
		return makePlan(patternCode, "BasicAttack_TwoHandSlam", startTime + 2.08 * ts, {
			{
				stageId = 1,
				stage = stage,
				damage = ctx.baseDamage * 1.05,
				impactType = "Knockback",
				knockbackDist = 10,
				downDurationSec = 0,
				noInterrupt = false,
				damageOnly = false,
				playHitVfx = true,
				hideTelegraph = false,
				hitstopSec = 0.05,
				cameraShakePreset = "Medium",
			},
		})
	elseif basicVariant == "OneTwoSlam" then
		local jabDirX, jabDirZ = rotateDir2D(dirX, dirZ, math.rad(-14))
		local crossDirX, crossDirZ = rotateDir2D(dirX, dirZ, math.rad(14))
		local stage1 = makeStage(
			ctx,
			jabDirX,
			jabDirZ,
			1,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 15.0, halfAngleDeg = 50 },
			startTime,
			startTime + 0.16 * ts,
			startTime + 0.23 * ts,
			startTime + 0.46 * ts,
			nil
		)
		local stage2 = makeStage(
			ctx,
			crossDirX,
			crossDirZ,
			2,
			"BasicAttack",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 16.0, halfAngleDeg = 54 },
			startTime + 0.46 * ts,
			startTime + 0.54 * ts,
			startTime + 0.61 * ts,
			startTime + 0.84 * ts,
			nil
		)
		local stage3 = makeForwardCircleStage(
			ctx,
			dirX,
			dirZ,
			3,
			6,
			15.5,
			startTime + 0.88 * ts,
			startTime + 1.38 * ts,
			startTime + 1.68 * ts,
			startTime + 1.84 * ts
		)
		return makePlan(patternCode, "BasicAttack_OneTwoSlam", startTime + 2.84 * ts, {
			{
				stageId = 1,
				stage = stage1,
				damage = ctx.baseDamage * 0.38,
				impactType = "Flinch",
				knockbackDist = 0,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.02,
				cameraShakePreset = "Light",
			},
			{
				stageId = 2,
				stage = stage2,
				damage = ctx.baseDamage * 0.52,
				impactType = "Flinch",
				knockbackDist = 4,
				downDurationSec = 0,
				noInterrupt = true,
				damageOnly = true,
				playHitVfx = true,
				hideTelegraph = true,
				hitstopSec = 0.03,
				cameraShakePreset = "Light",
			},
			{
				stageId = 3,
				stage = stage3,
				damage = ctx.baseDamage * 1.05,
				impactType = "Knockback",
				knockbackDist = 12,
				downDurationSec = 0,
				noInterrupt = false,
				damageOnly = false,
				playHitVfx = true,
				hideTelegraph = false,
				hitstopSec = 0.055,
				cameraShakePreset = "Heavy",
			},
		})
	end

	-- Backward-compatible default LeftSwipe / RightSwipe path when basicAttackVariant is omitted.
	local variant = ctx.p065Variant
	local useDirX, useDirZ = dirX, dirZ
	local resolvedVariant = "BasicAttack_LeftSwipe"
	if variant == "RightSwipe" then
		useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(14))
		resolvedVariant = "BasicAttack_RightSwipe"
	else
		useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(-14))
	end
	local stage = makeStage(
		ctx,
		useDirX,
		useDirZ,
		1,
		"BasicAttack",
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 14, halfAngleDeg = 42 },
		startTime,
		startTime + 0.45 * ts,
		startTime + 0.70 * ts,
		startTime + 0.90 * ts,
		nil
	)
	return makePlan(patternCode, resolvedVariant, startTime + 1.95 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 0.65,
			impactType = "Flinch",
			knockbackDist = 0,
			downDurationSec = 0,
			noInterrupt = true,
			damageOnly = true,
			playHitVfx = true,
			hideTelegraph = true,
			hitstopSec = 0.025,
			cameraShakePreset = "Light",
		},
	})
end

local function buildP065(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local variant = ctx.p065Variant
	local tailBroken = ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true
	local useDirX, useDirZ = dirX, dirZ
	local radius = 15
	local halfAngleDeg = 55
	local recoverySec = 2.55
	local resolvedVariant = "P065"
	if variant == "LeftSwipe" then
		useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(-18))
		radius = 15.5
		halfAngleDeg = 50
		resolvedVariant = "P065_LeftSwipe"
	elseif variant == "RightSwipe" then
		useDirX, useDirZ = rotateDir2D(dirX, dirZ, math.rad(18))
		radius = 15.5
		halfAngleDeg = 50
		resolvedVariant = "P065_RightSwipe"
	elseif variant == "FlankCheck" then
		useDirX, useDirZ = -dirX, -dirZ
		halfAngleDeg = 65
		if tailBroken then
			radius = 10
			recoverySec = 3.05
			resolvedVariant = "P065_FlankCheck_TailBroken"
		else
			radius = 14
			resolvedVariant = "P065_FlankCheck"
		end
	end
	local stage = makeStage(
		ctx,
		useDirX,
		useDirZ,
		1,
		"P065",
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = radius, halfAngleDeg = halfAngleDeg },
		startTime,
		startTime + 0.55 * ts,
		startTime + 1.15 * ts,
		startTime + 1.35 * ts,
		nil
	)
	return makePlan(patternCode, resolvedVariant, startTime + recoverySec * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.15,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
		},
	})
end

local function buildP066LeapSlam(
	patternCode: string,
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	ts: number
): CastPlan
	local startTime = ctx.startServerTime
	local radius = if isFiniteNumber(ctx.leapSlamRadius) and (ctx.leapSlamRadius :: number) > 0
		then ctx.leapSlamRadius :: number
		else 18
	local lockAt = startTime + 0.55 * ts
	local hitStart = startTime + 1.25 * ts
	local hitEnd = startTime + 1.50 * ts
	local targetX = ctx.originX + dirX * 24
	local targetZ = ctx.originZ + dirZ * 24
	if type(ctx.targetPositions) == "table" and #ctx.targetPositions > 0 then
		local chosen = ctx.targetPositions[1]
		if ctx.mainTargetUserId ~= nil then
			for _, entry in ctx.targetPositions do
				if entry.userId == ctx.mainTargetUserId then
					chosen = entry
					break
				end
			end
		end
		if chosen ~= nil and isFiniteNumber(chosen.x) and isFiniteNumber(chosen.z) then
			targetX = chosen.x
			targetZ = chosen.z
		end
	end
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P066_LeapSlam",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = radius },
		startTime,
		lockAt,
		hitStart,
		hitEnd,
		nil
	)
	stage.originRef = "TargetPos"
	stage.originX = targetX
	stage.originZ = targetZ
	local plan = makePlan(patternCode, "P066_LeapSlam", startTime + 2.75 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.35,
			impactType = "Knockdown",
			knockbackDist = 14,
			downDurationSec = 1.1,
		},
	})
	plan.leapArcStartServerTime = lockAt
	plan.leapArcEndServerTime = hitStart
	plan.leapPeakHeight = 14
	return plan
end

local function buildP045(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local hitStart = startTime + 1.35 * ts
	local tutorial = ctx.isTutorialFirstCast == true
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P045",
		"Blockable",
		"Instant",
		{ shape = "Circle", radius = 18 },
		startTime,
		startTime + 0.65 * ts,
		hitStart,
		startTime + 1.55 * ts,
		nil
	)
	local hazard: BossHazardRules.HazardSpec? = nil
	if not tutorial then
		hazard = makeHazard(
			ctx,
			dirX,
			dirZ,
			"Periodic",
			"Unblockable",
			{ shape = "Circle", radius = 16 },
			ctx.baseDamage * 0.25,
			hitStart,
			hitStart,
			hitStart + 6.0,
			0.5,
			true,
			"P045_Residual",
			nil,
			nil,
			nil
		)
	end
	return makePlan(patternCode, "P045", startTime + 2.85 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.35,
			impactType = if tutorial then "Knockback" else "Knockdown",
			knockbackDist = if tutorial then 10 else 14,
			downDurationSec = if tutorial then 0 else 1.2,
			spawnsHazardSpec = hazard,
		},
	})
end

local function buildP041(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = makeStage(
				ctx,
				dirX,
				dirZ,
				1,
				"P041",
				"Unblockable",
				"Instant",
				{ shape = "Cone", radius = 16, halfAngleDeg = 60 },
				startTime,
				startTime + 0.45 * ts,
				startTime + 1.10 * ts,
				startTime + 1.30 * ts,
				nil
			),
			damage = ctx.baseDamage * 1.0,
			impactType = "Knockback",
			knockbackDist = 8,
			downDurationSec = 0,
		},
		{
			stageId = 2,
			stage = makeStage(
				ctx,
				dirX,
				dirZ,
				2,
				"P041",
				"Unblockable",
				"Instant",
				{ shape = "Cone", radius = 17, halfAngleDeg = 65 },
				startTime + 1.45 * ts,
				startTime + 1.90 * ts,
				startTime + 2.55 * ts,
				startTime + 2.75 * ts,
				nil
			),
			damage = ctx.baseDamage * 1.15,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
		},
		{
			stageId = 3,
			stage = makeStage(
				ctx,
				dirX,
				dirZ,
				3,
				"P041",
				"Unblockable",
				"Instant",
				{ shape = "Circle", radius = 20 },
				startTime + 2.95 * ts,
				startTime + 3.35 * ts,
				startTime + 4.05 * ts,
				startTime + 4.30 * ts,
				nil
			),
			damage = ctx.baseDamage * 1.55,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.3,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	return makePlan(patternCode, "P041", last.stage.hitEndServerTime + 1.45 * ts, stages)
end

local function resolveWaveCount(ctx: CastPlanContext): number
	local raw = ctx.waveCount
	if raw == nil then
		raw = if ctx.isEnraged == true then 2 else 1
	end
	if not isFiniteNumber(raw) then
		raw = 1
	end
	return math.clamp(math.floor(raw :: number), 1, 2)
end

local function buildP010(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local waves = resolveWaveCount(ctx)
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ
	)
	local rawHitStarts = { 1.10, 2.65 }
	local stages: { StageBlueprint } = {}
	for wave = 1, waves do
		local hitStart = startTime + rawHitStarts[wave] * ts
		local lockAt = hitStart - 0.55 * ts
		local stageStart = if wave == 1 then startTime else lockAt
		local stage = makeStage(ctx, dirX, dirZ, wave, "P010", "Jump", "Swept", {
			shape = "ExpandingJumpRing",
			radius = RING_START_R,
			ringThickness = RING_THICKNESS,
			waveHeight = WAVE_HEIGHT,
		}, stageStart, lockAt, hitStart, hitStart + 0.20 * ts, nil)
		local hazard = makeHazard(
			ctx,
			dirX,
			dirZ,
			"Swept",
			"Jump",
			{
				shape = "ExpandingJumpRing",
				radius = RING_START_R,
				ringThickness = RING_THICKNESS,
				waveHeight = WAVE_HEIGHT,
			},
			ctx.baseDamage * 1.25,
			hitStart,
			hitStart,
			hitStart + (maxReach - RING_START_R) / RING_SPEED + 0.1,
			nil,
			false,
			"P010_Wave_" .. tostring(wave),
			RING_START_R,
			RING_SPEED,
			maxReach
		)
		table.insert(stages, {
			stageId = wave,
			stage = stage,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
		})
	end
	if waves >= 2 then
		applyHitStartGaps(stages, P010_MIN_WAVE_GAP_SEC)
	end
	local last = stages[#stages]
	return makePlan(patternCode, "P010", last.stage.hitStartServerTime + 1.65 * ts, stages)
end

local function buildP001RingDonut(
	patternCode: string,
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	ts: number
): CastPlan
	local startTime = ctx.startServerTime
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = makeStage(
				ctx,
				dirX,
				dirZ,
				1,
				"P001_RingDonut",
				"Unblockable",
				"Instant",
				{ shape = "Circle", radius = 22 },
				startTime,
				startTime + 0.45 * ts,
				startTime + 1.10 * ts,
				startTime + 1.30 * ts,
				nil
			),
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 14,
			downDurationSec = 0,
		},
	}
	local tailBroken = ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true
	if not tailBroken then
		table.insert(stages, {
			stageId = 2,
			stage = makeStage(
				ctx,
				dirX,
				dirZ,
				2,
				"P001_RingDonut",
				"Unblockable",
				"Instant",
				{ shape = "Donut", innerRadius = 22.5, outerRadius = 38 },
				startTime + 1.95 * ts,
				startTime + 2.25 * ts,
				startTime + 2.95 * ts,
				startTime + 3.15 * ts,
				nil
			),
			damage = ctx.baseDamage * 1.50,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
			requiresUnbrokenPart = "Tail",
		})
		applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	end
	local last = stages[#stages]
	return makePlan(patternCode, "P001_RingDonut", last.stage.hitEndServerTime + 1.45 * ts, stages)
end

local function buildP001Cross(
	patternCode: string,
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number,
	ts: number
): CastPlan
	local startTime = ctx.startServerTime
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P001_Cross",
		"Unblockable",
		"Instant",
		{ shape = "Cross", length = 32, width = 10, angleRad = 0 },
		startTime,
		startTime + 0.55 * ts,
		startTime + 1.30 * ts,
		startTime + 1.50 * ts,
		nil
	)
	return makePlan(patternCode, "P001_Cross", startTime + 2.90 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.40,
			impactType = "Knockdown",
			knockbackDist = 14,
			downDurationSec = 1.1,
		},
	})
end

local function resolveP015BurstCount(ctx: CastPlanContext): number
	local raw = ctx.burstCount
	if raw == nil or not isFiniteNumber(raw) then
		return if ctx.isEnraged == true then 3 else 2
	end
	return math.clamp(math.floor(raw :: number), 1, 3)
end

local function resolveP015Targets(ctx: CastPlanContext): { { userId: number, x: number, z: number } }
	local targets: { { userId: number, x: number, z: number } } = {}
	if type(ctx.targetPositions) == "table" then
		for _, entry in ctx.targetPositions do
			if
				type(entry) == "table"
				and isFiniteNumber(entry.userId)
				and isFiniteNumber(entry.x)
				and isFiniteNumber(entry.z)
			then
				table.insert(targets, {
					userId = entry.userId,
					x = entry.x,
					z = entry.z,
				})
			end
		end
		table.sort(targets, function(a, b)
			return a.userId < b.userId
		end)
	end
	if #targets == 0 then
		table.insert(targets, {
			userId = 0,
			x = ctx.originX,
			z = ctx.originZ,
		})
	end
	return targets
end

local function resolveP047WaveCount(ctx: CastPlanContext): number
	if ctx.waveCount ~= nil then
		local raw = ctx.waveCount
		if not isFiniteNumber(raw) then
			raw = 1
		end
		return math.clamp(math.floor(raw :: number), 1, 3)
	end
	if ctx.p047Threshold == 35 then
		return 3
	end
	return 1
end

local function buildP002(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local lockAt = startTime + 0.75 * ts
	local hitStart = lockAt + math.max(0.80, 0.85 * ts)
	local hitEnd = hitStart + 0.25 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P002",
		"Unblockable",
		"Instant",
		{ shape = "Line", length = 68, width = 12 },
		startTime,
		lockAt,
		hitStart,
		hitEnd,
		nil
	)
	local tailBroken = ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true
	local recoveryGap = if tailBroken then 3.75 else 2.85
	local resolvedVariant = if tailBroken then "P002_TailBrokenStumble" else "P002"
	local plan = makePlan(patternCode, resolvedVariant, hitEnd + recoveryGap * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.45,
			impactType = "Launch",
			knockbackDist = 38,
			launchHeight = 18,
			downDurationSec = 1.2,
		},
	})
	local brakeLead = (if tailBroken then 0.85 else 0.45) * ts
	plan.recoveryDamageState = "GroggyExpose"
	plan.exhaustedStartServerTime = hitEnd + brakeLead
	plan.exhaustedDurationSec = math.max(1.5, recoveryGap * ts - brakeLead)
	return plan
end

local function buildP015(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local bursts = resolveP015BurstCount(ctx)
	local targets = resolveP015Targets(ctx)
	local stages: { StageBlueprint } = {}
	local stageId = 0
	for burst = 1, bursts do
		local stageStart = startTime + (burst - 1) * 1.15
		local lockAt = stageStart + 0.20
		local hitStart = lockAt + 1.10
		local hitEnd = hitStart + 0.20
		for _, target in targets do
			stageId += 1
			local stage = makeStage(
				ctx,
				dirX,
				dirZ,
				stageId,
				"P015",
				"Unblockable",
				"Instant",
				{ shape = "Circle", radius = 10 },
				stageStart,
				lockAt,
				hitStart,
				hitEnd,
				nil
			)
			stage.originRef = "TargetPos"
			stage.originX = target.x
			stage.originZ = target.z
			table.insert(stages, {
				stageId = stageId,
				stage = stage,
				damage = ctx.baseDamage * 1.10,
				impactType = "Knockback",
				knockbackDist = 10,
				downDurationSec = 0,
				dedupeGroup = "P015_Burst_" .. tostring(burst),
			})
		end
	end
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P015", last.stage.hitEndServerTime + 2.95 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "Vulnerable"
	plan.recoveryDamageState = "Vulnerable"
	return plan
end

local function buildP036(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX = if isFiniteNumber(ctx.arenaCenterX) then ctx.arenaCenterX :: number else ctx.originX
	local centerZ = if isFiniteNumber(ctx.arenaCenterZ) then ctx.arenaCenterZ :: number else ctx.originZ
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	local baseAngle = math.atan2(dirZ, dirX)
	local raw = {
		{ start = 0, lock = 0.35, hitStart = 2.20, hitEnd = 2.40, impact = "Knockback", knockback = 10, down = 0 },
		{ start = 0.35, lock = 0.70, hitStart = 4.05, hitEnd = 4.25, impact = "Knockback", knockback = 10, down = 0 },
		{ start = 0.70, lock = 1.05, hitStart = 5.90, hitEnd = 6.10, impact = "Knockdown", knockback = 16, down = 1.2 },
	}
	local stages: { StageBlueprint } = {}
	for index = 1, 3 do
		local spec = raw[index]
		local angle = baseAngle + (index - 1) * (2 * math.pi / 3)
		local stage = makeStage(
			ctx,
			dirX,
			dirZ,
			index,
			"P036",
			"Unblockable",
			"Instant",
			{
				shape = "Circle",
				radius = 16,
				isSafeArea = true,
				invertHit = true,
				dangerOriginX = centerX,
				dangerOriginZ = centerZ,
				dangerRadius = arenaRadius,
			},
			startTime + spec.start * ts,
			startTime + spec.lock * ts,
			startTime + spec.hitStart * ts,
			startTime + spec.hitEnd * ts,
			nil
		)
		stage.originRef = "ArenaCenter"
		stage.originX = centerX + 22 * math.cos(angle)
		stage.originZ = centerZ + 22 * math.sin(angle)
		table.insert(stages, {
			stageId = index,
			stage = stage,
			damage = ctx.baseDamage * 1.35,
			impactType = spec.impact,
			knockbackDist = spec.knockback,
			downDurationSec = spec.down,
			sequenceIndex = index,
		})
	end
	applyHitStartGaps(stages, 1.60)
	local last = stages[#stages]
	return makePlan(patternCode, "P036", last.stage.hitEndServerTime + 1.50 * ts, stages)
end

local function buildP047(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local waves = resolveP047WaveCount(ctx)
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ
	)
	local stages: { StageBlueprint } = {}
	for wave = 1, waves do
		local rawHitStart = 1.10 + (wave - 1) * 1.55
		local hitStart = startTime + rawHitStart * ts
		local telegraphFloor = if wave == 1 then 0.55 else BossGimmickRules.P047_WAVE_TELEGRAPH_FLOOR_SEC
		local lockAt = hitStart - math.max(0.55 * ts, if wave == 1 then 0.55 * ts else 0.45)
		local stageStart = if wave == 1 then startTime else hitStart - telegraphFloor
		if wave > 1 and hitStart - stageStart < telegraphFloor then
			stageStart = hitStart - telegraphFloor
		end
		if lockAt < stageStart then
			lockAt = stageStart
		end
		if hitStart - lockAt < 0.20 then
			lockAt = hitStart - 0.20
		end
		local stage = makeStage(ctx, dirX, dirZ, wave, "P047", "Jump", "Swept", {
			shape = "ExpandingJumpRing",
			radius = RING_START_R,
			ringThickness = RING_THICKNESS,
			waveHeight = WAVE_HEIGHT,
		}, stageStart, lockAt, hitStart, hitStart + 0.20 * ts, nil)
		local hazard = makeHazard(
			ctx,
			dirX,
			dirZ,
			"Swept",
			"Jump",
			{
				shape = "ExpandingJumpRing",
				radius = RING_START_R,
				ringThickness = RING_THICKNESS,
				waveHeight = WAVE_HEIGHT,
			},
			ctx.baseDamage * 1.25,
			hitStart,
			hitStart,
			hitStart + (maxReach - RING_START_R) / RING_SPEED + 0.1,
			nil,
			false,
			"P047_Wave_" .. tostring(wave),
			RING_START_R,
			RING_SPEED,
			maxReach
		)
		table.insert(stages, {
			stageId = wave,
			stage = stage,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
			dedupeGroup = "P047_Wave_" .. tostring(wave),
		})
	end
	applyHitStartGaps(stages, 1.50)
	local last = stages[#stages]
	local groggyStart = last.stage.hitStartServerTime + 0.85
	local plan = makePlan(patternCode, "P047", groggyStart + 3.0, stages)
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "GroggyExpose"
	plan.postLandingGroggyStartServerTime = groggyStart
	plan.postLandingGroggyDurationSec = 3.0
	return plan
end

local function arenaCenter(ctx: CastPlanContext): (number, number, number)
	local centerX = if isFiniteNumber(ctx.arenaCenterX) then ctx.arenaCenterX :: number else ctx.originX
	local centerZ = if isFiniteNumber(ctx.arenaCenterZ) then ctx.arenaCenterZ :: number else ctx.originZ
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	return centerX, centerZ, arenaRadius
end

local function rotateDir(dirX: number, dirZ: number, angleRad: number): (number, number)
	local c = math.cos(angleRad)
	local s = math.sin(angleRad)
	return dirX * c - dirZ * s, dirX * s + dirZ * c
end

local function clampP023Landing(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	centerX: number,
	centerZ: number,
	arenaRadius: number
): (number, number)
	local landX = originX + dirX * P023_CHARGE_DIST
	local landZ = originZ + dirZ * P023_CHARGE_DIST
	local maxDist = math.max(0, arenaRadius - P023_WALL_PAD)
	local dx = landX - centerX
	local dz = landZ - centerZ
	local distSq = dx * dx + dz * dz
	if distSq > maxDist * maxDist and distSq > 1e-12 then
		local dist = math.sqrt(distSq)
		landX = centerX + (dx / dist) * maxDist
		landZ = centerZ + (dz / dist) * maxDist
	end
	return landX, landZ
end

local function resolveP042Targets(ctx: CastPlanContext): { { userId: number, x: number, z: number } }
	local targets: { { userId: number, x: number, z: number } } = {}
	if type(ctx.targetPositions) == "table" then
		for _, entry in ctx.targetPositions do
			if
				type(entry) == "table"
				and isFiniteNumber(entry.userId)
				and isFiniteNumber(entry.x)
				and isFiniteNumber(entry.z)
			then
				table.insert(targets, {
					userId = entry.userId,
					x = entry.x,
					z = entry.z,
				})
			end
		end
		table.sort(targets, function(a, b)
			return a.userId < b.userId
		end)
	end
	if #targets == 0 then
		table.insert(targets, {
			userId = 0,
			x = ctx.originX,
			z = ctx.originZ,
		})
	end
	local capped: { { userId: number, x: number, z: number } } = {}
	local limit = math.min(2, #targets)
	for index = 1, limit do
		table.insert(capped, targets[index])
	end
	return capped
end

local function buildP023(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local landX, landZ = clampP023Landing(ctx.originX, ctx.originZ, dirX, dirZ, centerX, centerZ, arenaRadius)
	local actualDist =
		math.sqrt((landX - ctx.originX) * (landX - ctx.originX) + (landZ - ctx.originZ) * (landZ - ctx.originZ))
	local chargeLength = math.clamp(actualDist + 8, 22, 44)
	local stage1HitStart = startTime + 1.15 * ts
	local stage1HitEnd = stage1HitStart + 0.25 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P023",
		"Blockable",
		"Instant",
		{ shape = "Line", length = chargeLength, width = 10 },
		startTime,
		startTime + 0.50 * ts,
		stage1HitStart,
		stage1HitEnd,
		nil
	)
	local stage2Start = stage1HitEnd + 0.20 * ts
	local stage2HitStart = stage2Start + 1.35 * ts
	local stage2HitEnd = stage2HitStart + P023_BREATH_DURATION_SEC
	local stage2 = makeStage(
		ctx,
		dirX,
		dirZ,
		2,
		"P023",
		"Unblockable",
		"Swept",
		{ shape = "Cone", radius = 68, halfAngleDeg = 22 },
		stage2Start,
		stage2Start + 0.55 * ts,
		stage2HitStart,
		stage2HitEnd,
		nil
	)
	stage2.originRef = "BossLanding"
	stage2.originX = landX
	stage2.originZ = landZ
	local sweepDir = if ctx.sweepDir == -1 then -1 else 1
	local hazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Swept",
		"Unblockable",
		{ shape = "Cone", radius = 68, halfAngleDeg = 22 },
		ctx.baseDamage * 0.90,
		stage2HitStart,
		stage2HitStart,
		stage2HitEnd,
		nil,
		false,
		"P023_Breath",
		nil,
		nil,
		nil
	)
	hazard.originX = landX
	hazard.originZ = landZ
	hazard.angularSpeedRadPerSec = P023_ANGULAR_SPEED
	hazard.sweepDir = sweepDir
	hazard.innerSafeRadius = 10
	hazard.hitCooldownSec = 0.75
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.15,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 0.90,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P023", last.stage.hitEndServerTime + 1.50 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	return plan
end

local function buildP030(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local hitStart = startTime + 3.20 * ts
	local hitEnd = hitStart + 0.25 * ts
	local pizzaRadius = math.max(75, arenaRadius)
	local stage = makeStage(ctx, dirX, dirZ, 1, "P030", "Unblockable", "Instant", {
		shape = "Pizza",
		radius = pizzaRadius,
		sliceCount = 12,
		angleRad = -math.pi / 12,
		activeMask = {
			[1] = true,
			[2] = true,
			[3] = true,
			[4] = false, -- Left of boss (+90 deg)
			[5] = true,
			[6] = true,
			[7] = true,
			[8] = true,
			[9] = true,
			[10] = false, -- Right of boss (-90 deg)
			[11] = true,
			[12] = true,
		},
	}, startTime, startTime + 0.50 * ts, hitStart, hitEnd, nil)
	stage.originRef = "ArenaCenter"
	stage.originX = centerX
	stage.originZ = centerZ
	local plan = makePlan(patternCode, "P030", hitEnd + 1.50 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.65,
			impactType = "Knockdown",
			knockbackDist = 18,
			downDurationSec = 1.4,
		},
	})
	plan.castDamageState = "GroggyExpose"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	local threshold = ctx.groggyThreshold
	if threshold == nil or not isFiniteNumber(threshold) then
		threshold = math.max(100, ctx.baseDamage * 8)
	end
	plan.groggyBreakThreshold = threshold
	plan.groggyBreakDurationSec = BossGimmickRules.P030_GROGGY_DURATION_SEC
	return plan
end

local function buildP042(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local lockAt = startTime + BossGimmickRules.P042_BAIT_SEC
	local hitStart = lockAt + BossGimmickRules.P042_ESCAPE_SEC
	local hitEnd = hitStart + 0.20 * ts
	local targets = resolveP042Targets(ctx)
	local stages: { StageBlueprint } = {}
	for index, target in targets do
		local stage = makeStage(
			ctx,
			dirX,
			dirZ,
			index,
			"P042",
			"Unblockable",
			"Instant",
			{ shape = "Circle", radius = 24 },
			startTime,
			lockAt,
			hitStart,
			hitEnd,
			nil
		)
		stage.originRef = "TargetPos"
		stage.originX = target.x
		stage.originZ = target.z
		local hazard = makeHazard(
			ctx,
			dirX,
			dirZ,
			"Periodic",
			"Unblockable",
			{ shape = "Circle", radius = 24 },
			ctx.baseDamage * 0.35,
			hitStart,
			hitStart,
			startTime + BossGimmickRules.P042_POISON_DURATION_SEC,
			0.50,
			true,
			"P042_PoisonTick",
			nil,
			nil,
			nil
		)
		hazard.originX = target.x
		hazard.originZ = target.z
		hazard.groupId = BossGimmickRules.POISON_GROUP_ID
		table.insert(stages, {
			stageId = index,
			stage = stage,
			damage = ctx.baseDamage * 1.05,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
			dedupeGroup = "P042_Drop",
		})
	end
	local last = stages[#stages]
	return makePlan(patternCode, "P042", last.stage.hitEndServerTime + 1.35 * ts, stages)
end

local function buildP051(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local flowerSpawns = BossGimmickRules.resolveFlowerPositions({
		arenaCenterX = centerX,
		arenaCenterZ = centerZ,
		arenaRadius = arenaRadius,
		bossX = ctx.originX,
		bossZ = ctx.originZ,
		bossBodyRadius = ctx.bossBodyRadius,
		poisonZones = ctx.poisonZones,
		count = 1,
		baseAngleRad = math.atan2(dirZ, dirX),
	})
	local stages: { StageBlueprint } = {}
	for index = 1, 4 do
		local hitStart = startTime + (2.60 + (index - 1) * 1.45) * ts
		local lockAt = hitStart - 0.55 * ts
		local stageStart = math.max(startTime, hitStart - 1.10 * ts)
		local slashDirX, slashDirZ = rotateDir(dirX, dirZ, (index - 1) * (math.pi / 2))
		local stage = makeStage(
			ctx,
			slashDirX,
			slashDirZ,
			index,
			"P051",
			"Unblockable",
			"Instant",
			{ shape = "Cone", radius = 56, halfAngleDeg = 55 },
			stageStart,
			lockAt,
			hitStart,
			hitStart + 0.20 * ts,
			nil
		)
		local isLast = index == 4
		table.insert(stages, {
			stageId = index,
			stage = stage,
			damage = ctx.baseDamage * 1.20,
			impactType = if isLast then "Knockdown" else "Knockback",
			knockbackDist = if isLast then 16 else 10,
			downDurationSec = if isLast then 1.2 else 0,
		})
	end
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P051", last.stage.hitEndServerTime + 1.60 * ts, stages)
	plan.flowerSpawns = flowerSpawns
	return plan
end

local function buildP056(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local baseAngle = math.atan2(dirZ, dirX)
	local playerPositions: { { x: number, z: number } }? = nil
	if type(ctx.targetPositions) == "table" then
		playerPositions = {}
		for _, entry in ctx.targetPositions do
			if type(entry) == "table" then
				table.insert(playerPositions, { x = entry.x, z = entry.z })
			end
		end
	end
	local cover = BossGimmickRules.buildCoverRocks(centerX, centerZ, arenaRadius, baseAngle, playerPositions, 4.5)
	local hitStart = startTime + cover.chargeDurationSec
	local hitEnd = hitStart + 0.30 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P056",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = arenaRadius },
		startTime,
		startTime + 0.50 * ts,
		hitStart,
		hitEnd,
		nil
	)
	stage.originRef = "ArenaCenter"
	stage.originX = centerX
	stage.originZ = centerZ
	local groggySec = BossGimmickRules.resolveP056GroggySec(ctx.hpRatio)
	local groggy = groggySec > 0
	local recoveryEnd = if groggy then hitEnd + 0.50 + groggySec else hitEnd + 1.60 * ts
	local plan = makePlan(patternCode, "P056", recoveryEnd, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 2.10,
			damageMode = "MaxHpRatio",
			damageRatio = BossGimmickRules.P056_FAIL_DAMAGE_RATIO,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
	})
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = if groggy then "GroggyExpose" else "Vulnerable"
	plan.coverRocks = cover.rocks
	plan.requiresCoverCheck = true
	if groggy then
		plan.postLandingGroggyStartServerTime = hitEnd + 0.50
		plan.postLandingGroggyDurationSec = groggySec
		plan.damageStateOverride = "GroggyExpose"
		plan.syncFsmTiming = true
	end
	return plan
end

local function buildP048(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ
	)
	local rawHitStarts = { 1.35, 2.95 }
	local stages: { StageBlueprint } = {}
	for wave = 1, 2 do
		local hitStart = startTime + rawHitStarts[wave] * ts
		local lockAt = hitStart - 0.55 * ts
		local stageStart = if wave == 1 then startTime else lockAt
		local stage = makeStage(ctx, dirX, dirZ, wave, "P048", "Jump", "Swept", {
			shape = "ExpandingJumpRing",
			radius = RING_START_R,
			ringThickness = RING_THICKNESS,
			waveHeight = WAVE_HEIGHT,
		}, stageStart, lockAt, hitStart, hitStart + 0.20 * ts, nil)
		local hazard = makeHazard(
			ctx,
			dirX,
			dirZ,
			"Swept",
			"Jump",
			{
				shape = "ExpandingJumpRing",
				radius = RING_START_R,
				ringThickness = RING_THICKNESS,
				waveHeight = WAVE_HEIGHT,
			},
			ctx.baseDamage * 1.25,
			hitStart,
			hitStart,
			hitStart + (maxReach - RING_START_R) / P048_RING_SPEED + 0.1,
			nil,
			false,
			"P048_Wave_" .. tostring(wave),
			RING_START_R,
			P048_RING_SPEED,
			maxReach
		)
		table.insert(stages, {
			stageId = wave,
			stage = stage,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
			dedupeGroup = "P048_Wave_" .. tostring(wave),
		})
	end
	applyHitStartGaps(stages, P048_MIN_WAVE_GAP_SEC)
	local last = stages[#stages]
	return makePlan(patternCode, "P048", last.stage.hitEndServerTime + 1.45 * ts, stages)
end

local function buildP058(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local baseAngle = math.atan2(dirZ, dirX)
	local pillars = BossGimmickRules.buildArenaPillars(centerX, centerZ, arenaRadius, baseAngle)
	local candidates: { { userId: number, alive: boolean? } } = {}
	if type(ctx.targetPositions) == "table" then
		for _, entry in ctx.targetPositions do
			if type(entry) == "table" then
				table.insert(candidates, { userId = entry.userId })
			end
		end
	end
	local targets = BossGimmickRules.selectDumbbellTargets(candidates, ctx.mainTargetUserId)
	if #targets == 0 then
		targets = { 0 }
	end
	local dumbbellSpawns: { DumbbellSpawn } = {}
	for index, userId in targets do
		-- Behind the boss, away from the target.
		local angle = baseAngle + math.pi + (index - 1) * 0.6
		local back = BossGimmickRules.P058_SPAWN_BACK_OFFSET
		local spawnX = ctx.originX + back * math.cos(angle)
		local spawnZ = ctx.originZ + back * math.sin(angle)
		local offX, offZ = spawnX - centerX, spawnZ - centerZ
		local offDist = math.sqrt(offX * offX + offZ * offZ)
		local maxR = math.max(2, arenaRadius - 4)
		if offDist > maxR then
			spawnX = centerX + (offX / offDist) * maxR
			spawnZ = centerZ + (offZ / offDist) * maxR
		end
		table.insert(dumbbellSpawns, {
			targetUserId = userId,
			x = spawnX,
			z = spawnZ,
			damage = ctx.baseDamage * 1.30,
			armedAt = startTime + BossGimmickRules.P058_ARM_DELAY_SEC,
		})
	end
	local hitStart = startTime + 1.15 * ts
	local hitEnd = hitStart + 0.20 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P058",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 12 },
		startTime,
		startTime + 0.50 * ts,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(patternCode, "P058", hitEnd + 1.10 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 0.90,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
		},
	})
	plan.arenaPillars = pillars
	plan.dumbbellSpawns = dumbbellSpawns
	return plan
end

local function buildP055(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local stage1HitStart = startTime + 1.65 * ts
	local stage1HitEnd = stage1HitStart + 0.25 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P055",
		"Unblockable",
		"Instant",
		{ shape = "Star", rayCount = 5, length = 84, width = 16, angleRad = 0 },
		startTime,
		startTime + 0.70 * ts,
		stage1HitStart,
		stage1HitEnd,
		nil
	)
	local delay = if ctx.pillarWeakened == true then BossGimmickRules.P055_WEAKENED_SPIN_DELAY_SEC else 0
	local stage2Start = stage1HitEnd + 0.35 * ts + delay
	local stage2HitStart = stage2Start + 1.15 * ts
	local stage2HitEnd = stage2HitStart + 3.00
	local stage2 = makeStage(
		ctx,
		dirX,
		dirZ,
		2,
		"P055",
		"Unblockable",
		"Periodic",
		{ shape = "Circle", radius = 32 },
		stage2Start,
		stage2Start + 0.45 * ts,
		stage2HitStart,
		stage2HitEnd,
		0.50
	)
	local hazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Periodic",
		"Unblockable",
		{ shape = "Circle", radius = 32 },
		ctx.baseDamage * 0.70,
		stage2HitStart,
		stage2HitStart,
		stage2HitEnd,
		0.50,
		false,
		"P055_Spin",
		nil,
		nil,
		nil
	)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.45,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 0.70,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
			dedupeGroup = "P055_Spin",
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P055", last.stage.hitEndServerTime + 1.80 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	return plan
end

local function clampInsideArena(
	x: number,
	z: number,
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	pad: number
): (number, number)
	local maxDist = math.max(0, arenaRadius - pad)
	local dx = x - centerX
	local dz = z - centerZ
	local distSq = dx * dx + dz * dz
	if distSq > maxDist * maxDist and distSq > 1e-12 then
		local dist = math.sqrt(distSq)
		return centerX + (dx / dist) * maxDist, centerZ + (dz / dist) * maxDist
	end
	return x, z
end

local function collectPlanTargets(ctx: CastPlanContext): { { userId: number, x: number, z: number } }
	local targets: { { userId: number, x: number, z: number } } = {}
	if type(ctx.targetPositions) == "table" then
		for _, entry in ctx.targetPositions do
			if
				type(entry) == "table"
				and isFiniteNumber(entry.userId)
				and isFiniteNumber(entry.x)
				and isFiniteNumber(entry.z)
			then
				table.insert(targets, {
					userId = entry.userId,
					x = entry.x,
					z = entry.z,
				})
			end
		end
		table.sort(targets, function(a, b)
			return a.userId < b.userId
		end)
	end
	return targets
end

local function resolveP044SnipeTarget(ctx: CastPlanContext, now: number): { userId: number, x: number, z: number }?
	local targets = collectPlanTargets(ctx)
	if #targets == 0 then
		return nil
	end
	local candidates: { { userId: number, distance: number, alive: boolean? } } = {}
	local byId: { [number]: { userId: number, x: number, z: number } } = {}
	for _, target in targets do
		local dx = target.x - ctx.originX
		local dz = target.z - ctx.originZ
		table.insert(candidates, {
			userId = target.userId,
			distance = math.sqrt(dx * dx + dz * dz),
			alive = true,
		})
		byId[target.userId] = target
	end
	local eligible = BossGimmickRules.filterEligibleSnipeTargets(candidates, ctx.activePrisons, now)
	local best: { userId: number, x: number, z: number }? = nil
	local bestDist = -1
	for _, candidate in eligible do
		local target = byId[candidate.userId]
		if target ~= nil then
			local farther = candidate.distance > bestDist + 1e-12
			local tiedCloserId = math.abs(candidate.distance - bestDist) <= 1e-12
				and (best == nil or target.userId < best.userId)
			if farther or tiedCloserId then
				best = target
				bestDist = candidate.distance
			end
		end
	end
	return best
end

local function resolveP054Target(
	ctx: CastPlanContext,
	dirX: number,
	dirZ: number
): { userId: number, x: number, z: number }
	local targets = collectPlanTargets(ctx)
	if #targets == 0 then
		return {
			userId = 0,
			x = ctx.originX + dirX * P054_EMPTY_TARGET_DIST,
			z = ctx.originZ + dirZ * P054_EMPTY_TARGET_DIST,
		}
	end
	if #targets == 1 then
		return targets[1]
	end
	if ctx.mainTargetUserId ~= nil then
		for _, target in targets do
			if target.userId ~= ctx.mainTargetUserId then
				return target
			end
		end
	end
	return targets[1]
end

local function resolvePrisonWeakDir(
	targetX: number,
	targetZ: number,
	centerX: number,
	centerZ: number,
	dirX: number,
	dirZ: number
): (number, number)
	local toCenterX = centerX - targetX
	local toCenterZ = centerZ - targetZ
	local lenSq = toCenterX * toCenterX + toCenterZ * toCenterZ
	if lenSq <= 1e-12 then
		return dirX, dirZ
	end
	local len = math.sqrt(lenSq)
	return toCenterX / len, toCenterZ / len
end

local function buildP046(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, _ts: number): CastPlan
	local startTime = ctx.startServerTime
	local hitStart = startTime + 0.95
	local timeline = BossGimmickRules.buildP046Timeline(hitStart)
	local hitEnd = timeline.reflectEndAt
	local recoveryEnd = timeline.exhaustedEndAt
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P046",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = 16 },
		startTime,
		startTime + 0.45,
		hitStart,
		hitEnd,
		nil
	)
	local reflectStart = hitStart
	local reflectEnd = hitEnd
	local plan = makePlan(patternCode, "P046", recoveryEnd, {
		{
			stageId = 1,
			stage = stage,
			damage = 0,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
		},
	})
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "Reflect"
	plan.recoveryDamageState = timeline.damageStateOverride
	plan.damageStateOverride = timeline.damageStateOverride
	plan.reflectWindowStartServerTime = reflectStart
	plan.reflectWindowEndServerTime = reflectEnd
	plan.exhaustedStartServerTime = reflectEnd
	plan.exhaustedDurationSec = BossGimmickRules.P046_EXHAUSTED_DURATION_SEC
	plan.syncFsmTiming = true
	plan.reflectDamageRatio = BossGimmickRules.P046_REFLECT_DAMAGE_RATIO
	return plan
end

local function buildP059(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local invulnStart = startTime + 0.45 * ts
	local invulnEnd = invulnStart + BossGimmickRules.P059_AIRBORNE_DURATION_SEC
	local stage1HitStart = invulnEnd + 0.15
	local stage1HitEnd = stage1HitStart + 0.20 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P059",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 18 },
		startTime,
		startTime + 0.45 * ts,
		stage1HitStart,
		stage1HitEnd,
		nil
	)
	local stage2HitStart = stage1HitStart + 1.35 * ts
	local stage2HitEnd = stage2HitStart + 0.20 * ts
	local stage2 = makeStage(
		ctx,
		dirX,
		dirZ,
		2,
		"P059",
		"Unblockable",
		"Instant",
		{ shape = "Donut", innerRadius = 18.5, outerRadius = 76 },
		stage1HitStart - 0.30 * ts,
		stage1HitStart,
		stage2HitStart,
		stage2HitEnd,
		nil
	)
	local stage3HitStart = stage2HitStart + 1.55 * ts
	local stage3HitEnd = stage3HitStart + 0.25 * ts
	local stage3 = makeStage(
		ctx,
		dirX,
		dirZ,
		3,
		"P059",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 22 },
		stage2HitStart - 0.20 * ts,
		stage2HitStart + 0.20 * ts,
		stage3HitStart,
		stage3HitEnd,
		nil
	)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 1.35,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
		{
			stageId = 3,
			stage = stage3,
			damage = ctx.baseDamage * 1.55,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P059", last.stage.hitEndServerTime + 1.60 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.invulnWindowStartServerTime = invulnStart
	plan.invulnWindowEndServerTime = invulnEnd
	return plan
end

local function buildP044(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local cloneX = ctx.originX + -dirZ * BossGimmickRules.P044_CLONE_LATERAL_OFFSET
	local cloneZ = ctx.originZ + dirX * BossGimmickRules.P044_CLONE_LATERAL_OFFSET
	cloneX, cloneZ = clampInsideArena(cloneX, cloneZ, centerX, centerZ, arenaRadius, P044_ARENA_PAD)
	local lockAt = startTime + 0.70 * ts
	local hitStart = lockAt + math.max(0.80, 0.85 * ts)
	local hitEnd = hitStart + 0.25 * ts
	local snipeDirX = dirX
	local snipeDirZ = dirZ
	local snipeTarget = resolveP044SnipeTarget(ctx, startTime)
	if snipeTarget ~= nil then
		local aimX = snipeTarget.x - cloneX
		local aimZ = snipeTarget.z - cloneZ
		snipeDirX, snipeDirZ = normalizeDir(aimX, aimZ)
	end
	local stage = makeStage(
		ctx,
		snipeDirX,
		snipeDirZ,
		1,
		"P044",
		"Unblockable",
		"Instant",
		{ shape = "Line", length = 87, width = 20 },
		startTime,
		lockAt,
		hitStart,
		hitEnd,
		nil
	)
	stage.originX = cloneX
	stage.originZ = cloneZ
	local recoveryGap = 1.40 * ts
	local brakeLead = 0.25 * ts
	local plan = makePlan(patternCode, "P044", hitEnd + recoveryGap, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.50,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
	})
	plan.cloneOrigin = { x = cloneX, z = cloneZ }
	plan.recoveryDamageState = "GroggyExpose"
	plan.exhaustedStartServerTime = hitEnd + brakeLead
	plan.exhaustedDurationSec = math.max(1.15, recoveryGap - brakeLead)
	return plan
end

local function buildP054(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ = arenaCenter(ctx)
	local target = resolveP054Target(ctx, dirX, dirZ)
	local weakDirX, weakDirZ = resolvePrisonWeakDir(target.x, target.z, centerX, centerZ, dirX, dirZ)
	local detonateAt = startTime + BossGimmickRules.P054_CHARGE_DURATION_SEC
	local hitEnd = detonateAt + 0.25 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P054",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 10 },
		startTime,
		startTime + 0.20,
		detonateAt,
		hitEnd,
		nil
	)
	stage.originRef = "TargetPos"
	stage.originX = target.x
	stage.originZ = target.z
	local wallHp = BossGimmickRules.P054_WALL_SCORE_REQUIRED
	local plan = makePlan(patternCode, "P054", hitEnd + 1.50 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.95,
			impactType = "Stun",
			knockbackDist = 12,
			downDurationSec = 0,
			stunDurationSec = BossGimmickRules.P054_STUN_DURATION_SEC,
		},
	})
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	plan.prisonSpawn = {
		targetUserId = target.userId,
		x = target.x,
		z = target.z,
		weakDirX = weakDirX,
		weakDirZ = weakDirZ,
		wallHp = wallHp,
		detonateAt = detonateAt,
	}
	return plan
end

local function collectLivingUserIds(ctx: CastPlanContext, limit: number): { number }
	local targets = collectPlanTargets(ctx)
	local userIds: { number } = {}
	for _, target in targets do
		table.insert(userIds, target.userId)
		if #userIds >= limit then
			break
		end
	end
	return userIds
end

local function buildP062(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local lockAt = startTime + 0.50 * ts
	local hitStart = lockAt + math.max(0.80, 0.85 * ts)
	local hitEnd = hitStart + 0.20 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P062",
		"Unblockable",
		"Instant",
		{ shape = "Line", length = 68, width = 24 },
		startTime,
		lockAt,
		hitStart,
		hitEnd,
		nil
	)
	local candidateAngle = math.atan2(dirZ, dirX)
	local safeAngle =
		BossGimmickRules.resolveSafeVAngle(ctx.originX, ctx.originZ, centerX, centerZ, arenaRadius, candidateAngle)
	local pizzaDirX = math.cos(safeAngle)
	local pizzaDirZ = math.sin(safeAngle)
	local stage2HitStart = hitStart + 1.45 * ts
	local stage2HitEnd = stage2HitStart + 0.25 * ts
	local pizzaMask: { [number]: boolean } = {}
	for sliceIndex = 1, 12 do
		pizzaMask[sliceIndex] = P062_SAFE_V_MASK[sliceIndex] == true
	end
	local stage2 = makeStage(ctx, pizzaDirX, pizzaDirZ, 2, "P062", "Unblockable", "Instant", {
		shape = "Pizza",
		sliceCount = 12,
		radius = 60,
		angleRad = 0,
		activeMask = pizzaMask,
	}, hitStart - 0.15 * ts, hitEnd, stage2HitStart, stage2HitEnd, nil)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 1.55,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P062", last.stage.hitEndServerTime + 1.50 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	return plan
end

local function buildP038(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local safeDome =
		BossGimmickRules.createSafeDome(ctx.originX, ctx.originZ, centerX, centerZ, arenaRadius, startTime + 4.4)
	local stage1HitStart = startTime + 1.65
	local stage1HitEnd = stage1HitStart + 0.30 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P038",
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 46, halfAngleDeg = 135 },
		startTime,
		startTime + 0.80,
		stage1HitStart,
		stage1HitEnd,
		nil
	)
	local stage2HitStart = stage1HitStart + 1.45 * ts
	local stage2HitEnd = stage2HitStart + 0.30 * ts
	local stage2 = makeStage(
		ctx,
		-dirX,
		-dirZ,
		2,
		"P038",
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 46, halfAngleDeg = 135 },
		stage1HitStart,
		stage1HitEnd,
		stage2HitStart,
		stage2HitEnd,
		nil
	)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.35,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 1.45,
			impactType = "Knockdown",
			knockbackDist = 14,
			downDurationSec = 1.1,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P038", last.stage.hitEndServerTime + 1.50 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	plan.safeDomeSpawn = safeDome
	return plan
end

local function buildP028(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local userIds = collectLivingUserIds(ctx, 4)
	local expiresAt = startTime + BossGimmickRules.P028_DURATION_SEC
	local hitStart = startTime + 0.80 * ts
	local hitEnd = hitStart + 0.20 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P028",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = 16 },
		startTime,
		startTime + 0.40 * ts,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(patternCode, "P028", hitEnd + 0.80 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = 0,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
		},
	})
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.chainTetherSpawn = {
		userIds = userIds,
		expiresAt = expiresAt,
	}
	return plan
end

local function buildP032(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local lockAt = startTime + 0.55 * ts
	local outHitStart = lockAt + math.max(0.80, 0.85 * ts)
	local outHitEnd = outHitStart + 0.20 * ts
	local retHitStart = outHitStart + BossGimmickRules.P032_RETURN_DELAY_SEC
	local retHitEnd = retHitStart + 0.20 * ts
	local retStart = outHitEnd
	local retLock = math.max(retStart, retHitStart - 0.40 * ts)
	local angles = { math.rad(-60), 0, math.rad(60) }
	local stages: { StageBlueprint } = {}
	for index, angle in angles do
		local slashDirX, slashDirZ = rotateDir(dirX, dirZ, angle)
		local stage = makeStage(
			ctx,
			slashDirX,
			slashDirZ,
			index,
			"P032",
			"Unblockable",
			"Instant",
			{ shape = "Line", length = 88, width = 14 },
			startTime,
			lockAt,
			outHitStart,
			outHitEnd,
			nil
		)
		table.insert(stages, {
			stageId = index,
			stage = stage,
			damage = ctx.baseDamage * 1.15,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			dedupeGroup = "P032_Out",
		})
	end
	for index, angle in angles do
		local slashDirX, slashDirZ = rotateDir(dirX, dirZ, angle)
		local stageId = index + 3
		local stage = makeStage(
			ctx,
			slashDirX,
			slashDirZ,
			stageId,
			"P032",
			"Unblockable",
			"Instant",
			{ shape = "Line", length = 88, width = 14 },
			retStart,
			retLock,
			retHitStart,
			retHitEnd,
			nil
		)
		table.insert(stages, {
			stageId = stageId,
			stage = stage,
			damage = ctx.baseDamage * 1.35,
			damageMode = "MaxHpRatio",
			damageRatio = BossGimmickRules.P032_RECALL_DAMAGE_RATIO,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			dedupeGroup = "P032_Ret",
		})
	end
	local plan = makePlan(patternCode, "P032", retHitEnd + 1.50 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "Vulnerable"
	plan.recoveryDamageState = "Vulnerable"
	return plan
end

local function buildP034(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, _ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local playerCount = 1
	if type(ctx.targetPositions) == "table" then
		playerCount = math.max(1, #ctx.targetPositions)
	end
	local expiresAt = startTime + BossGimmickRules.P034_DURATION_SEC
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ
	)
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P034",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = maxReach },
		startTime,
		startTime + 0.40,
		expiresAt,
		expiresAt + 0.30,
		nil
	)
	stage.originRef = "ArenaCenter"
	stage.originX = centerX
	stage.originZ = centerZ
	local plan = makePlan(patternCode, "P034", expiresAt + 2.00 * _ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 2.10,
			impactType = "Knockdown",
			knockbackDist = 20,
			downDurationSec = 1.4,
		},
	})
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "Invulnerable"
	plan.recoveryDamageState = "Vulnerable"
	plan.invulnWindowStartServerTime = startTime + 0.40
	plan.invulnWindowEndServerTime = expiresAt
	plan.spearBarrierSpawn = {
		hitsRequired = BossGimmickRules.P034_HITS_PER_PLAYER * math.clamp(playerCount, 1, 4),
		expiresAt = expiresAt,
	}
	return plan
end

local function buildP008(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local arenaRadius = if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ
	)
	local mode: BossGimmickRules.GazeMode = if ctx.gazeMode == "LookAt" then "LookAt" else "LookAway"
	local checkAt = startTime + 2.0
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P008",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = maxReach },
		startTime,
		startTime + 0.40,
		checkAt,
		checkAt + 0.25,
		nil
	)
	local plan = makePlan(patternCode, "P008", checkAt + 1.60 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.40,
			impactType = "Stun",
			knockbackDist = 10,
			downDurationSec = 0,
			stunDurationSec = BossGimmickRules.P008_STUN_DURATION_SEC,
		},
	})
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	plan.gazeCheck = {
		mode = mode,
		checkAtServerTime = checkAt,
	}
	return plan
end

local function buildP014(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local chargeDuration = BossGimmickRules.P014_CHARGE_DURATION_SEC
	local safeDome = BossGimmickRules.createSafeDome(
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ,
		arenaRadius,
		startTime + chargeDuration + 0.6
	)
	local playerRows: { { x: number, z: number } } = {}
	if type(ctx.targetPositions) == "table" then
		for _, entry in ctx.targetPositions do
			if type(entry) == "table" and isFiniteNumber(entry.x) and isFiniteNumber(entry.z) then
				table.insert(playerRows, { x = entry.x, z = entry.z })
			end
		end
	end
	local reachableDome, resolvedCharge =
		BossGimmickRules.resolveSafeDomeReachability(safeDome, playerRows, chargeDuration, centerX, centerZ)
	safeDome = reachableDome
	chargeDuration = resolvedCharge
	local chargeEnd = startTime + chargeDuration
	safeDome.expiresAt = chargeEnd + 0.6
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ
	)
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P014",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = maxReach },
		startTime,
		startTime + 0.50,
		chargeEnd,
		chargeEnd + 0.35,
		nil
	)
	stage.originRef = "ArenaCenter"
	stage.originX = centerX
	stage.originZ = centerZ
	local plan = makePlan(patternCode, "P014", chargeEnd + 2.20 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 2.30,
			damageMode = "LethalCurrentHp",
			impactType = "Knockdown",
			knockbackDist = 22,
			downDurationSec = 1.5,
		},
	})
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "Invulnerable"
	plan.recoveryDamageState = "Vulnerable"
	plan.invulnWindowStartServerTime = startTime + 0.40
	plan.invulnWindowEndServerTime = chargeEnd
	plan.safeDomeSpawn = safeDome
	return plan
end

local function buildP022(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local braziers = BossGimmickRules.createBraziers(centerX, centerZ, arenaRadius, math.atan2(dirZ, dirX))
	local hitStart = startTime + 1.35 * ts
	local hitEnd = hitStart + 0.25 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P022",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 22 },
		startTime,
		startTime + 0.60 * ts,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(patternCode, "P022", hitEnd + 1.40 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.15,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
		},
	})
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.brazierSpawns = braziers
	return plan
end

local function buildP031(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local userIds = collectLivingUserIds(ctx, 2)
	local booms = BossGimmickRules.createCrossBoomerangs(
		1,
		userIds,
		ctx.originX,
		ctx.originZ,
		math.atan2(dirZ, dirX),
		ctx.baseDamage * 1.35,
		startTime + BossGimmickRules.P031_DURATION_SEC,
		startTime
	)
	local hitStart = startTime + 1.10 * ts
	local hitEnd = hitStart + 0.20 * ts
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P031",
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = 14 },
		startTime,
		startTime + 0.50 * ts,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(patternCode, "P031", hitEnd + 1.30 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 0.90,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
		},
	})
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.crossBoomerangSpawns = booms
	return plan
end

local function buildP006(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ
	)
	local invulnStart = startTime + 0.45 * ts
	local invulnEnd = invulnStart + BossGimmickRules.P006_AIRBORNE_DURATION_SEC
	local stage1HitStart = invulnEnd + 0.20
	local stage1HitEnd = stage1HitStart + 0.25 * ts
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P006",
		"Blockable",
		"Instant",
		{ shape = "Circle", radius = 44 },
		startTime,
		startTime + 0.45 * ts,
		stage1HitStart,
		stage1HitEnd,
		nil
	)
	local stage2HitStart = stage1HitStart + BossGimmickRules.P006_POST_LAND_JUMP_DELAY_SEC
	local stage2HitEnd = stage2HitStart + 0.20 * ts
	local stage2 = makeStage(ctx, dirX, dirZ, 2, "P006", "Jump", "Swept", {
		shape = "ExpandingJumpRing",
		radius = P006_RING_START_R,
		ringThickness = RING_THICKNESS,
		waveHeight = WAVE_HEIGHT,
	}, stage1HitStart, stage1HitEnd, stage2HitStart, stage2HitEnd, nil)
	local hazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Swept",
		"Jump",
		{
			shape = "ExpandingJumpRing",
			radius = P006_RING_START_R,
			ringThickness = RING_THICKNESS,
			waveHeight = WAVE_HEIGHT,
		},
		ctx.baseDamage * 1.30,
		stage2HitStart,
		stage2HitStart,
		stage2HitStart + (maxReach - P006_RING_START_R) / P006_RING_SPEED + 0.1,
		nil,
		false,
		"P006_Wave",
		P006_RING_START_R,
		P006_RING_SPEED,
		maxReach
	)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = ctx.baseDamage * 1.45,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 1.30,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P006", last.stage.hitEndServerTime + 1.80 * ts, stages)
	plan.castDamageState = "HyperArmor"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.invulnWindowStartServerTime = invulnStart
	plan.invulnWindowEndServerTime = invulnEnd
	return plan
end

local function buildP025(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, _arenaRadius = arenaCenter(ctx)
	local innerRadius = BossGimmickRules.P025_MIN_SAFE_RADIUS
	local frostStart = startTime + 1.40
	local hitStart = frostStart
	local hitEnd = hitStart + 0.30
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P025",
		"Gimmick",
		"Instant",
		{ shape = "Circle", radius = innerRadius },
		startTime,
		startTime + 0.60,
		hitStart,
		hitEnd,
		nil
	)
	stage.originRef = "ArenaCenter"
	stage.originX = centerX
	stage.originZ = centerZ
	local plan = makePlan(patternCode, "P025", hitEnd + 1.60 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = 0,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
		},
	})
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "Vulnerable"
	plan.frostShrinkStartServerTime = frostStart
	return plan
end

local function buildP061(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ
	)
	local tailBroken = type(ctx.brokenParts) == "table" and ctx.brokenParts.Tail == true
	local cloneCount = if tailBroken then 1 else 3
	local ring =
		BossGimmickRules.createMovingSafeRing(centerX, centerZ, arenaRadius, math.atan2(dirZ, dirX), startTime, 5.8)
	local stages: { StageBlueprint } = {}
	for index = 1, cloneCount do
		local hitStart = startTime + 1.80 + (index - 1) * 1.45
		local hitEnd = hitStart + 0.20
		local lockAt = hitStart - 0.50
		local stageStart = math.max(startTime, hitStart - 1.00)
		local stage = makeStage(
			ctx,
			dirX,
			dirZ,
			index,
			"P061",
			"Unblockable",
			"Instant",
			{ shape = "Circle", radius = maxReach },
			stageStart,
			lockAt,
			hitStart,
			hitEnd,
			nil
		)
		stage.originRef = "ArenaCenter"
		stage.originX = centerX
		stage.originZ = centerZ
		local isLast = index == cloneCount
		table.insert(stages, {
			stageId = index,
			stage = stage,
			damage = ctx.baseDamage * 1.35,
			impactType = if isLast then "Knockdown" else "Knockback",
			knockbackDist = if isLast then 16 else 12,
			downDurationSec = if isLast then 1.2 else 0,
		})
	end
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	local plan = makePlan(patternCode, "P061", last.stage.hitEndServerTime + 2.00 * ts, stages)
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "HyperArmor"
	plan.recoveryDamageState = "Vulnerable"
	plan.movingSafeRing = ring
	plan.p061CloneCount = cloneCount
	return plan
end

local function buildP035(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local centerX, centerZ, arenaRadius = arenaCenter(ctx)
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		arenaRadius,
		ctx.originX,
		ctx.originZ,
		centerX,
		centerZ
	)
	local lockAt = startTime + 0.70
	local stage1HitStart = lockAt + BossGimmickRules.P035_BEAM_ESCAPE_SEC
	local stage1HitEnd = stage1HitStart + 0.90
	local stage2HitStart = math.max(stage1HitStart + 1.50, stage1HitEnd + 0.15)
	local stage2HitEnd = stage2HitStart + 0.20 * ts
	local groggyStart = stage2HitEnd + 0.85
	local stage1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P035",
		"Unblockable",
		"Periodic",
		{ shape = "Line", length = 68, width = 24 },
		startTime,
		lockAt,
		stage1HitStart,
		stage1HitEnd,
		P035_BEAM_TICK_SEC
	)
	local beamHazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Periodic",
		"Unblockable",
		{ shape = "Line", length = 68, width = 24 },
		0,
		stage1HitStart,
		stage1HitStart,
		stage1HitEnd,
		P035_BEAM_TICK_SEC,
		false,
		"P035_Beam",
		nil,
		nil,
		nil
	)
	local stage2 = makeStage(ctx, dirX, dirZ, 2, "P035", "Jump", "Swept", {
		shape = "ExpandingJumpRing",
		radius = P035_RING_START_R,
		ringThickness = RING_THICKNESS,
		waveHeight = WAVE_HEIGHT,
	}, stage1HitStart, stage1HitStart + 0.35 * ts, stage2HitStart, stage2HitEnd, nil)
	local hazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Swept",
		"Jump",
		{
			shape = "ExpandingJumpRing",
			radius = P035_RING_START_R,
			ringThickness = RING_THICKNESS,
			waveHeight = WAVE_HEIGHT,
		},
		ctx.baseDamage * 1.35,
		stage2HitStart,
		stage2HitStart,
		stage2HitStart + (maxReach - P035_RING_START_R) / P035_RING_SPEED + 0.1,
		nil,
		false,
		"P035_Wave",
		P035_RING_START_R,
		P035_RING_SPEED,
		maxReach
	)
	local stages: { StageBlueprint } = {
		{
			stageId = 1,
			stage = stage1,
			damage = 0,
			damageMode = "MaxHpRatio",
			damageRatio = 0.10,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			spawnsHazardSpec = beamHazard,
		},
		{
			stageId = 2,
			stage = stage2,
			damage = ctx.baseDamage * 1.35,
			damageMode = "MaxHpRatio",
			damageRatio = BossGimmickRules.P035_WAVE_DAMAGE_RATIO,
			impactType = "Knockback",
			knockbackDist = 0,
			downDurationSec = 0,
			spawnsHazardSpec = hazard,
		},
	}
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
	local last = stages[#stages]
	groggyStart = last.stage.hitEndServerTime + 0.85
	if stages[1].stage.hitEndServerTime > stages[2].stage.hitStartServerTime - 0.15 then
		stages[1].stage.hitEndServerTime = stages[2].stage.hitStartServerTime - 0.15
	end
	if stages[1].spawnsHazardSpec ~= nil then
		stages[1].spawnsHazardSpec.expiresAt = stages[1].stage.hitEndServerTime
	end
	local plan = makePlan(patternCode, "P035", groggyStart + BossGimmickRules.P035_CLIMAX_GROGGY_SEC, stages)
	plan.castDamageState = "SuperArmorHard"
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = "GroggyExpose"
	plan.postLandingGroggyStartServerTime = groggyStart
	plan.postLandingGroggyDurationSec = BossGimmickRules.P035_CLIMAX_GROGGY_SEC
	return plan
end

-- ============================================================================
-- Boss Combat Redesign v3.2: Common Neutral Pool (N01..N10) & Pilot Supplements
-- Invariant timing floors are preserved regardless of AttackSpeed/Enrage multipliers.
-- All neutral moves use damageOnly = false, noInterrupt = false to forbid face-tanking.
-- ============================================================================

local function clampPointInArena(
	x: number,
	z: number,
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	margin: number
): (number, number)
	local maxR = math.max(2, arenaRadius - margin)
	local dx = x - centerX
	local dz = z - centerZ
	local distSq = dx * dx + dz * dz
	if distSq <= maxR * maxR or distSq <= 1e-8 then
		return x, z
	end
	local dist = math.sqrt(distSq)
	return centerX + (dx / dist) * maxR, centerZ + (dz / dist) * maxR
end

local function isTailBroken(ctx: CastPlanContext): boolean
	return ctx.brokenParts ~= nil and ctx.brokenParts.Tail == true
end

-- B6-B8 Small/Medium burst windows: { intact, tail broken } recovery seconds.
local BURST_RECOVERY_SEC: { [string]: { number } } = {
	N01 = { 1.40, 1.40 },
	N04 = { 1.50, 1.50 },
	N03 = { 2.80, 3.30 },
	N06 = { 2.70, 3.20 },
	N07 = { 2.70, 3.20 },
}

local function burstRecovery(ctx: CastPlanContext, code: string): number?
	local id = ctx.monsterId
	local window = BURST_RECOVERY_SEC[code]
	if window == nil or (id ~= 106 and id ~= 107 and id ~= 108) then
		return nil
	end
	return if isTailBroken(ctx) then window[2] else window[1]
end

local function buildN01(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Fast same-axis 2-hit combo (Pomeranian QuadPunch grouped as 2 punish-safe danger ticks).
	local startTime = ctx.startServerTime
	local isQuad = ctx.monsterId == 115
	local hit1Start = startTime + 0.45
	local hit1End = hit1Start + 0.18
	local hit2Start = startTime + 0.78
	local hit2End = hit2Start + 0.18
	local recoveryEnd = hit2End + 1.40
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 15.0, halfAngleDeg = 46 },
		startTime,
		startTime + 0.30,
		hit1Start,
		hit1End,
		nil
	)
	local s2 = makeStage(
		ctx,
		dirX,
		dirZ,
		2,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 16.0, halfAngleDeg = 50 },
		hit1Start,
		hit1Start + 0.22,
		hit2Start,
		hit2End,
		nil
	)
	return makePlan(patternCode, if isQuad then "N01_Quad" else "N01", recoveryEnd, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 0.85,
			impactType = "Flinch",
			knockbackDist = 0,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.03,
			cameraShakePreset = "Light",
		},
		{
			stageId = 2,
			stage = s2,
			damage = ctx.baseDamage * 1.00,
			impactType = "Knockback",
			knockbackDist = 10,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.04,
			cameraShakePreset = "Medium",
		},
	})
end

local function buildN02(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- 3-hit finisher: 1st light 0.50s, 2nd light 0.95s, 3rd heavy distinct >=0.65s telegraph at 1.75s.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local h1Start = startTime + 0.50
	local h1End = h1Start + 0.16
	local h2Start = startTime + 0.95
	local h2End = h2Start + 0.16
	local h3Start = h2End + 0.65 -- >= 0.65s distinct heavy finisher telegraph
	local h3End = h3Start + 0.22
	local recoverySec = if tailBroken then 2.40 else 2.00
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 15.5, halfAngleDeg = 48 },
		startTime,
		startTime + 0.34,
		h1Start,
		h1End,
		nil
	)
	local s2 = makeStage(
		ctx,
		dirX,
		dirZ,
		2,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 16.0, halfAngleDeg = 52 },
		h1Start,
		h1Start + 0.30,
		h2Start,
		h2End,
		nil
	)
	local s3 = makeStage(
		ctx,
		dirX,
		dirZ,
		3,
		patternCode,
		"Blockable",
		"Instant",
		{ shape = "Cone", radius = 18.0, halfAngleDeg = 60 },
		h2End,
		h3Start - 0.22,
		h3Start,
		h3End,
		nil
	)
	return makePlan(patternCode, if tailBroken then "N02_TailBroken" else "N02", h3End + recoverySec, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 0.80,
			impactType = "Flinch",
			knockbackDist = 0,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.03,
			cameraShakePreset = "Light",
		},
		{
			stageId = 2,
			stage = s2,
			damage = ctx.baseDamage * 0.90,
			impactType = "Flinch",
			knockbackDist = 0,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.03,
			cameraShakePreset = "Light",
		},
		{
			stageId = 3,
			stage = s3,
			damage = ctx.baseDamage * 1.35,
			impactType = "Knockdown",
			knockbackDist = 14,
			downDurationSec = 1.1,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.06,
			cameraShakePreset = "Heavy",
		},
	})
end

local function buildN03(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Delayed two-hand slam: 1.05s total windup (aim locks at 0.45s) -> heavy knockdown in a forward 95-deg cone
	-- -> 2.10s (tail broken 2.70s) punish. Geometry and lock time mirror BossPatternDataSheet.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 1.05
	local hitEnd = hitStart + 0.22
	local burstSec = burstRecovery(ctx, "N03")
	local recoverySec = burstSec or (if tailBroken then 2.70 else 2.10)
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Blockable",
		"Instant",
		{ shape = "Cone", radius = 16, halfAngleDeg = 47.5 },
		startTime,
		startTime + 0.45,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(patternCode, if tailBroken then "N03_TailBroken" else "N03", hitEnd + recoverySec, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.45,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.07,
			cameraShakePreset = "Heavy",
		},
	})
	plan.syncFsmTiming = if burstSec ~= nil then true else nil
	return plan
end

local function buildN04(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Wide 160-deg left-right 2-hit sweep: 1st hit interrupts charge with quick recovery; 2nd hit knocks back.
	local startTime = ctx.startServerTime
	local h1Start = startTime + 0.65
	local h1End = h1Start + 0.20
	local h2Start = h1Start + 0.65
	local h2End = h2Start + 0.20
	local leftDirX, leftDirZ = rotateDir2D(dirX, dirZ, math.rad(-15))
	local rightDirX, rightDirZ = rotateDir2D(dirX, dirZ, math.rad(15))
	local s1 = makeStage(
		ctx,
		leftDirX,
		leftDirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 17.0, halfAngleDeg = 80 },
		startTime,
		startTime + 0.42,
		h1Start,
		h1End,
		nil
	)
	local s2 = makeStage(
		ctx,
		rightDirX,
		rightDirZ,
		2,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 17.0, halfAngleDeg = 80 },
		h1Start,
		h1Start + 0.40,
		h2Start,
		h2End,
		nil
	)
	local burstSec = burstRecovery(ctx, "N04")
	local plan = makePlan(patternCode, "N04", h2End + (burstSec or 1.60), {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.05,
			impactType = "Flinch",
			knockbackDist = 0,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.04,
			cameraShakePreset = "Medium",
		},
		{
			stageId = 2,
			stage = s2,
			damage = ctx.baseDamage * 1.05,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.05,
			cameraShakePreset = "Medium",
		},
	})
	plan.syncFsmTiming = if burstSec ~= nil then true else nil
	return plan
end

local function buildN05(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Rear tail sweep: 270-deg cone (leaving opposite-shoulder escape arc).
	-- Synced to Boss_Common_TailSpinSweep (Crescent Kick peak) with active sweep window.
	-- When Tail is broken: converts into short 10-stud hip shove (zero phantom tail reach).
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 0.90
	local hitEnd = hitStart + 0.25
	if tailBroken then
		local shove = makeStage(
			ctx,
			dirX,
			dirZ,
			1,
			patternCode,
			"Unblockable",
			"Instant",
			{ shape = "Circle", radius = 13.5 },
			startTime,
			startTime + 0.60,
			hitStart,
			hitEnd,
			nil
		)
		return makePlan(patternCode, "N05_TailBrokenHipShove", hitEnd + 1.70, {
			{
				stageId = 1,
				stage = shove,
				damage = ctx.baseDamage * 0.65,
				impactType = "Knockback",
				knockbackDist = 8,
				downDurationSec = 0,
				noInterrupt = false,
				damageOnly = false,
				playHitVfx = true,
				hitstopSec = 0.03,
				cameraShakePreset = "Light",
			},
		})
	end
	-- Open opposite-shoulder safe angle (facing rear-right by 45 deg, 270-deg arc covers rear + sweep side).
	local sweepDirX, sweepDirZ = rotateDir2D(-dirX, -dirZ, math.rad(45))
	local sweep = makeStage(
		ctx,
		sweepDirX,
		sweepDirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 20.0, halfAngleDeg = 135 },
		startTime,
		startTime + 0.60,
		hitStart,
		hitEnd,
		nil
	)
	return makePlan(patternCode, "N05", hitEnd + 1.70, {
		{
			stageId = 1,
			stage = sweep,
			damage = ctx.baseDamage * 1.30,
			impactType = "Launch",
			knockbackDist = 22,
			launchHeight = 10,
			downDurationSec = 1.0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.06,
			cameraShakePreset = "Heavy",
		},
	})
end

local function buildN06(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Single high-speed charge (32 studs, clamped to arena). Tail broken -> 2.20s total stumble (GroggyExpose).
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local arenaR = if isFiniteNumber(ctx.arenaRadius) and (ctx.arenaRadius :: number) > 12
		then ctx.arenaRadius :: number
		else 75
	local centerX = if isFiniteNumber(ctx.arenaCenterX) then ctx.arenaCenterX :: number else 0
	local centerZ = if isFiniteNumber(ctx.arenaCenterZ) then ctx.arenaCenterZ :: number else 0
	local desiredDist = math.min(32, math.max(12, arenaR - 10))
	local endX, endZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
		ctx.originX,
		ctx.originZ,
		dirX,
		dirZ,
		desiredDist,
		centerX,
		centerZ,
		arenaR,
		8,
		desiredDist
	)
	local dx = endX - ctx.originX
	local dz = endZ - ctx.originZ
	local actualLen = math.max(8, math.sqrt(dx * dx + dz * dz))
	local hitStart = startTime + 0.90
	local hitEnd = hitStart + 0.55
	local burstSec = burstRecovery(ctx, "N06")
	local recoverySec = burstSec or (if tailBroken then 2.20 else 1.80)
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Blockable",
		"Instant",
		{ shape = "Line", length = actualLen, width = 11.0 },
		startTime,
		startTime + 0.45,
		hitStart,
		hitEnd,
		nil
	)
	local variant = if tailBroken then "N06_TailBrokenStumble" elseif ctx.monsterId == 115 then "N06_DropKick" else "N06"
	local plan = makePlan(patternCode, variant, hitEnd + recoverySec, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.35,
			impactType = "Launch",
			knockbackDist = 34,
			launchHeight = 16,
			downDurationSec = 1.1,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.06,
			cameraShakePreset = "Heavy",
		},
	})
	plan.lockedChargeEndX = endX
	plan.lockedChargeEndZ = endZ
	plan.chargeHitsWall = hitWall
	local brakeLead = if tailBroken then 0.55 else 0.30
	plan.recoveryDamageState = "GroggyExpose"
	plan.exhaustedStartServerTime = hitEnd + brakeLead
	plan.exhaustedDurationSec = math.max(1.40, recoverySec - brakeLead)
	plan.syncFsmTiming = true
	return plan
end

local function buildN07(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Mid-range leap slam with 0.85s arc & 3D landing shadow. Tail broken adds +0.40s recovery.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 0.85
	local hitEnd = hitStart + 0.22
	local burstSec = burstRecovery(ctx, "N07")
	local recoverySec = burstSec or (if tailBroken then 2.30 else 1.90)
	local radius = if isFiniteNumber(ctx.leapSlamRadius) and (ctx.leapSlamRadius :: number) > 0
		then ctx.leapSlamRadius :: number
		else 16.0
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Circle", radius = radius },
		startTime,
		startTime + 0.40,
		hitStart,
		hitEnd,
		nil
	)
	s1.originRef = "TargetPos"
	local plan = makePlan(patternCode, if tailBroken then "N07_TailBroken" else "N07", hitEnd + recoverySec, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.35,
			impactType = "Knockdown",
			knockbackDist = 15,
			downDurationSec = 1.15,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.06,
			cameraShakePreset = "Heavy",
		},
	})
	plan.syncFsmTiming = if burstSec ~= nil then true else nil
	plan.leapArcStartServerTime = startTime + 0.15
	plan.leapArcEndServerTime = hitStart
	plan.leapPeakHeight = 14
	return plan
end

local function buildN08(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- 2-segment backstep (-16 studs over 0..0.55s, wall-clamped) -> flying-kick pounce (+34 studs, >=0.65s windup).
	-- Covers backstep (16) + close/mid trigger range (0..18) so stationary targets are cleanly hit; tail break shortens to 24.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local arenaR = if isFiniteNumber(ctx.arenaRadius) and (ctx.arenaRadius :: number) > 12
		then ctx.arenaRadius :: number
		else 75
	local centerX = if isFiniteNumber(ctx.arenaCenterX) then ctx.arenaCenterX :: number else 0
	local centerZ = if isFiniteNumber(ctx.arenaCenterZ) then ctx.arenaCenterZ :: number else 0
	local backX, backZ =
		clampPointInArena(ctx.originX - dirX * 16, ctx.originZ - dirZ * 16, centerX, centerZ, arenaR, 8)
	local pounceDist = if tailBroken then 26 else 34
	local endX, endZ =
		clampPointInArena(backX + dirX * pounceDist, backZ + dirZ * pounceDist, centerX, centerZ, arenaR, 8)
	local actualLen = math.max(8, math.sqrt((endX - backX) * (endX - backX) + (endZ - backZ) * (endZ - backZ)))
	-- Add +6 studs past boss center travel to cover the extended kicking foot & boss torso radius at landing.
	local hitboxLen = actualLen + 6
	local backstepEnd = startTime + 0.55
	local pounceWindup = if tailBroken then 0.76 else 0.65 -- >= 0.65s heavy floor after wall-clamped retarget
	local hitStart = backstepEnd + pounceWindup
	local hitEnd = hitStart + 0.42
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Line", length = hitboxLen, width = 12.0 },
		backstepEnd,
		backstepEnd + 0.30,
		hitStart,
		hitEnd,
		nil
	)
	s1.originX = backX
	s1.originZ = backZ
	local plan = makePlan(
		patternCode,
		if tailBroken then "N08_TailBroken" else "N08",
		hitEnd + (if tailBroken then 3.10 else 2.70),
		{
			{
				stageId = 1,
				stage = s1,
				damage = ctx.baseDamage * 1.25,
				impactType = "Knockback",
				knockbackDist = 10,
				downDurationSec = 0,
				noInterrupt = false,
				damageOnly = false,
				playHitVfx = true,
				hitstopSec = 0.05,
				cameraShakePreset = "Medium",
			},
		}
	)
	plan.lockedChargeEndX = endX
	plan.lockedChargeEndZ = endZ
	plan.syncFsmTiming = true
	return plan
end

local function buildN09(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Single jump-only shockwave ring (0.90s floor windup). Tail broken slows wave by 15% and adds +0.40s recovery.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 0.90
	local ringSpeed = if tailBroken then 30 * 0.85 else 30
	local maxReach = BossMultiStageRules.computeMaxArenaReach(
		ctx.arenaShape,
		if isFiniteNumber(ctx.arenaRadius) then ctx.arenaRadius :: number else 75,
		ctx.originX,
		ctx.originZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ
	)
	local travelSec = math.max(0.8, (maxReach - RING_START_R) / ringSpeed)
	local hitEnd = hitStart + 0.22
	local recoverySec = if tailBroken then 2.15 else 1.75
	local ringGeo: BossPatternStageRules.StageGeometry = {
		shape = "ExpandingJumpRing",
		radius = maxReach,
		ringThickness = RING_THICKNESS,
		waveHeight = WAVE_HEIGHT,
	}
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Jump",
		"Swept",
		ringGeo,
		startTime,
		startTime + 0.45,
		hitStart,
		hitStart + travelSec,
		nil
	)
	local hazard = makeHazard(
		ctx,
		dirX,
		dirZ,
		"Swept",
		"Jump",
		ringGeo,
		ctx.baseDamage * 1.20,
		startTime,
		hitStart,
		hitStart + travelSec,
		nil,
		false,
		"N09_Wave",
		RING_START_R,
		ringSpeed,
		maxReach
	)
	return makePlan(patternCode, if tailBroken then "N09_TailBroken" else "N09", hitEnd + recoverySec, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.20,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.05,
			cameraShakePreset = "Medium",
			spawnsHazardSpec = hazard,
		},
	})
end

local function buildN10(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- Early-locked front breath / throw (lockAt 0.45s, fire 0.95s, 2.00s punish). Tail broken reduces range 25%.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 0.95
	local hitEnd = hitStart + 0.28
	local radius = if tailBroken then 38.0 * 0.75 else 38.0
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = radius, halfAngleDeg = 28 },
		startTime,
		startTime + 0.45,
		hitStart,
		hitEnd,
		nil
	)
	return makePlan(patternCode, if tailBroken then "N10_TailBroken" else "N10", hitEnd + 2.00, {
		{
			stageId = 1,
			stage = s1,
			damage = ctx.baseDamage * 1.25,
			impactType = "Knockback",
			knockbackDist = 12,
			downDurationSec = 0,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.05,
			cameraShakePreset = "Medium",
		},
	})
end

local P002_MAGMA_CHARGE_DIST = 54
local P002_MAGMA_CHARGE_DAMAGE_MULT = 1.45
local P002_MAGMA_POOL_DAMAGE_MULT = 0.35
local P002_MAGMA_POOL_TICK_SEC = 0.50
local P002_MAGMA_POOL_GROUP = "P002_Magma_Pool"

export type MagmaChargeLayout = {
	endX: number,
	endZ: number,
	length: number,
	hitsWall: boolean,
	drops: { MagmaTrailDrop },
}

-- Wall-clamped P002_Magma endpoint plus the magma drops along that line.
-- Stops magma drops 10 studs before the endpoint so the boss's punish side remains walkable.
local function layoutMagmaCharge(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	arenaCenterX: number?,
	arenaCenterZ: number?,
	arenaRadius: number?,
	hitStart: number,
	dropDamage: number
): MagmaChargeLayout
	local arenaR = if isFiniteNumber(arenaRadius) and (arenaRadius :: number) > 16 then arenaRadius :: number else 75
	local centerX = if isFiniteNumber(arenaCenterX) then arenaCenterX :: number else 0
	local centerZ = if isFiniteNumber(arenaCenterZ) then arenaCenterZ :: number else 0
	local desiredDist = P002_MAGMA_CHARGE_DIST
	local endX, endZ, hitWall = BossPoseRules.computeArenaClampedLungeWithWallHit(
		originX,
		originZ,
		dirX,
		dirZ,
		desiredDist,
		centerX,
		centerZ,
		arenaR,
		10,
		desiredDist
	)
	local actualLen = math.max(12, math.sqrt((endX - originX) * (endX - originX) + (endZ - originZ) * (endZ - originZ)))
	local drops: { MagmaTrailDrop } = {}
	local maxDropDist = math.max(0, actualLen - 10)
	local step = 10
	local d = 8
	while d <= maxDropDist and #drops < 4 do
		local frac = d / actualLen
		table.insert(drops, {
			x = originX + dirX * d,
			z = originZ + dirZ * d,
			radius = 9.0,
			spawnAtServerTime = hitStart + frac * 0.25,
			expiresAtServerTime = hitStart + 12.0,
			damage = dropDamage,
		})
		d += step
	end
	return { endX = endX, endZ = endZ, length = actualLen, hitsWall = hitWall, drops = drops }
end

local function buildP002Magma(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- B10F Magma Rhino signature: locks wall-clamped charge endpoint & small magma pool drops (r=9, TTL=12s) at Lock time.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local hitStart = startTime + 1.15
	local charge = layoutMagmaCharge(
		ctx.originX,
		ctx.originZ,
		dirX,
		dirZ,
		ctx.arenaCenterX,
		ctx.arenaCenterZ,
		ctx.arenaRadius,
		hitStart,
		ctx.baseDamage * P002_MAGMA_POOL_DAMAGE_MULT
	)
	local endX, endZ, hitWall, actualLen = charge.endX, charge.endZ, charge.hitsWall, charge.length
	local hitEnd = hitStart + 0.30
	local recoverySec = if tailBroken then 2.20 else 1.85
	local s1 = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		patternCode,
		"Unblockable",
		"Instant",
		{ shape = "Line", length = actualLen, width = 12.0 },
		startTime,
		startTime + 0.60,
		hitStart,
		hitEnd,
		nil
	)
	local plan = makePlan(
		patternCode,
		if tailBroken then "P002_Magma_TailBrokenStumble" else "P002_Magma",
		hitEnd + recoverySec,
		{
			{
				stageId = 1,
				stage = s1,
				damage = ctx.baseDamage * P002_MAGMA_CHARGE_DAMAGE_MULT,
				impactType = "Launch",
				knockbackDist = 38,
				launchHeight = 18,
				downDurationSec = 1.2,
				noInterrupt = false,
				damageOnly = false,
				playHitVfx = true,
				hitstopSec = 0.06,
				cameraShakePreset = "Heavy",
			},
		}
	)
	plan.lockedChargeEndX = endX
	plan.lockedChargeEndZ = endZ
	plan.chargeHitsWall = hitWall
	local brakeLead = if tailBroken then 0.60 else 0.35
	plan.recoveryDamageState = "GroggyExpose"
	plan.exhaustedStartServerTime = hitEnd + brakeLead
	plan.exhaustedDurationSec = math.max(1.40, recoverySec - brakeLead)
	plan.magmaTrailDrops = charge.drops
	return plan
end

-- Re-resolves the P002_Magma endpoint and trail along the aim the stage holds when it locks.
-- Call once at Lock time; the result stays frozen until the charge fires.
function BossMultiStageRules.resolveMagmaChargeAtLock(
	blueprint: StageBlueprint,
	arenaCenterX: number?,
	arenaCenterZ: number?,
	arenaRadius: number?
): MagmaChargeLayout
	local stage = blueprint.stage
	local dirX, dirZ = normalizeDir(stage.dirX, stage.dirZ)
	local baseDamage = if isFiniteNumber(blueprint.damage) then blueprint.damage / P002_MAGMA_CHARGE_DAMAGE_MULT else 0
	return layoutMagmaCharge(
		stage.originX,
		stage.originZ,
		dirX,
		dirZ,
		arenaCenterX,
		arenaCenterZ,
		arenaRadius,
		stage.hitStartServerTime,
		baseDamage * P002_MAGMA_POOL_DAMAGE_MULT
	)
end

-- One hazard-carrier blueprint per magma drop, shaped like any other residual pool stage.
-- Every pool shares one tick clock and dedupe group, so overlapping pools hit once per tick.
function BossMultiStageRules.buildMagmaTrailHazards(plan: CastPlan): { StageBlueprint }
	local carriers: { StageBlueprint } = {}
	if type(plan) ~= "table" or type(plan.stages) ~= "table" then
		return carriers
	end
	local drops = plan.magmaTrailDrops
	local charge = plan.stages[1]
	if type(drops) ~= "table" or charge == nil then
		return carriers
	end
	local hitStart = charge.stage.hitStartServerTime
	for index, drop in drops do
		local stage = copyStage(charge.stage)
		stage.originX = drop.x
		stage.originZ = drop.z
		stage.geometry = { shape = "Circle", radius = drop.radius }
		-- Stays "Instant" so the shared residual-pool path delays the first tick by one interval.
		stage.hitMode = "Instant"
		table.insert(carriers, {
			stageId = index,
			stage = stage,
			damage = drop.damage,
			impactType = "Flinch",
			knockbackDist = 0,
			launchHeight = 0,
			downDurationSec = 0,
			noInterrupt = true,
			damageOnly = true,
			spawnsHazardSpec = {
				hazardId = 0,
				resetSeq = stage.resetSeq,
				castId = stage.castId,
				groupId = P002_MAGMA_POOL_GROUP,
				dedupeGroup = P002_MAGMA_POOL_GROUP,
				hitMode = "Periodic",
				defenseTag = "Unblockable",
				geometry = { shape = "Circle", radius = drop.radius },
				originX = drop.x,
				originZ = drop.z,
				dirX = stage.dirX,
				dirZ = stage.dirZ,
				floorY = stage.floorY,
				damage = drop.damage,
				startTime = hitStart,
				hitStartTime = hitStart,
				expiresAt = drop.expiresAtServerTime,
				tickIntervalSec = P002_MAGMA_POOL_TICK_SEC,
				persistOnCancel = true,
			},
		})
	end
	return carriers
end

local function buildP044Hyper(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number): CastPlan
	-- B15F Pomeranian signature: 3 rapid dashes (>=1.30s dodge gap) with clones reduced on tail break + 2.50s Tired punish.
	local startTime = ctx.startServerTime
	local tailBroken = isTailBroken(ctx)
	local cloneCount = if tailBroken then 1 else 2
	local stages: { StageBlueprint } = {}
	local hitTimes = { startTime + 0.90, startTime + 2.25, startTime + 3.60 }
	local angles = { 0, math.rad(22), math.rad(-22) }
	for i = 1, 3 do
		local dX, dZ = rotateDir2D(dirX, dirZ, angles[i])
		local hitStart = hitTimes[i]
		local hitEnd = hitStart + 0.24
		local st = makeStage(
			ctx,
			dX,
			dZ,
			i,
			patternCode,
			"Unblockable",
			"Instant",
			{ shape = "Line", length = 48.0, width = 10.0 },
			hitStart - 0.70,
			hitStart - 0.35,
			hitStart,
			hitEnd,
			nil
		)
		table.insert(stages, {
			stageId = i,
			stage = st,
			damage = ctx.baseDamage * 1.30,
			impactType = "Launch",
			knockbackDist = if i == 3 then 36 else 32,
			launchHeight = if i == 3 then 16 else 14,
			downDurationSec = if i == 3 then 1.1 else 0.9,
			noInterrupt = false,
			damageOnly = false,
			playHitVfx = true,
			hitstopSec = 0.05,
			cameraShakePreset = if i == 3 then "Heavy" else "Medium",
			sequenceIndex = i,
		})
	end
	local lastEnd = hitTimes[3] + 0.24
	local exhaustedDur = 2.50
	local plan = makePlan(
		patternCode,
		if tailBroken then "P044_Hyper_TailBroken" else "P044_Hyper",
		lastEnd + exhaustedDur,
		stages
	)
	plan.recoveryDamageState = "GroggyExpose"
	plan.p044HyperCloneCount = cloneCount
	plan.exhaustedStartServerTime = lastEnd
	plan.exhaustedDurationSec = exhaustedDur
	return plan
end

function BossMultiStageRules.buildCastPlan(patternCode: string, ctx: CastPlanContext): (CastPlan?, string?)
	if type(patternCode) ~= "string" or type(ctx) ~= "table" then
		return nil, "InvalidContext"
	end
	if
		not isFiniteNumber(ctx.resetSeq)
		or not isFiniteNumber(ctx.castId)
		or not isFiniteNumber(ctx.originX)
		or not isFiniteNumber(ctx.originZ)
		or not isFiniteNumber(ctx.dirX)
		or not isFiniteNumber(ctx.dirZ)
		or not isFiniteNumber(ctx.floorY)
		or not isFiniteNumber(ctx.startServerTime)
		or not isFiniteNumber(ctx.baseDamage)
	then
		return nil, "InvalidContext"
	end
	local variant = resolveVariant(patternCode, ctx)
	if variant == nil then
		return nil, "UnknownPattern"
	end
	local dirX, dirZ = normalizeDir(ctx.dirX, ctx.dirZ)
	local speedMult = positiveSpeed(ctx.speedMult)
	local ts = 1 / speedMult
	local plan: CastPlan
	if variant == "BasicAttack" then
		plan = buildBasicAttack(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P065" then
		plan = buildP065(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P066_LeapSlam" then
		plan = buildP066LeapSlam(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P045" then
		plan = buildP045(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P041" then
		plan = buildP041(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P010" then
		plan = buildP010(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P001_Cross" then
		plan = buildP001Cross(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P002" then
		plan = buildP002(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P015" then
		plan = buildP015(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P036" then
		plan = buildP036(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P047" then
		plan = buildP047(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P023" then
		plan = buildP023(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P030" then
		plan = buildP030(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P042" then
		plan = buildP042(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P051" then
		plan = buildP051(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P056" then
		plan = buildP056(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P048" then
		plan = buildP048(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P058" then
		plan = buildP058(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P055" then
		plan = buildP055(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P046" then
		plan = buildP046(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P059" then
		plan = buildP059(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P044" then
		plan = buildP044(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P054" then
		plan = buildP054(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P062" then
		plan = buildP062(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P038" then
		plan = buildP038(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P028" then
		plan = buildP028(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P032" then
		plan = buildP032(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P034" then
		plan = buildP034(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P008" then
		plan = buildP008(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P014" then
		plan = buildP014(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P022" then
		plan = buildP022(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P031" then
		plan = buildP031(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P006" then
		plan = buildP006(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P025" then
		plan = buildP025(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P061" then
		plan = buildP061(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "P035" then
		plan = buildP035(patternCode, ctx, dirX, dirZ, ts)
	elseif variant == "N01" then
		plan = buildN01(patternCode, ctx, dirX, dirZ)
	elseif variant == "N02" then
		plan = buildN02(patternCode, ctx, dirX, dirZ)
	elseif variant == "N03" then
		plan = buildN03(patternCode, ctx, dirX, dirZ)
	elseif variant == "N04" then
		plan = buildN04(patternCode, ctx, dirX, dirZ)
	elseif variant == "N05" then
		plan = buildN05(patternCode, ctx, dirX, dirZ)
	elseif variant == "N06" then
		plan = buildN06(patternCode, ctx, dirX, dirZ)
	elseif variant == "N07" then
		plan = buildN07(patternCode, ctx, dirX, dirZ)
	elseif variant == "N08" then
		plan = buildN08(patternCode, ctx, dirX, dirZ)
	elseif variant == "N09" then
		plan = buildN09(patternCode, ctx, dirX, dirZ)
	elseif variant == "N10" then
		plan = buildN10(patternCode, ctx, dirX, dirZ)
	elseif variant == "P002_Magma" then
		plan = buildP002Magma(patternCode, ctx, dirX, dirZ)
	elseif variant == "P044_Hyper" then
		plan = buildP044Hyper(patternCode, ctx, dirX, dirZ)
	else
		plan = buildP001RingDonut(patternCode, ctx, dirX, dirZ, ts)
	end
	local ok, err = validateStages(plan.stages)
	if not ok then
		return nil, err
	end
	return plan, nil
end

function BossMultiStageRules.filterStagesForBrokenParts(
	plan: CastPlan,
	brokenParts: { [string]: boolean },
	nowServerTime: number?
): (CastPlan, { number })
	local nextPlan = copyPlan(plan)
	local flags = if type(brokenParts) == "table" then brokenParts else {}
	local kept: { StageBlueprint } = {}
	local removed: { number } = {}
	local nowGiven = nowServerTime ~= nil and isFiniteNumber(nowServerTime)
	for _, blueprint in nextPlan.stages do
		local required = blueprint.requiresUnbrokenPart
		local partBroken = required ~= nil and required ~= "" and flags[required] == true
		local notYetHit = (not nowGiven) or blueprint.stage.hitStartServerTime > (nowServerTime :: number)
		if partBroken and notYetHit then
			table.insert(removed, blueprint.stageId)
		else
			table.insert(kept, blueprint)
		end
	end
	nextPlan.stages = kept
	return nextPlan, removed
end

return BossMultiStageRules
