--!strict
-- Pure Phase 4A/4B gimmick state machines: P030 pizza groggy break, P051 cleanse flowers,
-- P056 cover-rock shadows, and P058 tracking dumbbells.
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
BossGimmickRules.P056_GROGGY_HP_THRESHOLD = 0.50
BossGimmickRules.P056_GROGGY_DURATION_SEC = 3.0
BossGimmickRules.P058_DUMBBELL_SPEED = 11.5
BossGimmickRules.P058_DUMBBELL_RADIUS = 4.5
BossGimmickRules.P058_DUMBBELL_DURATION_SEC = 8.0
BossGimmickRules.P058_PILLAR_RADIUS = 5.5
BossGimmickRules.P058_PILLAR_OFFSET = 34.0
BossGimmickRules.P058_WEAKEN_DURATION_SEC = 5.0
BossGimmickRules.P058_WEAKEN_DAMAGE_MULT = 1.20
BossGimmickRules.P055_WEAKENED_SPIN_DELAY_SEC = 1.80
BossGimmickRules.PLAYER_WALK_SPEED = 16.0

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
}

export type DumbbellStepResult = {
	nextDumbbells: { TrackingDumbbellState },
	hitEvents: { { userId: number, orbId: number, damage: number } },
	pillarCollisions: { { orbId: number, pillarId: number, x: number, z: number } },
	weakenDurationSec: number,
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
	now: number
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
	}
end

function BossGimmickRules.resolveBossWeakenMult(weakenUntil: number?, now: number): number
	if weakenUntil ~= nil and isFiniteNumber(weakenUntil) and isFiniteNumber(now) and now < weakenUntil then
		return BossGimmickRules.P058_WEAKEN_DAMAGE_MULT
	end
	return 1.0
end

return BossGimmickRules
