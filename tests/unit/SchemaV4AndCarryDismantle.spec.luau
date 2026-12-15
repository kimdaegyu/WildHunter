--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local CageCarryRules = require("../../src/ReplicatedStorage/Shared/Rules/CageCarryRules")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local DismantleRules = require("../../src/ReplicatedStorage/Shared/Rules/DismantleRules")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")
local PenIdleRules = require("../../src/ReplicatedStorage/Shared/Rules/PenIdleRules")

local function legacyV1Profile()
	return {
		schemaVersion = 1,
		gold = 80,
		gems = 2,
		hunterLevel = 4,
		hunterExp = 10,
		unlockedZoneId = 2,
		highestBossId = 3,
		penLevel = 2,
		dummyLevel = 2,
		weaponMastery = {
			Greatsword = 3,
			Hammer = 0,
			DualBlades = 0,
			Staff = 1.5,
		},
		penEggs = {},
		penMonsters = {
			{ uid = "pen-1", monsterId = 1, gradeId = 2 },
		},
		monsterInventory = {},
		lastActiveUnix = 50,
	}
end

local function validSettings()
	return {
		sfxVolume = 0.8,
		bgmVolume = 0.5,
		reducedVfx = false,
		showDamageText = true,
		cameraShake = true,
		locale = "ko",
	}
end

local function monsterConfig()
	return {
		monsterDismantleGoldSec = 120,
		grades = {
			[1] = { penGoldMult = 1 },
			[2] = { penGoldMult = 3 },
		},
		monsters = {
			[1] = { penGoldPerSec = 10 },
			[2] = { penGoldPerSec = 1.5 },
		},
	}
end

local function equipConfig()
	return {
		goldRatio = 0.35,
		matRatio = 0.5,
		accessoryBaseGold = 10,
		grades = {
			[1] = { equipStatMult = 1.15 },
			[2] = { equipStatMult = 2 },
		},
	}
end

local function penConfig()
	return {
		maxEggQueue = 4,
		offlineCapSeconds = 100,
		grades = {
			[1] = { penGoldMult = 1, defaultRollWeight = 1 },
			[2] = { penGoldMult = 2, defaultRollWeight = 1 },
			[5] = { penGoldMult = 1, defaultRollWeight = 1 },
		},
		monsters = {
			[1] = { penGoldPerSec = 10 },
			[2] = { penGoldPerSec = 4 },
			[9] = { penGoldPerSec = 10 },
		},
		eggs = {},
		penLevels = {
			[1] = {
				upgradeGoldCost = 100,
				penSlots = 2,
				penGoldMult = 9,
				penHatchSpeedMult = 1,
			},
		},
	}
end

local function monster(uid: string, monsterId: number, gradeId: number, locked: boolean?): any
	local entry = {
		uid = uid,
		monsterId = monsterId,
		gradeId = gradeId,
	}
	if locked ~= nil then
		entry.locked = locked
	end
	return entry
end

local function penState(deployed: { any }, inventory: { any }, penLevel: number?)
	return {
		penLevel = if penLevel == nil then 1 else penLevel,
		gold = 50,
		eggs = {
			{ uid = "egg-1", eggId = 1, placedAt = 1, hatchReadyAt = 5 },
		},
		deployedMonsters = deployed,
		inventoryMonsters = inventory,
		lastGoldTickAt = 9,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("accepts a v4 default and rejects corrupted cages and lock flags", function()
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.equal(DataConfig.default.carryingCage, nil)
		assert.equal(#DataConfig.default.cageInventory, 0)
		assert.truthy(DataConfig.check(DataConfig.default))

		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.carryingCage = {
			uid = "carry-1",
			eggId = 7,
			acquiredAt = 11.5,
			sourceFloor = 15,
		}
		profile.cageInventory = {
			{ uid = "stored-1", eggId = 8, acquiredAt = 0, locked = false },
		}
		profile.penMonsters = {
			{ uid = "m", monsterId = 1, gradeId = 2, locked = true },
		}
		profile.weapons = {
			{ uid = "w", templateId = 1, weaponType = "Staff", gradeId = 2, locked = false },
		}
		profile.armors = {
			{ uid = "a", templateId = 2, slot = "Head", setId = 1, gradeId = 3, locked = true },
		}
		profile.accessories = {
			{
				uid = "c",
				templateId = 3,
				slot = "Ring",
				gradeId = 1,
				damage = 1,
				hp = 2,
				criRate = 0.1,
				locked = false,
			},
		}
		assert.truthy(DataConfig.check(profile))

		local emptyUid = IdleSessionDomain.cloneProfile(profile)
		local carried = emptyUid.carryingCage :: any
		carried.uid = ""
		assert.falsy(DataConfig.check(emptyUid))

		local badFloor = IdleSessionDomain.cloneProfile(profile)
		local floorCage = badFloor.carryingCage :: any
		floorCage.sourceFloor = 16
		assert.falsy(DataConfig.check(badFloor))

		local nanTime = IdleSessionDomain.cloneProfile(profile)
		local timed = nanTime.carryingCage :: any
		timed.acquiredAt = 0 / 0
		assert.falsy(DataConfig.check(nanTime))

		local badEgg = IdleSessionDomain.cloneProfile(profile)
		badEgg.cageInventory[1].eggId = 0
		assert.falsy(DataConfig.check(badEgg))

		local notArray = IdleSessionDomain.cloneProfile(profile)
		local mapInventory = {}
		mapInventory.stored = badEgg.cageInventory[1]
		notArray.cageInventory = mapInventory
		assert.falsy(DataConfig.check(notArray))

		local badLock = IdleSessionDomain.cloneProfile(profile)
		badLock.penMonsters[1].locked = "yes"
		assert.falsy(DataConfig.check(badLock))

		local badWeaponLock = IdleSessionDomain.cloneProfile(profile)
		badWeaponLock.weapons[1].locked = 1
		assert.falsy(DataConfig.check(badWeaponLock))

		local badArmorLock = IdleSessionDomain.cloneProfile(profile)
		badArmorLock.armors[1].locked = "no"
		assert.falsy(DataConfig.check(badArmorLock))
	end)

	t.test("migrates v1 to v2 to v3 to v4 without mutating sources", function()
		local legacy = legacyV1Profile()
		local v2 = DataConfig.migrations[1].migrate(legacy)
		local v3 = DataConfig.migrations[2].migrate(v2)
		assert.equal(v3.schemaVersion, 3)
		v3.settings = validSettings()
		v3.penMonsters[1].locked = true
		v3.weapons = {
			{ uid = "w", templateId = 1001, weaponType = "Greatsword", gradeId = 4, locked = false },
		}
		v3.carryingCage = {
			uid = "carry",
			eggId = 7,
			acquiredAt = 11,
			sourceFloor = 15,
		}
		v3.cageInventory = {
			{ uid = "stored", eggId = 8, acquiredAt = 12, locked = true },
		}

		local v4 = DataConfig.migrations[3].migrate(v3)
		assert.equal(DataConfig.migrations[3].backwardsCompatible, false)
		assert.equal(legacy.schemaVersion, 1)
		assert.equal(v2.schemaVersion, 2)
		assert.equal(v3.schemaVersion, 3)
		assert.equal(v4.schemaVersion, 4)
		assert.truthy(v4 ~= v3)
		assert.truthy(v4.carryingCage ~= v3.carryingCage)
		assert.truthy(v4.cageInventory ~= v3.cageInventory)
		assert.truthy(v4.cageInventory[1] ~= v3.cageInventory[1])
		assert.truthy(v4.penMonsters[1] ~= v3.penMonsters[1])
		assert.equal(v4.gold, 80)
		assert.equal(v4.settings.locale, "ko")
		assert.equal(v4.carryingCage.uid, "carry")
		assert.equal(v4.carryingCage.sourceFloor, 15)
		assert.equal(v4.cageInventory[1].locked, true)
		assert.equal(v4.penMonsters[1].locked, true)
		assert.equal(v4.weapons[1].locked, false)
		assert.equal(v4.weaponMastery.Staff, 1.5)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(v4)))

		v4.carryingCage.uid = "changed"
		v4.cageInventory[1].locked = false
		v4.penMonsters[1].locked = false
		v4.settings.sfxVolume = 0
		assert.equal(v3.carryingCage.uid, "carry")
		assert.equal(v3.cageInventory[1].locked, true)
		assert.equal(v3.penMonsters[1].locked, true)
		assert.equal(v3.settings.sfxVolume, 0.8)

		local again = DataConfig.migrations[3].migrate(v4)
		assert.equal(v4.schemaVersion, 4)
		assert.equal(again.schemaVersion, 4)
		assert.equal(again.carryingCage.uid, "changed")
		assert.equal(again.cageInventory[1].uid, "stored")
		assert.equal(again.penMonsters[1].gradeId, 2)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(again)))

		local invalidCarry = DataConfig.migrations[2].migrate(v2)
		invalidCarry.carryingCage = { uid = "", eggId = 1, acquiredAt = 0, sourceFloor = 1 }
		invalidCarry.cageInventory = {
			{ uid = "ok", eggId = 0, acquiredAt = 1 },
		}
		invalidCarry.penMonsters[1].locked = "no"
		local cleaned = DataConfig.migrations[3].migrate(invalidCarry)
		assert.equal(invalidCarry.carryingCage.uid, "")
		assert.equal(invalidCarry.penMonsters[1].locked, "no")
		assert.equal(cleaned.carryingCage, nil)
		assert.equal(#cleaned.cageInventory, 0)
		assert.equal(cleaned.penMonsters[1].locked, nil)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(cleaned)))
	end)

	t.test("cloneProfile deep-copies cages and optional lock flags", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		profile.carryingCage = { uid = "c", eggId = 2, acquiredAt = 5, sourceFloor = 4 }
		profile.cageInventory = {
			{ uid = "s", eggId = 3, acquiredAt = 6, locked = true },
		}
		profile.penMonsters = {
			{ uid = "m", monsterId = 1, gradeId = 2, locked = true },
		}
		profile.monsterInventory = {
			{ uid = "i", monsterId = 1, gradeId = 1, locked = false },
		}
		profile.weapons = {
			{ uid = "w", templateId = 1, weaponType = "Staff", gradeId = 2, locked = true },
		}
		profile.armors = {
			{ uid = "a", templateId = 2, slot = "Head", setId = 1, gradeId = 3, locked = false },
		}
		profile.accessories = {
			{
				uid = "acc",
				templateId = 3,
				slot = "Ring",
				gradeId = 1,
				damage = 1,
				hp = 2,
				criRate = 0.1,
				locked = true,
			},
		}
		assert.truthy(DataConfig.check(profile))

		local clone = IdleSessionDomain.cloneProfile(profile)
		assert.truthy(clone.carryingCage ~= profile.carryingCage)
		assert.truthy(clone.cageInventory ~= profile.cageInventory)
		assert.truthy(clone.cageInventory[1] ~= profile.cageInventory[1])
		assert.truthy(clone.penMonsters[1] ~= profile.penMonsters[1])
		assert.truthy(clone.weapons[1] ~= profile.weapons[1])
		assert.equal(clone.armors[1].locked, false)
		assert.equal(clone.monsterInventory[1].locked, false)
		assert.truthy(DataConfig.check(clone))

		clone.carryingCage.uid = "mut"
		clone.cageInventory[1].locked = false
		clone.penMonsters[1].locked = false
		clone.monsterInventory[1].locked = true
		clone.weapons[1].locked = false
		clone.armors[1].locked = true
		clone.accessories[1].locked = false
		assert.equal(profile.carryingCage.uid, "c")
		assert.equal(profile.cageInventory[1].locked, true)
		assert.equal(profile.penMonsters[1].locked, true)
		assert.equal(profile.monsterInventory[1].locked, false)
		assert.equal(profile.weapons[1].locked, true)
		assert.equal(profile.armors[1].locked, false)
		assert.equal(profile.accessories[1].locked, true)
	end)

	t.test("starts a carry, rejects a second carry, and blocks dungeon and pvp", function()
		local ok, carried, reason = CageCarryRules.startCarry(nil, "cage-1", 2, 10, 1)
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.equal(carried.uid, "cage-1")
		assert.equal(carried.eggId, 2)
		assert.equal(carried.acquiredAt, 10)
		assert.equal(carried.sourceFloor, 1)

		local topOk, topCage = CageCarryRules.startCarry(nil, "cage-15", 3, 0, 15)
		assert.truthy(topOk)
		assert.equal(topCage.sourceFloor, 15)

		local againOk, againCage, againReason = CageCarryRules.startCarry(carried, "other", 3, 11, 5)
		assert.falsy(againOk)
		assert.equal(againCage, nil)
		assert.equal(againReason, "AlreadyCarryingCage")
		assert.equal(carried.uid, "cage-1")

		local badUid = CageCarryRules.startCarry(nil, "", 1, 1, 1)
		assert.falsy(badUid)
		assert.equal(select(3, CageCarryRules.startCarry(nil, "", 1, 1, 1)), "InvalidUid")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 0, 1, 1)), "InvalidEggId")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1.5, 1, 1)), "InvalidEggId")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, 1, 0)), "InvalidSourceFloor")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, 1, 16)), "InvalidSourceFloor")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, 1, 1.5)), "InvalidSourceFloor")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, -1, 1)), "InvalidAcquiredAt")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, 0 / 0, 1)), "InvalidAcquiredAt")
		assert.equal(select(3, CageCarryRules.startCarry(nil, "u", 1, math.huge, 1)), "InvalidAcquiredAt")

		local empty = {}
		local openOk, openReason = CageCarryRules.canEnterDungeon(nil, empty, 20)
		local pvpOk, pvpReason = CageCarryRules.canEnablePvp(nil, empty, 20)
		assert.truthy(openOk)
		assert.truthy(pvpOk)
		assert.equal(openReason, nil)
		assert.equal(pvpReason, nil)
		assert.equal(CageCarryRules.getEntryBlockReason(nil, empty, 20), nil)

		local carryBlock = CageCarryRules.getEntryBlockReason(carried, empty, 20)
		assert.equal(carryBlock, "CarryingCage")
		local dungeonBlocked, dungeonReason = CageCarryRules.canEnterDungeon(carried, empty, 20)
		local pvpBlocked, pvpBlockReason = CageCarryRules.canEnablePvp(carried, empty, 20)
		assert.falsy(dungeonBlocked)
		assert.falsy(pvpBlocked)
		assert.equal(dungeonReason, "CarryingCage")
		assert.equal(pvpBlockReason, "CarryingCage")

		local fullInventory = { { uid = "a", eggId = 1, acquiredAt = 1 }, { uid = "b", eggId = 1, acquiredAt = 1 } }
		assert.truthy(CageCarryRules.isCageInventoryFull(fullInventory, 2))
		assert.falsy(CageCarryRules.isCageInventoryFull(fullInventory, 3))
		assert.equal(CageCarryRules.getEntryBlockReason(nil, fullInventory, 2), "CageInventoryFull")
		assert.equal(CageCarryRules.getEntryBlockReason(carried, fullInventory, 2), "CarryingCage")
		local fullDungeon, fullReason = CageCarryRules.canEnterDungeon(nil, fullInventory, 2)
		local fullPvp, fullPvpReason = CageCarryRules.canEnablePvp(nil, fullInventory, 2)
		assert.falsy(fullDungeon)
		assert.falsy(fullPvp)
		assert.equal(fullReason, "CageInventoryFull")
		assert.equal(fullPvpReason, "CageInventoryFull")
	end)

	t.test("stores a carried cage to free entry and takes one exact cage, including a locked cage", function()
		local _, carried = CageCarryRules.startCarry(nil, "cage-1", 4, 8, 3)
		local storedOk, inventory, storeReason = CageCarryRules.storeCarriedCage(carried, {}, 20)
		assert.truthy(storedOk)
		assert.equal(storeReason, nil)
		assert.equal(#inventory, 1)
		assert.equal(inventory[1].uid, "cage-1")
		assert.equal(inventory[1].eggId, 4)
		assert.equal(inventory[1].acquiredAt, 8)
		assert.equal(inventory[1].locked, nil)
		assert.equal(inventory[1].sourceFloor, nil)
		assert.equal(carried.sourceFloor, 3)
		assert.equal(CageCarryRules.getEntryBlockReason(nil, inventory, 20), nil)
		local freed, freedReason = CageCarryRules.canEnterDungeon(nil, inventory, 20)
		assert.truthy(freed)
		assert.equal(freedReason, nil)

		local missingOk, _, missingReason = CageCarryRules.storeCarriedCage(nil, inventory, 20)
		assert.falsy(missingOk)
		assert.equal(missingReason, "NoCarriedCage")
		assert.equal(#inventory, 1)

		local fullOk, fullInventory, fullReason = CageCarryRules.storeCarriedCage(carried, inventory, 1)
		assert.falsy(fullOk)
		assert.equal(fullReason, "CageInventoryFull")
		assert.equal(#inventory, 1)
		assert.truthy(fullInventory ~= inventory)
		fullInventory[1].uid = "mutated"
		assert.equal(inventory[1].uid, "cage-1")

		local duplicateOk, _, duplicateReason = CageCarryRules.storeCarriedCage(carried, inventory, 5)
		assert.falsy(duplicateOk)
		assert.equal(duplicateReason, "DuplicateUid")

		local locked = { uid = "lock", eggId = 9, acquiredAt = 3, locked = true }
		local keep = { uid = "keep", eggId = 5, acquiredAt = 4, locked = false }
		local source = { locked, keep }
		local takeOk, taken, remaining, takeReason = CageCarryRules.takeStoredCage(source, "lock")
		assert.truthy(takeOk)
		assert.equal(takeReason, nil)
		assert.equal(taken.uid, "lock")
		assert.equal(taken.locked, true)
		assert.equal(#remaining, 1)
		assert.equal(remaining[1].uid, "keep")
		assert.equal(remaining[1].locked, false)
		assert.equal(#source, 2)
		assert.equal(source[1].uid, "lock")
		remaining[1].uid = "changed"
		assert.equal(source[2].uid, "keep")

		local missOk, missTaken, missRemaining, missReason = CageCarryRules.takeStoredCage(source, "missing")
		assert.falsy(missOk)
		assert.equal(missTaken, nil)
		assert.equal(missReason, "CageNotFound")
		assert.equal(#missRemaining, 2)
		assert.equal(#source, 2)
	end)

	t.test("refunds single and batch monster dismantles while protecting locked and deployed beasts", function()
		local config = monsterConfig()
		assert.equal(DismantleRules.computeMonsterRefundGold(1, 2, config), 3600)
		assert.equal(DismantleRules.computeMonsterRefundGold(2, 1, config), 180)
		assert.equal(DismantleRules.computeMonsterRefundGold(9, 1, config), 0)
		assert.equal(
			DismantleRules.computeMonsterRefundGold(1, 2, {
				monsterDismantleGoldSec = 0 / 0,
				grades = config.grades,
				monsters = config.monsters,
			}),
			0
		)
		assert.equal(
			DismantleRules.computeMonsterRefundGold(1, 1, {
				monsterDismantleGoldSec = 10,
				grades = { [1] = { penGoldMult = 1e60 } },
				monsters = { [1] = { penGoldPerSec = 1e200 } },
			}),
			BigNumberRules.MAX_CAP
		)

		local inventory = {
			monster("a", 1, 2, false),
			monster("b", 1, 1, true),
			monster("c", 1, 1, false),
			monster("d", 1, 2, false),
		}
		local deployed = { monster("d", 1, 2, false) }
		local ok, result, reason =
			DismantleRules.dismantleMonsters(inventory, deployed, { "a", "a", "b", "c", "d", "missing" }, config)
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.equal(result.goldGained, 4800)
		assert.equal(#result.dismantledUids, 2)
		assert.equal(result.dismantledUids[1], "a")
		assert.equal(result.dismantledUids[2], "c")
		assert.equal(result.skippedCount, 3)
		assert.equal(#result.remainingInventory, 2)
		assert.equal(result.remainingInventory[1].uid, "b")
		assert.equal(result.remainingInventory[1].locked, true)
		assert.equal(result.remainingInventory[2].uid, "d")
		assert.equal(#inventory, 4)
		assert.equal(inventory[1].uid, "a")
		assert.equal(deployed[1].uid, "d")
		result.remainingInventory[1].locked = false
		assert.equal(inventory[2].locked, true)
		assert.truthy(result.remainingInventory ~= inventory)

		local batchOk, batch, batchReason = DismantleRules.dismantleMonstersByMaxGrade(inventory, deployed, 1, config)
		assert.truthy(batchOk)
		assert.equal(batchReason, nil)
		assert.equal(#batch.dismantledUids, 1)
		assert.equal(batch.dismantledUids[1], "c")
		assert.equal(batch.goldGained, 1200)
		assert.equal(batch.skippedCount, 1)
		assert.equal(batch.remainingInventory[1].uid, "a")
		assert.equal(batch.remainingInventory[2].uid, "b")
		assert.equal(batch.remainingInventory[3].uid, "d")
		assert.equal(#inventory, 4)

		local wideOk, wide = DismantleRules.dismantleMonstersByMaxGrade(inventory, deployed, 2, config)
		assert.truthy(wideOk)
		assert.equal(wide.goldGained, 4800)
		assert.equal(wide.dismantledUids[1], "a")
		assert.equal(wide.dismantledUids[2], "c")
		assert.equal(wide.skippedCount, 2)
		assert.equal(wide.remainingInventory[1].uid, "b")
		assert.equal(wide.remainingInventory[2].uid, "d")

		local lockedOnly = { monster("b", 1, 1, true) }
		local noneOk, none, noneReason = DismantleRules.dismantleMonsters(lockedOnly, {}, { "b" }, config)
		assert.falsy(noneOk)
		assert.equal(noneReason, "NothingToDismantle")
		assert.equal(none.goldGained, 0)
		assert.equal(none.skippedCount, 1)
		assert.equal(#none.dismantledUids, 0)
		assert.equal(none.remainingInventory[1].locked, true)
		assert.equal(#lockedOnly, 1)

		local emptyOk, emptyResult, emptyReason = DismantleRules.dismantleMonsters(inventory, deployed, {}, config)
		assert.falsy(emptyOk)
		assert.equal(emptyReason, "NothingToDismantle")
		assert.equal(emptyResult.goldGained, 0)
		assert.equal(emptyResult.skippedCount, 0)
		assert.equal(#emptyResult.remainingInventory, 4)

		local invalidGradeOk, _, invalidGrade =
			DismantleRules.dismantleMonstersByMaxGrade(inventory, deployed, 0, config)
		assert.falsy(invalidGradeOk)
		assert.equal(invalidGrade, "InvalidMaxGrade")
		assert.equal(
			select(3, DismantleRules.dismantleMonstersByMaxGrade(inventory, deployed, 6, config)),
			"InvalidMaxGrade"
		)
		assert.equal(
			select(3, DismantleRules.dismantleMonstersByMaxGrade(inventory, deployed, 0 / 0, config)),
			"InvalidMaxGrade"
		)
		assert.equal(#inventory, 4)

		local badConfig = {
			monsterDismantleGoldSec = -1,
			grades = config.grades,
			monsters = config.monsters,
		}
		local badOk, badResult, badReason = DismantleRules.dismantleMonsters(inventory, deployed, { "a" }, badConfig)
		assert.falsy(badOk)
		assert.equal(badReason, "InvalidConfig")
		assert.equal(badResult.goldGained, 0)
		assert.equal(#badResult.dismantledUids, 0)
		assert.equal(#badResult.remainingInventory, 4)
		assert.equal(inventory[1].uid, "a")
		assert.equal(
			select(
				3,
				DismantleRules.dismantleMonsters(inventory, deployed, { "a" }, {
					monsterDismantleGoldSec = math.huge,
					grades = config.grades,
					monsters = config.monsters,
				})
			),
			"InvalidConfig"
		)
	end)

	t.test("computes crafted gear and accessory refunds without NaN or overflow", function()
		local config = equipConfig()
		local mats = {
			{ itemId = 101, count = 3 },
			{ itemId = 102, count = 1 },
		}
		local gold, refunds = DismantleRules.computeCraftedEquipRefund(999, mats, config)
		assert.equal(gold, 349)
		assert.equal(#refunds, 1)
		assert.equal(refunds[1].itemId, 101)
		assert.equal(refunds[1].count, 1)
		assert.equal(mats[1].count, 3)
		refunds[1].count = 9
		assert.equal(mats[1].count, 3)

		local negativeGold, negativeMats = DismantleRules.computeCraftedEquipRefund(999, mats, {
			goldRatio = -0.35,
			matRatio = 0.5,
			accessoryBaseGold = 10,
			grades = config.grades,
		})
		assert.equal(negativeGold, 0)
		assert.equal(#negativeMats, 0)
		local nanGold, nanMats = DismantleRules.computeCraftedEquipRefund(999, mats, {
			goldRatio = 0 / 0,
			matRatio = 0.5,
			accessoryBaseGold = 10,
			grades = config.grades,
		})
		assert.equal(nanGold, 0)
		assert.equal(#nanMats, 0)
		local hugeGold = DismantleRules.computeCraftedEquipRefund(999, mats, {
			goldRatio = math.huge,
			matRatio = 0.5,
			accessoryBaseGold = 10,
			grades = config.grades,
		})
		assert.equal(hugeGold, 0)

		local capped = DismantleRules.computeCraftedEquipRefund(1e200, {}, {
			goldRatio = 1e200,
			matRatio = 0,
			accessoryBaseGold = 0,
			grades = {},
		})
		assert.equal(capped, BigNumberRules.MAX_CAP)

		assert.equal(DismantleRules.computeAccessoryRefundGold(1, 2, config), 23)
		assert.equal(DismantleRules.computeAccessoryRefundGold(1, 0, config), 11)
		assert.equal(DismantleRules.computeAccessoryRefundGold(1, -4, config), 11)
		assert.equal(DismantleRules.computeAccessoryRefundGold(1, 0 / 0, config), 0)
		assert.equal(DismantleRules.computeAccessoryRefundGold(1, math.huge, config), 0)
		assert.equal(
			DismantleRules.computeAccessoryRefundGold(1, 2, {
				goldRatio = 0.35,
				matRatio = 0.5,
				accessoryBaseGold = 250,
				grades = { [1] = { equipStatMult = -1 } },
			}),
			0
		)
		assert.equal(
			DismantleRules.computeAccessoryRefundGold(1, 10, {
				goldRatio = 0.35,
				matRatio = 0.5,
				accessoryBaseGold = 1e200,
				grades = { [1] = { equipStatMult = 1e60 } },
			}),
			BigNumberRules.MAX_CAP
		)
		assert.equal(mats[2].count, 1)
	end)

	t.test("deployBest fills pen slots by income, then grade, then uid, and preserves locks", function()
		local config = penConfig()
		local deployed = { monster("mid", 2, 2, true) }
		local inventory = {
			monster("best", 1, 2, false),
			monster("low", 1, 1, true),
		}
		local state = penState(deployed, inventory, 1)
		local nextState = PenIdleRules.deployBest(state, config)
		assert.truthy(nextState ~= state)
		assert.truthy(nextState.eggs ~= state.eggs)
		assert.equal(nextState.gold, 50)
		assert.equal(nextState.lastGoldTickAt, 9)
		assert.equal(nextState.penLevel, 1)
		assert.equal(nextState.eggs[1].uid, "egg-1")
		assert.equal(#nextState.deployedMonsters, 2)
		assert.equal(nextState.deployedMonsters[1].uid, "best")
		assert.equal(nextState.deployedMonsters[1].locked, false)
		assert.equal(nextState.deployedMonsters[2].uid, "low")
		assert.equal(nextState.deployedMonsters[2].locked, true)
		assert.equal(#nextState.inventoryMonsters, 1)
		assert.equal(nextState.inventoryMonsters[1].uid, "mid")
		assert.equal(nextState.inventoryMonsters[1].locked, true)
		assert.equal(state.deployedMonsters[1].uid, "mid")
		assert.equal(state.inventoryMonsters[1].uid, "best")
		assert.equal(#state.deployedMonsters, 1)
		assert.equal(#state.inventoryMonsters, 2)
		nextState.deployedMonsters[2].locked = false
		nextState.eggs[1].uid = "mutated"
		nextState.gold = 0
		assert.equal(state.inventoryMonsters[2].locked, true)
		assert.equal(state.eggs[1].uid, "egg-1")
		assert.equal(state.gold, 50)

		local incomeState = penState({}, {
			monster("a", 2, 5, false),
			monster("z", 1, 1, false),
		}, 1)
		local byIncome = PenIdleRules.deployBest(incomeState, config)
		assert.equal(byIncome.deployedMonsters[1].uid, "z")

		local gradeState = penState({}, {
			monster("a", 1, 1, false),
			monster("z", 9, 5, true),
		}, 1)
		local byGrade = PenIdleRules.deployBest(gradeState, config)
		assert.equal(byGrade.deployedMonsters[1].uid, "z")
		assert.equal(byGrade.deployedMonsters[1].locked, true)

		local uidState = penState({}, {
			monster("b", 9, 1, false),
			monster("a", 1, 1, false),
		}, 1)
		local byUid = PenIdleRules.deployBest(uidState, config)
		assert.equal(byUid.deployedMonsters[1].uid, "a")
		assert.equal(byUid.deployedMonsters[2].uid, "b")

		local closed = PenIdleRules.deployBest(penState({ monster("keep", 1, 2, true) }, {}, 9), config)
		assert.equal(#closed.deployedMonsters, 0)
		assert.equal(closed.inventoryMonsters[1].uid, "keep")
		assert.equal(closed.inventoryMonsters[1].locked, true)
	end)
end
