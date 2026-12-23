--!strict
-- Pure Phase 4A gimmick state machines: P030 pizza groggy break and P051 cleanse flowers.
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

return BossGimmickRules
