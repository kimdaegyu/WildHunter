--!strict
-- Phase 2/3/4A/4B multi-stage boss pattern planner: P065/P045/P041/P010/P001 plus P002/P015/P036/P047
-- plus P023/P030/P042/P051 plus P056/P048/P058/P055.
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
}

export type StageBlueprint = {
	stageId: number,
	stage: BossPatternStageRules.ResolvedStageState,
	damage: number,
	impactType: string,
	knockbackDist: number,
	downDurationSec: number,
	requiresUnbrokenPart: string?,
	spawnsHazardSpec: BossHazardRules.HazardSpec?,
	sequenceIndex: number?,
	dedupeGroup: string?,
}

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
	dumbbellSpawns: { { targetUserId: number, x: number, z: number, damage: number } }?,
	requiresCoverCheck: boolean?,
}

local PHASE2_CODES: { [string]: boolean } = {
	P065 = true,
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

local P023_CHARGE_DIST = 18
local P023_WALL_PAD = 20
local P023_BREATH_DURATION_SEC = 4.80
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
		impactType = blueprint.impactType,
		knockbackDist = blueprint.knockbackDist,
		downDurationSec = blueprint.downDurationSec,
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

local function copyDumbbellSpawns(
	spawns: { { targetUserId: number, x: number, z: number, damage: number } }
): { { targetUserId: number, x: number, z: number, damage: number } }
	local copy: { { targetUserId: number, x: number, z: number, damage: number } } = {}
	for _, spawn in spawns do
		table.insert(copy, {
			targetUserId = spawn.targetUserId,
			x = spawn.x,
			z = spawn.z,
			damage = spawn.damage,
		})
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

function BossMultiStageRules.isStructuredPattern(patternCode: string): boolean
	return BossMultiStageRules.isPhase2Pattern(patternCode)
		or BossMultiStageRules.isPhase3Pattern(patternCode)
		or BossMultiStageRules.isPhase4APattern(patternCode)
		or BossMultiStageRules.isPhase4BPattern(patternCode)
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
	then
		return patternCode
	end
	return nil
end

local function buildP065(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local stage = makeStage(
		ctx,
		dirX,
		dirZ,
		1,
		"P065",
		"Unblockable",
		"Instant",
		{ shape = "Cone", radius = 15, halfAngleDeg = 55 },
		startTime,
		startTime + 0.55 * ts,
		startTime + 1.15 * ts,
		startTime + 1.35 * ts,
		nil
	)
	return makePlan(patternCode, "P065", startTime + 2.55 * ts, {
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
	if raw == nil then
		raw = if ctx.isFirstCast == true then 2 else 5
	end
	if not isFiniteNumber(raw) then
		raw = if ctx.isFirstCast == true then 2 else 5
	end
	return math.clamp(math.floor(raw :: number), 2, 5)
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
	return makePlan(patternCode, "P002", hitEnd + 1.35 * ts, {
		{
			stageId = 1,
			stage = stage,
			damage = ctx.baseDamage * 1.45,
			impactType = "Knockdown",
			knockbackDist = 16,
			downDurationSec = 1.2,
		},
	})
end

local function buildP015(patternCode: string, ctx: CastPlanContext, dirX: number, dirZ: number, ts: number): CastPlan
	local startTime = ctx.startServerTime
	local bursts = resolveP015BurstCount(ctx)
	local targets = resolveP015Targets(ctx)
	local stages: { StageBlueprint } = {}
	local stageId = 0
	for burst = 1, bursts do
		local stageStart = startTime + (burst - 1) * 0.90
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
	local plan = makePlan(patternCode, "P015", last.stage.hitEndServerTime + 1.50 * ts, stages)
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
		local lockAt = hitStart - 0.55 * ts
		local stageStart = if wave == 1 then startTime else lockAt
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
		{ shape = "Line", length = 22, width = 10 },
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
		{ shape = "Cone", radius = 34, halfAngleDeg = 22 },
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
		{ shape = "Cone", radius = 34, halfAngleDeg = 22 },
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
	local centerX, centerZ = arenaCenter(ctx)
	local hitStart = startTime + 3.20 * ts
	local hitEnd = hitStart + 0.25 * ts
	local stage = makeStage(ctx, dirX, dirZ, 1, "P030", "Unblockable", "Instant", {
		shape = "Pizza",
		radius = 42,
		sliceCount = 6,
		angleRad = -math.pi / 6,
		activeMask = { [1] = false, [2] = true, [3] = true, [4] = false, [5] = true, [6] = true },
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
	local lockAt = startTime + 1.40 * ts
	local hitStart = lockAt + 0.80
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
			{ shape = "Circle", radius = 12 },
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
			{ shape = "Circle", radius = 12 },
			ctx.baseDamage * 0.35,
			hitStart,
			hitStart,
			hitStart + 12.0,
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
			{ shape = "Cone", radius = 28, halfAngleDeg = 55 },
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
	local hpRatio = if isFiniteNumber(ctx.hpRatio) then ctx.hpRatio :: number else 1
	local groggy = hpRatio <= BossGimmickRules.P056_GROGGY_HP_THRESHOLD
	local recoveryEnd = if groggy then hitEnd + 0.50 + BossGimmickRules.P056_GROGGY_DURATION_SEC else hitEnd + 1.60 * ts
	local plan = makePlan(patternCode, "P056", recoveryEnd, {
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
	plan.activeDamageState = "SuperArmorHard"
	plan.recoveryDamageState = if groggy then "GroggyExpose" else "Vulnerable"
	plan.coverRocks = cover.rocks
	plan.requiresCoverCheck = true
	if groggy then
		plan.postLandingGroggyStartServerTime = hitEnd + 0.50
		plan.postLandingGroggyDurationSec = BossGimmickRules.P056_GROGGY_DURATION_SEC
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
	local dumbbellSpawns: { { targetUserId: number, x: number, z: number, damage: number } } = {}
	for index, userId in targets do
		local angle = baseAngle + (index - 1) * 0.6
		table.insert(dumbbellSpawns, {
			targetUserId = userId,
			x = ctx.originX + 8 * math.cos(angle),
			z = ctx.originZ + 8 * math.sin(angle),
			damage = ctx.baseDamage * 1.30,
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
		{ shape = "Star", rayCount = 5, length = 42, width = 8, angleRad = 0 },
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
		{ shape = "Circle", radius = 16 },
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
		{ shape = "Circle", radius = 16 },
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
	if variant == "P065" then
		plan = buildP065(patternCode, ctx, dirX, dirZ, ts)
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
