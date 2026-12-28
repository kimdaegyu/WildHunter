--!strict

local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local function freshProfile(): any
	return IdleSessionDomain.cloneProfile(DataConfig.default)
end

return function(t: any)
	local assert = t.assert

	local function validWith(mutate: (any) -> ()): boolean
		local profile = freshProfile()
		profile.weapons = {
			{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 1 },
		}
		mutate(profile.weapons[1])
		local valid = DataConfig.check(profile)
		return valid == true
	end

	t.test("defaults to clean schema v6 dev reset namespace and fields", function()
		assert.equal(DataConfig.SCHEMA_VERSION, 6)
		assert.equal(DataConfig.storeName, "WildHunter_Dev_v6")
		assert.equal(DataConfig.default.schemaVersion, 6)
		assert.equal(DataConfig.default.highestClearedFloor, 0)
		assert.equal(DataConfig.default.expPassTier, 0)
		assert.equal(DataConfig.default.monthlyBoostExpiresAt, 0)
		assert.deepEqual(DataConfig.default.processedReceipts, {})
		assert.equal(#DataConfig.migrations, 0)
		assert.truthy(DataConfig.check(DataConfig.default))

		local stale = freshProfile()
		stale.schemaVersion = 5
		assert.falsy(DataConfig.check(stale))
	end)

	t.test("validates BigNum hunterExp up to 1e250 and rejects non-finite or over-cap values", function()
		local highExp = freshProfile()
		highExp.hunterExp = 1e250
		assert.truthy(DataConfig.check(highExp))

		local fractional = freshProfile()
		fractional.hunterExp = 123456.75
		assert.truthy(DataConfig.check(fractional))

		local overCap = freshProfile()
		overCap.hunterExp = 1e251
		assert.falsy(DataConfig.check(overCap))

		local neg = freshProfile()
		neg.hunterExp = -1
		assert.falsy(DataConfig.check(neg))

		local nanExp = freshProfile()
		nanExp.hunterExp = 0 / 0
		assert.falsy(DataConfig.check(nanExp))
	end)

	t.test(
		"validates highestClearedFloor, expPassTier, monthlyBoostExpiresAt, processedReceipts, and itemLevel",
		function()
			local profile = freshProfile()
			profile.highestClearedFloor = 15
			profile.expPassTier = 5
			profile.monthlyBoostExpiresAt = 1800000000
			profile.processedReceipts = { ["receipt-001"] = 1799999000 }
			profile.weapons = {
				{ uid = "w-1", templateId = 1001, weaponType = "Greatsword", gradeId = 5, itemLevel = 99 },
			}
			profile.armors = {
				{ uid = "a-1", templateId = 2001, slot = "Head", setId = 1, gradeId = 3, itemLevel = 45 },
			}
			profile.accessories = {
				{ uid = "acc-1", templateId = 3001, slot = "Ring", gradeId = 4, itemLevel = 1 },
			}
			assert.truthy(DataConfig.check(profile))

			local badFloor = freshProfile()
			badFloor.highestClearedFloor = 16
			assert.falsy(DataConfig.check(badFloor))
			badFloor.highestClearedFloor = -1
			assert.falsy(DataConfig.check(badFloor))
			badFloor.highestClearedFloor = 2.5
			assert.falsy(DataConfig.check(badFloor))

			local badTier = freshProfile()
			badTier.expPassTier = 6
			assert.falsy(DataConfig.check(badTier))
			badTier.expPassTier = -1
			assert.falsy(DataConfig.check(badTier))

			local badBoost = freshProfile()
			badBoost.monthlyBoostExpiresAt = -10
			assert.falsy(DataConfig.check(badBoost))
			badBoost.monthlyBoostExpiresAt = 0 / 0
			assert.falsy(DataConfig.check(badBoost))

			local badReceipts = freshProfile()
			badReceipts.processedReceipts = { [""] = 100 }
			assert.falsy(DataConfig.check(badReceipts))
			badReceipts.processedReceipts = { ["r-1"] = -5 }
			assert.falsy(DataConfig.check(badReceipts))
			badReceipts.processedReceipts = "invalid"
			assert.falsy(DataConfig.check(badReceipts))

			assert.falsy(validWith(function(weapon)
				weapon.itemLevel = 0
			end))
			assert.falsy(validWith(function(weapon)
				weapon.itemLevel = 100
			end))
			assert.falsy(validWith(function(weapon)
				weapon.itemLevel = 12.5
			end))
		end
	)

	t.test("starts a new hunter with one skill point", function()
		assert.equal(DataConfig.default.skillPoints, 1)
		assert.equal(DataConfig.check(DataConfig.default), true)
	end)

	t.test("accepts new armor slots, Charm accessories, and rolled affixes", function()
		local profile = freshProfile()
		profile.weapons = {
			{
				uid = "w-1",
				templateId = 1001,
				weaponType = "Greatsword",
				gradeId = 5,
				itemLevel = 25,
				affixes = {
					{ statKey = "AttackPower", value = 194, isFixed = true },
					{ statKey = "CritRate", value = 0.05, isFixed = false },
					{ statKey = "Focus", value = 2, isFixed = false },
				},
			},
		}
		profile.armors = {
			{ uid = "belt-1", templateId = 2105, slot = "Belt", setId = 2, gradeId = 1, itemLevel = 12 },
			{ uid = "bracers-1", templateId = 2106, slot = "Bracers", setId = 2, gradeId = 1, itemLevel = 12 },
		}
		profile.accessories = {
			{
				uid = "charm-1",
				templateId = 3007,
				slot = "Charm",
				gradeId = 2,
				itemLevel = 10,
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

	t.test("accepts cage slotIndex 1 through 8 and nil, and rejects invalid slots", function()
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
		assert.equal(DataConfig.default.weapons[1].itemLevel, 1)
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

	t.test("tutorialCompleted stays optional on schema v6 and tracks who still needs the arena", function()
		assert.equal(DataConfig.default.schemaVersion, 6)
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
	end)
end
