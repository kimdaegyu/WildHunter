--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local EquipmentSessionDomain = require("../../src/ServerScriptService/Server/Domain/EquipmentSessionDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadEquipmentTables()
	return {
		weapons = readRows("WeaponItemDataSheet.txt"),
		armorParts = readRows("ArmorPartDataSheet.txt"),
		armorSets = readRows("ArmorSetDataSheet.txt"),
		accessories = readRows("AccessoryDataSheet.txt"),
		skillTree = readRows("SkillTreeDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		hunterLevels = readRows("HunterLevelDataSheet.txt"),
		items = readRows("ItemDataSheet.txt"),
	}
end

local function loadIdleTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		eggs = readRows("EggDataSheet.txt"),
		facilities = readRows("FacilityUpgradeDataSheet.txt"),
	}
end

local function freshProfile()
	return IdleSessionDomain.cloneProfile(DataConfig.default)
end

local function scriptedRng(sample: number)
	local calls = 0
	return function()
		calls += 1
		return sample
	end, function()
		return calls
	end
end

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

return function(t: any)
	local assert = t.assert
	local data = EquipmentTableLoader.build(loadEquipmentTables())
	local idleConfig = IdleSessionDomain.buildConfig(loadIdleTables())

	local function assertChecked(profile)
		local valid = DataConfig.check(profile)
		assert.truthy(valid, "DataConfig.check")
	end

	t.test("accepts the v5 default and migrates a v1 profile without dropping saved fields", function()
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.equal(DataConfig.default.settings, nil)
		assert.equal(DataConfig.default.skillPoints, 1)
		assertChecked(DataConfig.default)
		assert.equal(DataConfig.migrations[1].backwardsCompatible, false)

		local legacy = legacyV1Profile()
		local migrated = DataConfig.migrations[1].migrate(legacy)
		assert.truthy(migrated ~= legacy)
		assert.equal(legacy.schemaVersion, 1)
		assert.equal(legacy.gold, 80)
		assert.equal(migrated.schemaVersion, 2)
		assert.equal(migrated.gold, 80)
		assert.equal(migrated.gems, 2)
		assert.equal(migrated.hunterLevel, 4)
		assert.equal(migrated.hunterExp, 10)
		assert.equal(migrated.unlockedZoneId, 2)
		assert.equal(migrated.highestBossId, 3)
		assert.equal(migrated.penLevel, 2)
		assert.equal(migrated.dummyLevel, 2)
		assert.equal(migrated.lastActiveUnix, 50)
		assert.equal(migrated.weaponMastery.Greatsword, 3)
		assert.equal(migrated.weaponMastery.Staff, 1.5)
		assert.truthy(migrated.weaponMastery ~= legacy.weaponMastery)
		assert.equal(migrated.penMonsters[1].uid, "pen-1")
		assert.equal(migrated.penMonsters[1].gradeId, 2)
		assert.truthy(migrated.penMonsters ~= legacy.penMonsters)
		assert.truthy(migrated.penMonsters[1] ~= legacy.penMonsters[1])
		assert.equal(migrated.skillPoints, 0)
		assert.equal(migrated.equippedWeaponUid, nil)
		assert.equal(next(migrated.materials), nil)
		assert.equal(next(migrated.skillRanks), nil)
		assert.equal(#migrated.weapons, 0)
		assert.equal(#migrated.armors, 0)
		assert.equal(#migrated.accessories, 0)
		local upgraded = DataConfig.migrations[2].migrate(migrated)
		assert.equal(DataConfig.migrations[2].backwardsCompatible, false)
		assert.equal(upgraded.schemaVersion, 3)
		assert.equal(upgraded.settings, nil)
		assert.equal(upgraded.gold, 80)
		assert.equal(migrated.schemaVersion, 2)
		assert.truthy(upgraded ~= migrated)
		local upgradedV4 = DataConfig.migrations[3].migrate(upgraded)
		assert.equal(DataConfig.migrations[3].backwardsCompatible, false)
		assert.equal(upgraded.schemaVersion, 3)
		assert.equal(upgradedV4.schemaVersion, 4)
		assert.equal(upgradedV4.gold, 80)
		assert.equal(upgradedV4.settings, nil)
		assert.equal(upgradedV4.carryingCage, nil)
		assert.equal(#upgradedV4.cageInventory, 0)
		assert.equal(upgradedV4.penMonsters[1].uid, "pen-1")
		assert.truthy(upgradedV4 ~= upgraded)
		assert.truthy(upgradedV4.penMonsters ~= upgraded.penMonsters)
		assertChecked(DataConfig.migrations[4].migrate(upgradedV4))
		migrated.penMonsters[1].gradeId = 5
		assert.equal(legacy.penMonsters[1].gradeId, 2)

		migrated.skillPoints = 3
		migrated.materials = { ["101"] = 5 }
		migrated.skillRanks = { ["1"] = 2 }
		migrated.weapons = {
			{ uid = "w", templateId = 1001, weaponType = "Greatsword", gradeId = 4 },
		}
		migrated.armors = {
			{ uid = "a", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
		}
		migrated.accessories = {
			{ uid = "c", templateId = 3001, slot = "Ring", gradeId = 2, damage = 10, hp = 20, criRate = 0.02 },
		}
		migrated.equippedWeaponUid = "w"
		migrated.equippedArmor = { Head = "a" }
		migrated.equippedAccessories = { RingL = "c" }
		local populated = DataConfig.migrations[2].migrate(migrated)
		assert.equal(populated.schemaVersion, 3)
		assert.equal(populated.skillPoints, 3)
		assert.equal(populated.materials["101"], 5)
		assert.equal(populated.equippedWeaponUid, "w")
		assert.equal(migrated.schemaVersion, 2)
		local populatedV4 = DataConfig.migrations[3].migrate(populated)
		assert.equal(populated.schemaVersion, 3)
		assert.equal(populatedV4.schemaVersion, 4)
		assert.equal(populatedV4.skillPoints, 3)
		assert.equal(populatedV4.materials["101"], 5)
		assert.equal(populatedV4.equippedWeaponUid, "w")
		assert.equal(populatedV4.armors[1].uid, "a")
		assert.equal(populatedV4.accessories[1].criRate, 0.02)
		assertChecked(DataConfig.migrations[4].migrate(populatedV4))

		local again = DataConfig.migrations[1].migrate(migrated)
		assert.truthy(again ~= migrated)
		assert.equal(again.schemaVersion, 2)
		assert.equal(again.gold, 80)
		assert.equal(again.skillPoints, 3)
		assert.equal(again.materials["101"], 5)
		assert.equal(again.skillRanks["1"], 2)
		assert.equal(again.weapons[1].uid, "w")
		assert.equal(again.weapons[1].gradeId, 4)
		assert.equal(again.armors[1].uid, "a")
		assert.equal(again.accessories[1].criRate, 0.02)
		assert.equal(again.equippedWeaponUid, "w")
		assert.equal(again.equippedArmor.Head, "a")
		assert.equal(again.equippedAccessories.RingL, "c")
		assert.equal(again.weaponMastery.Staff, 1.5)
		assert.truthy(again.materials ~= migrated.materials)
		assert.truthy(again.weapons ~= migrated.weapons)
		assert.truthy(again.weapons[1] ~= migrated.weapons[1])
		assert.truthy(again.equippedArmor ~= migrated.equippedArmor)
		local againV3 = DataConfig.migrations[2].migrate(again)
		assert.equal(again.schemaVersion, 2)
		assert.equal(againV3.schemaVersion, 3)
		assert.equal(againV3.materials["101"], 5)
		assert.equal(againV3.skillPoints, 3)
		assert.equal(againV3.equippedWeaponUid, "w")
		local againV4 = DataConfig.migrations[3].migrate(againV3)
		assert.equal(againV3.schemaVersion, 3)
		assert.equal(againV4.schemaVersion, 4)
		assert.equal(againV4.materials["101"], 5)
		assert.equal(againV4.skillPoints, 3)
		assert.equal(againV4.equippedWeaponUid, "w")
		assertChecked(DataConfig.migrations[4].migrate(againV4))
		again.materials["101"] = 1
		assert.equal(migrated.materials["101"], 5)
		againV3.materials["101"] = 9
		assert.equal(again.materials["101"], 1)
		assert.equal(againV4.materials["101"], 5)
	end)

	t.test("rejects non-string material keys, bad counts, invalid slots, and out-of-range grades", function()
		local numericMaterials = {}
		numericMaterials[101] = 4
		local numericProfile = freshProfile()
		numericProfile.materials = numericMaterials
		assert.falsy(DataConfig.check(numericProfile))

		local zeroProfile = freshProfile()
		zeroProfile.materials = { ["101"] = 0 }
		assert.falsy(DataConfig.check(zeroProfile))

		local negativeProfile = freshProfile()
		negativeProfile.materials = { ["101"] = -2 }
		assert.falsy(DataConfig.check(negativeProfile))

		local fractionalProfile = freshProfile()
		fractionalProfile.materials = { ["101"] = 1.5 }
		assert.falsy(DataConfig.check(fractionalProfile))

		local armorSlotProfile = freshProfile()
		armorSlotProfile.equippedArmor = { Cape = "a" }
		assert.falsy(DataConfig.check(armorSlotProfile))

		local armorItemProfile = freshProfile()
		armorItemProfile.armors = {
			{ uid = "a", templateId = 2001, slot = "Cape", setId = 1, gradeId = 1 },
		}
		assert.falsy(DataConfig.check(armorItemProfile))

		local accessorySlotProfile = freshProfile()
		accessorySlotProfile.equippedAccessories = { Ring = "c" }
		assert.falsy(DataConfig.check(accessorySlotProfile))

		local accessoryItemProfile = freshProfile()
		accessoryItemProfile.accessories = {
			{ uid = "c", templateId = 3001, slot = "RingL", gradeId = 1, damage = 1, hp = 1, criRate = 0.1 },
		}
		assert.falsy(DataConfig.check(accessoryItemProfile))

		local lowGrade = freshProfile()
		lowGrade.weapons = {
			{ uid = "w", templateId = 1001, weaponType = "Greatsword", gradeId = 0 },
		}
		assert.falsy(DataConfig.check(lowGrade))

		local highGrade = freshProfile()
		highGrade.weapons = {
			{ uid = "w", templateId = 1001, weaponType = "Greatsword", gradeId = 6 },
		}
		assert.falsy(DataConfig.check(highGrade))

		local badCri = freshProfile()
		badCri.accessories = {
			{ uid = "c", templateId = 3001, slot = "Ring", gradeId = 1, damage = 1, hp = 1, criRate = 1.2 },
		}
		assert.falsy(DataConfig.check(badCri))

		local notArray = freshProfile()
		local weaponMap = {}
		weaponMap.weapon = { uid = "w", templateId = 1001, weaponType = "Greatsword", gradeId = 1 }
		notArray.weapons = weaponMap
		assert.falsy(DataConfig.check(notArray))
	end)

	t.test("cloneProfile keeps equipment, materials, and skill ranks across idle tick and dummy hits", function()
		local profile = freshProfile()
		profile.gold = 20
		profile.skillPoints = 4
		profile.lastActiveUnix = 1000
		profile.materials = { ["101"] = 6, ["102"] = 2 }
		profile.skillRanks = { ["1"] = 2 }
		profile.weapons = {
			{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 2 },
		}
		profile.armors = {
			{ uid = "a-1", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
		}
		profile.accessories = {
			{ uid = "c-1", templateId = 3001, slot = "Ring", gradeId = 1, damage = 10, hp = 20, criRate = 0.02 },
		}
		profile.equippedWeaponUid = "w-1"
		profile.equippedArmor = { Head = "a-1" }
		profile.equippedAccessories = { RingL = "c-1" }
		profile.penMonsters = {
			{ uid = "pen-1", monsterId = 1, gradeId = 1 },
		}
		assertChecked(profile)

		local ticked, earned = IdleSessionDomain.tick(profile, idleConfig, 1010)
		assert.truthy(earned > 0)
		assert.equal(ticked.skillPoints, 4)
		assert.equal(ticked.materials["101"], 6)
		assert.equal(ticked.materials["102"], 2)
		assert.equal(ticked.skillRanks["1"], 2)
		assert.equal(ticked.weapons[1].uid, "w-1")
		assert.equal(ticked.weapons[1].gradeId, 2)
		assert.equal(ticked.armors[1].uid, "a-1")
		assert.equal(ticked.accessories[1].criRate, 0.02)
		assert.equal(ticked.equippedWeaponUid, "w-1")
		assert.equal(ticked.equippedArmor.Head, "a-1")
		assert.equal(ticked.equippedAccessories.RingL, "c-1")
		assert.truthy(ticked.materials ~= profile.materials)
		assert.truthy(ticked.skillRanks ~= profile.skillRanks)
		assert.truthy(ticked.weapons ~= profile.weapons)
		assert.truthy(ticked.weapons[1] ~= profile.weapons[1])
		assert.truthy(ticked.armors[1] ~= profile.armors[1])
		assert.truthy(ticked.accessories[1] ~= profile.accessories[1])
		assert.truthy(ticked.equippedArmor ~= profile.equippedArmor)
		assert.truthy(ticked.equippedAccessories ~= profile.equippedAccessories)
		assertChecked(ticked)
		ticked.materials["101"] = 1
		ticked.weapons[1].gradeId = 5
		assert.equal(profile.materials["101"], 6)
		assert.equal(profile.weapons[1].gradeId, 2)

		local hitOk, afterHit = IdleSessionDomain.hitDummy(profile, idleConfig, "Hammer")
		assert.truthy(hitOk)
		assert.equal(afterHit.materials["102"], 2)
		assert.equal(afterHit.skillRanks["1"], 2)
		assert.equal(afterHit.skillPoints, 4)
		assert.equal(afterHit.weapons[1].uid, "w-1")
		assert.equal(afterHit.equippedWeaponUid, "w-1")
		assert.equal(afterHit.equippedArmor.Head, "a-1")
		assert.equal(afterHit.equippedAccessories.RingL, "c-1")
		assert.truthy(afterHit.weaponMastery.Hammer > 0)
		assert.equal(profile.weaponMastery.Hammer, 0)
		assert.equal(profile.materials["101"], 6)
		assertChecked(afterHit)
	end)

	t.test("accumulates string-keyed materials and grants hunter level skill points", function()
		local profile = freshProfile()
		local nan = 0 / 0
		local added = EquipmentSessionDomain.addMaterials(profile, {
			{ itemId = 101, count = 2 },
			{ itemId = 101, count = 3 },
			{ itemId = 102, count = 0 },
			{ itemId = 102, count = -4 },
			{ itemId = 103, count = nan },
			{ itemId = 104, count = math.huge },
			{ itemId = 0, count = 3 },
			{ itemId = 1.5, count = 2 },
		})
		assert.equal(added.materials["101"], 5)
		assert.equal(added.materials["102"], nil)
		assert.equal(added.materials["103"], nil)
		assert.equal(added.materials["104"], nil)
		assert.equal(profile.materials["101"], nil)
		assert.truthy(added.materials ~= profile.materials)
		assertChecked(added)

		local capped = EquipmentSessionDomain.addMaterials(added, {
			{ itemId = 101, count = 1e9 },
		})
		assert.equal(capped.materials["101"], 1e9)
		assert.equal(added.materials["101"], 5)
		assertChecked(capped)

		local leveled, levelsGained, pointsGained = EquipmentSessionDomain.grantHunterExp(profile, data, 100)
		assert.equal(data.hunterLevelsByLevel[2].skillPointsReward, 1)
		assert.equal(levelsGained, 1)
		assert.equal(pointsGained, 1)
		assert.equal(leveled.hunterLevel, 2)
		assert.equal(leveled.hunterExp, 0)
		assert.equal(leveled.skillPoints, 2)
		assert.equal(profile.hunterLevel, 1)
		assert.equal(profile.skillPoints, 1)
		assertChecked(leveled)

		local ignored, ignoredLevels, ignoredPoints = EquipmentSessionDomain.grantHunterExp(profile, data, nan)
		assert.equal(ignoredLevels, 0)
		assert.equal(ignoredPoints, 0)
		assert.equal(ignored.hunterLevel, 1)
		assert.equal(profile.hunterExp, 0)
	end)

	t.test("setHunterLevel replaces the level, clears exp, and reconciles skill points", function()
		local profile = freshProfile()
		profile.hunterExp = 40
		local raisedOk, raised = EquipmentSessionDomain.setHunterLevel(profile, data, 15)
		assert.equal(raisedOk, true)
		assert.equal(type(raised), "table")
		local raisedProfile = raised :: DataConfig.PlayerProfile
		assert.equal(raisedProfile.hunterLevel, 15)
		assert.equal(raisedProfile.hunterExp, 0)
		assert.equal(raisedProfile.skillPoints, 15)
		assert.equal(profile.hunterLevel, 1)
		assert.equal(profile.hunterExp, 40)
		assertChecked(raisedProfile)

		raisedProfile.skillRanks = { ["4"] = 2, ["13"] = 1 }
		local droppedOk, dropped = EquipmentSessionDomain.setHunterLevel(raisedProfile, data, 1)
		assert.equal(droppedOk, true)
		local droppedProfile = dropped :: DataConfig.PlayerProfile
		assert.equal(droppedProfile.hunterLevel, 1)
		assert.equal(droppedProfile.hunterExp, 0)
		assert.equal(droppedProfile.skillRanks["4"], nil)
		assert.equal(droppedProfile.skillRanks["13"], 1)
		assert.equal(droppedProfile.skillPoints, 0)
		assert.equal(raisedProfile.hunterLevel, 15)
		assertChecked(droppedProfile)

		local missingOk, missingReason = EquipmentSessionDomain.setHunterLevel(profile, data, 100)
		assert.equal(missingOk, false)
		assert.equal(missingReason, "UnknownLevel")
		assert.equal(profile.hunterLevel, 1)

		local badOk, badReason = EquipmentSessionDomain.setHunterLevel(profile, data, 1.5)
		assert.equal(badOk, false)
		assert.equal(badReason, "InvalidParam")
	end)

	t.test("crafts weapons and armor only when the wallet can pay, and rolls boss accessories", function()
		local weaponRecipe = data.weaponsById[1001].recipe
		assert.equal(weaponRecipe.craftGold, 250)
		local feet = data.armorsById[2108]
		assert.equal(feet.recipe.unlockHunterLv, 5)

		local poorLevel = freshProfile()
		poorLevel.hunterLevel = 0
		poorLevel.gold = 1000
		poorLevel.materials = { ["101"] = 8, ["102"] = 4 }
		local levelRng, levelCalls = scriptedRng(0)
		local levelOk, levelReason = EquipmentSessionDomain.craftWeapon(poorLevel, data, 1001, "w-low", levelRng)
		assert.equal(levelOk, false)
		assert.equal(levelReason, "HunterLevelTooLow")
		assert.equal(levelCalls(), 0)
		assert.equal(poorLevel.gold, 1000)
		assert.equal(poorLevel.materials["101"], 8)

		local lowArmor = freshProfile()
		lowArmor.gold = 10000
		lowArmor.materials = { ["101"] = 20, ["102"] = 10, ["105"] = 4 }
		local armorLevelRng, armorLevelCalls = scriptedRng(0)
		local armorLevelOk, armorLevelReason =
			EquipmentSessionDomain.craftArmor(lowArmor, data, 2108, "a-low", armorLevelRng)
		assert.equal(armorLevelOk, false)
		assert.equal(armorLevelReason, "HunterLevelTooLow")
		assert.equal(armorLevelCalls(), 0)
		assert.equal(lowArmor.gold, 10000)
		assert.equal(lowArmor.materials["105"], 4)

		local poorGold = freshProfile()
		poorGold.gold = weaponRecipe.craftGold - 1
		poorGold.materials = { ["101"] = 4, ["102"] = 2 }
		local goldRng, goldCalls = scriptedRng(0)
		local goldOk, goldReason = EquipmentSessionDomain.craftWeapon(poorGold, data, 1001, "w-gold", goldRng)
		assert.equal(goldOk, false)
		assert.equal(goldReason, "InsufficientGold")
		assert.equal(goldCalls(), 0)
		assert.equal(poorGold.gold, 249)
		assert.equal(poorGold.materials["101"], 4)

		local poorMats = freshProfile()
		poorMats.gold = weaponRecipe.craftGold
		poorMats.materials = { ["101"] = 3, ["102"] = 2 }
		local matRng, matCalls = scriptedRng(0)
		local matOk, matReason = EquipmentSessionDomain.craftWeapon(poorMats, data, 1001, "w-mats", matRng)
		assert.equal(matOk, false)
		assert.equal(matReason, "InsufficientMaterials")
		assert.equal(matCalls(), 0)
		assert.equal(poorMats.gold, 250)
		assert.equal(#poorMats.weapons, 1)

		local unknownOk, unknownReason = EquipmentSessionDomain.craftWeapon(poorMats, data, 9999, "w-x", scriptedRng(0))
		assert.equal(unknownOk, false)
		assert.equal(unknownReason, "UnknownRecipe")
		local uidOk, uidReason = EquipmentSessionDomain.craftWeapon(poorMats, data, 1001, "", scriptedRng(0))
		assert.equal(uidOk, false)
		assert.equal(uidReason, "InvalidUid")
		local starterOk, starterReason =
			EquipmentSessionDomain.craftWeapon(poorMats, data, 1000, "starter", scriptedRng(0))
		assert.equal(starterOk, false)
		assert.equal(starterReason, "NotCraftable")
		assert.equal(#poorMats.weapons, 1)

		local funded = freshProfile()
		funded.gold = 500
		funded.materials = { ["101"] = 8, ["102"] = 4, ["105"] = 1 }
		local commonRng = scriptedRng(0)
		local craftedOk, crafted, weapon = EquipmentSessionDomain.craftWeapon(funded, data, 1001, "w-1", commonRng)
		assert.equal(craftedOk, true)
		assert.equal(weapon.uid, "w-1")
		assert.equal(weapon.templateId, 1001)
		assert.equal(weapon.weaponType, "Greatsword")
		assert.equal(weapon.gradeId, 1)
		-- Grade 1 Greatsword at zero RNG: fixed AttackPower = 48 * 0.9 (min jitter) = 43, and no random affix.
		assert.deepEqual(weapon.affixes[1], { statKey = "AttackPower", value = 43, isFixed = true })
		assert.equal(#weapon.affixes, 1)
		assert.deepEqual(crafted.weapons[2].affixes, weapon.affixes)
		assert.equal(crafted.gold, 250)
		assert.equal(crafted.materials["101"], 4)
		assert.equal(crafted.materials["102"], 2)
		assert.equal(crafted.materials["105"], 1)
		assert.equal(#crafted.weapons, 2)
		assert.equal(crafted.weapons[1].templateId, 1000)
		assert.equal(funded.gold, 500)
		assert.equal(funded.materials["101"], 8)
		assert.equal(#funded.weapons, 1)
		assertChecked(crafted)

		local mythicRng = scriptedRng(0.999)
		local mythicOk, mythicProfile, mythicWeapon =
			EquipmentSessionDomain.craftWeapon(crafted, data, 1001, "w-5", mythicRng)
		assert.equal(mythicOk, true)
		assert.equal(mythicWeapon.gradeId, 5)
		assert.truthy(mythicWeapon.affixes[1].value > 43)
		assert.equal(mythicProfile.gold, 0)
		assert.equal(mythicProfile.materials["101"], nil)
		assert.equal(mythicProfile.materials["102"], nil)
		assert.equal(mythicProfile.materials["105"], 1)
		assert.equal(#mythicProfile.weapons, 3)
		assertChecked(mythicProfile)

		local armorFunded = freshProfile()
		local head = data.armorsById[2001]
		armorFunded.gold = head.recipe.craftGold
		armorFunded.materials = { ["101"] = 3, ["102"] = 1, ["105"] = 2 }
		local armorOk, armored, armor =
			EquipmentSessionDomain.craftArmor(armorFunded, data, 2001, "a-1", scriptedRng(0))
		assert.equal(armorOk, true)
		assert.equal(armor.slot, "Head")
		assert.equal(armor.setId, 1)
		assert.equal(armor.gradeId, 1)
		-- Head fixed MaxHP: sheet BonusHP 90 * 0.9 (min jitter) = 81, and no random affix.
		assert.deepEqual(armor.affixes[1], { statKey = "MaxHP", value = 81, isFixed = true })
		assert.equal(#armor.affixes, 1)
		assert.equal(armored.gold, 0)
		assert.equal(armored.materials["101"], nil)
		assert.equal(armored.materials["102"], nil)
		assert.equal(armored.materials["105"], 2)
		assert.equal(armorFunded.gold, head.recipe.craftGold)
		assert.equal(#armorFunded.armors, 0)
		assertChecked(armored)

		local dropRng, dropCalls = scriptedRng(0)
		local dropOk, droppedProfile, dropped =
			EquipmentSessionDomain.grantBossAccessoryDrop(freshProfile(), data, 101, "acc-1", dropRng)
		assert.equal(dropOk, true)
		assert.truthy(dropCalls() > 0)
		assert.equal(dropped.uid, "acc-1")
		assert.equal(dropped.templateId, 3001)
		assert.equal(dropped.slot, "Ring")
		assert.equal(dropped.gradeId, 1)
		-- Zero RNG: BaseAttackPower 20 * 0.9 jitter. Shop charms are not in the pool.
		assert.deepEqual(dropped.affixes, { { statKey = "AttackPower", value = 18, isFixed = true } })
		assert.equal(dropped.damage, 18)
		assert.equal(dropped.hp, 0)
		assert.equal(dropped.criRate, 0)
		assert.deepEqual(droppedProfile.accessories[1].affixes, dropped.affixes)
		assert.equal(#droppedProfile.accessories, 1)
		assertChecked(droppedProfile)

		local noneRng, noneCalls = scriptedRng(0)
		local noneOk, noneReason =
			EquipmentSessionDomain.grantBossAccessoryDrop(freshProfile(), data, 1, "acc-x", noneRng)
		assert.equal(noneOk, false)
		assert.equal(noneReason, "NoBossDropPool")
		assert.equal(noneCalls(), 0)
		local emptyUidOk, emptyUidReason =
			EquipmentSessionDomain.grantBossAccessoryDrop(freshProfile(), data, 101, "", scriptedRng(0))
		assert.equal(emptyUidOk, false)
		assert.equal(emptyUidReason, "InvalidUid")
	end)

	t.test("equips owned gear, rejects mismatches, and applies 4+4 armor set bonuses", function()
		local profile = freshProfile()
		profile.weapons = {
			{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		}
		profile.equippedWeaponUid = nil
		profile.armors = {
			{ uid = "bone-head", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
			{ uid = "bone-torso", templateId = 2002, slot = "Torso", setId = 1, gradeId = 1 },
			{ uid = "bone-shoulder", templateId = 2003, slot = "Shoulder", setId = 1, gradeId = 1 },
			{ uid = "bone-hands", templateId = 2004, slot = "Hands", setId = 1, gradeId = 1 },
			{ uid = "ash-belt", templateId = 2105, slot = "Belt", setId = 2, gradeId = 1 },
			{ uid = "ash-bracers", templateId = 2106, slot = "Bracers", setId = 2, gradeId = 1 },
			{ uid = "ash-legs", templateId = 2107, slot = "Legs", setId = 2, gradeId = 1 },
			{ uid = "ash-feet", templateId = 2108, slot = "Feet", setId = 2, gradeId = 1 },
		}
		profile.accessories = {
			{ uid = "ring-1", templateId = 3001, slot = "Ring", gradeId = 1, damage = 10, hp = 20, criRate = 0.01 },
			{ uid = "ring-2", templateId = 3002, slot = "Ring", gradeId = 1, damage = 8, hp = 12, criRate = 0.01 },
			{ uid = "ear-1", templateId = 3003, slot = "Earring", gradeId = 1, damage = 6, hp = 30, criRate = 0.01 },
			{
				uid = "charm-1",
				templateId = 3007,
				slot = "Charm",
				gradeId = 2,
				affixes = {
					{ statKey = "Focus", value = 1, isFixed = false },
					{ statKey = "DummyMasteryRate", value = 1, isFixed = false },
				},
			},
		}
		assertChecked(profile)

		local missingWeaponOk, missingWeapon = EquipmentSessionDomain.equipWeapon(profile, "missing")
		assert.equal(missingWeaponOk, false)
		assert.equal(missingWeapon, "ItemNotOwned")
		assert.equal(profile.equippedWeaponUid, nil)

		local mismatchOk, mismatchReason = EquipmentSessionDomain.equipArmor(profile, "Torso", "bone-head")
		assert.equal(mismatchOk, false)
		assert.equal(mismatchReason, "ArmorSlotMismatch")
		local missingArmorOk, missingArmor = EquipmentSessionDomain.equipArmor(profile, "Head", "missing")
		assert.equal(missingArmorOk, false)
		assert.equal(missingArmor, "ItemNotOwned")
		local badArmorSlotOk, badArmorSlot = EquipmentSessionDomain.equipArmor(profile, "Cape" :: any, nil)
		assert.equal(badArmorSlotOk, false)
		assert.equal(badArmorSlot, "InvalidSlot")

		local badAccessoryOk, badAccessory = EquipmentSessionDomain.equipAccessory(profile, "Necklace", "ring-1")
		assert.equal(badAccessoryOk, false)
		assert.equal(badAccessory, "AccessorySlotMismatch")
		local missingAccessoryOk, missingAccessory = EquipmentSessionDomain.equipAccessory(profile, "RingL", "missing")
		assert.equal(missingAccessoryOk, false)
		assert.equal(missingAccessory, "ItemNotOwned")
		local badEquipSlotOk, badEquipSlot = EquipmentSessionDomain.equipAccessory(profile, "Ring" :: any, "ring-1")
		assert.equal(badEquipSlotOk, false)
		assert.equal(badEquipSlot, "InvalidSlot")
		assert.equal(next(profile.equippedAccessories), nil)

		local leftOk, withLeft = EquipmentSessionDomain.equipAccessory(profile, "RingL", "ring-1")
		assert.equal(leftOk, true)
		assert.equal(withLeft.equippedAccessories.RingL, "ring-1")
		assertChecked(withLeft)
		local duplicateOk, duplicateReason = EquipmentSessionDomain.equipAccessory(withLeft, "RingR", "ring-1")
		assert.equal(duplicateOk, false)
		assert.equal(duplicateReason, "DuplicateAccessoryUid")
		assert.equal(withLeft.equippedAccessories.RingR, nil)
		local rightOk, withBoth = EquipmentSessionDomain.equipAccessory(withLeft, "RingR", "ring-2")
		assert.equal(rightOk, true)
		assert.equal(withBoth.equippedAccessories.RingL, "ring-1")
		assert.equal(withBoth.equippedAccessories.RingR, "ring-2")
		local clearedOk, cleared = EquipmentSessionDomain.equipAccessory(withBoth, "RingL", nil)
		assert.equal(clearedOk, true)
		assert.equal(cleared.equippedAccessories.RingL, nil)
		assert.equal(cleared.equippedAccessories.RingR, "ring-2")
		assert.equal(profile.equippedAccessories.RingL, nil)

		local legacyEarringOk, legacyEarring =
			EquipmentSessionDomain.equipAccessory(profile, "EarringL" :: any, "ear-1")
		assert.equal(legacyEarringOk, false)
		assert.equal(legacyEarring, "InvalidSlot")
		local earringOk, withEarring = EquipmentSessionDomain.equipAccessory(profile, "Earring", "ear-1")
		assert.equal(earringOk, true)
		assert.equal(withEarring.equippedAccessories.Earring, "ear-1")
		local charmInEarringOk, charmInEarring = EquipmentSessionDomain.equipAccessory(profile, "Earring", "charm-1")
		assert.equal(charmInEarringOk, false)
		assert.equal(charmInEarring, "AccessorySlotMismatch")
		local charmOk, withCharm = EquipmentSessionDomain.equipAccessory(withEarring, "Charm", "charm-1")
		assert.equal(charmOk, true)
		assert.equal(withCharm.equippedAccessories.Charm, "charm-1")
		assertChecked(withCharm)
		local charmStats = EquipmentSessionDomain.resolveCombatStats(withCharm, data, "Greatsword", 1)
		assert.equal(charmStats.totalStats.stages.Focus.totalPoints, 1)
		assert.equal(charmStats.totalStats.stages.DummyMasteryRate.totalPoints, 1)
		assert.equal(charmStats.loadout.accessories.Charm.uid, "charm-1")
		assert.equal(charmStats.loadout.accessories.Earring.uid, "ear-1")

		local current = profile
		local slots = {
			{ "Head", "bone-head" },
			{ "Torso", "bone-torso" },
			{ "Shoulder", "bone-shoulder" },
			{ "Hands", "bone-hands" },
			{ "Belt", "ash-belt" },
			{ "Bracers", "ash-bracers" },
			{ "Legs", "ash-legs" },
			{ "Feet", "ash-feet" },
		}
		for _, pair in slots do
			local equippedOk, equipped = EquipmentSessionDomain.equipArmor(current, pair[1], pair[2])
			assert.equal(equippedOk, true)
			assertChecked(equipped)
			current = equipped
		end
		local weaponOk, armed = EquipmentSessionDomain.equipWeapon(current, "w-1")
		assert.equal(weaponOk, true)
		local bareOk, bare = EquipmentSessionDomain.equipWeapon(armed, nil)
		assert.equal(bareOk, true)
		assert.equal(bare.equippedWeaponUid, nil)
		assert.equal(armed.equippedWeaponUid, "w-1")
		assert.equal(profile.equippedWeaponUid, nil)
		assert.equal(profile.equippedArmor.Head, nil)
		current = bare

		local deferred = EquipmentSessionDomain.resolveCombatStats(current, data, "Greatsword", 1)
		local resolved = EquipmentSessionDomain.resolveCombatStats(current, data, "Greatsword", 1, {
			enableSetBonuses = true,
		})
		assert.equal(resolved.totalStats.activeSets[1], 4)
		assert.equal(resolved.totalStats.activeSets[2], 4)
		assert.equal(data.armorSetsById[1].set2Value, 0.12)
		assert.equal(data.armorSetsById[1].set4Value, 0.25)
		assert.equal(data.armorSetsById[2].set2Value, 0.05)
		assert.equal(data.armorSetsById[2].set4Value, 0.25)
		local flatDamage = data.hunterLevelsByLevel[1].baseDamage
		local flatHp = data.hunterLevelsByLevel[1].baseHP
		local flatCri = 0
		for _, piece in current.armors do
			local template = data.armorTemplatesById[piece.templateId]
			local mult = data.gradeStatMultById[piece.gradeId]
			flatDamage += template.bonusDamage * mult
			flatHp += template.bonusHP * mult
			flatCri += template.bonusCriRate * mult
		end
		assert.equal(flatDamage, data.hunterLevelsByLevel[1].baseDamage)
		assert.equal(flatHp, 1174)
		assert.deepEqual(deferred.totalStats.activeSets, {})
		assert.near(deferred.totalStats.damage, flatDamage, 1e-6)
		assert.near(deferred.totalStats.criRate, 0.05 + flatCri, 1e-9)
		assert.equal(deferred.totalStats.partBreakMult, 1)
		assert.equal(deferred.totalStats.stunMult, 1)
		local damagePct = data.armorSetsById[1].set2Value + data.armorSetsById[2].set4Value
		assert.near(resolved.totalStats.damage, flatDamage * (1 + damagePct), 1e-6)
		assert.equal(resolved.totalStats.hp, 1174)
		-- 0.05 base crit + legacy template crit + the Ash Wyvern 2-piece CriRateAdd.
		assert.near(resolved.totalStats.criRate, 0.05 + flatCri + data.armorSetsById[2].set2Value, 1e-9)
		-- Cleaned armor sheets carry MaxHP only, so unaffixed parts add no Defense.
		local flatDefense = 0
		for _, piece in current.armors do
			flatDefense += data.armorTemplatesById[piece.templateId].bonusDefense * data.gradeStatMultById[piece.gradeId]
		end
		assert.equal(flatDefense, 0)
		assert.equal(resolved.totalStats.defense, 0)
		assert.near(resolved.totalStats.partBreakMult, 1 + data.armorSetsById[1].set4Value, 1e-9)
		assert.equal(resolved.totalStats.stunMult, 1)
		assert.equal(resolved.totalStats.critDamageAdd, 0)
		assert.equal(resolved.loadout.weapon, nil)

		local dangling = freshProfile()
		dangling.equippedWeaponUid = "missing-weapon"
		dangling.equippedArmor = { Head = "missing-armor" }
		local danglingStats = EquipmentSessionDomain.resolveCombatStats(dangling, data, "Greatsword", 1)
		assert.equal(danglingStats.loadout.weapon, nil)
		assert.equal(danglingStats.totalStats.damage, data.hunterLevelsByLevel[1].baseDamage)
		assert.equal(danglingStats.totalStats.hp, data.hunterLevelsByLevel[1].baseHP)

		local mastered = freshProfile()
		mastered.weaponMastery.Greatsword = 10
		local starterAttack = DataConfig.STARTER_WEAPON_BASE_ATK
		local masteryStats = EquipmentSessionDomain.resolveCombatStats(mastered, data, "Greatsword", 1)
		assert.near(masteryStats.totalStats.damage, (15 + starterAttack) * 1.1, 1e-6)
		local otherWeapon = EquipmentSessionDomain.resolveCombatStats(mastered, data, "Hammer", 1)
		assert.near(otherWeapon.totalStats.damage, 15 + starterAttack, 1e-6)

		local unknownLevel = freshProfile()
		unknownLevel.hunterLevel = 100
		local fallback = EquipmentSessionDomain.resolveCombatStats(unknownLevel, data, "Greatsword", 1)
		assert.near(
			fallback.totalStats.damage,
			data.hunterLevelsByLevel[1].baseDamage + DataConfig.STARTER_WEAPON_BASE_ATK,
			1e-6
		)
		assert.equal(fallback.totalStats.hp, data.hunterLevelsByLevel[1].baseHP)

		local snapshot = EquipmentSessionDomain.buildSnapshot(current, data, "Greatsword", 1, {
			enableSetBonuses = true,
		})
		assert.near(snapshot.totalStats.damage, resolved.totalStats.damage, 1e-9)
		assert.equal(snapshot.totalStats.activeSets[1], 4)
		assert.equal(snapshot.equippedArmor.Head, "bone-head")
		assert.equal(#snapshot.armors, 8)
		snapshot.armors[1].gradeId = 5
		snapshot.materials["101"] = 9
		assert.equal(current.armors[1].gradeId, 1)
		assert.equal(current.materials["101"], nil)
	end)

	t.test("derives skill points, auto-unlocks skills, and applies option B percents", function()
		local profile = freshProfile()
		assert.equal(profile.skillPoints, 1)
		assert.equal(data.skillNodesById[13].statType, "BaseDamagePct")
		assert.equal(data.skillNodesById[13].unlockHunterLv, 1)
		assert.equal(data.skillNodesById[2].prereqNodeId, 0)
		assert.equal(data.skillNodesById[4].unlockHunterLv, 5)
		local lowOk, lowReason = EquipmentSessionDomain.upgradeSkillNode(profile, data, 4)
		assert.equal(lowOk, false)
		assert.equal(lowReason, "HunterLevelTooLow")
		assert.equal(profile.skillRanks["4"], nil)

		local broke = freshProfile()
		broke.skillPoints = 0
		local brokeOk, brokeReason = EquipmentSessionDomain.upgradeSkillNode(broke, data, 13)
		assert.equal(brokeOk, false)
		assert.equal(brokeReason, "InsufficientSkillPoints")

		local firstOk, withFirst = EquipmentSessionDomain.upgradeSkillNode(profile, data, 13)
		assert.equal(firstOk, true)
		assert.equal(withFirst.skillPoints, 0)
		assert.equal(withFirst.skillRanks["13"], 1)
		assert.equal(profile.skillPoints, 1)
		assert.equal(profile.skillRanks["13"], nil)
		assertChecked(withFirst)

		local legacy = freshProfile()
		legacy.hunterLevel = 10
		legacy.skillPoints = 0
		legacy.skillRanks = { ["1"] = 1, ["5"] = 1, ["12"] = 3, ["13"] = 12, ["4"] = 2, ["16"] = 10 }
		local reconciled, changed = EquipmentSessionDomain.reconcileSkillState(legacy, data)
		assert.equal(changed, true)
		assert.equal(reconciled.skillRanks["1"], nil)
		assert.equal(reconciled.skillRanks["5"], nil)
		assert.equal(reconciled.skillRanks["12"], nil)
		assert.equal(reconciled.skillRanks["16"], nil)
		assert.equal(reconciled.skillRanks["13"], 8)
		assert.equal(reconciled.skillRanks["4"], 2)
		assert.equal(reconciled.skillPoints, 0)
		assert.equal(legacy.skillRanks["1"], 1)
		assert.equal(legacy.skillPoints, 0)
		assertChecked(reconciled)

		-- A missing level table must never collapse a Lv 1+ profile to 0 earned SP.
		local noLevels = table.clone(data)
		noLevels.hunterLevelsByLevel = {}
		local fresh = freshProfile()
		fresh.hunterLevel = 1
		fresh.skillPoints = 0
		fresh.skillRanks = {}
		local seeded, seededChanged = EquipmentSessionDomain.reconcileSkillState(fresh, noLevels)
		assert.equal(seededChanged, true)
		assert.equal(seeded.skillPoints, 1)
		assert.equal(fresh.skillPoints, 0)
		assertChecked(seeded)

		local resetOk, resetProfile, refunded = EquipmentSessionDomain.resetSkillTree(reconciled, data)
		assert.equal(resetOk, true)
		assert.equal(refunded, 10)
		assert.equal(next(resetProfile.skillRanks), nil)
		assert.equal(resetProfile.skillPoints, 10)
		assert.equal(reconciled.skillRanks["13"], 8)

		local tooManyOk, tooManyReason = EquipmentSessionDomain.applySkillTree(resetProfile, data, { [13] = 11 })
		assert.equal(tooManyOk, false)
		assert.equal(tooManyReason, "MaxRank")
		local shortOk, shortReason = EquipmentSessionDomain.applySkillTree(resetProfile, data, { [13] = 6, [15] = 10 })
		assert.equal(shortOk, false)
		assert.equal(shortReason, "HunterLevelTooLow")

		local partial = freshProfile()
		partial.hunterLevel = 5
		local partialOk, partialProfile = EquipmentSessionDomain.applySkillTree(partial, data, { [13] = 5 })
		assert.equal(partialOk, true)
		local partialStats = EquipmentSessionDomain.resolveCombatStats(partialProfile, data, "Greatsword", 0)
		local partialAttack = data.hunterLevelsByLevel[5].baseDamage + DataConfig.STARTER_WEAPON_BASE_ATK
		assert.near(partialStats.skillModifiers.baseDamagePct, 0.05, 1e-9)
		assert.near(partialStats.totalStats.damage, partialAttack * 1.05, 1e-6)
		assert.equal(partialStats.skillModifiers.skill1Unlocked, true)
		assert.equal(partialStats.skillModifiers.skill2Unlocked, false)
		assert.equal(partialStats.skillModifiers.magicFindBonus, 0)

		local maxed = freshProfile()
		maxed.hunterLevel = 40
		local maxOk, maxProfile = EquipmentSessionDomain.applySkillTree(maxed, data, {
			[13] = 10,
			[15] = 10,
			[14] = 10,
			[16] = 10,
		})
		assert.equal(maxOk, true)
		local maxStats = EquipmentSessionDomain.resolveCombatStats(maxProfile, data, "Greatsword", 0)
		local maxAttack = data.hunterLevelsByLevel[40].baseDamage + DataConfig.STARTER_WEAPON_BASE_ATK
		local maxHp = data.hunterLevelsByLevel[40].baseHP
		assert.near(maxStats.skillModifiers.baseDamagePct, 0.35, 1e-9)
		assert.near(maxStats.skillModifiers.baseHpPct, 0.35, 1e-9)
		assert.near(maxStats.totalStats.damage, maxAttack * 1.35, 1e-4)
		assert.equal(maxStats.totalStats.hp, math.floor(maxHp * 1.35 + 0.5))
		assert.equal(maxStats.skillModifiers.skill1Unlocked, true)
		assert.equal(maxStats.skillModifiers.skill2Unlocked, true)
		assert.equal(maxProfile.skillPoints, 0)

		local bare = EquipmentSessionDomain.resolveCombatStats(freshProfile(), data, "Greatsword", 0)
		local bareAttack = data.hunterLevelsByLevel[1].baseDamage + DataConfig.STARTER_WEAPON_BASE_ATK
		assert.near(bare.totalStats.damage, bareAttack, 1e-6)
		assert.equal(bare.skillModifiers.skill1Unlocked, false)

		legacy.skillPoints = 99
		local snapshot = EquipmentSessionDomain.buildSnapshot(legacy, data, "Greatsword", 0)
		assert.equal(snapshot.skillPoints, 0)
		assert.equal(snapshot.skillRanks["13"], 8)
		assert.equal(snapshot.skillRanks["4"], 2)
		assert.equal(legacy.skillPoints, 99)
		snapshot.skillRanks["13"] = 1
		assert.equal(legacy.skillRanks["13"], 12)
	end)

	t.test("does not mutate the input profile from any equipment operation", function()
		local profile = freshProfile()
		profile.gold = 1000
		profile.skillPoints = 2
		profile.materials = { ["101"] = 20, ["102"] = 10, ["105"] = 4 }
		profile.weapons = {
			{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		}
		profile.equippedWeaponUid = nil
		local materialsRef = profile.materials
		local weaponsRef = profile.weapons
		local ranksRef = profile.skillRanks
		local armorRef = profile.equippedArmor
		local accessoryRef = profile.equippedAccessories

		EquipmentSessionDomain.addMaterials(profile, { { itemId = 101, count = 1 } })
		EquipmentSessionDomain.grantHunterExp(profile, data, 100)
		EquipmentSessionDomain.craftWeapon(profile, data, 1001, "crafted", scriptedRng(0))
		EquipmentSessionDomain.craftWeapon(profile, data, 1001, "", scriptedRng(0))
		EquipmentSessionDomain.craftArmor(profile, data, 2001, "crafted-armor", scriptedRng(0))
		EquipmentSessionDomain.grantBossAccessoryDrop(profile, data, 101, "dropped", scriptedRng(0))
		EquipmentSessionDomain.grantBossAccessoryDrop(profile, data, 1, "none", scriptedRng(0))
		EquipmentSessionDomain.equipWeapon(profile, "w-1")
		EquipmentSessionDomain.equipWeapon(profile, "missing")
		EquipmentSessionDomain.equipArmor(profile, "Head", "missing")
		EquipmentSessionDomain.equipAccessory(profile, "RingL", "missing")
		EquipmentSessionDomain.upgradeSkillNode(profile, data, 1)
		EquipmentSessionDomain.upgradeSkillNode(profile, data, 5)
		EquipmentSessionDomain.resolveCombatStats(profile, data, "Greatsword", 1)
		EquipmentSessionDomain.buildSnapshot(profile, data, "Greatsword", 1)
		EquipmentSessionDomain.grantDroppedEquipment(profile, {
			category = "Weapon",
			templateId = 1001,
			gradeId = 1,
			weapon = {
				uid = "drop-w",
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 1,
				affixes = { { statKey = "AttackPower", value = 4, isFixed = true } },
			},
		})

		assert.equal(profile.gold, 1000)
		assert.equal(profile.skillPoints, 2)
		assert.equal(profile.hunterLevel, 1)
		assert.equal(profile.materials, materialsRef)
		assert.equal(profile.materials["101"], 20)
		assert.equal(profile.weapons, weaponsRef)
		assert.equal(#profile.weapons, 1)
		assert.equal(#profile.armors, 0)
		assert.equal(#profile.accessories, 0)
		assert.equal(profile.skillRanks, ranksRef)
		assert.equal(next(profile.skillRanks), nil)
		assert.equal(profile.equippedWeaponUid, nil)
		assert.equal(profile.equippedArmor, armorRef)
		assert.equal(profile.equippedAccessories, accessoryRef)
		assert.equal(DataConfig.default.gold, 0)
		assert.equal(DataConfig.default.skillPoints, 1)
		assert.equal(next(DataConfig.default.materials), nil)
	end)

	t.test("grants dropped gear under the inventory cap and rejects a full bag", function()
		local profile = freshProfile()
		profile.weapons = {}
		profile.equippedWeaponUid = nil
		local weaponsRef = profile.weapons
		local affix = { statKey = "AttackPower", value = 12, isFixed = true }
		local dropped = {
			category = "Weapon",
			templateId = 1001,
			gradeId = 2,
			weapon = {
				uid = "drop-w",
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 2,
				affixes = { affix },
			},
		}
		local granted, nextProfile = EquipmentSessionDomain.grantDroppedEquipment(profile, dropped :: any)
		assert.truthy(granted)
		assert.equal(#(nextProfile :: any).weapons, 1)
		assert.equal((nextProfile :: any).weapons[1].uid, "drop-w")
		assert.equal((nextProfile :: any).weapons[1].affixes[1].value, 12)
		affix.value = 99
		assert.equal((nextProfile :: any).weapons[1].affixes[1].value, 12);
		(nextProfile :: any).weapons[1].affixes[1].value = 3
		assert.equal(affix.value, 99)
		assert.equal(#profile.weapons, 0)
		assert.equal(profile.weapons, weaponsRef)

		local armorAffix = { statKey = "Defense", value = 8, isFixed = true }
		local armorOk, withArmor = EquipmentSessionDomain.grantDroppedEquipment(
			nextProfile :: any,
			{
				category = "Armor",
				templateId = 2001,
				gradeId = 1,
				armor = {
					uid = "drop-a",
					templateId = 2001,
					slot = "Head",
					setId = 1,
					gradeId = 1,
					affixes = { armorAffix },
				},
			} :: any
		)
		assert.truthy(armorOk)
		assert.equal(#(withArmor :: any).armors, 1)
		armorAffix.value = 1
		assert.equal((withArmor :: any).armors[1].affixes[1].value, 8)

		local accessoryOk, withAccessory = EquipmentSessionDomain.grantDroppedEquipment(
			withArmor :: any,
			{
				category = "Accessory",
				templateId = 3001,
				gradeId = 3,
				accessory = {
					uid = "drop-c",
					templateId = 3001,
					slot = "Charm",
					gradeId = 3,
					damage = 0,
					hp = 0,
					criRate = 0,
					affixes = { { statKey = "Focus", value = 1, isFixed = false } },
				},
			} :: any
		)
		assert.truthy(accessoryOk)
		assert.equal(#(withAccessory :: any).accessories, 1)
		assert.equal((withAccessory :: any).accessories[1].affixes[1].statKey, "Focus")
		assert.equal(#(nextProfile :: any).armors, 0)
		assert.equal(#(nextProfile :: any).accessories, 0)

		local full = freshProfile()
		full.weapons = {}
		full.equippedWeaponUid = nil
		for index = 1, 200 do
			table.insert(full.weapons, {
				uid = "fill-" .. tostring(index),
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 1,
			})
		end
		local denied, reason = EquipmentSessionDomain.grantDroppedEquipment(full, dropped :: any)
		assert.falsy(denied)
		assert.equal(reason, "EquipmentInventoryFull")
		assert.equal(#full.weapons, 200)
		assert.equal(full.weapons[1].uid, "fill-1")
		assert.equal(full.weapons[200].uid, "fill-200")

		local almost = freshProfile()
		almost.weapons = {}
		almost.equippedWeaponUid = nil
		table.insert(almost.weapons, full.weapons[1])
		table.insert(almost.armors, (withArmor :: any).armors[1])
		local oneLeft, lastProfile = EquipmentSessionDomain.grantDroppedEquipment(almost, dropped :: any, 3)
		assert.truthy(oneLeft)
		assert.equal(#(lastProfile :: any).weapons, 2)
		local blocked, blockedReason =
			EquipmentSessionDomain.grantDroppedEquipment(lastProfile :: any, dropped :: any, 3)
		assert.falsy(blocked)
		assert.equal(blockedReason, "EquipmentInventoryFull")
		assert.equal(#almost.weapons, 1)
	end)

	t.test("autoEquipBest fills every slot in one call and keeps the equipped weapon type", function()
		local data = EquipmentTableLoader.build(loadEquipmentTables())
		local profile = freshProfile()
		profile.weapons = {
			{
				uid = "gs-low",
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 1,
			},
			{
				uid = "gs-high",
				templateId = 1101,
				weaponType = "Greatsword",
				gradeId = 4,
			},
			{
				uid = "hammer-best",
				templateId = 1102,
				weaponType = "Hammer",
				gradeId = 5,
			},
		}
		profile.equippedWeaponUid = "gs-low"
		profile.armors = {
			{ uid = "head-low", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
			{ uid = "head-high", templateId = 2001, slot = "Head", setId = 1, gradeId = 5 },
			{ uid = "torso", templateId = 2002, slot = "Torso", setId = 1, gradeId = 2 },
			{ uid = "shoulder", templateId = 2003, slot = "Shoulder", setId = 1, gradeId = 2 },
			{ uid = "hands", templateId = 2004, slot = "Hands", setId = 1, gradeId = 2 },
			{ uid = "belt", templateId = 2005, slot = "Belt", setId = 1, gradeId = 2 },
			{ uid = "bracers", templateId = 2006, slot = "Bracers", setId = 1, gradeId = 2 },
			{ uid = "legs", templateId = 2007, slot = "Legs", setId = 1, gradeId = 2 },
			{ uid = "feet", templateId = 2008, slot = "Feet", setId = 1, gradeId = 2 },
		}
		profile.accessories = {
			{ uid = "ring-common", templateId = 3001, slot = "Ring", gradeId = 1, damage = 4, hp = 0, criRate = 0 },
			{ uid = "ring-epic", templateId = 3001, slot = "Ring", gradeId = 4, damage = 12, hp = 0, criRate = 0 },
			{ uid = "ring-mythic", templateId = 3001, slot = "Ring", gradeId = 5, damage = 20, hp = 0, criRate = 0 },
			{ uid = "ear-low", templateId = 3003, slot = "Earring", gradeId = 1, damage = 2, hp = 0, criRate = 0 },
			{ uid = "ear-high", templateId = 3003, slot = "Earring", gradeId = 4, damage = 8, hp = 0, criRate = 0 },
			{ uid = "neck", templateId = 3005, slot = "Necklace", gradeId = 3, damage = 6, hp = 0, criRate = 0 },
			{
				uid = "charm",
				templateId = 3007,
				slot = "Charm",
				gradeId = 4,
				affixes = {
					{ statKey = "Focus", value = 1, isFixed = false },
					{ statKey = "DummyMasteryRate", value = 1, isFixed = false },
				},
			},
		}
		profile.equippedAccessories = { RingR = "ring-mythic" }
		assertChecked(profile)

		local ok, nextOrReason, snapshot = EquipmentSessionDomain.autoEquipBest(profile, data, nil)
		assert.equal(ok, true)
		assert.truthy(type(nextOrReason) == "table")
		local nextProfile = nextOrReason :: any
		assert.equal(profile.equippedWeaponUid, "gs-low")
		assert.equal(profile.equippedArmor.Head, nil)
		assert.equal(nextProfile.equippedWeaponUid, "gs-high")
		assert.equal(nextProfile.equippedArmor.Head, "head-high")
		assert.equal(nextProfile.equippedArmor.Torso, "torso")
		assert.equal(nextProfile.equippedArmor.Shoulder, "shoulder")
		assert.equal(nextProfile.equippedArmor.Hands, "hands")
		assert.equal(nextProfile.equippedArmor.Belt, "belt")
		assert.equal(nextProfile.equippedArmor.Bracers, "bracers")
		assert.equal(nextProfile.equippedArmor.Legs, "legs")
		assert.equal(nextProfile.equippedArmor.Feet, "feet")
		assert.equal(nextProfile.equippedAccessories.Necklace, "neck")
		assert.equal(nextProfile.equippedAccessories.Earring, "ear-high")
		assert.equal(nextProfile.equippedAccessories.RingL, "ring-mythic")
		assert.equal(nextProfile.equippedAccessories.RingR, "ring-epic")
		assert.equal(nextProfile.equippedAccessories.Charm, "charm")
		assert.equal(nextProfile.equippedAccessories.RingR ~= "ring-mythic", true)
		assertChecked(nextProfile)
		assert.truthy(snapshot ~= nil)
		assert.equal(snapshot.equippedWeaponUid, "gs-high")
		assert.equal(snapshot.equippedArmor.Head, "head-high")
		assert.equal(snapshot.equippedAccessories.RingL, "ring-mythic")
		assert.deepEqual(snapshot.totalStats.activeSets, {})

		local againOk, againProfile = EquipmentSessionDomain.autoEquipBest(nextProfile, data, nil)
		assert.equal(againOk, true)
		assert.equal((againProfile :: any).equippedWeaponUid, "gs-high")
		assert.equal((againProfile :: any).equippedArmor.Head, "head-high")

		local bare = freshProfile()
		bare.weapons = profile.weapons
		bare.equippedWeaponUid = nil
		bare.armors = {}
		bare.accessories = {}
		local openOk, openProfile = EquipmentSessionDomain.autoEquipBest(bare, data, nil)
		assert.equal(openOk, true)
		assert.equal((openProfile :: any).equippedWeaponUid, "hammer-best")
	end)
end
