--!strict
-- Repo-root relative sheet paths. scripts/run-tests.luau is launched from the repository root.

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local MasteryRules = require("../../src/ReplicatedStorage/Shared/Rules/MasteryRules")
local PenIdleRules = require("../../src/ReplicatedStorage/Shared/Rules/PenIdleRules")
local WeightedRollRules = require("../../src/ReplicatedStorage/Shared/Rules/WeightedRollRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function numberField(row: { [string]: string }, key: string): number
	local value = tonumber(row[key])
	if value == nil then
		error("missing number " .. key .. "=" .. tostring(row[key]), 2)
	end
	return value
end

local function optionalNumberField(row: { [string]: string }, key: string): number?
	local raw = row[key]
	if raw == nil or raw == "" then
		return nil
	end
	return numberField(row, key)
end

local function loadEconomy()
	local gradeRows = readRows("GradeDataSheet.txt")
	local constRows = readRows("ConstDataSheet.txt")
	local monsterRows = readRows("MonsterDataSheet.txt")
	local eggRows = readRows("EggDataSheet.txt")
	local facilityRows = readRows("FacilityUpgradeDataSheet.txt")
	local hunterRows = readRows("HunterLevelDataSheet.txt")

	local grades = {}
	local gradeIds = {}
	for _, row in gradeRows do
		local id = numberField(row, "Id")
		grades[id] = {
			penGoldMult = numberField(row, "PenGoldMult"),
			defaultRollWeight = numberField(row, "DefaultRollWeight"),
		}
		gradeIds[id] = true
	end

	local monsters = {}
	local monsterIds = {}
	for _, row in monsterRows do
		local id = numberField(row, "Id")
		monsters[id] = {
			penGoldPerSec = numberField(row, "PenGoldPerSec"),
			eggDropId = optionalNumberField(row, "EggDropId"),
		}
		monsterIds[id] = true
	end

	local eggs = {}
	local eggIds = {}
	for _, row in eggRows do
		local id = numberField(row, "Id")
		eggs[id] = {
			gradeId = numberField(row, "GradeId"),
			hatchSeconds = numberField(row, "HatchSeconds"),
			monsterWeights = WeightedRollRules.parseWeightList(row.MonsterWeights),
			gradeWeights = WeightedRollRules.parseWeightList(row.MonsterGradeWeights),
		}
		eggIds[id] = true
	end

	local penLevels = {}
	local dummyLevels = {}
	for _, row in facilityRows do
		local level = numberField(row, "Level")
		if row.FacilityType == "Pen" then
			penLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				penSlots = numberField(row, "PenSlots"),
				penGoldMult = numberField(row, "PenGoldMult"),
				penHatchSpeedMult = numberField(row, "PenHatchSpeedMult"),
			}
		elseif row.FacilityType == "Dummy" then
			dummyLevels[level] = {
				upgradeGoldCost = numberField(row, "UpgradeGoldCost"),
				masteryPerHit = numberField(row, "DummyMasteryPerHit"),
			}
		end
	end

	local consts = {}
	for _, row in constRows do
		consts[row.Key] = row.Value
	end

	return {
		gradeRows = gradeRows,
		monsterRows = monsterRows,
		eggRows = eggRows,
		hunterRows = hunterRows,
		grades = grades,
		gradeIds = gradeIds,
		monsters = monsters,
		monsterIds = monsterIds,
		eggs = eggs,
		eggIds = eggIds,
		penLevels = penLevels,
		dummyLevels = dummyLevels,
		consts = consts,
	}
end

local function assertFinite(assertObj: any, value: number, label: string)
	assertObj.truthy(type(value) == "number" and value == value and value > -math.huge and value < math.huge, label)
end

return function(t: any)
	local assert = t.assert

	t.test("keeps M1 sheet references intact", function()
		local data = loadEconomy()
		assert.truthy(#data.gradeRows > 0)
		assert.truthy(#data.monsterRows > 0)
		assert.truthy(#data.eggRows > 0)
		assert.truthy(#data.hunterRows > 0)
		assert.equal(data.grades[5].penGoldMult / data.grades[1].penGoldMult, 20)
		assert.equal(tonumber(data.consts.OfflineGoldCapHours), 12)
		assert.equal(tonumber(data.consts.PenEggMaxQueue), 8)
		assert.equal(tonumber(data.consts.MasteryDamagePctPerPoint), 1)
		assert.equal(tonumber(data.consts.BigNumberMaxCap), BigNumberRules.MAX_CAP)

		for eggId, egg in data.eggs do
			assert.truthy(data.gradeIds[egg.gradeId], "egg grade " .. tostring(eggId))
			assert.truthy(egg.hatchSeconds > 0)
			assert.truthy(#egg.monsterWeights > 0)
			assert.truthy(#egg.gradeWeights > 0)
			for _, entry in egg.monsterWeights do
				assert.truthy(data.monsterIds[entry.id], "monster weight " .. tostring(entry.id))
			end
			for _, entry in egg.gradeWeights do
				assert.truthy(data.gradeIds[entry.id], "grade weight " .. tostring(entry.id))
			end
		end

		for monsterId, monster in data.monsters do
			if monster.eggDropId ~= nil then
				assert.truthy(data.eggIds[monster.eggDropId], "egg drop " .. tostring(monsterId))
			end
		end

		assert.truthy(data.penLevels[1] ~= nil and data.penLevels[1].penSlots >= 1)
		assert.truthy(data.penLevels[2] ~= nil and data.penLevels[2].upgradeGoldCost > 0)
		assert.truthy(data.dummyLevels[1] ~= nil)
		assert.truthy(data.dummyLevels[2] ~= nil and data.dummyLevels[2].upgradeGoldCost > 0)

		local previousLevel = 0
		local previousExp = 0
		for _, row in data.hunterRows do
			local level = numberField(row, "Level")
			local requiredExp = numberField(row, "RequiredExp")
			assert.equal(level, previousLevel + 1)
			assert.truthy(requiredExp > previousExp)
			assert.truthy(numberField(row, "BaseHP") > 0)
			assert.truthy(numberField(row, "BaseDamage") > 0)
			assert.equal(numberField(row, "SkillPointsReward"), 1)
			previousLevel = level
			previousExp = requiredExp
		end
		assert.equal(previousLevel, 99)
	end)

	t.test("grows gold monotonically and affords the first pen and dummy upgrades before 2 minutes", function()
		local data = loadEconomy()
		local offlineCapSeconds = (tonumber(data.consts.OfflineGoldCapHours) :: number) * 3600
		local penConfig = {
			maxEggQueue = tonumber(data.consts.PenEggMaxQueue),
			offlineCapSeconds = offlineCapSeconds,
			grades = data.grades,
			monsters = data.monsters,
			eggs = data.eggs,
			penLevels = data.penLevels,
		}
		local masteryConfig = {
			damagePctPerPoint = tonumber(data.consts.MasteryDamagePctPerPoint),
			dummyLevels = data.dummyLevels,
		}

		local state = {
			penLevel = 1,
			gold = 0,
			eggs = {},
			deployedMonsters = {},
			inventoryMonsters = {},
			lastGoldTickAt = 0,
		}
		local placedOk, placed = PenIdleRules.placeEgg(state, penConfig, 501, "egg-1", 0)
		assert.truthy(placedOk)
		local readyAt = placed.eggs[1].hatchReadyAt
		assert.truthy(readyAt < 120)

		local caughtUp, earnedBefore = PenIdleRules.accrueGold(placed, penConfig, readyAt, false)
		assert.equal(earnedBefore, 0)

		local hatchedOk, hatched, monster = PenIdleRules.hatchEgg(
			caughtUp,
			penConfig,
			"egg-1",
			"Pen",
			"mon-1",
			readyAt,
			function()
				return 0
			end
		)
		assert.truthy(hatchedOk)
		assert.equal(monster.monsterId, data.eggs[501].monsterWeights[1].id)
		assert.equal(monster.gradeId, data.eggs[501].gradeWeights[1].id)

		local gps = PenIdleRules.calculateGoldPerSec(hatched, penConfig)
		assert.truthy(gps > 0)
		assertFinite(assert, gps, "gold per second")

		local penCost = penConfig.penLevels[2].upgradeGoldCost
		local dummyCost = masteryConfig.dummyLevels[2].upgradeGoldCost
		assert.truthy(readyAt + (penCost / gps) < 120)
		assert.truthy(readyAt + (dummyCost / gps) < 120)

		local checkpoints = { 120, 600, 1800 }
		local goldAt: { [number]: number } = {}
		local cursor = hatched
		local previousTime = readyAt
		local previousGold = cursor.gold
		for _, now in checkpoints do
			local nextState, earned = PenIdleRules.accrueGold(cursor, penConfig, now, false)
			assertFinite(assert, earned, "earned")
			assertFinite(assert, nextState.gold, "gold")
			assert.truthy(earned > 0)
			assert.truthy(nextState.gold > previousGold)
			local expected = BigNumberRules.mul(gps, now - previousTime)
			assert.near(earned, expected, math.max(1e-4, math.abs(expected) * 1e-9))
			goldAt[now] = nextState.gold
			previousGold = nextState.gold
			previousTime = now
			cursor = nextState
		end

		assert.truthy(goldAt[120] < goldAt[600])
		assert.truthy(goldAt[600] < goldAt[1800])
		assert.truthy(goldAt[120] >= penCost)
		assert.truthy(goldAt[120] >= dummyCost)

		local upgradeState = {
			penLevel = 1,
			gold = goldAt[120],
			eggs = {},
			deployedMonsters = {},
			inventoryMonsters = {},
			lastGoldTickAt = 120,
		}
		local penOk, upgradedPen = PenIdleRules.upgradePen(upgradeState, penConfig)
		assert.truthy(penOk)
		assert.equal(upgradedPen.penLevel, 2)
		assert.truthy(upgradedPen.gold < goldAt[120])
		assertFinite(assert, upgradedPen.gold, "pen gold")

		local masteryState = {
			dummyLevel = 1,
			gold = goldAt[120],
			masteryByWeapon = {
				Greatsword = 0,
				Hammer = 0,
				DualBlades = 0,
				Staff = 0,
			},
		}
		local dummyOk, upgradedDummy = MasteryRules.upgradeDummy(masteryState, masteryConfig)
		assert.truthy(dummyOk)
		assert.equal(upgradedDummy.dummyLevel, 2)
		assertFinite(assert, upgradedDummy.gold, "dummy gold")

		local hitOk, afterHit = MasteryRules.applyDummyHit(masteryState, masteryConfig, "Greatsword", 5)
		assert.truthy(hitOk)
		assert.truthy(afterHit.masteryByWeapon.Greatsword > 0)
		assert.equal(afterHit.masteryByWeapon.Staff, 0)
		local multiplier =
			MasteryRules.getDamageMultiplier(afterHit.masteryByWeapon.Greatsword, masteryConfig.damagePctPerPoint)
		assertFinite(assert, multiplier, "damage multiplier")

		local offlineNow = 1800 + (48 * 3600)
		local offlineState, offlineEarned = PenIdleRules.accrueGold(cursor, penConfig, offlineNow, true)
		local capped = BigNumberRules.mul(gps, offlineCapSeconds)
		local uncapped = BigNumberRules.mul(gps, 48 * 3600)
		assert.near(offlineEarned, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.truthy(offlineEarned < uncapped)
		assert.truthy(offlineState.gold > goldAt[1800])
		assertFinite(assert, offlineState.gold, "offline gold")
		assertFinite(assert, offlineEarned, "offline earned")
	end)
end
