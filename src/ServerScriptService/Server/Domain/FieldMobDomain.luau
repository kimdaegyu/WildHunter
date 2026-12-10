--!strict
-- Pure B1F–B15F field swarm: spawn, leash chase, separation, cleave, and drops.
-- Inputs are never mutated. Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local gameRoot = if script then script.Parent.Parent.Parent.Parent :: any else nil
local rulesFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Rules else nil
local configFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Config else nil
local utilFolder = if gameRoot then gameRoot.ReplicatedStorage.Shared.Util else nil

local DungeonLayoutRules = if rulesFolder
	then require(rulesFolder.DungeonLayoutRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local BigNumberRules = if rulesFolder
	then require(rulesFolder.BigNumberRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/BigNumberRules")
local TargetSelectionRules = if rulesFolder
	then require(rulesFolder.TargetSelectionRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/TargetSelectionRules")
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
}

export type FloorMobSwarmState = {
	floor: number,
	hpMultiplier: number,
	mobs: { FieldMobState },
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
	killed: boolean,
}

export type CleaveOutcome = {
	nextSwarm: FloorMobSwarmState,
	hits: { MobHitEntry },
	killedCount: number,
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

local AGGRO_RADIUS = 55
local LEASH_RADIUS = 85
local MOB_MOVE_SPEED = 11
local SEPARATION_RADIUS = 4.5
local ATTACK_RANGE = 5.5
local ATTACK_COOLDOWN_SEC = 1.4
local DEFAULT_MAX_TARGETS = 8
local ARENA_EXCLUSION_PADDING = 10
local DECK_WALL_PADDING = 10
local ENTRANCE_CLEARANCE = 18
local HOME_IDLE_DISTANCE = 1.5
local TARGET_PROFILE: TargetSelectionRules.TargetWeightProfile = {
	baseWeight = 10,
	threatWeight = 0,
	distWeight = 2,
	maxRange = AGGRO_RADIUS,
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function copyMob(mob: FieldMobState): FieldMobState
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
	}
end

local function copySwarm(swarm: FloorMobSwarmState): FloorMobSwarmState
	local mobs: { FieldMobState } = {}
	for _, mob in swarm.mobs do
		table.insert(mobs, copyMob(mob))
	end
	return {
		floor = swarm.floor,
		hpMultiplier = swarm.hpMultiplier,
		mobs = mobs,
	}
end

local function emptyCleave(swarm: FloorMobSwarmState): CleaveOutcome
	return {
		nextSwarm = copySwarm(swarm),
		hits = {},
		killedCount = 0,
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

local function moveToward(mob: FieldMobState, targetX: number, targetZ: number, dt: number): number
	local dx = targetX - mob.x
	local dz = targetZ - mob.z
	local distSq = dx * dx + dz * dz
	if distSq <= 1e-8 then
		return 0
	end
	local dist = math.sqrt(distSq)
	local travel = math.min(MOB_MOVE_SPEED * dt, dist)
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

local function separateAlive(mobs: { FieldMobState })
	local alive: { FieldMobState } = {}
	for _, mob in mobs do
		if mob.alive then
			table.insert(alive, mob)
		end
	end
	local reach = SEPARATION_RADIUS * SEPARATION_RADIUS
	for i = 1, #alive - 1 do
		for j = i + 1, #alive do
			local left = alive[i]
			local right = alive[j]
			local dx = right.x - left.x
			local dz = right.z - left.z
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
				left.x -= nx * push
				left.z -= nz * push
				right.x += nx * push
				right.z += nz * push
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

local function withinLeash(mob: FieldMobState, player: FieldPlayerInput): boolean
	return distanceSquared(player.x, player.z, mob.homeX, mob.homeZ) <= LEASH_RADIUS * LEASH_RADIUS
end

local function acquireTarget(
	mob: FieldMobState,
	players: { FieldPlayerInput },
	layout: DungeonLayoutRules.FloorLayout,
	rng: () -> number
)
	local currentId = mob.targetUserId
	if currentId ~= nil then
		local current = findPlayer(players, currentId)
		if current ~= nil and isEligible(current, layout) and withinLeash(mob, current) then
			return
		end
	end

	mob.targetUserId = nil
	local candidates: { TargetSelectionRules.TargetCandidate } = {}
	local aggroSq = AGGRO_RADIUS * AGGRO_RADIUS
	for _, player in players do
		if isEligible(player, layout) and withinLeash(mob, player) then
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
	mob.targetUserId = TargetSelectionRules.selectTarget(candidates, TARGET_PROFILE, rng)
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

function FieldMobDomain.rollMonsterDrops(
	monster: DungeonTableLoader.MonsterConfig,
	rng: () -> number
): MonsterDropResult
	local droppedEggIds: { number } = {}
	local droppedItems: { ItemDrop } = {}
	local eggChance = monster.eggDropChance
	if monster.eggDropId ~= nil and isFinite(eggChance) and eggChance > 0 and rng() < eggChance then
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
	local layout = DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds)
	local monsterIds: { number } = {}
	for _, entry in floorCfg.mobPool do
		if data.monstersById[entry.monsterId] ~= nil and entry.count > 0 then
			local count = math.floor(entry.count)
			for _spawn = 1, count do
				table.insert(monsterIds, entry.monsterId)
			end
		end
	end

	local homes = collectHomes(layout, #monsterIds)
	local homeCount = #homes
	local mobs: { FieldMobState } = {}
	for index, monsterId in monsterIds do
		local monster = data.monstersById[monsterId]
		local home = if homeCount > 0 then homes[((index - 1) % homeCount) + 1] else { x = 0, z = 0 }
		local baseHp = if monster ~= nil then monster.baseHp else 1
		table.insert(mobs, {
			mobId = index,
			monsterId = monsterId,
			homeX = home.x,
			homeZ = home.z,
			x = home.x,
			y = floorCfg.originY + 3,
			z = home.z,
			yawRad = 0,
			hp = baseHp,
			maxHp = baseHp,
			baseMaxHp = baseHp,
			alive = true,
			respawnAt = nil,
			targetUserId = nil,
			attackCooldownEnd = 0,
			state = "Idle",
		})
	end

	return {
		floor = floorCfg.floor,
		hpMultiplier = 1,
		mobs = mobs,
	}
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
): (FloorMobSwarmState, { MobAttackEvent })
	local stepDt = if isFinite(dt) then math.clamp(dt, 0, 0.5) else 0
	local layout = DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds)
	local nextSwarm = copySwarm(swarm)
	local attacks: { MobAttackEvent } = {}

	for _, mob in nextSwarm.mobs do
		if not mob.alive and mob.respawnAt ~= nil and isFinite(now) and now >= mob.respawnAt then
			mob.x = mob.homeX
			mob.z = mob.homeZ
			mob.hp = mob.maxHp
			mob.alive = true
			mob.state = "Idle"
			mob.respawnAt = nil
			mob.targetUserId = nil
		end

		if mob.alive then
			acquireTarget(mob, players, layout, rng)
			local target = if mob.targetUserId ~= nil then findPlayer(players, mob.targetUserId) else nil
			if target ~= nil and isEligible(target, layout) then
				local distSq = distanceSquared(mob.x, mob.z, target.x, target.z)
				if distSq <= ATTACK_RANGE * ATTACK_RANGE then
					faceToward(mob, target.x, target.z)
					if isFinite(now) and now >= mob.attackCooldownEnd then
						mob.state = "Attack"
						mob.attackCooldownEnd = now + ATTACK_COOLDOWN_SEC
						local monster = data.monstersById[mob.monsterId]
						local damage = if monster ~= nil and isFinite(monster.baseDamage) then monster.baseDamage else 0
						table.insert(attacks, {
							mobId = mob.mobId,
							monsterId = mob.monsterId,
							targetUserId = target.userId,
							damage = damage,
						})
					else
						mob.state = "Chase"
					end
				else
					moveToward(mob, target.x, target.z, stepDt)
					mob.state = "Chase"
				end
			else
				mob.targetUserId = nil
				local homeDist = moveToward(mob, mob.homeX, mob.homeZ, stepDt)
				if homeDist <= HOME_IDLE_DISTANCE then
					mob.x = mob.homeX
					mob.z = mob.homeZ
					mob.state = "Idle"
				else
					mob.state = "Chase"
				end
			end
		end
	end

	separateAlive(nextSwarm.mobs)
	for _, mob in nextSwarm.mobs do
		if mob.alive then
			clampAliveMob(mob, layout)
		end
	end
	return nextSwarm, attacks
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
	local totalHunterExp = 0
	local totalGoldDrop = 0
	local droppedEggIds: { number } = {}
	local droppedItems: { ItemDrop } = {}
	local stamp = if isFinite(now) then now else 0
	local respawnSec = if isFinite(floorCfg.mobRespawnSec) then floorCfg.mobRespawnSec else 0
	local limit = math.min(cap, #candidates)
	for hitIndex = 1, limit do
		local chosen = candidates[hitIndex]
		local mob = nextSwarm.mobs[chosen.index]
		local previousHp = mob.hp
		mob.hp = previousHp - cmd.damage
		local killed = mob.hp <= 0
		if killed then
			mob.hp = 0
			mob.alive = false
			mob.state = "Dead"
			mob.targetUserId = nil
			mob.respawnAt = stamp + respawnSec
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
			appliedDamage = cmd.damage,
			killed = killed,
		})
	end

	return {
		nextSwarm = nextSwarm,
		hits = hits,
		killedCount = killedCount,
		totalHunterExp = totalHunterExp,
		totalGoldDrop = totalGoldDrop,
		droppedEggIds = droppedEggIds,
		droppedItems = droppedItems,
	}
end

function FieldMobDomain.toMotionEntries(swarm: FloorMobSwarmState): { MobMotionCodec.MobMotionEntry }
	local entries: { MobMotionCodec.MobMotionEntry } = {}
	for _, mob in swarm.mobs do
		local hpRatio = if mob.alive and mob.maxHp > 0 then mob.hp / mob.maxHp else 0
		table.insert(entries, {
			mobId = mob.mobId,
			monsterId = mob.monsterId,
			x = mob.x,
			y = mob.y,
			z = mob.z,
			yawRad = mob.yawRad,
			hpRatio = hpRatio,
			state = mob.state,
		})
	end
	return entries
end

return FieldMobDomain
