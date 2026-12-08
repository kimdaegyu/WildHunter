--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		eggs = readRows("EggDataSheet.txt"),
		facilities = readRows("FacilityUpgradeDataSheet.txt"),
	}
end

local function constValue(rows: { { [string]: string } }, key: string): number
	for _, row in rows do
		if row.Key == key then
			return tonumber(row.Value) :: number
		end
	end
	error("missing const " .. key, 2)
end

return function(t: any)
	local assert = t.assert
	local tables = loadTables()
	local config = IdleSessionDomain.buildConfig(tables)

	local function zeroRng(): number
		return 0
	end

	local function assertValid(profile: any)
		local valid = DataConfig.check(profile)
		assert.truthy(valid, "DataConfig.check")
	end

	local function stamp(profile)
		return {
			gold = profile.gold,
			penLevel = profile.penLevel,
			dummyLevel = profile.dummyLevel,
			lastActiveUnix = profile.lastActiveUnix,
			eggs = #profile.penEggs,
			pen = #profile.penMonsters,
			inv = #profile.monsterInventory,
			gs = profile.weaponMastery.Greatsword,
			eggRef = profile.penEggs,
			penRef = profile.penMonsters,
			invRef = profile.monsterInventory,
			masteryRef = profile.weaponMastery,
		}
	end

	local function assertUntouched(profile, before)
		assert.equal(profile.gold, before.gold)
		assert.equal(profile.penLevel, before.penLevel)
		assert.equal(profile.dummyLevel, before.dummyLevel)
		assert.equal(profile.lastActiveUnix, before.lastActiveUnix)
		assert.equal(#profile.penEggs, before.eggs)
		assert.equal(#profile.penMonsters, before.pen)
		assert.equal(#profile.monsterInventory, before.inv)
		assert.equal(profile.weaponMastery.Greatsword, before.gs)
		assert.equal(profile.penEggs, before.eggRef)
		assert.equal(profile.penMonsters, before.penRef)
		assert.equal(profile.monsterInventory, before.invRef)
		assert.equal(profile.weaponMastery, before.masteryRef)
	end

	t.test("builds idle config from the real M1 sheets", function()
		local forestId: number? = nil
		for _, row in tables.eggs do
			if row.NameKey == "Egg.ForestEgg.Name" then
				forestId = tonumber(row.Id)
			end
		end
		assert.equal(config.starterEggId, forestId)
		assert.equal(config.pen.maxEggQueue, constValue(tables.consts, "PenEggMaxQueue"))
		assert.equal(config.pen.offlineCapSeconds, constValue(tables.consts, "OfflineGoldCapHours") * 3600)
		assert.equal(config.pen.offlineCapSeconds, 12 * 3600)
		assert.equal(config.mastery.damagePctPerPoint, constValue(tables.consts, "MasteryDamagePctPerPoint"))
		assert.equal(config.pen.grades[5].penGoldMult / config.pen.grades[1].penGoldMult, 20)
		assert.truthy(config.pen.eggs[config.starterEggId].hatchSeconds > 0)
		assert.truthy(config.pen.penLevels[1].penSlots >= 1)
		assert.truthy(config.pen.penLevels[2].upgradeGoldCost > 0)
		assert.truthy(config.mastery.dummyLevels[1].masteryPerHit > 0)
		assert.truthy(config.mastery.dummyLevels[2].upgradeGoldCost > 0)

		local snapshot = IdleSessionDomain.buildSnapshot(DataConfig.default, config, 0, false, "Greatsword", nil)
		assert.equal(snapshot.goldPerSec, 0)
		assert.equal(snapshot.nextPenCost, config.pen.penLevels[2].upgradeGoldCost)
		assert.equal(snapshot.nextDummyCost, config.mastery.dummyLevels[2].upgradeGoldCost)
		assert.equal(snapshot.inventoryCount, 0)
		assert.equal(#DataConfig.default.penEggs, 0)
		assert.equal(DataConfig.default.gold, 0)
	end)

	t.test("caps offline gold at 12 hours and keeps an integer lastActiveUnix", function()
		local monsterGps = config.pen.monsters[1].penGoldPerSec
			* config.pen.grades[1].penGoldMult
			* config.pen.penLevels[1].penGoldMult
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.gold = 10
		profile.lastActiveUnix = 1_000_000
		profile.penMonsters = {
			{ uid = "pen-monster", monsterId = 1, gradeId = 1 },
		}
		local before = stamp(profile)
		local returnedAt = 1_000_000 + (48 * 3600)
		local nextProfile, earned = IdleSessionDomain.onJoin(profile, config, returnedAt)
		assertUntouched(profile, before)
		local capped = monsterGps * (12 * 3600)
		local uncapped = monsterGps * (48 * 3600)
		assert.near(earned, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.truthy(earned < uncapped)
		assert.near(nextProfile.gold, 10 + capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.equal(nextProfile.lastActiveUnix, returnedAt)
		assertValid(nextProfile)

		local fresh = IdleSessionDomain.cloneProfile(DataConfig.default)
		fresh.penMonsters = {
			{ uid = "new", monsterId = 1, gradeId = 1 },
		}
		local joined, freshEarned = IdleSessionDomain.onJoin(fresh, config, 48 * 3600)
		assert.equal(freshEarned, 0)
		assert.equal(joined.gold, 0)
		assert.equal(joined.lastActiveUnix, 48 * 3600)
		assert.equal(fresh.lastActiveUnix, 0)
		assertValid(joined)
	end)

	t.test("does not move lastActiveUnix until the next whole second", function()
		local joined, earned = IdleSessionDomain.onJoin(DataConfig.default, config, 5000.8)
		assert.equal(earned, 0)
		assert.equal(joined.lastActiveUnix, 5000)
		assert.equal(DataConfig.default.lastActiveUnix, 0)
		assertValid(joined)

		local before = stamp(joined)
		local same, sameEarned = IdleSessionDomain.tick(joined, config, 5000.75)
		assertUntouched(joined, before)
		assert.equal(sameEarned, 0)
		assert.equal(same.lastActiveUnix, 5000)
		assertValid(same)

		local later, laterEarned = IdleSessionDomain.tick(joined, config, 5002.2)
		assert.equal(laterEarned, 0)
		assert.equal(later.lastActiveUnix, 5002)
		assertValid(later)
		assert.equal(joined.lastActiveUnix, 5000)
	end)

	t.test("runs the place hatch tick upgrade loop without mutating the input profile", function()
		local eggCfg = config.pen.eggs[config.starterEggId]
		local monsterId = eggCfg.monsterWeights[1].id
		local gradeId = eggCfg.gradeWeights[1].id
		local perMonster = config.pen.monsters[monsterId].penGoldPerSec * config.pen.grades[gradeId].penGoldMult
		local slots = config.pen.penLevels[1].penSlots
		assert.truthy(slots >= 1)
		assert.truthy(config.pen.maxEggQueue >= slots)

		local current = IdleSessionDomain.onJoin(DataConfig.default, config, 10_000)
		assertValid(current)
		local placedAt = 10_000

		for index = 1, slots do
			local before = stamp(current)
			local placedOk, placed =
				IdleSessionDomain.placeEgg(current, config, config.starterEggId, "egg-" .. index, placedAt)
			assert.truthy(placedOk)
			assertUntouched(current, before)
			assert.equal(#placed.penEggs, index)
			assertValid(placed)
			current = placed
		end

		local fullBefore = stamp(current)
		local fullOk, fullReason =
			IdleSessionDomain.placeEgg(current, config, config.starterEggId, "egg-extra", placedAt)
		assert.falsy(fullOk)
		assert.equal(fullReason, "EggQueueFull")
		assertUntouched(current, fullBefore)

		local readyAt = current.penEggs[1].hatchReadyAt
		local earlyBefore = stamp(current)
		local earlyOk, earlyReason = IdleSessionDomain.hatchEgg(
			current,
			config,
			current.penEggs[1].uid,
			nil,
			"mon-early",
			readyAt - 0.01,
			zeroRng
		)
		assert.falsy(earlyOk)
		assert.equal(earlyReason, "NotReady")
		assertUntouched(current, earlyBefore)
		local noneOk, noneReason =
			IdleSessionDomain.hatchEgg(current, config, nil, nil, "mon-none", readyAt - 0.01, zeroRng)
		assert.falsy(noneOk)
		assert.equal(noneReason, "NoReadyEgg")
		assertUntouched(current, earlyBefore)

		for index = 1, slots do
			local before = stamp(current)
			local hatchedOk, hatched, monster =
				IdleSessionDomain.hatchEgg(current, config, nil, nil, "mon-" .. index, readyAt, zeroRng)
			assert.truthy(hatchedOk)
			assertUntouched(current, before)
			assert.equal(monster.uid, "mon-" .. index)
			assert.equal(monster.monsterId, monsterId)
			assert.equal(monster.gradeId, gradeId)
			assert.equal(#hatched.penMonsters, index)
			assert.equal(#hatched.monsterInventory, 0)
			assertValid(hatched)
			current = hatched
		end

		local extraBefore = stamp(current)
		local extraOk, extra =
			IdleSessionDomain.placeEgg(current, config, config.starterEggId, "egg-inventory", readyAt)
		assert.truthy(extraOk)
		assertUntouched(current, extraBefore)
		assertValid(extra)
		local inventoryReadyAt = extra.penEggs[1].hatchReadyAt
		local inventoryBefore = stamp(extra)
		local inventoryOk, stored =
			IdleSessionDomain.hatchEgg(extra, config, nil, nil, "mon-inventory", inventoryReadyAt, zeroRng)
		assert.truthy(inventoryOk)
		assertUntouched(extra, inventoryBefore)
		assert.equal(#stored.penMonsters, slots)
		assert.equal(#stored.monsterInventory, 1)
		assertValid(stored)
		current = stored

		local gps = perMonster * slots * config.pen.penLevels[1].penGoldMult
		local penCost = config.pen.penLevels[2].upgradeGoldCost
		local dummyCost = config.mastery.dummyLevels[2].upgradeGoldCost
		local elapsed = math.ceil((penCost + dummyCost) / gps) + 1
		local tickAt = current.lastActiveUnix + elapsed
		local tickBefore = stamp(current)
		local ticked, earned = IdleSessionDomain.tick(current, config, tickAt)
		assertUntouched(current, tickBefore)
		assert.near(earned, gps * elapsed, math.max(1e-4, math.abs(gps * elapsed) * 1e-9))
		assert.truthy(ticked.gold >= penCost + dummyCost)
		assert.equal(ticked.lastActiveUnix, tickAt)
		assertValid(ticked)

		local penBefore = stamp(ticked)
		local penOk, upgradedPen = IdleSessionDomain.upgradePen(ticked, config)
		assert.truthy(penOk)
		assertUntouched(ticked, penBefore)
		assert.equal(upgradedPen.penLevel, 2)
		assert.near(upgradedPen.gold, ticked.gold - penCost, math.max(1e-4, penCost * 1e-9))
		assertValid(upgradedPen)

		local hitBefore = stamp(upgradedPen)
		local hitOk, afterHit, mastery = IdleSessionDomain.hitDummy(upgradedPen, config, "Greatsword")
		assert.truthy(hitOk)
		assertUntouched(upgradedPen, hitBefore)
		assert.equal(mastery, config.mastery.dummyLevels[1].masteryPerHit)
		assert.equal(afterHit.weaponMastery.Greatsword, mastery)
		assert.equal(afterHit.weaponMastery.Staff, 0)
		assert.equal(afterHit.gold, upgradedPen.gold)
		assertValid(afterHit)

		local dummyBefore = stamp(afterHit)
		local dummyOk, upgradedDummy = IdleSessionDomain.upgradeDummy(afterHit, config)
		assert.truthy(dummyOk)
		assertUntouched(afterHit, dummyBefore)
		assert.equal(upgradedDummy.dummyLevel, 2)
		assert.near(upgradedDummy.gold, afterHit.gold - dummyCost, math.max(1e-4, dummyCost * 1e-9))
		assertValid(upgradedDummy)

		local snapBefore = stamp(upgradedDummy)
		local snapshot = IdleSessionDomain.buildSnapshot(upgradedDummy, config, tickAt, true, "Greatsword", 0)
		assertUntouched(upgradedDummy, snapBefore)
		local expectedGps = perMonster * slots * config.pen.penLevels[2].penGoldMult
		assert.near(snapshot.goldPerSec, expectedGps, math.max(1e-4, math.abs(expectedGps) * 1e-9))
		assert.equal(snapshot.nextPenCost, config.pen.penLevels[3].upgradeGoldCost)
		assert.equal(snapshot.nextDummyCost, config.mastery.dummyLevels[3].upgradeGoldCost)
		assert.equal(snapshot.inventoryCount, 1)
		assert.equal(snapshot.penSlotsMax, config.pen.penLevels[2].penSlots)
		assert.equal(#snapshot.eggs, 0)
		assert.equal(#snapshot.deployedMonsters, slots)
		assert.equal(snapshot.pvpEnabled, true)
		assert.equal(snapshot.activeWeaponType, "Greatsword")
		assert.equal(snapshot.masteryByWeapon.Greatsword, mastery)
		assertValid(upgradedDummy)

		local maxPen = 0
		local maxDummy = 0
		for level in config.pen.penLevels do
			if level > maxPen then
				maxPen = level
			end
		end
		for level in config.mastery.dummyLevels do
			if level > maxDummy then
				maxDummy = level
			end
		end
		local maxed = IdleSessionDomain.cloneProfile(upgradedDummy)
		maxed.penLevel = maxPen
		maxed.dummyLevel = maxDummy
		local maxSnapshot = IdleSessionDomain.buildSnapshot(maxed, config, tickAt, false, "Hammer", nil)
		assert.equal(maxSnapshot.nextPenCost, nil)
		assert.equal(maxSnapshot.nextDummyCost, nil)
		assert.equal(maxSnapshot.penSlotsMax, config.pen.penLevels[maxPen].penSlots)
		assert.equal(maxed.penLevel, maxPen)

		assert.equal(DataConfig.default.gold, 0)
		assert.equal(DataConfig.default.lastActiveUnix, 0)
		assert.equal(#DataConfig.default.penEggs, 0)
		assert.equal(#DataConfig.default.penMonsters, 0)
		assert.equal(#DataConfig.default.monsterInventory, 0)
	end)
end
