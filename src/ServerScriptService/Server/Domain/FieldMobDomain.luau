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
	expiresAt: number,
}

export type FloorMobSwarmState = {
	floor: number,
	hpMultiplier: number,
	mobs: { FieldMobState },
	projectiles: { MobProjectileState },
	nextProjectileId: number,
	packs: { MobPackState },
	nextMobId: number,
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
	kind: "Spawn" | "Hit" | "Expire",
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
	}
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
		nextProjectileId = nextProjectileId,
		packs = packs,
		nextMobId = nextMobId,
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

local function isEligible(player: FieldPlayerInput, layout: DungeonLayoutRules.FloorLayout): boolean
	if player.alive ~= true then
		return false
	end
	if not isFinite(player.x) or not isFinite(player.z) then
		return false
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
	aggroRadius: number
)
	local currentId = mob.targetUserId
	if currentId ~= nil then
		local current = findPlayer(players, currentId)
		if current ~= nil and canPursue(current, layout, map) then
			return
		end
	end

	mob.targetUserId = nil
	local candidates: { TargetSelectionRules.TargetCandidate } = {}
	local aggro = if isFinite(aggroRadius) and aggroRadius > 0 then aggroRadius else AGGRO_RADIUS
	local aggroSq = aggro * aggro
	for _, player in players do
		if isEligible(player, layout) and LegoTerrainRules.isWalkablePoint(player.x, player.z, map) then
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

local function inMeleeCone(
	mob: FieldMobState,
	target: FieldPlayerInput,
	profile: DungeonTableLoader.MobCombatProfile
): boolean
	local dx = target.x - mob.x
	local dz = target.z - mob.z
	local distSq = dx * dx + dz * dz
	if distSq <= POINT_BLANK_STUDS * POINT_BLANK_STUDS then
		return true
	end
	local reach = profile.attackRange + profile.hitRadius * 0.5
	if not isFinite(reach) or reach < 0 then
		reach = 0
	end
	if distSq > reach * reach then
		return false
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
	local halfAngle = if isFinite(profile.hitAngleDeg) then profile.hitAngleDeg * 0.5 else 0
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

	if #swarm.projectiles >= FieldMobDomain.MAX_ACTIVE_PROJECTILES then
		local oldest = table.remove(swarm.projectiles, 1)
		if oldest ~= nil then
			emitProjectileEvent(projectileEvents, "Expire", oldest, nil)
		end
	end

	local speed = if isFinite(profile.projectileSpeed) then profile.projectileSpeed else 0
	local maxRange = if isFinite(profile.projectileMaxRange) and profile.projectileMaxRange > 0
		then profile.projectileMaxRange
		else 0
	local proj: MobProjectileState = {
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
		expiresAt = now + (maxRange / math.max(1, speed)) + 0.25,
	}
	swarm.nextProjectileId += 1
	table.insert(swarm.projectiles, proj)
	emitProjectileEvent(projectileEvents, "Spawn", proj, if target ~= nil then target.userId else nil)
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
	if profile.attackMode == "Projectile" then
		local liveTarget = if target ~= nil and isEligible(target, layout) then target else nil
		spawnProjectile(swarm, mob, liveTarget, profile, damage, now, projectileEvents)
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

local function stepProjectiles(
	swarm: FloorMobSwarmState,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	now: number,
	stepDt: number,
	attacks: { MobAttackEvent },
	projectileEvents: { MobProjectileEvent }
)
	local remaining: { MobProjectileState } = {}
	local limit = layout.sizeStuds * 0.5 - DECK_WALL_PADDING
	for _, proj in swarm.projectiles do
		proj.x += proj.vx * stepDt
		proj.z += proj.vz * stepDt
		local speed = math.sqrt(proj.vx * proj.vx + proj.vz * proj.vz)
		proj.traveled += speed * stepDt

		local hitPlayer: FieldPlayerInput? = nil
		local hitReach = (if isFinite(proj.radius) then proj.radius else 0) + PROJECTILE_HIT_PAD
		local hitSq = hitReach * hitReach
		for _, player in players do
			if isEligible(player, layout) then
				if distanceSquared(proj.x, proj.z, player.x, player.z) <= hitSq then
					hitPlayer = player
					break
				end
			end
		end

		if hitPlayer ~= nil then
			table.insert(attacks, {
				mobId = proj.mobId,
				monsterId = proj.monsterId,
				targetUserId = hitPlayer.userId,
				damage = proj.damage,
			})
			emitProjectileEvent(projectileEvents, "Hit", proj, hitPlayer.userId)
		else
			local outsideWall = isFinite(limit) and (math.abs(proj.x) > limit or math.abs(proj.z) > limit)
			local expired = (proj.traveled * proj.traveled >= proj.maxDistSq)
				or (isFinite(now) and now >= proj.expiresAt)
				or outsideWall
				or DungeonLayoutRules.isInsideBossArena(proj.x, proj.z, layout)
			if expired then
				emitProjectileEvent(projectileEvents, "Expire", proj, nil)
			else
				table.insert(remaining, proj)
			end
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
	local slot = 0
	local radius = FieldMobDomain.PACK_RADIUS_STUDS
	for _, entry in pack.spawns do
		local monster = data.monstersById[entry.monsterId]
		if monster ~= nil and entry.count > 0 then
			local count = math.floor(entry.count)
			for _spawn = 1, count do
				slot += 1
				local home = placePackMob(pack.anchorX, pack.anchorZ, slot, total, layout, radius)
				local homeX, homeZ = clampLanePoint(home.x, home.z, map, layout, pack.lane)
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

local function updatePackLifecycles(
	swarm: FloorMobSwarmState,
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	map: LegoTerrainRules.DungeonWalkableMap
)
	for _, pack in swarm.packs do
		if pack.lifecycle == "Pending" and anyPlayerWithin(players, pack.anchorX, pack.anchorZ, pack.triggerRadius) then
			materializePack(pack, swarm, floorCfg, data, layout, map)
		end
		if pack.lifecycle == "Active" then
			local indexed = mobById(swarm.mobs)
			if packAllGone(pack, indexed) then
				pack.lifecycle = "Cleared"
			elseif
				packAllIdle(pack, indexed) and allPlayersBeyond(players, pack.anchorX, pack.anchorZ, pack.sleepRadius)
			then
				pack.lifecycle = "Sleeping"
			end
		elseif
			pack.lifecycle == "Sleeping" and anyPlayerWithin(players, pack.anchorX, pack.anchorZ, pack.triggerRadius)
		then
			pack.lifecycle = "Active"
		end
	end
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

function FieldMobDomain.createFloorSwarm(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData
): FloorMobSwarmState
	if floorCfg.lanePacks ~= nil and #floorCfg.lanePacks > 0 then
		return createLazySwarm(floorCfg, data)
	end
	return spawnFromPool(floorCfg, data, floorCfg.mobPool)
end

function FieldMobDomain.createCustomSwarm(
	floorCfg: DungeonTableLoader.FloorConfig,
	data: DungeonTableLoader.LoadedDungeonData,
	customPool: { DungeonTableLoader.MobSpawnEntry }
): FloorMobSwarmState
	return spawnFromPool(floorCfg, data, customPool)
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
	local map = walkableMapFor(floorCfg, layout)
	local nextSwarm = copySwarm(swarm)
	local attacks: { MobAttackEvent } = {}
	local projectileEvents: { MobProjectileEvent } = {}
	updatePackLifecycles(nextSwarm, floorCfg, data, players, layout, map)
	local sleeping = sleepingMobIds(nextSwarm)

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
		end

		if mob.alive and sleeping[mob.mobId] ~= true then
			local profile = combatProfile(data, mob.monsterId)
			acquireTarget(mob, players, layout, map, rng, profile.aggroRadius)
			local target = if mob.targetUserId ~= nil then findPlayer(players, mob.targetUserId) else nil
			local winding = mob.attackEndAt ~= nil and isFinite(now) and now < (mob.attackEndAt :: number)
			if winding then
				mob.state = "Attack"
				if target ~= nil and isEligible(target, layout) then
					faceToward(mob, target.x, target.z)
				else
					mob.yawRad = math.atan2(mob.attackDirX, mob.attackDirZ)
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
				local attackRange = if isFinite(profile.attackRange) then profile.attackRange else 5.5
				if isEligible(target, layout) and distSq <= attackRange * attackRange then
					storeAttackDir(mob, target.x, target.z)
					if isFinite(now) and now >= mob.attackCooldownEnd then
						mob.state = "Attack"
						mob.attackSeq = (mob.attackSeq + 1) % 256
						mob.attackCooldownEnd = now + profile.attackCooldownSec
						mob.attackHitAt = now + profile.hitTimingSec
						mob.attackHitResolved = false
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
					elseif profile.hitTimingSec <= 0 then
						mob.state = "Chase"
					else
						mob.state = "Idle"
					end
				else
					if isEligible(target, layout) or distSq > SAFE_FOLLOW_DISTANCE ^ 2 then
						local px, pz = FieldRouteRules.nextPoint(map, mob.x, mob.z, target.x, target.z)
						moveToward(mob, px, pz, stepDt, profile.moveSpeed)
					else
						faceToward(mob, target.x, target.z)
					end
					mob.state = "Chase"
				end
			else
				mob.targetUserId = nil
				local hx, hz = FieldRouteRules.nextPoint(map, mob.x, mob.z, mob.homeX, mob.homeZ)
				moveToward(mob, hx, hz, stepDt, profile.moveSpeed)
				if distanceSquared(mob.x, mob.z, mob.homeX, mob.homeZ) <= HOME_IDLE_DISTANCE ^ 2 then
					mob.x = mob.homeX
					mob.z = mob.homeZ
					mob.state = "Idle"
				else
					mob.state = "Chase"
				end
			end
		end
	end

	separateAlive(nextSwarm.mobs, sleeping)
	local eligiblePlayers: { MobCollisionRules.PlayerCircle } = {}
	local protectedPlayers: { MobCollisionRules.PlayerCircle } = {}
	for _, player in players do
		if isEligible(player, layout) then
			table.insert(eligiblePlayers, { x = player.x, z = player.z, alive = true })
		elseif canPursue(player, layout, map) then
			table.insert(protectedPlayers, { x = player.x, z = player.z, alive = true })
		end
		if #eligiblePlayers + #protectedPlayers >= 4 then
			break
		end
	end
	if #eligiblePlayers > 0 then
		for _, mob in nextSwarm.mobs do
			if mob.alive and sleeping[mob.mobId] ~= true then
				local profile = combatProfile(data, mob.monsterId)
				local monster = data.monstersById[mob.monsterId]
				local mobRadius = MobCollisionRules.resolveMobCollisionRadius(
					nil,
					if monster ~= nil then monster.headHitHeightStuds else nil
				)
				local attackRange = if isFinite(profile.attackRange) then profile.attackRange else 5.5
				mobRadius = math.min(mobRadius, math.max(0.8, attackRange - MobCollisionRules.PLAYER_RADIUS - 0.5))
				mob.x, mob.z = MobCollisionRules.resolveMobAgainstPlayers(mob.x, mob.z, mobRadius, eligiblePlayers)
			end
		end
	end
	for _, mob in nextSwarm.mobs do
		if mob.alive and sleeping[mob.mobId] ~= true then
			if #protectedPlayers > 0 then
				mob.x, mob.z = MobCollisionRules.resolveMobAgainstPlayers(
					mob.x,
					mob.z,
					SAFE_FOLLOW_DISTANCE - MobCollisionRules.PLAYER_RADIUS,
					protectedPlayers
				)
			end
			clampAliveMob(mob, layout)
			clampMobToLand(mob, map, layout)
		end
	end
	stepProjectiles(nextSwarm, players, layout, now, stepDt, attacks, projectileEvents)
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
