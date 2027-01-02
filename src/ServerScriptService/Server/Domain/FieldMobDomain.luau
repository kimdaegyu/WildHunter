--!strict
-- Pure B1F–B15F field swarm: spawn, field pursuit, spatial-hash separation, windup attacks, projectiles, cleave, and drops.
-- Inputs are never mutated. Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local gameRoot = if script then script.Parent.Parent.Parent.Parent :: any else nil
local rulesFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Rules else nil
local configFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Config else nil
local utilFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Util else nil

local DungeonLayoutRules = if rulesFolder
	then require(rulesFolder.DungeonLayoutRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = if rulesFolder
	then require(rulesFolder.LegoTerrainRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local FieldRouteRules = if rulesFolder
	then require(rulesFolder.FieldRouteRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/FieldRouteRules")
local FieldFormationRules = if rulesFolder
	then require(rulesFolder.FieldFormationRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/FieldFormationRules")
local FieldBudgetRules = if rulesFolder
	then require(rulesFolder.FieldBudgetRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/FieldBudgetRules")
local BigNumberRules = if rulesFolder
	then require(rulesFolder.BigNumberRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BigNumberRules")
local TargetSelectionRules = if rulesFolder
	then require(rulesFolder.TargetSelectionRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/TargetSelectionRules")
local MobCollisionRules = if rulesFolder
	then require(rulesFolder.MobCollisionRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/MobCollisionRules")
local DungeonTableLoader = if configFolder
	then require(configFolder.DungeonTableLoader)
	else loadModule("../../../ReplicatedStorage/Shared/Config/DungeonTableLoader")
local MobMotionCodec = if utilFolder
	then require(utilFolder.MobMotionCodec)
	else loadModule("../../../ReplicatedStorage/Shared/Util/MobMotionCodec")

local FieldMobDomain = {}

export type FieldMobState = {
	mobId: number,
	monsterId: number,
	homeX: number,
	homeZ: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hp: number,
	maxHp: number,
	baseMaxHp: number,
	alive: boolean,
	respawnAt: number?,
	targetUserId: number?,
	attackCooldownEnd: number,
	state: MobMotionCodec.MobVisualState,
	attackSeq: number,
	attackHitAt: number?,
	attackEndAt: number?,
	attackHitResolved: boolean,
	attackDirX: number,
	attackDirZ: number,
	deadAt: number?,
	isElite: boolean,
	routeWaypointX: number?,
	routeWaypointZ: number?,
	routeBestDist: number?,
	routeStuckSec: number?,
	routeOffset: number?,
	routeHopSkip: number?,
	routeStage: number?,
	routeStaging: boolean?,
	routeIntentX: number?,
	routeIntentZ: number?,
	chargeMoved: number?,
	engageWaitAt: number?,
}

export type PackLifecycle = "Pending" | "Active" | "Sleeping" | "Cleared"

export type MobPackState = {
	packId: number,
	lane: DungeonTableLoader.PackLane,
	anchorX: number,
	anchorZ: number,
	triggerRadius: number,
	sleepRadius: number,
	spawns: { DungeonTableLoader.MobSpawnEntry },
	lifecycle: PackLifecycle,
	mobIds: { number },
	waitSince: number?,
}

export type MobProjectileState = {
	projectileId: number,
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	vx: number,
	vz: number,
	radius: number,
	damage: number,
	traveled: number,
	maxDistSq: number,
	lastStepAt: number,
	lob: boolean?,
	expiresAt: number,
}

export type FloorMobSwarmState = {
	floor: number,
	hpMultiplier: number,
	mobs: { FieldMobState },
	projectiles: { MobProjectileState },
	previousHunters: { [number]: { x: number, z: number } }?,
	nextProjectileId: number,
	packs: { MobPackState },
	nextMobId: number,
	routeGraph: FieldRouteRules.Graph?,
	routeMap: LegoTerrainRules.DungeonWalkableMap?,
	routeFloor: number?,
}

export type FieldPlayerInput = {
	userId: number,
	x: number,
	z: number,
	alive: boolean,
}

export type CleaveCommand = {
	userId: number,
	attackerX: number,
	attackerZ: number,
	dirX: number,
	dirZ: number,
	range: number,
	halfAngleDeg: number,
	damage: number,
	eliteDamageMult: number?,
	maxTargets: number?,
}

export type ItemDrop = {
	itemId: number,
	count: number,
}

export type MonsterDropResult = {
	droppedEggIds: { number },
	droppedItems: { ItemDrop },
}

export type MobHitEntry = {
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	appliedDamage: number,
	hpLost: number, -- actual HP removed this hit; overkill past remaining HP is ignored
	killed: boolean,
	isElite: boolean,
}

export type CleaveOutcome = {
	nextSwarm: FloorMobSwarmState,
	hits: { MobHitEntry },
	killedCount: number,
	totalHpLost: number, -- sum of hits[].hpLost
	totalHunterExp: number,
	totalGoldDrop: number,
	droppedEggIds: { number },
	droppedItems: { ItemDrop },
}

export type MobAttackEvent = {
	mobId: number,
	monsterId: number,
	targetUserId: number,
	damage: number,
}

export type MobProjectileEvent = {
	aimDistance: number?,
	kind: "Spawn" | "Hit" | "Expire",
	vx: number?,
	vz: number?,
	maxRange: number?,
	natural: boolean?,
	projectileId: number,
	mobId: number,
	monsterId: number,
	x: number,
	y: number,
	z: number,
	targetUserId: number?,
}

FieldMobDomain.MAX_ACTIVE_PROJECTILES = 128
FieldMobDomain.PACK_TARGET_SIZE = 6
FieldMobDomain.PACK_RADIUS_STUDS = 12
FieldMobDomain.PACK_AGGRO_RADIUS_STUDS = 24

local AGGRO_RADIUS = 55
local MOB_MOVE_SPEED = 11
local SEPARATION_RADIUS = 4.5
local DEFAULT_MAX_TARGETS = 8
local ARENA_EXCLUSION_PADDING = 10
local DECK_WALL_PADDING = 10
local ENTRANCE_CLEARANCE = 18
local SAFE_FOLLOW_DISTANCE = 6
local HOME_IDLE_DISTANCE = 1.5
local POINT_BLANK_STUDS = 2.2
local PROJECTILE_HIT_PAD = 1.5
local DEAD_PRUNE_AFTER_SEC = 0.65
local PACK_LATERAL_STUDS = 14
local DEFAULT_PACK_TRIGGER_STUDS = 95
local DEFAULT_PACK_SLEEP_STUDS = 165
local TARGET_PROFILE: TargetSelectionRules.TargetWeightProfile = {
	baseWeight = 10,
	threatWeight = 0,
	distWeight = 2,
	maxRange = AGGRO_RADIUS,
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number?, fallback: number): number
	if value == nil or not isFinite(value) then
		return fallback
	end
	return value
end

local function copyMob(mob: FieldMobState): FieldMobState
	local attackSeq = 0
	if isFinite(mob.attackSeq) then
		attackSeq = math.floor(mob.attackSeq) % 256
		if attackSeq < 0 then
			attackSeq += 256
		end
	end
	return {
		mobId = mob.mobId,
		monsterId = mob.monsterId,
		homeX = mob.homeX,
		homeZ = mob.homeZ,
		x = mob.x,
		y = mob.y,
		z = mob.z,
		yawRad = mob.yawRad,
		hp = mob.hp,
		maxHp = mob.maxHp,
		baseMaxHp = mob.baseMaxHp,
		alive = mob.alive,
		respawnAt = mob.respawnAt,
		targetUserId = mob.targetUserId,
		attackCooldownEnd = mob.attackCooldownEnd,
		state = mob.state,
		attackSeq = attackSeq,
		attackHitAt = mob.attackHitAt,
		attackEndAt = mob.attackEndAt,
		attackHitResolved = mob.attackHitResolved == true,
		attackDirX = finiteOr(mob.attackDirX, 0),
		attackDirZ = finiteOr(mob.attackDirZ, 1),
		deadAt = mob.deadAt,
		isElite = mob.isElite == true,
		routeWaypointX = mob.routeWaypointX,
		routeWaypointZ = mob.routeWaypointZ,
		routeBestDist = mob.routeBestDist,
		routeStuckSec = mob.routeStuckSec,
		routeOffset = mob.routeOffset,
		routeHopSkip = mob.routeHopSkip,
		routeStage = mob.routeStage,
		routeStaging = mob.routeStaging,
		routeIntentX = mob.routeIntentX,
		routeIntentZ = mob.routeIntentZ,
		chargeMoved = mob.chargeMoved,
		engageWaitAt = mob.engageWaitAt,
	}
end

local function clearRouteProgress(mob: FieldMobState)
	mob.routeWaypointX = nil
	mob.routeWaypointZ = nil
	mob.routeBestDist = nil
	mob.routeStuckSec = nil
	mob.routeOffset = nil
	mob.routeHopSkip = nil
	mob.routeStage = nil
	mob.routeStaging = nil
	mob.routeIntentX = nil
	mob.routeIntentZ = nil
end

local function copyPack(pack: MobPackState): MobPackState
	local spawns: { DungeonTableLoader.MobSpawnEntry } = {}
	for _, entry in pack.spawns do
		table.insert(spawns, {
			monsterId = entry.monsterId,
			count = entry.count,
		})
	end
	local mobIds: { number } = {}
	for _, mobId in pack.mobIds do
		table.insert(mobIds, mobId)
	end
	return {
		packId = pack.packId,
		lane = pack.lane,
		anchorX = pack.anchorX,
		anchorZ = pack.anchorZ,
		triggerRadius = pack.triggerRadius,
		sleepRadius = pack.sleepRadius,
		spawns = spawns,
		lifecycle = pack.lifecycle,
		mobIds = mobIds,
		waitSince = pack.waitSince,
	}
end

local function copyProjectile(proj: MobProjectileState): MobProjectileState
	return {
		projectileId = proj.projectileId,
		mobId = proj.mobId,
		monsterId = proj.monsterId,
		x = proj.x,
		y = proj.y,
		z = proj.z,
		vx = proj.vx,
		vz = proj.vz,
		radius = proj.radius,
		damage = proj.damage,
		traveled = proj.traveled,
		maxDistSq = proj.maxDistSq,
		lastStepAt = proj.lastStepAt,
		lob = proj.lob,
		expiresAt = proj.expiresAt,
	}
end

local function copySwarm(swarm: FloorMobSwarmState): FloorMobSwarmState
	local mobs: { FieldMobState } = {}
	for _, mob in swarm.mobs do
		table.insert(mobs, copyMob(mob))
	end
	local projectiles: { MobProjectileState } = {}
	if swarm.projectiles ~= nil then
		for _, proj in swarm.projectiles do
			table.insert(projectiles, copyProjectile(proj))
		end
	end
	local nextProjectileId = 1
	if isFinite(swarm.nextProjectileId) and swarm.nextProjectileId >= 1 then
		nextProjectileId = math.floor(swarm.nextProjectileId)
	end
	local packs: { MobPackState } = {}
	if swarm.packs ~= nil then
		for _, pack in swarm.packs do
			table.insert(packs, copyPack(pack))
		end
	end
	local nextMobId = 1
	if isFinite(swarm.nextMobId) and swarm.nextMobId >= 1 then
		nextMobId = math.floor(swarm.nextMobId)
	else
		local maxId = 0
		for _, mob in mobs do
			if mob.mobId > maxId then
				maxId = mob.mobId
			end
		end
		nextMobId = maxId + 1
	end
	return {
		floor = swarm.floor,
		hpMultiplier = swarm.hpMultiplier,
		mobs = mobs,
		projectiles = projectiles,
		previousHunters = swarm.previousHunters,
		nextProjectileId = nextProjectileId,
		packs = packs,
		nextMobId = nextMobId,
		routeGraph = swarm.routeGraph,
		routeMap = swarm.routeMap,
		routeFloor = swarm.routeFloor,
	}
end

local function emptyCleave(swarm: FloorMobSwarmState): CleaveOutcome
	return {
		nextSwarm = copySwarm(swarm),
		hits = {},
		killedCount = 0,
		totalHpLost = 0,
		totalHunterExp = 0,
		totalGoldDrop = 0,
		droppedEggIds = {},
		droppedItems = {},
	}
end

local function distanceSquared(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function faceToward(mob: FieldMobState, targetX: number, targetZ: number)
	local dx = targetX - mob.x
	local dz = targetZ - mob.z
	if dx * dx + dz * dz > 1e-8 then
		mob.yawRad = math.atan2(dx, dz)
	end
end

local function storeAttackDir(mob: FieldMobState, targetX: number, targetZ: number)
	local dx = targetX - mob.x
	local dz = targetZ - mob.z
	local distSq = dx * dx + dz * dz
	if distSq > 1e-8 then
		local dist = math.sqrt(distSq)
		mob.attackDirX = dx / dist
		mob.attackDirZ = dz / dist
		mob.yawRad = math.atan2(dx, dz)
	end
end

local function moveToward(mob: FieldMobState, targetX: number, targetZ: number, dt: number, speed: number): number
	local dx = targetX - mob.x
	local dz = targetZ - mob.z
	local distSq = dx * dx + dz * dz
	if distSq <= 1e-8 then
		return 0
	end
	local dist = math.sqrt(distSq)
	local moveSpeed = if isFinite(speed) and speed > 0 then speed else MOB_MOVE_SPEED
	local travel = math.min(moveSpeed * dt, dist)
	mob.x += dx / dist * travel
	mob.z += dz / dist * travel
	mob.yawRad = math.atan2(dx, dz)
	local remainX = targetX - mob.x
	local remainZ = targetZ - mob.z
	return math.sqrt(remainX * remainX + remainZ * remainZ)
end

-- Deck homes that stay off the arena rim and the warp pad. Used as the fallback when the hunt zone is too small.
local function isLegacyHome(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): boolean
	local limit = layout.sizeStuds * 0.5 - DECK_WALL_PADDING
	if not isFinite(x) or not isFinite(z) or not isFinite(limit) then
		return false
	end
	if math.abs(x) > limit or math.abs(z) > limit then
		return false
	end
	local center = layout.bossArenaCenter
	local minDist = layout.bossArenaRadius + ARENA_EXCLUSION_PADDING
	if distanceSquared(x, z, center.x, center.z) < minDist * minDist then
		return false
	end
	local entrance = layout.dungeonEntrance
	if distanceSquared(x, z, entrance.x, entrance.z) < ENTRANCE_CLEARANCE * ENTRANCE_CLEARANCE then
		return false
	end
	return true
end

-- Official homes sit strictly inside the field hunting zone.
local function isValidHome(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): boolean
	if not DungeonLayoutRules.isInFieldHuntZone(x, z, layout) then
		return false
	end
	return isLegacyHome(x, z, layout)
end

local function collectGrid(
	layout: DungeonLayoutRules.FloorLayout,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	needed: number,
	accept: (number, number, DungeonLayoutRules.FloorLayout) -> boolean
): { { x: number, z: number } }
	if needed <= 0 or not isFinite(minX) or not isFinite(maxX) or not isFinite(minZ) or not isFinite(maxZ) then
		return {}
	end
	if minX > maxX or minZ > maxZ then
		return {}
	end
	local spanX = maxX - minX
	local spanZ = maxZ - minZ
	local spacing = 36
	local best: { { x: number, z: number } } = {}
	while spacing >= 4 do
		local slots: { { x: number, z: number } } = {}
		local xSteps = math.floor(spanX / spacing)
		local zSteps = math.floor(spanZ / spacing)
		for iz = 0, zSteps do
			local z = minZ + iz * spacing
			for ix = 0, xSteps do
				local x = minX + ix * spacing
				if accept(x, z, layout) then
					table.insert(slots, { x = x, z = z })
				end
			end
		end
		best = slots
		if #slots >= needed then
			return slots
		end
		spacing /= 2
	end
	return best
end

local function packCountFor(needed: number): number
	if needed <= 0 then
		return 0
	end
	return math.max(1, math.floor((needed + 5) / 6))
end

local function packSizes(needed: number, packCount: number): { number }
	local sizes: { number } = {}
	if needed <= 0 or packCount <= 0 then
		return sizes
	end
	local base = math.floor(needed / packCount)
	local extra = needed % packCount
	for index = 1, packCount do
		sizes[index] = base + (if index <= extra then 1 else 0)
	end
	return sizes
end

local function isSafeHome(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): boolean
	return isValidHome(x, z, layout) and not DungeonLayoutRules.isSafeFromFieldMobs(x, z, layout)
end

local function clampToHuntZone(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): (number, number)
	local zone = layout.fieldHuntZone
	local clampedX = x
	local clampedZ = z
	if isFinite(zone.minX) and isFinite(zone.maxX) then
		clampedX = math.clamp(clampedX, zone.minX, zone.maxX)
	end
	if isFinite(zone.minZ) and isFinite(zone.maxZ) then
		clampedZ = math.clamp(clampedZ, zone.minZ, zone.maxZ)
	end
	return clampedX, clampedZ
end

local HOME_SNAP = 0.25
local MIN_HOME_GAP = 4.5
local SPAWN_WALK_MARGIN = 2.5
local MOVE_WALK_MARGIN = 2.0
local f32Scratch = buffer.create(4)
local function snapF32(value: number): number
	buffer.writef32(f32Scratch, 0, value)
	return buffer.readf32(f32Scratch, 0)
end

local function snapHome(value: number): number
	return math.floor(value / HOME_SNAP + 0.5) * HOME_SNAP
end

local function snappedSafeHome(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): { x: number, z: number }?
	local snappedX = snapHome(x)
	local snappedZ = snapHome(z)
	if isSafeHome(snappedX, snappedZ, layout) then
		return { x = snappedX, z = snappedZ }
	end
	if isSafeHome(x, z, layout) then
		return { x = x, z = z }
	end
	return nil
end

local function placePackMob(
	anchorX: number,
	anchorZ: number,
	slot: number,
	packSize: number,
	layout: DungeonLayoutRules.FloorLayout,
	packRadius: number
): { x: number, z: number }
	local radius = 3
	if packSize > 1 then
		local minRadius = MIN_HOME_GAP / (2 * math.sin(math.pi / packSize))
		radius = math.max(minRadius, 6)
		radius = math.min(radius, packRadius)
		radius = math.clamp(radius, 3, FieldMobDomain.PACK_RADIUS_STUDS)
	end
	local baseAngle = (slot - 1) * (2 * math.pi / math.max(packSize, 1))
	for attempt = 0, 15 do
		local angle = baseAngle + attempt * (math.pi / 8)
		local rawX, rawZ =
			clampToHuntZone(anchorX + math.cos(angle) * radius, anchorZ + math.sin(angle) * radius, layout)
		local placed = snappedSafeHome(rawX, rawZ, layout)
		if placed ~= nil then
			return placed
		end
	end
	local fallback = snappedSafeHome(anchorX, anchorZ, layout)
	if fallback ~= nil then
		return fallback
	end
	return { x = snapHome(anchorX), z = snapHome(anchorZ) }
end

local function minAnchorGap(anchors: { { x: number, z: number } }): number
	local gap = math.huge
	for i = 1, #anchors - 1 do
		for j = i + 1, #anchors do
			local dx = anchors[i].x - anchors[j].x
			local dz = anchors[i].z - anchors[j].z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist < gap then
				gap = dist
			end
		end
	end
	return gap
end

local function separateHomes(homes: { { x: number, z: number } }, layout: DungeonLayoutRules.FloorLayout)
	for _pass = 1, 24 do
		local moved = false
		for i = 1, #homes - 1 do
			for j = i + 1, #homes do
				local dx = homes[j].x - homes[i].x
				local dz = homes[j].z - homes[i].z
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist < MIN_HOME_GAP then
					moved = true
					local nx = 1
					local nz = 0
					if dist > 1e-4 then
						nx = dx / dist
						nz = dz / dist
					end
					local push = (MIN_HOME_GAP - dist) * 0.5 + 0.05
					local left = snappedSafeHome(homes[i].x - nx * push, homes[i].z - nz * push, layout)
					local right = snappedSafeHome(homes[j].x + nx * push, homes[j].z + nz * push, layout)
					if left ~= nil then
						homes[i] = left
					end
					if right ~= nil then
						homes[j] = right
					end
				end
			end
		end
		if not moved then
			return
		end
	end
end

local function collectHomes(layout: DungeonLayoutRules.FloorLayout, needed: number): { { x: number, z: number } }
	local zone = layout.fieldHuntZone
	local hunt = collectGrid(layout, zone.minX, zone.maxX, zone.minZ, zone.maxZ, needed, isValidHome)
	if #hunt >= needed then
		return hunt
	end
	-- Hunt zone could not fit the pool: fall back to the open deck, still outside every safe zone.
	local limit = layout.sizeStuds * 0.5 - DECK_WALL_PADDING
	if not isFinite(limit) or limit < 0 then
		return hunt
	end
	local fallback = collectGrid(
		layout,
		-limit,
		limit,
		-limit,
		limit,
		needed,
		function(x: number, z: number, homeLayout)
			return isLegacyHome(x, z, homeLayout) and not DungeonLayoutRules.isSafeFromFieldMobs(x, z, homeLayout)
		end
	)
	if #fallback >= needed or #fallback > #hunt then
		return fallback
	end
	return hunt
end

local function collectPackHomes(layout: DungeonLayoutRules.FloorLayout, needed: number): { { x: number, z: number } }
	if needed <= 0 then
		return {}
	end
	local packCount = packCountFor(needed)
	local zone = layout.fieldHuntZone
	local inset = FieldMobDomain.PACK_RADIUS_STUDS
	local minX = zone.minX + inset
	local maxX = zone.maxX - inset
	local minZ = zone.minZ + inset
	local maxZ = zone.maxZ - inset
	if minX > maxX then
		minX = zone.minX
		maxX = zone.maxX
	end
	if minZ > maxZ then
		minZ = zone.minZ
		maxZ = zone.maxZ
	end
	local anchors = collectGrid(layout, minX, maxX, minZ, maxZ, packCount, isSafeHome)
	if #anchors < packCount then
		local fallback = collectHomes(layout, packCount)
		if #fallback > #anchors then
			anchors = fallback
		end
	end
	if #anchors == 0 then
		return collectHomes(layout, needed)
	end
	local packRadius = FieldMobDomain.PACK_RADIUS_STUDS
	local anchorGap = minAnchorGap(anchors)
	if isFinite(anchorGap) and anchorGap < math.huge then
		packRadius = math.min(packRadius, math.max(3, anchorGap * 0.5 - MIN_HOME_GAP * 0.5))
	end
	local homes: { { x: number, z: number } } = {}
	local sizes = packSizes(needed, packCount)
	for packIndex, packSize in sizes do
		local anchor = anchors[((packIndex - 1) % #anchors) + 1]
		for slot = 1, packSize do
			table.insert(homes, placePackMob(anchor.x, anchor.z, slot, packSize, layout, packRadius))
		end
	end
	if #homes < needed then
		local grid = collectHomes(layout, needed)
		for index = #homes + 1, needed do
			table.insert(homes, grid[((index - 1) % math.max(#grid, 1)) + 1] or { x = 0, z = 0 })
		end
	end
	separateHomes(homes, layout)
	return homes
end

local function clampAliveMob(mob: FieldMobState, layout: DungeonLayoutRules.FloorLayout)
	local limit = layout.sizeStuds * 0.5 - DECK_WALL_PADDING
	if not isFinite(limit) then
		return
	end
	if limit < 0 then
		limit = 0
	end
	local x = math.clamp(mob.x, -limit, limit)
	local z = math.clamp(mob.z, -limit, limit)
	local center = layout.bossArenaCenter
	local minDist = layout.bossArenaRadius + ARENA_EXCLUSION_PADDING
	if not isFinite(minDist) or minDist < 0 then
		minDist = 0
	end
	local dx = x - center.x
	local dz = z - center.z
	local distSq = dx * dx + dz * dz
	local minSq = minDist * minDist
	if distSq < minSq then
		if distSq <= 1e-12 then
			dx = 0
			dz = 1
			distSq = 1
		end
		local dist = math.sqrt(distSq)
		x = center.x + (dx / dist) * minDist
		z = center.z + (dz / dist) * minDist
		x = math.clamp(x, -limit, limit)
		z = math.clamp(z, -limit, limit)
		if (x - center.x) * (x - center.x) + (z - center.z) * (z - center.z) < minSq then
			for step = 0, 15 do
				local angle = (step / 16) * math.pi * 2
				local sampleX = math.clamp(center.x + math.cos(angle) * minDist, -limit, limit)
				local sampleZ = math.clamp(center.z + math.sin(angle) * minDist, -limit, limit)
				local sampleDx = sampleX - center.x
				local sampleDz = sampleZ - center.z
				if sampleDx * sampleDx + sampleDz * sampleDz >= minSq - 1e-4 then
					x = sampleX
					z = sampleZ
					break
				end
			end
		end
	end
	mob.x = x
	mob.z = z
end

local function separateAlive(mobs: { FieldMobState }, sleeping: { [number]: boolean }?)
	local alive: { FieldMobState } = {}
	for _, mob in mobs do
		if mob.alive and (sleeping == nil or sleeping[mob.mobId] ~= true) then
			table.insert(alive, mob)
		end
	end
	table.sort(alive, function(a: FieldMobState, b: FieldMobState): boolean
		return a.mobId < b.mobId
	end)

	local grid: { [number]: { [number]: { FieldMobState } } } = {}
	local cells: { [number]: { cx: number, cz: number } } = {}
	for _, mob in alive do
		local cx = math.floor(mob.x / SEPARATION_RADIUS)
		local cz = math.floor(mob.z / SEPARATION_RADIUS)
		cells[mob.mobId] = { cx = cx, cz = cz }
		local column = grid[cx]
		if column == nil then
			column = {}
			grid[cx] = column
		end
		local cell = column[cz]
		if cell == nil then
			cell = {}
			column[cz] = cell
		end
		table.insert(cell, mob)
	end

	local reach = SEPARATION_RADIUS * SEPARATION_RADIUS
	for _, mob in alive do
		local homeCell = cells[mob.mobId]
		if homeCell ~= nil then
			local cx = homeCell.cx
			local cz = homeCell.cz
			for dxCell = -1, 1 do
				local column = grid[cx + dxCell]
				if column ~= nil then
					for dzCell = -1, 1 do
						local cell = column[cz + dzCell]
						if cell ~= nil then
							for _, other in cell do
								if other.mobId > mob.mobId then
									local dx = other.x - mob.x
									local dz = other.z - mob.z
									local distSq = dx * dx + dz * dz
									if distSq < reach then
										local dist = math.sqrt(distSq)
										local nx = 1
										local nz = 0
										if dist > 1e-6 then
											nx = dx / dist
											nz = dz / dist
										end
										local push = (SEPARATION_RADIUS - dist) * 0.5
										mob.x -= nx * push
										mob.z -= nz * push
										other.x += nx * push
										other.z += nz * push
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

local function findPlayer(players: { FieldPlayerInput }, userId: number): FieldPlayerInput?
	for _, player in players do
		if player.userId == userId then
			return player
		end
	end
	return nil
end

local function isShooterProfile(profile: DungeonTableLoader.MobCombatProfile): boolean
	return profile.attackMode == "Projectile" or profile.attackMode == "Lob"
end

local function isEligible(player: FieldPlayerInput, layout: DungeonLayoutRules.FloorLayout, ranged: boolean?): boolean
	if player.alive ~= true then
		return false
	end
	if not isFinite(player.x) or not isFinite(player.z) then
		return false
	end
	if ranged then
		-- Protect arrival points without extending projectile immunity across the approach.
		local warp, boss = layout.dungeonEntrance, layout.bossEntrance
		return not DungeonLayoutRules.isInsideBossArena(player.x, player.z, layout)
			and distanceSquared(player.x, player.z, warp.x, warp.z) > SAFE_FOLLOW_DISTANCE ^ 2
			and distanceSquared(player.x, player.z, boss.x, boss.z) > SAFE_FOLLOW_DISTANCE ^ 2
	end
	return not DungeonLayoutRules.isSafeFromFieldMobs(player.x, player.z, layout)
end

-- A safe pad suppresses acquisition and hits, not an existing pursuit.
local function canPursue(
	player: FieldPlayerInput,
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap
): boolean
	return player.alive == true
		and isFinite(player.x)
		and isFinite(player.z)
		and LegoTerrainRules.isWalkablePoint(player.x, player.z, map)
		and not DungeonLayoutRules.isInsideBossArena(player.x, player.z, layout)
end

local function acquireTarget(
	mob: FieldMobState,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap,
	rng: () -> number,
	combat: DungeonTableLoader.MobCombatProfile
)
	local aggroRadius = combat.aggroRadius
	local shotRange = if isShooterProfile(combat) then combat.attackRange else nil
	local currentId = mob.targetUserId
	if shotRange then
		-- Keep an in-range lock, otherwise prefer a shot over a distant pursuit.
		local best: number? = nil
		local bestSq = shotRange ^ 2
		for _, player in players do
			if isEligible(player, layout, true) and LegoTerrainRules.isWalkablePoint(player.x, player.z, map) then
				local d = distanceSquared(mob.x, mob.z, player.x, player.z)
				if d <= shotRange ^ 2 and player.userId == currentId then
					return
				end
				if d <= bestSq and (not best or d < bestSq or player.userId < best) then
					best, bestSq = player.userId, d
				end
			end
		end
		if best then
			mob.targetUserId = best
			mob.engageWaitAt = nil
			clearRouteProgress(mob)
			return
		end
	end
	if currentId ~= nil then
		local current = findPlayer(players, currentId)
		if current ~= nil and canPursue(current, layout, map) then
			return
		end
	end

	mob.targetUserId = nil
	mob.engageWaitAt = nil
	clearRouteProgress(mob)
	local candidates: { TargetSelectionRules.TargetCandidate } = {}
	local aggro = if isFinite(aggroRadius) and aggroRadius > 0 then aggroRadius else AGGRO_RADIUS
	local aggroSq = aggro * aggro
	for _, player in players do
		if
			isEligible(player, layout, shotRange ~= nil) and LegoTerrainRules.isWalkablePoint(player.x, player.z, map)
		then
			local distSq = distanceSquared(mob.x, mob.z, player.x, player.z)
			if distSq <= aggroSq then
				table.insert(candidates, {
					userId = player.userId,
					distance = math.sqrt(distSq),
					recentThreat = 0,
					alive = true,
				})
			end
		end
	end
	if #candidates == 0 then
		return
	end
	local profile = {
		baseWeight = TARGET_PROFILE.baseWeight,
		threatWeight = TARGET_PROFILE.threatWeight,
		distWeight = TARGET_PROFILE.distWeight,
		maxRange = aggro,
	}
	mob.targetUserId = TargetSelectionRules.selectTarget(candidates, profile, rng)
end

local function addDrop(items: { ItemDrop }, itemId: number, count: number)
	for _, item in items do
		if item.itemId == itemId then
			item.count += count
			return
		end
	end
	table.insert(items, {
		itemId = itemId,
		count = count,
	})
end

local function rollCount(minCount: number, maxCount: number, rng: () -> number): number
	local low = minCount
	local high = maxCount
	if isFinite(low) and isFinite(high) and high < low then
		low = maxCount
		high = minCount
	end
	local sample = rng()
	if not isFinite(sample) then
		sample = 0
	end
	sample = math.clamp(sample, 0, 0.999999999999)
	local span = high - low + 1
	return low + math.floor(sample * span)
end

local function combatProfile(
	data: DungeonTableLoader.LoadedDungeonData,
	monsterId: number
): DungeonTableLoader.MobCombatProfile
	local monster = data.monstersById[monsterId]
	local weapons = data.mobWeaponsById
	return DungeonTableLoader.resolveMobCombatProfile(monster, weapons)
end

local function monsterDamage(data: DungeonTableLoader.LoadedDungeonData, monsterId: number): number
	local monster = data.monstersById[monsterId]
	if monster ~= nil and isFinite(monster.baseDamage) then
		return monster.baseDamage
	end
	return 0
end

local function isHammerProfile(profile: DungeonTableLoader.MobCombatProfile): boolean
	return profile.weaponPrefabName == "DumbbellHammer" or profile.attackAnimClip == "Mob_R15_Attack_Slam"
end

local function isSpearProfile(profile: DungeonTableLoader.MobCombatProfile): boolean
	return profile.weaponPrefabName == "BarbellSpear"
		or profile.attackAnimClip == "Mob_R15_Attack_Thrust"
		or profile.weaponId == 5
end

local function isChargeProfile(profile: DungeonTableLoader.MobCombatProfile): boolean
	return profile.weaponId == 7
		or profile.attackAnimClip == "Mob_R15_Attack_Charge"
		or profile.weaponPrefabName == "ChargeHorn"
end

local function locksFacing(profile: DungeonTableLoader.MobCombatProfile): boolean
	return isHammerProfile(profile) or isSpearProfile(profile) or isChargeProfile(profile)
end

local function meleeReach(profile: DungeonTableLoader.MobCombatProfile): number
	local reach = profile.attackRange + profile.hitRadius * 0.5
	return if isFinite(reach) and reach > 0 then reach else 0
end

-- The hunter-facing stand point would push a closer melee ally out of the
-- front row. Use the existing strike reach only while that route is occupied.
local function blockedSecondRow(
	mob: FieldMobState,
	target: FieldPlayerInput,
	profile: DungeonTableLoader.MobCombatProfile,
	distance: number,
	front: { FieldMobState }?
): boolean
	if not front or (profile.weaponId ~= 1 and profile.weaponId ~= 2) or profile.attackMode ~= "Melee" then
		return false
	end
	if distance <= profile.attackRange or distance > meleeReach(profile) then
		return false
	end
	local ratio = profile.attackRange / distance
	local x = target.x + (mob.x - target.x) * ratio
	local z = target.z + (mob.z - target.z) * ratio
	for _, ally in front do
		if
			distanceSquared(ally.x, ally.z, target.x, target.z) < distance * distance
			and distanceSquared(ally.x, ally.z, x, z) < SEPARATION_RADIUS ^ 2
		then
			return true
		end
	end
	return false
end

local function inMeleeCone(
	mob: FieldMobState,
	target: FieldPlayerInput,
	profile: DungeonTableLoader.MobCombatProfile
): boolean
	local dx = target.x - mob.x
	local dz = target.z - mob.z
	local distSq = dx * dx + dz * dz
	local committed = locksFacing(profile)
	if not committed and distSq <= POINT_BLANK_STUDS * POINT_BLANK_STUDS then
		return true
	end
	local reach = meleeReach(profile)
	if distSq > reach * reach then
		return false
	end
	if distSq <= 1e-8 then
		return true
	end
	local dist = math.sqrt(distSq)
	local nx = dx / dist
	local nz = dz / dist
	local dirX = mob.attackDirX
	local dirZ = mob.attackDirZ
	local dirSq = dirX * dirX + dirZ * dirZ
	if dirSq <= 1e-8 then
		dirX = 0
		dirZ = 1
	else
		local dirLen = math.sqrt(dirSq)
		dirX /= dirLen
		dirZ /= dirLen
	end
	local angle = profile.hitAngleDeg
	if isHammerProfile(profile) then
		angle = 180
	elseif isSpearProfile(profile) or isChargeProfile(profile) then
		angle = math.min(if isFinite(angle) then angle else 32, 32)
	end
	local halfAngle = if isFinite(angle) then angle * 0.5 else 0
	local limit = math.cos(math.rad(halfAngle))
	return nx * dirX + nz * dirZ + 1e-9 >= limit
end

local function emitProjectileEvent(
	events: { MobProjectileEvent },
	kind: "Spawn" | "Hit" | "Expire",
	proj: MobProjectileState,
	targetUserId: number?
)
	table.insert(events, {
		kind = kind,
		vx = if kind == "Spawn" then proj.vx else nil,
		vz = if kind == "Spawn" then proj.vz else nil,
		maxRange = if kind == "Spawn" then math.sqrt(proj.maxDistSq) else nil,
		projectileId = proj.projectileId,
		mobId = proj.mobId,
		monsterId = proj.monsterId,
		x = proj.x,
		y = proj.y,
		z = proj.z,
		targetUserId = targetUserId,
	})
end

local function spawnProjectile(
	swarm: FloorMobSwarmState,
	mob: FieldMobState,
	target: FieldPlayerInput?,
	profile: DungeonTableLoader.MobCombatProfile,
	damage: number,
	now: number,
	projectileEvents: { MobProjectileEvent }
)
	local dirX = mob.attackDirX
	local dirZ = mob.attackDirZ
	if target ~= nil then
		local dx = target.x - mob.x
		local dz = target.z - mob.z
		local distSq = dx * dx + dz * dz
		if distSq > 1e-8 then
			local dist = math.sqrt(distSq)
			dirX = dx / dist
			dirZ = dz / dist
		end
	end
	local dirSq = dirX * dirX + dirZ * dirZ
	if dirSq <= 1e-8 then
		dirX = 0
		dirZ = 1
	else
		local dirLen = math.sqrt(dirSq)
		dirX /= dirLen
		dirZ /= dirLen
	end

	local speed = profile.projectileSpeed
	local maxRange = profile.projectileMaxRange
	if not isFinite(speed) or not isFinite(maxRange) or speed <= 0 or maxRange < 0.25 or maxRange > 1023 then
		return
	end
	local lob = profile.attackMode == "Lob"
	local flightSec = maxRange / speed
	if lob then
		if not target then
			return
		end
		local distance = math.sqrt(distanceSquared(mob.x, mob.z, target.x, target.z))
		maxRange = math.clamp(math.round(distance * 64) / 64, 0.25, maxRange)
		speed = maxRange / flightSec
	end
	if #swarm.projectiles >= FieldMobDomain.MAX_ACTIVE_PROJECTILES then
		local oldest = table.remove(swarm.projectiles, 1)
		if oldest ~= nil then
			emitProjectileEvent(projectileEvents, "Expire", oldest, nil)
		end
	end

	local proj: MobProjectileState = {
		lob = lob,
		projectileId = swarm.nextProjectileId,
		mobId = mob.mobId,
		monsterId = mob.monsterId,
		x = mob.x,
		y = mob.y + 0.5,
		z = mob.z,
		vx = dirX * speed,
		vz = dirZ * speed,
		radius = if isFinite(profile.hitRadius) then profile.hitRadius else 0,
		damage = damage,
		traveled = 0,
		maxDistSq = maxRange * maxRange,
		lastStepAt = now,
		expiresAt = now + flightSec + 0.25,
	}
	swarm.nextProjectileId += 1
	table.insert(swarm.projectiles, proj)
	emitProjectileEvent(projectileEvents, "Spawn", proj, if target ~= nil then target.userId else nil)
	if target and not lob then
		projectileEvents[#projectileEvents].aimDistance = math.sqrt(distanceSquared(mob.x, mob.z, target.x, target.z))
	end
end

local function resolveAttackHit(
	swarm: FloorMobSwarmState,
	mob: FieldMobState,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	data: DungeonTableLoader.LoadedDungeonData,
	profile: DungeonTableLoader.MobCombatProfile,
	now: number,
	attacks: { MobAttackEvent },
	projectileEvents: { MobProjectileEvent }
)
	if not mob.alive then
		return
	end
	local target = if mob.targetUserId ~= nil then findPlayer(players, mob.targetUserId) else nil
	local damage = monsterDamage(data, mob.monsterId)
	if profile.attackMode == "Projectile" or profile.attackMode == "Lob" then
		local liveTarget = if target ~= nil and isEligible(target, layout, true) then target else nil
		spawnProjectile(swarm, mob, liveTarget, profile, damage, now, projectileEvents)
		return
	end
	if isHammerProfile(profile) or isSpearProfile(profile) or isChargeProfile(profile) then
		local seen: { [number]: boolean } = {}
		for _, hunter in players do
			if isEligible(hunter, layout) and not seen[hunter.userId] and inMeleeCone(mob, hunter, profile) then
				seen[hunter.userId] = true
				table.insert(attacks, {
					mobId = mob.mobId,
					monsterId = mob.monsterId,
					targetUserId = hunter.userId,
					damage = damage,
				})
			end
		end
		return
	end
	if target ~= nil and isEligible(target, layout) and inMeleeCone(mob, target, profile) then
		table.insert(attacks, {
			mobId = mob.mobId,
			monsterId = mob.monsterId,
			targetUserId = target.userId,
			damage = damage,
		})
	end
end

-- Fraction of a relative-motion segment at first entry into a disk.
local function contact(x: number, z: number, dx: number, dz: number, r: number): number?
	local c = x * x + z * z - r * r
	if c <= 0 then
		return 0
	end
	local a = dx * dx + dz * dz
	local b = x * dx + z * dz
	local disc = b * b - a * c
	if a <= 1e-12 or b >= 0 or disc < 0 then
		return nil
	end
	local t = c / (-b + math.sqrt(disc))
	return if t <= 1 then t else nil
end

-- Clip against the outside face of the physical arena, including polygonal floors.
local function arenaEntry(x: number, z: number, dx: number, dz: number, layout: DungeonLayoutRules.FloorLayout): number?
	local r = layout.bossArenaRadius
	x -= layout.bossArenaCenter.x
	z -= layout.bossArenaCenter.z
	if math.min(math.abs(x), math.abs(x + dx)) > r and x * (x + dx) > 0 then
		return nil
	end
	if math.min(math.abs(z), math.abs(z + dz)) > r and z * (z + dz) > 0 then
		return nil
	end
	if layout.bossArenaShape == "Circle" then
		return contact(x, z, dx, dz, r)
	end
	local first, last = 0, 1
	local function slab(v: number, dv: number, extent: number): boolean
		if math.abs(dv) < 1e-9 then
			return math.abs(v) <= extent
		end
		local a, b = (-extent - v) / dv, (extent - v) / dv
		first = math.max(first, math.min(a, b))
		last = math.min(last, math.max(a, b))
		return first <= last
	end
	if not slab(x, dx, r) or not slab(z, dz, r) then
		return nil
	end
	if
		layout.bossArenaShape == "Octagon"
		and (not slab(x + z, dx + dz, r * math.sqrt(2)) or not slab(x - z, dx - dz, r * math.sqrt(2)))
	then
		return nil
	end
	return first
end

local function bodyRadius(
	data: DungeonTableLoader.LoadedDungeonData,
	monsterId: number,
	profile: DungeonTableLoader.MobCombatProfile
): number
	local monster = data.monstersById[monsterId]
	local radius =
		MobCollisionRules.resolveMobCollisionRadius(nil, if monster ~= nil then monster.headHitHeightStuds else nil)
	local range = if isFinite(profile.attackRange) then profile.attackRange else 5.5
	return math.min(radius, math.max(0.8, range - MobCollisionRules.PLAYER_RADIUS - 0.5))
end

local function advanceCharge(
	mob: FieldMobState,
	profile: DungeonTableLoader.MobCombatProfile,
	data: DungeonTableLoader.LoadedDungeonData,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap,
	dt: number
)
	local moved = if isFinite(mob.chargeMoved) then mob.chargeMoved :: number else 0
	local limit = 4
	if moved >= limit or dt <= 0 then
		return
	end
	local travel = math.min(limit - moved, (if profile.moveSpeed > 0 then profile.moveSpeed else 11) * dt)
	local dx, dz = mob.attackDirX * travel, mob.attackDirZ * travel
	local radius = bodyRadius(data, mob.monsterId, profile) + MobCollisionRules.PLAYER_RADIUS
	local first: number? = nil
	for _, hunter in players do
		if isEligible(hunter, layout) or canPursue(hunter, layout, map) then
			local x, z = mob.x - hunter.x, mob.z - hunter.z
			if x * dx + z * dz < 0 then
				local entry = contact(x, z, dx, dz, radius)
				if entry ~= nil and (first == nil or entry < first) then
					first = entry
				end
			end
		end
	end
	-- Contact consumes the remaining travel budget, even if the hunter leaves.
	local fraction = first or 1
	dx, dz = dx * fraction, dz * fraction
	mob.chargeMoved = limit
	if fraction == 0 or arenaEntry(mob.x, mob.z, dx, dz, layout) ~= nil then
		return
	end
	local steps = math.ceil(travel * fraction)
	for i = 1, steps do
		if not LegoTerrainRules.isWalkablePoint(mob.x + dx * i / steps, mob.z + dz * i / steps, map, 2) then
			return
		end
	end
	mob.x, mob.z = mob.x + dx, mob.z + dz
	if first == nil then
		mob.chargeMoved = moved + travel
	end
end

local function stepProjectiles(
	swarm: FloorMobSwarmState,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	now: number,
	attacks: { MobAttackEvent },
	projectileEvents: { MobProjectileEvent }
)
	if #swarm.projectiles == 0 then
		swarm.previousHunters = nil
		return
	end
	local remaining: { MobProjectileState } = {}
	local limit = layout.sizeStuds * 0.5 - DECK_WALL_PADDING
	local previous = swarm.previousHunters
	local current: { [number]: { x: number, z: number } } = {}
	for _, player in players do
		if isEligible(player, layout, true) then
			current[player.userId] = { x = player.x, z = player.z }
		end
	end
	swarm.previousHunters = current
	for _, proj in swarm.projectiles do
		local dt = math.max(0, now - proj.lastStepAt)
		if dt == 0 then
			table.insert(remaining, proj)
			continue
		end
		proj.lastStepAt = now
		local dx, dz = proj.vx * dt, proj.vz * dt
		local distance = math.sqrt(dx * dx + dz * dz)
		local fraction = math.max(0, (math.sqrt(proj.maxDistSq) - proj.traveled) / math.max(distance, 1e-9))
		local wall = arenaEntry(proj.x, proj.z, dx, dz, layout) or math.huge
		if math.abs(proj.x + dx) > limit and dx ~= 0 then
			wall = math.min(wall, (math.sign(dx) * limit - proj.x) / dx)
		end
		if math.abs(proj.z + dz) > limit and dz ~= 0 then
			wall = math.min(wall, (math.sign(dz) * limit - proj.z) / dz)
		end
		local best = math.clamp(math.min(fraction, wall), 0, 1)
		if proj.lob then
			proj.x += dx * best
			proj.z += dz * best
			proj.traveled += distance * best
			if wall <= 1 and wall <= fraction then
				emitProjectileEvent(projectileEvents, "Expire", proj, nil)
			elseif fraction <= 1 + 1e-8 then
				for id, p in current do
					if distanceSquared(p.x, p.z, proj.x, proj.z) <= proj.radius ^ 2 then
						table.insert(
							attacks,
							{ mobId = proj.mobId, monsterId = proj.monsterId, targetUserId = id, damage = proj.damage }
						)
					end
				end
				emitProjectileEvent(projectileEvents, "Expire", proj, nil)
				projectileEvents[#projectileEvents].natural = true
			else
				table.insert(remaining, proj)
			end
			continue
		end
		local victim: number? = nil
		for id, p in current do
			local q = if previous then previous[id] else nil
			-- Respawns and teleports must not leave a hittable trail across the map.
			if not q or distanceSquared(p.x, p.z, q.x, q.z) > 32 ^ 2 then
				q = p
			end
			local t = contact(
				proj.x - q.x,
				proj.z - q.z,
				dx - (p.x - q.x),
				dz - (p.z - q.z),
				proj.radius + PROJECTILE_HIT_PAD
			)
			if t and t < wall and t <= best and (t < best or not victim or id < victim) then
				victim = id
				best = t
			end
		end
		proj.x += dx * best
		proj.z += dz * best
		proj.traveled += distance * best
		if victim then
			table.insert(
				attacks,
				{ mobId = proj.mobId, monsterId = proj.monsterId, targetUserId = victim, damage = proj.damage }
			)
			emitProjectileEvent(projectileEvents, "Hit", proj, victim)
		elseif fraction <= 1 or wall <= 1 or now >= proj.expiresAt then
			emitProjectileEvent(projectileEvents, "Expire", proj, nil)
			projectileEvents[#projectileEvents].natural = fraction <= 1 and fraction < wall
		else
			table.insert(remaining, proj)
		end
	end
	swarm.projectiles = remaining
end

local function layoutForFloor(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData
): DungeonLayoutRules.FloorLayout
	return DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds, {
		bossArenaDiameter = floorCfg.bossArenaDiameter,
		portalToBossDist = floorCfg.portalToBossDist,
		arenaShape = floorCfg.arenaShape,
	})
end

local function makeMob(
	mobId: number,
	monster: DungeonTableLoader.MonsterConfig,
	homeX: number,
	homeZ: number,
	originY: number,
	hpMultiplier: number
): FieldMobState
	local baseHp = monster.baseHp
	if not isFinite(baseHp) or baseHp <= 0 then
		baseHp = 1
	end
	local mult = hpMultiplier
	if not isFinite(mult) or mult <= 0 then
		mult = 1
	end
	local maxHp = math.max(1, math.floor(baseHp * mult + 0.5))
	return {
		mobId = mobId,
		monsterId = monster.id,
		homeX = homeX,
		homeZ = homeZ,
		x = homeX,
		y = originY + 3,
		z = homeZ,
		yawRad = 0,
		hp = maxHp,
		maxHp = maxHp,
		baseMaxHp = baseHp,
		alive = true,
		respawnAt = nil,
		targetUserId = nil,
		attackCooldownEnd = 0,
		state = "Idle",
		attackSeq = 0,
		attackHitAt = nil,
		attackEndAt = nil,
		attackHitResolved = false,
		attackDirX = 0,
		attackDirZ = 1,
		deadAt = nil,
		isElite = monster.isElite == true,
		engageWaitAt = nil,
	}
end

local anchorClear: (x: number, z: number, layout: DungeonLayoutRules.FloorLayout) -> boolean
local walkableMapFor: (
	floorCfg: DungeonTableLoader.FloorConfig,
	layout: DungeonLayoutRules.FloorLayout
) -> LegoTerrainRules.DungeonWalkableMap
local clampLanePoint: (
	x: number,
	z: number,
	map: LegoTerrainRules.DungeonWalkableMap,
	layout: DungeonLayoutRules.FloorLayout,
	lane: string?
) -> (number, number)

local function spawnFromPool(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	pool: { DungeonTableLoader.MobSpawnEntry }
): FloorMobSwarmState
	local layout = layoutForFloor(floorCfg, data)
	local monsterIds: { number } = {}
	for _, entry in pool do
		if data.monstersById[entry.monsterId] ~= nil and entry.count > 0 then
			local count = math.floor(entry.count)
			for _spawn = 1, count do
				table.insert(monsterIds, entry.monsterId)
			end
		end
	end

	local homes = collectPackHomes(layout, #monsterIds)
	local homeCount = #homes
	local map = walkableMapFor(floorCfg, layout)
	local placed: { { x: number, z: number } } = {}
	local gapLimit = (MIN_HOME_GAP - 0.05) * (MIN_HOME_GAP - 0.05)
	local function farEnough(x: number, z: number): boolean
		for _, home in placed do
			local dx = home.x - x
			local dz = home.z - z
			if dx * dx + dz * dz < gapLimit then
				return false
			end
		end
		return true
	end
	local function onPoolLand(px: number, pz: number): boolean
		return LegoTerrainRules.isWalkablePoint(px, pz, map, SPAWN_WALK_MARGIN)
			and DungeonLayoutRules.isInFieldHuntZone(px, pz, layout)
			and not DungeonLayoutRules.isSafeFromFieldMobs(px, pz, layout)
	end
	local function settleHome(x: number, z: number): (number, number)
		local cx, cz = clampLanePoint(x, z, map, layout, nil)
		if onPoolLand(cx, cz) and farEnough(cx, cz) then
			return cx, cz
		end
		for radius = 5, 80, 5 do
			for step = 0, 15 do
				local angle = (step / 16) * math.pi * 2
				local sx = x + math.cos(angle) * radius
				local sz = z + math.sin(angle) * radius
				local qx, qz = snapF32(sx), snapF32(sz)
				if onPoolLand(qx, qz) and farEnough(qx, qz) then
					return qx, qz
				end
				local wx, wz = clampLanePoint(sx, sz, map, layout, nil)
				if onPoolLand(wx, wz) and farEnough(wx, wz) then
					return wx, wz
				end
			end
		end
		return cx, cz
	end
	local mobs: { FieldMobState } = {}
	for index, monsterId in monsterIds do
		local monster = data.monstersById[monsterId]
		local home = if homeCount > 0 then homes[((index - 1) % homeCount) + 1] else { x = 0, z = 0 }
		local homeX, homeZ = settleHome(home.x, home.z)
		table.insert(placed, { x = homeX, z = homeZ })
		if monster ~= nil then
			table.insert(mobs, makeMob(index, monster, homeX, homeZ, floorCfg.originY, 1))
		end
	end

	return {
		floor = floorCfg.floor,
		hpMultiplier = 1,
		mobs = mobs,
		projectiles = {},
		nextProjectileId = 1,
		packs = {},
		nextMobId = #mobs + 1,
	}
end

local function positiveRadius(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) and value > 0 then
		return value
	end
	return fallback
end

local function resolvedPathT(spec: DungeonTableLoader.LanePackSpec, laneCount: number): number
	if spec.pathT ~= nil and isFinite(spec.pathT) then
		return math.clamp(spec.pathT, 0.05, 0.95)
	end
	if laneCount <= 1 then
		return 0.5
	end
	local order = spec.order
	if not isFinite(order) or order < 1 then
		order = 1
	end
	return 0.14 + ((order - 1) / (laneCount - 1)) * 0.72
end

local function packHasElite(
	spawns: { DungeonTableLoader.MobSpawnEntry },
	data: DungeonTableLoader.LoadedDungeonData
): boolean
	for _, entry in spawns do
		local monster = data.monstersById[entry.monsterId]
		if monster ~= nil and monster.isElite == true then
			return true
		end
	end
	return false
end

function anchorClear(x: number, z: number, layout: DungeonLayoutRules.FloorLayout): boolean
	if DungeonLayoutRules.isInsideBossArena(x, z, layout) then
		return false
	end
	return not DungeonLayoutRules.isNearBossDoorway(x, z, layout, 10)
end

function walkableMapFor(
	floorCfg: DungeonTableLoader.FloorConfig,
	layout: DungeonLayoutRules.FloorLayout
): LegoTerrainRules.DungeonWalkableMap
	return LegoTerrainRules.computeDungeonWalkableMap(layout, floorCfg.layoutVariant, false)
end

local function resolveRouteCache(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	layout: DungeonLayoutRules.FloorLayout
): (LegoTerrainRules.DungeonWalkableMap, FieldRouteRules.Graph)
	local cachedMap = swarm.routeMap
	local cachedGraph = swarm.routeGraph
	if
		cachedMap ~= nil
		and cachedGraph ~= nil
		and swarm.routeFloor == floorCfg.floor
		and FieldRouteRules.matches(cachedGraph, cachedMap, floorCfg.floor)
		and cachedMap.worldSize == layout.sizeStuds
		and cachedMap.originY == layout.originY
		and cachedMap.variant == LegoTerrainRules.normalizeLayoutVariant(floorCfg.layoutVariant)
		and cachedMap.bossArenaCenterX == layout.bossArenaCenter.x
		and cachedMap.bossArenaCenterZ == layout.bossArenaCenter.z
		and cachedMap.bossArenaRadius == layout.bossArenaRadius
		and cachedMap.bossArenaShape == layout.bossArenaShape
	then
		return cachedMap, cachedGraph
	end
	local map = walkableMapFor(floorCfg, layout)
	local graph = FieldRouteRules.build(map, floorCfg.floor)
	swarm.routeMap = map
	swarm.routeGraph = graph
	swarm.routeFloor = floorCfg.floor
	return map, graph
end

local function routeToward(
	mob: FieldMobState,
	map: LegoTerrainRules.DungeonWalkableMap,
	graph: FieldRouteRules.Graph,
	tx: number,
	tz: number,
	useLanes: boolean
): (number, number)
	local laneId = if useLanes then mob.mobId else nil
	if mob.routeStaging == true then
		return FieldRouteRules.stagingPoint(map, mob.x, mob.z, tx, tz, graph, laneId)
	end
	return FieldRouteRules.nextPoint(
		map,
		mob.x,
		mob.z,
		tx,
		tz,
		graph,
		laneId,
		mob.routeOffset or 0,
		mob.routeHopSkip or 0,
		false
	)
end

local function noteRouteIntent(mob: FieldMobState, intentX: number, intentZ: number)
	local same = mob.routeIntentX ~= nil
		and mob.routeIntentZ ~= nil
		and math.abs((mob.routeIntentX :: number) - intentX) <= 0.05
		and math.abs((mob.routeIntentZ :: number) - intentZ) <= 0.05
	if not same then
		mob.routeIntentX = intentX
		mob.routeIntentZ = intentZ
		mob.routeBestDist = nil
		mob.routeStuckSec = 0
		mob.routeStage = 0
		mob.routeOffset = nil
		mob.routeHopSkip = nil
		mob.routeStaging = nil
	end
end

local function noteRouteRequest(mob: FieldMobState, px: number, pz: number)
	local changed = mob.routeWaypointX ~= px or mob.routeWaypointZ ~= pz
	mob.routeWaypointX = px
	mob.routeWaypointZ = pz
	if changed then
		mob.routeBestDist = nil
	end
end

local function updateRouteProgress(mob: FieldMobState, dt: number)
	local wx = mob.routeWaypointX
	local wz = mob.routeWaypointZ
	if wx == nil or wz == nil or not isFinite(wx) or not isFinite(wz) then
		return
	end
	local dist = math.sqrt(distanceSquared(mob.x, mob.z, wx, wz))
	local best = mob.routeBestDist
	if best == nil or not isFinite(best) then
		mob.routeBestDist = dist
		return
	end
	if best - dist >= 0.5 then
		mob.routeBestDist = dist
		mob.routeStuckSec = 0
		mob.routeStage = 0
		mob.routeHopSkip = nil
		mob.routeStaging = nil
		return
	end
	local stuck = (mob.routeStuckSec or 0) + dt
	mob.routeStuckSec = stuck
	local stage = mob.routeStage or 0
	if stuck >= 2 and stage < 3 then
		mob.routeStage = 3
		mob.routeStaging = true
	elseif stuck >= 1 and stage < 2 then
		mob.routeStage = 2
		mob.routeHopSkip = (mob.routeHopSkip or 0) + 1
	elseif stuck >= 0.5 and stage < 1 then
		mob.routeStage = 1
		mob.routeOffset = (mob.routeOffset or 0) + 1
	end
end

local function preferredLaneKinds(lane: string): { string }
	if lane == "Left" then
		return { "LeftLane", "Bridge", "StartPlaza" }
	elseif lane == "Right" then
		return { "RightLane", "Bridge", "StartPlaza" }
	end
	return { "CenterLane", "Bridge", "StartPlaza" }
end

local function projectToKinds(
	x: number,
	z: number,
	map: LegoTerrainRules.DungeonWalkableMap,
	kinds: { string },
	margin: number
): (number?, number?)
	local bestX: number? = nil
	local bestZ: number? = nil
	local bestDist = math.huge
	for _, block in map.rects do
		local matched = false
		for _, kind in kinds do
			if block.kind == kind then
				matched = true
				break
			end
		end
		if matched then
			local minX = block.minX + margin
			local maxX = block.maxX - margin
			local minZ = block.minZ + margin
			local maxZ = block.maxZ - margin
			if minX <= maxX and minZ <= maxZ then
				local cx = math.clamp(x, minX, maxX)
				local cz = math.clamp(z, minZ, maxZ)
				local dx = cx - x
				local dz = cz - z
				local dist = dx * dx + dz * dz
				if dist < bestDist then
					bestDist = dist
					bestX = cx
					bestZ = cz
				end
			end
		end
	end
	return bestX, bestZ
end

function clampLanePoint(
	x: number,
	z: number,
	map: LegoTerrainRules.DungeonWalkableMap,
	layout: DungeonLayoutRules.FloorLayout,
	lane: string?
): (number, number)
	local function acceptable(px: number, pz: number, legacy: boolean): boolean
		if not LegoTerrainRules.isWalkablePoint(px, pz, map, SPAWN_WALK_MARGIN) then
			return false
		end
		if not anchorClear(px, pz, layout) then
			return false
		end
		if legacy and not isLegacyHome(px, pz, layout) then
			return false
		end
		return true
	end
	local legacy = lane == nil
	if acceptable(x, z, legacy) then
		return x, z
	end
	if lane ~= nil then
		local px, pz = projectToKinds(x, z, map, preferredLaneKinds(lane), SPAWN_WALK_MARGIN)
		if px ~= nil and pz ~= nil and acceptable(px, pz, false) then
			return snapF32(px), snapF32(pz)
		end
	end
	local cx, cz = LegoTerrainRules.clampToWalkable(x, z, map, SPAWN_WALK_MARGIN)
	if acceptable(cx, cz, legacy) then
		return snapF32(cx), snapF32(cz)
	end
	for radius = 4, 48, 4 do
		for step = 0, 11 do
			local angle = (step / 12) * math.pi * 2
			local sx = x + math.cos(angle) * radius
			local sz = z + math.sin(angle) * radius
			local wx, wz = LegoTerrainRules.clampToWalkable(sx, sz, map, SPAWN_WALK_MARGIN)
			if acceptable(wx, wz, legacy) then
				return snapF32(wx), snapF32(wz)
			end
		end
	end
	if LegoTerrainRules.isWalkablePoint(cx, cz, map, SPAWN_WALK_MARGIN) then
		return snapF32(cx), snapF32(cz)
	end
	return x, z
end

local function clampMobToLand(
	mob: FieldMobState,
	map: LegoTerrainRules.DungeonWalkableMap,
	layout: DungeonLayoutRules.FloorLayout
)
	if LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, MOVE_WALK_MARGIN) then
		return
	end
	local cx, cz = LegoTerrainRules.clampToWalkable(mob.x, mob.z, map, MOVE_WALK_MARGIN)
	if DungeonLayoutRules.isInsideBossArena(cx, cz, layout) then
		local center = layout.bossArenaCenter
		local minDist = layout.bossArenaRadius + ARENA_EXCLUSION_PADDING
		local dx = mob.x - center.x
		local dz = mob.z - center.z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist <= 1e-8 then
			dx = 0
			dz = 1
			dist = 1
		end
		local pushedX = center.x + (dx / dist) * minDist
		local pushedZ = center.z + (dz / dist) * minDist
		cx, cz = LegoTerrainRules.clampToWalkable(pushedX, pushedZ, map, MOVE_WALK_MARGIN)
	end
	if
		LegoTerrainRules.isWalkablePoint(cx, cz, map, MOVE_WALK_MARGIN)
		and not DungeonLayoutRules.isInsideBossArena(cx, cz, layout)
	then
		mob.x = cx
		mob.z = cz
	end
end

local function resolveAnchor(
	layout: DungeonLayoutRules.FloorLayout,
	lane: DungeonTableLoader.PackLane,
	pathT: number,
	lateral: number?
): (number, number)
	local function sample(t: number, offset: number?): (number, number, boolean)
		local point = DungeonLayoutRules.sampleLanePoint(layout, lane, t, offset)
		return point.x, point.z, anchorClear(point.x, point.z, layout)
	end
	local x, z, clear = sample(pathT, lateral)
	if clear then
		return x, z
	end
	for step = 1, 24 do
		local nudged = pathT - step * 0.02
		if nudged < 0.05 then
			break
		end
		x, z, clear = sample(nudged, lateral)
		if clear then
			return x, z
		end
	end
	if lateral ~= nil and lateral ~= 0 then
		x, z, clear = sample(math.clamp(pathT, 0.05, 0.95), nil)
		if clear then
			return x, z
		end
	end
	return x, z
end

local function createLazySwarm(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData
): FloorMobSwarmState
	local layout = layoutForFloor(floorCfg, data)
	local map = walkableMapFor(floorCfg, layout)
	local specs = floorCfg.lanePacks
	local laneCount: { [string]: number } = {
		Center = 0,
		Left = 0,
		Right = 0,
	}
	for _, spec in specs do
		laneCount[spec.lane] = (laneCount[spec.lane] or 0) + 1
	end
	local trigger = positiveRadius(data.packTriggerRadiusStuds, DEFAULT_PACK_TRIGGER_STUDS)
	local sleepRadius = positiveRadius(data.packSleepRadiusStuds, DEFAULT_PACK_SLEEP_STUDS)
	local packs: { MobPackState } = {}
	for index, spec in specs do
		local total = laneCount[spec.lane] or 1
		local lateral: number? = nil
		if spec.lane ~= "Center" and not packHasElite(spec.spawns, data) then
			lateral = if spec.order % 2 == 1 then PACK_LATERAL_STUDS else -PACK_LATERAL_STUDS
		end
		local anchorX, anchorZ = resolveAnchor(layout, spec.lane, resolvedPathT(spec, total), lateral)
		anchorX, anchorZ = clampLanePoint(anchorX, anchorZ, map, layout, spec.lane)
		local spawns: { DungeonTableLoader.MobSpawnEntry } = {}
		for _, entry in spec.spawns do
			table.insert(spawns, {
				monsterId = entry.monsterId,
				count = entry.count,
			})
		end
		table.insert(packs, {
			packId = index,
			lane = spec.lane,
			anchorX = anchorX,
			anchorZ = anchorZ,
			triggerRadius = trigger,
			sleepRadius = sleepRadius,
			spawns = spawns,
			lifecycle = "Pending",
			mobIds = {},
			waitSince = nil,
		})
	end
	return {
		floor = floorCfg.floor,
		hpMultiplier = 1,
		mobs = {},
		projectiles = {},
		nextProjectileId = 1,
		packs = packs,
		nextMobId = 1,
	}
end

local function anyPlayerWithin(players: { FieldPlayerInput }, x: number, z: number, radius: number): boolean
	if not isFinite(x) or not isFinite(z) or not isFinite(radius) or radius < 0 then
		return false
	end
	local limit = radius * radius
	for _, player in players do
		if player.alive == true and isFinite(player.x) and isFinite(player.z) then
			if distanceSquared(x, z, player.x, player.z) <= limit then
				return true
			end
		end
	end
	return false
end

local function allPlayersBeyond(players: { FieldPlayerInput }, x: number, z: number, radius: number): boolean
	if not isFinite(x) or not isFinite(z) or not isFinite(radius) then
		return false
	end
	local limit = radius * radius
	for _, player in players do
		if player.alive == true and isFinite(player.x) and isFinite(player.z) then
			if distanceSquared(x, z, player.x, player.z) <= limit then
				return false
			end
		end
	end
	return true
end

local function mobById(mobs: { FieldMobState }): { [number]: FieldMobState }
	local indexed: { [number]: FieldMobState } = {}
	for _, mob in mobs do
		indexed[mob.mobId] = mob
	end
	return indexed
end

local function packAllGone(pack: MobPackState, indexed: { [number]: FieldMobState }): boolean
	if #pack.mobIds == 0 then
		return false
	end
	for _, mobId in pack.mobIds do
		local mob = indexed[mobId]
		if mob ~= nil and mob.alive then
			return false
		end
	end
	return true
end

local function packAllIdle(pack: MobPackState, indexed: { [number]: FieldMobState }): boolean
	local anyAlive = false
	for _, mobId in pack.mobIds do
		local mob = indexed[mobId]
		if mob ~= nil and mob.alive then
			anyAlive = true
			if mob.state ~= "Idle" or mob.targetUserId ~= nil then
				return false
			end
		end
	end
	return anyAlive
end

-- Lane anchors also cover the banks beyond the legacy rectangular hunting field.
-- Reserve the entire formation before assigning IDs so a failed placement is atomic.
local function laneHomes(
	pack: MobPackState,
	swarm: FloorMobSwarmState,
	total: number,
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap
)
	local homes: { { x: number, z: number } } = {}
	local function available(x: number, z: number): boolean
		if
			not isLegacyHome(x, z, layout)
			or not anchorClear(x, z, layout)
			or DungeonLayoutRules.isSafeFromFieldMobs(x, z, layout)
			or not LegoTerrainRules.isWalkablePoint(x, z, map, SPAWN_WALK_MARGIN)
		then
			return false
		end
		for _, m in swarm.mobs do
			if distanceSquared(x, z, m.homeX, m.homeZ) < MIN_HOME_GAP ^ 2 then
				return false
			end
		end
		for _, point in homes do
			if distanceSquared(x, z, point.x, point.z) < MIN_HOME_GAP ^ 2 then
				return false
			end
		end
		return true
	end
	for ring = 1, 8 do
		local radius = ring * 6
		local n = math.max(total, 6 * ring)
		for i = 0, n - 1 do
			local angle = i * 2 * math.pi / n
			local x = snapHome(pack.anchorX + radius * math.cos(angle))
			local z = snapHome(pack.anchorZ + radius * math.sin(angle))
			if available(x, z) then
				table.insert(homes, { x = x, z = z })
				if #homes == total then
					return homes
				end
			end
		end
	end
	return nil
end

local function materializePack(
	pack: MobPackState,
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap
)
	local total = 0
	for _, entry in pack.spawns do
		if data.monstersById[entry.monsterId] ~= nil and entry.count > 0 then
			total += math.floor(entry.count)
		end
	end
	if total <= 0 then
		return
	end
	local homes = laneHomes(pack, swarm, total, layout, map)
	if not homes then
		return
	end
	local slot = 0
	for _, entry in pack.spawns do
		local monster = data.monstersById[entry.monsterId]
		if monster ~= nil and entry.count > 0 then
			local count = math.floor(entry.count)
			for _spawn = 1, count do
				slot += 1
				local homeX, homeZ = homes[slot].x, homes[slot].z
				local mobId = swarm.nextMobId
				swarm.nextMobId = mobId + 1
				table.insert(swarm.mobs, makeMob(mobId, monster, homeX, homeZ, floorCfg.originY, swarm.hpMultiplier))
				table.insert(pack.mobIds, mobId)
			end
		end
	end
	if #pack.mobIds > 0 then
		pack.lifecycle = "Active"
	end
end

local function uniqueEligibleIds(players: { FieldPlayerInput }, layout: DungeonLayoutRules.FloorLayout): { number }
	local ids: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, player in players do
		if isEligible(player, layout, true) and seen[player.userId] ~= true then
			seen[player.userId] = true
			table.insert(ids, player.userId)
		end
	end
	return ids
end

local function activationHunters(players: { FieldPlayerInput }): { FieldBudgetRules.Hunter }
	local hunters: { FieldBudgetRules.Hunter } = {}
	local seen: { [number]: boolean } = {}
	for _, player in players do
		if player.alive == true and isFinite(player.x) and isFinite(player.z) and seen[player.userId] ~= true then
			seen[player.userId] = true
			table.insert(hunters, {
				userId = player.userId,
				x = player.x,
				z = player.z,
			})
		end
	end
	return hunters
end

local function packSpawnCount(pack: MobPackState, indexed: { [number]: FieldMobState }): number
	if pack.lifecycle == "Sleeping" then
		local alive = 0
		for _, mobId in pack.mobIds do
			local mob = indexed[mobId]
			if mob ~= nil and mob.alive then
				alive += 1
			end
		end
		return alive
	end
	local total = 0
	for _, entry in pack.spawns do
		if entry.count > 0 then
			total += math.floor(entry.count)
		end
	end
	return total
end

local function sleepingMobIds(swarm: FloorMobSwarmState): { [number]: boolean }
	local sleeping: { [number]: boolean } = {}
	for _, pack in swarm.packs do
		if pack.lifecycle == "Sleeping" then
			for _, mobId in pack.mobIds do
				sleeping[mobId] = true
			end
		end
	end
	return sleeping
end

local function liveAwakeCount(swarm: FloorMobSwarmState): number
	local sleeping = sleepingMobIds(swarm)
	local count = 0
	for _, mob in swarm.mobs do
		if mob.alive and sleeping[mob.mobId] ~= true then
			count += 1
		end
	end
	return count
end

local function isWinding(mob: FieldMobState, now: number): boolean
	return mob.attackEndAt ~= nil and isFinite(now) and now < (mob.attackEndAt :: number)
end

local function holdsEngageSlot(mob: FieldMobState, players: { FieldPlayerInput }, now: number): boolean
	if not mob.alive or not isWinding(mob, now) then
		return false
	end
	if mob.targetUserId == nil then
		return false
	end
	return findPlayer(players, mob.targetUserId) ~= nil
end

local function updatePackLifecycles(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap,
	now: number,
	budget: FieldBudgetRules.PartyBudget
)
	if #swarm.packs == 0 then
		return
	end
	local hunters = activationHunters(players)
	local indexed = mobById(swarm.mobs)
	local views: { FieldBudgetRules.PackView } = {}
	for _, pack in swarm.packs do
		if
			(pack.lifecycle == "Pending" or pack.lifecycle == "Sleeping")
			and anyPlayerWithin(players, pack.anchorX, pack.anchorZ, pack.triggerRadius)
		then
			if pack.waitSince == nil and isFinite(now) then
				pack.waitSince = now
			end
		elseif pack.lifecycle == "Pending" or pack.lifecycle == "Sleeping" then
			pack.waitSince = nil
		end
		table.insert(views, {
			packId = pack.packId,
			lane = pack.lane,
			x = pack.anchorX,
			z = pack.anchorZ,
			triggerRadius = pack.triggerRadius,
			lifecycle = pack.lifecycle,
			waitSince = if pack.waitSince ~= nil then pack.waitSince else now,
			spawnCount = packSpawnCount(pack, indexed),
		})
	end
	local starts = FieldBudgetRules.selectStarts(views, hunters, liveAwakeCount(swarm), budget.engaged, now)
	local startSet: { [number]: boolean } = {}
	for _, packId in starts do
		startSet[packId] = true
	end
	for _, pack in swarm.packs do
		if startSet[pack.packId] == true then
			if pack.lifecycle == "Pending" then
				materializePack(pack, swarm, floorCfg, data, layout, map)
			elseif pack.lifecycle == "Sleeping" then
				pack.lifecycle = "Active"
			end
			pack.waitSince = nil
		end
	end
	indexed = mobById(swarm.mobs)
	for _, pack in swarm.packs do
		if pack.lifecycle == "Active" then
			if packAllGone(pack, indexed) then
				pack.lifecycle = "Cleared"
			elseif
				packAllIdle(pack, indexed) and allPlayersBeyond(players, pack.anchorX, pack.anchorZ, pack.sleepRadius)
			then
				pack.lifecycle = "Sleeping"
			end
		end
	end
end

local function pruneDeadMobs(swarm: FloorMobSwarmState, now: number)
	local kept: { FieldMobState } = {}
	for _, mob in swarm.mobs do
		local expired = not mob.alive
			and mob.respawnAt == nil
			and mob.deadAt ~= nil
			and isFinite(now)
			and (now - mob.deadAt) > DEAD_PRUNE_AFTER_SEC
		if not expired then
			table.insert(kept, mob)
		end
	end
	swarm.mobs = kept
end

function FieldMobDomain.rollMonsterDrops(
	monster: DungeonTableLoader.MonsterConfig,
	rng: () -> number
): MonsterDropResult
	local droppedEggIds: { number } = {}
	local droppedItems: { ItemDrop } = {}
	-- Normal field mobs grant Hunter EXP and Gold only; only mid-bosses (isElite) and floor bosses drop items.
	if monster.isBoss ~= true and monster.isElite ~= true then
		return {
			droppedEggIds = droppedEggIds,
			droppedItems = droppedItems,
		}
	end
	local eggChance = monster.eggDropChance
	if
		monster.isBoss == true
		and monster.eggDropId ~= nil
		and isFinite(eggChance)
		and eggChance > 0
		and rng() < eggChance
	then
		table.insert(droppedEggIds, monster.eggDropId)
	end
	local matDrops = monster.matDrops
	if matDrops ~= nil then
		for _, entry in matDrops do
			if isFinite(entry.chance) and entry.chance > 0 and rng() < entry.chance then
				addDrop(droppedItems, entry.itemId, rollCount(entry.minCount, entry.maxCount, rng))
			end
		end
	end
	return {
		droppedEggIds = droppedEggIds,
		droppedItems = droppedItems,
	}
end

local function attachRouteCache(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData
): FloorMobSwarmState
	resolveRouteCache(swarm, floorCfg, layoutForFloor(floorCfg, data))
	return swarm
end

function FieldMobDomain.createFloorSwarm(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData
): FloorMobSwarmState
	if floorCfg.lanePacks ~= nil and #floorCfg.lanePacks > 0 then
		return attachRouteCache(createLazySwarm(floorCfg, data), floorCfg, data)
	end
	return attachRouteCache(spawnFromPool(floorCfg, data, floorCfg.mobPool), floorCfg, data)
end

function FieldMobDomain.createCustomSwarm(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	customPool: { DungeonTableLoader.MobSpawnEntry }
): FloorMobSwarmState
	return attachRouteCache(spawnFromPool(floorCfg, data, customPool), floorCfg, data)
end

function FieldMobDomain.syncPartyHpMultiplier(swarm: FloorMobSwarmState, hpMultiplier: number): FloorMobSwarmState
	local mult = hpMultiplier
	if not isFinite(mult) or mult <= 0 then
		mult = 1
	end
	local nextSwarm = copySwarm(swarm)
	nextSwarm.hpMultiplier = mult
	for _, mob in nextSwarm.mobs do
		local newMaxHp = math.max(1, math.floor(mob.baseMaxHp * mult + 0.5))
		if mob.alive then
			local ratio = if mob.maxHp > 0 then mob.hp / mob.maxHp else 1
			mob.hp = math.clamp(math.floor(ratio * newMaxHp + 0.5), 1, newMaxHp)
		else
			mob.hp = 0
		end
		mob.maxHp = newMaxHp
	end
	return nextSwarm
end

function FieldMobDomain.stepSwarm(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	players: { FieldPlayerInput },
	now: number,
	dt: number,
	rng: () -> number
): (FloorMobSwarmState, { MobAttackEvent }, { MobProjectileEvent })
	local stepDt = if isFinite(dt) then math.clamp(dt, 0, 0.5) else 0
	local layout = layoutForFloor(floorCfg, data)
	local nextSwarm = copySwarm(swarm)
	local map, graph = resolveRouteCache(nextSwarm, floorCfg, layout)
	local attacks: { MobAttackEvent } = {}
	local projectileEvents: { MobProjectileEvent } = {}
	local partyBudget: FieldBudgetRules.PartyBudget? = nil
	if #nextSwarm.packs > 0 then
		partyBudget = FieldBudgetRules.forParty(FieldBudgetRules.uniqueCount(uniqueEligibleIds(players, layout)))
		updatePackLifecycles(nextSwarm, floorCfg, data, players, layout, map, now, partyBudget)
	end
	local sleeping = sleepingMobIds(nextSwarm)
	local routeRequested: { [number]: boolean } = {}
	local useLanes = #nextSwarm.packs > 0
	local packed: { [number]: boolean } = {}
	for _, pack in nextSwarm.packs do
		for _, mobId in pack.mobIds do
			packed[mobId] = true
		end
	end
	local profileCache: { [number]: DungeonTableLoader.MobCombatProfile } = {}
	local function profileFor(monsterId: number): DungeonTableLoader.MobCombatProfile
		local cached = profileCache[monsterId]
		if cached ~= nil then
			return cached
		end
		local resolved = combatProfile(data, monsterId)
		profileCache[monsterId] = resolved
		return resolved
	end
	-- Formation grants attack turns only. Never steer a waiting mob away from the hunter.
	local formation: { [number]: FieldFormationRules.Slot } = {}
	local secondRow: { [number]: boolean } = {}
	if #nextSwarm.packs > 0 then
		-- Acquire every target first. Index only first-row mobs at their native
		-- range, so a second row cannot qualify a third or depend on tick order.
		local fronts: { [number]: { FieldMobState } } = {}
		for _, mob in nextSwarm.mobs do
			if not mob.alive or sleeping[mob.mobId] then
				mob.engageWaitAt = nil
			elseif packed[mob.mobId] then
				local profile = profileFor(mob.monsterId)
				acquireTarget(mob, players, layout, map, rng, profile)
				local target = if mob.targetUserId then findPlayer(players, mob.targetUserId) else nil
				if
					target
					and FieldFormationRules.isMelee(profile.weaponId)
					and isEligible(target, layout)
					and distanceSquared(mob.x, mob.z, target.x, target.z) <= math.min(6.5, profile.attackRange) ^ 2
				then
					local front = fronts[target.userId]
					if not front then
						front = {}
						fronts[target.userId] = front
					end
					table.insert(front, mob)
				end
			end
		end
		local candidates: { FieldFormationRules.Candidate } = {}
		for _, mob in nextSwarm.mobs do
			if mob.alive and not sleeping[mob.mobId] and packed[mob.mobId] then
				local profile = profileFor(mob.monsterId)
				local target = if mob.targetUserId then findPlayer(players, mob.targetUserId) else nil
				if target then
					local winding = isWinding(mob, now)
					local range = finiteOr(profile.attackRange, 5.5)
					local dx, dz = mob.x - target.x, mob.z - target.z
					local distSq = dx * dx + dz * dz
					local dist = math.sqrt(distSq)
					if not winding and blockedSecondRow(mob, target, profile, dist, fronts[target.userId]) then
						secondRow[mob.mobId] = true
						range = meleeReach(profile)
					end
					local inRange = not winding
						and distSq <= range * range
						and isEligible(target, layout, isShooterProfile(profile))
					local eligible = inRange and isFinite(now) and now >= mob.attackCooldownEnd
					if not eligible or not isFinite(mob.engageWaitAt) then
						mob.engageWaitAt = nil
					end
					table.insert(candidates, {
						mobId = mob.mobId,
						targetId = target.userId,
						weaponId = profile.weaponId,
						distance = dist,
						range = range,
						wasAttacking = winding,
						bearing = if inRange then math.atan2(dx, dz) else 0,
						ready = eligible,
						waitSince = mob.engageWaitAt,
					})
				end
			end
		end
		formation = FieldFormationRules.plan(candidates)
	end

	local granted: { [number]: boolean }? = nil
	if useLanes then
		local budget = partyBudget :: FieldBudgetRules.PartyBudget
		local engagedCount = 0
		local reservedShots = 0
		local ready: { FieldBudgetRules.AttackCandidate } = {}
		for _, mob in nextSwarm.mobs do
			if mob.alive and sleeping[mob.mobId] ~= true then
				if holdsEngageSlot(mob, players, now) then
					engagedCount += 1
				end
				local profile = profileFor(mob.monsterId)
				if isShooterProfile(profile) and isWinding(mob, now) and not mob.attackHitResolved then
					reservedShots += 1
				end
				local winding = isWinding(mob, now)
				local target = if mob.targetUserId ~= nil then findPlayer(players, mob.targetUserId) else nil
				if not winding and target ~= nil and isEligible(target, layout, isShooterProfile(profile)) then
					local distSq = distanceSquared(mob.x, mob.z, target.x, target.z)
					local attackRange = if secondRow[mob.mobId]
						then meleeReach(profile)
						else finiteOr(profile.attackRange, 5.5)
					local slot = formation[mob.mobId]
					if
						distSq <= attackRange * attackRange
						and isFinite(now)
						and now >= mob.attackCooldownEnd
						and (slot == nil or slot.canStart)
					then
						table.insert(ready, {
							mobId = mob.mobId,
							distance = math.sqrt(distSq),
							waitSince = if mob.engageWaitAt ~= nil then mob.engageWaitAt else now,
							wantsShot = isShooterProfile(profile),
						})
					end
				end
			end
		end
		granted = FieldBudgetRules.grantAttacks(ready, engagedCount, reservedShots, #nextSwarm.projectiles, budget)
	end

	for _, mob in nextSwarm.mobs do
		if not mob.alive and mob.respawnAt ~= nil and isFinite(now) and now >= mob.respawnAt then
			mob.x = mob.homeX
			mob.z = mob.homeZ
			mob.hp = mob.maxHp
			mob.alive = true
			mob.state = "Idle"
			mob.respawnAt = nil
			mob.targetUserId = nil
			mob.attackHitAt = nil
			mob.attackEndAt = nil
			mob.attackHitResolved = false
			mob.deadAt = nil
			clearRouteProgress(mob)
		end

		if mob.alive and sleeping[mob.mobId] ~= true then
			local profile = profileFor(mob.monsterId)
			acquireTarget(mob, players, layout, map, rng, profile)
			local target = if mob.targetUserId ~= nil then findPlayer(players, mob.targetUserId) else nil
			local winding = mob.attackEndAt ~= nil and isFinite(now) and now < (mob.attackEndAt :: number)
			if winding then
				mob.state = "Attack"
				mob.engageWaitAt = nil
				if
					target ~= nil
					and isEligible(target, layout, isShooterProfile(profile))
					and not locksFacing(profile)
				then
					faceToward(mob, target.x, target.z)
				else
					mob.yawRad = math.atan2(mob.attackDirX, mob.attackDirZ)
				end
				if isChargeProfile(profile) and not mob.attackHitResolved and mob.attackHitAt ~= nil then
					local beforeHit = math.clamp((mob.attackHitAt :: number) - now + stepDt, 0, stepDt)
					advanceCharge(mob, profile, data, players, layout, map, beforeHit)
				end
				if
					not mob.attackHitResolved
					and mob.attackHitAt ~= nil
					and isFinite(now)
					and now >= (mob.attackHitAt :: number)
				then
					mob.attackHitResolved = true
					resolveAttackHit(nextSwarm, mob, players, layout, data, profile, now, attacks, projectileEvents)
				end
			elseif target ~= nil then
				local distSq = distanceSquared(mob.x, mob.z, target.x, target.z)
				local attackRange = if secondRow[mob.mobId]
					then meleeReach(profile)
					else finiteOr(profile.attackRange, 5.5)
				local slot = formation[mob.mobId]
				if isEligible(target, layout, isShooterProfile(profile)) and distSq <= attackRange * attackRange then
					storeAttackDir(mob, target.x, target.z)
					if
						isFinite(now)
						and now >= mob.attackCooldownEnd
						and (slot == nil or slot.canStart)
						and (granted == nil or granted[mob.mobId] == true)
					then
						mob.state = "Attack"
						mob.attackSeq = (mob.attackSeq + 1) % 256
						mob.attackCooldownEnd = now + profile.attackCooldownSec
						mob.attackHitAt = now + profile.hitTimingSec
						mob.attackHitResolved = false
						mob.chargeMoved = 0
						mob.engageWaitAt = nil
						if profile.hitTimingSec <= 0 then
							-- Instant-hit fallback ends the windup on this tick so cooldown waits stay Chase.
							mob.attackEndAt = now
						else
							mob.attackEndAt = now + profile.attackDurationSec
						end
						if profile.hitTimingSec <= 0 then
							mob.attackHitResolved = true
							resolveAttackHit(
								nextSwarm,
								mob,
								players,
								layout,
								data,
								profile,
								now,
								attacks,
								projectileEvents
							)
						end
					elseif granted ~= nil and isFinite(now) and now >= mob.attackCooldownEnd then
						if mob.engageWaitAt == nil and isFinite(now) then
							mob.engageWaitAt = now
						end
						clearRouteProgress(mob)
						mob.state = "Chase"
					else
						mob.engageWaitAt = nil
						mob.state = if profile.hitTimingSec <= 0 then "Chase" else "Idle"
					end
				else
					if isEligible(target, layout, isShooterProfile(profile)) or distSq > SAFE_FOLLOW_DISTANCE ^ 2 then
						local goalX, goalZ = target.x, target.z
						-- Approach the hunter through the terrain graph until in weapon range.
						noteRouteIntent(mob, goalX, goalZ)
						local px, pz = routeToward(mob, map, graph, goalX, goalZ, useLanes)
						noteRouteRequest(mob, px, pz)
						routeRequested[mob.mobId] = true
						moveToward(mob, px, pz, stepDt, profile.moveSpeed)
					else
						faceToward(mob, target.x, target.z)
					end
					mob.state = "Chase"
				end
			else
				mob.targetUserId = nil
				noteRouteIntent(mob, mob.homeX, mob.homeZ)
				local hx, hz = routeToward(mob, map, graph, mob.homeX, mob.homeZ, useLanes)
				noteRouteRequest(mob, hx, hz)
				routeRequested[mob.mobId] = true
				moveToward(mob, hx, hz, stepDt, profile.moveSpeed)
				if distanceSquared(mob.x, mob.z, mob.homeX, mob.homeZ) <= HOME_IDLE_DISTANCE ^ 2 then
					mob.x = mob.homeX
					mob.z = mob.homeZ
					mob.state = "Idle"
					clearRouteProgress(mob)
					routeRequested[mob.mobId] = nil
				else
					mob.state = "Chase"
				end
			end
		end
	end

	separateAlive(nextSwarm.mobs, sleeping)
	local eligiblePlayers: { MobCollisionRules.PlayerCircle } = {}
	local protectedPlayers: { MobCollisionRules.PlayerCircle } = {}
	local rangedProtected: { MobCollisionRules.PlayerCircle } = {}
	local rangedEligible: { MobCollisionRules.PlayerCircle } = {}
	for _, player in players do
		local eligible = isEligible(player, layout)
		if eligible or canPursue(player, layout, map) then
			local circle = { x = player.x, z = player.z, alive = true }
			table.insert(if eligible then eligiblePlayers else protectedPlayers, circle)
			table.insert(if isEligible(player, layout, true) then rangedEligible else rangedProtected, circle)
		end
		if #eligiblePlayers + #protectedPlayers >= 4 then
			break
		end
	end
	for _, mob in nextSwarm.mobs do
		if mob.alive and sleeping[mob.mobId] ~= true then
			local profile = profileFor(mob.monsterId)
			local ranged = isShooterProfile(profile)
			local exposed = if ranged then rangedEligible else eligiblePlayers
			local protected = if ranged then rangedProtected else protectedPlayers
			if #exposed > 0 then
				local mobRadius = bodyRadius(data, mob.monsterId, profile)
				mob.x, mob.z = MobCollisionRules.resolveMobAgainstPlayers(mob.x, mob.z, mobRadius, exposed)
			end
			if #protected > 0 then
				mob.x, mob.z = MobCollisionRules.resolveMobAgainstPlayers(
					mob.x,
					mob.z,
					SAFE_FOLLOW_DISTANCE - MobCollisionRules.PLAYER_RADIUS,
					protected
				)
			end
			clampAliveMob(mob, layout)
			clampMobToLand(mob, map, layout)
			if routeRequested[mob.mobId] == true then
				updateRouteProgress(mob, stepDt)
			end
		end
	end
	stepProjectiles(nextSwarm, players, layout, now, attacks, projectileEvents)
	pruneDeadMobs(nextSwarm, now)
	return nextSwarm, attacks, projectileEvents
end

function FieldMobDomain.applyPlayerCleave(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	cmd: CleaveCommand,
	now: number,
	rng: () -> number
): CleaveOutcome
	if
		not isFinite(cmd.attackerX)
		or not isFinite(cmd.attackerZ)
		or not isFinite(cmd.dirX)
		or not isFinite(cmd.dirZ)
		or not isFinite(cmd.range)
		or not isFinite(cmd.damage)
		or not isFinite(cmd.halfAngleDeg)
		or cmd.range <= 0
		or cmd.damage <= 0
	then
		return emptyCleave(swarm)
	end

	local shape: DungeonLayoutRules.TelegraphShape = if cmd.halfAngleDeg >= 180 then "Circle" else "Cone"
	local spec: DungeonLayoutRules.TelegraphSpec = {
		patternCode = "Cleave",
		shape = shape,
		radius = cmd.range,
		length = cmd.range,
		width = cmd.range,
		halfAngleDeg = cmd.halfAngleDeg,
	}

	local nextSwarm = copySwarm(swarm)
	type Candidate = {
		index: number,
		distance: number,
		mobId: number,
	}
	local candidates: { Candidate } = {}
	for index, mob in nextSwarm.mobs do
		if mob.alive then
			local inside = DungeonLayoutRules.isPointInTelegraph(
				cmd.attackerX,
				cmd.attackerZ,
				cmd.dirX,
				cmd.dirZ,
				mob.x,
				mob.z,
				spec
			)
			if inside then
				table.insert(candidates, {
					index = index,
					distance = math.sqrt(distanceSquared(cmd.attackerX, cmd.attackerZ, mob.x, mob.z)),
					mobId = mob.mobId,
				})
			end
		end
	end
	table.sort(candidates, function(a: Candidate, b: Candidate): boolean
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return a.mobId < b.mobId
	end)

	local cap = DEFAULT_MAX_TARGETS
	if cmd.maxTargets ~= nil and isFinite(cmd.maxTargets) then
		cap = math.max(0, math.floor(cmd.maxTargets))
	end

	local hits: { MobHitEntry } = {}
	local killedCount = 0
	local totalHpLost = 0
	local totalHunterExp = 0
	local totalGoldDrop = 0
	local droppedEggIds: { number } = {}
	local droppedItems: { ItemDrop } = {}
	local stamp = if isFinite(now) then now else 0
	local respawnSec = if isFinite(floorCfg.mobRespawnSec) then floorCfg.mobRespawnSec else 0
	local limit = math.min(cap, #candidates)
	local eliteMult = 1
	if cmd.eliteDamageMult ~= nil and isFinite(cmd.eliteDamageMult) and cmd.eliteDamageMult > 0 then
		eliteMult = cmd.eliteDamageMult
	end
	for hitIndex = 1, limit do
		local chosen = candidates[hitIndex]
		local mob = nextSwarm.mobs[chosen.index]
		local appliedDamage = if mob.isElite == true then cmd.damage * eliteMult else cmd.damage
		if not isFinite(appliedDamage) or appliedDamage < 0 then
			appliedDamage = cmd.damage
		end
		local previousHp = mob.hp
		local hpLost = 0
		if isFinite(previousHp) and previousHp > 0 and isFinite(appliedDamage) and appliedDamage > 0 then
			hpLost = math.min(previousHp, appliedDamage)
		end
		totalHpLost += hpLost
		mob.hp = previousHp - appliedDamage
		local killed = mob.hp <= 0
		if killed then
			mob.hp = 0
			mob.alive = false
			mob.state = "Dead"
			mob.targetUserId = nil
			mob.engageWaitAt = nil
			clearRouteProgress(mob)
			if respawnSec > 0 then
				mob.respawnAt = stamp + respawnSec
			else
				mob.respawnAt = nil
			end
			mob.attackHitAt = nil
			mob.attackEndAt = nil
			mob.attackHitResolved = true
			mob.deadAt = stamp
			killedCount += 1
			local monster = data.monstersById[mob.monsterId]
			if monster ~= nil then
				if isFinite(monster.hunterExp) then
					totalHunterExp += monster.hunterExp
				end
				if isFinite(monster.goldDrop) and monster.goldDrop > 0 then
					totalGoldDrop = BigNumberRules.add(totalGoldDrop, monster.goldDrop)
				end
				local rolled = FieldMobDomain.rollMonsterDrops(monster, rng)
				for _, eggId in rolled.droppedEggIds do
					table.insert(droppedEggIds, eggId)
				end
				for _, item in rolled.droppedItems do
					addDrop(droppedItems, item.itemId, item.count)
				end
			end
		end
		table.insert(hits, {
			mobId = mob.mobId,
			monsterId = mob.monsterId,
			x = mob.x,
			y = mob.y,
			z = mob.z,
			appliedDamage = appliedDamage,
			hpLost = hpLost,
			killed = killed,
			isElite = mob.isElite == true,
		})
	end

	local chainUserId = cmd.userId
	if #hits > 0 and type(chainUserId) == "number" and isFinite(chainUserId) and chainUserId ~= 0 then
		local aggroSq = FieldMobDomain.PACK_AGGRO_RADIUS_STUDS * FieldMobDomain.PACK_AGGRO_RADIUS_STUDS
		for _, hit in hits do
			for _, mob in nextSwarm.mobs do
				if mob.alive and mob.targetUserId == nil then
					if distanceSquared(mob.x, mob.z, hit.x, hit.z) <= aggroSq then
						mob.targetUserId = chainUserId
						if mob.state == "Idle" then
							mob.state = "Chase"
						end
					end
				end
			end
		end
	end

	return {
		nextSwarm = nextSwarm,
		hits = hits,
		killedCount = killedCount,
		totalHpLost = totalHpLost,
		totalHunterExp = totalHunterExp,
		totalGoldDrop = totalGoldDrop,
		droppedEggIds = droppedEggIds,
		droppedItems = droppedItems,
	}
end

function FieldMobDomain.toMotionEntries(
	swarm: FloorMobSwarmState,
	now: number?,
	deadGraceSec: number?
): { MobMotionCodec.MobMotionEntry }
	local entries: { MobMotionCodec.MobMotionEntry } = {}
	local omitDead = now ~= nil and deadGraceSec ~= nil and isFinite(now) and isFinite(deadGraceSec)
	local sleeping = if swarm.packs ~= nil then sleepingMobIds(swarm) else {}
	for _, mob in swarm.mobs do
		if sleeping[mob.mobId] == true then
			continue
		end
		if
			omitDead
			and not mob.alive
			and mob.deadAt ~= nil
			and (now :: number) - mob.deadAt > (deadGraceSec :: number)
		then
			continue
		end
		local hpRatio = if mob.alive and mob.maxHp > 0 then mob.hp / mob.maxHp else 0
		local attackSeq = 0
		if isFinite(mob.attackSeq) then
			attackSeq = math.clamp(math.floor(mob.attackSeq), 0, 255)
		end
		table.insert(entries, {
			mobId = mob.mobId,
			monsterId = mob.monsterId,
			x = mob.x,
			y = mob.y,
			z = mob.z,
			yawRad = mob.yawRad,
			hpRatio = hpRatio,
			state = mob.state,
			attackSeq = attackSeq,
		})
	end
	return entries
end

return FieldMobDomain
