--!strict

local CraftingRules = require("../../src/ReplicatedStorage/Shared/Rules/CraftingRules")

return function(t: any)
	local assert = t.assert

	local function wallet(level: number, gold: number, materials: { [number]: number })
		return {
			hunterLevel = level,
			gold = gold,
			materials = materials,
		}
	end

	local function gradeWeights()
		return {
			{ id = 1, weight = 50 },
			{ id = 2, weight = 30 },
			{ id = 3, weight = 14 },
			{ id = 4, weight = 5 },
			{ id = 5, weight = 1 },
		}
	end

	local function weaponRecipe(weights)
		return {
			id = 1001,
			weaponType = "Greatsword",
			craftHunterLv = 5,
			craftGold = 100,
			craftMats = {
				{ itemId = 101, count = 6 },
				{ itemId = 102, count = 3 },
				{ itemId = 105, count = 1 },
			},
			craftGradeWeights = weights,
		}
	end

	local function countingRng(sample: number)
		local calls = 0
		local function rng()
			calls += 1
			return sample
		end
		return rng, function()
			return calls
		end
	end

	t.test("parses material lists and rejects invalid tokens", function()
		assert.deepEqual(CraftingRules.parseMaterialList(""), {})
		assert.deepEqual(CraftingRules.parseMaterialList("   "), {})
		assert.deepEqual(CraftingRules.parseMaterialList("101:6;102:3;105:1"), {
			{ itemId = 101, count = 6 },
			{ itemId = 102, count = 3 },
			{ itemId = 105, count = 1 },
		})
		assert.deepEqual(CraftingRules.parseMaterialList(";101:2;"), {
			{ itemId = 101, count = 2 },
		})
		assert.throws(function()
			CraftingRules.parseMaterialList("101:0")
		end, "non-positive")
		assert.throws(function()
			CraftingRules.parseMaterialList("0:2")
		end, "non-positive")
		assert.throws(function()
			CraftingRules.parseMaterialList("nope")
		end, "malformed")
		assert.throws(function()
			CraftingRules.parseMaterialList("101:-1")
		end, "malformed")
	end)

	t.test("checks hunter level, then gold, then materials", function()
		local mats = {
			{ itemId = 101, count = 6 },
			{ itemId = 102, count = 3 },
		}
		local poorLevel = wallet(1, 0, { [101] = 0 })
		local levelOk, levelReason = CraftingRules.canCraft(poorLevel, 5, 100, mats)
		assert.equal(levelOk, false)
		assert.equal(levelReason, "HunterLevelTooLow")

		local poorGold = wallet(5, 10, { [101] = 6, [102] = 3 })
		local goldOk, goldReason = CraftingRules.canCraft(poorGold, 5, 100, mats)
		assert.equal(goldOk, false)
		assert.equal(goldReason, "InsufficientGold")

		local missingOne = wallet(5, 100, { [101] = 6, [102] = 2 })
		local matOk, matReason = CraftingRules.canCraft(missingOne, 5, 100, mats)
		assert.equal(matOk, false)
		assert.equal(matReason, "InsufficientMaterials")

		local exactOk, exactReason = CraftingRules.canCraft(wallet(5, 100, { [101] = 6, [102] = 3 }), 5, 100, mats)
		assert.equal(exactOk, true)
		assert.equal(exactReason, nil)
	end)

	t.test("leaves the wallet and rng untouched when a multi-material craft fails", function()
		local state = wallet(2, 1000, { [101] = 6, [102] = 2, [105] = 1 })
		local rng, calls = countingRng(0.995)
		local ok, reason, instance = CraftingRules.craftWeapon(state, weaponRecipe(gradeWeights()), {}, "w-fail", rng)
		assert.equal(ok, false)
		assert.equal(reason, "HunterLevelTooLow")
		assert.equal(instance, nil)
		assert.equal(calls(), 0)
		assert.equal(state.gold, 1000)
		assert.equal(state.materials[101], 6)
		assert.equal(state.materials[102], 2)
		assert.equal(state.hunterLevel, 2)

		local shortMats = wallet(5, 1000, { [101] = 6, [102] = 2, [105] = 1 })
		local matRng, matCalls = countingRng(0)
		local matOk, matReason =
			CraftingRules.craftWeapon(shortMats, weaponRecipe(gradeWeights()), {}, "w-mats", matRng)
		assert.equal(matOk, false)
		assert.equal(matReason, "InsufficientMaterials")
		assert.equal(matCalls(), 0)
		assert.equal(shortMats.gold, 1000)
		assert.equal(shortMats.materials[102], 2)
		assert.equal(shortMats.materials[105], 1)

		local shortGold = wallet(5, 50, { [101] = 6, [102] = 3, [105] = 1 })
		local goldRng, goldCalls = countingRng(0)
		local goldOk, goldReason = CraftingRules.craftArmor(shortGold, {
			id = 2108,
			slot = "Feet",
			setId = 2,
			unlockHunterLv = 5,
			craftGold = 100,
			craftMats = weaponRecipe(gradeWeights()).craftMats,
			craftGradeWeights = gradeWeights(),
		}, {}, "a-gold", goldRng)
		assert.equal(goldOk, false)
		assert.equal(goldReason, "InsufficientGold")
		assert.equal(goldCalls(), 0)
		assert.equal(shortGold.gold, 50)
		assert.equal(shortGold.materials[101], 6)
	end)

	t.test("rolls a common or mythic grade and spends gold plus every material", function()
		local state = wallet(5, 1000, { [101] = 10, [102] = 5, [105] = 1 })
		local commonOk, commonWallet, commonWeapon = CraftingRules.craftWeapon(
			state,
			weaponRecipe(gradeWeights()),
			{ { id = 5, weight = 1 } },
			"w-common",
			function()
				return 0
			end
		)
		assert.equal(commonOk, true)
		assert.equal(commonWeapon.gradeId, 1)
		assert.equal(commonWeapon.uid, "w-common")
		assert.equal(commonWeapon.templateId, 1001)
		assert.equal(commonWeapon.weaponType, "Greatsword")
		assert.equal(commonWallet.gold, 900)
		assert.equal(commonWallet.materials[101], 4)
		assert.equal(commonWallet.materials[102], 2)
		assert.equal(commonWallet.materials[105], 0)
		assert.equal(state.gold, 1000)
		assert.equal(state.materials[101], 10)
		assert.truthy(commonWallet.materials ~= state.materials)

		local mythicState = wallet(5, 1000, { [101] = 10, [102] = 5, [105] = 1 })
		local mythicOk, mythicWallet, mythicWeapon = CraftingRules.craftWeapon(
			mythicState,
			weaponRecipe(gradeWeights()),
			{ { id = 1, weight = 1 } },
			"w-mythic",
			function()
				return 0.995
			end
		)
		assert.equal(mythicOk, true)
		assert.equal(mythicWeapon.gradeId, 5)
		assert.equal(mythicWallet.gold, 900)
		assert.equal(mythicState.gold, 1000)
		assert.equal(commonWallet.gold, 900)
	end)

	t.test("falls back to default grade weights when the recipe list is empty", function()
		local state = wallet(5, 1000, { [101] = 10, [102] = 5, [105] = 1 })
		local ok, _, weapon = CraftingRules.craftWeapon(
			state,
			weaponRecipe({}),
			{ { id = 5, weight = 1 } },
			"w-default",
			function()
				return 0
			end
		)
		assert.equal(ok, true)
		assert.equal(weapon.gradeId, 5)

		local armorOk, armorWallet, armor = CraftingRules.craftArmor(
			state,
			{
				id = 2001,
				slot = "Head",
				setId = 1,
				unlockHunterLv = 5,
				craftGold = 100,
				craftMats = weaponRecipe({}).craftMats,
				craftGradeWeights = {},
			},
			{ { id = 3, weight = 1 } },
			"a-default",
			function()
				return 0.2
			end
		)
		assert.equal(armorOk, true)
		assert.equal(armor.gradeId, 3)
		assert.equal(armor.slot, "Head")
		assert.equal(armor.setId, 1)
		assert.equal(armor.templateId, 2001)
		assert.equal(armor.uid, "a-default")
		assert.equal(armorWallet.gold, 900)
		assert.equal(armorWallet.hunterLevel, 5)
	end)
end
