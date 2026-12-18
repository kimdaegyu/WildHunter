--!strict

local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local function freshProfile(): any
	return IdleSessionDomain.cloneProfile(DataConfig.default)
end

local function v4Profile(): any
	local profile = freshProfile()
	profile.schemaVersion = 4
	profile.armors = {
		{ uid = "a-head", templateId = 2001, slot = "Head", setId = 1, gradeId = 1 },
		{ uid = "a-upper", templateId = 2105, slot = "UpperArm", setId = 2, gradeId = 2 },
		{ uid = "a-lower", templateId = 2106, slot = "LowerArm", setId = 2, gradeId = 3 },
	}
	profile.accessories = {
		{ uid = "ear-l", templateId = 3003, slot = "Earring", gradeId = 1, damage = 6, hp = 30, criRate = 0.01 },
		{ uid = "ear-r", templateId = 3004, slot = "Earring", gradeId = 2, damage = 0, hp = 0, criRate = 0 },
		{ uid = "ring-1", templateId = 3001, slot = "Ring", gradeId = 1, damage = 10, hp = 0, criRate = 0 },
	}
	profile.equippedArmor = { Head = "a-head", UpperArm = "a-upper", LowerArm = "a-lower" }
	profile.equippedAccessories = { RingL = "ring-1", EarringL = "ear-l", EarringR = "ear-r" }
	return profile
end

return function(t: any)
	local assert = t.assert

	local function migrateV4(profile: any): any
		return DataConfig.migrations[4].migrate(profile)
	end

	local function validWith(mutate: (any) -> ()): boolean
		local profile = freshProfile()
		profile.weapons = {
			{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		}
		mutate(profile.weapons[1])
		local valid = DataConfig.check(profile)
		return valid == true
	end

	t.test("defaults to schema v5 and registers a non-backwards-compatible v4 migration", function()
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.truthy(DataConfig.check(DataConfig.default))
		assert.equal(DataConfig.migrations[4].backwardsCompatible, false)

		local stale = freshProfile()
		stale.schemaVersion = 4
		assert.falsy(DataConfig.check(stale))
	end)

	t.test("remaps v4 armor slots and accessory equip slots without losing items", function()
		local legacy = v4Profile()
		local migrated = migrateV4(legacy)

		assert.truthy(migrated ~= legacy)
		assert.equal(legacy.schemaVersion, 4)
		assert.equal(legacy.armors[2].slot, "UpperArm")
		assert.equal(legacy.equippedArmor.UpperArm, "a-upper")
		assert.equal(migrated.schemaVersion, 5)

		assert.equal(migrated.armors[1].slot, "Head")
		assert.equal(migrated.armors[2].slot, "Belt")
		assert.equal(migrated.armors[3].slot, "Bracers")
		assert.equal(migrated.equippedArmor.Head, "a-head")
		assert.equal(migrated.equippedArmor.Belt, "a-upper")
		assert.equal(migrated.equippedArmor.Bracers, "a-lower")
		assert.equal(migrated.equippedArmor.UpperArm, nil)
		assert.equal(migrated.equippedArmor.LowerArm, nil)

		assert.equal(migrated.equippedAccessories.RingL, "ring-1")
		assert.equal(migrated.equippedAccessories.Earring, "ear-l")
		assert.equal(migrated.equippedAccessories.EarringL, nil)
		assert.equal(migrated.equippedAccessories.EarringR, nil)
		-- EarringR is only unequipped; the item itself stays owned.
		assert.equal(#migrated.accessories, 3)
		assert.equal(migrated.accessories[2].uid, "ear-r")
		assert.truthy(DataConfig.check(migrated))
	end)

	t.test("hydrates legacy accessory stats into affixes and skips all-zero accessories", function()
		local migrated = migrateV4(v4Profile())

		assert.deepEqual(migrated.accessories[1].affixes, {
			{ statKey = "AttackPower", value = 6 },
			{ statKey = "MaxHP", value = 30 },
			{ statKey = "CritRate", value = 0.01 },
		})
		assert.equal(migrated.accessories[2].affixes, nil)
		assert.deepEqual(migrated.accessories[3].affixes, { { statKey = "AttackPower", value = 10 } })
		-- Legacy mirrored fields remain for old readers.
		assert.equal(migrated.accessories[1].damage, 6)
		assert.equal(migrated.accessories[1].hp, 30)
		assert.truthy(DataConfig.check(migrated))
	end)

	t.test("starts a new hunter with one skill point", function()
		assert.equal(DataConfig.default.skillPoints, 1)
		assert.equal(DataConfig.check(DataConfig.default), true)
	end)

	t.test("migrates v1 through v5 and is idempotent on already-migrated data", function()
		local legacy: any = freshProfile()
		legacy.schemaVersion = 1
		legacy.skillPoints = nil
		legacy.materials = nil
		legacy.weapons = nil
		legacy.armors = nil
		legacy.accessories = nil
		legacy.skillRanks = nil
		legacy.equippedWeaponUid = nil
		legacy.equippedArmor = nil
		legacy.equippedAccessories = nil
		legacy.carryingCage = nil
		legacy.cageInventory = nil
		legacy.gold = 80

		local migrated = migrateV4(DataConfig.migrations[1].migrate(legacy))
		assert.equal(migrated.schemaVersion, 5)
		assert.equal(migrated.gold, 80)
		assert.truthy(DataConfig.check(migrated))

		local again = migrateV4(migrated)
		assert.equal(again.schemaVersion, 5)
		assert.equal(again.gold, 80)
		assert.truthy(DataConfig.check(again))

		local populated = migrateV4(v4Profile())
		local twice = migrateV4(populated)
		assert.deepEqual(twice.armors, populated.armors)
		assert.deepEqual(twice.accessories, populated.accessories)
		assert.deepEqual(twice.equippedArmor, populated.equippedArmor)
		assert.deepEqual(twice.equippedAccessories, populated.equippedAccessories)
		assert.truthy(DataConfig.check(twice))
	end)

	t.test("accepts new armor slots, Charm accessories, and rolled affixes", function()
		local profile = freshProfile()
		profile.weapons = {
			{
				uid = "w-1",
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 5,
				affixes = {
					{ statKey = "AttackPower", value = 194, isFixed = true },
					{ statKey = "CritRate", value = 0.05, isFixed = false },
					{ statKey = "Focus", value = 2, isFixed = false },
				},
			},
		}
		profile.armors = {
			{ uid = "belt-1", templateId = 2105, slot = "Belt", setId = 2, gradeId = 1 },
			{ uid = "bracers-1", templateId = 2106, slot = "Bracers", setId = 2, gradeId = 1 },
		}
		profile.accessories = {
			{
				uid = "charm-1",
				templateId = 3007,
				slot = "Charm",
				gradeId = 2,
				affixes = { { statKey = "DummyMasteryRate", value = 1, isFixed = false } },
			},
		}
		profile.equippedArmor = { Belt = "belt-1", Bracers = "bracers-1" }
		profile.equippedAccessories = { Charm = "charm-1" }
		assert.truthy(DataConfig.check(profile))

		profile.equippedArmor = { UpperArm = "belt-1" }
		assert.falsy(DataConfig.check(profile))
		profile.equippedArmor = {}
		profile.equippedAccessories = { EarringL = "charm-1" }
		assert.falsy(DataConfig.check(profile))
	end)

	t.test("rejects malformed affixes", function()
		assert.truthy(validWith(function(weapon)
			weapon.affixes = { { statKey = "AttackPower", value = 10, isFixed = true } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "Luck", value = 10 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "AttackPower", value = -1 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "AttackPower", value = 0 / 0 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "Focus", value = 1.5 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "CritRate", value = 1.01 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { { statKey = "AttackPower", value = 5, isFixed = "yes" } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = {}
		end))
		assert.falsy(validWith(function(weapon)
			local many = {}
			for _ = 1, 9 do
				table.insert(many, { statKey = "AttackPower", value = 1 })
			end
			weapon.affixes = many
		end))
		assert.truthy(validWith(function(weapon)
			local many = {}
			for _ = 1, 8 do
				table.insert(many, { statKey = "AttackPower", value = 1 })
			end
			weapon.affixes = many
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = { [1] = { statKey = "AttackPower", value = 1 }, [3] = { statKey = "MaxHP", value = 1 } }
		end))
		assert.falsy(validWith(function(weapon)
			weapon.affixes = "none"
		end))
	end)

	t.test("accepts cage slotIndex 1 through 8 and legacy nil, and rejects invalid slots", function()
		local function withSlot(slotIndex: any, omit: boolean?): any
			local profile = freshProfile()
			local egg: any = {
				uid = "egg-1",
				eggId = 501,
				placedAt = 10,
				hatchReadyAt = 40,
			}
			if omit ~= true then
				egg.slotIndex = slotIndex
			end
			profile.penEggs = { egg }
			return profile
		end

		assert.truthy(DataConfig.check(withSlot(nil, true)))
		assert.truthy(DataConfig.check(withSlot(nil, false)))
		for slot = 1, 8 do
			assert.truthy(DataConfig.check(withSlot(slot)), "slot " .. tostring(slot))
		end
		assert.falsy(DataConfig.check(withSlot(0)))
		assert.falsy(DataConfig.check(withSlot(9)))
		assert.falsy(DataConfig.check(withSlot(1.5)))
		assert.falsy(DataConfig.check(withSlot(0 / 0)))

		local legacy = freshProfile()
		legacy.schemaVersion = 1
		legacy.penEggs = {
			{ uid = "egg-keep", eggId = 501, placedAt = 3, hatchReadyAt = 9, slotIndex = 6 },
		}
		local migrated = DataConfig.migrations[4].migrate(DataConfig.migrations[1].migrate(legacy))
		assert.equal(migrated.penEggs[1].uid, "egg-keep")
		assert.equal(migrated.penEggs[1].slotIndex, 6)
		assert.equal(legacy.penEggs[1].slotIndex, 6)
		assert.truthy(DataConfig.check(migrated))
	end)

	t.test("equips the starter greatsword by default and only fills an empty profile", function()
		assert.equal(DataConfig.STARTER_WEAPON_UID, "starter_weapon_1000")
		assert.equal(DataConfig.STARTER_WEAPON_TEMPLATE_ID, 1000)
		assert.equal(DataConfig.STARTER_WEAPON_BASE_ATK, 18)
		assert.equal(#DataConfig.default.weapons, 1)
		assert.equal(DataConfig.default.equippedWeaponUid, DataConfig.STARTER_WEAPON_UID)
		assert.equal(DataConfig.default.weapons[1].uid, DataConfig.STARTER_WEAPON_UID)
		assert.equal(DataConfig.default.weapons[1].templateId, 1000)
		assert.equal(DataConfig.default.weapons[1].weaponType, "Greatsword")
		assert.equal(DataConfig.default.weapons[1].gradeId, 1)
		assert.equal(DataConfig.default.weapons[1].locked, false)
		assert.deepEqual(DataConfig.default.weapons[1].affixes, {
			{ statKey = "AttackPower", value = 18, isFixed = true },
		})
		assert.truthy(DataConfig.check(DataConfig.default))

		local minted = DataConfig.createStarterWeapon()
		assert.truthy(minted ~= DataConfig.default.weapons[1])
		assert.truthy(minted.affixes ~= DataConfig.default.weapons[1].affixes)
		minted.affixes[1].value = 1
		assert.equal(DataConfig.default.weapons[1].affixes[1].value, 18)

		local owned = freshProfile()
		assert.equal(DataConfig.ensureStarterWeapon(owned), owned)
		assert.equal(#owned.weapons, 1)

		local empty = freshProfile()
		empty.weapons = {}
		empty.equippedWeaponUid = nil
		local granted = DataConfig.ensureStarterWeapon(empty)
		assert.truthy(granted ~= empty)
		assert.equal(#empty.weapons, 0)
		assert.equal(empty.equippedWeaponUid, nil)
		assert.equal(granted.weapons[1].templateId, 1000)
		assert.equal(granted.weapons[1].affixes[1].value, 18)
		assert.equal(granted.equippedWeaponUid, DataConfig.STARTER_WEAPON_UID)
		assert.equal(granted.weaponMastery, empty.weaponMastery)
		assert.truthy(DataConfig.check(granted))

		local dangling = freshProfile()
		dangling.weapons = {}
		dangling.equippedWeaponUid = "kept"
		assert.equal(DataConfig.ensureStarterWeapon(dangling), dangling)
		assert.equal(#dangling.weapons, 0)
	end)

	t.test("tutorialCompleted stays optional on schema v5 and tracks who still needs the arena", function()
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.equal(DataConfig.default.tutorialCompleted, false)
		assert.equal(DataConfig.isTutorialCompleted(DataConfig.default), false)
		assert.truthy(DataConfig.check(DataConfig.default))

		local fresh = freshProfile()
		fresh.tutorialCompleted = nil
		assert.truthy(DataConfig.check(fresh))
		assert.equal(DataConfig.isTutorialCompleted(fresh), false)

		fresh.tutorialCompleted = false
		assert.truthy(DataConfig.check(fresh))
		assert.equal(DataConfig.isTutorialCompleted(fresh), false)

		fresh.tutorialCompleted = true
		assert.truthy(DataConfig.check(fresh))
		assert.equal(DataConfig.isTutorialCompleted(fresh), true)

		fresh.tutorialCompleted = nil
		fresh.highestBossId = 1
		assert.equal(DataConfig.isTutorialCompleted(fresh), true)
		fresh.highestBossId = 0
		fresh.penMonsters = { { uid = "beast", monsterId = 101, gradeId = 1 } }
		assert.equal(DataConfig.isTutorialCompleted(fresh), true)
		fresh.penMonsters = {}
		fresh.penEggs = {
			{ uid = "cage", eggId = 503, placedAt = 1, hatchReadyAt = 2 },
		}
		assert.equal(DataConfig.isTutorialCompleted(fresh), true)
		fresh.penEggs = {}
		fresh.carryingCage = { uid = "carry", eggId = 503, acquiredAt = 1, sourceFloor = 1 }
		assert.equal(DataConfig.isTutorialCompleted(fresh), true)

		for _, invalid in { 0, "yes", {} } do
			local rejected = freshProfile()
			rejected.tutorialCompleted = invalid
			assert.falsy(DataConfig.check(rejected))
		end

		local legacy = freshProfile()
		legacy.schemaVersion = 1
		legacy.tutorialCompleted = nil
		local migrated = migrateV4(DataConfig.migrations[1].migrate(legacy))
		assert.equal(migrated.schemaVersion, 5)
		assert.truthy(DataConfig.check(migrated))
	end)
end
