--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local MobCollisionRules = require("../../src/ReplicatedStorage/Shared/Rules/MobCollisionRules")
local MobMotionCodec = require("../../src/ReplicatedStorage/Shared/Util/MobMotionCodec")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData(includeWeapons: boolean?)
	local tables: DungeonTableLoader.DungeonTablesInput = {
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	}
	if includeWeapons ~= false then
		tables.mobWeapons = readRows("MobWeaponDataSheet.txt")
	end
	return DungeonTableLoader.build(tables)
end

local function cloneSwarm(swarm)
	local mobs = {}
	for _, mob in swarm.mobs do
		local copy = {}
		for key, value in mob do
			copy[key] = value
		end
		table.insert(mobs, copy)
	end
	local projectiles = {}
	if swarm.projectiles ~= nil then
		for _, proj in swarm.projectiles do
			local copy = {}
			for key, value in proj do
				copy[key] = value
			end
			table.insert(projectiles, copy)
		end
	end
	local packs = {}
	if swarm.packs ~= nil then
		for _, pack in swarm.packs do
			local spawns = {}
			for _, entry in pack.spawns do
				table.insert(spawns, {
					monsterId = entry.monsterId,
					count = entry.count,
				})
			end
			local mobIds = {}
			for _, mobId in pack.mobIds do
				table.insert(mobIds, mobId)
			end
			table.insert(packs, {
				packId = pack.packId,
				lane = pack.lane,
				anchorX = pack.anchorX,
				anchorZ = pack.anchorZ,
				triggerRadius = pack.triggerRadius,
				sleepRadius = pack.sleepRadius,
				spawns = spawns,
				lifecycle = pack.lifecycle,
				mobIds = mobIds,
			})
		end
	end
	return {
		floor = swarm.floor,
		hpMultiplier = swarm.hpMultiplier,
		mobs = mobs,
		projectiles = projectiles,
		nextProjectileId = swarm.nextProjectileId,
		packs = packs,
		nextMobId = swarm.nextMobId,
		routeGraph = swarm.routeGraph,
		routeMap = swarm.routeMap,
		routeFloor = swarm.routeFloor,
	}
end

local function findMob(swarm, mobId: number)
	for _, mob in swarm.mobs do
		if mob.mobId == mobId then
			return mob
		end
	end
	error("missing mob " .. tostring(mobId))
end

local function zeroRng(): number
	return 0
end

local function scriptedRng(values: { number }): () -> number
	local cursor = 1
	return function(): number
		local sample = values[cursor]
		cursor += 1
		if sample == nil then
			return 0
		end
		return sample
	end
end

local function withResolveCount(base)
	local counts = { total = 0, byId = {} :: { [number]: number } }
	local wrapped = {}
	for id, monster in base.monstersById do
		local src = monster
		wrapped[id] = setmetatable({}, {
			__index = function(_, key)
				if key == "attackSpeedMult" then
					counts.total += 1
					counts.byId[id] = (counts.byId[id] or 0) + 1
				end
				return src[key]
			end,
		})
	end
	local cloned = table.clone(base)
	cloned.monstersById = wrapped
	return cloned, counts
end

local function isolate(swarm, mobIds: { number }, x: number, z: number)
	local copy = cloneSwarm(swarm)
	local slot = 0
	for _, mob in copy.mobs do
		local selected = false
		for _, mobId in mobIds do
			if mob.mobId == mobId then
				selected = true
			end
		end
		if selected then
			slot += 1
			mob.alive = true
			mob.hp = mob.maxHp
			mob.state = "Idle"
			mob.targetUserId = nil
			mob.attackCooldownEnd = 0
			mob.respawnAt = nil
			mob.x = x + (slot - 1) * 30
			mob.z = z
			mob.homeX = mob.x
			mob.homeZ = mob.z
		else
			mob.alive = false
			mob.hp = 0
			mob.state = "Dead"
			mob.targetUserId = nil
			mob.respawnAt = nil
		end
	end
	return copy
end

return function(t: any)
	local assert = t.assert
	local data = loadData()
	local sheetFloor = data.floorList[1]
	local floorCfg = table.clone(sheetFloor)
	floorCfg.lanePacks = {}
	floorCfg.mobRespawnSec = 5
	local layout = DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds, {
		bossArenaDiameter = floorCfg.bossArenaDiameter,
		portalToBossDist = floorCfg.portalToBossDist,
	})

	t.test(
		"pursues an acquired hunter past the old home leash and around a warp banner without hitting in safety",
		function()
			local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
			swarm.mobs = { swarm.mobs[1] }
			local mob = swarm.mobs[1]
			local z = layout.dungeonEntrance.z
			mob.x, mob.z, mob.homeX, mob.homeZ = -16, z - 113, -16, z - 113
			local target = { userId = 42, x = -16, z = z - 105, alive = true }
			swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, { target }, 1, 0.1, zeroRng)
			assert.equal(swarm.mobs[1].targetUserId, 42)
			target.z = z - 4
			for i = 1, 140 do
				local step, hits =
					FieldMobDomain.stepSwarm(swarm, floorCfg, data, { target }, 1 + i * 0.1, 0.1, zeroRng)
				swarm = step
				local m = swarm.mobs[1]
				assert.equal(m.targetUserId, 42)
				assert.truthy((m.x - target.x) ^ 2 + (m.z - target.z) ^ 2 >= 36 - 1e-5, "safe pursuit standoff")
				assert.equal(#hits, 0)
				assert.truthy(math.abs(m.x + 16) > 2 or math.abs(m.z - (z - 12)) > 1.2, "crossed flag base")
			end
			assert.truthy(swarm.mobs[1].z > z - 11)
			target.z = z - 26
			swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, { target }, 16, 0.1, zeroRng)
			assert.equal(swarm.mobs[1].targetUserId, 42)
			for _, player in
				{
					{ userId = 42, x = 0, z = layout.bossArenaCenter.z, alive = true },
					{ userId = 42, x = 0, z = z - 28, alive = false },
					{ userId = 42, x = 0 / 0, z = z - 28, alive = true },
				}
			do
				local cleared = FieldMobDomain.stepSwarm(swarm, floorCfg, data, { player }, 17, 0.1, zeroRng)
				assert.equal(cleared.mobs[1].targetUserId, nil)
			end
		end
	)

	t.test("chases across the start bridge and finds the same crossing on return", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		swarm.mobs = { swarm.mobs[1] }
		local mob = swarm.mobs[1]
		mob.x, mob.z, mob.homeX, mob.homeZ = 0, 130, 0, 130
		mob.targetUserId = 42
		local players = { { userId = 42, x = 150, z = 140, alive = true } }
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, floorCfg.layoutVariant, false)
		for i = 1, 400 do
			if i == 201 then
				assert.truthy(swarm.mobs[1].x > 125)
				players = {}
			end
			swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, i * 0.2, 0.2, zeroRng)
			local m = swarm.mobs[1]
			assert.truthy(LegoTerrainRules.isWalkablePoint(m.x, m.z, map, 2))
		end
		assert.near(swarm.mobs[1].x, 0, 0.01)
		assert.near(swarm.mobs[1].z, 130, 0.01)
	end)

	t.test("arrival protection prevents new aggro and damage despite a nearby idle pack", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local mob = swarm.mobs[1]
		swarm.mobs = { mob }
		local z = layout.dungeonEntrance.z
		mob.homeX, mob.homeZ, mob.x, mob.z = 0, z - 24, 0, z - 24
		local nextSwarm, hits = FieldMobDomain.stepSwarm(
			swarm,
			floorCfg,
			data,
			{ { userId = 64, x = 0, z = z - 20, alive = true } },
			1,
			0.1,
			zeroRng
		)
		assert.equal(nextSwarm.mobs[1].targetUserId, nil)
		assert.equal(#hits, 0)
		assert.truthy(nextSwarm.mobs[1].z <= z - 26)
	end)

	t.test("pursuit crosses both banks and the stepping islands on all 15 floors", function()
		for _, row in data.floorList do
			local cfg = table.clone(row)
			cfg.lanePacks = {}
			local map = LegoTerrainRules.computeDungeonWalkableMap(
				DungeonLayoutRules.computeFloorLayout(cfg.floor, cfg.originY, data.dungeonSizeStuds, {
					bossArenaDiameter = cfg.bossArenaDiameter,
					portalToBossDist = cfg.portalToBossDist,
					arenaShape = cfg.arenaShape,
				}),
				cfg.layoutVariant,
				false
			)
			for _, side in { -1, 1 } do
				local swarm = FieldMobDomain.createFloorSwarm(cfg, data)
				local mob = swarm.mobs[1]
				swarm.mobs = { mob }
				mob.x, mob.z, mob.homeX, mob.homeZ = 0, 60, 0, 60
				mob.targetUserId = 42
				local target = { userId = 42, x = 150 * side, z = 0, alive = true }
				for step = 1, 300 do
					swarm = FieldMobDomain.stepSwarm(swarm, cfg, data, { target }, step * 0.25, 0.25, zeroRng)
					local m = swarm.mobs[1]
					assert.equal(m.targetUserId, 42)
					assert.truthy(LegoTerrainRules.isWalkablePoint(m.x, m.z, map, 2))
					if math.abs(m.x - target.x) < 25 and math.abs(m.z - target.z) < 25 then
						break
					end
				end
				local m = swarm.mobs[1]
				assert.truthy(
					math.abs(m.x - target.x) < 25 and math.abs(m.z - target.z) < 25,
					string.format("B%d at %.1f %.1f", cfg.floor, m.x, m.z)
				)
			end
		end
	end)

	t.test("spawns the B1F mob pool inside the field and skips unknown monsters", function()
		local poolSnapshot = {
			{ monsterId = floorCfg.mobPool[1].monsterId, count = floorCfg.mobPool[1].count },
			{ monsterId = floorCfg.mobPool[2].monsterId, count = floorCfg.mobPool[2].count },
			{ monsterId = floorCfg.mobPool[3].monsterId, count = floorCfg.mobPool[3].count },
		}
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		assert.equal(#floorCfg.mobPool, 3)
		assert.equal(floorCfg.mobPool[1].monsterId, poolSnapshot[1].monsterId)
		assert.equal(floorCfg.mobPool[1].count, poolSnapshot[1].count)
		assert.equal(floorCfg.mobPool[2].count, poolSnapshot[2].count)
		assert.equal(floorCfg.mobPool[3].count, poolSnapshot[3].count)

		assert.equal(swarm.floor, 1)
		assert.equal(swarm.hpMultiplier, 1)
		assert.equal(#swarm.mobs, 16)
		local limit = layout.sizeStuds * 0.5 - 10
		local minArena = layout.bossArenaRadius + 10
		local entrance = layout.dungeonEntrance
		for index, mob in swarm.mobs do
			assert.equal(mob.mobId, index)
			local expectedId = if index <= 6 then 1 elseif index <= 12 then 2 else 3
			local expectedHp = if expectedId == 1 then 113 elseif expectedId == 2 then 203 else 338
			assert.equal(mob.monsterId, expectedId)
			assert.equal(mob.hp, mob.maxHp)
			assert.equal(mob.maxHp, mob.baseMaxHp)
			assert.equal(mob.baseMaxHp, expectedHp)
			assert.truthy(mob.alive)
			assert.equal(mob.state, "Idle")
			assert.equal(mob.y, floorCfg.originY + 3)
			assert.equal(mob.targetUserId, nil)
			assert.equal(mob.respawnAt, nil)
			assert.truthy(math.abs(mob.x) <= limit)
			assert.truthy(math.abs(mob.z) <= limit)
			local arenaDx = mob.x - layout.bossArenaCenter.x
			local arenaDz = mob.z - layout.bossArenaCenter.z
			assert.truthy(arenaDx * arenaDx + arenaDz * arenaDz >= minArena * minArena)
			local entranceDx = mob.x - entrance.x
			local entranceDz = mob.z - entrance.z
			assert.truthy(entranceDx * entranceDx + entranceDz * entranceDz >= 18 * 18)
			assert.falsy(DungeonLayoutRules.isInsideBossArena(mob.x, mob.z, layout))
		end

		local custom = {
			floor = floorCfg.floor,
			nameKey = floorCfg.nameKey,
			unlockHunterLv = floorCfg.unlockHunterLv,
			originY = floorCfg.originY,
			maxPlayers = floorCfg.maxPlayers,
			mobPool = {
				{ monsterId = 999, count = 5 },
				{ monsterId = 1, count = 2 },
				{ monsterId = 2, count = 0 },
			},
			mobRespawnSec = floorCfg.mobRespawnSec,
			bossMonsterId = floorCfg.bossMonsterId,
			bossRespawnSec = floorCfg.bossRespawnSec,
			hpMults = floorCfg.hpMults,
		}
		local skipped = FieldMobDomain.createFloorSwarm(custom, data)
		assert.equal(#skipped.mobs, 2)
		assert.equal(skipped.mobs[1].mobId, 1)
		assert.equal(skipped.mobs[2].mobId, 2)
		assert.equal(skipped.mobs[1].monsterId, 1)
		assert.equal(skipped.mobs[2].monsterId, 1)
	end)

	t.test("scales living HP with the party multiplier and leaves dead mobs at zero", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local before = cloneSwarm(swarm)
		local moss = swarm.mobs[1]
		local wounded = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, data, {
			userId = 1,
			attackerX = moss.x,
			attackerZ = moss.z,
			dirX = 0,
			dirZ = 1,
			range = 1,
			halfAngleDeg = 180,
			damage = 60,
			maxTargets = 1,
		}, 10, zeroRng)
		assert.deepEqual(swarm, before)
		assert.equal(#wounded.hits, 1)
		assert.equal(wounded.hits[1].mobId, 1)
		assert.equal(wounded.hits[1].appliedDamage, 60)
		assert.equal(wounded.hits[1].hpLost, 60)
		assert.equal(wounded.totalHpLost, 60)
		assert.falsy(wounded.hits[1].killed)
		assert.equal(wounded.nextSwarm.mobs[1].hp, 53)
		assert.equal(wounded.totalHunterExp, 0)
		assert.equal(#wounded.droppedEggIds, 0)
		assert.equal(#wounded.droppedItems, 0)

		local stalker = wounded.nextSwarm.mobs[16]
		local killed = FieldMobDomain.applyPlayerCleave(wounded.nextSwarm, floorCfg, data, {
			userId = 1,
			attackerX = stalker.x,
			attackerZ = stalker.z,
			dirX = 0,
			dirZ = 1,
			range = 1,
			halfAngleDeg = 180,
			damage = 9999,
			maxTargets = 1,
		}, 10, zeroRng)
		assert.truthy(killed.hits[1].killed)
		assert.equal(killed.nextSwarm.mobs[16].hp, 0)
		assert.falsy(killed.nextSwarm.mobs[16].alive)

		local killedBefore = cloneSwarm(killed.nextSwarm)
		local scaled = FieldMobDomain.syncPartyHpMultiplier(killed.nextSwarm, 1.7)
		assert.equal(scaled.hpMultiplier, 1.7)
		assert.equal(scaled.mobs[1].maxHp, 192)
		assert.equal(scaled.mobs[1].hp, 90)
		assert.equal(scaled.mobs[1].baseMaxHp, 113)
		assert.equal(scaled.mobs[2].maxHp, 192)
		assert.equal(scaled.mobs[2].hp, 192)
		assert.equal(scaled.mobs[16].hp, 0)
		assert.equal(scaled.mobs[16].maxHp, 575)
		assert.equal(scaled.mobs[16].baseMaxHp, 338)
		assert.falsy(scaled.mobs[16].alive)

		local scaledBefore = cloneSwarm(scaled)
		local restored = FieldMobDomain.syncPartyHpMultiplier(scaled, 1)
		assert.equal(restored.hpMultiplier, 1)
		assert.equal(restored.mobs[1].maxHp, 113)
		assert.equal(restored.mobs[1].hp, 53)
		assert.equal(restored.mobs[16].hp, 0)
		assert.equal(restored.mobs[16].maxHp, 338)
		assert.deepEqual(killed.nextSwarm, killedBefore)
		assert.deepEqual(scaled, scaledBefore)

		local nanScaled = FieldMobDomain.syncPartyHpMultiplier(swarm, 0 / 0)
		local zeroScaled = FieldMobDomain.syncPartyHpMultiplier(swarm, 0)
		local negativeScaled = FieldMobDomain.syncPartyHpMultiplier(swarm, -3)
		local infiniteScaled = FieldMobDomain.syncPartyHpMultiplier(swarm, math.huge)
		assert.equal(nanScaled.hpMultiplier, 1)
		assert.equal(zeroScaled.hpMultiplier, 1)
		assert.equal(negativeScaled.hpMultiplier, 1)
		assert.equal(infiniteScaled.hpMultiplier, 1)
		assert.equal(nanScaled.mobs[1].hp, 113)
		assert.equal(nanScaled.mobs[1].maxHp, 113)
		assert.deepEqual(swarm, before)
	end)

	t.test("chases field players, attacks on cooldown, separates, respawns, and ignores the boss arena", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local chase = isolate(swarm, { 1 }, 180, 180)
		local chaseBefore = cloneSwarm(chase)
		local player = { userId = 4, x = 180, z = 160, alive = true }
		assert.falsy(DungeonLayoutRules.isInsideBossArena(player.x, player.z, layout))
		local chased, chaseEvents = FieldMobDomain.stepSwarm(chase, floorCfg, data, { player }, 20, 0.5, zeroRng)
		assert.deepEqual(chase, chaseBefore)
		assert.equal(#chaseEvents, 0)
		local chasing = findMob(chased, 1)
		local remain = math.sqrt((chasing.x - player.x) ^ 2 + (chasing.z - player.z) ^ 2)
		assert.near(remain, 14.5, 1e-3)
		assert.equal(chasing.state, "Chase")
		assert.near(chasing.yawRad, math.pi, 1e-4)

		local clampedDtSwarm = isolate(swarm, { 1 }, 180, 180)
		local farPlayer = { userId = 4, x = 180, z = 150, alive = true }
		local clamped, _ = FieldMobDomain.stepSwarm(clampedDtSwarm, floorCfg, data, { farPlayer }, 20, 5, zeroRng)
		local clampedMob = findMob(clamped, 1)
		assert.near(math.abs(clampedMob.z - farPlayer.z), 24.5, 1e-3)
		local frozen, _ = FieldMobDomain.stepSwarm(clampedDtSwarm, floorCfg, data, { farPlayer }, 20, 0 / 0, zeroRng)
		assert.equal(findMob(frozen, 1).z, 180)

		local attacker = isolate(swarm, { 1 }, 180, 180)
		local melee = { userId = 8, x = 183, z = 180, alive = true }
		local swinging, swingEvents = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { melee }, 50, 0.5, zeroRng)
		assert.equal(#swingEvents, 0)
		local swingingMob = findMob(swinging, 1)
		assert.equal(swingingMob.state, "Attack")
		assert.equal(swingingMob.attackSeq, 1)
		assert.equal(swingingMob.x, 180)
		assert.equal(swingingMob.z, 180)
		assert.equal(swingingMob.attackCooldownEnd, 51.4)
		assert.near(swingingMob.attackHitAt, 50.34, 1e-9)
		local hitSwarm, hitEvents = FieldMobDomain.stepSwarm(swinging, floorCfg, data, { melee }, 50.34, 0.34, zeroRng)
		assert.equal(#hitEvents, 1)
		assert.equal(hitEvents[1].mobId, 1)
		assert.equal(hitEvents[1].monsterId, 1)
		assert.equal(hitEvents[1].targetUserId, 8)
		assert.equal(hitEvents[1].damage, 8)
		local cooling, coolingEvents =
			FieldMobDomain.stepSwarm(hitSwarm, floorCfg, data, { melee }, 50.5, 0.16, zeroRng)
		assert.equal(#coolingEvents, 0)
		assert.equal(findMob(cooling, 1).attackCooldownEnd, 51.4)
		assert.equal(findMob(cooling, 1).state, "Attack")
		local recovered, recoveredEvents =
			FieldMobDomain.stepSwarm(cooling, floorCfg, data, { melee }, 50.72, 0.22, zeroRng)
		assert.equal(#recoveredEvents, 0)
		assert.equal(findMob(recovered, 1).state, "Idle")
		local swingingAgain, againEvents =
			FieldMobDomain.stepSwarm(recovered, floorCfg, data, { melee }, 51.4, 0, zeroRng)
		assert.equal(#againEvents, 0)
		assert.equal(findMob(swingingAgain, 1).state, "Attack")
		assert.equal(findMob(swingingAgain, 1).attackSeq, 2)
		local secondHit, secondEvents =
			FieldMobDomain.stepSwarm(swingingAgain, floorCfg, data, { melee }, 51.74, 0.34, zeroRng)
		assert.equal(#secondEvents, 1)
		assert.equal(findMob(secondHit, 1).state, "Attack")

		local legacyData = loadData(false)
		local legacyAttacker = isolate(swarm, { 1 }, 180, 180)
		local instant, instantEvents =
			FieldMobDomain.stepSwarm(legacyAttacker, floorCfg, legacyData, { melee }, 50, 0.5, zeroRng)
		assert.equal(#instantEvents, 1)
		assert.equal(instantEvents[1].damage, 8)
		assert.equal(findMob(instant, 1).state, "Attack")
		assert.equal(findMob(instant, 1).attackCooldownEnd, 51.4)
		local legacyCooling, legacyCoolingEvents =
			FieldMobDomain.stepSwarm(instant, floorCfg, legacyData, { melee }, 50.5, 0.5, zeroRng)
		assert.equal(#legacyCoolingEvents, 0)
		assert.equal(findMob(legacyCooling, 1).state, "Chase")
		local legacyAgain, legacyAgainEvents =
			FieldMobDomain.stepSwarm(legacyCooling, floorCfg, legacyData, { melee }, 51.4, 0, zeroRng)
		assert.equal(#legacyAgainEvents, 1)
		assert.equal(findMob(legacyAgain, 1).state, "Attack")

		local stacked = cloneSwarm(swarm)
		for _, mob in stacked.mobs do
			mob.alive = false
			mob.hp = 0
			mob.state = "Dead"
			mob.targetUserId = nil
		end
		for _, mobId in { 1, 2 } do
			local mob = findMob(stacked, mobId)
			mob.alive = true
			mob.hp = mob.maxHp
			mob.state = "Idle"
			mob.x = 180
			mob.z = 180
			mob.homeX = 180
			mob.homeZ = 180
		end
		local stackedBefore = cloneSwarm(stacked)
		local separated, _ = FieldMobDomain.stepSwarm(stacked, floorCfg, data, {}, 1, 0, zeroRng)
		assert.deepEqual(stacked, stackedBefore)
		local left = findMob(separated, 1)
		local right = findMob(separated, 2)
		local gap = math.sqrt((left.x - right.x) ^ 2 + (left.z - right.z) ^ 2)
		assert.near(gap, 4.5, 1e-3)

		local trapped = isolate(swarm, { 1 }, layout.bossArenaCenter.x, layout.bossArenaCenter.z)
		local pushed, _ = FieldMobDomain.stepSwarm(trapped, floorCfg, data, {}, 1, 0, zeroRng)
		local escaped = findMob(pushed, 1)
		local escapeDx = escaped.x - layout.bossArenaCenter.x
		local escapeDz = escaped.z - layout.bossArenaCenter.z
		local exclusion = layout.bossArenaRadius + 10
		assert.truthy(escapeDx * escapeDx + escapeDz * escapeDz >= exclusion * exclusion - 1e-3)
		assert.truthy(math.abs(escaped.x) <= layout.sizeStuds * 0.5 - 10)
		assert.truthy(math.abs(escaped.z) <= layout.sizeStuds * 0.5 - 10)
		assert.falsy(DungeonLayoutRules.isInsideBossArena(escaped.x, escaped.z, layout))

		local exclusionRadius = layout.bossArenaRadius + 10
		local guardX = layout.bossArenaCenter.x
		local guardZ = layout.bossArenaCenter.z + exclusionRadius
		local guard = isolate(swarm, { 1 }, guardX, guardZ)
		local inwardX = layout.bossArenaCenter.x
		local inwardZ = layout.bossArenaCenter.z + (layout.bossArenaRadius - 4)
		assert.truthy(DungeonLayoutRules.isInsideBossArena(inwardX, inwardZ, layout))
		local gapToPlayer = math.sqrt((guardX - inwardX) ^ 2 + (guardZ - inwardZ) ^ 2)
		assert.truthy(gapToPlayer <= 55)
		local arenaBefore = cloneSwarm(guard)
		local ignored, ignoredEvents = FieldMobDomain.stepSwarm(guard, floorCfg, data, {
			{ userId = 3, x = inwardX, z = inwardZ, alive = true },
		}, 5, 0.5, zeroRng)
		assert.equal(#ignoredEvents, 0)
		assert.deepEqual(guard, arenaBefore)
		assert.deepEqual(ignored, guard)

		local waiting = isolate(swarm, { 1 }, 180, 180)
		local corpse = findMob(waiting, 1)
		corpse.alive = false
		corpse.hp = 0
		corpse.state = "Dead"
		corpse.x = 0
		corpse.z = 0
		corpse.respawnAt = 105
		local waitingBefore = cloneSwarm(waiting)
		local early, earlyEvents = FieldMobDomain.stepSwarm(waiting, floorCfg, data, {}, 104.9, 0.5, zeroRng)
		assert.deepEqual(waiting, waitingBefore)
		assert.equal(#earlyEvents, 0)
		assert.falsy(findMob(early, 1).alive)
		assert.equal(findMob(early, 1).x, 0)
		assert.equal(findMob(early, 1).z, 0)
		local revived, _ = FieldMobDomain.stepSwarm(waiting, floorCfg, data, {}, 105, 0.5, zeroRng)
		local revivedMob = findMob(revived, 1)
		assert.truthy(revivedMob.alive)
		assert.equal(revivedMob.hp, revivedMob.maxHp)
		assert.equal(revivedMob.x, 180)
		assert.equal(revivedMob.z, 180)
		assert.equal(revivedMob.state, "Idle")
		assert.equal(revivedMob.respawnAt, nil)
		assert.equal(revivedMob.targetUserId, nil)
	end)

	t.test("cleaves mobs inside the cone, caps targets, and rolls kill drops", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local placed = cloneSwarm(swarm)
		for _, mob in placed.mobs do
			mob.alive = false
			mob.hp = 0
			mob.state = "Dead"
			mob.targetUserId = nil
		end
		local spots = {
			{ mobId = 1, x = 8, z = 0, alive = true },
			{ mobId = 2, x = 16, z = 2, alive = true },
			{ mobId = 3, x = 24, z = 0, alive = true },
			{ mobId = 4, x = 10, z = 10, alive = true },
			{ mobId = 5, x = -12, z = 0, alive = true },
			{ mobId = 6, x = 4, z = 0, alive = false },
		}
		for _, spot in spots do
			local mob = findMob(placed, spot.mobId)
			mob.x = spot.x
			mob.z = spot.z
			mob.homeX = spot.x
			mob.homeZ = spot.z
			mob.y = -497
			if spot.alive then
				mob.alive = true
				mob.hp = mob.maxHp
				mob.state = "Idle"
			end
		end
		local placedBefore = cloneSwarm(placed)
		local cleaved = FieldMobDomain.applyPlayerCleave(placed, floorCfg, data, {
			userId = 1,
			attackerX = 0,
			attackerZ = 0,
			dirX = 1,
			dirZ = 0,
			range = 30,
			halfAngleDeg = 20,
			damage = 10,
			maxTargets = 2,
		}, 30, zeroRng)
		assert.deepEqual(placed, placedBefore)
		assert.equal(#cleaved.hits, 2)
		assert.equal(cleaved.hits[1].mobId, 1)
		assert.equal(cleaved.hits[2].mobId, 2)
		assert.equal(cleaved.killedCount, 0)
		assert.equal(findMob(cleaved.nextSwarm, 1).hp, 103)
		assert.equal(findMob(cleaved.nextSwarm, 2).hp, 103)
		assert.equal(findMob(cleaved.nextSwarm, 3).hp, 113)
		assert.equal(findMob(cleaved.nextSwarm, 4).hp, 113)
		assert.equal(findMob(cleaved.nextSwarm, 5).hp, 113)
		assert.equal(findMob(cleaved.nextSwarm, 6).hp, 0)
		assert.falsy(findMob(cleaved.nextSwarm, 6).alive)

		local tied = cloneSwarm(placed)
		findMob(tied, 1).x = 12
		findMob(tied, 1).z = 0
		findMob(tied, 2).x = 12
		findMob(tied, 2).z = 0
		findMob(tied, 3).alive = false
		local tieHit = FieldMobDomain.applyPlayerCleave(tied, floorCfg, data, {
			userId = 1,
			attackerX = 0,
			attackerZ = 0,
			dirX = 1,
			dirZ = 0,
			range = 30,
			halfAngleDeg = 20,
			damage = 5,
			maxTargets = 1,
		}, 30, zeroRng)
		assert.equal(#tieHit.hits, 1)
		assert.equal(tieHit.hits[1].mobId, 1)

		local moss = isolate(swarm, { 1 }, 40, 40)
		local mossBefore = cloneSwarm(moss)
		local failed = FieldMobDomain.applyPlayerCleave(moss, floorCfg, data, {
			userId = 1,
			attackerX = 40,
			attackerZ = 40,
			dirX = 0,
			dirZ = 1,
			range = 4,
			halfAngleDeg = 180,
			damage = 500,
			maxTargets = 4,
		}, 80, scriptedRng({ 0.5, 0.9 }))
		assert.deepEqual(moss, mossBefore)
		assert.equal(failed.killedCount, 1)
		assert.equal(failed.totalHunterExp, 10)
		assert.equal(#failed.droppedEggIds, 0)
		-- Normal field monsters drop no items (EXP + Gold only).
		assert.deepEqual(failed.droppedItems, {})
		assert.equal(findMob(failed.nextSwarm, 1).state, "Dead")
		assert.equal(findMob(failed.nextSwarm, 1).respawnAt, 85)
		assert.equal(findMob(failed.nextSwarm, 1).hp, 0)

		local rewarded = FieldMobDomain.applyPlayerCleave(moss, floorCfg, data, {
			userId = 1,
			attackerX = 40,
			attackerZ = 40,
			dirX = 0,
			dirZ = 1,
			range = 4,
			halfAngleDeg = 180,
			damage = 500,
		}, 80, scriptedRng({ 0.01, 0.01, 0.99 }))
		assert.equal(#rewarded.hits, 1)
		assert.equal(rewarded.hits[1].appliedDamage, 500)
		assert.equal(rewarded.hits[1].hpLost, findMob(moss, 1).hp)
		assert.equal(rewarded.totalHpLost, findMob(moss, 1).hp)
		assert.truthy(rewarded.hits[1].killed)
		assert.equal(rewarded.totalHunterExp, 10)
		assert.deepEqual(rewarded.droppedEggIds, {})
		assert.deepEqual(rewarded.droppedItems, {})

		-- Mid-bosses (Elites) drop materials when cleaved.
		local eliteSwarm = FieldMobDomain.createCustomSwarm(floorCfg, data, {
			{ monsterId = 11, count = 1 },
			{ monsterId = 12, count = 1 },
		})
		local elites = isolate(eliteSwarm, { 1, 2 }, 0, 50)
		local looted = FieldMobDomain.applyPlayerCleave(elites, floorCfg, data, {
			userId = 2,
			attackerX = 0,
			attackerZ = 50,
			dirX = 1,
			dirZ = 0,
			range = 40,
			halfAngleDeg = 180,
			damage = 5000,
			maxTargets = 8,
		}, 90, zeroRng)
		assert.equal(looted.killedCount, 2)
		assert.equal(looted.totalHunterExp, 350)
		assert.deepEqual(looted.droppedEggIds, {})
		assert.deepEqual(looted.droppedItems, {
			{ itemId = 101, count = 5 },
			{ itemId = 102, count = 3 },
		})
		assert.equal(looted.hits[1].mobId, 1)
		assert.equal(looted.hits[2].mobId, 2)

		local fresh = cloneSwarm(swarm)
		local rejected = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, data, {
			userId = 1,
			attackerX = 0 / 0,
			attackerZ = 0,
			dirX = 1,
			dirZ = 0,
			range = 10,
			halfAngleDeg = 180,
			damage = 10,
		}, 1, zeroRng)
		assert.equal(#rejected.hits, 0)
		assert.equal(rejected.killedCount, 0)
		local zeroRange = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, data, {
			userId = 1,
			attackerX = 0,
			attackerZ = 0,
			dirX = 1,
			dirZ = 0,
			range = 0,
			halfAngleDeg = 45,
			damage = -5,
		}, 1, zeroRng)
		assert.equal(#zeroRange.hits, 0)
		assert.deepEqual(swarm, fresh)
	end)

	t.test("roundtrips motion entries through the compact codec", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local sample = cloneSwarm(swarm)
		sample.mobs[1].hp = 56.5
		sample.mobs[1].yawRad = math.rad(33)
		sample.mobs[2].alive = false
		sample.mobs[2].hp = 0
		sample.mobs[2].state = "Dead"
		sample.mobs[3].state = "Chase"
		sample.mobs[4].state = "Attack"
		local entries = FieldMobDomain.toMotionEntries(sample)
		assert.equal(#entries, #sample.mobs)
		assert.near(entries[1].hpRatio, 0.5, 1e-6)
		assert.equal(entries[1].state, "Idle")
		assert.equal(entries[2].hpRatio, 0)
		assert.equal(entries[2].state, "Dead")
		assert.equal(entries[3].state, "Chase")
		assert.equal(entries[4].state, "Attack")
		assert.equal(entries[1].y, sample.mobs[1].y)
		assert.equal(entries[1].attackSeq, 0)
		sample.mobs[1].attackSeq = 7
		sample.mobs[1].deadAt = 10
		sample.mobs[2].deadAt = 8
		local liveEntries = FieldMobDomain.toMotionEntries(sample)
		assert.equal(#liveEntries, #sample.mobs)
		assert.equal(liveEntries[1].attackSeq, 7)
		local pruned = FieldMobDomain.toMotionEntries(sample, 10.5, 2)
		assert.equal(#pruned, #sample.mobs - 1)
		local foundDead = false
		for _, entry in pruned do
			if entry.mobId == 2 then
				foundDead = true
			end
		end
		assert.falsy(foundDead)

		local packet = MobMotionCodec.encode(sample.floor, 12.25, entries)
		assert.equal(buffer.len(packet), 16 + 24 * #entries)
		local floor, serverTime, decoded = MobMotionCodec.decode(packet)
		assert.equal(floor, 1)
		assert.equal(serverTime, 12.25)
		assert.equal(#decoded, #entries)
		for index, source in entries do
			local back = decoded[index]
			assert.equal(back.mobId, source.mobId)
			assert.equal(back.monsterId, source.monsterId)
			assert.equal(back.x, source.x)
			assert.equal(back.y, source.y)
			assert.equal(back.z, source.z)
			assert.equal(back.state, source.state)
			local yawDelta = math.deg(back.yawRad - source.yawRad)
			yawDelta = (yawDelta + 180) % 360 - 180
			assert.truthy(math.abs(yawDelta) <= 0.01)
			assert.near(back.hpRatio, source.hpRatio, 1 / 65535 + 1e-6)
		end
	end)

	t.test("rolls AshWyvern drops from the shared helper without mutating the monster", function()
		local wyvern = data.monstersById[101]
		local drops = wyvern.matDrops
		local eggDropId = wyvern.eggDropId
		local eggDropChance = wyvern.eggDropChance
		local firstMin = drops[1].minCount
		local firstMax = drops[1].maxCount
		local low = FieldMobDomain.rollMonsterDrops(wyvern, function()
			return 0
		end)
		assert.deepEqual(low.droppedEggIds, { 505 })
		assert.deepEqual(low.droppedItems, {
			{ itemId = 101, count = 5 },
			{ itemId = 102, count = 3 },
			{ itemId = 105, count = 1 },
		})
		local high = FieldMobDomain.rollMonsterDrops(wyvern, function()
			return 0.9375
		end)
		assert.deepEqual(high.droppedEggIds, { 505 })
		assert.deepEqual(high.droppedItems, {
			{ itemId = 101, count = 8 },
		})
		local guaranteed = FieldMobDomain.rollMonsterDrops(wyvern, function()
			return 0.999999
		end)
		assert.equal(wyvern.isBoss, true)
		assert.equal(wyvern.eggDropChance, 1)
		assert.deepEqual(guaranteed.droppedEggIds, { 505 })
		assert.equal(wyvern.eggDropId, eggDropId)
		assert.equal(wyvern.eggDropChance, eggDropChance)
		assert.equal(wyvern.matDrops, drops)
		assert.equal(drops[1].minCount, firstMin)
		assert.equal(drops[1].maxCount, firstMax)
		assert.equal(drops[2].itemId, 102)
		assert.equal(drops[3].itemId, 105)

		local synthetic = {
			id = 900,
			nameKey = "Test.Monster",
			isBoss = false,
			isElite = true,
			baseHp = 10,
			baseDamage = 1,
			hunterExp = 1,
			stunThreshold = 0,
			knockdownThreshold = 0,
			eggDropId = nil,
			eggDropChance = 1,
			matDrops = {
				{ itemId = 101, minCount = 2, maxCount = 2, chance = 0 },
				{ itemId = 102, minCount = 4, maxCount = 4, chance = 1 },
				{ itemId = 102, minCount = 1, maxCount = 1, chance = 1 },
				{ itemId = 101, minCount = 3, maxCount = 1, chance = 1 },
			},
			prefabName = "Test",
		}
		local calls = 0
		local rolled = FieldMobDomain.rollMonsterDrops(synthetic, function()
			calls += 1
			return 0
		end)
		assert.equal(calls, 6)
		assert.equal(#rolled.droppedEggIds, 0)
		assert.deepEqual(rolled.droppedItems, {
			{ itemId = 102, count = 5 },
			{ itemId = 101, count = 1 },
		})
		assert.equal(synthetic.eggDropId, nil)
		assert.equal(synthetic.matDrops[1].chance, 0)
		assert.equal(synthetic.matDrops[2].minCount, 4)
		assert.equal(synthetic.matDrops[2].maxCount, 4)
		assert.equal(synthetic.matDrops[4].minCount, 3)
		assert.equal(synthetic.matDrops[4].maxCount, 1)

		-- Normal field monsters (neither boss nor elite/mid-boss) never drop items or cages even if matDrops is set.
		local normalWithDrops = {
			id = 904,
			nameKey = "Test.NormalDrops",
			isBoss = false,
			isElite = false,
			baseHp = 10,
			baseDamage = 1,
			hunterExp = 1,
			stunThreshold = 0,
			knockdownThreshold = 0,
			eggDropId = 501,
			eggDropChance = 1,
			matDrops = {
				{ itemId = 101, minCount = 1, maxCount = 3, chance = 1 },
			},
			prefabName = "Test",
		}
		local normalDropsRoll = FieldMobDomain.rollMonsterDrops(normalWithDrops, function()
			return 0
		end)
		assert.equal(#normalDropsRoll.droppedEggIds, 0)
		assert.equal(#normalDropsRoll.droppedItems, 0)

		-- Real normal field monsters in MonsterDataSheet have no MatDrops; elites & bosses keep theirs.
		assert.equal(#data.monstersById[1].matDrops, 0)
		assert.truthy(#data.monstersById[11].matDrops > 0)
		assert.truthy(#data.monstersById[101].matDrops > 0)

		local normalWithEgg = {
			id = 901,
			nameKey = "Test.Normal",
			isBoss = false,
			baseHp = 10,
			baseDamage = 1,
			hunterExp = 1,
			stunThreshold = 0,
			knockdownThreshold = 0,
			eggDropId = 501,
			eggDropChance = 1,
			matDrops = {},
			prefabName = "Test",
		}
		local eliteWithEgg = {
			id = 902,
			nameKey = "Test.Elite",
			isBoss = false,
			baseHp = 10,
			baseDamage = 1,
			hunterExp = 1,
			stunThreshold = 0,
			knockdownThreshold = 0,
			eggDropId = 502,
			eggDropChance = 0.9,
			matDrops = {},
			prefabName = "Test",
		}
		local normalRoll = FieldMobDomain.rollMonsterDrops(normalWithEgg, function()
			return 0
		end)
		local eliteRoll = FieldMobDomain.rollMonsterDrops(eliteWithEgg, function()
			return 0
		end)
		assert.equal(#normalRoll.droppedEggIds, 0)
		assert.equal(#eliteRoll.droppedEggIds, 0)

		local bossCage = {
			id = 903,
			nameKey = "Test.Boss",
			isBoss = true,
			baseHp = 10,
			baseDamage = 1,
			hunterExp = 1,
			stunThreshold = 0,
			knockdownThreshold = 0,
			eggDropId = 503,
			eggDropChance = 1,
			matDrops = {},
			prefabName = "Test",
		}
		local alwaysCage = FieldMobDomain.rollMonsterDrops(bossCage, function()
			return 0.999999
		end)
		assert.deepEqual(alwaysCage.droppedEggIds, { 503 })
	end)

	t.test("records actual HP lost on overkill and sums it across hit mobs", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local moss = isolate(swarm, { 1 }, 40, 40)
		local remaining = findMob(moss, 1).hp
		assert.truthy(remaining > 0)
		assert.truthy(remaining < 1000)
		local overkill = FieldMobDomain.applyPlayerCleave(moss, floorCfg, data, {
			userId = 1,
			attackerX = 40,
			attackerZ = 40,
			dirX = 0,
			dirZ = 1,
			range = 4,
			halfAngleDeg = 180,
			damage = 1000,
			maxTargets = 1,
		}, 10, zeroRng)
		assert.equal(#overkill.hits, 1)
		assert.equal(overkill.hits[1].appliedDamage, 1000)
		assert.equal(overkill.hits[1].hpLost, remaining)
		assert.equal(overkill.totalHpLost, remaining)
		assert.equal(findMob(overkill.nextSwarm, 1).hp, 0)

		local pack = isolate(swarm, { 1, 2 }, 0, 50)
		findMob(pack, 1).hp = 300
		findMob(pack, 2).hp = 400
		local summed = FieldMobDomain.applyPlayerCleave(pack, floorCfg, data, {
			userId = 1,
			attackerX = 0,
			attackerZ = 50,
			dirX = 1,
			dirZ = 0,
			range = 40,
			halfAngleDeg = 180,
			damage = 1000,
			maxTargets = 2,
		}, 10, zeroRng)
		assert.equal(#summed.hits, 2)
		assert.equal(summed.hits[1].hpLost, 300)
		assert.equal(summed.hits[2].hpLost, 400)
		assert.equal(summed.totalHpLost, 700)
	end)

	t.test("lazy packs stay pending until a player is inside the trigger", function()
		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		assert.equal(#swarm.mobs, 0)
		assert.equal(swarm.nextMobId, 1)
		assert.truthy(#swarm.packs > 0)
		local sheetLayout =
			DungeonLayoutRules.computeFloorLayout(sheetFloor.floor, sheetFloor.originY, data.dungeonSizeStuds, {
				bossArenaDiameter = sheetFloor.bossArenaDiameter,
				portalToBossDist = sheetFloor.portalToBossDist,
			})
		for _, pack in swarm.packs do
			assert.equal(pack.lifecycle, "Pending")
			assert.equal(#pack.mobIds, 0)
			assert.falsy(DungeonLayoutRules.isInsideBossArena(pack.anchorX, pack.anchorZ, sheetLayout))
			assert.falsy(DungeonLayoutRules.isNearBossDoorway(pack.anchorX, pack.anchorZ, sheetLayout, 10))
		end

		local function distance(pack, x: number, z: number): number
			local dx = pack.anchorX - x
			local dz = pack.anchorZ - z
			return math.sqrt(dx * dx + dz * dz)
		end

		local spotX = 0
		local spotZ = 0
		local found = false
		for _, pack in swarm.packs do
			local hasMoss = false
			for _, entry in pack.spawns do
				if entry.monsterId == 1 then
					hasMoss = true
				end
			end
			if pack.lane == "Center" and hasMoss then
				for dx = -120, 120, 4 do
					for dz = -120, 120, 4 do
						local x = pack.anchorX + dx
						local z = pack.anchorZ + dz
						local sides = 0
						local centers = 0
						local includes = false
						for _, other in swarm.packs do
							if distance(other, x, z) <= other.triggerRadius then
								if other.lane == "Center" then
									centers += 1
									if other.packId == pack.packId then
										includes = true
									end
								else
									sides += 1
								end
							end
						end
						if includes and sides == 0 and centers == 1 then
							spotX = x
							spotZ = z
							found = true
							break
						end
					end
					if found then
						break
					end
				end
			end
			if found then
				break
			end
		end
		assert.truthy(found, "expected a spot that wakes only one center pack")

		local scaled = FieldMobDomain.syncPartyHpMultiplier(swarm, 1.7)
		local player = { userId = 4, x = spotX, z = spotZ, alive = true }
		local stepped = FieldMobDomain.stepSwarm(scaled, sheetFloor, data, { player }, 5, 0.2, zeroRng)
		local activePacks = 0
		for _, pack in stepped.packs do
			if pack.lane == "Center" then
				if distance(pack, spotX, spotZ) <= pack.triggerRadius then
					assert.equal(pack.lifecycle, "Active")
					assert.truthy(#pack.mobIds > 0)
					activePacks += 1
				else
					assert.equal(pack.lifecycle, "Pending")
				end
			else
				assert.equal(pack.lifecycle, "Pending")
				assert.equal(#pack.mobIds, 0)
			end
		end
		assert.equal(activePacks, 1)
		assert.truthy(#stepped.mobs > 0)
		for _, mob in stepped.mobs do
			local monster = data.monstersById[mob.monsterId]
			local expectedHp = math.max(1, math.floor(monster.baseHp * 1.7 + 0.5))
			assert.equal(mob.maxHp, expectedHp)
			assert.equal(mob.hp, expectedHp)
			assert.equal(mob.baseMaxHp, monster.baseHp)
		end
		local moss = data.monstersById[1]
		local sawMoss = false
		for _, mob in stepped.mobs do
			if mob.monsterId == moss.id then
				assert.equal(mob.maxHp, 192)
				sawMoss = true
			end
		end
		assert.truthy(sawMoss)
		assert.equal(stepped.nextMobId, #stepped.mobs + 1)

		local beforeNext = stepped.nextMobId
		local pending = nil
		for _, pack in stepped.packs do
			if pack.lifecycle == "Pending" then
				pending = pack
				break
			end
		end
		assert.truthy(pending ~= nil)
		local second = FieldMobDomain.stepSwarm(stepped, sheetFloor, data, {
			{ userId = 4, x = pending.anchorX, z = pending.anchorZ, alive = true },
		}, 6, 0.2, zeroRng)
		assert.truthy(second.nextMobId > beforeNext)
		local sawNew = false
		for _, mob in second.mobs do
			if mob.mobId >= beforeNext then
				sawNew = true
				assert.truthy(mob.mobId < second.nextMobId)
			end
		end
		assert.truthy(sawNew)
		for _, mob in stepped.mobs do
			assert.equal(findMob(second, mob.mobId).mobId, mob.mobId)
		end

		local custom = FieldMobDomain.createCustomSwarm(sheetFloor, data, { { monsterId = 1, count = 3 } })
		assert.equal(#custom.mobs, 3)
		assert.equal(#custom.packs, 0)
		assert.equal(custom.mobs[1].isElite, false)
	end)

	t.test("mobRespawnSec 0 clears the pack and prunes dead mobs without recycling ids", function()
		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		local anchor = swarm.packs[1]
		local player = { userId = 4, x = anchor.anchorX, z = anchor.anchorZ, alive = true }
		local stepped = FieldMobDomain.stepSwarm(swarm, sheetFloor, data, { player }, 10, 0.2, zeroRng)
		assert.truthy(#stepped.mobs > 0)
		local nextId = stepped.nextMobId
		local killed = FieldMobDomain.applyPlayerCleave(stepped, sheetFloor, data, {
			userId = 4,
			attackerX = anchor.anchorX,
			attackerZ = anchor.anchorZ,
			dirX = 0,
			dirZ = 1,
			range = 5000,
			halfAngleDeg = 180,
			damage = 999999,
			maxTargets = 64,
		}, 20, zeroRng)
		assert.truthy(killed.killedCount > 0)
		for _, mob in killed.nextSwarm.mobs do
			assert.equal(mob.alive, false)
			assert.equal(mob.respawnAt, nil)
			assert.equal(mob.deadAt, 20)
		end
		local held = FieldMobDomain.stepSwarm(killed.nextSwarm, sheetFloor, data, { player }, 20, 0.2, zeroRng)
		assert.equal(#held.mobs, #killed.nextSwarm.mobs)
		for _, pack in held.packs do
			if #pack.mobIds > 0 then
				assert.equal(pack.lifecycle, "Cleared")
			else
				assert.equal(pack.lifecycle, "Pending")
			end
		end
		local clearedPackIds = {}
		for _, pack in held.packs do
			if pack.lifecycle == "Cleared" then
				clearedPackIds[pack.packId] = true
			end
		end
		assert.truthy(clearedPackIds[anchor.packId] == true)
		local pruned = FieldMobDomain.stepSwarm(held, sheetFloor, data, { player }, 20.66, 0.2, zeroRng)
		assert.equal(#pruned.mobs, 0)
		assert.equal(pruned.nextMobId, nextId)
		local again = FieldMobDomain.stepSwarm(pruned, sheetFloor, data, { player }, 30, 0.2, zeroRng)
		for _, pack in again.packs do
			if clearedPackIds[pack.packId] == true then
				assert.equal(pack.lifecycle, "Cleared")
			end
		end
		for _, mob in again.mobs do
			assert.truthy(mob.mobId >= nextId)
		end
	end)

	t.test("sleeping packs drop out of motion entries and wake with the same HP", function()
		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		local anchor = nil
		local bestZ = -math.huge
		for _, pack in swarm.packs do
			if pack.lane == "Center" and pack.anchorZ > bestZ then
				bestZ = pack.anchorZ
				anchor = pack
			end
		end
		assert.truthy(anchor ~= nil)
		local player = { userId = 4, x = anchor.anchorX, z = anchor.anchorZ, alive = true }
		local stepped = FieldMobDomain.stepSwarm(swarm, sheetFloor, data, { player }, 1, 0.2, zeroRng)
		local wounded = FieldMobDomain.applyPlayerCleave(stepped, sheetFloor, data, {
			userId = 4,
			attackerX = anchor.anchorX,
			attackerZ = anchor.anchorZ,
			dirX = 0,
			dirZ = 1,
			range = 8,
			halfAngleDeg = 180,
			damage = 30,
			maxTargets = 1,
		}, 2, zeroRng)
		assert.equal(#wounded.hits, 1)
		local hurtId = wounded.hits[1].mobId
		local hurtHp = findMob(wounded.nextSwarm, hurtId).hp
		assert.truthy(hurtHp > 0)
		local current = wounded.nextSwarm
		local now = 2
		local slept = nil
		for _step = 1, 80 do
			now += 0.5
			current = FieldMobDomain.stepSwarm(current, sheetFloor, data, {
				{ userId = 4, x = 0, z = -230, alive = true },
			}, now, 0.5, zeroRng)
			for _, pack in current.packs do
				if pack.packId == anchor.packId and pack.lifecycle == "Sleeping" then
					slept = current
					break
				end
			end
			if slept ~= nil then
				break
			end
		end
		assert.truthy(slept ~= nil, "pack should sleep once every living mob is idle")
		local entries = FieldMobDomain.toMotionEntries(slept, now, 0.65)
		local seen = {}
		for _, entry in entries do
			seen[entry.mobId] = true
		end
		for _, pack in slept.packs do
			if pack.lifecycle == "Sleeping" then
				for _, mobId in pack.mobIds do
					assert.equal(seen[mobId], nil)
				end
			end
		end
		assert.equal(findMob(slept, hurtId).hp, hurtHp)
		local awake = FieldMobDomain.stepSwarm(slept, sheetFloor, data, { player }, now + 0.5, 0.2, zeroRng)
		local woke = false
		for _, pack in awake.packs do
			if pack.packId == anchor.packId then
				assert.equal(pack.lifecycle, "Active")
				woke = true
			end
		end
		assert.truthy(woke)
		assert.equal(findMob(awake, hurtId).hp, hurtHp)
		assert.equal(#awake.mobs, #slept.mobs)
	end)

	t.test("elite pack mobs flag isElite on the swarm and on cleave hits", function()
		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		local elitePack = nil
		for _, pack in swarm.packs do
			for _, entry in pack.spawns do
				if entry.monsterId == 11 then
					elitePack = pack
				end
			end
		end
		assert.truthy(elitePack ~= nil)
		local player = { userId = 4, x = elitePack.anchorX, z = elitePack.anchorZ, alive = true }
		local stepped = FieldMobDomain.stepSwarm(swarm, sheetFloor, data, { player }, 3, 0.2, zeroRng)
		local sawElite = false
		local sawNormal = false
		for _, mob in stepped.mobs do
			if mob.monsterId == 11 then
				assert.equal(mob.isElite, true)
				sawElite = true
			elseif mob.monsterId == 1 then
				assert.equal(mob.isElite, false)
				sawNormal = true
			end
		end
		assert.truthy(sawElite)
		assert.truthy(sawNormal)
		local killed = FieldMobDomain.applyPlayerCleave(stepped, sheetFloor, data, {
			userId = 4,
			attackerX = elitePack.anchorX,
			attackerZ = elitePack.anchorZ,
			dirX = 0,
			dirZ = 1,
			range = 5000,
			halfAngleDeg = 180,
			damage = 999999,
			maxTargets = 64,
		}, 4, zeroRng)
		local hitElite = false
		local hitNormal = false
		for _, hit in killed.hits do
			if hit.monsterId == 11 then
				assert.equal(hit.isElite, true)
				hitElite = true
			elseif hit.monsterId == 1 then
				assert.equal(hit.isElite, false)
				hitNormal = true
			end
		end
		assert.truthy(hitElite)
		assert.truthy(hitNormal)
	end)

	t.test("all authored lane homes stay distinct and settle without a hunter", function()
		for _, cfg in data.floorList do
			local swarm = FieldMobDomain.createFloorSwarm(cfg, data)
			local expected = 0
			for i, pack in swarm.packs do
				for _, spawn in pack.spawns do
					expected += spawn.count
				end
				swarm = FieldMobDomain.stepSwarm(swarm, cfg, data, {
					{ userId = i, x = pack.anchorX, z = pack.anchorZ, alive = true },
				}, i, 0, zeroRng)
			end
			assert.equal(#swarm.mobs, expected)
			swarm = FieldMobDomain.stepSwarm(swarm, cfg, data, {}, 20, 0.1, zeroRng)
			for i, mob in swarm.mobs do
				assert.equal(mob.state, "Idle")
				assert.near(mob.homeX, mob.x, 0.001)
				assert.near(mob.homeZ, mob.z, 0.001)
				for j = 1, i - 1 do
					local other = swarm.mobs[j]
					assert.truthy(
						(mob.homeX - other.homeX) ^ 2 + (mob.homeZ - other.homeZ) ^ 2 >= 4.5 ^ 2,
						"B" .. cfg.floor
					)
				end
			end
		end
	end)

	t.test("B15 safe arrival does not sustain targetless Chase", function()
		local cfg = data.floorsByNumber[15]
		local swarm = FieldMobDomain.createFloorSwarm(cfg, data)
		for i = 1, 100 do
			swarm = FieldMobDomain.stepSwarm(swarm, cfg, data, {
				{ userId = 42, x = 0, z = 210, alive = true },
			}, i / 10, 0.1, zeroRng)
		end
		assert.truthy(#swarm.mobs > 0)
		for _, mob in swarm.mobs do
			assert.equal(mob.targetUserId, nil)
			assert.equal(mob.state, "Idle")
		end
	end)

	t.test("pack homes and chase steps stay off the water canals", function()
		local layout =
			DungeonLayoutRules.computeFloorLayout(sheetFloor.floor, sheetFloor.originY, data.dungeonSizeStuds, {
				bossArenaDiameter = sheetFloor.bossArenaDiameter,
				portalToBossDist = sheetFloor.portalToBossDist,
			})
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, sheetFloor.layoutVariant)
		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		local players = {}
		for _, pack in swarm.packs do
			assert.truthy(LegoTerrainRules.isWalkablePoint(pack.anchorX, pack.anchorZ, map, 2.5))
			assert.falsy(DungeonLayoutRules.isInsideBossArena(pack.anchorX, pack.anchorZ, layout))
			table.insert(players, {
				userId = pack.packId,
				x = pack.anchorX,
				z = pack.anchorZ,
				alive = true,
			})
		end
		local stepped = FieldMobDomain.stepSwarm(swarm, sheetFloor, data, players, 1, 0.2, zeroRng)
		assert.truthy(#stepped.mobs > 0)
		for _, mob in stepped.mobs do
			assert.truthy(LegoTerrainRules.isWalkablePoint(mob.homeX, mob.homeZ, map, 2.5))
			assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2.0))
		end

		local leftInner = 0
		local centerEdge = 0
		for _, block in map.rects do
			if block.kind == "LeftLane" then
				leftInner = block.maxX
			elseif block.kind == "CenterLane" and (centerEdge == 0 or block.minX < centerEdge) then
				centerEdge = block.minX
			end
		end
		local canalX = (leftInner + centerEdge) * 0.5
		local canalZ = 100
		assert.falsy(LegoTerrainRules.isWalkablePoint(canalX, canalZ, map))
		local probe = stepped.mobs[1]
		probe.x = canalX
		probe.z = canalZ
		probe.state = "Chase"
		local owner = players[1]
		local pulled = FieldMobDomain.stepSwarm(stepped, sheetFloor, data, { owner }, 2, 0, zeroRng)
		local moved = findMob(pulled, probe.mobId)
		assert.truthy(LegoTerrainRules.isWalkablePoint(moved.x, moved.z, map, 2.0))
		assert.falsy(LegoTerrainRules.isWalkablePoint(canalX, canalZ, map))

		local current = pulled
		for _step = 1, 12 do
			current = FieldMobDomain.stepSwarm(current, sheetFloor, data, {
				{ userId = 99, x = canalX, z = canalZ, alive = true },
			}, 3 + _step, 0.5, zeroRng)
			for _, mob in current.mobs do
				if mob.alive then
					assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2.0))
				end
			end
		end
	end)

	t.test("B1-15 groups of six cross both ways with spread, land safety and cache reuse", function()
		for _, row in data.floorList do
			local cfg = table.clone(row)
			cfg.lanePacks = {}
			local layout = DungeonLayoutRules.computeFloorLayout(cfg.floor, cfg.originY, data.dungeonSizeStuds, {
				bossArenaDiameter = cfg.bossArenaDiameter,
				portalToBossDist = cfg.portalToBossDist,
				arenaShape = cfg.arenaShape,
			})
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, cfg.layoutVariant, false)
			local plazaZ = layout.dungeonEntrance.z
			for _, dir in { 1, -1 } do
				local swarm = FieldMobDomain.createCustomSwarm(cfg, data, { { monsterId = 1, count = 6 } })
				assert.equal(#swarm.mobs, 6)
				local startX = if dir > 0 then 0 else 150
				local goalX = if dir > 0 then 150 else 0
				for i, mob in swarm.mobs do
					mob.x = startX
					mob.z = plazaZ + (i - 3.5) * 0.8
					mob.homeX = mob.x
					mob.homeZ = mob.z
					mob.targetUserId = 42
					assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2), "B" .. cfg.floor .. " start")
				end
				local target = { userId = 42, x = goalX, z = plazaZ, alive = true }
				assert.truthy(LegoTerrainRules.isWalkablePoint(target.x, target.z, map, 2), "B" .. cfg.floor .. " goal")
				local crossed = 0
				local spread = 0
				local graphRef = nil
				for step = 1, 520 do
					local input = swarm
					local beforeX = input.mobs[1].x
					local beforeZ = input.mobs[1].z
					swarm = FieldMobDomain.stepSwarm(input, cfg, data, { target }, step * 0.1, 0.1, zeroRng)
					if graphRef == nil then
						graphRef = swarm.routeGraph
					else
						assert.equal(swarm.routeGraph, graphRef, "cache reuse B" .. cfg.floor)
					end
					assert.near(input.mobs[1].x, beforeX, 1e-6)
					assert.near(input.mobs[1].z, beforeZ, 1e-6)
					local minZ, maxZ = math.huge, -math.huge
					local onBridge = 0
					crossed = 0
					for _, mob in swarm.mobs do
						assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2), "land B" .. cfg.floor)
						assert.falsy(DungeonLayoutRules.isInsideBossArena(mob.x, mob.z, layout), "arena B" .. cfg.floor)
						if (dir > 0 and mob.x >= 96) or (dir < 0 and mob.x <= 32) then
							crossed += 1
						end
						if mob.x > 32 and mob.x < 96 then
							onBridge += 1
							if mob.z < minZ then
								minZ = mob.z
							end
							if mob.z > maxZ then
								maxZ = mob.z
							end
						end
					end
					if onBridge >= 2 then
						spread = math.max(spread, maxZ - minZ)
					end
					if crossed == 6 then
						break
					end
				end
				assert.equal(crossed, 6, string.format("B%d dir %d opposite bank", cfg.floor, dir))
				assert.truthy(spread > 0.5, string.format("B%d dir %d spread %.2f", cfg.floor, dir, spread))
			end
		end
	end)

	t.test("route cache rebuilds when the incoming arena shape changes", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		local first = swarm.routeGraph
		assert.truthy(first ~= nil)
		local shifted = table.clone(floorCfg)
		shifted.arenaShape = "SquareCourt"
		swarm = FieldMobDomain.stepSwarm(swarm, shifted, data, {}, 1, 0.1, zeroRng)
		assert.truthy(swarm.routeGraph ~= first)
		assert.equal(swarm.routeMap.bossArenaShape, "SquareCourt")
	end)

	t.test("stuck recovery escalates at 0.5 1 and 2 seconds without waypoint resets", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		swarm.mobs = { swarm.mobs[1] }
		local mob = swarm.mobs[1]
		mob.x, mob.z, mob.homeX, mob.homeZ = 0, 210, 0, 210
		mob.targetUserId = 42
		local players = { { userId = 42, x = 40, z = 210, alive = true } }
		local seenOffset, seenHop, seenStage = false, false, false
		for step = 1, 60 do
			swarm.mobs[1].x, swarm.mobs[1].z = 0, 210
			swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, step * 0.04, 0.04, zeroRng)
			local live = swarm.mobs[1]
			if (live.routeOffset or 0) > 0 then
				seenOffset = true
			end
			if (live.routeHopSkip or 0) > 0 then
				seenHop = true
			end
			if live.routeStaging == true then
				seenStage = true
			end
		end
		assert.truthy(seenOffset, "0.5s adjacent slot")
		assert.truthy(seenHop, "1s hop reselect")
		assert.truthy(seenStage, "2s staging")
	end)

	t.test("route progress fields copy cleanly and clear after target loss", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		swarm.mobs = { swarm.mobs[1] }
		local mob = swarm.mobs[1]
		mob.x, mob.z, mob.homeX, mob.homeZ = 0, 130, 0, 130
		mob.targetUserId = 42
		local players = { { userId = 42, x = 150, z = 140, alive = true } }
		swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, 1, 0.1, zeroRng)
		assert.truthy(swarm.routeGraph ~= nil)
		local moved = swarm.mobs[1]
		assert.truthy(moved.routeWaypointX ~= nil)
		local copied = FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, 1.1, 0.1, zeroRng)
		assert.equal(copied.routeGraph, swarm.routeGraph)
		assert.equal(swarm.mobs[1].x, moved.x)
		copied = FieldMobDomain.stepSwarm(copied, floorCfg, data, {}, 1.2, 0.1, zeroRng)
		assert.equal(copied.mobs[1].targetUserId, nil)
		assert.truthy(copied.mobs[1].routeStuckSec == nil or copied.mobs[1].routeStuckSec == 0)
	end)

	t.test("Sword_Heavy keeps the original 130-degree single-target swing", function()
		local swordData = table.clone(data)
		swordData.mobWeaponsById = table.clone(data.mobWeaponsById)
		local sword = table.clone(data.mobWeaponsById[2])
		sword.prefabName = "Sword1"
		sword.attackAnimClip = "Mob_R15_Attack_Melee"
		sword.hitAngleDeg = 130
		swordData.mobWeaponsById[2] = sword
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, swordData, { { monsterId = 2, count = 1 } })
		local attacker = isolate(swarm, { 1 }, 0, 100)
		local front = { userId = 8, x = 0, z = 105, alive = true }
		local started = FieldMobDomain.stepSwarm(attacker, floorCfg, swordData, { front }, 0, 0.1, zeroRng)
		assert.equal(findMob(started, 1).state, "Attack")
		local _, frontHits = FieldMobDomain.stepSwarm(started, floorCfg, swordData, { front }, 0.46, 0.46, zeroRng)
		assert.equal(#frontHits, 1)
		local rear = { userId = 8, x = 0, z = 94, alive = true }
		local _, rearHits = FieldMobDomain.stepSwarm(started, floorCfg, swordData, { rear }, 0.46, 0.46, zeroRng)
		assert.equal(#rearHits, 0)
		local side = { userId = 9, x = 5, z = 101, alive = true }
		local _, sideHits = FieldMobDomain.stepSwarm(started, floorCfg, swordData, { front, side }, 0.46, 0.46, zeroRng)
		assert.equal(#sideHits, 1)
		assert.equal(sideHits[1].targetUserId, 8)
	end)

	t.test("loaded row 2 hammer slam hits front and side once and misses rear", function()
		assert.equal(data.mobWeaponsById[2].prefabName, "DumbbellHammer")
		assert.equal(data.mobWeaponsById[2].attackAnimClip, "Mob_R15_Attack_Slam")
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 2, count = 1 } })
		local attacker = isolate(swarm, { 1 }, 0, 100)
		local front = { userId = 8, x = 0, z = 105, alive = true }
		local started = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { front }, 0, 0.1, zeroRng)
		assert.equal(findMob(started, 1).state, "Attack")
		local _, frontHits = FieldMobDomain.stepSwarm(started, floorCfg, data, { front }, 0.46, 0.46, zeroRng)
		assert.equal(#frontHits, 1)
		assert.equal(frontHits[1].targetUserId, 8)
		local side = { userId = 9, x = 5, z = 101, alive = true }
		local _, sideHits = FieldMobDomain.stepSwarm(started, floorCfg, data, { side }, 0.46, 0.46, zeroRng)
		assert.equal(#sideHits, 1)
		assert.equal(sideHits[1].targetUserId, 9)
		local rear = { userId = 8, x = 0, z = 94, alive = true }
		local _, rearHits = FieldMobDomain.stepSwarm(started, floorCfg, data, { rear }, 0.46, 0.46, zeroRng)
		assert.equal(#rearHits, 0)
		local _, bothHits = FieldMobDomain.stepSwarm(started, floorCfg, data, { front, side }, 0.46, 0.46, zeroRng)
		assert.equal(#bothHits, 2)
	end)

	t.test("wand holds position and hits beside the warp even with a distant target", function()
		local z = layout.dungeonEntrance.z
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 3, count = 1 } })
		local shooter = isolate(swarm, { 1 }, 0, z - 16)
		shooter.mobs[1].targetUserId = 9
		local near = { userId = 4, x = 0, z = z - 11, alive = true }
		local far = { userId = 9, x = 0, z = z - 55, alive = true }
		local wind = FieldMobDomain.stepSwarm(shooter, floorCfg, data, { far, near }, 0, 0.1, zeroRng)
		assert.equal(wind.mobs[1].state, "Attack")
		assert.equal(wind.mobs[1].targetUserId, 4)
		assert.equal(wind.mobs[1].z, z - 16)
		local release = data.mobWeaponsById[3].hitTimingSec
		local fired = FieldMobDomain.stepSwarm(wind, floorCfg, data, { near }, release, 0.1, zeroRng)
		local held, hits = FieldMobDomain.stepSwarm(fired, floorCfg, data, { near }, release + 0.2, 0.2, zeroRng)
		assert.equal(#hits, 1)
		assert.equal(held.mobs[1].z, z - 16)
		local again = FieldMobDomain.stepSwarm(
			held,
			floorCfg,
			data,
			{ near },
			data.mobWeaponsById[3].attackCooldownSec,
			0.1,
			zeroRng
		)
		assert.equal(again.mobs[1].attackSeq, 2)
		assert.equal(again.mobs[1].z, z - 16)
		near.z = z
		local _, safeHits = FieldMobDomain.stepSwarm(fired, floorCfg, data, { near }, release + 0.5, 0.5, zeroRng)
		assert.equal(#safeHits, 0)
	end)

	t.test("lob holds position at close range and at the exact weapon limit", function()
		local weapon = data.mobWeaponsById[4]
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 603, count = 1 } })
		local shooter = isolate(swarm, { 1 }, 0, 80)
		for _, distance in { 5, weapon.attackRange } do
			local hunter = { userId = 6, x = 0, z = 80 + distance, alive = true }
			local wind = FieldMobDomain.stepSwarm(shooter, floorCfg, data, { hunter }, 0, 0.1, zeroRng)
			assert.equal(wind.mobs[1].state, "Attack")
			local fired = FieldMobDomain.stepSwarm(wind, floorCfg, data, { hunter }, weapon.hitTimingSec, 0.1, zeroRng)
			assert.equal(fired.mobs[1].z, 80)
			assert.truthy(fired.projectiles[1].lob)
			local _, hits = FieldMobDomain.stepSwarm(
				fired,
				floorCfg,
				data,
				{ hunter },
				weapon.hitTimingSec + weapon.projectileMaxRange / weapon.projectileSpeed + 0.01,
				0.1,
				zeroRng
			)
			assert.equal(#hits, 1)
		end
	end)

	t.test("loaded weapon 3 stays a straight projectile", function()
		assert.equal(data.mobWeaponsById[3].attackMode, "Projectile")
		assert.equal(data.mobWeaponsById[3].projectilePrefabName, "MonsterWeapon/ShotProtein")
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 3, count = 1 } })
		local shooter = isolate(swarm, { 1 }, 20, 60)
		local aim = { userId = 4, x = 20, z = 80, alive = true }
		local wind = FieldMobDomain.stepSwarm(shooter, floorCfg, data, { aim }, 0, 0.1, zeroRng)
		local release = data.mobWeaponsById[3].hitTimingSec
		local before, _, early = FieldMobDomain.stepSwarm(wind, floorCfg, data, { aim }, release - 0.01, 0.1, zeroRng)
		assert.equal(#early, 0)
		local fired, _, events = FieldMobDomain.stepSwarm(before, floorCfg, data, { aim }, release, 0.01, zeroRng)
		assert.equal(#fired.projectiles, 1)
		assert.falsy(fired.projectiles[1].lob)
		assert.near(events[1].aimDistance, 20, 1e-5)
		assert.near(events[1].vz, 38, 1e-6)
		assert.near(events[1].vx, 0, 1e-6)
	end)

	local function startSpearCharge()
		local cfg = table.clone(data)
		cfg.mobWeaponsById = table.clone(data.mobWeaponsById)
		local weapon = table.clone(data.mobWeaponsById[2])
		weapon.id = 7
		weapon.prefabName = "BarbellSpear"
		weapon.attackAnimClip = "Mob_R15_Attack_Charge"
		weapon.hitTimingSec = 0.6
		weapon.attackDurationSec = 1.24
		weapon.attackRange = 11
		weapon.hitAngleDeg = 32
		cfg.mobWeaponsById[7] = weapon
		cfg.monstersById = table.clone(data.monstersById)
		cfg.monstersById[2] = table.clone(data.monstersById[2])
		cfg.monstersById[2].mobWeaponId = 7
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, cfg, { { monsterId = 2, count = 1 } })
		local prey = { userId = 1, x = 0, z = 110, alive = true }
		local started =
			FieldMobDomain.stepSwarm(isolate(swarm, { 1 }, 0, 100), floorCfg, cfg, { prey }, 0, 0.1, zeroRng)
		assert.equal(findMob(started, 1).state, "Attack")
		return cfg, started, prey
	end

	t.test("charge stops at an intervening hunter and cannot resume on departure", function()
		local cfg, started, prey = startSpearCharge()
		local other = { userId = 2, x = 0, z = 102, alive = true }
		local blocked = FieldMobDomain.stepSwarm(started, floorCfg, cfg, { prey, other }, 0.4, 0.4, zeroRng)
		local z = findMob(blocked, 1).z
		assert.truthy(z <= other.z - MobCollisionRules.PLAYER_RADIUS)
		local after = FieldMobDomain.stepSwarm(blocked, floorCfg, cfg, { prey }, 0.5, 0.1, zeroRng)
		assert.near(findMob(after, 1).z, z, 1e-6)
		other.alive = false
		local clear = FieldMobDomain.stepSwarm(started, floorCfg, cfg, { prey, other }, 0.4, 0.4, zeroRng)
		assert.near(findMob(clear, 1).z, 104, 1e-6)
	end)

	t.test("charge clips to the nearest hunter regardless of player order", function()
		local cfg, started, prey = startSpearCharge()
		local near = { userId = 2, x = 0, z = 105, alive = true }
		local far = { userId = 3, x = 0, z = 106, alive = true }
		local radius = MobCollisionRules.resolveMobCollisionRadius(nil, cfg.monstersById[2].headHitHeightStuds)
		for _, players in { { prey, far, near }, { near, far, prey } } do
			local state = FieldMobDomain.stepSwarm(started, floorCfg, cfg, players, 0.4, 0.4, zeroRng)
			assert.near(findMob(state, 1).z, near.z - radius - MobCollisionRules.PLAYER_RADIUS, 1e-6)
		end
	end)

	t.test("delayed HitStart ends charge travel even with distance remaining", function()
		local cfg, started, prey = startSpearCharge()
		local hit, hits = FieldMobDomain.stepSwarm(started, floorCfg, cfg, { prey }, 0.61, 0.1, zeroRng)
		local mob = findMob(hit, 1)
		assert.truthy(mob.attackHitResolved)
		assert.equal(#hits, 1)
		local after, extra = FieldMobDomain.stepSwarm(hit, floorCfg, cfg, { prey }, 0.71, 0.1, zeroRng)
		assert.near(findMob(after, 1).z, mob.z, 1e-6)
		assert.equal(#extra, 0)
	end)

	t.test("synthetic hammer spear and charge profiles keep committed facing", function()
		local hammerData = table.clone(data)
		hammerData.mobWeaponsById = table.clone(data.mobWeaponsById)
		local hammer = table.clone(data.mobWeaponsById[2])
		hammer.prefabName = "DumbbellHammer"
		hammer.attackAnimClip = "Mob_R15_Attack_Slam"
		hammer.hitAngleDeg = 180
		hammerData.mobWeaponsById[2] = hammer
		local spear = table.clone(hammer)
		spear.id = 5
		spear.prefabName = "BarbellSpear"
		spear.attackAnimClip = "Mob_R15_Attack_Thrust"
		spear.hitAngleDeg = 32
		spear.attackRange = 10
		hammerData.mobWeaponsById[5] = spear
		local charge = table.clone(spear)
		charge.id = 7
		charge.prefabName = "ChargeHorn"
		charge.attackAnimClip = "Mob_R15_Attack_Charge"
		hammerData.mobWeaponsById[7] = charge
		hammerData.monstersById = table.clone(data.monstersById)
		local hammerMob = table.clone(data.monstersById[2])
		hammerMob.mobWeaponId = 2
		hammerData.monstersById[2] = hammerMob

		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, hammerData, { { monsterId = 2, count = 1 } })
		local attacker = isolate(swarm, { 1 }, 0, 100)
		local front = { userId = 8, x = 0, z = 105, alive = true }
		local started = FieldMobDomain.stepSwarm(attacker, floorCfg, hammerData, { front }, 0, 0.1, zeroRng)
		local _, frontHits = FieldMobDomain.stepSwarm(started, floorCfg, hammerData, { front }, 0.46, 0.46, zeroRng)
		assert.equal(#frontHits, 1)
		local rear = { userId = 8, x = 0, z = 99, alive = true }
		local _, rearHits = FieldMobDomain.stepSwarm(started, floorCfg, hammerData, { rear }, 0.46, 0.46, zeroRng)
		assert.equal(#rearHits, 0)
		local side = { userId = 8, x = 6, z = 96, alive = true }
		local _, sideHits = FieldMobDomain.stepSwarm(started, floorCfg, hammerData, { side }, 0.46, 0.46, zeroRng)
		assert.equal(#sideHits, 0)

		local spearMob = table.clone(hammerMob)
		spearMob.mobWeaponId = 5
		hammerData.monstersById[2] = spearMob
		local spearSwarm = FieldMobDomain.createCustomSwarm(floorCfg, hammerData, { { monsterId = 2, count = 1 } })
		local spearAtk = isolate(spearSwarm, { 1 }, 0, 100)
		local spearStart = FieldMobDomain.stepSwarm(spearAtk, floorCfg, hammerData, { front }, 0, 0.1, zeroRng)
		local _, spearFront = FieldMobDomain.stepSwarm(spearStart, floorCfg, hammerData, { front }, 0.46, 0.46, zeroRng)
		assert.truthy(#spearFront >= 1)
		local _, spearRear = FieldMobDomain.stepSwarm(spearStart, floorCfg, hammerData, { rear }, 0.46, 0.46, zeroRng)
		assert.equal(#spearRear, 0)
		local spearSideTarget = { userId = 8, x = 8, z = 100, alive = true }
		local _, spearSide =
			FieldMobDomain.stepSwarm(spearStart, floorCfg, hammerData, { spearSideTarget }, 0.46, 0.46, zeroRng)
		assert.equal(#spearSide, 0)

		local chargeMob = table.clone(hammerMob)
		chargeMob.mobWeaponId = 7
		hammerData.monstersById[2] = chargeMob
		local chargeSwarm = FieldMobDomain.createCustomSwarm(floorCfg, hammerData, { { monsterId = 2, count = 1 } })
		local map = chargeSwarm.routeMap :: any
		local travelPrey = { userId = 3, x = 30, z = 100, alive = true }
		local travelAtk = isolate(chargeSwarm, { 1 }, 20, 100)
		local travelCharge = FieldMobDomain.stepSwarm(travelAtk, floorCfg, hammerData, { travelPrey }, 0, 0.1, zeroRng)
		local travelStartX = findMob(travelCharge, 1).x
		local travelMoved = travelCharge
		for step = 1, 8 do
			travelMoved =
				FieldMobDomain.stepSwarm(travelMoved, floorCfg, hammerData, { travelPrey }, step * 0.1, 0.1, zeroRng)
		end
		local traveler = findMob(travelMoved, 1)
		assert.truthy(traveler.x - travelStartX <= 4.05, "charge travel cap")
		assert.truthy(LegoTerrainRules.isWalkablePoint(traveler.x, traveler.z, map, 2), "charge stays on land")
		local frozen = FieldMobDomain.stepSwarm(travelCharge, floorCfg, hammerData, { travelPrey }, 0.1, 0, zeroRng)
		assert.near(findMob(frozen, 1).x, findMob(travelCharge, 1).x, 1e-6)

		local canalPrey = { userId = 3, x = 54, z = 100, alive = true }
		local canalAtk = isolate(chargeSwarm, { 1 }, 50, 100)
		local canalCharge = FieldMobDomain.stepSwarm(canalAtk, floorCfg, hammerData, { canalPrey }, 0, 0.1, zeroRng)
		local canalMoved = canalCharge
		for step = 1, 6 do
			canalMoved =
				FieldMobDomain.stepSwarm(canalMoved, floorCfg, hammerData, { canalPrey }, step * 0.1, 0.1, zeroRng)
			local canalCharger = findMob(canalMoved, 1)
			assert.truthy(
				LegoTerrainRules.isWalkablePoint(canalCharger.x, canalCharger.z, map, 2),
				"charge stays on land"
			)
			assert.truthy(canalCharger.x <= 54.05, "charge does not cross the canal")
		end

		local contactPrey = { userId = 3, x = 53, z = 100, alive = true }
		local contactAtk = isolate(chargeSwarm, { 1 }, 50, 100)
		local contactCharge =
			FieldMobDomain.stepSwarm(contactAtk, floorCfg, hammerData, { contactPrey }, 0, 0.1, zeroRng)
		local contactMoved = contactCharge
		for step = 1, 6 do
			contactMoved =
				FieldMobDomain.stepSwarm(contactMoved, floorCfg, hammerData, { contactPrey }, step * 0.1, 0.1, zeroRng)
			local contactCharger = findMob(contactMoved, 1)
			local contactGap =
				math.sqrt((contactCharger.x - contactPrey.x) ^ 2 + (contactCharger.z - contactPrey.z) ^ 2)
			assert.truthy(contactGap >= MobCollisionRules.PLAYER_RADIUS, "charge stops on hunter contact")
			assert.truthy(contactCharger.x <= contactPrey.x, "charge does not cross the hunter")
		end
		local held = FieldMobDomain.stepSwarm(contactMoved, floorCfg, hammerData, { contactPrey }, 0.7, 0.1, zeroRng)
		assert.near(findMob(held, 1).x, findMob(contactMoved, 1).x, 1e-6)
	end)

	t.test("tick-local combat profiles resolve each requested monsterId once", function()
		local counted, counts = withResolveCount(data)
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 1, count = 4 } })
		local hunter = { userId = 1, x = 0, z = 112, alive = true }
		FieldMobDomain.stepSwarm(swarm, floorCfg, counted, { hunter }, 1, 0.1, zeroRng)
		assert.equal(counts.total, 1, "same monsterId resolves once")
		assert.equal(counts.byId[1], 1)

		local shared = table.clone(data)
		shared.monstersById = table.clone(data.monstersById)
		local slow = table.clone(data.monstersById[1])
		local fast = table.clone(data.monstersById[2])
		slow.mobWeaponId = data.monstersById[1].mobWeaponId
		fast.mobWeaponId = data.monstersById[1].mobWeaponId
		slow.moveSpeed = 8
		fast.moveSpeed = 16
		shared.monstersById[1] = slow
		shared.monstersById[2] = fast
		local sharedCounted, sharedCounts = withResolveCount(shared)
		local mixed = FieldMobDomain.createCustomSwarm(floorCfg, shared, {
			{ monsterId = 1, count = 2 },
			{ monsterId = 2, count = 2 },
		})
		mixed.mobs[1].x, mixed.mobs[1].z, mixed.mobs[1].homeX, mixed.mobs[1].homeZ = 0, 90, 0, 90
		mixed.mobs[3].x, mixed.mobs[3].z, mixed.mobs[3].homeX, mixed.mobs[3].homeZ = 8, 90, 8, 90
		mixed.mobs[2].alive, mixed.mobs[2].hp, mixed.mobs[2].state = false, 0, "Dead"
		mixed.mobs[4].alive, mixed.mobs[4].hp, mixed.mobs[4].state = false, 0, "Dead"
		local mixedHunter = { userId = 2, x = 4, z = 112, alive = true }
		local mixedNext = FieldMobDomain.stepSwarm(mixed, floorCfg, sharedCounted, { mixedHunter }, 1, 0.1, zeroRng)
		assert.equal(sharedCounts.byId[1], 1, "shared weapon still keys on monsterId")
		assert.equal(sharedCounts.byId[2], 1, "second monsterId resolves separately")
		assert.equal(sharedCounts.total, 2)
		local slowMob = findMob(mixedNext, mixed.mobs[1].mobId)
		local fastMob = findMob(mixedNext, mixed.mobs[3].mobId)
		local slowTravel = math.sqrt((slowMob.x - mixed.mobs[1].x) ^ 2 + (slowMob.z - mixed.mobs[1].z) ^ 2)
		local fastTravel = math.sqrt((fastMob.x - mixed.mobs[3].x) ^ 2 + (fastMob.z - mixed.mobs[3].z) ^ 2)
		assert.truthy(fastTravel > slowTravel + 0.2, "distinct speeds stay distinct")

		slow.moveSpeed = 20
		sharedCounts.total = 0
		sharedCounts.byId[1] = 0
		sharedCounts.byId[2] = 0
		local sped = FieldMobDomain.stepSwarm(mixedNext, floorCfg, sharedCounted, { mixedHunter }, 1.1, 0.1, zeroRng)
		assert.equal(sharedCounts.byId[1], 1, "next tick rereads mutated data")
		assert.equal(sharedCounts.byId[2], 1)
		local spedMob = findMob(sped, mixed.mobs[1].mobId)
		local spedTravel = math.sqrt((spedMob.x - slowMob.x) ^ 2 + (spedMob.z - slowMob.z) ^ 2)
		assert.truthy(spedTravel > slowTravel + 0.2, "changed speed applies on the next tick")

		local roomA, roomCounts = withResolveCount(data)
		local roomSwarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 1, count = 2 } })
		FieldMobDomain.stepSwarm(roomSwarm, floorCfg, roomA, { hunter }, 1, 0.1, zeroRng)
		FieldMobDomain.stepSwarm(roomSwarm, floorCfg, roomA, { hunter }, 1, 0.1, zeroRng)
		assert.equal(roomCounts.total, 2, "separate rooms do not share a cache")

		local fallback = table.clone(data)
		fallback.monstersById = table.clone(data.monstersById)
		fallback.mobWeaponsById = table.clone(data.mobWeaponsById)
		local fallbackMob = table.clone(data.monstersById[1])
		fallbackMob.mobWeaponId = 9999
		fallback.monstersById[1] = fallbackMob
		local fallbackCounted, fallbackCounts = withResolveCount(fallback)
		local fallbackSwarm = FieldMobDomain.createCustomSwarm(floorCfg, fallback, { { monsterId = 1, count = 2 } })
		local fallbackNext =
			FieldMobDomain.stepSwarm(fallbackSwarm, floorCfg, fallbackCounted, { hunter }, 1, 0.1, zeroRng)
		assert.equal(fallbackCounts.total, 1, "missing weapon fallback still resolves once")
		assert.equal(#fallbackNext.mobs, 2)
		assert.truthy(fallbackNext.mobs[1].alive)

		local missing = cloneSwarm(swarm)
		missing.mobs[1].monsterId = 99999
		local missingCounted, missingCounts = withResolveCount(data)
		local missingNext = FieldMobDomain.stepSwarm(missing, floorCfg, missingCounted, { hunter }, 1, 0.1, zeroRng)
		assert.equal(missingCounts.byId[1], 1)
		assert.equal(missingCounts.total, 1, "unknown monsterId uses fallback without a table row")
		assert.truthy(missingNext.mobs[1].alive)

		local dead = isolate(swarm, {}, 0, 100)
		local deadCounted, deadCounts = withResolveCount(data)
		FieldMobDomain.stepSwarm(dead, floorCfg, deadCounted, { hunter }, 1, 0.1, zeroRng)
		assert.equal(deadCounts.total, 0, "dead mobs skip profile resolution")

		local authored = FieldMobDomain.createFloorSwarm(sheetFloor, data)
		local pack = authored.packs[1]
		local packHunter = { userId = 4, x = pack.anchorX, z = pack.anchorZ, alive = true }
		local awake = FieldMobDomain.stepSwarm(authored, sheetFloor, data, { packHunter }, 1, 0.2, zeroRng)
		local authoredCounted, authoredCounts = withResolveCount(data)
		FieldMobDomain.stepSwarm(awake, sheetFloor, authoredCounted, { packHunter }, 1.2, 0.1, zeroRng)
		local distinct = 0
		local seenIds: { [number]: boolean } = {}
		for _, mob in awake.mobs do
			if mob.alive and seenIds[mob.monsterId] ~= true then
				seenIds[mob.monsterId] = true
				distinct += 1
				assert.equal(authoredCounts.byId[mob.monsterId], 1, "authored pack resolves each id once")
			end
		end
		assert.equal(authoredCounts.total, distinct)

		local current = awake
		local now = 1.2
		local slept = nil
		for _step = 1, 80 do
			now += 0.5
			current = FieldMobDomain.stepSwarm(current, sheetFloor, data, {
				{ userId = 4, x = 0, z = -230, alive = true },
			}, now, 0.5, zeroRng)
			local sleepingAll = true
			for _, livePack in current.packs do
				if livePack.lifecycle == "Active" then
					sleepingAll = false
					break
				end
			end
			if sleepingAll then
				slept = current
				break
			end
		end
		assert.truthy(slept ~= nil, "authored packs sleep before the skip check")
		local sleepCounted, sleepCounts = withResolveCount(data)
		FieldMobDomain.stepSwarm(slept, sheetFloor, sleepCounted, {
			{ userId = 4, x = 0, z = -230, alive = true },
		}, now + 0.5, 0.2, zeroRng)
		assert.equal(sleepCounts.total, 0, "sleeping mobs skip profile resolution")
	end)
end
