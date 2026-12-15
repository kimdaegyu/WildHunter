--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local LobbyBroadcastRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyBroadcastRules")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local EquipmentSessionDomain = require("../../src/ServerScriptService/Server/Domain/EquipmentSessionDomain")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local function rows(sheet: string)
	return CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. sheet .. ".txt"))
end

local function freshProfile(): DataConfig.PlayerProfile
	local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
	profile.gold = 10
	profile.materials = { ["101"] = 2 }
	profile.weapons = {
		{ uid = "wpn-1", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		{ uid = "wpn-2", templateId = 1002, weaponType = "Hammer", gradeId = 2, locked = false },
		{ uid = "wpn-equipped", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		{ uid = "wpn-locked", templateId = 1001, weaponType = "Greatsword", gradeId = 1, locked = true },
	}
	profile.armors = {
		{ uid = "armor-1", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
		{ uid = "armor-equipped", templateId = 2002, slot = "Torso", setId = 1, gradeId = 2 },
		{ uid = "armor-locked", templateId = 2001, slot = "Head", setId = 1, gradeId = 1, locked = true },
	}
	profile.accessories = {
		{ uid = "acc-1", templateId = 3001, slot = "Ring", gradeId = 4, damage = 1, hp = 2, criRate = 0 },
		{ uid = "acc-equipped", templateId = 3001, slot = "Ring", gradeId = 4, damage = 1, hp = 2, criRate = 0 },
		{
			uid = "acc-locked",
			templateId = 3001,
			slot = "Ring",
			gradeId = 4,
			damage = 1,
			hp = 2,
			criRate = 0,
			locked = true,
		},
	}
	profile.equippedWeaponUid = "wpn-equipped"
	profile.equippedArmor = { Torso = "armor-equipped" }
	profile.equippedAccessories = { RingR = "acc-equipped" }
	return profile
end

return function(t: any)
	local assert = t.assert
	local data = EquipmentTableLoader.build({
		weapons = rows("WeaponDataSheet"),
		armorParts = rows("ArmorPartDataSheet"),
		armorSets = rows("ArmorSetDataSheet"),
		accessories = rows("AccessoryDataSheet"),
		skillTree = rows("SkillTreeDataSheet"),
		grades = rows("GradeDataSheet"),
		hunterLevels = rows("HunterLevelDataSheet"),
		items = rows("ItemDataSheet"),
	})

	t.test("uses V1 config defaults and reads valid constant overrides", function()
		local defaults = EquipmentSessionDomain.buildDismantleConfig(data)
		assert.equal(defaults.goldRatio, 0.35)
		assert.equal(defaults.matRatio, 0.50)
		assert.equal(defaults.accessoryBaseGold, 250)
		assert.equal(defaults.grades[5].equipStatMult, 4.5)
		local overrides = EquipmentSessionDomain.buildDismantleConfig(data, {
			{ Key = "EquipDismantleGoldRatio", Value = "0" },
			{ Key = "EquipDismantleMatRatio", Value = "0.75" },
			{ Key = "AccessoryDismantleBaseGold", Value = "invalid" },
		})
		assert.equal(overrides.goldRatio, 0)
		assert.equal(overrides.matRatio, 0.75)
		assert.equal(overrides.accessoryBaseGold, 250)
	end)

	t.test("sets and clears locks in all categories without mutating the profile or dropping flags", function()
		local original = freshProfile()
		assert.truthy(DataConfig.check(original))
		local profile = original
		for _, gear in
			{
				{ category = "Weapon", uid = "wpn-equipped", inventory = "weapons", index = 3 },
				{ category = "Armor", uid = "armor-equipped", inventory = "armors", index = 2 },
				{ category = "Accessory", uid = "acc-equipped", inventory = "accessories", index = 2 },
			}
		do
			local ok, locked = EquipmentSessionDomain.setGearLocked(profile, gear.category :: any, gear.uid, true)
			assert.truthy(ok)
			assert.truthy(DataConfig.check(locked))
			assert.equal((locked :: any)[gear.inventory][gear.index].locked, true)
			profile = locked :: DataConfig.PlayerProfile
		end
		assert.equal(original.weapons[3].locked, nil)
		assert.equal(original.armors[2].locked, nil)
		assert.equal(original.accessories[2].locked, nil)
		local unlockedOk, unlocked = EquipmentSessionDomain.setGearLocked(profile, "Armor", "armor-equipped", false)
		assert.truthy(unlockedOk)
		assert.truthy(DataConfig.check(unlocked))
		assert.equal(profile.armors[2].locked, true)
		local resolved =
			EquipmentSessionDomain.resolveCombatStats(unlocked :: DataConfig.PlayerProfile, data, "Greatsword", 1)
		local loadout: any = resolved.loadout
		assert.equal(loadout.weapon.locked, true)
		assert.equal(loadout.armor.Torso.locked, false)
		assert.equal(loadout.accessories.RingR.locked, true)
	end)

	t.test("refunds each weapon once, merges sorted materials, and cannot pay again on retry", function()
		local profile = freshProfile()
		local config = EquipmentSessionDomain.buildDismantleConfig(data)
		local uids = { "wpn-2", "wpn-2", "wpn-1", "", 17, "missing", "wpn-equipped", "wpn-locked" }
		local ok, updated, result = EquipmentSessionDomain.dismantleGear(profile, data, "Weapon", uids :: any, config)
		assert.truthy(ok)
		assert.truthy(DataConfig.check(updated))
		assert.deepEqual(result, {
			category = "Weapon",
			dismantledUids = { "wpn-2", "wpn-1" },
			goldGained = 174,
			materialRefunds = { { itemId = 101, count = 4 }, { itemId = 102, count = 2 } },
			skippedCount = 5,
		})
		local updatedProfile = updated :: DataConfig.PlayerProfile
		assert.equal(updatedProfile.gold, 184)
		assert.deepEqual(updatedProfile.materials, { ["101"] = 6, ["102"] = 2 })
		assert.equal(updatedProfile.equippedWeaponUid, "wpn-equipped")
		assert.equal(updatedProfile.weapons[2].locked, true)
		assert.equal(profile.gold, 10)
		assert.equal(profile.materials["101"], 2)
		assert.equal(#profile.weapons, 4)
		assert.equal(#uids, 8)
		local retryOk, reason, retry =
			EquipmentSessionDomain.dismantleGear(updatedProfile, data, "Weapon", { "wpn-2" }, config)
		assert.falsy(retryOk)
		assert.equal(reason, "NothingToDismantle")
		assert.equal((retry :: any).goldGained, 0)
	end)

	t.test("skips an ambiguous UID already present more than once in an inventory", function()
		local profile = freshProfile()
		local duplicate = table.clone(profile.weapons[1])
		duplicate.locked = true
		table.insert(profile.weapons, duplicate)
		assert.truthy(DataConfig.check(profile))
		local config = EquipmentSessionDomain.buildDismantleConfig(data)
		local ok, reason, result =
			EquipmentSessionDomain.dismantleGear(profile, data, "Weapon", { duplicate.uid, duplicate.uid }, config)
		assert.falsy(ok)
		assert.equal(reason, "NothingToDismantle")
		assert.equal((result :: any).skippedCount, 1)
		assert.equal((result :: any).goldGained, 0)
		assert.equal(#profile.weapons, 5)
	end)

	t.test("protects equipped and locked gear in every category for both direct and grade-batch requests", function()
		local profile = freshProfile()
		local config = EquipmentSessionDomain.buildDismantleConfig(data)
		for _, gear in
			{
				{ category = "Weapon", prefix = "wpn" },
				{ category = "Armor", prefix = "armor" },
				{ category = "Accessory", prefix = "acc" },
			}
		do
			local category = gear.category :: EquipmentSessionDomain.GearCategory
			local ok, reason, direct = EquipmentSessionDomain.dismantleGear(
				profile,
				data,
				category,
				{ gear.prefix .. "-equipped", gear.prefix .. "-locked" },
				config
			)
			assert.falsy(ok)
			assert.equal(reason, "NothingToDismantle")
			assert.equal((direct :: any).skippedCount, 2)
			local batchOk, nextProfile, batch =
				EquipmentSessionDomain.dismantleGearByMaxGrade(profile, data, category, 5, config)
			assert.truthy(batchOk)
			assert.truthy(DataConfig.check(nextProfile))
			assert.equal((batch :: any).skippedCount, 2)
			local againOk, againReason, again = EquipmentSessionDomain.dismantleGearByMaxGrade(
				nextProfile :: DataConfig.PlayerProfile,
				data,
				category,
				5,
				config
			)
			assert.falsy(againOk)
			assert.equal(againReason, "NothingToDismantle")
			assert.equal((again :: any).skippedCount, 2)
		end
		local ok, updated, result = EquipmentSessionDomain.dismantleGearByMaxGrade(profile, data, "Weapon", 1, config)
		assert.truthy(ok)
		assert.truthy(DataConfig.check(updated))
		assert.deepEqual((result :: any).dismantledUids, { "wpn-1" })
		assert.equal((updated :: DataConfig.PlayerProfile).weapons[1].uid, "wpn-2")
	end)

	t.test("refunds armor recipes and uses the accessory's rolled grade and boss floor", function()
		local profile = freshProfile()
		local config = EquipmentSessionDomain.buildDismantleConfig(data)
		local armorOk, armored, armor =
			EquipmentSessionDomain.dismantleGear(profile, data, "Armor", { "armor-1" }, config)
		assert.truthy(armorOk)
		assert.truthy(DataConfig.check(armored))
		assert.equal((armor :: any).goldGained, 77)
		assert.deepEqual((armor :: any).materialRefunds, { { itemId = 101, count = 1 } })
		local ok, updated, result = EquipmentSessionDomain.dismantleGear(
			profile,
			data,
			"Accessory",
			{ "acc-1" },
			config,
			{ [101] = 3 }
		)
		assert.truthy(ok)
		assert.truthy(DataConfig.check(updated))
		assert.equal((result :: any).goldGained, 2062)
		assert.deepEqual((result :: any).materialRefunds, {})
		local _, _, fallback = EquipmentSessionDomain.dismantleGear(profile, data, "Accessory", { "acc-1" }, config, {})
		assert.equal((fallback :: any).goldGained, 687)
	end)

	t.test("rejects invalid lock and grade inputs", function()
		local profile = freshProfile()
		local config = EquipmentSessionDomain.buildDismantleConfig(data)
		for _, case in
			{
				{ "Cage", "wpn-1", true, "InvalidCategory" },
				{ "Weapon", "", true, "InvalidUid" },
				{ "Weapon", 42, true, "InvalidUid" },
				{ "Weapon", "wpn-1", "true", "InvalidLocked" },
				{ "Armor", "wpn-1", true, "ItemNotOwned" },
			}
		do
			local ok, reason =
				EquipmentSessionDomain.setGearLocked(profile, case[1] :: any, case[2] :: any, case[3] :: any)
			assert.falsy(ok)
			assert.equal(reason, case[4])
		end
		for _, invalid in { 0 / 0, math.huge, 0, 6, 1.5, "4" } do
			local ok, reason =
				EquipmentSessionDomain.dismantleGearByMaxGrade(profile, data, "Weapon", invalid :: any, config)
			assert.falsy(ok)
			assert.equal(reason, "InvalidMaxGrade")
		end
		local ok, reason = EquipmentSessionDomain.dismantleGear(profile, data, "Cage" :: any, { "wpn-1" }, config)
		assert.falsy(ok)
		assert.equal(reason, "InvalidCategory")
	end)

	t.test("filters and sanitizes rare drops and keeps the original order within a grade", function()
		local rules = LobbyBroadcastRules
		assert.equal(rules.sanitizeMinGrade(nil), 4)
		assert.equal(rules.sanitizeMinGrade(0 / 0), 4)
		assert.equal(rules.sanitizeMinGrade(-math.huge), 4)
		assert.equal(rules.sanitizeMinGrade("5" :: any), 4)
		assert.equal(rules.sanitizeMinGrade(4.9), 4)
		assert.equal(rules.sanitizeMinGrade(10), 5)
		assert.equal(rules.sanitizeMinGrade(-1), 1)
		for _, grade in { 0, 1, 2, 3, 4.5, 6, 0 / 0, math.huge, "5" } do
			assert.falsy(rules.shouldBroadcast(grade :: any))
		end
		local candidates = {
			{
				playerName = " Hunter  ",
				dropKind = "Item",
				itemNameKey = " Item.Legendary ",
				gradeId = 4,
				floorNumber = 3.9,
			},
			{
				playerName = "Hunter",
				dropKind = "Accessory",
				itemNameKey = "Acc.Mythic",
				gradeId = 5,
				floorNumber = -1,
			},
			{
				playerName = "Hunter",
				dropKind = "CaptureCage",
				itemNameKey = "Egg.Legendary",
				gradeId = 4,
				floorNumber = math.huge,
			},
			{ playerName = "Hunter", dropKind = "Item", itemNameKey = "Item.Epic", gradeId = 3, floorNumber = 1 },
			{ playerName = "\t", dropKind = "Item", itemNameKey = "Item.NoPlayer", gradeId = 5, floorNumber = 1 },
			{ playerName = "Hunter", dropKind = "Item", itemNameKey = " ", gradeId = 5, floorNumber = 1 },
			{ playerName = "Hunter", dropKind = "Egg", itemNameKey = "Egg.Invalid", gradeId = 5, floorNumber = 1 },
			false,
		}
		local entries = rules.buildBroadcasts(candidates :: any)
		assert.deepEqual(entries, {
			{ playerName = "Hunter", dropKind = "Accessory", itemNameKey = "Acc.Mythic", gradeId = 5, floorNumber = 1 },
			{ playerName = "Hunter", dropKind = "Item", itemNameKey = "Item.Legendary", gradeId = 4, floorNumber = 3 },
			{
				playerName = "Hunter",
				dropKind = "CaptureCage",
				itemNameKey = "Egg.Legendary",
				gradeId = 4,
				floorNumber = 1,
			},
		})
		assert.equal(#rules.buildBroadcasts(candidates :: any, 5), 1)
		assert.equal(#rules.buildBroadcasts(candidates :: any, 3), 4)
		assert.equal(candidates[1].playerName, " Hunter  ")
		assert.equal(candidates[1].floorNumber, 3.9)
	end)

	t.test("accepts legendary weapons and mythic armor beside the other drop kinds", function()
		local entries = LobbyBroadcastRules.buildBroadcasts({
			{
				playerName = "Hunter",
				dropKind = "Weapon",
				itemNameKey = "Weapon.Legendary",
				gradeId = 4,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "Armor",
				itemNameKey = "Armor.Mythic",
				gradeId = 5,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "Accessory",
				itemNameKey = "Acc.Legendary",
				gradeId = 4,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "Weapon",
				itemNameKey = "Weapon.Rare",
				gradeId = 3,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "CaptureCage",
				itemNameKey = "Egg.Mythic",
				gradeId = 5,
				floorNumber = 8,
			},
		} :: any)
		assert.deepEqual(entries, {
			{
				playerName = "Hunter",
				dropKind = "Armor",
				itemNameKey = "Armor.Mythic",
				gradeId = 5,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "CaptureCage",
				itemNameKey = "Egg.Mythic",
				gradeId = 5,
				floorNumber = 8,
			},
			{
				playerName = "Hunter",
				dropKind = "Weapon",
				itemNameKey = "Weapon.Legendary",
				gradeId = 4,
				floorNumber = 2,
			},
			{
				playerName = "Hunter",
				dropKind = "Accessory",
				itemNameKey = "Acc.Legendary",
				gradeId = 4,
				floorNumber = 2,
			},
		})
	end)
end
