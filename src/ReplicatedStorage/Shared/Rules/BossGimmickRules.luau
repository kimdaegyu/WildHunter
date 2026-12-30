--!strict
-- Pure Phase 4A/4B/4C/4D/5 gimmick state machines: P030 pizza groggy break, P051 cleanse flowers,
-- P056 cover-rock shadows, P058 tracking dumbbells, P046/P059 downtime guard, P054 stone prison,
-- P062 safe V-angle, P028 chain tether, P034 spear barrier, P008 gaze check, P014 safe dome,
-- P022 frostbite braziers, P031 cross boomerangs, P025 shrinking arena, and P061 moving safe ring.
-- Zero Roblox engine globals.

local loadModule = require :: any
local BossHazardRules = if script
	then require((script.Parent :: any).BossHazardRules)
	else loadModule("./BossHazardRules")

local BossGimmickRules = {}

BossGimmickRules.P030_GROGGY_DURATION_SEC = 3.0
BossGimmickRules.P030_STUN_CONTRIBUTION_MULT = 2.0
BossGimmickRules.P051_FLOWER_SAFE_RADIUS = 16.0
BossGimmickRules.P051_FLOWER_SAFE_DURATION_SEC = 10.0
BossGimmickRules.P051_BOSS_CLEARANCE_PAD = 8.0
BossGimmickRules.P051_POISON_CLEARANCE_PAD = 6.0
BossGimmickRules.P051_ARENA_WALL_PAD = 12.0
BossGimmickRules.POISON_GROUP_ID = "P042_Poison"
BossGimmickRules.P056_COVER_ROCK_COUNT = 4
BossGimmickRules.P056_COVER_ROCK_OFFSET = 32.0
BossGimmickRules.P056_COVER_ROCK_RADIUS = 5.0
BossGimmickRules.P056_COVER_SHADOW_DEPTH = 26.0
BossGimmickRules.P056_COVER_SHADOW_HALF_PAD = 1.2
BossGimmickRules.P056_BASE_CHARGE_SEC = 4.5
BossGimmickRules.P056_GROGGY_HP_THRESHOLD = 1.0
BossGimmickRules.P056_GROGGY_DURATION_SEC = 5.5
BossGimmickRules.P058_DUMBBELL_SPEED = 11.5
BossGimmickRules.P058_DUMBBELL_RADIUS = 4.5
BossGimmickRules.P058_DUMBBELL_DURATION_SEC = 16.0
BossGimmickRules.P058_PILLAR_RADIUS = 5.5
BossGimmickRules.P058_PILLAR_OFFSET = 34.0
BossGimmickRules.P058_WEAKEN_DURATION_SEC = 10.0
BossGimmickRules.P058_WEAKEN_DAMAGE_MULT = 1.50
BossGimmickRules.P058_ARM_DELAY_SEC = 1.5
BossGimmickRules.P058_SPAWN_BACK_OFFSET = 6.0 -- spawns behind/above boss, never 8 studs in front on top of melee player
BossGimmickRules.P058_PILLAR_DOWN_SEC = 6.0
BossGimmickRules.P031_WEAKEN_DAMAGE_MULT = 1.20
BossGimmickRules.P058_DUMBBELL_MAX_HP_RATIO = 0.28
BossGimmickRules.P058_DEFAULT_DAMAGE_REDUCTION = 0.90
BossGimmickRules.P055_WEAKENED_SPIN_DELAY_SEC = 1.80
BossGimmickRules.PLAYER_WALK_SPEED = 16.0
BossGimmickRules.PLAYER_BASE_WALK_SPEED = 20.8
BossGimmickRules.P046_REFLECT_DURATION_SEC = 3.0
BossGimmickRules.P046_CRACK_WARN_LEAD_SEC = 0.7
BossGimmickRules.P046_EXHAUSTED_DURATION_SEC = 4.5
BossGimmickRules.P046_POST_REFLECT_COOLDOWN_SEC = 3.0
BossGimmickRules.P046_REFLECT_DAMAGE_RATIO = 0.40
BossGimmickRules.P059_AIRBORNE_DURATION_SEC = 0.80
BossGimmickRules.P054_PRISON_RADIUS = 9.0
BossGimmickRules.P054_CHARGE_DURATION_SEC = 3.5
BossGimmickRules.P054_WALL_SCORE_REQUIRED = 4
BossGimmickRules.P054_STUN_DURATION_SEC = 5.0
BossGimmickRules.P054_HEAD_BOW_DURATION_SEC = 2.6
BossGimmickRules.P044_CLONE_LATERAL_OFFSET = 18.0
BossGimmickRules.P028_DURATION_SEC = 13.5
BossGimmickRules.P028_PLAYER_BREAK_DIST = 28.0
BossGimmickRules.P028_BOSS_MAX_DIST = 16.0
BossGimmickRules.P028_TICK_INTERVAL_SEC = 0.20
BossGimmickRules.P028_TICK_MAX_HP_RATIO = 0.03
BossGimmickRules.P028_KNOCKBACK_GRACE_SEC = 1.6
BossGimmickRules.P032_RETURN_DELAY_SEC = 2.0
BossGimmickRules.P032_RECALL_DAMAGE_RATIO = 0.30
BossGimmickRules.P034_HITS_PER_PLAYER = 6
BossGimmickRules.P034_DURATION_SEC = 6.0
BossGimmickRules.P034_BREAK_STUN_SEC = 3.0
BossGimmickRules.P008_GAZE_DOT_THRESHOLD = 0.25
BossGimmickRules.P008_STUN_DURATION_SEC = 3.0
BossGimmickRules.P008_BLIND_DURATION_SEC = 10.0
BossGimmickRules.P014_CHARGE_DURATION_SEC = 4.5
BossGimmickRules.P014_DOME_RADIUS = 12.0
BossGimmickRules.P062_V_PROBE_DIST = 24.0
BossGimmickRules.P062_V_WALL_PAD = 10.0
BossGimmickRules.P014_DOME_LATERAL_OFFSET = 18.0
BossGimmickRules.P022_BRAZIER_COUNT = 3
BossGimmickRules.P022_WARMTH_RADIUS = 12.0
BossGimmickRules.P022_CHILL_RATE_PER_SEC = 6.5
BossGimmickRules.P022_WARM_RATE_PER_SEC = 35.0
BossGimmickRules.P022_FREEZE_THRESHOLD = 100.0
BossGimmickRules.P022_CHILL_DEBUFF_DURATION_SEC = 10.0
BossGimmickRules.P022_CHILL_SPEED_MULT = 0.30
BossGimmickRules.P022_CHILL_WARM_DECAY_MULT = 3.0
BossGimmickRules.P031_BOOMERANG_SPEED = 14.0
BossGimmickRules.P031_DURATION_SEC = 16.0
BossGimmickRules.P031_MAX_DURATION_SEC = 28.0
BossGimmickRules.P031_PAIR_COLLIDE_RADIUS = 6.0
BossGimmickRules.P031_BOSS_COLLIDE_RADIUS = 9.0
BossGimmickRules.P031_FROST_PAUSE_SEC = 5.0
BossGimmickRules.P031_WEAKEN_DURATION_SEC = 8.0
BossGimmickRules.P031_BODY_COLLIDE_ARM_SEC = 0.8
BossGimmickRules.P031_DEFAULT_DAMAGE_REDUCTION = 0.50
BossGimmickRules.P006_AIRBORNE_DURATION_SEC = 0.70
BossGimmickRules.P006_POST_LAND_JUMP_DELAY_SEC = 1.35
BossGimmickRules.P025_HP_THRESHOLD = 0.20
BossGimmickRules.P025_MIN_SAFE_RADIUS = 22.0
BossGimmickRules.P025_SHRINK_DURATION_SEC = 9.0
BossGimmickRules.P025_OUTER_TICK_MAX_HP_RATIO = 0.20
BossGimmickRules.P061_SAFE_RING_RADIUS = 13.0
BossGimmickRules.P061_SAFE_RING_SPEED = 10.0
BossGimmickRules.P035_HP_THRESHOLD = 0.30
BossGimmickRules.P035_CLIMAX_GROGGY_SEC = 3.0
BossGimmickRules.MELEE_GIMMICK_HALF_ANGLE_DEG = 80.0
BossGimmickRules.MELEE_GIMMICK_CLOSE_RADIUS = 4.5
-- Outlasts any encounter so pools only clear on boss death or reset.
BossGimmickRules.P042_POISON_DURATION_SEC = 600.0
BossGimmickRules.P042_POISON_POOL_CAP = 6
BossGimmickRules.P042_BAIT_SEC = 2.0
BossGimmickRules.P042_ESCAPE_SEC = 1.5
BossGimmickRules.P056_FAIL_DAMAGE_RATIO = 0.28
BossGimmickRules.P035_BEAM_ESCAPE_SEC = 0.80
BossGimmickRules.P035_WAVE_DAMAGE_RATIO = 0.35
BossGimmickRules.P047_WAVE_TELEGRAPH_FLOOR_SEC = 0.90
BossGimmickRules.GROGGY_EXPOSE_DAMAGE_MULT = 1.50 -- mirrors BossCombatFSM
BossGimmickRules.TIMEOUT_NOTICE_SEC = 5.0

export type GroggyBreakState = {
	castId: number,
	threshold: number,
	accumulated: number,
	broken: boolean,
	groggyDurationSec: number,
}

export type GroggyHitOutcome = {
	nextState: GroggyBreakState,
	triggeredBreak: boolean,
	cancelRemainingStages: boolean,
	groggyDurationSec: number,
}

export type ForbiddenCircle = {
	x: number,
	z: number,
	radius: number,
}

export type FlowerPlacementContext = {
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	bossX: number,
	bossZ: number,
	bossBodyRadius: number?,
	poisonZones: { ForbiddenCircle }?,
	count: number?,
	baseAngleRad: number?,
}

export type CleanseFlowerState = {
	flowerId: number,
	x: number,
	z: number,
	hp: number,
	maxHp: number,
	destroyed: boolean,
	expiresAt: number,
}

export type FlowerDamageOutcome = {
	nextFlower: CleanseFlowerState,
	destroyedNow: boolean,
	cleanseHazardSpec: BossHazardRules.HazardSpec?,
}

export type CoverRock = {
	rockId: number,
	x: number,
	z: number,
	radius: number,
}

export type CoverPlanResult = {
	rocks: { CoverRock },
	chargeDurationSec: number,
	allReachable: boolean,
}

export type ArenaPillar = {
	pillarId: number,
	x: number,
	z: number,
	radius: number,
}

export type TrackingDumbbellState = {
	orbId: number,
	targetUserId: number,
	x: number,
	z: number,
	radius: number,
	speed: number,
	damage: number,
	expiresAt: number,
	destroyed: boolean,
	hitTarget: boolean,
	armedAt: number?, -- hovers harmlessly until this time; nil means armed
}

export type DumbbellStepResult = {
	nextDumbbells: { TrackingDumbbellState },
	hitEvents: { { userId: number, orbId: number, damage: number } },
	pillarCollisions: { { orbId: number, pillarId: number, x: number, z: number } },
	weakenDurationSec: number,
	weakenDamageMult: number,
	bossKnockdownSec: number,
	bossDamageState: string?,
}

export type TimeoutNotice = {
	seq: number,
	hpPct: number,
	lockedUntil: number,
}

export type ReflectTimeline = {
	reflectStartAt: number,
	crackWarnAt: number,
	reflectEndAt: number,
	exhaustedEndAt: number,
	damageStateOverride: "GroggyExpose",
}

export type StonePrisonState = {
	prisonId: number,
	trappedUserId: number,
	x: number,
	z: number,
	radius: number,
	weakWallX: number,
	weakWallZ: number,
	hp: number,
	maxHp: number,
	broken: boolean,
	detonateAt: number,
}

export type PrisonDamageOutcome = {
	nextPrison: StonePrisonState,
	escapedNow: boolean,
	cancelDetonation: boolean,
	bossHeadBowDurationSec: number,
}

local TWO_PI = math.pi * 2
local FLOWER_STACK_DIST = 18
local CANDIDATE_RADII = { 28, 44, 58 }
local ANGLE_COUNT = 12

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: any, fallback: number): number
	if isFiniteNumber(value) then
		return value :: number
	end
	return fallback
end

local function positiveOr(value: any, fallback: number): number
	if isFiniteNumber(value) and (value :: number) > 0 then
		return value :: number
	end
	return fallback
end

local function nonNegFinite(value: any): number
	if isFiniteNumber(value) and (value :: number) > 0 then
		return value :: number
	end
	return 0
end

local function copyGroggy(state: GroggyBreakState): GroggyBreakState
	return {
		castId = state.castId,
		threshold = state.threshold,
		accumulated = state.accumulated,
		broken = state.broken,
		groggyDurationSec = state.groggyDurationSec,
	}
end

local function copyFlower(flower: CleanseFlowerState): CleanseFlowerState
	return {
		flowerId = flower.flowerId,
		x = flower.x,
		z = flower.z,
		hp = flower.hp,
		maxHp = flower.maxHp,
		destroyed = flower.destroyed,
		expiresAt = flower.expiresAt,
	}
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

function BossGimmickRules.createGroggyBreakState(
	castId: number,
	threshold: number,
	groggyDurationSec: number?
): GroggyBreakState
	return {
		castId = finiteOr(castId, 0),
		threshold = math.max(1, finiteOr(threshold, 1)),
		accumulated = 0,
		broken = false,
		groggyDurationSec = positiveOr(groggyDurationSec, BossGimmickRules.P030_GROGGY_DURATION_SEC),
	}
end

function BossGimmickRules.recordGroggyDamage(
	state: GroggyBreakState,
	hpDamage: number,
	stunDamage: number?
): GroggyHitOutcome
	local nextState = copyGroggy(state)
	if nextState.broken == true then
		return {
			nextState = nextState,
			triggeredBreak = false,
			cancelRemainingStages = false,
			groggyDurationSec = 0,
		}
	end
	local gain = nonNegFinite(hpDamage) + nonNegFinite(stunDamage) * BossGimmickRules.P030_STUN_CONTRIBUTION_MULT
	nextState.accumulated = nextState.accumulated + gain
	if nextState.accumulated >= nextState.threshold then
		nextState.broken = true
		return {
			nextState = nextState,
			triggeredBreak = true,
			cancelRemainingStages = true,
			groggyDurationSec = nextState.groggyDurationSec,
		}
	end
	return {
		nextState = nextState,
		triggeredBreak = false,
		cancelRemainingStages = false,
		groggyDurationSec = 0,
	}
end

local function poisonClearance(poisonZones: { ForbiddenCircle }?, x: number, z: number): number
	local minClear = math.huge
	if type(poisonZones) ~= "table" then
		return minClear
	end
	for _, zone in poisonZones do
		if type(zone) == "table" and isFiniteNumber(zone.x) and isFiniteNumber(zone.z) then
			local radius = math.max(0, finiteOr(zone.radius, 0))
			local clear = dist(x, z, zone.x, zone.z) - (radius + BossGimmickRules.P051_POISON_CLEARANCE_PAD)
			if clear < minClear then
				minClear = clear
			end
		end
	end
	return minClear
end

local function overlapsPoison(poisonZones: { ForbiddenCircle }?, x: number, z: number): boolean
	if type(poisonZones) ~= "table" then
		return false
	end
	for _, zone in poisonZones do
		if type(zone) == "table" and isFiniteNumber(zone.x) and isFiniteNumber(zone.z) then
			local radius = math.max(0, finiteOr(zone.radius, 0))
			if dist(x, z, zone.x, zone.z) < radius + BossGimmickRules.P051_POISON_CLEARANCE_PAD then
				return true
			end
		end
	end
	return false
end

local function stackedOnPicked(picked: { { x: number, z: number } }, x: number, z: number): boolean
	for _, other in picked do
		if dist(x, z, other.x, other.z) < FLOWER_STACK_DIST then
			return true
		end
	end
	return false
end

function BossGimmickRules.resolveFlowerPositions(ctx: FlowerPlacementContext): { { x: number, z: number } }
	local centerX = finiteOr(if type(ctx) == "table" then ctx.arenaCenterX else nil, 0)
	local centerZ = finiteOr(if type(ctx) == "table" then ctx.arenaCenterZ else nil, 0)
	local arenaRadius = math.max(1, finiteOr(if type(ctx) == "table" then ctx.arenaRadius else nil, 75))
	local bossX = finiteOr(if type(ctx) == "table" then ctx.bossX else nil, centerX)
	local bossZ = finiteOr(if type(ctx) == "table" then ctx.bossZ else nil, centerZ)
	local bodyRadius = if type(ctx) == "table" then ctx.bossBodyRadius else nil
	local poisonZones = if type(ctx) == "table" then ctx.poisonZones else nil
	local rawCount = if type(ctx) == "table" then ctx.count else nil
	local desiredCount = math.clamp(math.floor(finiteOr(rawCount, 1)), 1, 3)
	local baseAngle = finiteOr(if type(ctx) == "table" then ctx.baseAngleRad else nil, 0)
	local maxR = math.max(10, arenaRadius - BossGimmickRules.P051_ARENA_WALL_PAD)
	local bossClear = math.max(4, finiteOr(bodyRadius, 6)) + BossGimmickRules.P051_BOSS_CLEARANCE_PAD

	local picked: { { x: number, z: number } } = {}
	for _, rawR in CANDIDATE_RADII do
		local radius = math.min(rawR, maxR)
		for index = 0, ANGLE_COUNT - 1 do
			if #picked >= desiredCount then
				break
			end
			local angle = baseAngle + index * (TWO_PI / ANGLE_COUNT)
			local x = centerX + radius * math.cos(angle)
			local z = centerZ + radius * math.sin(angle)
			local bossDist = dist(x, z, bossX, bossZ)
			if
				bossDist >= bossClear
				and not overlapsPoison(poisonZones, x, z)
				and not stackedOnPicked(picked, x, z)
			then
				table.insert(picked, { x = x, z = z })
			end
		end
		if #picked >= desiredCount then
			break
		end
	end

	if #picked > 0 then
		return picked
	end

	local fallbackR = math.min(44, maxR)
	local bestX = centerX + fallbackR * math.cos(baseAngle)
	local bestZ = centerZ + fallbackR * math.sin(baseAngle)
	local bestScore = -math.huge
	local foundClear = false
	for index = 0, ANGLE_COUNT - 1 do
		local angle = baseAngle + index * (TWO_PI / ANGLE_COUNT)
		local x = centerX + fallbackR * math.cos(angle)
		local z = centerZ + fallbackR * math.sin(angle)
		local bossDist = dist(x, z, bossX, bossZ)
		local score = math.min(bossDist - bossClear, poisonClearance(poisonZones, x, z))
		if bossDist >= bossClear then
			if (not foundClear) or score > bestScore then
				foundClear = true
				bestScore = score
				bestX = x
				bestZ = z
			end
		elseif not foundClear then
			if bossDist > bestScore then
				bestScore = bossDist
				bestX = x
				bestZ = z
			end
		end
	end
	return { { x = bestX, z = bestZ } }
end

function BossGimmickRules.createCleanseFlower(
	flowerId: number,
	x: number,
	z: number,
	maxHp: number,
	expiresAt: number
): CleanseFlowerState
	local hp = math.max(1, finiteOr(maxHp, 100))
	return {
		flowerId = finiteOr(flowerId, 0),
		x = finiteOr(x, 0),
		z = finiteOr(z, 0),
		hp = hp,
		maxHp = hp,
		destroyed = false,
		expiresAt = finiteOr(expiresAt, 0),
	}
end

function BossGimmickRules.damageCleanseFlower(
	flower: CleanseFlowerState,
	damage: number,
	now: number,
	resetSeq: number,
	castId: number,
	floorY: number
): FlowerDamageOutcome
	local nextFlower = copyFlower(flower)
	local clock = finiteOr(now, 0)
	if nextFlower.destroyed == true or clock > nextFlower.expiresAt then
		return {
			nextFlower = nextFlower,
			destroyedNow = false,
			cleanseHazardSpec = nil,
		}
	end
	nextFlower.hp = math.max(0, nextFlower.hp - nonNegFinite(damage))
	if nextFlower.hp > 0 then
		return {
			nextFlower = nextFlower,
			destroyedNow = false,
			cleanseHazardSpec = nil,
		}
	end
	nextFlower.destroyed = true
	nextFlower.hp = 0
	local spec: BossHazardRules.HazardSpec = {
		hazardId = 0,
		resetSeq = finiteOr(resetSeq, 0),
		castId = finiteOr(castId, 0),
		groupId = BossGimmickRules.POISON_GROUP_ID,
		isSafeArea = true,
		hitMode = "Periodic",
		defenseTag = "Gimmick",
		geometry = {
			shape = "Circle",
			radius = BossGimmickRules.P051_FLOWER_SAFE_RADIUS,
			isSafeArea = true,
		},
		originX = nextFlower.x,
		originZ = nextFlower.z,
		dirX = 0,
		dirZ = 1,
		floorY = finiteOr(floorY, 0),
		damage = 0,
		startTime = clock,
		hitStartTime = clock,
		expiresAt = clock + BossGimmickRules.P051_FLOWER_SAFE_DURATION_SEC,
		tickIntervalSec = 1.0,
		persistOnCancel = true,
	}
	return {
		nextFlower = nextFlower,
		destroyedNow = true,
		cleanseHazardSpec = spec,
	}
end

local function copyDumbbell(orb: TrackingDumbbellState): TrackingDumbbellState
	return {
		orbId = orb.orbId,
		targetUserId = orb.targetUserId,
		x = orb.x,
		z = orb.z,
		radius = orb.radius,
		speed = orb.speed,
		damage = orb.damage,
		expiresAt = orb.expiresAt,
		destroyed = orb.destroyed,
		hitTarget = orb.hitTarget,
		armedAt = orb.armedAt,
	}
end

function BossGimmickRules.buildCoverRocks(
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	baseAngleRad: number?,
	playerPositions: { { x: number, z: number } }?,
	baseChargeSec: number?
): CoverPlanResult
	local centerX = finiteOr(arenaCenterX, 0)
	local centerZ = finiteOr(arenaCenterZ, 0)
	local radius = math.max(1, finiteOr(arenaRadius, 75))
	local baseAngle = finiteOr(baseAngleRad, 0)
	local offset = math.min(BossGimmickRules.P056_COVER_ROCK_OFFSET, math.max(12, radius - 18))
	local rocks: { CoverRock } = {}
	for index = 1, BossGimmickRules.P056_COVER_ROCK_COUNT do
		local angle = baseAngle + (index - 1) * (math.pi / 2)
		table.insert(rocks, {
			rockId = index,
			x = centerX + offset * math.cos(angle),
			z = centerZ + offset * math.sin(angle),
			radius = BossGimmickRules.P056_COVER_ROCK_RADIUS,
		})
	end

	local maxMinDist = 0
	if type(playerPositions) == "table" then
		for _, player in playerPositions do
			if type(player) == "table" and isFiniteNumber(player.x) and isFiniteNumber(player.z) then
				local minDist = math.huge
				for _, rock in rocks do
					local outwardX = rock.x - centerX
					local outwardZ = rock.z - centerZ
					local outwardLen = math.sqrt(outwardX * outwardX + outwardZ * outwardZ)
					local dirX = 1
					local dirZ = 0
					if outwardLen > 1e-12 then
						dirX = outwardX / outwardLen
						dirZ = outwardZ / outwardLen
					end
					local shadowX = rock.x + dirX * (rock.radius + 3.0)
					local shadowZ = rock.z + dirZ * (rock.radius + 3.0)
					local walkDist = dist(player.x, player.z, shadowX, shadowZ)
					if walkDist < minDist then
						minDist = walkDist
					end
				end
				if minDist < math.huge and minDist > maxMinDist then
					maxMinDist = minDist
				end
			end
		end
	end

	local requiredWalkTime = maxMinDist / BossGimmickRules.PLAYER_WALK_SPEED + 0.60
	local chargeSec =
		math.max(positiveOr(baseChargeSec, BossGimmickRules.P056_BASE_CHARGE_SEC), math.min(7.5, requiredWalkTime))
	local allReachable = maxMinDist <= (chargeSec - 0.30) * BossGimmickRules.PLAYER_WALK_SPEED
	return {
		rocks = rocks,
		chargeDurationSec = chargeSec,
		allReachable = allReachable,
	}
end

function BossGimmickRules.isCoveredByRock(
	blastOriginX: number,
	blastOriginZ: number,
	px: number,
	pz: number,
	rocks: { CoverRock }
): boolean
	if type(rocks) ~= "table" or #rocks == 0 then
		return false
	end
	if
		not isFiniteNumber(blastOriginX)
		or not isFiniteNumber(blastOriginZ)
		or not isFiniteNumber(px)
		or not isFiniteNumber(pz)
	then
		return false
	end
	for _, rock in rocks do
		if
			type(rock) == "table"
			and isFiniteNumber(rock.x)
			and isFiniteNumber(rock.z)
			and isFiniteNumber(rock.radius)
		then
			local rx = rock.x - blastOriginX
			local rz = rock.z - blastOriginZ
			local rockDist = math.sqrt(rx * rx + rz * rz)
			if rockDist >= 1e-4 then
				local ux = rx / rockDist
				local uz = rz / rockDist
				local vx = px - blastOriginX
				local vz = pz - blastOriginZ
				local along = vx * ux + vz * uz
				local perp = math.abs(vx * -uz + vz * ux)
				if
					along >= rockDist
					and along <= rockDist + BossGimmickRules.P056_COVER_SHADOW_DEPTH
					and perp <= rock.radius + BossGimmickRules.P056_COVER_SHADOW_HALF_PAD
				then
					return true
				end
			end
		end
	end
	return false
end

-- Same shadow test the server uses, for client-side cover feedback.
function BossGimmickRules.isPlayerCovered(
	blastOriginX: number,
	blastOriginZ: number,
	px: number,
	pz: number,
	rocks: { CoverRock }
): boolean
	return BossGimmickRules.isCoveredByRock(blastOriginX, blastOriginZ, px, pz, rocks)
end

function BossGimmickRules.resolveP056GroggySec(hpRatio: number?): number
	local ratio = finiteOr(hpRatio, 1)
	return if ratio <= BossGimmickRules.P056_GROGGY_HP_THRESHOLD then BossGimmickRules.P056_GROGGY_DURATION_SEC else 0
end

function BossGimmickRules.buildP046Timeline(reflectStartAt: number): ReflectTimeline
	local startAt = finiteOr(reflectStartAt, 0)
	local reflectEndAt = startAt + BossGimmickRules.P046_REFLECT_DURATION_SEC
	return {
		reflectStartAt = startAt,
		crackWarnAt = reflectEndAt - BossGimmickRules.P046_CRACK_WARN_LEAD_SEC,
		reflectEndAt = reflectEndAt,
		exhaustedEndAt = reflectEndAt + BossGimmickRules.P046_EXHAUSTED_DURATION_SEC,
		damageStateOverride = "GroggyExpose",
	}
end

function BossGimmickRules.isP046CrackWarning(reflectEndAt: number?, now: number): boolean
	if not isFiniteNumber(reflectEndAt) or not isFiniteNumber(now) then
		return false
	end
	local endAt = reflectEndAt :: number
	return now >= endAt - BossGimmickRules.P046_CRACK_WARN_LEAD_SEC and now < endAt
end

function BossGimmickRules.computeTimeoutHpPct(hp: number?, maxHp: number?): number
	local pct = math.ceil((finiteOr(hp, 0) / math.max(1, finiteOr(maxHp, 1))) * 100)
	return math.clamp(pct, 0, 100)
end

-- The server resets boss HP when the timer expires, so its pre-reset percentage wins over live HUD values.
function BossGimmickRules.latchTimeoutNotice(
	lastSeq: number?,
	seq: number?,
	serverHpPct: number?,
	hp: number?,
	maxHp: number?,
	now: number
): TimeoutNotice?
	if not isFiniteNumber(seq) or not isFiniteNumber(now) or (seq :: number) <= finiteOr(lastSeq, 0) then
		return nil
	end
	local pct = if isFiniteNumber(serverHpPct)
		then math.clamp(math.ceil(serverHpPct :: number), 0, 100)
		else BossGimmickRules.computeTimeoutHpPct(hp, maxHp)
	return {
		seq = seq :: number,
		hpPct = pct,
		lockedUntil = now + BossGimmickRules.TIMEOUT_NOTICE_SEC,
	}
end

function BossGimmickRules.isTimeoutNoticeLocked(notice: TimeoutNotice?, now: number): boolean
	return notice ~= nil and isFiniteNumber(now) and now < notice.lockedUntil
end

function BossGimmickRules.selectDumbbellTargets(
	candidates: { { userId: number, alive: boolean? } },
	mainTargetUserId: number?
): { number }
	local eligible: { number } = {}
	local seen: { [number]: boolean } = {}
	if type(candidates) == "table" then
		for _, candidate in candidates do
			if type(candidate) == "table" and isFiniteNumber(candidate.userId) and candidate.alive ~= false then
				local userId = candidate.userId
				if seen[userId] ~= true then
					seen[userId] = true
					table.insert(eligible, userId)
				end
			end
		end
	end
	table.sort(eligible)
	if #eligible == 0 then
		return {}
	end
	if #eligible == 1 then
		return { eligible[1] }
	end
	local picked: { number } = {}
	for _, userId in eligible do
		if mainTargetUserId == nil or userId ~= mainTargetUserId then
			table.insert(picked, userId)
			if #picked >= 2 then
				break
			end
		end
	end
	return picked
end

function BossGimmickRules.buildArenaPillars(
	arenaCenterX: number,
	arenaCenterZ: number,
	arenaRadius: number,
	baseAngleRad: number?
): { ArenaPillar }
	local centerX = finiteOr(arenaCenterX, 0)
	local centerZ = finiteOr(arenaCenterZ, 0)
	local radius = math.max(1, finiteOr(arenaRadius, 75))
	local baseAngle = finiteOr(baseAngleRad, 0)
	local offset = math.min(BossGimmickRules.P058_PILLAR_OFFSET, math.max(14, radius - 18))
	local pillars: { ArenaPillar } = {}
	for index = 1, 3 do
		local angle = baseAngle + (index - 1) * (2 * math.pi / 3)
		table.insert(pillars, {
			pillarId = index,
			x = centerX + offset * math.cos(angle),
			z = centerZ + offset * math.sin(angle),
			radius = BossGimmickRules.P058_PILLAR_RADIUS,
		})
	end
	return pillars
end

function BossGimmickRules.createTrackingDumbbell(
	orbId: number,
	targetUserId: number,
	x: number,
	z: number,
	damage: number,
	now: number,
	armedAt: number?
): TrackingDumbbellState
	local clock = finiteOr(now, 0)
	return {
		orbId = finiteOr(orbId, 0),
		targetUserId = finiteOr(targetUserId, 0),
		x = finiteOr(x, 0),
		z = finiteOr(z, 0),
		radius = BossGimmickRules.P058_DUMBBELL_RADIUS,
		speed = BossGimmickRules.P058_DUMBBELL_SPEED,
		damage = math.max(0, finiteOr(damage, 0)),
		expiresAt = clock + BossGimmickRules.P058_DUMBBELL_DURATION_SEC,
		destroyed = false,
		hitTarget = false,
		armedAt = if isFiniteNumber(armedAt) then armedAt else 0,
	}
end

function BossGimmickRules.stepTrackingDumbbells(
	dumbbells: { TrackingDumbbellState },
	pillars: { ArenaPillar },
	players: { { userId: number, x: number, z: number, alive: boolean? } },
	dt: number,
	now: number
): DumbbellStepResult
	local clock = finiteOr(now, 0)
	local elapsed = if isFiniteNumber(dt) and (dt :: number) > 0 then dt :: number else 0
	local aliveById: { [number]: { userId: number, x: number, z: number } } = {}
	if type(players) == "table" then
		for _, player in players do
			if
				type(player) == "table"
				and isFiniteNumber(player.userId)
				and isFiniteNumber(player.x)
				and isFiniteNumber(player.z)
				and player.alive ~= false
			then
				aliveById[player.userId] = {
					userId = player.userId,
					x = player.x,
					z = player.z,
				}
			end
		end
	end

	local nextDumbbells: { TrackingDumbbellState } = {}
	local hitEvents: { { userId: number, orbId: number, damage: number } } = {}
	local pillarCollisions: { { orbId: number, pillarId: number, x: number, z: number } } = {}
	local weakenDurationSec = 0
	if type(dumbbells) ~= "table" then
		return {
			nextDumbbells = nextDumbbells,
			hitEvents = hitEvents,
			pillarCollisions = pillarCollisions,
			weakenDurationSec = weakenDurationSec,
			weakenDamageMult = 1.0,
			bossKnockdownSec = 0,
			bossDamageState = nil,
		}
	end

	local pillarList: { ArenaPillar } = {}
	if type(pillars) == "table" then
		for _, pillar in pillars do
			if
				type(pillar) == "table"
				and isFiniteNumber(pillar.pillarId)
				and isFiniteNumber(pillar.x)
				and isFiniteNumber(pillar.z)
			then
				table.insert(pillarList, {
					pillarId = pillar.pillarId,
					x = pillar.x,
					z = pillar.z,
					radius = math.max(0, finiteOr(pillar.radius, BossGimmickRules.P058_PILLAR_RADIUS)),
				})
			end
		end
	end

	for _, source in dumbbells do
		if type(source) == "table" then
			local orb = copyDumbbell(source)
			if orb.destroyed == true or clock > orb.expiresAt then
				continue
			end
			if clock < finiteOr(orb.armedAt, 0) then
				table.insert(nextDumbbells, orb)
				continue
			end
			local target = aliveById[orb.targetUserId]
			if target ~= nil and elapsed > 0 then
				local dx = target.x - orb.x
				local dz = target.z - orb.z
				local travel = math.sqrt(dx * dx + dz * dz)
				if travel > 1e-12 then
					local step = math.min(travel, math.max(0, finiteOr(orb.speed, 0)) * elapsed)
					orb.x += (dx / travel) * step
					orb.z += (dz / travel) * step
				end
			end

			local smashed = false
			for _, pillar in pillarList do
				if dist(orb.x, orb.z, pillar.x, pillar.z) <= orb.radius + pillar.radius then
					orb.destroyed = true
					table.insert(pillarCollisions, {
						orbId = orb.orbId,
						pillarId = pillar.pillarId,
						x = orb.x,
						z = orb.z,
					})
					weakenDurationSec = BossGimmickRules.P058_WEAKEN_DURATION_SEC
					smashed = true
					break
				end
			end
			if not smashed and target ~= nil then
				if dist(orb.x, orb.z, target.x, target.z) <= orb.radius + 1.5 then
					orb.destroyed = true
					orb.hitTarget = true
					table.insert(hitEvents, {
						userId = target.userId,
						orbId = orb.orbId,
						damage = orb.damage,
					})
				end
			end
			if orb.destroyed ~= true then
				table.insert(nextDumbbells, orb)
			end
		end
	end

	return {
		nextDumbbells = nextDumbbells,
		hitEvents = hitEvents,
		pillarCollisions = pillarCollisions,
		weakenDurationSec = weakenDurationSec,
		weakenDamageMult = if #pillarCollisions > 0 then BossGimmickRules.P058_WEAKEN_DAMAGE_MULT else 1.0,
		bossKnockdownSec = if #pillarCollisions > 0 then BossGimmickRules.P058_PILLAR_DOWN_SEC else 0,
		bossDamageState = if #pillarCollisions > 0 then "GroggyExpose" else nil,
	}
end

function BossGimmickRules.findNearestPillar(x: number, z: number, pillars: { ArenaPillar }): ArenaPillar?
	if type(pillars) ~= "table" or not isFiniteNumber(x) or not isFiniteNumber(z) then
		return nil
	end
	local best: ArenaPillar? = nil
	local bestDist = math.huge
	for _, pillar in pillars do
		if type(pillar) == "table" and isFiniteNumber(pillar.x) and isFiniteNumber(pillar.z) then
			local d = dist(x, z, pillar.x, pillar.z)
			if d < bestDist then
				best, bestDist = pillar, d
			end
		end
	end
	return best
end

function BossGimmickRules.resolveBossWeakenMult(weakenUntil: number?, now: number, multOverride: number?): number
	if weakenUntil ~= nil and isFiniteNumber(weakenUntil) and isFiniteNumber(now) and now < weakenUntil then
		if multOverride ~= nil and isFiniteNumber(multOverride) and (multOverride :: number) > 0 then
			return multOverride :: number
		end
		return BossGimmickRules.P058_WEAKEN_DAMAGE_MULT
	end
	return 1.0
end

function BossGimmickRules.resolveCombinedVulnerabilityMult(justDodgeGroggyMult: number, weakenMult: number): number
	local groggy = if isFiniteNumber(justDodgeGroggyMult) and justDodgeGroggyMult > 0 then justDodgeGroggyMult else 1.0
	local weaken = if isFiniteNumber(weakenMult) and weakenMult > 0 then weakenMult else 1.0
	return math.max(groggy, weaken)
end

-- Extra factor applied before the FSM, so weaken and the FSM's own groggy bonus resolve to their max.
function BossGimmickRules.resolveWeakenShare(
	combinedMult: number,
	weakenMult: number,
	isGroggy: boolean,
	combinedGroggyMult: number
): number
	local combined = if isFiniteNumber(combinedMult) and combinedMult > 0 then combinedMult else 1.0
	local applied = combined
	if isGroggy and isFiniteNumber(combinedGroggyMult) and combinedGroggyMult > 0 then
		applied = combined / combinedGroggyMult * BossGimmickRules.GROGGY_EXPOSE_DAMAGE_MULT
	end
	return BossGimmickRules.resolveCombinedVulnerabilityMult(applied, weakenMult) / applied
end

local function copyPrison(prison: StonePrisonState): StonePrisonState
	return {
		prisonId = prison.prisonId,
		trappedUserId = prison.trappedUserId,
		x = prison.x,
		z = prison.z,
		radius = prison.radius,
		weakWallX = prison.weakWallX,
		weakWallZ = prison.weakWallZ,
		hp = prison.hp,
		maxHp = prison.maxHp,
		broken = prison.broken,
		detonateAt = prison.detonateAt,
	}
end

local function normalizeWeakDir(dirX: number, dirZ: number): (number, number)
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

function BossGimmickRules.isBackToBackDowntimeBlocked(lastPatternCode: string?, candidatePatternCode: string?): boolean
	return lastPatternCode == "P034" and candidatePatternCode == "P014"
end

function BossGimmickRules.createStonePrison(
	prisonId: number,
	trappedUserId: number,
	x: number,
	z: number,
	weakDirX: number,
	weakDirZ: number,
	maxHp: number,
	detonateAt: number
): StonePrisonState
	local originX = finiteOr(x, 0)
	local originZ = finiteOr(z, 0)
	local ndx, ndz = normalizeWeakDir(weakDirX, weakDirZ)
	local hp = math.max(1, finiteOr(maxHp, 100))
	return {
		prisonId = finiteOr(prisonId, 0),
		trappedUserId = finiteOr(trappedUserId, 0),
		x = originX,
		z = originZ,
		radius = BossGimmickRules.P054_PRISON_RADIUS,
		weakWallX = originX + ndx * BossGimmickRules.P054_PRISON_RADIUS,
		weakWallZ = originZ + ndz * BossGimmickRules.P054_PRISON_RADIUS,
		hp = hp,
		maxHp = hp,
		broken = false,
		detonateAt = finiteOr(detonateAt, 0),
	}
end

function BossGimmickRules.damagePrisonWall(prison: StonePrisonState, damage: number, now: number): PrisonDamageOutcome
	local nextPrison = copyPrison(prison)
	local clock = finiteOr(now, 0)
	if nextPrison.broken == true or clock > nextPrison.detonateAt then
		return {
			nextPrison = nextPrison,
			escapedNow = false,
			cancelDetonation = false,
			bossHeadBowDurationSec = 0,
		}
	end
	nextPrison.hp = nextPrison.hp - nonNegFinite(damage)
	if nextPrison.hp <= 0 then
		nextPrison.broken = true
		nextPrison.hp = 0
		return {
			nextPrison = nextPrison,
			escapedNow = true,
			cancelDetonation = true,
			bossHeadBowDurationSec = BossGimmickRules.P054_HEAD_BOW_DURATION_SEC,
		}
	end
	return {
		nextPrison = nextPrison,
		escapedNow = false,
		cancelDetonation = false,
		bossHeadBowDurationSec = 0,
	}
end

function BossGimmickRules.isPlayerTrappedInPrison(prisons: { StonePrisonState }?, userId: number, now: number): boolean
	if type(prisons) ~= "table" or not isFiniteNumber(userId) then
		return false
	end
	local clock = finiteOr(now, 0)
	for _, prison in prisons do
		if
			type(prison) == "table"
			and prison.broken ~= true
			and prison.trappedUserId == userId
			and isFiniteNumber(prison.detonateAt)
			and clock <= prison.detonateAt
		then
			return true
		end
	end
	return false
end

export type ChainTetherMode = "PlayerLink" | "BossTether"

export type ChainTetherState = {
	tetherId: number,
	mode: ChainTetherMode,
	userIdA: number,
	userIdB: number?, -- nil when mode == "BossTether"
	userIds: { number }?, -- all players tethered to boss in BossTether mode
	lastTickAt: number?,
	expiresAt: number,
	resolved: boolean,
	brokenCleanly: boolean,
	knockbackGraceUntil: number?,
}

export type ChainStepResult = {
	nextTether: ChainTetherState,
	dissolvedNow: boolean,
	penaltyUserIds: { number },
	tickPenaltyUserIds: { number },
}

export type SpearBarrierState = {
	castId: number,
	hitsRequired: number,
	hitsLanded: number,
	expiresAt: number,
	broken: boolean,
}

export type SpearHitOutcome = {
	nextBarrier: SpearBarrierState,
	brokenNow: boolean,
	cancelBlast: boolean,
	stunDurationSec: number,
}

export type GazeMode = "LookAway" | "LookAt"

export type SafeDomeState = {
	x: number,
	z: number,
	radius: number,
	expiresAt: number,
}

local function copyChainTether(tether: ChainTetherState): ChainTetherState
	local ids: { number }? = nil
	if type(tether.userIds) == "table" then
		ids = {}
		for _, uid in tether.userIds do
			table.insert(ids, uid)
		end
	end
	return {
		tetherId = tether.tetherId,
		mode = tether.mode,
		userIdA = tether.userIdA,
		userIdB = tether.userIdB,
		userIds = ids,
		lastTickAt = tether.lastTickAt,
		expiresAt = tether.expiresAt,
		resolved = tether.resolved,
		brokenCleanly = tether.brokenCleanly,
		knockbackGraceUntil = tether.knockbackGraceUntil,
	}
end

local function copySpearBarrier(barrier: SpearBarrierState): SpearBarrierState
	return {
		castId = barrier.castId,
		hitsRequired = barrier.hitsRequired,
		hitsLanded = barrier.hitsLanded,
		expiresAt = barrier.expiresAt,
		broken = barrier.broken,
	}
end

local function normalize2(x: number, z: number): (number, number)
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return 0, 0
	end
	local lenSq = x * x + z * z
	if lenSq <= 1e-12 then
		return 0, 0
	end
	local len = math.sqrt(lenSq)
	return x / len, z / len
end

function BossGimmickRules.resolveSafeVAngle(
	bossX: number,
	bossZ: number,
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	candidateAngleRad: number
): number
	local originX = finiteOr(bossX, 0)
	local originZ = finiteOr(bossZ, 0)
	local cx = finiteOr(centerX, 0)
	local cz = finiteOr(centerZ, 0)
	local radius = finiteOr(arenaRadius, 75)
	local angle = finiteOr(candidateAngleRad, 0)
	local probeX = originX + math.cos(angle) * BossGimmickRules.P062_V_PROBE_DIST
	local probeZ = originZ + math.sin(angle) * BossGimmickRules.P062_V_PROBE_DIST
	if dist(probeX, probeZ, cx, cz) <= radius - BossGimmickRules.P062_V_WALL_PAD then
		return angle
	end
	return math.atan2(cz - originZ, cx - originX)
end

function BossGimmickRules.createChainTether(tetherId: number, userIds: { number }, expiresAt: number): ChainTetherState
	local ids: { number } = {}
	local seen: { [number]: boolean } = {}
	if type(userIds) == "table" then
		for _, userId in userIds do
			if isFiniteNumber(userId) and not seen[userId] then
				seen[userId] = true
				table.insert(ids, userId)
			end
		end
	end
	return {
		tetherId = finiteOr(tetherId, 0),
		mode = "BossTether",
		userIdA = ids[1] or 0,
		userIdB = nil,
		userIds = ids,
		lastTickAt = nil,
		expiresAt = finiteOr(expiresAt, 0),
		resolved = false,
		brokenCleanly = false,
		knockbackGraceUntil = nil,
	}
end

function BossGimmickRules.stepChainTether(
	tether: ChainTetherState,
	bossX: number,
	bossZ: number,
	playersById: { [number]: { x: number, z: number, alive: boolean? } },
	now: number
): ChainStepResult
	local nextTether = copyChainTether(tether)
	if nextTether.resolved == true then
		return {
			nextTether = nextTether,
			dissolvedNow = false,
			penaltyUserIds = {},
			tickPenaltyUserIds = {},
		}
	end
	local lookup = if type(playersById) == "table" then playersById else {}
	local clock = finiteOr(now, 0)
	local trackedIds: { number } = {}
	if type(nextTether.userIds) == "table" and #nextTether.userIds > 0 then
		for _, uid in nextTether.userIds do
			table.insert(trackedIds, uid)
		end
	elseif nextTether.userIdA ~= 0 then
		table.insert(trackedIds, nextTether.userIdA)
	end

	local aliveIds: { number } = {}
	for _, uid in trackedIds do
		local p = lookup[uid]
		if p ~= nil and p.alive ~= false then
			table.insert(aliveIds, uid)
		end
	end
	if #aliveIds == 0 then
		nextTether.resolved = true
		nextTether.brokenCleanly = true
		return {
			nextTether = nextTether,
			dissolvedNow = true,
			penaltyUserIds = {},
			tickPenaltyUserIds = {},
		}
	end

	local tickPenaltyUserIds: { number } = {}
	local bx = finiteOr(bossX, 0)
	local bz = finiteOr(bossZ, 0)
	local tickInterval = BossGimmickRules.P028_TICK_INTERVAL_SEC
	local dueTick = nextTether.lastTickAt == nil or (clock - (nextTether.lastTickAt :: number)) >= tickInterval - 1e-6
	if dueTick then
		nextTether.lastTickAt = clock
		local graceUntil = nextTether.knockbackGraceUntil
		local inGrace = graceUntil ~= nil and isFiniteNumber(graceUntil) and clock < (graceUntil :: number)
		if not inGrace then
			for _, uid in aliveIds do
				local p = lookup[uid]
				local distToBoss = dist(finiteOr(p.x, 0), finiteOr(p.z, 0), bx, bz)
				if distToBoss > BossGimmickRules.P028_BOSS_MAX_DIST then
					table.insert(tickPenaltyUserIds, uid)
				end
			end
		end
	end

	if clock >= nextTether.expiresAt then
		nextTether.resolved = true
		nextTether.brokenCleanly = #tickPenaltyUserIds == 0
		return {
			nextTether = nextTether,
			dissolvedNow = true,
			penaltyUserIds = {},
			tickPenaltyUserIds = tickPenaltyUserIds,
		}
	end
	return {
		nextTether = nextTether,
		dissolvedNow = false,
		penaltyUserIds = {},
		tickPenaltyUserIds = tickPenaltyUserIds,
	}
end

function BossGimmickRules.createSpearBarrier(castId: number, playerCount: number, expiresAt: number): SpearBarrierState
	local count = math.clamp(math.floor(finiteOr(playerCount, 1)), 1, 4)
	return {
		castId = finiteOr(castId, 0),
		hitsRequired = BossGimmickRules.P034_HITS_PER_PLAYER * count,
		hitsLanded = 0,
		expiresAt = finiteOr(expiresAt, 0),
		broken = false,
	}
end

function BossGimmickRules.resolveSpearHitsRequired(aliveCount: number, currentRequired: number?): number
	local alive = math.clamp(math.floor(finiteOr(aliveCount, 1)), 1, 4)
	local nextRequired = math.max(BossGimmickRules.P034_HITS_PER_PLAYER, BossGimmickRules.P034_HITS_PER_PLAYER * alive)
	if currentRequired ~= nil and isFiniteNumber(currentRequired) then
		return math.min(currentRequired :: number, nextRequired)
	end
	return nextRequired
end

function BossGimmickRules.recordSpearHit(barrier: SpearBarrierState, hitWeight: number, now: number): SpearHitOutcome
	local nextBarrier = copySpearBarrier(barrier)
	local clock = finiteOr(now, 0)
	if nextBarrier.broken == true or clock > nextBarrier.expiresAt then
		return {
			nextBarrier = nextBarrier,
			brokenNow = false,
			cancelBlast = false,
			stunDurationSec = 0,
		}
	end
	nextBarrier.hitsLanded += math.max(1, math.floor(finiteOr(hitWeight, 1)))
	if nextBarrier.hitsLanded >= nextBarrier.hitsRequired then
		nextBarrier.broken = true
		return {
			nextBarrier = nextBarrier,
			brokenNow = true,
			cancelBlast = true,
			stunDurationSec = BossGimmickRules.P034_BREAK_STUN_SEC,
		}
	end
	return {
		nextBarrier = nextBarrier,
		brokenNow = false,
		cancelBlast = false,
		stunDurationSec = 0,
	}
end

function BossGimmickRules.evaluateGazeCheck(
	mode: GazeMode,
	playerLookX: number,
	playerLookZ: number,
	playerX: number,
	playerZ: number,
	bossX: number,
	bossZ: number
): boolean
	local lookX, lookZ = normalize2(playerLookX, playerLookZ)
	local toBossX, toBossZ =
		normalize2(finiteOr(bossX, 0) - finiteOr(playerX, 0), finiteOr(bossZ, 0) - finiteOr(playerZ, 0))
	local dot = lookX * toBossX + lookZ * toBossZ
	if mode == "LookAt" then
		return dot >= BossGimmickRules.P008_GAZE_DOT_THRESHOLD
	end
	return dot <= BossGimmickRules.P008_GAZE_DOT_THRESHOLD
end

function BossGimmickRules.resolveSafeDomeReachability(
	dome: SafeDomeState,
	players: { { x: number, z: number } }?,
	chargeSec: number,
	centerX: number,
	centerZ: number
): (SafeDomeState, number, boolean)
	local nextDome = {
		x = dome.x,
		z = dome.z,
		radius = dome.radius,
		expiresAt = dome.expiresAt,
	}
	local charge = math.max(0.5, finiteOr(chargeSec, BossGimmickRules.P014_CHARGE_DURATION_SEC))
	local walk = BossGimmickRules.PLAYER_BASE_WALK_SPEED
	local farthest = 0
	local count = 0
	local sumX = 0
	local sumZ = 0
	if type(players) == "table" then
		for _, player in players do
			if type(player) == "table" and isFiniteNumber(player.x) and isFiniteNumber(player.z) then
				count += 1
				sumX += player.x
				sumZ += player.z
				local walkDist = math.max(0, dist(player.x, player.z, nextDome.x, nextDome.z) - nextDome.radius)
				if walkDist > farthest then
					farthest = walkDist
				end
			end
		end
	end
	local reachable = farthest <= math.max(0, charge - 0.30) * walk
	if not reachable and count > 0 then
		local cx = sumX / count
		local cz = sumZ / count
		nextDome.x = (nextDome.x + cx) * 0.5
		nextDome.z = (nextDome.z + cz) * 0.5
		farthest = 0
		for _, player in players :: { { x: number, z: number } } do
			if type(player) == "table" and isFiniteNumber(player.x) and isFiniteNumber(player.z) then
				local walkDist = math.max(0, dist(player.x, player.z, nextDome.x, nextDome.z) - nextDome.radius)
				if walkDist > farthest then
					farthest = walkDist
				end
			end
		end
		reachable = farthest <= math.max(0, charge - 0.30) * walk
	end
	if not reachable then
		charge = math.max(charge, farthest / walk + 0.45)
		reachable = true
	end
	local cx = finiteOr(centerX, 0)
	local cz = finiteOr(centerZ, 0)
	local maxDist = math.max(8, 75 - nextDome.radius - 6)
	local dx = nextDome.x - cx
	local dz = nextDome.z - cz
	local distSq = dx * dx + dz * dz
	if distSq > maxDist * maxDist and distSq > 1e-12 then
		local distFromCenter = math.sqrt(distSq)
		nextDome.x = cx + (dx / distFromCenter) * maxDist
		nextDome.z = cz + (dz / distFromCenter) * maxDist
	end
	return nextDome, charge, reachable
end

function BossGimmickRules.createSafeDome(
	bossX: number,
	bossZ: number,
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	expiresAt: number
): SafeDomeState
	local originX = finiteOr(bossX, 0)
	local originZ = finiteOr(bossZ, 0)
	local cx = finiteOr(centerX, 0)
	local cz = finiteOr(centerZ, 0)
	local radius = finiteOr(arenaRadius, 75)
	local midX = (originX + cx) * 0.5
	local midZ = (originZ + cz) * 0.5
	local toCenterX = cx - originX
	local toCenterZ = cz - originZ
	local latX, latZ = normalize2(-toCenterZ, toCenterX)
	if latX == 0 and latZ == 0 then
		latX, latZ = 1, 0
	end
	local x = midX + latX * BossGimmickRules.P014_DOME_LATERAL_OFFSET
	local z = midZ + latZ * BossGimmickRules.P014_DOME_LATERAL_OFFSET
	local maxDist = math.max(8, radius - BossGimmickRules.P014_DOME_RADIUS - 6)
	local dx = x - cx
	local dz = z - cz
	local distSq = dx * dx + dz * dz
	if distSq > maxDist * maxDist and distSq > 1e-12 then
		local distFromCenter = math.sqrt(distSq)
		x = cx + (dx / distFromCenter) * maxDist
		z = cz + (dz / distFromCenter) * maxDist
	end
	return {
		x = x,
		z = z,
		radius = BossGimmickRules.P014_DOME_RADIUS,
		expiresAt = finiteOr(expiresAt, 0),
	}
end

function BossGimmickRules.isInsideSafeDome(dome: SafeDomeState?, px: number, pz: number): boolean
	if dome == nil or type(dome) ~= "table" then
		return false
	end
	if not isFiniteNumber(px) or not isFiniteNumber(pz) then
		return false
	end
	return dist(px, pz, finiteOr(dome.x, 0), finiteOr(dome.z, 0))
		<= finiteOr(dome.radius, BossGimmickRules.P014_DOME_RADIUS)
end

export type BrazierState = {
	brazierId: number,
	x: number,
	z: number,
	radius: number,
	lit: boolean,
}

export type FrostbiteStepResult = {
	nextChillByUser: { [number]: number },
	frozenUserIds: { number },
}

export type CrossBoomerangState = {
	boomId: number,
	targetUserId: number,
	x: number,
	z: number,
	damage: number,
	expiresAt: number,
	destroyed: boolean,
	launchTime: number?,
	bodyCollisionMode: boolean?,
}

export type CrossBoomerangStepResult = {
	nextBoomerangs: { CrossBoomerangState },
	hitEvents: { { userId: number, damage: number } },
	shatteredByCrossOrBoss: boolean,
	frostPauseSec: number,
	weakenDurationSec: number,
}

export type MovingSafeRingState = {
	centerX: number,
	centerZ: number,
	orbitRadius: number,
	ringRadius: number,
	startAngleRad: number,
	angularSpeedRad: number,
	startServerTime: number,
	expiresAt: number,
}

export type CloneReadyPose = {
	pitchRad: number,
	rollRad: number,
	bobY: number,
}

local P022_ORBIT_MIN = 22.0
local P022_ORBIT_MAX = 42.0
local P031_SPAWN_OFFSET = 10.0
local P031_HIT_RADIUS = 3.5
local P061_ORBIT_MIN = 16.0
local P061_ORBIT_MAX = 26.0

local function copyBrazier(brazier: BrazierState): BrazierState
	return {
		brazierId = brazier.brazierId,
		x = brazier.x,
		z = brazier.z,
		radius = brazier.radius,
		lit = brazier.lit,
	}
end

local function copyCrossBoomerang(boom: CrossBoomerangState): CrossBoomerangState
	return {
		boomId = boom.boomId,
		targetUserId = boom.targetUserId,
		x = boom.x,
		z = boom.z,
		damage = boom.damage,
		expiresAt = boom.expiresAt,
		destroyed = boom.destroyed,
		launchTime = boom.launchTime,
		bodyCollisionMode = boom.bodyCollisionMode,
	}
end

function BossGimmickRules.createBraziers(
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	baseAngleRad: number
): { BrazierState }
	local cx = finiteOr(centerX, 0)
	local cz = finiteOr(centerZ, 0)
	local radius = finiteOr(arenaRadius, 75)
	local baseAngle = finiteOr(baseAngleRad, 0)
	local orbitR = math.clamp(radius * 0.50, P022_ORBIT_MIN, P022_ORBIT_MAX)
	local braziers: { BrazierState } = {}
	local count = BossGimmickRules.P022_BRAZIER_COUNT
	for index = 1, count do
		local angle = baseAngle + (index - 1) * (TWO_PI / count)
		table.insert(braziers, {
			brazierId = index,
			x = cx + math.cos(angle) * orbitR,
			z = cz + math.sin(angle) * orbitR,
			radius = BossGimmickRules.P022_WARMTH_RADIUS,
			lit = true,
		})
	end
	return braziers
end

function BossGimmickRules.stepFrostbite(
	chillByUser: { [number]: number },
	braziers: { BrazierState },
	players: { { userId: number, x: number, z: number, alive: boolean? } },
	dt: number,
	now: number,
	frostPauseUntil: number?
): FrostbiteStepResult
	local nextChillByUser: { [number]: number } = {}
	if type(chillByUser) == "table" then
		for userId, chill in chillByUser do
			if isFiniteNumber(userId) then
				nextChillByUser[userId] = math.max(0, finiteOr(chill, 0))
			end
		end
	end
	local frozenUserIds: { number } = {}
	local elapsed = if isFiniteNumber(dt) and (dt :: number) > 0 then dt :: number else 0
	local clock = finiteOr(now, 0)
	local pauseUntil = if frostPauseUntil ~= nil and isFiniteNumber(frostPauseUntil)
		then frostPauseUntil :: number
		else nil
	local litBraziers: { BrazierState } = {}
	if type(braziers) == "table" then
		for _, brazier in braziers do
			if
				type(brazier) == "table"
				and brazier.lit == true
				and isFiniteNumber(brazier.x)
				and isFiniteNumber(brazier.z)
			then
				table.insert(litBraziers, copyBrazier(brazier))
			end
		end
	end
	if type(players) ~= "table" then
		return {
			nextChillByUser = nextChillByUser,
			frozenUserIds = frozenUserIds,
		}
	end
	for _, player in players do
		if type(player) == "table" and isFiniteNumber(player.userId) and player.alive ~= false then
			local userId = player.userId
			local px = finiteOr(player.x, 0)
			local pz = finiteOr(player.z, 0)
			local chill = nextChillByUser[userId] or 0
			local insideWarmth = false
			for _, brazier in litBraziers do
				local warmthR = math.max(0, finiteOr(brazier.radius, BossGimmickRules.P022_WARMTH_RADIUS))
				if dist(px, pz, brazier.x, brazier.z) <= warmthR then
					insideWarmth = true
					break
				end
			end
			if insideWarmth then
				chill = math.max(0, chill - BossGimmickRules.P022_WARM_RATE_PER_SEC * elapsed)
			elseif pauseUntil == nil or clock >= pauseUntil then
				chill += BossGimmickRules.P022_CHILL_RATE_PER_SEC * elapsed
			end
			if chill >= BossGimmickRules.P022_FREEZE_THRESHOLD then
				table.insert(frozenUserIds, userId)
				chill = 0
			end
			nextChillByUser[userId] = chill
		end
	end
	return {
		nextChillByUser = nextChillByUser,
		frozenUserIds = frozenUserIds,
	}
end

function BossGimmickRules.canExtinguishBrazier(braziers: { BrazierState }): boolean
	local litCount = 0
	if type(braziers) ~= "table" then
		return false
	end
	for _, brazier in braziers do
		if type(brazier) == "table" and brazier.lit == true then
			litCount += 1
		end
	end
	return litCount > 1
end

function BossGimmickRules.createCrossBoomerangs(
	startId: number,
	targetUserIds: { number },
	bossX: number,
	bossZ: number,
	baseAngleRad: number,
	damage: number,
	expiresAt: number,
	launchTime: number?
): { CrossBoomerangState }
	local ids: { number } = {}
	if type(targetUserIds) == "table" then
		for _, userId in targetUserIds do
			if isFiniteNumber(userId) then
				table.insert(ids, userId)
			end
		end
	end
	local originX = finiteOr(bossX, 0)
	local originZ = finiteOr(bossZ, 0)
	local angle = finiteOr(baseAngleRad, 0)
	local dirX = math.cos(angle)
	local dirZ = math.sin(angle)
	local leftX = -dirZ
	local leftZ = dirX
	local dmg = math.max(0, finiteOr(damage, 0))
	local expire = finiteOr(expiresAt, 0)
	local launchedAt = if launchTime ~= nil and isFiniteNumber(launchTime)
		then launchTime :: number
		else expire - BossGimmickRules.P031_DURATION_SEC
	local maxExpire = launchedAt + BossGimmickRules.P031_MAX_DURATION_SEC
	if expire > maxExpire then
		expire = maxExpire
	end
	local firstId = finiteOr(startId, 1)
	local booms: { CrossBoomerangState } = {}
	if #ids >= 2 then
		table.insert(booms, {
			boomId = firstId,
			targetUserId = ids[1],
			x = originX + leftX * P031_SPAWN_OFFSET,
			z = originZ + leftZ * P031_SPAWN_OFFSET,
			damage = dmg,
			expiresAt = expire,
			destroyed = false,
			launchTime = launchedAt,
			bodyCollisionMode = false,
		})
		table.insert(booms, {
			boomId = firstId + 1,
			targetUserId = ids[2],
			x = originX - leftX * P031_SPAWN_OFFSET,
			z = originZ - leftZ * P031_SPAWN_OFFSET,
			damage = dmg,
			expiresAt = expire,
			destroyed = false,
			launchTime = launchedAt,
			bodyCollisionMode = false,
		})
		return booms
	end
	table.insert(booms, {
		boomId = firstId,
		targetUserId = ids[1] or 0,
		x = originX + dirX * P031_SPAWN_OFFSET,
		z = originZ + dirZ * P031_SPAWN_OFFSET,
		damage = dmg,
		expiresAt = expire,
		destroyed = false,
		launchTime = launchedAt,
		bodyCollisionMode = true,
	})
	return booms
end

function BossGimmickRules.stepCrossBoomerangs(
	boomerangs: { CrossBoomerangState },
	bossX: number,
	bossZ: number,
	soloMode: boolean,
	players: { { userId: number, x: number, z: number, alive: boolean? } },
	dt: number,
	now: number
): CrossBoomerangStepResult
	local nextBoomerangs: { CrossBoomerangState } = {}
	local hitEvents: { { userId: number, damage: number } } = {}
	local shatteredByCrossOrBoss = false
	local frostPauseSec = 0
	local weakenDurationSec = 0
	local clock = finiteOr(now, 0)
	local elapsed = if isFiniteNumber(dt) and (dt :: number) > 0 then dt :: number else 0
	local originX = finiteOr(bossX, 0)
	local originZ = finiteOr(bossZ, 0)
	local alivePlayers: { { userId: number, x: number, z: number } } = {}
	local aliveById: { [number]: { userId: number, x: number, z: number } } = {}
	if type(players) == "table" then
		for _, player in players do
			if
				type(player) == "table"
				and isFiniteNumber(player.userId)
				and isFiniteNumber(player.x)
				and isFiniteNumber(player.z)
				and player.alive ~= false
			then
				local copy = {
					userId = player.userId,
					x = player.x,
					z = player.z,
				}
				table.insert(alivePlayers, copy)
				aliveById[player.userId] = copy
			end
		end
	end
	if type(boomerangs) ~= "table" then
		return {
			nextBoomerangs = nextBoomerangs,
			hitEvents = hitEvents,
			shatteredByCrossOrBoss = shatteredByCrossOrBoss,
			frostPauseSec = frostPauseSec,
			weakenDurationSec = weakenDurationSec,
		}
	end
	for _, source in boomerangs do
		if type(source) == "table" then
			local boom = copyCrossBoomerang(source)
			if boom.destroyed ~= true and clock < boom.expiresAt then
				local target = aliveById[boom.targetUserId]
				if target ~= nil and elapsed > 0 then
					local dx = target.x - boom.x
					local dz = target.z - boom.z
					local travel = math.sqrt(dx * dx + dz * dz)
					if travel > 1e-12 then
						local step = math.min(travel, BossGimmickRules.P031_BOOMERANG_SPEED * elapsed)
						boom.x += (dx / travel) * step
						boom.z += (dz / travel) * step
					end
				end
			end
			table.insert(nextBoomerangs, boom)
		end
	end

	local activeIndexes: { number } = {}
	for index, boom in nextBoomerangs do
		if boom.destroyed ~= true and clock < boom.expiresAt then
			table.insert(activeIndexes, index)
		end
	end
	local survivor = if #alivePlayers == 1 then alivePlayers[1] else nil
	local convertToBody = soloMode == true or #activeIndexes <= 1 or #alivePlayers <= 1
	if convertToBody and survivor ~= nil then
		for _, index in activeIndexes do
			local boom = nextBoomerangs[index]
			boom.bodyCollisionMode = true
			boom.targetUserId = survivor.userId
		end
	elseif convertToBody then
		for _, index in activeIndexes do
			nextBoomerangs[index].bodyCollisionMode = true
		end
	end
	if #activeIndexes >= 2 then
		for i = 1, #activeIndexes - 1 do
			local a = nextBoomerangs[activeIndexes[i]]
			if a.destroyed ~= true then
				for j = i + 1, #activeIndexes do
					local b = nextBoomerangs[activeIndexes[j]]
					if
						b.destroyed ~= true
						and dist(a.x, a.z, b.x, b.z) <= BossGimmickRules.P031_PAIR_COLLIDE_RADIUS
					then
						a.destroyed = true
						b.destroyed = true
						shatteredByCrossOrBoss = true
						frostPauseSec = BossGimmickRules.P031_FROST_PAUSE_SEC
						weakenDurationSec = BossGimmickRules.P031_WEAKEN_DURATION_SEC
					end
				end
			end
		end
	end
	for _, boom in nextBoomerangs do
		if boom.destroyed == true or clock >= boom.expiresAt then
			continue
		end
		local launchedAt = if boom.launchTime ~= nil and isFiniteNumber(boom.launchTime)
			then boom.launchTime :: number
			else boom.expiresAt - BossGimmickRules.P031_DURATION_SEC
		local elapsedFlight = clock - launchedAt
		local bodyMode = boom.bodyCollisionMode == true or convertToBody
		if
			bodyMode
			and elapsedFlight >= BossGimmickRules.P031_BODY_COLLIDE_ARM_SEC
			and dist(boom.x, boom.z, originX, originZ) <= BossGimmickRules.P031_BOSS_COLLIDE_RADIUS
		then
			boom.destroyed = true
			shatteredByCrossOrBoss = true
			frostPauseSec = BossGimmickRules.P031_FROST_PAUSE_SEC
			weakenDurationSec = BossGimmickRules.P031_WEAKEN_DURATION_SEC
		end
	end
	for _, boom in nextBoomerangs do
		if boom.destroyed ~= true and clock < boom.expiresAt then
			for _, player in alivePlayers do
				if dist(boom.x, boom.z, player.x, player.z) <= P031_HIT_RADIUS then
					boom.destroyed = true
					table.insert(hitEvents, {
						userId = player.userId,
						damage = boom.damage,
					})
					break
				end
			end
		end
	end
	for _, boom in nextBoomerangs do
		local launchedAt = if boom.launchTime ~= nil and isFiniteNumber(boom.launchTime)
			then boom.launchTime :: number
			else boom.expiresAt - BossGimmickRules.P031_DURATION_SEC
		local hardCap = launchedAt + BossGimmickRules.P031_MAX_DURATION_SEC
		if boom.destroyed ~= true and (clock >= boom.expiresAt or clock >= hardCap) then
			boom.destroyed = true
		end
	end
	return {
		nextBoomerangs = nextBoomerangs,
		hitEvents = hitEvents,
		shatteredByCrossOrBoss = shatteredByCrossOrBoss,
		frostPauseSec = frostPauseSec,
		weakenDurationSec = weakenDurationSec,
	}
end

function BossGimmickRules.computeShrinkSafeRadius(arenaRadius: number, startTime: number, now: number): number
	local radius = finiteOr(arenaRadius, 75)
	local startAt = finiteOr(startTime, 0)
	local clock = finiteOr(now, 0)
	local alpha = math.clamp((clock - startAt) / BossGimmickRules.P025_SHRINK_DURATION_SEC, 0, 1)
	local minSafe = math.min(radius, BossGimmickRules.P025_MIN_SAFE_RADIUS)
	return radius + (minSafe - radius) * alpha
end

function BossGimmickRules.evaluateFrostShrink(
	arenaRadius: number,
	startTime: number,
	now: number,
	px: number,
	pz: number,
	centerX: number,
	centerZ: number
): (boolean, number)
	local safeRadius = BossGimmickRules.computeShrinkSafeRadius(arenaRadius, startTime, now)
	if not isFiniteNumber(px) or not isFiniteNumber(pz) then
		return false, safeRadius
	end
	return dist(px, pz, finiteOr(centerX, 0), finiteOr(centerZ, 0)) > safeRadius, safeRadius
end

function BossGimmickRules.createMovingSafeRing(
	centerX: number,
	centerZ: number,
	arenaRadius: number,
	startAngleRad: number,
	startServerTime: number,
	durationSec: number
): MovingSafeRingState
	local radius = finiteOr(arenaRadius, 75)
	local orbitRadius = math.clamp(radius * 0.36, P061_ORBIT_MIN, P061_ORBIT_MAX)
	local startAt = finiteOr(startServerTime, 0)
	local duration = math.max(1, finiteOr(durationSec, 1))
	return {
		centerX = finiteOr(centerX, 0),
		centerZ = finiteOr(centerZ, 0),
		orbitRadius = orbitRadius,
		ringRadius = BossGimmickRules.P061_SAFE_RING_RADIUS,
		startAngleRad = finiteOr(startAngleRad, 0),
		angularSpeedRad = BossGimmickRules.P061_SAFE_RING_SPEED / orbitRadius,
		startServerTime = startAt,
		expiresAt = startAt + duration,
	}
end

function BossGimmickRules.sampleMovingSafeRing(ring: MovingSafeRingState, now: number): (number, number)
	local elapsed = math.max(0, finiteOr(now, 0) - finiteOr(ring.startServerTime, 0))
	local angle = finiteOr(ring.startAngleRad, 0) + finiteOr(ring.angularSpeedRad, 0) * elapsed
	local orbit = finiteOr(ring.orbitRadius, 0)
	return finiteOr(ring.centerX, 0) + math.cos(angle) * orbit, finiteOr(ring.centerZ, 0) + math.sin(angle) * orbit
end

function BossGimmickRules.isInsideMovingSafeRing(
	ring: MovingSafeRingState?,
	px: number,
	pz: number,
	now: number
): boolean
	if ring == nil or type(ring) ~= "table" then
		return false
	end
	if not isFiniteNumber(px) or not isFiniteNumber(pz) then
		return false
	end
	local rx, rz = BossGimmickRules.sampleMovingSafeRing(ring, now)
	return dist(px, pz, rx, rz) <= finiteOr(ring.ringRadius, BossGimmickRules.P061_SAFE_RING_RADIUS)
end

function BossGimmickRules.filterEligibleSnipeTargets(
	candidates: { { userId: number, distance: number, alive: boolean? } },
	prisons: { StonePrisonState }?,
	now: number
): { { userId: number, distance: number, alive: boolean? } }
	local eligible: { { userId: number, distance: number, alive: boolean? } } = {}
	if type(candidates) ~= "table" then
		return eligible
	end
	for _, candidate in candidates do
		if
			type(candidate) == "table"
			and isFiniteNumber(candidate.userId)
			and candidate.alive ~= false
			and not BossGimmickRules.isPlayerTrappedInPrison(prisons, candidate.userId, now)
		then
			table.insert(eligible, {
				userId = candidate.userId,
				distance = finiteOr(candidate.distance, 0),
				alive = candidate.alive,
			})
		end
	end
	return eligible
end

local function containsIgnoreCase(haystack: string, needle: string): boolean
	return string.find(string.lower(haystack), string.lower(needle), 1, true) ~= nil
end

function BossGimmickRules.resolveSpearHitWeight(weaponType: string?, moveKey: string?): number
	local base = 1
	if weaponType == "Staff" or weaponType == "Hammer" or weaponType == "Greatsword" then
		base = 2
	end
	local weight = base
	if type(moveKey) == "string" then
		if
			containsIgnoreCase(moveKey, "Charge3")
			or containsIgnoreCase(moveKey, "Overdrive")
			or containsIgnoreCase(moveKey, "Special")
		then
			weight = math.max(base + 2, 3)
		elseif
			containsIgnoreCase(moveKey, "Charge2")
			or containsIgnoreCase(moveKey, "Heavy")
			or containsIgnoreCase(moveKey, "Finisher")
		then
			weight = base + 1
		elseif containsIgnoreCase(moveKey, "Charge1") then
			weight = math.max(base, 2)
		end
	end
	return math.clamp(math.floor(weight), 1, 4)
end

function BossGimmickRules.computePrisonWallHitScore(moveSlot: string?): number
	if type(moveSlot) ~= "string" or moveSlot == "" then
		return 1
	end
	if
		containsIgnoreCase(moveSlot, "Charge3")
		or containsIgnoreCase(moveSlot, "Overdrive")
		or containsIgnoreCase(moveSlot, "Special")
	then
		return 4
	end
	if containsIgnoreCase(moveSlot, "Charge2") or containsIgnoreCase(moveSlot, "Heavy") then
		return 3
	end
	if
		containsIgnoreCase(moveSlot, "Charge1")
		or containsIgnoreCase(moveSlot, "Skill")
		or containsIgnoreCase(moveSlot, "Finisher")
	then
		return 2
	end
	return 1
end

function BossGimmickRules.isTargetInAttackArc(
	attackerX: number,
	attackerZ: number,
	lookDirX: number,
	lookDirZ: number,
	targetX: number,
	targetZ: number,
	range: number,
	halfAngleDeg: number?
): boolean
	if
		not isFiniteNumber(attackerX)
		or not isFiniteNumber(attackerZ)
		or not isFiniteNumber(lookDirX)
		or not isFiniteNumber(lookDirZ)
		or not isFiniteNumber(targetX)
		or not isFiniteNumber(targetZ)
		or not isFiniteNumber(range)
		or range <= 0
	then
		return false
	end
	local dx = targetX - attackerX
	local dz = targetZ - attackerZ
	local d = math.sqrt(dx * dx + dz * dz)
	if d > range then
		return false
	end
	if d <= BossGimmickRules.MELEE_GIMMICK_CLOSE_RADIUS then
		return true
	end
	local lookLen = math.sqrt(lookDirX * lookDirX + lookDirZ * lookDirZ)
	if lookLen <= 1e-6 then
		return false
	end
	local cosAngle = (dx / d) * (lookDirX / lookLen) + (dz / d) * (lookDirZ / lookLen)
	local halfDeg = math.clamp(finiteOr(halfAngleDeg, BossGimmickRules.MELEE_GIMMICK_HALF_ANGLE_DEG), 5, 180)
	return cosAngle >= math.cos(math.rad(halfDeg)) - 1e-6
end

function BossGimmickRules.grantChainKnockbackGrace(tether: ChainTetherState, now: number): ChainTetherState
	local nextTether = copyChainTether(tether)
	nextTether.knockbackGraceUntil = finiteOr(now, 0) + BossGimmickRules.P028_KNOCKBACK_GRACE_SEC
	return nextTether
end

export type PoisonPoolRef = {
	hazardId: number,
	x: number,
	z: number,
	radius: number,
	spawnedAt: number,
}

function BossGimmickRules.selectPoisonPoolsToEvict(
	pools: { PoisonPoolRef },
	incoming: { x: number, z: number, radius: number }?,
	arenaCenterX: number,
	arenaCenterZ: number,
	spawnX: number,
	spawnZ: number,
	cap: number?
): { number }
	local limit = math.max(1, math.floor(finiteOr(cap, BossGimmickRules.P042_POISON_POOL_CAP)))
	local ordered: { PoisonPoolRef } = {}
	if type(pools) == "table" then
		for _, pool in pools do
			if type(pool) == "table" and isFiniteNumber(pool.hazardId) then
				table.insert(ordered, pool)
			end
		end
	end
	table.sort(ordered, function(a, b)
		if a.spawnedAt == b.spawnedAt then
			return a.hazardId < b.hazardId
		end
		return a.spawnedAt < b.spawnedAt
	end)
	local evict: { number } = {}
	local remaining = #ordered + (if incoming ~= nil then 1 else 0)
	local function blocksCritical(pool: { x: number, z: number, radius: number }): boolean
		local radius = math.max(0, finiteOr(pool.radius, 24))
		return dist(pool.x, pool.z, finiteOr(arenaCenterX, 0), finiteOr(arenaCenterZ, 0)) <= radius
			or dist(pool.x, pool.z, finiteOr(spawnX, 0), finiteOr(spawnZ, 0)) <= radius
	end
	if incoming ~= nil and blocksCritical(incoming) and #ordered > 0 then
		table.insert(evict, ordered[1].hazardId)
		table.remove(ordered, 1)
		remaining -= 1
	end
	while remaining > limit and #ordered > 0 do
		table.insert(evict, ordered[1].hazardId)
		table.remove(ordered, 1)
		remaining -= 1
	end
	return evict
end

function BossGimmickRules.shouldPlayBossCue(
	played: { [string]: boolean },
	castId: number,
	stageId: number,
	cueKey: string
): boolean
	if type(played) ~= "table" or type(cueKey) ~= "string" or cueKey == "" then
		return false
	end
	local key = tostring(castId) .. ":" .. tostring(stageId) .. ":" .. cueKey
	if played[key] == true then
		return false
	end
	played[key] = true
	return true
end

function BossGimmickRules.computeCloneReadyPose(elapsedSec: number): CloneReadyPose
	local t = math.max(0, finiteOr(elapsedSec, 0))
	return {
		pitchRad = -0.28 + math.sin(t * 7.5) * 0.05,
		rollRad = math.sin(t * 6.5) * 0.14,
		bobY = math.abs(math.sin(t * 6.5)) * 0.35,
	}
end

return BossGimmickRules
