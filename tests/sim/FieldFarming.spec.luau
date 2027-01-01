--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local CombatTableLoader = require("../../src/ReplicatedStorage/Shared/Config/CombatTableLoader")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonSessionRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonSessionRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local EquipmentDropRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentDropRules")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local STARTER_WEAPONS = { "Greatsword", "DualBlades" }
local NORMAL_SLOTS = { "Normal1", "Normal2", "Normal3" }
local HEAVY_SLOTS = { "Charge1", "Charge2" }

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadDungeon()
	return DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
end

local function loadCombat()
	return CombatTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		weapons = readRows("WeaponDataSheet.txt"),
		weaponMoves = readRows("WeaponMoveDataSheet.txt"),
	})
end

local function monsterByName(data, nameKey: string)
	for _, monster in data.monstersById do
		if monster.nameKey == nameKey then
			return monster
		end
	end
	error("missing monster " .. nameKey, 2)
end

local function mustState(result: any): any
	if type(result) ~= "table" then
		error("expected session state, got " .. tostring(result), 2)
	end
	return result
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

local function zeroRng(): number
	return 0
end

local function findMob(swarm, mobId: number)
	for _, mob in swarm.mobs do
		if mob.mobId == mobId then
			return mob
		end
	end
	error("missing mob " .. tostring(mobId), 2)
end

local function distance(x: number, z: number, otherX: number, otherZ: number): number
	local dx = x - otherX
	local dz = z - otherZ
	return math.sqrt(dx * dx + dz * dz)
end

local function countAlive(swarm): number
	local total = 0
	for _, mob in swarm.mobs do
		if mob.alive then
			total += 1
		end
	end
	return total
end

return function(t: any)
	local assert = t.assert
	local dungeon = loadDungeon()
	local combat = loadCombat()
	local sheetFloor = dungeon.floorsByNumber[1]
	local floorCfg = table.clone(sheetFloor)
	floorCfg.lanePacks = {}
	floorCfg.mobRespawnSec = 5
	local moss = monsterByName(dungeon, "Monster.MossSlime.Name")
	local boar = monsterByName(dungeon, "Monster.FangBoar.Name")

	t.test("starter Greatsword and DualBlades clear B1F trash in a snappy hit band", function()
		assert.truthy(floorCfg ~= nil)
		assert.truthy(moss.baseHp > 0)
		assert.truthy(boar.baseHp > 0)
		assert.truthy(dungeon.bossPartsByMonsterId[floorCfg.bossMonsterId] ~= nil)
		assert.truthy(#dungeon.bossPartsByMonsterId[floorCfg.bossMonsterId] > 0)
		assert.truthy(dungeon.bossPatternsByMonsterId[floorCfg.bossMonsterId] ~= nil)

		local mobs = { moss, boar }
		for _, weaponType in STARTER_WEAPONS do
			local stats = combat.weaponsByType[weaponType]
			local config = combat.configsByType[weaponType]
			assert.truthy(stats ~= nil, weaponType)
			assert.truthy(config ~= nil, weaponType)
			local slots = {}
			for _, slot in NORMAL_SLOTS do
				table.insert(slots, slot)
			end
			for _, slot in HEAVY_SLOTS do
				table.insert(slots, slot)
			end
			for _, slot in slots do
				local move = config.moves[slot]
				assert.truthy(move ~= nil, weaponType .. " " .. slot)
				for _, monster in mobs do
					local result = DamageRules.calculateHit({
						baseAttack = stats.baseDamage * config.modifiers.damageMult,
						motionValue = move.motionValue,
					})
					local label = weaponType .. " " .. slot .. " vs " .. monster.nameKey
					assert.truthy(result.damage > 0, label)
					assert.equal(result.evaded, false)
					local hits = math.ceil(monster.baseHp / result.damage)
					assert.truthy(hits >= 1, label)
					local committed = weaponType == "Greatsword"
						or slot == "Normal3"
						or slot == "Charge1"
						or slot == "Charge2"
					if committed then
						assert.truthy(hits <= 10, label .. " hits " .. tostring(hits))
					end
					if weaponType == "Greatsword" or slot == "Charge2" then
						assert.truthy(hits <= 6, label .. " hits " .. tostring(hits))
					end
					if slot == "Normal1" then
						local seconds = hits * move.recoveryEndSec
						assert.truthy(seconds <= 8, label .. " seconds " .. tostring(seconds))
					end
				end
			end
		end
	end)

	t.test("field cleaves farm EXP, materials, and Capture Cages without mutating the swarm", function()
		local spawned = FieldMobDomain.createFloorSwarm(floorCfg, dungeon)
		local spawnedSnapshot = cloneSwarm(spawned)
		local layout = DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, dungeon.dungeonSizeStuds)
		local anchor = spawned.mobs[1]
		local hunter = {
			userId = 1,
			x = anchor.x,
			z = anchor.z,
			alive = true,
		}
		assert.falsy(DungeonLayoutRules.isInsideBossArena(hunter.x, hunter.z, layout))

		local chaserId = nil
		local chaserStart = 0
		for _, mob in spawned.mobs do
			if mob.mobId ~= anchor.mobId then
				local homeDist = distance(hunter.x, hunter.z, mob.homeX, mob.homeZ)
				local mobDist = distance(hunter.x, hunter.z, mob.x, mob.z)
				if homeDist <= 85 and mobDist <= 55 and mobDist > 8 then
					chaserId = mob.mobId
					chaserStart = mobDist
					break
				end
			end
		end
		assert.truthy(chaserId ~= nil, "expected a B1F mob inside field aggro")

		local swarm = spawned
		local now = 0
		for _step = 1, 8 do
			now += 0.25
			local before = cloneSwarm(swarm)
			local stepped, attacks = FieldMobDomain.stepSwarm(swarm, floorCfg, dungeon, { hunter }, now, 0.25, zeroRng)
			assert.equal(type(attacks), "table")
			assert.deepEqual(swarm, before)
			swarm = stepped
		end
		local chaser = findMob(swarm, chaserId)
		local chased = distance(hunter.x, hunter.z, chaser.x, chaser.z)
		assert.truthy(chased < chaserStart, "mob should step toward the hunter")
		assert.equal(chaser.state, "Chase")

		local kills = 0
		local hunterExp = 0
		local eggCount = 0
		local materialCount = 0
		local damage = math.max(moss.baseHp, boar.baseHp)
		for _cycle = 1, 8 do
			if kills >= 20 then
				break
			end
			local before = cloneSwarm(swarm)
			local aliveBefore = countAlive(swarm)
			local outcome = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, dungeon, {
				userId = hunter.userId,
				attackerX = hunter.x,
				attackerZ = hunter.z,
				dirX = 0,
				dirZ = 1,
				range = dungeon.dungeonSizeStuds * 2,
				halfAngleDeg = 180,
				damage = damage,
				maxTargets = 8,
			}, now, zeroRng)
			assert.deepEqual(swarm, before)
			if aliveBefore > 0 then
				assert.truthy(outcome.killedCount > 0, "cleave should connect with living field mobs")
			end
			kills += outcome.killedCount
			hunterExp += outcome.totalHunterExp
			eggCount += #outcome.droppedEggIds
			for _, item in outcome.droppedItems do
				assert.truthy(item.count > 0)
				materialCount += item.count
			end
			swarm = outcome.nextSwarm
			now += floorCfg.mobRespawnSec
			local stepBefore = cloneSwarm(swarm)
			local stepped, attacks = FieldMobDomain.stepSwarm(swarm, floorCfg, dungeon, { hunter }, now, 0.1, zeroRng)
			assert.equal(type(attacks), "table")
			assert.deepEqual(swarm, stepBefore)
			swarm = stepped
		end

		assert.truthy(kills >= 20)
		assert.truthy(hunterExp > 0)
		-- Normal field monsters grant EXP and Gold only; items come from left-lane Mid-Bosses (Elites) and Bosses.
		assert.equal(materialCount, 0)
		assert.equal(eggCount, 0)
		assert.deepEqual(spawned, spawnedSnapshot)

		local eliteSwarm = FieldMobDomain.createCustomSwarm(floorCfg, dungeon, {
			{ monsterId = 11, count = 2 },
		})
		local eliteAnchor = eliteSwarm.mobs[1]
		local eliteOutcome = FieldMobDomain.applyPlayerCleave(eliteSwarm, floorCfg, dungeon, {
			userId = hunter.userId,
			attackerX = eliteAnchor.x,
			attackerZ = eliteAnchor.z,
			dirX = 0,
			dirZ = 1,
			range = dungeon.dungeonSizeStuds * 2,
			halfAngleDeg = 180,
			damage = 5000,
			maxTargets = 4,
		}, now, zeroRng)
		assert.truthy(eliteOutcome.killedCount >= 1)
		assert.truthy(#eliteOutcome.droppedItems > 0)
		assert.equal(#eliteOutcome.droppedEggIds, 0)
	end)

	t.test("party growth scales field HP immediately and holds it through the grace window", function()
		assert.equal(dungeon.scaleDownDelaySec, 10)
		assert.truthy(floorCfg.hpMults[4] > floorCfg.hpMults[1])
		local boss = dungeon.monstersById[floorCfg.bossMonsterId]
		assert.truthy(boss ~= nil)
		local session = DungeonSessionRules.createSession(
			floorCfg.floor,
			floorCfg.maxPlayers,
			dungeon.scaleDownDelaySec,
			moss.baseHp,
			boss.baseHp
		)
		local one = mustState(DungeonSessionRules.joinDungeon(session, 1, 0, floorCfg.hpMults))
		assert.equal(one.fieldMobScaling.effectivePlayerCount, 1)
		assert.near(one.fieldMobScaling.maxHp, moss.baseHp, 1e-6)
		assert.equal(one.fieldMobScaling.pendingScaleDown, nil)

		local four = one
		for userId = 2, 4 do
			four = mustState(DungeonSessionRules.joinDungeon(four, userId, 0, floorCfg.hpMults))
		end
		assert.equal(four.fieldMobScaling.effectivePlayerCount, 4)
		assert.equal(four.fieldMobScaling.pendingScaleDown, nil)
		assert.near(four.fieldMobScaling.maxHp, moss.baseHp * floorCfg.hpMults[4], 1e-6)
		assert.near(one.fieldMobScaling.maxHp, moss.baseHp, 1e-6)

		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, dungeon)
		local mossMob = nil
		for _, mob in swarm.mobs do
			if mob.monsterId == moss.id and mob.alive then
				mossMob = mob
				break
			end
		end
		assert.truthy(mossMob ~= nil)
		local damage = math.floor(mossMob.maxHp / 2)
		local wounded = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, dungeon, {
			userId = 1,
			attackerX = mossMob.x,
			attackerZ = mossMob.z,
			dirX = 0,
			dirZ = 1,
			range = 1,
			halfAngleDeg = 180,
			damage = damage,
			maxTargets = 1,
		}, 0, zeroRng)
		local woundedMob = wounded.nextSwarm.mobs[mossMob.mobId]
		assert.truthy(woundedMob.alive)
		assert.truthy(woundedMob.hp > 0 and woundedMob.hp < woundedMob.maxHp)
		local beforeRatio = woundedMob.hp / woundedMob.maxHp
		local woundedSnapshot = cloneSwarm(wounded.nextSwarm)
		local scaled = FieldMobDomain.syncPartyHpMultiplier(wounded.nextSwarm, floorCfg.hpMults[4])
		assert.deepEqual(wounded.nextSwarm, woundedSnapshot)
		assert.equal(scaled.hpMultiplier, floorCfg.hpMults[4])
		local scaledMob = scaled.mobs[mossMob.mobId]
		assert.truthy(scaledMob.maxHp > moss.baseHp)
		assert.near(scaledMob.hp / scaledMob.maxHp, beforeRatio, 0.02)
		local fullMob = nil
		for _, mob in scaled.mobs do
			if mob.mobId ~= mossMob.mobId and mob.alive then
				fullMob = mob
				break
			end
		end
		assert.truthy(fullMob ~= nil)
		assert.equal(fullMob.hp, fullMob.maxHp)
		assert.truthy(fullMob.maxHp > fullMob.baseMaxHp)

		local woundedMax = four.fieldMobScaling.maxHp
		four.fieldMobScaling.currentHp = woundedMax * 0.5
		local left = four
		for userId = 4, 2, -1 do
			left = DungeonSessionRules.leaveDungeon(left, userId, 0, floorCfg.hpMults)
		end
		assert.equal(left.fieldMobScaling.effectivePlayerCount, 4)
		assert.near(left.fieldMobScaling.maxHp, woundedMax, 1e-6)
		assert.truthy(left.fieldMobScaling.pendingScaleDown ~= nil)
		assert.equal(left.fieldMobScaling.pendingScaleDown.targetCount, 1)
		assert.equal(left.fieldMobScaling.pendingScaleDown.applyAt, dungeon.scaleDownDelaySec)

		local during = DungeonSessionRules.tick(left, dungeon.scaleDownDelaySec - 0.001, floorCfg.hpMults)
		assert.equal(during.fieldMobScaling.effectivePlayerCount, 4)
		assert.near(during.fieldMobScaling.maxHp, woundedMax, 1e-6)
		assert.near(during.fieldMobScaling.currentHp, woundedMax * 0.5, 1e-4)
		assert.truthy(during.fieldMobScaling.pendingScaleDown ~= nil)
		local held = FieldMobDomain.syncPartyHpMultiplier(scaled, floorCfg.hpMults[4])
		assert.equal(held.hpMultiplier, floorCfg.hpMults[4])
		assert.equal(held.mobs[mossMob.mobId].maxHp, scaledMob.maxHp)

		local expired = DungeonSessionRules.tick(left, dungeon.scaleDownDelaySec, floorCfg.hpMults)
		assert.equal(expired.fieldMobScaling.effectivePlayerCount, 1)
		assert.equal(expired.fieldMobScaling.pendingScaleDown, nil)
		assert.near(expired.fieldMobScaling.maxHp, moss.baseHp, 1e-6)
		assert.near(expired.fieldMobScaling.currentHp, moss.baseHp * 0.5, 1e-4)

		local scaledSnapshot = cloneSwarm(scaled)
		local restored = FieldMobDomain.syncPartyHpMultiplier(scaled, floorCfg.hpMults[1])
		assert.deepEqual(scaled, scaledSnapshot)
		assert.equal(restored.hpMultiplier, 1)
		assert.equal(restored.mobs[mossMob.mobId].maxHp, moss.baseHp)
		assert.near(restored.mobs[mossMob.mobId].hp / restored.mobs[mossMob.mobId].maxHp, beforeRatio, 0.02)
		assert.near(four.fieldMobScaling.maxHp, woundedMax, 1e-6)
	end)

	t.test("B1F packs spawn clumped inside the hunt zone and outside every safe zone", function()
		assert.equal(FieldMobDomain.PACK_TARGET_SIZE, 6)
		assert.equal(FieldMobDomain.PACK_RADIUS_STUDS, 12)
		assert.equal(FieldMobDomain.PACK_AGGRO_RADIUS_STUDS, 24)
		local spawned = FieldMobDomain.createFloorSwarm(floorCfg, dungeon)
		assert.equal(#spawned.mobs, 16)
		local layout =
			DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, dungeon.dungeonSizeStuds, {
				bossArenaDiameter = floorCfg.bossArenaDiameter,
				portalToBossDist = floorCfg.portalToBossDist,
			})
		local neighborRadius = 2 * FieldMobDomain.PACK_RADIUS_STUDS
		for _, mob in spawned.mobs do
			assert.truthy(DungeonLayoutRules.isInFieldHuntZone(mob.x, mob.z, layout))
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout))
			assert.equal(mob.homeX, mob.x)
			assert.equal(mob.homeZ, mob.z)
			local neighbors = 0
			for _, other in spawned.mobs do
				if other.mobId ~= mob.mobId and distance(mob.x, mob.z, other.x, other.z) <= neighborRadius then
					neighbors += 1
				end
			end
			assert.truthy(neighbors >= 2, "mob " .. tostring(mob.mobId) .. " neighbors " .. tostring(neighbors))
		end

		local tiny = FieldMobDomain.createCustomSwarm(floorCfg, dungeon, { { monsterId = moss.id, count = 1 } })
		assert.equal(#tiny.mobs, 1)
		assert.truthy(DungeonLayoutRules.isInFieldHuntZone(tiny.mobs[1].x, tiny.mobs[1].z, layout))
		assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(tiny.mobs[1].x, tiny.mobs[1].z, layout))
		local small = FieldMobDomain.createCustomSwarm(floorCfg, dungeon, { { monsterId = moss.id, count = 3 } })
		assert.equal(#small.mobs, 3)
		for _, mob in small.mobs do
			assert.truthy(DungeonLayoutRules.isInFieldHuntZone(mob.x, mob.z, layout))
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout))
		end

		for _, count in { 100, 150 } do
			local packed =
				FieldMobDomain.createCustomSwarm(floorCfg, dungeon, { { monsterId = moss.id, count = count } })
			assert.equal(#packed.mobs, count)
			for _, mob in packed.mobs do
				assert.truthy(DungeonLayoutRules.isInFieldHuntZone(mob.x, mob.z, layout), "count " .. tostring(count))
				assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout), "count " .. tostring(count))
			end
		end
	end)

	t.test("wide pack cleave chains aggro to nearby unhit members and leaves distant packs idle", function()
		local spawned = FieldMobDomain.createFloorSwarm(floorCfg, dungeon)
		local before = cloneSwarm(spawned)
		local anchor = spawned.mobs[1]
		local outcome = FieldMobDomain.applyPlayerCleave(spawned, floorCfg, dungeon, {
			userId = 7,
			attackerX = anchor.x,
			attackerZ = anchor.z,
			dirX = 0,
			dirZ = 1,
			range = 10,
			halfAngleDeg = 180,
			damage = 1,
			maxTargets = 16,
		}, 0, zeroRng)
		assert.deepEqual(spawned, before)
		assert.truthy(#outcome.hits >= 2, "pack cleave should hit multiple clumped mobs")

		local hitIds: { [number]: boolean } = {}
		for _, hit in outcome.hits do
			hitIds[hit.mobId] = true
		end
		local chained = 0
		local distantIdle = 0
		for _, mob in outcome.nextSwarm.mobs do
			if mob.alive and not hitIds[mob.mobId] then
				local nearHit = false
				for _, hit in outcome.hits do
					if distance(mob.x, mob.z, hit.x, hit.z) <= FieldMobDomain.PACK_AGGRO_RADIUS_STUDS then
						nearHit = true
						break
					end
				end
				if nearHit then
					assert.equal(mob.targetUserId, 7)
					assert.equal(mob.state, "Chase")
					chained += 1
				else
					local farFromHits = true
					for _, hit in outcome.hits do
						if distance(mob.x, mob.z, hit.x, hit.z) <= FieldMobDomain.PACK_AGGRO_RADIUS_STUDS then
							farFromHits = false
						end
					end
					if farFromHits then
						assert.equal(mob.targetUserId, nil)
						distantIdle += 1
					end
				end
			end
		end
		assert.truthy(chained >= 1, "nearby unhit pack members should chain aggro")
		assert.truthy(distantIdle >= 1, "distant packs should stay idle")

		local invalid = FieldMobDomain.applyPlayerCleave(spawned, floorCfg, dungeon, {
			userId = 0,
			attackerX = anchor.x,
			attackerZ = anchor.z,
			dirX = 0,
			dirZ = 1,
			range = 10,
			halfAngleDeg = 180,
			damage = 1,
			maxTargets = 16,
		}, 0, zeroRng)
		assert.deepEqual(spawned, before)
		for _, mob in invalid.nextSwarm.mobs do
			assert.equal(mob.targetUserId, nil)
		end
	end)

	t.test("guaranteed elite rolls bypass the field chance cap and B1 starts empty", function()
		local function always(sample: number): () -> number
			return function()
				return sample
			end
		end
		local input = {
			source = "FieldMob",
			floor = 1,
			baseDropChance = 1,
			magicFindBonus = 0,
			weaponTemplates = {
				{
					id = 11,
					weaponType = "Greatsword",
					tier = 1,
					baseDamage = 30,
					nameKey = "Weapon.Test",
				},
			},
			armorTemplates = {},
			accessoryTemplates = {},
			gradeStatMultById = { [1] = 1, [2] = 1, [3] = 1, [4] = 1, [5] = 1 },
		}
		assert.equal(EquipmentDropRules.rollDrop(input, "capped", always(0.8)), nil)
		input.guaranteed = true
		local dropped = EquipmentDropRules.rollDrop(input, "elite", always(0.99))
		assert.truthy(dropped)
		assert.equal(dropped.category, "Weapon")

		local swarm = FieldMobDomain.createFloorSwarm(sheetFloor, dungeon)
		assert.equal(#swarm.mobs, 0)
		assert.equal(swarm.nextMobId, 1)
		assert.truthy(#swarm.packs > 0)
		for _, pack in swarm.packs do
			assert.equal(pack.lifecycle, "Pending")
		end
	end)
end
