--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local DummyAutoTrainRules = require("../../src/ReplicatedStorage/Shared/Rules/DummyAutoTrainRules")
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
		assert.equal(snapshot.offlineEarned, 0)
		assert.equal(snapshot.offlineElapsedSec, 0)
		assert.equal(snapshot.nextPenCost, config.pen.penLevels[2].upgradeGoldCost)
		assert.equal(snapshot.nextDummyCost, config.mastery.dummyLevels[2].upgradeGoldCost)
		assert.equal(snapshot.inventoryCount, 0)
		assert.equal(#DataConfig.default.penEggs, 0)
		assert.equal(DataConfig.default.gold, 0)
	end)

	t.test("reads MonsterInventoryMaxSlots from ConstDataSheet and falls back to 200", function()
		assert.equal(config.monsterInventoryMaxSlots, constValue(tables.consts, "MonsterInventoryMaxSlots"))
		assert.equal(config.monsterInventoryMaxSlots, 200)
		local snapshot = IdleSessionDomain.buildSnapshot(DataConfig.default, config, 0, false, "Greatsword", nil)
		assert.equal(snapshot.monsterInventoryMaxSlots, config.monsterInventoryMaxSlots)

		local stripped = {}
		for _, row in tables.consts do
			if row.Key ~= "MonsterInventoryMaxSlots" then
				table.insert(stripped, row)
			end
		end
		local fallbackConfig = IdleSessionDomain.buildConfig({
			consts = stripped,
			grades = tables.grades,
			monsters = tables.monsters,
			eggs = tables.eggs,
			facilities = tables.facilities,
		})
		assert.equal(fallbackConfig.monsterInventoryMaxSlots, 200)
		local fallbackSnapshot =
			IdleSessionDomain.buildSnapshot(DataConfig.default, fallbackConfig, 0, false, "Greatsword", nil)
		assert.equal(fallbackSnapshot.monsterInventoryMaxSlots, 200)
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
		local nextProfile, earned, elapsed = IdleSessionDomain.onJoin(profile, config, returnedAt)
		assertUntouched(profile, before)
		local capped = monsterGps * (12 * 3600)
		local uncapped = monsterGps * (48 * 3600)
		assert.near(earned, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.truthy(earned < uncapped)
		assert.equal(elapsed, 12 * 3600)
		assert.equal(nextProfile.gold, 10)
		assert.near(nextProfile.pendingOfflineGold :: number, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.equal(nextProfile.lastActiveUnix, returnedAt)
		assertValid(nextProfile)
		local offlineSnap =
			IdleSessionDomain.buildSnapshot(nextProfile, config, returnedAt, false, "Greatsword", earned, nil, elapsed)
		assert.near(offlineSnap.offlineEarned, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.near(offlineSnap.pendingOfflineGold, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.equal(offlineSnap.offlineElapsedSec, 12 * 3600)
		assert.equal(offlineSnap.gold, 10)
		local claimOk, claimedProfile, claimedAmount = IdleSessionDomain.claimOfflineGold(nextProfile)
		assert.equal(claimOk, true)
		assert.near(claimedAmount, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.near((claimedProfile :: any).gold, 10 + capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.equal((claimedProfile :: any).pendingOfflineGold, nil)
		assertValid(claimedProfile :: any)
		local shortAt = 1_000_000 + 90 * 60
		local _, shortEarned, shortElapsed = IdleSessionDomain.onJoin(profile, config, shortAt)
		assert.equal(shortElapsed, 90 * 60)
		assert.near(shortEarned, monsterGps * shortElapsed, math.max(1e-4, math.abs(monsterGps * shortElapsed) * 1e-9))

		local fresh = IdleSessionDomain.cloneProfile(DataConfig.default)
		fresh.penMonsters = {
			{ uid = "new", monsterId = 1, gradeId = 1 },
		}
		local joined, freshEarned, freshElapsed = IdleSessionDomain.onJoin(fresh, config, 48 * 3600)
		assert.equal(freshEarned, 0)
		assert.equal(freshElapsed, 0)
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

		local queued = current
		for index = slots + 1, config.pen.maxEggQueue do
			local queuedOk, queuedProfile =
				IdleSessionDomain.placeEgg(queued, config, config.starterEggId, "egg-q-" .. index, placedAt)
			assert.truthy(queuedOk)
			queued = queuedProfile
		end
		assert.equal(#queued.penEggs, config.pen.maxEggQueue)
		assert.equal(#current.penEggs, slots)
		local fullBefore = stamp(queued)
		local fullOk, fullReason =
			IdleSessionDomain.placeEgg(queued, config, config.starterEggId, "egg-extra", placedAt)
		assert.falsy(fullOk)
		assert.equal(fullReason, "EggQueueFull")
		assertUntouched(queued, fullBefore)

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
		assert.equal(mastery, config.dummyExpPerHitByLevel[1])
		assert.equal(afterHit.hunterExp, upgradedPen.hunterExp + mastery)
		assert.equal(afterHit.weaponMastery.Greatsword, upgradedPen.weaponMastery.Greatsword)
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
		assert.equal(snapshot.masteryByWeapon.Greatsword, 0)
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

	t.test("moves overflow monsters through deploy, swap, recall, auto-best, and release", function()
		assert.equal(config.pen.penLevels[1].penSlots, 4)
		assert.equal(config.pen.penLevels[2].penSlots, 5)

		local function placeAndHatch(profile, eggUid: string, monsterUid: string)
			local before = stamp(profile)
			local placedOk, placed =
				IdleSessionDomain.placeEgg(profile, config, config.starterEggId, eggUid, profile.lastActiveUnix)
			assert.truthy(placedOk)
			assertUntouched(profile, before)
			assertValid(placed)

			local readyAt = placed.penEggs[1].hatchReadyAt
			local hatchBefore = stamp(placed)
			local hatchedOk, hatched =
				IdleSessionDomain.hatchEgg(placed, config, nil, nil, monsterUid, readyAt, zeroRng)
			assert.truthy(hatchedOk)
			assertUntouched(placed, hatchBefore)
			assertValid(hatched)
			return hatched
		end

		local current = IdleSessionDomain.onJoin(DataConfig.default, config, 20_000)
		assertValid(current)
		assert.equal(current.lastActiveUnix, 20_000)

		for index = 1, 4 do
			current = placeAndHatch(current, "egg-pen-" .. index, "pen-" .. index)
			assert.equal(#current.penMonsters, index)
			assert.equal(#current.monsterInventory, 0)
		end
		current = placeAndHatch(current, "egg-inv-a", "inv-a")
		current = placeAndHatch(current, "egg-inv-b", "inv-b")
		assert.equal(#current.penMonsters, 4)
		assert.equal(#current.monsterInventory, 2)

		local speciesId = current.penMonsters[1].monsterId
		local speciesGrade = current.penMonsters[1].gradeId
		for _, owned in current.penMonsters do
			assert.equal(owned.monsterId, speciesId)
			assert.equal(owned.gradeId, speciesGrade)
		end
		for _, owned in current.monsterInventory do
			assert.equal(owned.monsterId, speciesId)
			assert.equal(owned.gradeId, speciesGrade)
		end

		local snapBefore = stamp(current)
		local snapshot =
			IdleSessionDomain.buildSnapshot(current, config, current.lastActiveUnix, false, "Greatsword", nil)
		assertUntouched(current, snapBefore)
		assert.truthy(snapshot.goldPerSec > 0)
		assert.equal(snapshot.inventoryCount, 2)
		assert.equal(#snapshot.inventoryMonsters, 2)
		assert.deepEqual(snapshot.inventoryMonsters, current.monsterInventory)
		assert.truthy(snapshot.inventoryMonsters ~= current.monsterInventory)
		assert.truthy(snapshot.inventoryMonsters[1] ~= current.monsterInventory[1])
		assert.equal(snapshot.inventoryMonsters[1].uid, "inv-a")
		assert.equal(snapshot.inventoryMonsters[2].uid, "inv-b")

		local penCost = config.pen.penLevels[2].upgradeGoldCost
		local elapsed = math.ceil(penCost / snapshot.goldPerSec) + 1
		local tickAt = current.lastActiveUnix + elapsed
		local tickBefore = stamp(current)
		local ticked, earned = IdleSessionDomain.tick(current, config, tickAt)
		assertUntouched(current, tickBefore)
		assert.truthy(earned >= penCost)
		assertValid(ticked)

		local upgradeBefore = stamp(ticked)
		local upgradeOk, upgraded = IdleSessionDomain.upgradePen(ticked, config)
		assert.truthy(upgradeOk)
		assertUntouched(ticked, upgradeBefore)
		assert.equal(upgraded.penLevel, 2)
		assertValid(upgraded)
		current = upgraded

		local deployBefore = stamp(current)
		local deployOk, deployed = IdleSessionDomain.deployMonster(current, config, "inv-a")
		assert.truthy(deployOk)
		assertUntouched(current, deployBefore)
		assert.equal(#deployed.penMonsters, 5)
		assert.equal(deployed.penMonsters[5].uid, "inv-a")
		assert.equal(#deployed.monsterInventory, 1)
		assert.equal(deployed.monsterInventory[1].uid, "inv-b")
		assertValid(deployed)
		current = deployed

		local swapBefore = stamp(current)
		local swapOk, swapped = IdleSessionDomain.swapMonster(current, "pen-1", "inv-b")
		assert.truthy(swapOk)
		assertUntouched(current, swapBefore)
		assert.equal(swapped.penMonsters[1].uid, "inv-b")
		assert.equal(swapped.penMonsters[2].uid, "pen-2")
		assert.equal(swapped.penMonsters[5].uid, "inv-a")
		assert.equal(swapped.monsterInventory[1].uid, "pen-1")
		assertValid(swapped)
		current = swapped

		local recallBefore = stamp(current)
		local recallOk, recalled = IdleSessionDomain.recallMonster(current, "inv-a")
		assert.truthy(recallOk)
		assertUntouched(current, recallBefore)
		assert.equal(#recalled.penMonsters, 4)
		assert.equal(recalled.penMonsters[1].uid, "inv-b")
		assert.equal(#recalled.monsterInventory, 2)
		assert.equal(recalled.monsterInventory[1].uid, "pen-1")
		assert.equal(recalled.monsterInventory[2].uid, "inv-a")
		assertValid(recalled)
		current = recalled

		local autoBefore = stamp(current)
		local autoOk, optimized, changed = IdleSessionDomain.autoDeployBest(current, config)
		assert.truthy(autoOk)
		assert.equal(changed, true)
		assertUntouched(current, autoBefore)
		assertValid(optimized)
		assert.equal(optimized.penMonsters[1].uid, "inv-a")
		assert.equal(optimized.penMonsters[2].uid, "inv-b")
		assert.equal(optimized.penMonsters[3].uid, "pen-1")
		assert.equal(optimized.penMonsters[4].uid, "pen-2")
		assert.equal(optimized.penMonsters[5].uid, "pen-3")
		assert.equal(optimized.monsterInventory[1].uid, "pen-4")
		current = optimized

		local blockedBefore = stamp(current)
		local blockedOk, blockedReason, blockedRemoved =
			IdleSessionDomain.releaseMonster(current, current.penMonsters[1].uid)
		assert.falsy(blockedOk)
		assert.equal(blockedReason, "MonsterDeployed")
		assert.equal(blockedRemoved, nil)
		assertUntouched(current, blockedBefore)

		local releaseBefore = stamp(current)
		local releaseOk, released, removed = IdleSessionDomain.releaseMonster(current, "pen-4")
		assert.truthy(releaseOk)
		assertUntouched(current, releaseBefore)
		assert.equal(removed.uid, "pen-4")
		assert.equal(removed.monsterId, speciesId)
		assert.equal(#released.penMonsters, 5)
		assert.equal(#released.monsterInventory, 0)
		assertValid(released)

		local afterSnap = IdleSessionDomain.buildSnapshot(released, config, tickAt, true, "Staff", nil)
		assert.equal(afterSnap.inventoryCount, 0)
		assert.equal(#afterSnap.inventoryMonsters, 0)
		assert.equal(#afterSnap.deployedMonsters, 5)
		assert.equal(DataConfig.default.gold, 0)
		assert.equal(#DataConfig.default.penMonsters, 0)
		assert.equal(#DataConfig.default.monsterInventory, 0)
	end)

	t.test("applies enclosure gold and dummy mastery bonuses to accrual and the snapshot", function()
		local monsterGps = config.pen.monsters[1].penGoldPerSec
			* config.pen.grades[1].penGoldMult
			* config.pen.penLevels[1].penGoldMult
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.gold = 10
		profile.lastActiveUnix = 1_000_000
		profile.penMonsters = {
			{ uid = "pen-monster", monsterId = 1, gradeId = 1 },
		}
		local bonuses = {
			goldBonusMult = 1.5,
			offlineCapMult = 1.25,
			masteryBonusMult = 1.5,
		}
		local returnedAt = 1_000_000 + (48 * 3600)
		local nextProfile, earned, elapsed = IdleSessionDomain.onJoin(profile, config, returnedAt, bonuses)
		local capped = monsterGps * 1.5 * (12 * 3600 * 1.25)
		assert.near(earned, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		assert.equal(elapsed, 12 * 3600 * 1.25)
		assert.equal(nextProfile.gold, 10)
		assert.near(nextProfile.pendingOfflineGold :: number, capped, math.max(1e-4, math.abs(capped) * 1e-9))
		local boostedSnap = IdleSessionDomain.buildSnapshot(
			nextProfile,
			config,
			returnedAt,
			false,
			"Greatsword",
			earned,
			bonuses,
			elapsed
		)
		assert.equal(boostedSnap.offlineElapsedSec, 12 * 3600 * 1.25)
		assert.near(boostedSnap.offlineEarned, capped, math.max(1e-4, math.abs(capped) * 1e-9))

		local snapshot =
			IdleSessionDomain.buildSnapshot(nextProfile, config, returnedAt, false, "Greatsword", 0, bonuses)
		assert.near(snapshot.goldPerSec, monsterGps * 1.5, math.max(1e-4, math.abs(monsterGps * 1.5) * 1e-9))
		local plainSnap = IdleSessionDomain.buildSnapshot(nextProfile, config, returnedAt, false, "Greatsword", 0)
		assert.near(plainSnap.goldPerSec, monsterGps, math.max(1e-4, math.abs(monsterGps) * 1e-9))

		local ticked, tickEarned = IdleSessionDomain.tick(nextProfile, config, returnedAt + 10, bonuses)
		assert.near(tickEarned, monsterGps * 1.5 * 10, math.max(1e-4, math.abs(monsterGps * 15) * 1e-9))
		assert.equal(ticked.lastActiveUnix, returnedAt + 10)

		local baseHit = config.dummyExpPerHitByLevel[profile.dummyLevel]
		local hitOk, afterHit, mastery = IdleSessionDomain.hitDummy(nextProfile, config, "Greatsword", bonuses)
		assert.truthy(hitOk)
		assert.near(mastery, baseHit * 1.5, 1e-6)
		assert.near(afterHit.hunterExp, nextProfile.hunterExp + baseHit * 1.5, 1e-6)
		assert.equal(afterHit.weaponMastery.Greatsword, nextProfile.weaponMastery.Greatsword)

		local masterySnap =
			IdleSessionDomain.buildSnapshot(afterHit, config, returnedAt, false, "Greatsword", nil, bonuses)
		local basePerSec = DummyAutoTrainRules.computeMasteryPerSec(
			config.mastery.dummyLevels[profile.dummyLevel].masteryPerHit,
			DummyAutoTrainRules.resolveMasteryTickSec(config.dummyAuto)
		)
		assert.near(masterySnap.dummyMasteryPerSec, basePerSec * 1.5, 1e-6)
		local unboosted = IdleSessionDomain.buildSnapshot(afterHit, config, returnedAt, false, "Greatsword", nil)
		assert.near(unboosted.dummyMasteryPerSec, basePerSec, 1e-6)
	end)

	t.test("assigns legacy cage slots on join and keeps the others when one cage hatches", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.lastActiveUnix = 0
		profile.penEggs = {
			{ uid = "legacy-a", eggId = config.starterEggId, placedAt = 10, hatchReadyAt = 99999 },
			{ uid = "locked-b", eggId = config.starterEggId, placedAt = 10, hatchReadyAt = 99999, slotIndex = 3 },
			{ uid = "legacy-c", eggId = config.starterEggId, placedAt = 10, hatchReadyAt = 99999 },
		}
		local joined = IdleSessionDomain.onJoin(profile, config, 20)
		assert.equal(profile.penEggs[1].slotIndex, nil)
		assert.equal(profile.penEggs[3].slotIndex, nil)
		assert.equal(joined.penEggs[1].uid, "legacy-a")
		assert.equal(joined.penEggs[1].slotIndex, 1)
		assert.equal(joined.penEggs[2].uid, "locked-b")
		assert.equal(joined.penEggs[2].slotIndex, 3)
		assert.equal(joined.penEggs[3].uid, "legacy-c")
		assert.equal(joined.penEggs[3].slotIndex, 2)
		assertValid(joined)

		local cloned = IdleSessionDomain.cloneProfile(joined)
		assert.equal(cloned.penEggs[2].slotIndex, 3)
		cloned.penEggs[2].slotIndex = 8
		assert.equal(joined.penEggs[2].slotIndex, 3)

		local current = IdleSessionDomain.onJoin(DataConfig.default, config, 100)
		for index = 1, 3 do
			local placedOk, placed =
				IdleSessionDomain.placeEgg(current, config, config.starterEggId, "egg-" .. index, 100)
			assert.truthy(placedOk)
			current = placed
		end
		assert.equal(current.penEggs[1].slotIndex, 1)
		assert.equal(current.penEggs[2].slotIndex, 2)
		assert.equal(current.penEggs[3].slotIndex, 3)
		local readyAt = current.penEggs[1].hatchReadyAt
		local hatchedOk, hatched, monster, slotIndex =
			IdleSessionDomain.hatchEgg(current, config, "egg-1", "Inventory", "mon-1", readyAt, zeroRng)
		assert.truthy(hatchedOk)
		assert.equal(monster.uid, "mon-1")
		assert.equal(slotIndex, 1)
		assert.equal(#hatched.penEggs, 2)
		assert.equal(hatched.penEggs[1].slotIndex, 2)
		assert.equal(hatched.penEggs[2].slotIndex, 3)
		assert.equal(current.penEggs[2].slotIndex, 2)
		assert.equal(current.penEggs[3].slotIndex, 3)
		local reusedOk, reused = IdleSessionDomain.placeEgg(hatched, config, config.starterEggId, "egg-next", readyAt)
		assert.truthy(reusedOk)
		assert.equal(reused.penEggs[3].slotIndex, 1)
		assert.equal(reused.penEggs[1].slotIndex, 2)
		assertValid(reused)
	end)

	t.test("setGold replaces gold without mutating the input profile", function()
		local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.gold = 40
		local before = stamp(profile)

		local zeroOk, cleared = IdleSessionDomain.setGold(profile, 0)
		assert.truthy(zeroOk)
		assert.equal((cleared :: any).gold, 0)
		assertUntouched(profile, before)
		assertValid(cleared)

		local capOk, capped = IdleSessionDomain.setGold(profile, BigNumberRules.MAX_CAP)
		assert.truthy(capOk)
		assert.equal((capped :: any).gold, BigNumberRules.MAX_CAP)
		assert.equal(profile.gold, 40)
		assertValid(capped)

		assert.falsy((IdleSessionDomain.setGold(profile, -1)))
		assert.falsy((IdleSessionDomain.setGold(profile, math.huge)))
		assert.falsy((IdleSessionDomain.setGold(profile, 0 / 0)))
		assert.falsy((IdleSessionDomain.setGold(profile, BigNumberRules.MAX_CAP * 2)))
	end)

	t.test("rolls cage grade once and keeps it through carry, bag, pen, and hatch", function()
		assert.equal(DataConfig.default.schemaVersion, 6)
		assert.equal(
			IdleSessionDomain.rollCageGrade(501, config, function()
				return 0
			end),
			1
		)
		assert.equal(
			IdleSessionDomain.rollCageGrade(501, config, function()
				return 0.999
			end),
			5
		)
		assert.equal(
			IdleSessionDomain.rollCageGrade(999999, config, function()
				return 0
			end),
			1
		)

		local emptyWeights = {
			pen = {
				eggs = {
					[7] = {
						hatchSeconds = 1,
						monsterWeights = {},
						gradeWeights = {},
						gradeId = 4,
					},
					[8] = {
						hatchSeconds = 1,
						monsterWeights = {},
						gradeWeights = {},
					},
				},
			},
		}
		assert.equal(
			IdleSessionDomain.rollCageGrade(7, emptyWeights :: any, function()
				return 0
			end),
			4
		)
		assert.equal(
			IdleSessionDomain.rollCageGrade(8, emptyWeights :: any, function()
				return 0
			end),
			1
		)

		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local carryOk, carryingOrReason = IdleSessionDomain.startCarryCage(profile, config, "carry-g4", 501, 50, 2, 4)
		assert.equal(carryOk, true)
		local carrying = carryingOrReason :: DataConfig.PlayerProfile
		local directOk, directOrReason = IdleSessionDomain.placeCarriedCageInPen(carrying, config, 50)
		assert.equal(directOk, true)
		local direct = directOrReason :: DataConfig.PlayerProfile
		assert.equal(direct.penEggs[1].rolledGradeId, 4)
		assert.equal(direct.schemaVersion, 6)
		local directHatchOk, _, directMonster = IdleSessionDomain.hatchEgg(
			direct,
			config,
			"carry-g4",
			"Inventory",
			"direct-beast",
			direct.penEggs[1].hatchReadyAt,
			function()
				return 0
			end
		)
		assert.equal(directHatchOk, true)
		assert.equal((directMonster :: any).gradeId, 4)

		local againOk, again = IdleSessionDomain.startCarryCage(profile, config, "bag-g3", 503, 60, 4, 3)
		assert.equal(againOk, true)
		local bagCarry = again :: DataConfig.PlayerProfile
		local storeOk, storedOrReason = IdleSessionDomain.storeCarriedCageInInventory(bagCarry, config)
		assert.equal(storeOk, true)
		local stored = storedOrReason :: DataConfig.PlayerProfile
		assert.equal(stored.cageInventory[1].rolledGradeId, 3)
		local bagPlaceOk, bagPlaced = IdleSessionDomain.placeStoredCageInPen(stored, config, "bag-g3", 60)
		assert.equal(bagPlaceOk, true)
		local bagPen = bagPlaced :: DataConfig.PlayerProfile
		local snapshot = IdleSessionDomain.buildSnapshot(bagPen, config, 60, false, "Greatsword", nil)
		assert.equal(snapshot.eggs[1].rolledGradeId, 3)
		assert.equal(IdleSessionDomain.cloneProfile(bagPen).penEggs[1].rolledGradeId, 3)
		local bagHatchOk, _, bagMonster, _, bagDestination, bagEggId = IdleSessionDomain.hatchEgg(
			bagPen,
			config,
			"bag-g3",
			"Pen",
			"bag-beast",
			bagPen.penEggs[1].hatchReadyAt,
			function()
				return 0.99
			end
		)
		assert.equal(bagHatchOk, true)
		assert.equal((bagMonster :: any).gradeId, 3)
		assert.equal(bagDestination, "Pen")
		assert.equal(bagEggId, 503)

		local function checked(rolled: any): boolean
			local sample = IdleSessionDomain.cloneProfile(DataConfig.default)
			sample.carryingCage = {
				uid = "grade-check",
				eggId = 501,
				acquiredAt = 1,
				sourceFloor = 1,
				rolledGradeId = rolled,
			}
			sample.cageInventory = {
				{
					uid = "stored-check",
					eggId = 501,
					acquiredAt = 1,
					rolledGradeId = rolled,
				},
			}
			sample.penEggs = {
				{
					uid = "egg-check",
					eggId = 501,
					placedAt = 1,
					hatchReadyAt = 2,
					slotIndex = 1,
					rolledGradeId = rolled,
				},
			}
			local valid = DataConfig.check(sample)
			return valid == true
		end
		assert.equal(checked(nil), true)
		assert.equal(checked(1), true)
		assert.equal(checked(5), true)
		assert.equal(checked(0), false)
		assert.equal(checked(6), false)
		assert.equal(checked(1.5), false)
		assert.equal(checked(0 / 0), false)
	end)

	t.test("loads DummyExpPerHit and DummyPrefabName and awards Hunter EXP without offline dummy EXP", function()
		local tables = loadTables()
		local config = IdleSessionDomain.buildConfig(tables)
		assert.equal(config.dummyExpPerHitByLevel[1], 10)
		assert.equal(config.dummyPrefabByLevel[1], "Dummy_Lv1")
		assert.equal(config.dummyPrefabByLevel[21], "Dummy_Lv21")
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local beforeExp = profile.hunterExp
		local hitOk, afterHit, gained = IdleSessionDomain.hitDummy(profile, config, "Greatsword", {
			dummyExpBonusMult = 2,
			expPassMult = 1.5,
			monthlyBoostMult = 2,
		})
		assert.truthy(hitOk)
		assert.near(gained, 10 * 2 * 1.5 * 2, 1e-6)
		assert.near(afterHit.hunterExp, beforeExp + gained, 1e-6)
		assert.equal(afterHit.weaponMastery.Greatsword, 0)

		local offlineProfile = IdleSessionDomain.cloneProfile(DataConfig.default)
		offlineProfile.lastActiveUnix = 0
		local returned, earned = IdleSessionDomain.onJoin(offlineProfile, config, 3600)
		assert.equal(returned.hunterExp, offlineProfile.hunterExp)
		assert.truthy(earned >= 0)
	end)

	t.test(
		"accumulates pendingOfflineGold across joins and supports single, batch, locked, and carried cage selling",
		function()
			local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
			profile.gold = 0
			profile.lastActiveUnix = 1000
			profile.penMonsters = { { uid = "m1", monsterId = 1, gradeId = 1 } }
			local j1, e1 = IdleSessionDomain.onJoin(profile, config, 1100)
			local j2, e2 = IdleSessionDomain.onJoin(j1, config, 1200)
			assert.equal(j2.gold, 0)
			assert.near(j2.pendingOfflineGold :: number, e1 + e2, 1e-4)
			local claimOk, claimed, amount = IdleSessionDomain.claimOfflineGold(j2)
			assert.equal(claimOk, true)
			assert.near(amount, e1 + e2, 1e-4)
			assert.near((claimed :: any).gold, e1 + e2, 1e-4)
			assert.equal((claimed :: any).pendingOfflineGold, nil)
			local claimAgain = IdleSessionDomain.claimOfflineGold(claimed :: any)
			assert.equal(claimAgain, false)

			local withCages = IdleSessionDomain.cloneProfile(DataConfig.default)
			withCages.cageInventory = {
				{ uid = "cg-1", eggId = config.starterEggId, acquiredAt = 1, rolledGradeId = 1 },
				{ uid = "cg-2", eggId = config.starterEggId, acquiredAt = 2, rolledGradeId = 2 },
				{ uid = "cg-3", eggId = config.starterEggId, acquiredAt = 3, rolledGradeId = 4 },
			}
			local lockOk, lockedProfile = IdleSessionDomain.setCageLocked(withCages, "cg-2", true)
			assert.equal(lockOk, true)
			assertValid(lockedProfile :: any)
			local sellOk, afterBatch, batchRes = IdleSessionDomain.sellCagesByMaxGrade(lockedProfile :: any, config, 2)
			assert.equal(sellOk, true)
			assert.equal(#(batchRes :: any).soldUids, 1)
			assert.equal((batchRes :: any).soldUids[1], "cg-1")
			assert.truthy((afterBatch :: any).gold > 0)
			assert.equal(#(afterBatch :: any).cageInventory, 2)

			local carried = IdleSessionDomain.cloneProfile(DataConfig.default)
			carried.carryingCage =
				{ uid = "cg-carry", eggId = config.starterEggId, acquiredAt = 1, sourceFloor = 1, rolledGradeId = 3 }
			local carrySellOk, afterCarry, refund = IdleSessionDomain.sellCarriedCage(carried, config)
			assert.equal(carrySellOk, true)
			assert.equal((afterCarry :: any).carryingCage, nil)
			assert.truthy(refund > 0)
			assert.equal((afterCarry :: any).gold, refund)
			assertValid(afterCarry :: any)
		end
	)

	t.test("enforces tamed storage cap on inventory hatch and recall", function()
		assert.equal(config.pen.maxInventoryMonsters, config.monsterInventoryMaxSlots)
		assert.equal(config.pen.maxInventoryMonsters, 200)

		local capConfig = IdleSessionDomain.buildConfig(tables)
		capConfig.monsterInventoryMaxSlots = 2
		capConfig.pen.maxInventoryMonsters = 2
		local slots = capConfig.pen.penLevels[1].penSlots
		assert.truthy(slots >= 1)

		local function fillInventory(profile, count: number)
			profile.monsterInventory = {}
			for index = 1, count do
				table.insert(profile.monsterInventory, {
					uid = "bag-" .. index,
					monsterId = 1,
					gradeId = 1,
				})
			end
		end

		local penOpen = IdleSessionDomain.cloneProfile(DataConfig.default)
		fillInventory(penOpen, 2)
		local placedAt = 20_000
		local placeOk, placed =
			IdleSessionDomain.placeEgg(penOpen, capConfig, capConfig.starterEggId, "egg-pen", placedAt)
		assert.truthy(placeOk)
		local readyAt = placed.penEggs[1].hatchReadyAt
		local hatchBefore = stamp(placed)
		local hatchOk, hatched, monster, _, destination =
			IdleSessionDomain.hatchEgg(placed, capConfig, "egg-pen", nil, "mon-pen", readyAt, zeroRng)
		assert.truthy(hatchOk)
		assertUntouched(placed, hatchBefore)
		assert.equal(destination, "Pen")
		assert.equal(monster.uid, "mon-pen")
		assert.equal(#hatched.penMonsters, 1)
		assert.equal(#hatched.monsterInventory, 2)
		assertValid(hatched)

		local bothFull = IdleSessionDomain.cloneProfile(DataConfig.default)
		bothFull.penMonsters = {}
		for index = 1, slots do
			table.insert(bothFull.penMonsters, {
				uid = "pen-" .. index,
				monsterId = 1,
				gradeId = 1,
			})
		end
		fillInventory(bothFull, 2)
		local fullPlaceOk, fullPlaced =
			IdleSessionDomain.placeEgg(bothFull, capConfig, capConfig.starterEggId, "egg-full", placedAt)
		assert.truthy(fullPlaceOk)
		local fullReadyAt = fullPlaced.penEggs[1].hatchReadyAt
		local fullBefore = stamp(fullPlaced)
		local rngCalls = 0
		local function countingRng(): number
			rngCalls += 1
			return 0
		end
		local fullOk, fullReason =
			IdleSessionDomain.hatchEgg(fullPlaced, capConfig, "egg-full", nil, "mon-full", fullReadyAt, countingRng)
		assert.falsy(fullOk)
		assert.equal(fullReason, "MonsterInventoryFull")
		assert.equal(rngCalls, 0)
		assertUntouched(fullPlaced, fullBefore)
		assert.equal(#fullPlaced.penEggs, 1)

		local recallProfile = IdleSessionDomain.cloneProfile(DataConfig.default)
		recallProfile.penMonsters = { { uid = "live", monsterId = 1, gradeId = 1 } }
		fillInventory(recallProfile, 2)
		local recallBefore = stamp(recallProfile)
		local recallOk, recallReason = IdleSessionDomain.recallMonster(recallProfile, "live", capConfig)
		assert.falsy(recallOk)
		assert.equal(recallReason, "MonsterInventoryFull")
		assertUntouched(recallProfile, recallBefore)

		local below = IdleSessionDomain.cloneProfile(DataConfig.default)
		below.penMonsters = { { uid = "live", monsterId = 1, gradeId = 1 } }
		fillInventory(below, 1)
		local belowOk, recalled = IdleSessionDomain.recallMonster(below, "live", capConfig)
		assert.truthy(belowOk)
		assert.equal(#recalled.penMonsters, 0)
		assert.equal(#recalled.monsterInventory, 2)
		assertValid(recalled)
	end)
end
