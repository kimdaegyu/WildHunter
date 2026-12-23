--!strict
-- Phase 2/3 multi-stage boss pattern planner: P065/P045/P041/P010/P001 plus P002/P015/P036/P047.
-- Zero Roblox engine globals.

local loadModule = require :: any
local BossPatternStageRules = if script
	then require((script.Parent :: any).BossPatternStageRules)
	else loadModule("./BossPatternStageRules")
local BossHazardRules = if script
	then require((script.Parent :: any).BossHazardRules)
	else loadModule("./BossHazardRules")
local BossCombatFSM = if script then require((script.Parent :: any).BossCombatFSM) else loadModule("./BossCombatFSM")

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

local P010_MIN_WAVE_GAP_SEC = 1.50
local RING_SPEED = 32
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

function BossMultiStageRules.isStructuredPattern(patternCode: string): boolean
	return BossMultiStageRules.isPhase2Pattern(patternCode) or BossMultiStageRules.isPhase3Pattern(patternCode)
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
	if PHASE2_CODES[patternCode] == true or PHASE3_CODES[patternCode] == true then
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
	local baseAngle = math.atan2(dirZ, dirX)
	local raw = {
		{ start = 0, lock = 0.35, hitStart = 1.60, hitEnd = 1.80, impact = "Knockback", knockback = 10, down = 0 },
		{ start = 0.45, lock = 0.80, hitStart = 2.95, hitEnd = 3.15, impact = "Knockback", knockback = 10, down = 0 },
		{ start = 0.90, lock = 1.25, hitStart = 4.30, hitEnd = 4.50, impact = "Knockdown", knockback = 16, down = 1.2 },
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
			{ shape = "Circle", radius = 16 },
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
	applyHitStartGaps(stages, BossMultiStageRules.MIN_MANDATORY_DODGE_GAP_SEC)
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
