--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")
local MobCollisionRules = require("../../src/ReplicatedStorage/Shared/Rules/MobCollisionRules")
local MobMotionCodec = require("../../src/ReplicatedStorage/Shared/Util/MobMotionCodec")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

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
		mobWeapons = readRows("MobWeaponDataSheet.txt"),
	})
end

local function zeroRng(): number
	return 0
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
	for _, proj in swarm.projectiles do
		local copy = {}
		for key, value in proj do
			copy[key] = value
		end
		table.insert(projectiles, copy)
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
	local previousHunters
	if swarm.previousHunters then
		previousHunters = {}
		for id, p in swarm.previousHunters do
			previousHunters[id] = table.clone(p)
		end
	end
	return {
		previousHunters = previousHunters,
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
	error("missing mob " .. tostring(mobId), 2)
end

local function isolate(swarm, mobId: number, x: number, z: number)
	local copy = cloneSwarm(swarm)
	for _, mob in copy.mobs do
		if mob.mobId == mobId then
			mob.alive = true
			mob.hp = mob.maxHp
			mob.state = "Idle"
			mob.targetUserId = nil
			mob.attackCooldownEnd = 0
			mob.respawnAt = nil
			mob.x = x
			mob.z = z
			mob.homeX = x
			mob.homeZ = z
		else
			mob.alive = false
			mob.hp = 0
			mob.state = "Dead"
			mob.targetUserId = nil
			mob.respawnAt = nil
		end
	end
	copy.projectiles = {}
	return copy
end

local function minPairGap(swarm): number
	local gap = math.huge
	local alive = {}
	for _, mob in swarm.mobs do
		if mob.alive then
			table.insert(alive, mob)
		end
	end
	for i = 1, #alive - 1 do
		for j = i + 1, #alive do
			local dx = alive[i].x - alive[j].x
			local dz = alive[i].z - alive[j].z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist < gap then
				gap = dist
			end
		end
	end
	return gap
end

return function(t: any)
	local assert = t.assert
	local data = loadDungeon()
	local floorCfg = data.floorList[1]
	local layout = DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds)
	local mixedPool = {
		{ monsterId = 1, count = 40 },
		{ monsterId = 2, count = 40 },
		{ monsterId = 3, count = 40 },
	}

	local function surround(count: number)
		local floor = data.floorsByNumber[15]
		local hunter = { userId = 1, x = 0, z = 130, alive = true }
		local swarm = FieldMobDomain.createFloorSwarm(floor, data)
		swarm = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, 0, 0, zeroRng)
		assert.truthy(#swarm.mobs >= count)
		for i, m in swarm.mobs do
			if i <= count then
				local a = i * 2 * math.pi / count
				local d = if i % 2 == 0 then 5 else 8
				m.x, m.z, m.monsterId = d * math.sin(a), 130 + d * math.cos(a), 2
				m.state = "Idle"
				m.attackEndAt = nil
				m.attackHitAt = nil
				m.attackCooldownEnd = 0
				m.targetUserId = 1
			else
				m.alive = false
				m.hp = 0
				m.state = "Dead"
			end
		end
		return swarm, floor, hunter
	end

	t.test("only a blocked sword or hammer can start from the second row up to existing hit reach", function()
		local function start(
			id: number,
			d: number,
			frontX: number,
			frontZ: number,
			frontId: number,
			otherTarget: boolean?
		)
			local swarm, floor, hunter = surround(2)
			local rear, front = swarm.mobs[1], swarm.mobs[2]
			rear.x, rear.z, rear.monsterId = d, 130, id
			front.x, front.z, front.monsterId = frontX, 130 + frontZ, frontId
			front.attackCooldownEnd = 10
			local players = { hunter }
			if otherTarget then
				front.targetUserId = 2
				table.insert(players, { userId = 2, x = -1, z = 130, alive = true })
			end
			local nextSwarm = FieldMobDomain.stepSwarm(swarm, floor, data, players, 1, 0.1, zeroRng)
			return findMob(nextSwarm, rear.mobId)
		end
		for id, limit in { 7.75, 8.5 } do
			assert.equal(start(id, limit, 3.2, 0, 2).state, "Attack")
			assert.equal(start(id, limit + 0.01, 3.2, 0, 2).state, "Chase")
			assert.equal(start(id, limit, 0, 4, 2).state, "Chase")
			assert.equal(start(id, limit, 3.2, 0, 2, true).state, "Chase")
			assert.equal(start(id, limit, 3.2, 0, 3).state, "Chase")
			assert.equal(start(id, limit, 7, 0, 2).state, "Chase")
		end
	end)

	t.test("second row waits in place until the front dies and still checks reach at impact", function()
		local swarm, floor, hunter = surround(2)
		local rear, front = swarm.mobs[1], swarm.mobs[2]
		rear.x, rear.z = 8, 130
		front.x, front.z = 3.2, 130
		rear.attackCooldownEnd = 3
		front.attackCooldownEnd = 10
		local waiting = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, 1, 0.1, zeroRng)
		assert.near(waiting.mobs[1].x, 8, 1e-6)
		local blocker = waiting.mobs[2]
		blocker.alive = false
		blocker.hp = 0
		blocker.state = "Dead"
		local chasing = FieldMobDomain.stepSwarm(waiting, floor, data, { hunter }, 1.1, 0.1, zeroRng)
		assert.equal(chasing.mobs[1].state, "Chase")
		assert.truthy(chasing.mobs[1].x < 8)
		rear.attackCooldownEnd = 0
		local attacking = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, 1, 0.1, zeroRng)
		local hitAt = attacking.mobs[1].attackHitAt
		assert.truthy(hitAt ~= nil)
		local _, hits = FieldMobDomain.stepSwarm(attacking, floor, data, { hunter }, hitAt, 0.1, zeroRng)
		assert.equal(#hits, 1)
		hunter.x = -1
		local _, miss = FieldMobDomain.stepSwarm(attacking, floor, data, { hunter }, hitAt, 0.1, zeroRng)
		assert.equal(#miss, 0)
	end)

	t.test("B15 two rows settle without increasing simultaneous melee turns, then pursue again", function()
		local swarm, floor, hunter = surround(14)
		local travel, hits = 0, 0
		for step = 1, 100 do
			local nextSwarm, attacks = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, step / 10, 0.1, zeroRng)
			local active = 0
			for i = 1, 14 do
				local m, b = nextSwarm.mobs[i], swarm.mobs[i]
				if m.state == "Attack" then
					active += 1
				end
				if step > 20 then
					travel += math.sqrt((m.x - b.x) ^ 2 + (m.z - b.z) ^ 2)
				end
			end
			assert.truthy(active <= 4)
			if step > 20 then
				hits += #attacks
			end
			swarm = nextSwarm
		end
		assert.truthy(travel / 14 < 10, "mean path over eight seconds: " .. tostring(travel / 14))
		assert.truthy(hits > 0 and hits <= 40)
		hunter.z = 160
		for step = 101, 111 do
			swarm = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, step / 10, 0.1, zeroRng)
		end
		for i = 1, 14 do
			assert.equal(swarm.mobs[i].state, "Chase")
		end
	end)

	t.test("120 mixed melee and projectile mobs step with spatial-hash separation", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, mixedPool)
		assert.equal(#swarm.mobs, 120)
		assert.equal(#swarm.projectiles, 0)
		assert.truthy(minPairGap(swarm) >= 4.5 - 0.05)

		local idle = swarm
		for step = 1, 8 do
			local before = cloneSwarm(idle)
			local stepped = FieldMobDomain.stepSwarm(idle, floorCfg, data, {}, step, 0.25, zeroRng)
			assert.deepEqual(idle, before)
			idle = stepped
		end
		assert.truthy(minPairGap(idle) >= 4.5 - 0.05)

		local hunter = { userId = 1, x = 0, z = 100, alive = true }
		assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout))
		local chased = idle
		local now = 0
		for _step = 1, 16 do
			now += 0.25
			local before = cloneSwarm(chased)
			local stepped = FieldMobDomain.stepSwarm(chased, floorCfg, data, { hunter }, now, 0.25, zeroRng)
			assert.deepEqual(chased, before)
			chased = stepped
		end

		assert.equal(#chased.mobs, 120)
		for _, mob in chased.mobs do
			assert.truthy(mob.alive)
			assert.falsy(DungeonLayoutRules.isInsideBossArena(mob.x, mob.z, layout))
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout))
		end

		local stacked = cloneSwarm(idle)
		local index = 0
		for _, mob in stacked.mobs do
			index += 1
			local col = (index - 1) % 12
			local row = math.floor((index - 1) / 12)
			mob.x = -22 + col * 4
			mob.z = 80 + row * 4
			mob.homeX = mob.x
			mob.homeZ = mob.z
			mob.targetUserId = nil
		end
		assert.truthy(minPairGap(stacked) < 4.5)
		local separated = stacked
		for _pass = 1, 40 do
			separated = FieldMobDomain.stepSwarm(separated, floorCfg, data, {}, 1, 0, zeroRng)
			for _, mob in separated.mobs do
				mob.homeX = mob.x
				mob.homeZ = mob.z
			end
		end
		assert.truthy(minPairGap(separated) >= 4.5 - 0.05)
		for _, mob in separated.mobs do
			assert.falsy(DungeonLayoutRules.isInsideBossArena(mob.x, mob.z, layout))
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout))
		end
	end)

	t.test("delayed HitTimingSec lands on the configured tick and death cancels the windup", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 1, count = 1 } })
		local attacker = isolate(swarm, 1, 20, 40)
		local melee = { userId = 8, x = 23, z = 40, alive = true }
		local started, startEvents = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { melee }, 0, 0.1, zeroRng)
		assert.equal(#startEvents, 0)
		assert.equal(findMob(started, 1).state, "Attack")
		assert.equal(findMob(started, 1).attackSeq, 1)

		local early, earlyEvents = FieldMobDomain.stepSwarm(started, floorCfg, data, { melee }, 0.33, 0.33, zeroRng)
		assert.equal(#earlyEvents, 0)
		local hit, hitEvents = FieldMobDomain.stepSwarm(early, floorCfg, data, { melee }, 0.34, 0.01, zeroRng)
		assert.equal(#hitEvents, 1)
		assert.equal(hitEvents[1].damage, 8)
		assert.equal(findMob(hit, 1).attackHitResolved, true)

		local winding, _ = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { melee }, 0, 0.1, zeroRng)
		local killed = FieldMobDomain.applyPlayerCleave(winding, floorCfg, data, {
			userId = 8,
			attackerX = 20,
			attackerZ = 40,
			dirX = 0,
			dirZ = 1,
			range = 4,
			halfAngleDeg = 180,
			damage = 9999,
			maxTargets = 1,
		}, 0.1, zeroRng)
		assert.truthy(killed.hits[1].killed)
		assert.equal(findMob(killed.nextSwarm, 1).attackHitAt, nil)
		assert.equal(findMob(killed.nextSwarm, 1).attackEndAt, nil)
		assert.truthy(findMob(killed.nextSwarm, 1).attackHitResolved)
		local afterDeath, deathEvents =
			FieldMobDomain.stepSwarm(killed.nextSwarm, floorCfg, data, { melee }, 0.34, 0.24, zeroRng)
		assert.equal(#deathEvents, 0)
		assert.falsy(findMob(afterDeath, 1).alive)
	end)

	t.test("authoritative bolts start at the muzzle and sweep the nearest moving target", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 3, count = 1 } })
		local shooter = isolate(swarm, 1, 20, 60)
		local aim = { userId = 4, x = 20, z = 80, alive = true }
		local crossing = { userId = 5, x = 10, z = 69.5, alive = true }
		local release = data.mobWeaponsById[3].hitTimingSec
		local wind = FieldMobDomain.stepSwarm(shooter, floorCfg, data, { aim }, 0, 0.1, zeroRng)
		local fired, _, events =
			FieldMobDomain.stepSwarm(wind, floorCfg, data, { aim, crossing }, release, 0.1, zeroRng)
		local bolt = fired.projectiles[1]
		assert.near(bolt.z, 60, 1e-6)
		assert.near(events[1].vz, 38, 1e-6)
		assert.near(events[1].vx, 0, 1e-6)
		local near = { userId = 6, x = 20, z = 69, alive = true }
		local _, hits, impacts =
			FieldMobDomain.stepSwarm(fired, floorCfg, data, { aim, near }, release + 0.5, 0.5, zeroRng)
		assert.equal(#hits, 1)
		assert.equal(hits[1].targetUserId, 6)
		assert.near(impacts[1].z, 65.7, 0.001)
		crossing.x = 30
		local _, moving = FieldMobDomain.stepSwarm(fired, floorCfg, data, { crossing }, release + 0.5, 0.5, zeroRng)
		assert.equal(#moving, 1)
		bolt.maxDistSq = 4
		local expired, miss = FieldMobDomain.stepSwarm(fired, floorCfg, data, { near }, release + 0.5, 0.5, zeroRng)
		assert.equal(#miss, 0)
		assert.equal(#expired.projectiles, 0)
	end)

	t.test("lob locks touchdown, skips interceptors and resolves one area hit per hunter", function()
		local cfg = table.clone(data)
		cfg.mobWeaponsById = table.clone(data.mobWeaponsById)
		local lob = table.clone(data.mobWeaponsById[3])
		lob.hitTimingSec = 0.4
		lob.attackMode = "Lob"
		lob.projectileSpeed = 30
		lob.projectileMaxRange = 30
		lob.hitRadius = 5
		cfg.mobWeaponsById[3] = lob
		local shooter =
			isolate(FieldMobDomain.createCustomSwarm(floorCfg, cfg, { { monsterId = 3, count = 1 } }), 1, 20, 60)
		local aim = { userId = 4, x = 20, z = 80, alive = true }
		local wind = FieldMobDomain.stepSwarm(shooter, floorCfg, cfg, { aim }, 0, 0.1, zeroRng)
		local fired, _, events = FieldMobDomain.stepSwarm(wind, floorCfg, cfg, { aim }, 0.4, 0.1, zeroRng)
		assert.equal(#events, 1)
		assert.near(events[1].maxRange, 20, 1e-5)
		assert.near(events[1].vz, 20, 1e-5)
		aim.x = 30
		local players = {
			aim,
			{ userId = 5, x = 20, z = 70, alive = true },
			{ userId = 6, x = 20, z = 80, alive = true },
			{ userId = 7, x = 23, z = 80, alive = true },
			{ userId = 8, x = 20, z = 80, alive = false },
		}
		local mid, early = FieldMobDomain.stepSwarm(fired, floorCfg, cfg, players, 0.9, 0.5, zeroRng)
		assert.equal(#early, 0)
		assert.equal(#mid.projectiles, 1)
		local landed, hits = FieldMobDomain.stepSwarm(mid, floorCfg, cfg, players, 1.4, 0.5, zeroRng)
		assert.equal(#hits, 2)
		assert.equal(hits[1].targetUserId + hits[2].targetUserId, 13)
		assert.equal(#landed.projectiles, 0)
		local _, late = FieldMobDomain.stepSwarm(landed, floorCfg, cfg, players, 1.5, 0.1, zeroRng)
		assert.equal(#late, 0)
	end)

	t.test("projectile mobs spawn at HitTimingSec, travel, hit, expire, and cap at 128", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 3, count = 1 } })
		local shooter = isolate(swarm, 1, 20, 40)
		local target = { userId = 4, x = 20, z = 58, alive = true }
		local started, startEvents, startProj =
			FieldMobDomain.stepSwarm(shooter, floorCfg, data, { target }, 0, 0.1, zeroRng)
		assert.equal(#startEvents, 0)
		assert.equal(#startProj, 0)
		assert.equal(findMob(started, 1).state, "Attack")

		local spawned, spawnAttacks, spawnEvents = FieldMobDomain.stepSwarm(
			started,
			floorCfg,
			data,
			{ target },
			data.mobWeaponsById[3].hitTimingSec,
			0,
			zeroRng
		)
		assert.equal(#spawnAttacks, 0)
		assert.equal(#spawnEvents, 1)
		assert.equal(spawnEvents[1].kind, "Spawn")
		assert.equal(#spawned.projectiles, 1)
		local bolt = spawned.projectiles[1]
		assert.near(bolt.y, findMob(spawned, 1).y + 0.5, 1e-6)
		assert.near(math.sqrt(bolt.vx * bolt.vx + bolt.vz * bolt.vz), 38, 1e-6)

		local flying = spawned
		local hit = false
		local now = data.mobWeaponsById[3].hitTimingSec
		for _step = 1, 20 do
			now += 0.05
			local nextSwarm, attacks, events =
				FieldMobDomain.stepSwarm(flying, floorCfg, data, { target }, now, 0.05, zeroRng)
			flying = nextSwarm
			if #attacks > 0 then
				assert.equal(attacks[1].targetUserId, 4)
				assert.equal(attacks[1].damage, 22)
				local sawHit = false
				for _, event in events do
					if event.kind == "Hit" then
						sawHit = true
					end
				end
				assert.truthy(sawHit)
				hit = true
				break
			end
		end
		assert.truthy(hit)
		assert.equal(#flying.projectiles, 0)

		local missTarget = { userId = 4, x = 20, z = 60, alive = true }
		local missStart = isolate(swarm, 1, 20, 40)
		local missWind, _, _ = FieldMobDomain.stepSwarm(missStart, floorCfg, data, { missTarget }, 0, 0.1, zeroRng)
		local missSpawn, _, missSpawnEvents = FieldMobDomain.stepSwarm(
			missWind,
			floorCfg,
			data,
			{ missTarget },
			data.mobWeaponsById[3].hitTimingSec,
			0,
			zeroRng
		)
		assert.equal(missSpawnEvents[1].kind, "Spawn")
		local expired = missSpawn
		local sawExpire = false
		now = data.mobWeaponsById[3].hitTimingSec
		for _step = 1, 30 do
			now += 0.1
			local nextSwarm, attacks, events = FieldMobDomain.stepSwarm(expired, floorCfg, data, {}, now, 0.1, zeroRng)
			expired = nextSwarm
			assert.equal(#attacks, 0)
			for _, event in events do
				if event.kind == "Expire" then
					sawExpire = true
				end
			end
			if #expired.projectiles == 0 then
				break
			end
		end
		assert.truthy(sawExpire)
		assert.equal(#expired.projectiles, 0)

		local packed = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 3, count = 129 } })
		assert.equal(#packed.mobs, 129)
		local packedHunter = { userId = 9, x = 0, z = 50, alive = true }
		for _, mob in packed.mobs do
			mob.x = packedHunter.x
			mob.z = packedHunter.z + 12
			mob.homeX = mob.x
			mob.homeZ = mob.z
			mob.attackCooldownEnd = 0
		end
		local packedWind, _, _ = FieldMobDomain.stepSwarm(packed, floorCfg, data, { packedHunter }, 0, 0.1, zeroRng)
		local packedSpawn, _, packedEvents = FieldMobDomain.stepSwarm(
			packedWind,
			floorCfg,
			data,
			{ packedHunter },
			data.mobWeaponsById[3].hitTimingSec,
			0,
			zeroRng
		)
		assert.equal(#packedSpawn.projectiles, FieldMobDomain.MAX_ACTIVE_PROJECTILES)
		local expireCount = 0
		local spawnCount = 0
		for _, event in packedEvents do
			if event.kind == "Expire" then
				expireCount += 1
			elseif event.kind == "Spawn" then
				spawnCount += 1
			end
		end
		assert.equal(spawnCount, 129)
		assert.equal(expireCount, 1)
	end)

	t.test("120 mixed mobs stay outside 4 player collision circles and melee still hits at AttackRange", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, mixedPool)
		assert.equal(#swarm.mobs, 120)
		local players = {
			{ userId = 1, x = 0, z = 90, alive = true },
			{ userId = 2, x = 14, z = 92, alive = true },
			{ userId = 3, x = -14, z = 92, alive = true },
			{ userId = 4, x = 0, z = 106, alive = true },
		}
		for _, hunter in players do
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout))
		end

		local stacked = cloneSwarm(swarm)
		local index = 0
		for _, mob in stacked.mobs do
			index += 1
			local hunter = players[((index - 1) % 4) + 1]
			mob.x = hunter.x
			mob.z = hunter.z
			mob.homeX = hunter.x
			mob.homeZ = hunter.z
			mob.targetUserId = hunter.userId
		end

		local chased = stacked
		local now = 0
		for _step = 1, 24 do
			now += 0.25
			local before = cloneSwarm(chased)
			local stepped = FieldMobDomain.stepSwarm(chased, floorCfg, data, players, now, 0.25, zeroRng)
			assert.deepEqual(chased, before)
			chased = stepped
		end

		local penetrations = 0
		for _, mob in chased.mobs do
			assert.truthy(mob.alive)
			local monster = data.monstersById[mob.monsterId]
			local profile = DungeonTableLoader.resolveMobCombatProfile(monster, data.mobWeaponsById)
			local mobRadius = MobCollisionRules.resolveMobCollisionRadius(
				nil,
				if monster ~= nil then monster.headHitHeightStuds else nil
			)
			mobRadius = math.min(mobRadius, math.max(0.8, profile.attackRange - MobCollisionRules.PLAYER_RADIUS - 0.5))
			local minDist = mobRadius + MobCollisionRules.PLAYER_RADIUS
			for _, hunter in players do
				local dx = mob.x - hunter.x
				local dz = mob.z - hunter.z
				local gap = math.sqrt(dx * dx + dz * dz)
				if gap < minDist - 0.05 then
					penetrations += 1
				end
			end
		end
		assert.equal(penetrations, 0)

		local meleeSwarm = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 1, count = 1 } })
		local attacker = isolate(meleeSwarm, 1, 20, 40)
		local melee = { userId = 8, x = 24, z = 40, alive = true }
		local profile = DungeonTableLoader.resolveMobCombatProfile(data.monstersById[1], data.mobWeaponsById)
		assert.truthy(profile.attackRange >= 6)
		local started, startEvents = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { melee }, 0, 0.1, zeroRng)
		assert.equal(#startEvents, 0)
		assert.equal(findMob(started, 1).state, "Attack")
		local hit, hitEvents = FieldMobDomain.stepSwarm(started, floorCfg, data, { melee }, 0.34, 0.34, zeroRng)
		assert.equal(#hitEvents, 1)
		assert.equal(hitEvents[1].targetUserId, 8)
		assert.equal(hitEvents[1].damage, 8)
		local hitMob = findMob(hit, 1)
		local hitDx = hitMob.x - melee.x
		local hitDz = hitMob.z - melee.z
		assert.truthy(math.sqrt(hitDx * hitDx + hitDz * hitDz) <= profile.attackRange + 0.05)
	end)

	t.test("encodeChunked packs 120 motion entries into four packets with attackSeq", function()
		local swarm = FieldMobDomain.createCustomSwarm(floorCfg, data, mixedPool)
		local hunter = { userId = 1, x = 0, z = 50, alive = true }
		local stepped = FieldMobDomain.stepSwarm(swarm, floorCfg, data, { hunter }, 0.2, 0.2, zeroRng)
		local entries = FieldMobDomain.toMotionEntries(stepped)
		assert.equal(#entries, 120)
		local packets = MobMotionCodec.encodeChunked(floorCfg.floor, 12.5, entries)
		assert.equal(#packets, 4)
		local restored = {}
		for _, packet in packets do
			assert.truthy(buffer.len(packet) <= 856)
			assert.truthy(buffer.len(packet) <= 900)
			local _, _, decoded = MobMotionCodec.decode(packet)
			assert.truthy(decoded ~= nil)
			for _, entry in decoded :: { MobMotionCodec.MobMotionEntry } do
				table.insert(restored, entry)
			end
		end
		assert.equal(#restored, 120)
		for index, source in entries do
			assert.equal(restored[index].mobId, source.mobId)
			assert.equal(restored[index].attackSeq, source.attackSeq)
		end
	end)

	t.test("authored packs reserve attack slots and keep spawn homes apart", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		assert.truthy(#swarm.mobs >= 4)
		for i, mob in swarm.mobs do
			for j = 1, i - 1 do
				local other = swarm.mobs[j]
				local gap = math.sqrt((mob.x - other.x) ^ 2 + (mob.z - other.z) ^ 2)
				assert.truthy(gap >= 4.5 - 0.05, "spawn overlap")
			end
		end
		local hunter = { userId = 42, x = pack.anchorX, z = pack.anchorZ + 4, alive = true }
		if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
			hunter.z = pack.anchorZ - 4
		end
		for _, mob in swarm.mobs do
			mob.x = hunter.x + 3
			mob.z = hunter.z
			mob.targetUserId = 42
			mob.attackCooldownEnd = 0
		end
		local attacking = 0
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, 1, 0.1, zeroRng)
		for _, mob in swarm.mobs do
			if mob.state == "Attack" then
				attacking += 1
			end
		end
		assert.truthy(attacking <= 7, "windup slot cap")
		assert.truthy(attacking >= 1, "at least one committed attacker")
	end)

	t.test("authored packs do not fire from safety and heavy swings miss behind", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		local safe = { userId = 7, x = 0, z = layout.dungeonEntrance.z, alive = true }
		assert.truthy(DungeonLayoutRules.isSafeFromFieldMobs(safe.x, safe.z, layout))
		local guarded, safeHits = FieldMobDomain.stepSwarm(swarm, authored, data, { safe }, 1, 0.1, zeroRng)
		assert.equal(#safeHits, 0)
		for _, mob in guarded.mobs do
			assert.falsy(mob.state == "Attack")
		end

		local heavy = FieldMobDomain.createCustomSwarm(floorCfg, data, { { monsterId = 2, count = 1 } })
		local attacker = isolate(heavy, 1, 20, 40)
		local front = { userId = 8, x = 20, z = 45, alive = true }
		local started = FieldMobDomain.stepSwarm(attacker, floorCfg, data, { front }, 0, 0.1, zeroRng)
		assert.equal(findMob(started, 1).state, "Attack")
		local behind = { userId = 8, x = 20, z = 35, alive = true }
		local _, behindHits = FieldMobDomain.stepSwarm(started, floorCfg, data, { behind }, 0.46, 0.46, zeroRng)
		assert.equal(#behindHits, 0)
	end)

	t.test("close wand, lob and crossbow hold ground and attack instead of retreating", function()
		local floor = data.floorsByNumber[1]
		local hunter = { userId = 42, x = 0, z = 100, alive = true }
		for _, weaponId in { 3, 4, 6 } do
			local cfg = table.clone(data)
			cfg.monstersById = table.clone(data.monstersById)
			local swarm = FieldMobDomain.createFloorSwarm(floor, cfg)
			swarm = FieldMobDomain.stepSwarm(swarm, floor, cfg, { hunter }, 0, 0, zeroRng)
			local shooter = swarm.mobs[1]
			local monster = table.clone(data.monstersById[shooter.monsterId])
			monster.mobWeaponId = weaponId
			cfg.monstersById[shooter.monsterId] = monster
			for _, mob in swarm.mobs do
				if mob ~= shooter then
					mob.alive = false
					mob.hp = 0
					mob.state = "Dead"
				end
			end
			shooter.x, shooter.z = 6, 100
			shooter.targetUserId = 42
			shooter.state = "Idle"
			shooter.attackCooldownEnd = 0
			shooter.attackEndAt = nil
			shooter.attackHitAt = nil
			for _, dt in { 0, 0.1 } do
				local nextState = FieldMobDomain.stepSwarm(swarm, floor, cfg, { hunter }, 2, dt, zeroRng)
				local moved = findMob(nextState, shooter.mobId)
				assert.near(moved.x, 6, 1e-6)
				assert.near(moved.z, 100, 1e-6)
				assert.equal(moved.state, "Attack")
				assert.near(moved.attackHitAt, 2 + data.mobWeaponsById[weaponId].hitTimingSec, 1e-6)
			end
		end
	end)

	t.test("B15 moving hunter draws out-of-range mobs directly before they reserve nearby positions", function()
		local floor = data.floorsByNumber[15]
		local swarm = FieldMobDomain.createFloorSwarm(floor, data)
		local hunter = { userId = 1, x = 0, z = 130, alive = true }
		local pursuits, melee, ranged = 0, false, false
		for step = 1, 100 do
			hunter.z = 130 + math.min(step, 35) * 0.9
			local before = swarm
			swarm = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, step / 10, 0.1, zeroRng)
			for _, prev in before.mobs do
				local mob = findMob(swarm, prev.mobId)
				local weapon = data.mobWeaponsById[data.monstersById[mob.monsterId].mobWeaponId]
				-- Routing runs before separation. A stationary waiter may be pushed
				-- out of reach at the end of the tick and pursue on the next one.

				local dist = math.sqrt((prev.x - hunter.x) ^ 2 + (prev.z - hunter.z) ^ 2)
				if mob.state == "Chase" and mob.targetUserId == 1 and dist > weapon.attackRange + 2 then
					pursuits += 1
					melee = melee or weapon.attackMode == "Melee"
					ranged = ranged or weapon.attackMode ~= "Melee"
					assert.near(mob.routeIntentX, hunter.x, 1e-5)
					assert.near(mob.routeIntentZ, hunter.z, 1e-5)
				end
			end
		end
		assert.truthy(pursuits > 0 and melee and ranged)
	end)

	t.test("authored packs keep illegal flank reservations off water and the hunter center", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		local floorLayout =
			DungeonLayoutRules.computeFloorLayout(authored.floor, authored.originY, data.dungeonSizeStuds, {
				bossArenaDiameter = authored.bossArenaDiameter,
				portalToBossDist = authored.portalToBossDist,
				arenaShape = authored.arenaShape,
			})
		local map = LegoTerrainRules.computeDungeonWalkableMap(floorLayout, authored.layoutVariant, false)
		local hunterX, hunterZ = 52, 100
		assert.truthy(LegoTerrainRules.isWalkablePoint(hunterX, hunterZ, map, 2), "canal-edge hunter")
		assert.falsy(LegoTerrainRules.isWalkablePoint(hunterX + 6, hunterZ, map, 2), "canal flank is illegal")
		assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(hunterX, hunterZ, floorLayout))
		local hunter = { userId = 42, x = hunterX, z = hunterZ, alive = true }
		for index, mob in swarm.mobs do
			mob.x = hunter.x - 4 - (index % 3)
			mob.z = hunter.z + ((index % 2) * 0.4)
			mob.targetUserId = 42
			mob.attackCooldownEnd = 0
			assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2), "crowd start")
		end
		for step = 1, 20 do
			swarm = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, 1 + step * 0.1, 0.1, zeroRng)
			for _, mob in swarm.mobs do
				if mob.alive then
					assert.truthy(LegoTerrainRules.isWalkablePoint(mob.x, mob.z, map, 2), "flank stays on land")
					local gap = math.sqrt((mob.x - hunter.x) ^ 2 + (mob.z - hunter.z) ^ 2)
					assert.truthy(gap >= 1.2, "reservation does not collapse onto the hunter")
				end
			end
		end
	end)

	t.test("authored budgets keep waiting mobs engaged and release slots after hits or deaths", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local hunters = {}
		for _, pack in swarm.packs do
			table.insert(hunters, {
				userId = pack.packId,
				x = pack.anchorX,
				z = pack.anchorZ,
				alive = true,
			})
		end
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, hunters, 1, 0, zeroRng)
		assert.truthy(#swarm.mobs >= 16)
		local hunter = { userId = 42, x = swarm.mobs[1].homeX, z = swarm.mobs[1].homeZ + 4, alive = true }
		if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
			hunter.z = swarm.mobs[1].homeZ - 4
		end
		for index, mob in swarm.mobs do
			mob.x = hunter.x + 3 + (index % 3)
			mob.z = hunter.z + math.floor(index / 3) * 0.2
			mob.targetUserId = 42
			mob.attackCooldownEnd = 0
			mob.attackEndAt = nil
			mob.state = "Idle"
		end
		local now = 2
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, now, 0.1, zeroRng)
		local attacking = 0
		local waitingIds = {}
		for _, mob in swarm.mobs do
			if mob.alive and mob.state == "Attack" then
				attacking += 1
			elseif mob.alive and mob.targetUserId == 42 then
				table.insert(waitingIds, mob.mobId)
				assert.equal(mob.state, "Chase", "budget wait keeps target")
			end
		end
		assert.truthy(attacking >= 1)
		assert.truthy(attacking <= 16, "solo engaged cap")
		assert.truthy(#waitingIds >= 1, "overflow waits for a slot")

		local windingId = nil
		for _, mob in swarm.mobs do
			if mob.state == "Attack" then
				windingId = mob.mobId
				break
			end
		end
		assert.truthy(windingId ~= nil)
		local victim = findMob(swarm, windingId :: number)
		local killed = FieldMobDomain.applyPlayerCleave(swarm, authored, data, {
			userId = 42,
			attackerX = victim.x,
			attackerZ = victim.z,
			dirX = 0,
			dirZ = 1,
			range = 2,
			halfAngleDeg = 180,
			damage = 999999,
			maxTargets = 1,
		}, now, zeroRng)
		assert.truthy(killed.killedCount >= 1)
		assert.falsy(findMob(killed.nextSwarm, windingId :: number).alive)
		local freed = killed.nextSwarm
		local sawWaiterAttack = false
		for _step = 1, 50 do
			now += 0.1
			freed = FieldMobDomain.stepSwarm(freed, authored, data, { hunter }, now, 0.1, zeroRng)
			for _, waiterId in waitingIds do
				local waiter = findMob(freed, waiterId)
				if waiter.alive and waiter.state == "Attack" then
					sawWaiterAttack = true
					break
				end
			end
			if sawWaiterAttack then
				break
			end
		end
		assert.truthy(sawWaiterAttack, "freed slot is reused")
	end)

	t.test("party join or leave does not cancel a committed authored attack", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		local hunter = { userId = 8, x = pack.anchorX, z = pack.anchorZ + 4, alive = true }
		if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
			hunter.z = pack.anchorZ - 4
		end
		for _, mob in swarm.mobs do
			mob.x = hunter.x + 3
			mob.z = hunter.z
			mob.targetUserId = 8
			mob.attackCooldownEnd = 0
		end
		local started = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, 1, 0.1, zeroRng)
		local attacker = nil
		for _, mob in started.mobs do
			if mob.state == "Attack" then
				attacker = mob
				break
			end
		end
		assert.truthy(attacker ~= nil)
		local seq = attacker.attackSeq
		local joined = FieldMobDomain.stepSwarm(started, authored, data, {
			hunter,
			{ userId = 9, x = hunter.x + 6, z = hunter.z, alive = true },
		}, 1.1, 0.1, zeroRng)
		assert.equal(findMob(joined, attacker.mobId).state, "Attack")
		assert.equal(findMob(joined, attacker.mobId).attackSeq, seq)
		local left = FieldMobDomain.stepSwarm(joined, authored, data, { hunter }, 1.2, 0.1, zeroRng)
		assert.equal(findMob(left, attacker.mobId).state, "Attack")
		assert.equal(findMob(left, attacker.mobId).attackSeq, seq)
	end)

	t.test("authored shooters reserve in-flight shots and still fire after windup starts", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		local shooterId = nil
		for _, mob in swarm.mobs do
			local profile =
				DungeonTableLoader.resolveMobCombatProfile(data.monstersById[mob.monsterId], data.mobWeaponsById)
			if profile.attackMode == "Projectile" or profile.attackMode == "Lob" then
				shooterId = mob.mobId
				break
			end
		end
		if shooterId == nil then
			for _, other in swarm.packs do
				swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
					{ userId = 1, x = other.anchorX, z = other.anchorZ, alive = true },
				}, 0.2, 0, zeroRng)
			end
			for _, mob in swarm.mobs do
				local profile =
					DungeonTableLoader.resolveMobCombatProfile(data.monstersById[mob.monsterId], data.mobWeaponsById)
				if profile.attackMode == "Projectile" or profile.attackMode == "Lob" then
					shooterId = mob.mobId
					break
				end
			end
		end
		assert.truthy(shooterId ~= nil, "B1 has a shooter")
		local shooter = findMob(swarm, shooterId :: number)
		local hunter = { userId = 4, x = shooter.x, z = shooter.z + 12, alive = true }
		if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
			hunter.z = shooter.z - 12
		end
		for _, mob in swarm.mobs do
			if mob.mobId ~= shooterId then
				mob.alive = false
				mob.hp = 0
				mob.state = "Dead"
			else
				mob.targetUserId = 4
				mob.attackCooldownEnd = 0
			end
		end
		for i = 1, 16 do
			table.insert(swarm.projectiles, {
				projectileId = 8000 + i,
				mobId = 99,
				monsterId = 3,
				x = hunter.x,
				y = 3,
				z = hunter.z,
				vx = 0,
				vz = 8,
				radius = 1,
				damage = 1,
				traveled = 0,
				maxDistSq = 400,
				lastStepAt = 1,
				expiresAt = 20,
			})
		end
		swarm.nextProjectileId = 9000
		local blocked = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, 1, 0.1, zeroRng)
		assert.truthy(findMob(blocked, shooterId :: number).state ~= "Attack", "shot budget defers windup")
		assert.equal(findMob(blocked, shooterId :: number).state, "Chase")
		local waiter = findMob(blocked, shooterId :: number)
		assert.near(waiter.x, shooter.x, 1e-6)
		assert.near(waiter.z, shooter.z, 1e-6)
		blocked.projectiles = {}
		local opened = FieldMobDomain.stepSwarm(blocked, authored, data, { hunter }, 1.1, 0.1, zeroRng)
		assert.equal(findMob(opened, shooterId :: number).state, "Attack")
		for i = 1, 16 do
			table.insert(opened.projectiles, {
				projectileId = 9100 + i,
				mobId = 99,
				monsterId = 3,
				x = hunter.x,
				y = 3,
				z = hunter.z,
				vx = 0,
				vz = 8,
				radius = 1,
				damage = 1,
				traveled = 0,
				maxDistSq = 400,
				lastStepAt = 1.1,
				expiresAt = 20,
			})
		end
		local fired, _, events = FieldMobDomain.stepSwarm(
			opened,
			authored,
			data,
			{ hunter },
			findMob(opened, shooterId :: number).attackHitAt,
			0.1,
			zeroRng
		)
		local sawSpawn = false
		for _, event in events do
			if event.kind == "Spawn" and event.mobId == shooterId then
				sawSpawn = true
			end
		end
		assert.truthy(sawSpawn, "committed shooter still fires")
		assert.truthy(#fired.projectiles >= 1)
	end)

	t.test("older waiters receive the next authored attack slot", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local pack = swarm.packs[1]
		swarm = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
		}, 0, 0, zeroRng)
		assert.truthy(#swarm.mobs >= 2)
		local hunter = { userId = 5, x = pack.anchorX, z = pack.anchorZ + 3, alive = true }
		if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
			hunter.z = pack.anchorZ - 3
		end
		local older = swarm.mobs[1]
		local newer = swarm.mobs[2]
		for _, mob in swarm.mobs do
			if mob.mobId ~= older.mobId and mob.mobId ~= newer.mobId then
				mob.alive = false
				mob.hp = 0
				mob.state = "Dead"
			end
		end
		older.x = hunter.x + 5
		older.z = hunter.z
		older.targetUserId = 5
		older.attackCooldownEnd = 0
		older.engageWaitAt = 0.2
		newer.x = hunter.x + 3
		newer.z = hunter.z
		newer.targetUserId = 5
		newer.attackCooldownEnd = 0
		newer.engageWaitAt = 1.5
		for i = 1, 15 do
			table.insert(swarm.mobs, {
				mobId = 1000 + i,
				monsterId = older.monsterId,
				homeX = hunter.x,
				homeZ = hunter.z,
				x = hunter.x + 20,
				z = hunter.z,
				y = older.y,
				yawRad = 0,
				hp = 10,
				maxHp = 10,
				baseMaxHp = 10,
				alive = true,
				respawnAt = nil,
				targetUserId = 5,
				attackCooldownEnd = 99,
				state = "Attack",
				attackSeq = 1,
				attackHitAt = 10,
				attackEndAt = 10,
				attackHitResolved = false,
				attackDirX = 0,
				attackDirZ = 1,
				deadAt = nil,
				isElite = false,
			})
		end
		local stepped = FieldMobDomain.stepSwarm(swarm, authored, data, { hunter }, 2, 0.1, zeroRng)
		assert.equal(findMob(stepped, older.mobId).state, "Attack")
		assert.truthy(findMob(stepped, newer.mobId).state ~= "Attack")
	end)

	t.test("attack queue age belongs only to the current eligible target", function()
		local floor = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(floor, data)
		local hunter = { userId = 31, x = 0, z = 100, alive = true }
		swarm = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, 0, 0, zeroRng)
		assert.truthy(#swarm.mobs >= 5)
		for i, mob in swarm.mobs do
			mob.alive = i <= 5
			mob.monsterId = 1
			mob.targetUserId = hunter.userId
			mob.x = 5 * math.cos(i * math.pi * 0.4)
			mob.z = 100 + 5 * math.sin(i * math.pi * 0.4)
			mob.attackEndAt = if i <= 4 then 8 else nil
			mob.attackHitResolved = true
			mob.attackCooldownEnd = 0
		end
		local id = swarm.mobs[5].mobId
		local function tick(state, player, now)
			return FieldMobDomain.stepSwarm(state, floor, data, { player }, now, 0, zeroRng)
		end
		local waiting = tick(swarm, hunter, 1)
		assert.equal(findMob(waiting, id).engageWaitAt, 1)
		local held = tick(waiting, hunter, 2)
		assert.equal(findMob(held, id).engageWaitAt, 1)
		local switched = tick(held, { userId = 32, x = 0, z = 100, alive = true }, 3)
		assert.equal(findMob(switched, id).targetUserId, 32)
		assert.equal(findMob(switched, id).engageWaitAt, 3)
		local away = tick(held, { userId = 31, x = 0, z = 120, alive = true }, 3)
		assert.equal(findMob(away, id).engageWaitAt, nil)
		local back = tick(away, hunter, 4)
		assert.equal(findMob(back, id).engageWaitAt, 4)
		local dead = FieldMobDomain.applyPlayerCleave(held, floor, data, {
			userId = hunter.userId,
			attackerX = 0,
			attackerZ = 100,
			dirX = 0,
			dirZ = 1,
			range = 20,
			halfAngleDeg = 180,
			damage = 1e9,
			maxTargets = 128,
		}, 3, zeroRng)
		assert.falsy(findMob(dead.nextSwarm, id).alive)
		assert.equal(findMob(dead.nextSwarm, id).engageWaitAt, nil)
	end)

	t.test("split hunters keep a pack on each occupied approach", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local left = nil
		local right = nil
		for _, pack in swarm.packs do
			if pack.lane == "Left" and left == nil then
				left = pack
			elseif pack.lane == "Right" and right == nil then
				right = pack
			end
		end
		assert.truthy(left ~= nil and right ~= nil)
		local stepped = FieldMobDomain.stepSwarm(swarm, authored, data, {
			{ userId = 1, x = left.anchorX, z = left.anchorZ, alive = true },
			{ userId = 2, x = right.anchorX, z = right.anchorZ, alive = true },
		}, 1, 0.1, zeroRng)
		local leftActive = false
		local rightActive = false
		for _, pack in stepped.packs do
			if pack.packId == left.packId then
				assert.equal(pack.lifecycle, "Active")
				leftActive = true
			elseif pack.packId == right.packId then
				assert.equal(pack.lifecycle, "Active")
				rightActive = true
			end
		end
		assert.truthy(leftActive and rightActive)
	end)

	t.test("no eligible hunter leaves pending packs asleep and idle", function()
		local authored = data.floorsByNumber[1]
		local swarm = FieldMobDomain.createFloorSwarm(authored, data)
		local stepped = FieldMobDomain.stepSwarm(swarm, authored, data, {}, 1, 0.1, zeroRng)
		assert.equal(#stepped.mobs, 0)
		for _, pack in stepped.packs do
			assert.equal(pack.lifecycle, "Pending")
		end
	end)
end
