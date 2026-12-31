--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")
local LobbyBroadcastRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyBroadcastRules")
local PenWorldRules = require("../../src/ReplicatedStorage/Shared/Rules/PenWorldRules")
local WeightedRollRules = require("../../src/ReplicatedStorage/Shared/Rules/WeightedRollRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local EquipmentSessionDomain = require("../../src/ServerScriptService/Server/Domain/EquipmentSessionDomain")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile(TABLE_ROOT .. fileName) :: string)
end

local function constValue(rows: { { [string]: string } }, key: string): number
	for _, row in rows do
		if row.Key == key then
			local value = tonumber(row.Value)
			if value == nil then
				error("const " .. key .. " is not numeric", 2)
			end
			return value
		end
	end
	error("missing const " .. key, 2)
end

local function weightEntries(raw: string): { WeightedRollRules.WeightedEntry }
	local entries = WeightedRollRules.parseWeightList(raw)
	local total = 0
	for _, entry in entries do
		if entry.weight <= 0 or entry.weight ~= entry.weight or entry.weight == math.huge then
			error("invalid weight", 2)
		end
		total += entry.weight
	end
	if total <= 0 then
		error("empty weight list", 2)
	end
	return entries
end

local function zeroRng(): number
	return 0
end

local function wyvernRng(): number
	return 0.5
end

return function(t: any)
	local assert = t.assert
	local constRows = readRows("ConstDataSheet.txt")
	local monsterRows = readRows("MonsterDataSheet.txt")
	local facilityRows = readRows("FacilityUpgradeDataSheet.txt")
	local gradeRows = readRows("GradeDataSheet.txt")
	local weaponRows = readRows("WeaponItemDataSheet.txt")
	local armorRows = readRows("ArmorPartDataSheet.txt")
	local accessoryRows = readRows("AccessoryDataSheet.txt")
	local eggRows = readRows("EggDataSheet.txt")
	local itemRows = readRows("ItemDataSheet.txt")
	local dungeonRows = readRows("DungeonDataSheet.txt")

	local grades: { [number]: boolean } = {}
	for _, row in gradeRows do
		grades[tonumber(row.Id) or 0] = true
	end
	local monsters: { [number]: { goldDrop: number } } = {}
	for _, row in monsterRows do
		monsters[tonumber(row.Id) or 0] = { goldDrop = tonumber(row.GoldDrop) or 0 }
	end
	local items: { [number]: { nameKey: string, gradeId: number } } = {}
	for _, row in itemRows do
		local itemId = tonumber(row.Id)
		if itemId ~= nil then
			items[itemId] = { nameKey = row.NameKey, gradeId = tonumber(row.GradeId) or 0 }
		end
	end

	local function loadDungeon(monstersOverride: { { [string]: string } }?)
		return DungeonTableLoader.build({
			consts = constRows,
			dungeons = dungeonRows,
			monsters = if monstersOverride ~= nil then monstersOverride else monsterRows,
			bossParts = readRows("BossPartDataSheet.txt"),
			bossPatterns = readRows("BossPatternDataSheet.txt"),
		})
	end

	local function loadIdle(facilityOverride: { { [string]: string } }?)
		return IdleSessionDomain.buildConfig({
			consts = constRows,
			grades = gradeRows,
			monsters = monsterRows,
			eggs = eggRows,
			facilities = if facilityOverride ~= nil then facilityOverride else facilityRows,
		})
	end

	local function loadEquipment()
		return EquipmentTableLoader.build({
			weapons = weaponRows,
			armorParts = armorRows,
			armorSets = readRows("ArmorSetDataSheet.txt"),
			accessories = accessoryRows,
			skillTree = readRows("SkillTreeDataSheet.txt"),
			grades = gradeRows,
			hunterLevels = readRows("HunterLevelDataSheet.txt"),
			items = itemRows,
		})
	end

	t.test("keeps the Zone 1 balance sheets internally consistent", function()
		local expected = {
			DummyAutoRadiusStuds = 7.2,
			DummyExitOffsetRightStuds = -14,
			DummyAutoAttackIntervalSec = 0.85,
			CageCarryAutoReturnDelaySec = 2.5,
			CageInventoryMaxSlots = 100,
			LobbyDropBroadcastMinGrade = 4,
			MonsterDismantleGoldSec = 120,
			EquipDismantleGoldRatio = 0.35,
			EquipDismantleMatRatio = 0.5,
			AccessoryDismantleBaseGold = 250,
		}
		for key, value in expected do
			assert.equal(constValue(constRows, key), value, key)
		end

		local goldById = {
			[1] = monsters[1].goldDrop,
			[2] = monsters[2].goldDrop,
			[3] = monsters[3].goldDrop,
			[101] = monsters[101].goldDrop,
		}
		assert.truthy(goldById[1] > 0 and goldById[1] < goldById[2])
		assert.truthy(goldById[2] < goldById[3] and goldById[3] < goldById[101])
		for _, row in monsterRows do
			local goldDrop = tonumber(row.GoldDrop)
			assert.truthy(goldDrop ~= nil and goldDrop > 0 and goldDrop < math.huge, row.NameKey)
		end

		local previousPen = nil
		local previousDummy = nil
		for _, row in facilityRows do
			local level = tonumber(row.Level) or 0
			local fields = {
				tonumber(row.UpgradeGoldCost),
				tonumber(row.PenSlots),
				tonumber(row.PenGoldMult),
				tonumber(row.PenHatchSpeedMult),
				tonumber(row.DummyMasteryPerHit),
			}
			for _, value in fields do
				assert.truthy(value ~= nil and value == value and value < math.huge)
			end
			if row.FacilityType == "Pen" then
				local visual = PenWorldRules.resolvePenTier(level, row.PenPrefabName)
				assert.equal(visual.prefabName, row.PenPrefabName)
				if previousPen ~= nil then
					assert.truthy(fields[1] > previousPen[1])
					assert.truthy(fields[2] > previousPen[2])
					assert.truthy(fields[3] > previousPen[3])
					assert.truthy(fields[4] > previousPen[4])
				end
				previousPen = fields
			else
				assert.equal(row.PenPrefabName, "")
				if previousDummy ~= nil then
					assert.truthy(fields[1] > previousDummy[1])
					assert.truthy(fields[5] > previousDummy[5])
				end
				previousDummy = fields
			end
		end
		assert.equal(previousPen[2] >= 4, true)

		local function assertGrades(raw: string, label: string)
			for _, entry in weightEntries(raw) do
				assert.equal(grades[entry.id], true, label .. " grade " .. tostring(entry.id))
			end
		end
		for _, row in weaponRows do
			assertGrades(row.CraftGradeWeights, row.NameKey)
		end
		for _, row in armorRows do
			assertGrades(row.CraftGradeWeights, row.NameKey)
		end
		for _, row in accessoryRows do
			assertGrades(row.GradeWeights, row.NameKey)
			local shopOnly = string.upper(row.IsShopOnly or "") == "TRUE"
			if shopOnly then
				assert.equal(row.Slot, "Charm", row.NameKey)
				assert.equal(tonumber(row.SourceBossId), 0, row.NameKey)
				assert.equal(tonumber(row.DropWeight), 0, row.NameKey)
				assert.equal(row.GradeWeights, "4:100", row.NameKey)
			else
				assert.equal(monsters[tonumber(row.SourceBossId) or 0] ~= nil, true, row.NameKey)
				assert.truthy((tonumber(row.DropWeight) or 0) > 0)
			end
		end
		for _, row in eggRows do
			for _, entry in weightEntries(row.MonsterWeights) do
				assert.equal(monsters[entry.id] ~= nil, true, row.NameKey)
			end
			assertGrades(row.MonsterGradeWeights, row.NameKey)
		end
	end)

	t.test("pays GoldDrop immutably and preserves legacy rows without the new columns", function()
		local dungeon = loadDungeon()
		local floorCfg = table.clone(dungeon.floorsByNumber[1])
		floorCfg.lanePacks = {}
		floorCfg.mobRespawnSec = 5
		-- Include B1F left-lane Mid-Bosses (Elites 11/12) alongside normal field mobs so materials drop from Elites.
		local simPool = table.clone(floorCfg.mobPool)
		table.insert(simPool, { monsterId = 11, count = 2 })
		table.insert(simPool, { monsterId = 12, count = 1 })
		floorCfg.mobPool = simPool
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, dungeon)
		local before = table.clone(swarm)
		before.mobs = table.clone(swarm.mobs)
		local anchor = swarm.mobs[1]
		local wounded = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, dungeon, {
			userId = 1,
			attackerX = anchor.x,
			attackerZ = anchor.z,
			dirX = 0,
			dirZ = 1,
			range = 5000,
			halfAngleDeg = 180,
			damage = 1,
			maxTargets = 8,
		}, 0, zeroRng)
		assert.equal(wounded.totalGoldDrop, 0)
		assert.equal(wounded.killedCount, 0)
		assert.equal(swarm.mobs[1].hp, anchor.hp)

		local killed = FieldMobDomain.applyPlayerCleave(swarm, floorCfg, dungeon, {
			userId = 1,
			attackerX = anchor.x,
			attackerZ = anchor.z,
			dirX = 0,
			dirZ = 1,
			range = 5000,
			halfAngleDeg = 180,
			damage = 100000,
			maxTargets = 8,
		}, 0, zeroRng)
		local expectedGold = 0
		for _, hit in killed.hits do
			if hit.killed then
				expectedGold = BigNumberRules.add(expectedGold, dungeon.monstersById[hit.monsterId].goldDrop)
			end
		end
		assert.truthy(killed.killedCount > 0)
		assert.equal(killed.totalGoldDrop, expectedGold)
		assert.equal(swarm.mobs[1].alive, true)
		assert.equal(swarm.mobs[1].hp, anchor.hp)

		local world = DungeonRuntimeDomain.createWorld(dungeon)
		local enteredOk, entered = DungeonRuntimeDomain.enterFloor(world, dungeon, 1, 1, 1, 0)
		assert.truthy(enteredOk)
		local zonedOk, zoned = DungeonRuntimeDomain.enterBossZone(entered :: any, dungeon, 1, 0)
		assert.truthy(zonedOk)
		local grazed = DungeonRuntimeDomain.applyBossHit(zoned :: any, dungeon, {
			userId = 1,
			damage = 1,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, 0)
		assert.equal(grazed.bossKilled, false)
		assert.equal(grazed.goldReward, 0)
		local slain = DungeonRuntimeDomain.applyBossHit(grazed.nextWorld, dungeon, {
			userId = 1,
			damage = 100000,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, 1)
		assert.equal(slain.bossKilled, true)
		assert.equal(slain.goldReward, 450)
		assert.equal((zoned :: any).floors[1].boss.hp, 4500)

		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local paidOk, paid = IdleSessionDomain.grantGold(profile, 25)
		assert.truthy(paidOk)
		assert.equal(profile.gold, 0)
		assert.equal((paid :: any).gold, 25)
		assert.truthy(DataConfig.check(paid))
		local cappedOk, capped = IdleSessionDomain.grantGold(paid :: any, BigNumberRules.MAX_CAP)
		assert.truthy(cappedOk)
		assert.equal((capped :: any).gold, BigNumberRules.MAX_CAP)
		assert.truthy(DataConfig.check(capped))
		for _, amount in { 0, -10, 0 / 0, math.huge } do
			local rejectedOk, reason = IdleSessionDomain.grantGold(profile, amount)
			assert.equal(rejectedOk, false)
			assert.equal(reason, "InvalidAmount")
		end
		assert.equal(profile.gold, 0)

		local legacyMonsters = {}
		for _, row in monsterRows do
			local copy = table.clone(row)
			copy.GoldDrop = nil
			table.insert(legacyMonsters, copy)
		end
		local legacy = loadDungeon(legacyMonsters)
		for _, monster in legacy.monstersById do
			assert.equal(monster.goldDrop, 0)
		end
		local invalidMonsters = table.clone(legacyMonsters)
		invalidMonsters[1] = table.clone(monsterRows[1])
		invalidMonsters[1].GoldDrop = "-5"
		assert.equal(loadDungeon(invalidMonsters).monstersById[1].goldDrop, 0)
		invalidMonsters[1].GoldDrop = "nan"
		assert.equal(loadDungeon(invalidMonsters).monstersById[1].goldDrop, 0)

		local legacyFacilities = {}
		for _, row in facilityRows do
			local copy = table.clone(row)
			if copy.FacilityType == "Pen" and copy.Level == "1" then
				copy.PenPrefabName = nil
			end
			table.insert(legacyFacilities, copy)
		end
		local idle = loadIdle(legacyFacilities)
		assert.equal(idle.pen.penLevels[1].penPrefabName, nil)
		assert.equal(idle.pen.penLevels[2].penPrefabName, "PenFence_Lv2")
	end)

	t.test("simulates the 5, 15, and 30 minute Zone 1 hunt and tame loop", function()
		local dungeon = loadDungeon()
		local idle = loadIdle()
		local equipment = loadEquipment()
		local floorCfg = table.clone(dungeon.floorsByNumber[1])
		floorCfg.lanePacks = {}
		floorCfg.mobRespawnSec = 5
		-- Include B1F left-lane Mid-Bosses (Elites 11/12) alongside normal field mobs so materials drop from Elites.
		local simPool = table.clone(floorCfg.mobPool)
		table.insert(simPool, { monsterId = 11, count = 2 })
		table.insert(simPool, { monsterId = 12, count = 1 })
		floorCfg.mobPool = simPool
		local dismantleConfig = EquipmentSessionDomain.buildDismantleConfig(equipment, constRows)
		local masteryPct = constValue(constRows, "MasteryDamagePctPerPoint")
		local broadcastMinGrade = constValue(constRows, "LobbyDropBroadcastMinGrade")
		local state = {
			profile = IdleSessionDomain.cloneProfile(DataConfig.default),
			now = 0,
			swarm = FieldMobDomain.createFloorSwarm(floorCfg, dungeon),
			goldDrops = 0,
			mats = {} :: { [number]: number },
			bossKills = 0,
			broadcasts = {} :: { any },
		}

		local function fail(action: string, reason: any)
			error(
				action
					.. " failed: "
					.. tostring(reason)
					.. " gold="
					.. tostring(state.profile.gold)
					.. " lv="
					.. tostring(state.profile.hunterLevel)
					.. " t="
					.. tostring(state.now),
				2
			)
		end

		local function tick(stamp: number)
			state.profile = IdleSessionDomain.tick(state.profile, idle, stamp)
			state.now = stamp
		end

		local function hasTemplate(list, templateId: number): boolean
			for _, item in list do
				if item.templateId == templateId then
					return true
				end
			end
			return false
		end

		local function findTemplate(list, templateId: number)
			for _, item in list do
				if item.templateId == templateId then
					return item
				end
			end
			return nil
		end

		local function craftCopy(kind: string, templateId: number, uid: string): boolean
			local ok, nextProfile
			if kind == "Weapon" then
				ok, nextProfile = EquipmentSessionDomain.craftWeapon(state.profile, equipment, templateId, uid, zeroRng)
			else
				ok, nextProfile = EquipmentSessionDomain.craftArmor(state.profile, equipment, templateId, uid, zeroRng)
			end
			if ok and type(nextProfile) == "table" then
				state.profile = nextProfile
				return true
			end
			return false
		end

		local function tryCraft(kind: string, templateId: number, uid: string)
			if hasTemplate(if kind == "Weapon" then state.profile.weapons else state.profile.armors, templateId) then
				return
			end
			craftCopy(kind, templateId, uid)
		end

		local function tryUpgrade(kind: string, maxLevel: number)
			while (if kind == "Pen" then state.profile.penLevel else state.profile.dummyLevel) < maxLevel do
				local ok, nextProfile
				if kind == "Pen" then
					ok, nextProfile = IdleSessionDomain.upgradePen(state.profile, idle)
				else
					ok, nextProfile = IdleSessionDomain.upgradeDummy(state.profile, idle)
				end
				if not ok or type(nextProfile) ~= "table" then
					break
				end
				state.profile = nextProfile
			end
		end

		local function equipOwned()
			local weapon = findTemplate(state.profile.weapons, 1001)
			if weapon ~= nil and state.profile.equippedWeaponUid ~= weapon.uid then
				local ok, nextProfile = EquipmentSessionDomain.equipWeapon(state.profile, weapon.uid)
				if ok and type(nextProfile) == "table" then
					state.profile = nextProfile
				end
			end
			local slots = {
				{ 2001, "Head" },
				{ 2002, "Torso" },
				{ 2003, "Shoulder" },
				{ 2004, "Hands" },
			}
			for _, plan in slots do
				local piece = findTemplate(state.profile.armors, plan[1])
				if piece ~= nil and state.profile.equippedArmor[plan[2]] ~= piece.uid then
					local ok, nextProfile = EquipmentSessionDomain.equipArmor(state.profile, plan[2], piece.uid)
					if ok and type(nextProfile) == "table" then
						state.profile = nextProfile
					end
				end
			end
		end

		local function spend(maxPen: number, maxDummy: number, armorIds: { number })
			tryUpgrade("Pen", maxPen)
			tryUpgrade("Dummy", maxDummy)
			tryCraft("Weapon", 1001, "wpn-main")
			for _, armorId in armorIds do
				tryCraft("Armor", armorId, "arm-" .. tostring(armorId))
			end
			equipOwned()
		end

		local function swing()
			local anchor = state.swarm.mobs[1]
			local resolved =
				EquipmentSessionDomain.resolveCombatStats(state.profile, equipment, "Greatsword", masteryPct)
			local damage = DamageRules.calculateHit({
				baseAttack = resolved.totalStats.damage,
				motionValue = 1.15,
			}).damage
			local outcome = FieldMobDomain.applyPlayerCleave(state.swarm, floorCfg, dungeon, {
				userId = 1,
				attackerX = anchor.x,
				attackerZ = anchor.z,
				dirX = 0,
				dirZ = 1,
				range = 5000,
				halfAngleDeg = 180,
				damage = math.max(1, damage),
				maxTargets = 8,
			}, state.now, zeroRng)
			if outcome.totalHunterExp > 0 and state.profile.hunterLevel < 8 then
				state.profile = EquipmentSessionDomain.grantHunterExp(state.profile, equipment, outcome.totalHunterExp)
			end
			if outcome.totalGoldDrop > 0 then
				local ok, nextProfile = IdleSessionDomain.grantGold(state.profile, outcome.totalGoldDrop)
				if not ok or type(nextProfile) ~= "table" then
					fail("field gold", nextProfile)
				end
				state.profile = nextProfile
				state.goldDrops += outcome.totalGoldDrop
			end
			if #outcome.droppedItems > 0 then
				state.profile = EquipmentSessionDomain.addMaterials(state.profile, outcome.droppedItems)
				for _, item in outcome.droppedItems do
					state.mats[item.itemId] = (state.mats[item.itemId] or 0) + item.count
				end
			end
			state.swarm = outcome.nextSwarm
			state.now += 1
			state.profile = IdleSessionDomain.tick(state.profile, idle, state.now)
			local stepped = FieldMobDomain.stepSwarm(state.swarm, floorCfg, dungeon, {
				{ userId = 1, x = anchor.x, z = anchor.z, alive = true },
			}, state.now, 1, zeroRng)
			state.swarm = stepped
		end

		local function farmUntil(deadline: number, ready): boolean
			local guard = 0
			while state.now < deadline and not ready() do
				swing()
				guard += 1
				if guard > 2000 then
					fail("farm", "exceeded swing budget")
				end
			end
			return ready()
		end

		local function boneCount(): number
			local count = 0
			for _, armor in state.profile.armors do
				if armor.templateId >= 2001 and armor.templateId <= 2008 then
					count += 1
				end
			end
			return count
		end

		state.profile = IdleSessionDomain.onJoin(state.profile, idle, 0)
		state.profile.highestClearedFloor = 12
		local placedOk, placed = IdleSessionDomain.placeEgg(state.profile, idle, 501, "egg-start", 0)
		if not placedOk or type(placed) ~= "table" then
			fail("place starter cage", placed)
		end
		state.profile = placed
		tick(15)
		local hatchedOk, hatched =
			IdleSessionDomain.hatchEgg(state.profile, idle, "egg-start", "Pen", "mon-start", 15, zeroRng)
		if not hatchedOk or type(hatched) ~= "table" then
			fail("hatch starter cage", hatched)
		end
		state.profile = hatched
		local hitOk, trained = IdleSessionDomain.hitDummy(state.profile, idle, "Greatsword")
		if not hitOk or type(trained) ~= "table" then
			fail("dummy hit", trained)
		end
		state.profile = trained

		local readyEarly = farmUntil(300, function()
			spend(2, 2, { 2001, 2002 })
			return state.profile.penLevel >= 2
				and state.profile.dummyLevel >= 2
				and state.profile.hunterLevel >= 2
				and hasTemplate(state.profile.weapons, 1001)
				and boneCount() >= 2
				and state.goldDrops > 0
				and (state.mats[101] or 0) > 0
				and (state.mats[102] or 0) > 0
		end)
		if state.now < 300 then
			tick(300)
		end
		assert.truthy(
			readyEarly
				or (state.profile.penLevel >= 2 and hasTemplate(state.profile.weapons, 1001) and boneCount() >= 2),
			"5m progress gold=" .. tostring(state.profile.gold) .. " mats101=" .. tostring(state.mats[101])
		)
		local fiveMinute = IdleSessionDomain.buildSnapshot(state.profile, idle, state.now, false, "Greatsword", 0)
		assert.truthy(state.profile.penLevel >= 2)
		assert.truthy(state.profile.dummyLevel >= 2)
		assert.truthy(state.profile.hunterExp > 0)
		assert.truthy(state.profile.hunterLevel >= 2)
		assert.truthy(state.goldDrops > 0)
		assert.truthy((state.mats[101] or 0) > 0 and (state.mats[102] or 0) > 0)
		assert.truthy(hasTemplate(state.profile.weapons, 1001))
		assert.truthy(boneCount() >= 2)
		assert.truthy(DataConfig.check(state.profile))
		assert.truthy(fiveMinute.goldPerSec > 0)

		local readyMid = farmUntil(900, function()
			spend(4, 4, { 2001, 2002, 2003, 2004 })
			local equippedBone = 0
			for _, slot in { "Head", "Torso", "Shoulder", "Hands" } do
				if type(state.profile.equippedArmor[slot]) == "string" then
					equippedBone += 1
				end
			end
			return state.profile.penLevel >= 4
				and state.profile.dummyLevel >= 4
				and state.profile.hunterLevel >= 3
				and equippedBone >= 4
		end)
		if state.now < 900 then
			tick(900)
		end
		spend(4, 4, { 2001, 2002, 2003, 2004 })
		assert.equal(readyMid, true, "15m gear")
		local resolved = EquipmentSessionDomain.resolveCombatStats(state.profile, equipment, "Greatsword", masteryPct)
		local perHit = DamageRules.calculateHit({
			baseAttack = resolved.totalStats.damage,
			motionValue = 1.15,
		}).damage
		local ttk = math.ceil(4500 / perHit) * 0.72
		assert.truthy(
			ttk >= 15 and ttk <= 180,
			"ttk=" .. tostring(ttk) .. " hit=" .. tostring(perHit) .. " lv=" .. tostring(state.profile.hunterLevel)
		)

		local function defeatBoss()
			local enteredOk, entered =
				DungeonRuntimeDomain.enterFloor(state.world, dungeon, 1, 1, state.profile.hunterLevel, state.now)
			if not enteredOk or type(entered) ~= "table" then
				fail("enter floor", entered)
			end
			local zonedOk, zoned = DungeonRuntimeDomain.enterBossZone(entered, dungeon, 1, state.now)
			if not zonedOk or type(zoned) ~= "table" then
				fail("enter boss", zoned)
			end
			state.world = zoned
			local swings = 0
			while swings < 400 do
				local outcome = DungeonRuntimeDomain.applyBossHit(state.world, dungeon, {
					userId = 1,
					damage = perHit,
					stunDamage = 0,
					knockdownDamage = 0,
					partBreakDamage = 0,
				}, state.now)
				state.world = outcome.nextWorld
				swings += 1
				state.now += 1
				if not outcome.bossKilled then
					assert.equal(outcome.goldReward, 0)
				else
					assert.equal(outcome.goldReward, 450)
					local paidOk, paid = IdleSessionDomain.grantGold(state.profile, outcome.goldReward)
					if not paidOk or type(paid) ~= "table" then
						fail("boss gold", paid)
					end
					state.profile = EquipmentSessionDomain.grantHunterExp(paid, equipment, outcome.hunterExpReward)
					local boss = dungeon.monstersById[101]
					local rolled = FieldMobDomain.rollMonsterDrops(boss, zeroRng)
					if #rolled.droppedItems > 0 then
						state.profile = EquipmentSessionDomain.addMaterials(state.profile, rolled.droppedItems)
					end
					for _, item in rolled.droppedItems do
						local presentation = items[item.itemId]
						table.insert(state.broadcasts, {
							playerName = "Hunter",
							dropKind = "Item",
							itemNameKey = presentation.nameKey,
							gradeId = presentation.gradeId,
							floorNumber = 1,
						})
					end
					for _, eggId in rolled.droppedEggIds do
						for _, row in eggRows do
							if tonumber(row.Id) == eggId then
								table.insert(state.broadcasts, {
									playerName = "Hunter",
									dropKind = "CaptureCage",
									itemNameKey = row.NameKey,
									gradeId = tonumber(row.GradeId) or 0,
									floorNumber = 1,
								})
							end
						end
					end
					local droppedOk, droppedProfile, accessory = EquipmentSessionDomain.grantBossAccessoryDrop(
						state.profile,
						equipment,
						101,
						"acc-" .. tostring(state.bossKills + 1),
						zeroRng
					)
					if droppedOk and type(droppedProfile) == "table" and accessory ~= nil then
						state.profile = droppedProfile
						local template = equipment.accessoriesById[accessory.templateId]
						table.insert(state.broadcasts, {
							playerName = "Hunter",
							dropKind = "Accessory",
							itemNameKey = template.nameKey,
							gradeId = accessory.gradeId,
							floorNumber = 1,
						})
						if state.bossKills == 0 then
							state.carriedEgg = rolled.droppedEggIds[1]
							state.firstAccessory = accessory
						end
					end
					state.bossKills += 1
					state.fightSeconds = swings * 0.72
					break
				end
			end
		end

		state.world = DungeonRuntimeDomain.createWorld(dungeon)
		defeatBoss()
		assert.truthy(state.bossKills >= 1)
		assert.truthy(state.fightSeconds >= 15 and state.fightSeconds <= 180)
		assert.equal(state.carriedEgg, 505)
		local carryOk, carried =
			IdleSessionDomain.startCarryCage(state.profile, idle, "carry-503", state.carriedEgg, state.now, 1)
		if not carryOk or type(carried) ~= "table" then
			fail("carry cage", carried)
		end
		local placedCageOk, placedCage = IdleSessionDomain.placeCarriedCageInPen(carried, idle, state.now)
		if not placedCageOk or type(placedCage) ~= "table" then
			fail("place carried cage", placedCage)
		end
		state.profile = placedCage
		assert.equal(state.profile.carryingCage, nil)

		if not craftCopy("Weapon", 1001, "wpn-locked") or not craftCopy("Weapon", 1001, "wpn-spare") then
			fail("craft spare weapons", state.profile.materials["101"])
		end
		local lockedOk, locked = EquipmentSessionDomain.setGearLocked(state.profile, "Weapon", "wpn-locked", true)
		if not lockedOk or type(locked) ~= "table" then
			fail("lock weapon", locked)
		end
		state.profile = locked
		local gearOk, gearProfile, gearResult = EquipmentSessionDomain.dismantleGear(
			state.profile,
			equipment,
			"Weapon",
			{ "wpn-main", "wpn-locked", "wpn-spare" },
			dismantleConfig
		)
		if not gearOk or type(gearProfile) ~= "table" then
			fail("dismantle gear", gearProfile)
		end
		state.profile = gearProfile
		assert.deepEqual(gearResult.dismantledUids, { "wpn-spare" })
		assert.truthy(gearResult.goldGained > 0 and #gearResult.materialRefunds > 0)
		assert.equal(state.profile.equippedWeaponUid, "wpn-main")
		assert.equal(findTemplate(state.profile.weapons, 1001).uid ~= nil, true)
		local lockedRemains = false
		for _, weapon in state.profile.weapons do
			if weapon.uid == "wpn-locked" then
				lockedRemains = weapon.locked == true
			end
		end
		assert.equal(lockedRemains, true)

		local bagPlacedOk, bagPlaced = IdleSessionDomain.placeEgg(state.profile, idle, 501, "egg-bag", state.now)
		if not bagPlacedOk or type(bagPlaced) ~= "table" then
			fail("place bag cage", bagPlaced)
		end
		state.profile = bagPlaced
		tick(state.now + 15)
		local bagOk, bagProfile =
			IdleSessionDomain.hatchEgg(state.profile, idle, "egg-bag", "Inventory", "mon-bag", state.now, zeroRng)
		if not bagOk or type(bagProfile) ~= "table" then
			fail("hatch bag", bagProfile)
		end
		local lockMonsterOk, lockedMonster = IdleSessionDomain.setMonsterLocked(bagProfile, "mon-start", true)
		if not lockMonsterOk or type(lockedMonster) ~= "table" then
			fail("lock monster", lockedMonster)
		end
		local monsterOk, monsterProfile, monsterResult =
			IdleSessionDomain.dismantleMonsters(lockedMonster, idle, { "mon-start", "mon-bag" })
		if not monsterOk or type(monsterProfile) ~= "table" then
			fail("dismantle monster", monsterProfile)
		end
		state.profile = monsterProfile
		assert.deepEqual(monsterResult.dismantledUids, { "mon-bag" })
		assert.truthy(monsterResult.goldGained > 0)
		local starterRemains = false
		for _, monster in state.profile.penMonsters do
			if monster.uid == "mon-start" then
				starterRemains = monster.locked == true
			end
		end
		assert.equal(starterRemains, true)
		assert.truthy(DataConfig.check(state.profile))

		state.world = DungeonRuntimeDomain.leaveFloor(state.world, dungeon, 1, state.now)
		state.now += 30
		defeatBoss()
		assert.truthy(state.bossKills >= 2)

		tick(state.now + 180)
		local wyvernOk, wyvernProfile = IdleSessionDomain.hatchEgg(
			state.profile,
			idle,
			"carry-503",
			"Inventory",
			"mon-wyvern",
			state.now,
			wyvernRng
		)
		if not wyvernOk or type(wyvernProfile) ~= "table" then
			fail("hatch wyvern", wyvernProfile)
		end
		local deployedOk, deployed = IdleSessionDomain.autoDeployBest(wyvernProfile, idle)
		if not deployedOk or type(deployed) ~= "table" then
			fail("auto deploy", deployed)
		end
		state.profile = deployed
		tryCraft("Armor", 2101, "arm-ash")
		local accessory = state.firstAccessory
		if accessory ~= nil then
			local equipOk, equipped = EquipmentSessionDomain.equipAccessory(state.profile, "RingL", accessory.uid)
			if equipOk and type(equipped) == "table" then
				state.profile = equipped
			end
		end
		while state.now < 1800 do
			tick(math.min(1800, state.now + 30))
			tryUpgrade("Pen", 5)
		end
		tryUpgrade("Pen", 5)
		local thirty = IdleSessionDomain.buildSnapshot(state.profile, idle, state.now, false, "Greatsword", 0)
		local penPrefab = idle.pen.penLevels[state.profile.penLevel].penPrefabName
		local tier = PenWorldRules.resolvePenTier(state.profile.penLevel, penPrefab)
		local wyvernDeployed = false
		for _, monster in state.profile.penMonsters do
			if monster.monsterId == 101 then
				wyvernDeployed = true
			end
		end
		local entries = LobbyBroadcastRules.buildBroadcasts(state.broadcasts, broadcastMinGrade)
		local sawRare = false
		local sawCommon = false
		for _, candidate in state.broadcasts do
			if candidate.gradeId <= 3 then
				sawCommon = true
			end
		end
		for _, entry in entries do
			assert.truthy(entry.gradeId >= broadcastMinGrade)
			sawRare = true
		end
		assert.equal(wyvernDeployed, true)
		assert.truthy(state.profile.penLevel >= 5)
		assert.truthy(tier.tier >= 3)
		assert.truthy(hasTemplate(state.profile.armors, 2101))
		assert.equal(state.profile.equippedAccessories.RingL, accessory.uid)
		assert.truthy(thirty.goldPerSec >= fiveMinute.goldPerSec * 10)
		assert.equal(sawCommon, true)
		assert.equal(sawRare, true)
		assert.truthy(DataConfig.check(state.profile))
		assert.truthy(state.profile.gold > 0 and state.profile.gold < math.huge)
		assert.truthy(thirty.goldPerSec > 0 and thirty.goldPerSec < math.huge)
		assert.truthy(state.profile.hunterLevel >= 3)
	end)
end
