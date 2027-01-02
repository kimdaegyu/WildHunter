--!strict
-- Authored B1F-B15F lane encounters: pack totals, weapon mixes, rewards, and spawn legality.

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local FieldBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldBudgetRules")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")
local FieldReplication = require("../../src/ReplicatedStorage/Shared/Util/FieldReplication")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local MobMotionCodec = require("../../src/ReplicatedStorage/Shared/Util/MobMotionCodec")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local MIN_HOME_GAP = 4.5
local VARIANT_PARENT: { [number]: number } = {
	[1521] = 1501,
	[1522] = 1502,
	[1523] = 1503,
}

local FLOOR_SPEC: {
	{
		floor: number,
		total: number,
		center: number,
		left: number,
		right: number,
		weapons: { number },
		centerT: { number },
		hp: number,
		exp: number,
		gold: number,
		n1: number,
		n2: number,
		n3: number,
	}
} =
	{
		{
			floor = 1,
			total = 66,
			center = 3,
			left = 4,
			right = 4,
			weapons = { 1, 2, 3, 1 },
			centerT = { 0.22, 0.50, 0.78 },
			hp = 14275,
			exp = 1198,
			gold = 2487,
			n1 = 24,
			n2 = 23,
			n3 = 18,
		},
		{
			floor = 2,
			total = 65,
			center = 2,
			left = 4,
			right = 5,
			weapons = { 1, 6, 3, 2 },
			centerT = { 0.22, 0.64 },
			hp = 56520,
			exp = 8545,
			gold = 3414,
			n1 = 23,
			n2 = 23,
			n3 = 18,
		},
		{
			floor = 3,
			total = 65,
			center = 4,
			left = 4,
			right = 3,
			weapons = { 1, 5, 2, 7 },
			centerT = { 0.18, 0.40, 0.63, 0.82 },
			hp = 100480,
			exp = 111460,
			gold = 4836,
			n1 = 23,
			n2 = 23,
			n3 = 18,
		},
		{
			floor = 4,
			total = 65,
			center = 2,
			left = 5,
			right = 4,
			weapons = { 5, 2, 3, 7 },
			centerT = { 0.25, 0.61 },
			hp = 150720,
			exp = 1382000,
			gold = 6770,
			n1 = 23,
			n2 = 23,
			n3 = 18,
		},
		{
			floor = 5,
			total = 65,
			center = 3,
			left = 3,
			right = 5,
			weapons = { 1, 6, 3, 2 },
			centerT = { 0.19, 0.49, 0.78 },
			hp = 204100,
			exp = 6933000,
			gold = 9408,
			n1 = 23,
			n2 = 23,
			n3 = 18,
		},
		{
			floor = 6,
			total = 69,
			center = 4,
			left = 3,
			right = 4,
			weapons = { 1, 2, 4, 2 },
			centerT = { 0.22, 0.43, 0.61, 0.81 },
			hp = 302720,
			exp = 99550000,
			gold = 14036,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 7,
			total = 69,
			center = 3,
			left = 5,
			right = 3,
			weapons = { 7, 1, 3, 5 },
			centerT = { 0.19, 0.55, 0.81 },
			hp = 395600,
			exp = 698244836,
			gold = 19154,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 8,
			total = 69,
			center = 2,
			left = 5,
			right = 4,
			weapons = { 1, 5, 6, 2 },
			centerT = { 0.28, 0.72 },
			hp = 516000,
			exp = 4377154695,
			gold = 26175,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 9,
			total = 69,
			center = 4,
			left = 4,
			right = 4,
			weapons = { 1, 2, 6, 7 },
			centerT = { 0.19, 0.38, 0.60, 0.79 },
			hp = 756800,
			exp = 27297134608,
			gold = 34029,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 10,
			total = 69,
			center = 3,
			left = 4,
			right = 4,
			weapons = { 5, 2, 4, 2 },
			centerT = { 0.21, 0.56, 0.79 },
			hp = 1169600,
			exp = 170406298363,
			gold = 44012,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 11,
			total = 69,
			center = 2,
			left = 4,
			right = 5,
			weapons = { 1, 4, 3, 2 },
			centerT = { 0.20, 0.67 },
			hp = 1754400,
			exp = 1060228935483,
			gold = 56380,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 12,
			total = 69,
			center = 4,
			left = 3,
			right = 5,
			weapons = { 1, 6, 4, 3 },
			centerT = { 0.17, 0.40, 0.62, 0.80 },
			hp = 2545600,
			exp = 6622320357621,
			gold = 71840,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 13,
			total = 69,
			center = 3,
			left = 5,
			right = 3,
			weapons = { 2, 1, 6, 2 },
			centerT = { 0.18, 0.50, 0.81 },
			hp = 3371200,
			exp = 41087867695714,
			gold = 87530,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 14,
			total = 69,
			center = 4,
			left = 4,
			right = 3,
			weapons = { 5, 2, 4, 7 },
			centerT = { 0.24, 0.44, 0.63, 0.82 },
			hp = 4196800,
			exp = 255040654205613,
			gold = 107990,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
		{
			floor = 15,
			total = 69,
			center = 4,
			left = 4,
			right = 4,
			weapons = { 1, 2, 3, 7 },
			centerT = { 0.18, 0.45, 0.66, 0.82 },
			hp = 5228800,
			exp = 1581172440944893,
			gold = 133220,
			n1 = 23,
			n2 = 23,
			n3 = 22,
		},
	}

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

local function speciesId(monsterId: number): number
	return VARIANT_PARENT[monsterId] or monsterId
end

local function floorIds(floor: number): (number, number, number, number)
	if floor == 1 then
		return 1, 2, 3, 11
	end
	return floor * 100 + 1, floor * 100 + 2, floor * 100 + 3, floor * 100 + 11
end

local function packsOn(floorCfg: DungeonTableLoader.FloorConfig, lane: string): { DungeonTableLoader.LanePackSpec }
	local list = {}
	for _, pack in floorCfg.lanePacks do
		if pack.lane == lane then
			table.insert(list, pack)
		end
	end
	return list
end

local function packSize(pack: DungeonTableLoader.LanePackSpec): number
	local total = 0
	for _, entry in pack.spawns do
		total += entry.count
	end
	return total
end

local function layoutFor(floorCfg: DungeonTableLoader.FloorConfig, data: DungeonTableLoader.LoadedDungeonData)
	return DungeonLayoutRules.computeFloorLayout(floorCfg.floor, floorCfg.originY, data.dungeonSizeStuds, {
		bossArenaDiameter = floorCfg.bossArenaDiameter,
		portalToBossDist = floorCfg.portalToBossDist,
		arenaShape = floorCfg.arenaShape,
	})
end

local function pointOnBridge(x: number, z: number, map: LegoTerrainRules.DungeonWalkableMap): boolean
	for _, block in map.rects do
		if block.kind == "Bridge" and x >= block.minX and x <= block.maxX and z >= block.minZ and z <= block.maxZ then
			return true
		end
	end
	return false
end

local function materializeAll(floorCfg: DungeonTableLoader.FloorConfig, data: DungeonTableLoader.LoadedDungeonData)
	local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
	local hunters = {}
	for _, pack in swarm.packs do
		table.insert(hunters, {
			userId = pack.packId,
			x = pack.anchorX,
			z = pack.anchorZ,
			alive = true,
		})
	end
	return FieldMobDomain.stepSwarm(swarm, floorCfg, data, hunters, 1, 0, zeroRng), hunters
end

return function(t: any)
	local assert = t.assert
	local data = loadDungeon()

	t.test("B1-B15 keep authored totals, unique tactics, one elite, and unchanged rewards", function()
		assert.equal(#data.floorList, 15)
		assert.equal(data.eliteEquipDropCount, 1)
		local seenLayouts: { [string]: boolean } = {}
		local seenTactics: { [string]: boolean } = {}

		for _, spec in FLOOR_SPEC do
			local floorCfg = data.floorsByNumber[spec.floor]
			assert.truthy(floorCfg ~= nil, "missing floor " .. spec.floor)
			assert.equal(floorCfg.mobRespawnSec, 0)
			assert.equal(floorCfg.bossRespawnSec, 0)

			local n1, n2, n3, eliteId = floorIds(spec.floor)
			local weapons = {
				data.monstersById[n1].mobWeaponId,
				data.monstersById[n2].mobWeaponId,
				data.monstersById[n3].mobWeaponId,
				data.monstersById[eliteId].mobWeaponId,
			}
			assert.deepEqual(weapons, spec.weapons, "B" .. spec.floor .. " weapons")
			for _, weaponId in weapons do
				assert.truthy(data.mobWeaponsById[weaponId] ~= nil, "missing weapon " .. tostring(weaponId))
			end

			local center = packsOn(floorCfg, "Center")
			local left = packsOn(floorCfg, "Left")
			local right = packsOn(floorCfg, "Right")
			assert.equal(#center, spec.center, "B" .. spec.floor .. " center packs")
			assert.equal(#left, spec.left, "B" .. spec.floor .. " left packs")
			assert.equal(#right, spec.right, "B" .. spec.floor .. " right packs")
			assert.equal(#spec.centerT, spec.center)

			local layoutKey = table.concat({
				tostring(#center),
				tostring(#left),
				tostring(#right),
				table.concat(spec.centerT, ","),
			}, "/")
			assert.falsy(seenLayouts[layoutKey], "duplicate pack layout " .. layoutKey)
			seenLayouts[layoutKey] = true

			local tacticKey = layoutKey
				.. "|"
				.. table.concat(spec.weapons, "/")
				.. "|"
				.. tostring(floorCfg.layoutVariant)
			assert.falsy(seenTactics[tacticKey], "duplicate tactic " .. tacticKey)
			seenTactics[tacticKey] = true

			local counts: { [number]: number } = {}
			local hp = 0
			local exp = 0
			local gold = 0
			local elites = 0
			local dropOpportunity = 0
			local total = 0

			local function ingest(pack: DungeonTableLoader.LanePackSpec, lane: string)
				local size = packSize(pack)
				assert.truthy(size >= 3 and size <= 9, "B" .. spec.floor .. " pack size " .. size)
				assert.truthy(pack.pathT ~= nil, "B" .. spec.floor .. " missing pathT")
				local pathT = pack.pathT :: number
				local minT = if spec.floor == 12 and lane == "Center" then 0.17 else 0.18
				assert.truthy(pathT >= minT - 1e-9 and pathT <= 0.93 + 1e-9, "B" .. spec.floor .. " pathT " .. pathT)
				for _, entry in pack.spawns do
					local monster = data.monstersById[entry.monsterId]
					assert.truthy(monster ~= nil, "missing FK " .. tostring(entry.monsterId))
					assert.falsy(monster.isBoss)
					assert.truthy(
						string.sub(monster.prefabName, 1, #("Stage" .. spec.floor .. "/"))
							== "Stage" .. spec.floor .. "/"
					)
					if monster.isElite then
						assert.equal(lane, "Left")
						elites += entry.count
					end
					local sid = speciesId(entry.monsterId)
					counts[sid] = (counts[sid] or 0) + entry.count
					hp += monster.baseHp * entry.count
					exp += monster.hunterExp * entry.count
					gold += monster.goldDrop * entry.count
					total += entry.count
					if monster.isElite then
						dropOpportunity += data.eliteEquipDropCount * entry.count
						for _, drop in monster.matDrops do
							dropOpportunity += drop.chance * entry.count
						end
					else
						dropOpportunity += 0.12 * entry.count
					end
				end
			end

			local prevT = -1
			for index, pack in center do
				assert.near(pack.pathT :: number, spec.centerT[index], 1e-9)
				assert.truthy((pack.pathT :: number) > prevT, "center pathT must rise from the entrance")
				prevT = pack.pathT :: number
				ingest(pack, "Center")
			end
			prevT = -1
			for _, pack in left do
				assert.truthy((pack.pathT :: number) > prevT, "left pathT must rise from the entrance")
				prevT = pack.pathT :: number
				ingest(pack, "Left")
			end
			prevT = -1
			for _, pack in right do
				assert.truthy((pack.pathT :: number) > prevT, "right pathT must rise from the entrance")
				prevT = pack.pathT :: number
				ingest(pack, "Right")
			end

			assert.equal(total, spec.total, "B" .. spec.floor .. " total")
			assert.equal(counts[n1], spec.n1)
			assert.equal(counts[n2], spec.n2)
			assert.equal(counts[n3], spec.n3)
			assert.equal(counts[eliteId], 1)
			assert.equal(elites, 1, "B" .. spec.floor .. " elite count")
			assert.near(hp, spec.hp, 1e-6, "B" .. spec.floor .. " HP")
			assert.near(exp, spec.exp, math.max(1, spec.exp * 1e-12), "B" .. spec.floor .. " EXP")
			assert.near(gold, spec.gold, 1e-6, "B" .. spec.floor .. " gold")
			local eliteMonster = data.monstersById[eliteId]
			local expectedDrops = (spec.total - 1) * 0.12 + data.eliteEquipDropCount
			for _, drop in eliteMonster.matDrops do
				expectedDrops += drop.chance
			end
			assert.near(dropOpportunity, expectedDrops, 1e-9, "B" .. spec.floor .. " drop opportunity")

			local elitePack = nil
			local nearest = left[1]
			for _, pack in left do
				if math.abs((pack.pathT :: number) - 0.5) < math.abs((nearest.pathT :: number) - 0.5) then
					nearest = pack
				end
				for _, entry in pack.spawns do
					if entry.monsterId == eliteId then
						elitePack = pack
						assert.equal(entry.count, 1)
					end
				end
			end
			assert.truthy(elitePack ~= nil)
			assert.equal(elitePack, nearest, "B" .. spec.floor .. " elite should sit nearest Left:Elite")
			assert.equal(floorCfg.sideFeatures[1].kind, "Elite")
			assert.equal(floorCfg.sideFeatures[1].pathT, 0.5)
			assert.equal(floorCfg.sideFeatures[2].kind, "BuffShrine")
			assert.equal(floorCfg.sideFeatures[2].pathT, 0.5)
		end
	end)

	t.test("B15 variants reuse parent stats and replace two originals each", function()
		local parentIds = { 1501, 1502, 1503 }
		local variantIds = { 1521, 1522, 1523 }
		local variantWeapons = { 5, 4, 6 }
		for index, variantId in variantIds do
			local parent = data.monstersById[parentIds[index]]
			local variant = data.monstersById[variantId]
			assert.truthy(parent ~= nil and variant ~= nil)
			assert.equal(variant.nameKey, parent.nameKey)
			assert.equal(variant.prefabName, parent.prefabName)
			assert.equal(variant.baseHp, parent.baseHp)
			assert.equal(variant.baseDamage, parent.baseDamage)
			assert.equal(variant.hunterExp, parent.hunterExp)
			assert.equal(variant.goldDrop, parent.goldDrop)
			assert.equal(variant.moveSpeed, parent.moveSpeed)
			assert.equal(variant.aggroRadius, parent.aggroRadius)
			assert.equal(#variant.matDrops, #parent.matDrops)
			assert.falsy(variant.isElite)
			assert.falsy(variant.isBoss)
			assert.equal(variant.mobWeaponId, variantWeapons[index])
			assert.truthy(data.mobWeaponsById[variant.mobWeaponId] ~= nil)
		end

		local floorCfg = data.floorsByNumber[15]
		local variantCounts = { [1521] = 0, [1522] = 0, [1523] = 0 }
		local parentCounts = { [1501] = 0, [1502] = 0, [1503] = 0 }
		for _, pack in floorCfg.lanePacks do
			for _, entry in pack.spawns do
				if variantCounts[entry.monsterId] ~= nil then
					assert.truthy(pack.lane ~= "Center", "variants stay in side packs")
					variantCounts[entry.monsterId] += entry.count
				elseif parentCounts[entry.monsterId] ~= nil then
					parentCounts[entry.monsterId] += entry.count
				end
			end
		end
		assert.equal(variantCounts[1521], 2)
		assert.equal(variantCounts[1522], 2)
		assert.equal(variantCounts[1523], 2)
		assert.equal(parentCounts[1501] + variantCounts[1521], 23)
		assert.equal(parentCounts[1502] + variantCounts[1522], 23)
		assert.equal(parentCounts[1503] + variantCounts[1523], 22)
	end)

	t.test("all authored packs spawn apart on walkable ground outside safety", function()
		for _, floorCfg in data.floorList do
			local layout = layoutFor(floorCfg, data)
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, floorCfg.layoutVariant, false)
			local swarm, hunters = materializeAll(floorCfg, data)
			local expected = 0
			for _, pack in swarm.packs do
				for _, spawn in pack.spawns do
					expected += spawn.count
				end
				assert.truthy(
					LegoTerrainRules.isWalkablePoint(pack.anchorX, pack.anchorZ, map, 2.5),
					"anchor B" .. floorCfg.floor
				)
				assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(pack.anchorX, pack.anchorZ, layout))
				assert.falsy(DungeonLayoutRules.isInsideBossArena(pack.anchorX, pack.anchorZ, layout))
			end
			assert.equal(#swarm.mobs, expected, "materialized B" .. floorCfg.floor)
			for i, mob in swarm.mobs do
				assert.truthy(
					LegoTerrainRules.isWalkablePoint(mob.homeX, mob.homeZ, map, 2.0),
					"home B" .. floorCfg.floor
				)
				assert.falsy(
					DungeonLayoutRules.isSafeFromFieldMobs(mob.homeX, mob.homeZ, layout),
					"safe home B" .. floorCfg.floor
				)
				assert.falsy(DungeonLayoutRules.isInsideBossArena(mob.homeX, mob.homeZ, layout))
				for j = 1, i - 1 do
					local other = swarm.mobs[j]
					local gap = math.sqrt((mob.homeX - other.homeX) ^ 2 + (mob.homeZ - other.homeZ) ^ 2)
					assert.truthy(gap >= MIN_HOME_GAP - 0.05, "overlap B" .. floorCfg.floor)
				end
			end

			local left = packsOn(floorCfg, "Left")
			local right = packsOn(floorCfg, "Right")
			local leftPack = swarm.packs[1]
			for _, pack in swarm.packs do
				if pack.lane == "Left" then
					leftPack = pack
					break
				end
			end
			local rightPack = swarm.packs[1]
			for _, pack in swarm.packs do
				if pack.lane == "Right" then
					rightPack = pack
					break
				end
			end
			assert.truthy((left[1].pathT :: number) >= 0.18)
			assert.truthy((right[1].pathT :: number) >= 0.18)
			assert.falsy(
				pointOnBridge(leftPack.anchorX, leftPack.anchorZ, map),
				"left approach seam B" .. floorCfg.floor
			)
			assert.falsy(
				pointOnBridge(rightPack.anchorX, rightPack.anchorZ, map),
				"right approach seam B" .. floorCfg.floor
			)

			local shrine = DungeonLayoutRules.sampleLanePoint(layout, "Right", 0.5, nil)
			assert.truthy(LegoTerrainRules.isWalkablePoint(shrine.x, shrine.z, map, 2.0), "shrine B" .. floorCfg.floor)
			assert.falsy(DungeonLayoutRules.isInsideBossArena(shrine.x, shrine.z, layout))
			for _, mob in swarm.mobs do
				local gap = math.sqrt((mob.homeX - shrine.x) ^ 2 + (mob.homeZ - shrine.z) ^ 2)
				assert.truthy(gap >= MIN_HOME_GAP - 0.05, "shrine blocked B" .. floorCfg.floor)
			end

			local hunter = hunters[1]
			local probe = swarm.mobs[1]
			hunter.x = probe.x
			hunter.z = probe.z + 6
			if DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout) then
				hunter.z = probe.z - 6
			end
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(hunter.x, hunter.z, layout))
			local aggroed = FieldMobDomain.stepSwarm(swarm, floorCfg, data, { hunter }, 2, 0.1, zeroRng)
			local sawTarget = false
			for _, mob in aggroed.mobs do
				if mob.targetUserId == hunter.userId then
					sawTarget = true
					break
				end
			end
			assert.truthy(sawTarget, "aggro B" .. floorCfg.floor)
		end
	end)

	t.test("authored floors clear without respawning packs", function()
		for _, floorCfg in data.floorList do
			local swarm = materializeAll(floorCfg, data)
			assert.truthy(#swarm.mobs > 0)
			local killed = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, data, {
				userId = 1,
				attackerX = 0,
				attackerZ = 80,
				dirX = 0,
				dirZ = 1,
				range = 5000,
				halfAngleDeg = 180,
				damage = 1e18,
				maxTargets = 128,
			}, 3, zeroRng)
			assert.equal(killed.killedCount, #swarm.mobs, "clear hits B" .. floorCfg.floor)
			local after = FieldMobDomain.stepSwarm(killed.nextSwarm, floorCfg, data, {}, 5, 0.2, zeroRng)
			for _, pack in after.packs do
				assert.equal(pack.lifecycle, "Cleared", "pack clear B" .. floorCfg.floor)
			end
			local later = FieldMobDomain.stepSwarm(after, floorCfg, data, {
				{ userId = 1, x = 0, z = 80, alive = true },
			}, 8, 0.2, zeroRng)
			local alive = 0
			for _, mob in later.mobs do
				if mob.alive then
					alive += 1
				end
			end
			assert.equal(alive, 0, "no respawn B" .. floorCfg.floor)
		end
	end)

	t.test("every authored pack can activate when a hunter reaches its anchor", function()
		for _, floorCfg in data.floorList do
			local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
			for _, pack in swarm.packs do
				swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, {
					{ userId = 1, x = pack.anchorX, z = pack.anchorZ, alive = true },
				}, pack.packId, 0.1, zeroRng)
			end
			for _, pack in swarm.packs do
				assert.truthy(pack.lifecycle ~= "Pending", "B" .. floorCfg.floor .. " pack " .. pack.packId)
			end
		end
	end)

	t.test("1/2/4 hunters walking B1 for 60s stay inside soft budgets and keep motion savings", function()
		local floorCfg = data.floorsByNumber[1]
		local floorLayout = layoutFor(floorCfg, data)
		local map = LegoTerrainRules.computeDungeonWalkableMap(floorLayout, floorCfg.layoutVariant, false)
		local lanesByParty = {
			[1] = { "Center" },
			[2] = { "Left", "Right" },
			[4] = { "Center", "Left", "Right", "Center" },
		}

		local function hunterAt(party: number, index: number, t: number): (number, number)
			local lane = lanesByParty[party][index]
			local point = DungeonLayoutRules.sampleLanePoint(floorLayout, lane :: any, t, 0)
			if not LegoTerrainRules.isWalkablePoint(point.x, point.z, map, 2) then
				point =
					DungeonLayoutRules.sampleLanePoint(floorLayout, lane :: any, t, if lane == "Left" then -8 else 8)
			end
			return point.x, point.z
		end

		local function packetBytes(packets: { buffer }): number
			local total = 0
			for _, packet in packets do
				total += buffer.len(packet)
			end
			return total
		end

		for _, party in { 1, 2, 4 } do
			local budget = FieldBudgetRules.forParty(party)
			local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
			local peakEngaged = 0
			local peakShots = 0
			local filtered = 0
			local unfiltered = 0
			for step = 1, 600 do
				local now = step * 0.1
				local t = math.clamp((step - 1) / 599, 0, 0.92)
				local players = {}
				for i = 1, party do
					local x, z = hunterAt(party, i, t)
					table.insert(players, { userId = i, x = x, z = z, alive = true })
				end
				swarm = FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, now, 0.1, zeroRng)
				local engaged = 0
				for _, mob in swarm.mobs do
					if mob.alive and mob.attackEndAt ~= nil and now < (mob.attackEndAt :: number) then
						engaged += 1
					end
				end
				peakEngaged = math.max(peakEngaged, engaged)
				peakShots = math.max(peakShots, #swarm.projectiles)
				local entries = FieldMobDomain.toMotionEntries(swarm, now, 0.6)
				unfiltered += packetBytes(MobMotionCodec.encodeChunked(floorCfg.floor, now, entries)) * party
				for _, hunter in players do
					local visible = entries
					if step % 6 ~= 0 then
						visible = {}
						for _, entry in entries do
							if FieldReplication.due(step, hunter.x, hunter.z, entry.x, entry.z, entry.state) then
								table.insert(visible, entry)
							end
						end
					end
					filtered += packetBytes(MobMotionCodec.encodeChunked(floorCfg.floor, now, visible))
				end
			end
			assert.truthy(peakEngaged <= budget.engaged, "engaged B1 party " .. party)
			assert.truthy(peakShots <= budget.shots, "shots B1 party " .. party)
			assert.truthy(unfiltered > 0, "unfiltered motion B1 party " .. party)
			assert.truthy(filtered <= unfiltered, "filtered motion B1 party " .. party)
		end
	end)

	t.test("B12 stationary hunter rotates the full ranged group without starvation", function()
		local floor = data.floorsByNumber[12]
		local swarm = FieldMobDomain.createFloorSwarm(floor, data)
		local anchor = swarm.packs[2]
		local hunter = { userId = 1, x = anchor.anchorX, z = anchor.anchorZ, alive = true }
		local group = {}
		for step = 1, 600 do
			local now = step * 0.1
			swarm = FieldMobDomain.stepSwarm(swarm, floor, data, { hunter }, now, 0.1, zeroRng)
			local committed = 0
			for _, mob in swarm.mobs do
				local w = data.mobWeaponsById[data.monstersById[mob.monsterId].mobWeaponId]
				if w.attackMode == "Melee" then
					continue
				end
				if step == 1 then
					group[mob.mobId] = { seq = 0, starts = 0, streak = 0, longest = 0, ready = 0 }
				end
				if mob.attackEndAt and mob.attackEndAt > now then
					committed += 1
				end
				local record = group[mob.mobId]
				if record then
					local distSq = (mob.x - hunter.x) ^ 2 + (mob.z - hunter.z) ^ 2
					if record.seq ~= mob.attackSeq then
						record.starts += 1
						record.seq = mob.attackSeq
						record.streak = 0
					elseif
						mob.targetUserId == hunter.userId
						and distSq <= w.attackRange ^ 2
						and now >= mob.attackCooldownEnd
					then
						record.ready += 1
						record.streak += 1
						record.longest = math.max(record.longest, record.streak)
					else
						record.streak = 0
					end
				end
			end
			assert.truthy(committed <= 3, "ranged cap")
		end
		local count = 0
		for id, record in group do
			count += 1
			assert.truthy(
				record.starts > 0,
				"B12 ranged mob " .. id .. " never attacked in " .. record.ready .. " ready ticks"
			)
			assert.truthy(record.longest < 100, "B12 ranged mob " .. id .. " waited " .. record.longest .. " ticks")
		end
		assert.truthy(count > 3, "fixture must exceed ranged slots")
	end)

	t.test("B1 B7 B12 B15 1/2/4 hunter walks replay attacks shots motion and positions", function()
		local function packetBytes(packets: { buffer }): number
			local total = 0
			for _, packet in packets do
				total += buffer.len(packet)
			end
			return total
		end

		local function lanesFor(party: number): { string }
			if party == 1 then
				return { "Center" }
			elseif party == 2 then
				return { "Left", "Right" }
			end
			return { "Center", "Left", "Right", "Center" }
		end

		local function walk(floorNumber: number, party: number)
			local floorCfg = data.floorsByNumber[floorNumber]
			local floorLayout = layoutFor(floorCfg, data)
			local map = LegoTerrainRules.computeDungeonWalkableMap(floorLayout, floorCfg.layoutVariant, false)
			local lanes = lanesFor(party)
			local function hunterAt(index: number, t: number): (number, number)
				local lane = lanes[index]
				local point = DungeonLayoutRules.sampleLanePoint(floorLayout, lane :: any, t, 0)
				if not LegoTerrainRules.isWalkablePoint(point.x, point.z, map, 2) then
					point = DungeonLayoutRules.sampleLanePoint(
						floorLayout,
						lane :: any,
						t,
						if lane == "Left" then -8 else 8
					)
				end
				return point.x, point.z
			end

			local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
			local peakLive = 0
			local peakEngaged = 0
			local peakShots = 0
			local attackCount = 0
			local shotCount = 0
			local motionByPlayer = {}
			for i = 1, party do
				motionByPlayer[i] = 0
			end
			local trail = {}
			for step = 1, 600 do
				local now = step * 0.1
				local t = math.clamp((step - 1) / 599, 0, 0.92)
				local players = {}
				for i = 1, party do
					local x, z = hunterAt(i, t)
					table.insert(players, { userId = i, x = x, z = z, alive = true })
				end
				local nextSwarm, attacks, projectileEvents =
					FieldMobDomain.stepSwarm(swarm, floorCfg, data, players, now, 0.1, zeroRng)
				swarm = nextSwarm
				attackCount += #attacks
				shotCount += #projectileEvents
				local live = 0
				local engaged = 0
				local snapshot = {
					attacks = {},
					shots = {},
					mobs = {},
					projectiles = {},
				}
				for _, attack in attacks do
					table.insert(snapshot.attacks, {
						mobId = attack.mobId,
						monsterId = attack.monsterId,
						targetUserId = attack.targetUserId,
						damage = attack.damage,
					})
				end
				for _, event in projectileEvents do
					table.insert(snapshot.shots, {
						kind = event.kind,
						projectileId = event.projectileId,
						mobId = event.mobId,
						monsterId = event.monsterId,
						x = event.x,
						z = event.z,
						targetUserId = event.targetUserId,
					})
				end
				for _, mob in swarm.mobs do
					if mob.alive then
						live += 1
						table.insert(snapshot.mobs, {
							mobId = mob.mobId,
							x = mob.x,
							z = mob.z,
							hp = mob.hp,
							state = mob.state,
							attackSeq = mob.attackSeq,
						})
						if mob.attackEndAt ~= nil and now < (mob.attackEndAt :: number) then
							engaged += 1
						end
					end
				end
				for _, proj in swarm.projectiles do
					table.insert(snapshot.projectiles, {
						projectileId = proj.projectileId,
						x = proj.x,
						z = proj.z,
					})
				end
				peakLive = math.max(peakLive, live)
				peakEngaged = math.max(peakEngaged, engaged)
				peakShots = math.max(peakShots, #swarm.projectiles)
				local entries = FieldMobDomain.toMotionEntries(swarm, now, 0.6)
				for i, hunter in players do
					local visible = entries
					if step % 6 ~= 0 then
						visible = {}
						for _, entry in entries do
							if FieldReplication.due(step, hunter.x, hunter.z, entry.x, entry.z, entry.state) then
								table.insert(visible, entry)
							end
						end
					end
					motionByPlayer[i] += packetBytes(MobMotionCodec.encodeChunked(floorCfg.floor, now, visible))
				end
				table.insert(trail, snapshot)
			end
			return {
				peakLive = peakLive,
				peakEngaged = peakEngaged,
				peakShots = peakShots,
				attackCount = attackCount,
				shotCount = shotCount,
				motionByPlayer = motionByPlayer,
				trail = trail,
			}
		end

		for _, floorNumber in { 1, 7, 12, 15 } do
			for _, party in { 1, 2, 4 } do
				local first = walk(floorNumber, party)
				local second = walk(floorNumber, party)
				local budget = FieldBudgetRules.forParty(party)
				assert.truthy(first.peakLive > 0, "live B" .. floorNumber .. " party " .. party)
				assert.truthy(first.peakEngaged <= budget.engaged, "engaged B" .. floorNumber .. " party " .. party)
				assert.truthy(first.peakShots <= budget.shots, "shots B" .. floorNumber .. " party " .. party)
				assert.equal(second.peakLive, first.peakLive)
				assert.equal(second.peakEngaged, first.peakEngaged)
				assert.equal(second.peakShots, first.peakShots)
				assert.equal(second.attackCount, first.attackCount)
				assert.equal(second.shotCount, first.shotCount)
				assert.deepEqual(second.motionByPlayer, first.motionByPlayer)
				assert.equal(#second.trail, #first.trail)
				for step = 1, #first.trail do
					assert.deepEqual(second.trail[step], first.trail[step], "replay B" .. floorNumber .. " p" .. party)
				end
			end
		end
	end)
end
