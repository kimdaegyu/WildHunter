--!strict

local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")

return function(t: any)
	local assert = t.assert

	local COMBAT_STAGED = {
		Focus = true,
		MoveSpeed = true,
		EvadeDistance = true,
		EnergyGain = true,
		SkillHealBonus = true,
	}

	local STAGED = {
		Focus = true,
		MoveSpeed = true,
		EvadeDistance = true,
		EnergyGain = true,
		SkillHealBonus = true,
		EnclosureGoldRate = true,
		DummyMasteryRate = true,
	}

	local CONTINUOUS = {
		AttackPower = true,
		CritRate = true,
		MaxHP = true,
		Defense = true,
	}

	local EXPECTED_IDENTITY = {
		Weapon = {
			fixed = { "AttackPower" },
			random = { "CritRate", "Focus", "EnergyGain" },
		},
		Head = {
			fixed = { "Defense" },
			random = { "CritRate", "Focus", "MaxHP" },
		},
		Shoulder = {
			fixed = { "Defense" },
			random = { "AttackPower", "Focus", "MaxHP" },
		},
		Torso = {
			fixed = { "MaxHP", "Defense" },
			random = { "SkillHealBonus" },
		},
		Bracers = {
			fixed = {},
			random = { "MaxHP", "Defense", "EvadeDistance", "EnergyGain", "DummyMasteryRate" },
		},
		Hands = {
			fixed = { "AttackPower" },
			random = { "CritRate", "Focus", "MaxHP", "Defense" },
		},
		Belt = {
			fixed = {},
			random = { "MaxHP", "Defense", "EnergyGain", "SkillHealBonus" },
		},
		Legs = {
			fixed = { "MaxHP", "Defense" },
			random = { "MoveSpeed", "EvadeDistance" },
		},
		Feet = {
			fixed = { "MoveSpeed" },
			random = { "MaxHP", "Defense", "EvadeDistance" },
		},
		Necklace = {
			fixed = {},
			random = {
				"AttackPower",
				"CritRate",
				"MaxHP",
				"EnergyGain",
				"SkillHealBonus",
				"EnclosureGoldRate",
				"DummyMasteryRate",
			},
		},
		Earring = {
			fixed = {},
			random = { "EnergyGain", "SkillHealBonus", "EnclosureGoldRate", "DummyMasteryRate" },
		},
		Ring = {
			fixed = {},
			random = { "AttackPower", "CritRate", "MoveSpeed", "EnclosureGoldRate" },
		},
		Charm = {
			fixed = {},
			random = { "Focus", "MoveSpeed", "EvadeDistance", "EnclosureGoldRate", "DummyMasteryRate" },
		},
	}

	local ROLL_SLOTS = {
		"Weapon",
		"Head",
		"Shoulder",
		"Torso",
		"Bracers",
		"Hands",
		"Belt",
		"Legs",
		"Feet",
		"Necklace",
		"Earring",
		"Ring",
		"Charm",
	}

	local STAGE_CASES = {
		{ statKey = "Focus", maxLevel = 3, effects = { 0.10, 0.20, 0.30 } },
		{ statKey = "MoveSpeed", maxLevel = 3, effects = { 0.06, 0.12, 0.18 } },
		{ statKey = "EvadeDistance", maxLevel = 3, effects = { 0.15, 0.30, 0.45 } },
		{ statKey = "EnergyGain", maxLevel = 3, effects = { 0.15, 0.30, 0.45 } },
		{ statKey = "SkillHealBonus", maxLevel = 3, effects = { 0.20, 0.40, 0.60 } },
		{ statKey = "EnclosureGoldRate", maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
		{ statKey = "DummyMasteryRate", maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
	}

	local function zeroRng(): () -> number
		return function()
			return 0
		end
	end

	local function constRng(unit: number): () -> number
		return function()
			return unit
		end
	end

	local function scripted(values: { number }): () -> number
		local cursor = 0
		return function()
			cursor += 1
			local value = values[cursor]
			if value == nil then
				return 0
			end
			return value
		end
	end

	local function cyclingRng(seed: number): () -> number
		local pattern = { 0, 0.2, 0.45, 0.7, 0.9, 0.99 }
		local cursor = 0
		return function()
			cursor += 1
			return pattern[((cursor + seed - 1) % #pattern) + 1]
		end
	end

	local function findStat(affixes, statKey: string)
		for index = 1, #affixes do
			if affixes[index].statKey == statKey then
				return affixes[index]
			end
		end
		return nil
	end

	local function isFinite(value: any): boolean
		return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
	end

	local function eligibleCount(identity, gradeId: number): number
		if gradeId ~= 1 then
			return #identity.random
		end
		local others = 0
		local combat = 0
		for index = 1, #identity.random do
			if COMBAT_STAGED[identity.random[index]] then
				combat += 1
			else
				others += 1
			end
		end
		if others > 0 then
			return others
		end
		return combat
	end

	local function allowsCommonCombat(identity): boolean
		for index = 1, #identity.random do
			if not COMBAT_STAGED[identity.random[index]] then
				return false
			end
		end
		return true
	end

	local function roll(slot: string, gradeId: number, tier: number, rng: () -> number, extra: any?)
		local input = {
			slot = slot,
			gradeId = gradeId,
			tier = tier,
		}
		if extra ~= nil then
			input.gradeStatMultById = extra.gradeStatMultById
			input.fixedBaseOverrides = extra.fixedBaseOverrides
		end
		return EquipmentAffixRules.rollAffixes(input :: any, rng)
	end

	t.test("publishes the 13 slot identities and rejects unknown slots", function()
		local statKeys = {
			"AttackPower",
			"CritRate",
			"MaxHP",
			"Defense",
			"Focus",
			"MoveSpeed",
			"EvadeDistance",
			"EnergyGain",
			"SkillHealBonus",
			"EnclosureGoldRate",
			"DummyMasteryRate",
		}
		for _, statKey in statKeys do
			assert.truthy(EquipmentAffixRules.isValidStatKey(statKey))
			assert.equal(EquipmentAffixRules.isContinuousStat(statKey), CONTINUOUS[statKey] == true)
			assert.equal(EquipmentAffixRules.isStagedStat(statKey), STAGED[statKey] == true)
		end
		assert.falsy(EquipmentAffixRules.isValidStatKey("CriRate"))
		assert.falsy(EquipmentAffixRules.isValidStatKey("attackPower"))
		assert.falsy(EquipmentAffixRules.isValidStatKey(""))
		assert.falsy((EquipmentAffixRules.isValidStatKey :: any)(5))
		assert.falsy(EquipmentAffixRules.isContinuousStat("Focus"))
		assert.falsy(EquipmentAffixRules.isStagedStat("AttackPower"))

		assert.equal(#ROLL_SLOTS, 13)
		for _, slot in ROLL_SLOTS do
			assert.deepEqual(EquipmentAffixRules.getSlotIdentity(slot), EXPECTED_IDENTITY[slot])
		end

		assert.deepEqual(EquipmentAffixRules.getSlotIdentity("RingL"), EXPECTED_IDENTITY.Ring)
		assert.deepEqual(EquipmentAffixRules.getSlotIdentity("RingR"), EXPECTED_IDENTITY.Ring)
		assert.equal(EquipmentAffixRules.getSlotIdentity("Cape"), nil)
		assert.equal(EquipmentAffixRules.getSlotIdentity(""), nil)
		assert.equal((EquipmentAffixRules.getSlotIdentity :: any)(nil), nil)

		local mutated = EquipmentAffixRules.getSlotIdentity("Weapon")
		table.insert(mutated.random, "MaxHP")
		mutated.fixed[1] = "Defense"
		assert.deepEqual(EquipmentAffixRules.getSlotIdentity("Weapon"), EXPECTED_IDENTITY.Weapon)

		assert.deepEqual(EquipmentAffixRules.getGradeProfile(1), {
			gradeId = 1,
			randomAffixCount = 1,
			combatStagedPoints = 0,
			productionStagedPoints = 1,
			continuousGradeMult = 1.0,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(2), {
			gradeId = 2,
			randomAffixCount = 1,
			combatStagedPoints = 1,
			productionStagedPoints = 1,
			continuousGradeMult = 1.35,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(3), {
			gradeId = 3,
			randomAffixCount = 2,
			combatStagedPoints = 1,
			productionStagedPoints = 1,
			continuousGradeMult = 1.85,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(4), {
			gradeId = 4,
			randomAffixCount = 3,
			combatStagedPoints = 2,
			productionStagedPoints = 2,
			continuousGradeMult = 2.75,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(5), {
			gradeId = 5,
			randomAffixCount = 4,
			combatStagedPoints = 2,
			productionStagedPoints = 2,
			continuousGradeMult = 4.5,
		})
		assert.equal(EquipmentAffixRules.getGradeProfile(0).gradeId, 1)
		assert.equal(EquipmentAffixRules.getGradeProfile(5.9).gradeId, 5)
		assert.equal(EquipmentAffixRules.getGradeProfile(9).continuousGradeMult, 4.5)
		assert.equal(EquipmentAffixRules.getGradeProfile(0 / 0).gradeId, 1)
		assert.equal(EquipmentAffixRules.getGradeProfile(math.huge).gradeId, 1)

		local profile = EquipmentAffixRules.getGradeProfile(5)
		profile.randomAffixCount = 9
		profile.continuousGradeMult = 99
		assert.equal(EquipmentAffixRules.getGradeProfile(5).randomAffixCount, 4)
		assert.equal(EquipmentAffixRules.getGradeProfile(5).continuousGradeMult, 4.5)
	end)

	t.test("keeps every roll inside its slot pool at every grade", function()
		local units = { 0, 0.17, 0.5, 0.83, 0.999 }
		for _, slot in ROLL_SLOTS do
			local identity = EXPECTED_IDENTITY[slot]
			local allowed = {}
			for index = 1, #identity.fixed do
				allowed[identity.fixed[index]] = true
			end
			for index = 1, #identity.random do
				allowed[identity.random[index]] = true
			end
			local commonCombatOk = allowsCommonCombat(identity)

			for gradeId = 1, 5 do
				local profile = EquipmentAffixRules.getGradeProfile(gradeId)
				local expectedRandom = math.min(profile.randomAffixCount, eligibleCount(identity, gradeId))
				local rngs = {
					constRng(0),
					constRng(0.5),
					constRng(0.999),
					cyclingRng(gradeId),
					cyclingRng(gradeId + 3),
				}
				for _, unit in units do
					table.insert(rngs, constRng(unit))
				end

				for _, rng in rngs do
					for _, tier in { 1, 3 } do
						local affixes = roll(slot, gradeId, tier, rng)
						local seen = {}
						local fixedCount = 0
						local randomCount = 0
						assert.truthy(#affixes <= 6)
						assert.equal(#affixes, #identity.fixed + expectedRandom)

						for entryIndex = 1, #affixes do
							local entry = affixes[entryIndex]
							assert.truthy(allowed[entry.statKey], slot .. " rolled " .. tostring(entry.statKey))
							assert.falsy(seen[entry.statKey], slot .. " duplicated " .. tostring(entry.statKey))
							seen[entry.statKey] = true
							assert.truthy(isFinite(entry.value))
							assert.truthy(entry.value > 0)

							if entry.isFixed == true then
								fixedCount += 1
							else
								randomCount += 1
								assert.equal(entry.isFixed, false)
							end

							if STAGED[entry.statKey] then
								local expectedPoints = if gradeId >= 4 then 2 else 1
								assert.equal(entry.value, expectedPoints)
							elseif entry.statKey == "CritRate" then
								assert.truthy(entry.value >= 0.01 and entry.value <= 0.25)
							else
								assert.equal(entry.value, math.floor(entry.value))
								assert.truthy(entry.value >= 1)
							end

							if gradeId == 1 and COMBAT_STAGED[entry.statKey] then
								assert.truthy(entry.isFixed == true or commonCombatOk)
							end
						end

						assert.equal(fixedCount, #identity.fixed)
						assert.equal(randomCount, expectedRandom)
						for index = 1, #identity.fixed do
							local fixed = findStat(affixes, identity.fixed[index])
							assert.truthy(fixed)
							assert.equal(fixed.isFixed, true)
							assert.equal(affixes[index].statKey, identity.fixed[index])
						end
					end
				end
			end
		end
	end)

	t.test("scales grades, tiers, and crit without pool pollution", function()
		local commonWeapon = roll("Weapon", 1, 1, zeroRng())
		assert.equal(commonWeapon[1].statKey, "AttackPower")
		assert.equal(commonWeapon[1].value, 25)
		assert.equal(commonWeapon[1].isFixed, true)
		assert.equal(commonWeapon[2].statKey, "CritRate")
		assert.near(commonWeapon[2].value, 0.02, 1e-6)
		assert.equal(findStat(commonWeapon, "Focus"), nil)
		assert.equal(findStat(commonWeapon, "EnergyGain"), nil)

		local highWeapon = roll("Weapon", 1, 1, constRng(1))
		assert.equal(highWeapon[1].value, 32)
		assert.near(highWeapon[2].value, 0.05, 1e-4)

		assert.equal(roll("Weapon", 1, 2, zeroRng())[1].value, 38)
		assert.equal(roll("Weapon", 1, 3, zeroRng())[1].value, 56)
		assert.equal(roll("Weapon", 1, 2.9, zeroRng())[1].value, 38)
		assert.near(roll("Weapon", 1, 4, zeroRng())[2].value, 0.02, 1e-6)
		assert.equal(roll("Weapon", 1, 4, zeroRng())[1].value, 84)

		local rareFocus = roll("Weapon", 2, 1, scripted({ 0, 0.5 }))
		assert.equal(rareFocus[1].value, 34)
		assert.equal(rareFocus[2].statKey, "Focus")
		assert.equal(rareFocus[2].value, 1)
		assert.equal(rareFocus[2].isFixed, false)

		local epicWeapon = roll("Weapon", 3, 1, zeroRng())
		assert.equal(epicWeapon[1].value, 46)
		assert.equal(#epicWeapon, 3)
		assert.equal(epicWeapon[2].statKey, "CritRate")
		assert.near(epicWeapon[2].value, 0.03, 1e-6)
		assert.equal(epicWeapon[3].statKey, "Focus")
		assert.equal(epicWeapon[3].value, 1)

		local legendaryWeapon = roll("Weapon", 4, 1, zeroRng())
		assert.equal(legendaryWeapon[1].value, 69)
		assert.equal(#legendaryWeapon, 4)
		assert.near(findStat(legendaryWeapon, "CritRate").value, 0.035, 1e-6)
		assert.equal(findStat(legendaryWeapon, "Focus").value, 2)
		assert.equal(findStat(legendaryWeapon, "EnergyGain").value, 2)

		local hands = {}
		local expectedHandsAttack = { 8, 11, 15, 22, 36 }
		for gradeId = 1, 5 do
			hands[gradeId] = roll("Hands", gradeId, 1, zeroRng())
			assert.equal(hands[gradeId][1].statKey, "AttackPower")
			assert.equal(hands[gradeId][1].value, expectedHandsAttack[gradeId])
			assert.equal(hands[gradeId][1].isFixed, true)
		end
		assert.equal(#hands[5], 5)
		assert.near(findStat(hands[5], "CritRate").value, 0.04, 1e-6)
		assert.equal(findStat(hands[5], "Focus").value, 2)
		assert.equal(findStat(hands[5], "MaxHP").value, 203)
		assert.equal(findStat(hands[5], "Defense").value, 54)

		local overridden = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = 2 },
		})
		assert.equal(overridden[1].value, 16)
		assert.near(findStat(overridden, "CritRate").value, 0.04, 1e-6)
		assert.equal(findStat(overridden, "MaxHP").value, 90)

		local ignored = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = 0 / 0 },
		})
		assert.equal(ignored[1].value, 36)
		local negativeMult = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = -4 },
		})
		assert.equal(negativeMult[1].value, 36)

		local weaponBase = roll("Weapon", 1, 1, zeroRng(), {
			fixedBaseOverrides = { AttackPower = 100 },
		})
		assert.equal(weaponBase[1].value, 90)
		local weaponBaseHigh = roll("Weapon", 1, 1, constRng(1), {
			fixedBaseOverrides = { AttackPower = 100 },
		})
		assert.equal(weaponBaseHigh[1].value, 110)
		local weaponBaseTier = roll("Weapon", 1, 2, zeroRng(), {
			fixedBaseOverrides = { AttackPower = 100 },
			gradeStatMultById = { [1] = 1 },
		})
		assert.equal(weaponBaseTier[1].value, 135)

		local shoulder = roll("Shoulder", 1, 1, zeroRng(), {
			fixedBaseOverrides = { AttackPower = 100 },
		})
		assert.equal(findStat(shoulder, "Defense").value, 20)
		assert.equal(findStat(shoulder, "AttackPower").value, 8)

		local headHp = roll("Head", 1, 1, scripted({ 0, 0.5, 0 }))
		assert.equal(findStat(headHp, "Defense").value, 20)
		assert.equal(findStat(headHp, "MaxHP").value, 45)
		assert.equal(findStat(headHp, "Focus"), nil)

		local earringCommon = roll("Earring", 1, 1, zeroRng())
		assert.deepEqual(earringCommon, {
			{ statKey = "EnclosureGoldRate", value = 1, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 2, 1, zeroRng()), {
			{ statKey = "EnergyGain", value = 1, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 3, 1, zeroRng()), {
			{ statKey = "EnergyGain", value = 1, isFixed = false },
			{ statKey = "SkillHealBonus", value = 1, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 4, 1, zeroRng()), {
			{ statKey = "EnergyGain", value = 2, isFixed = false },
			{ statKey = "SkillHealBonus", value = 2, isFixed = false },
			{ statKey = "EnclosureGoldRate", value = 2, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 5, 1, zeroRng()), {
			{ statKey = "EnergyGain", value = 2, isFixed = false },
			{ statKey = "SkillHealBonus", value = 2, isFixed = false },
			{ statKey = "EnclosureGoldRate", value = 2, isFixed = false },
			{ statKey = "DummyMasteryRate", value = 2, isFixed = false },
		})

		local commonBoots = roll("Feet", 1, 1, zeroRng())
		assert.equal(commonBoots[1].statKey, "MoveSpeed")
		assert.equal(commonBoots[1].value, 1)
		assert.equal(commonBoots[1].isFixed, true)
		assert.equal(commonBoots[2].statKey, "MaxHP")
		assert.equal(commonBoots[2].value, 45)
		assert.equal(findStat(commonBoots, "EvadeDistance"), nil)
		assert.equal(roll("Feet", 4, 1, zeroRng())[1].value, 2)
		assert.equal(roll("Feet", 5, 1, zeroRng())[1].value, 2)

		local torsoCommon = roll("Torso", 1, 1, zeroRng())
		assert.equal(findStat(torsoCommon, "SkillHealBonus").value, 1)
		assert.equal(findStat(torsoCommon, "MaxHP").value, 75)
		assert.equal(findStat(torsoCommon, "Defense").value, 20)

		assert.deepEqual(roll("Cape", 5, 9, zeroRng()), {})
		local ringL = roll("RingL", 3, 2, cyclingRng(1))
		local ring = roll("Ring", 3, 2, cyclingRng(1))
		assert.deepEqual(ringL, ring)
		assert.deepEqual(roll("RingR", 5, 1, zeroRng()), roll("Ring", 5, 1, zeroRng()))
	end)

	t.test("turns leftover legendary and mythic rolls into fixed-stat overflow", function()
		local torsoLegendary = roll("Torso", 4, 1, zeroRng())
		assert.equal(#torsoLegendary, 3)
		assert.equal(findStat(torsoLegendary, "MaxHP").value, 268)
		assert.equal(findStat(torsoLegendary, "Defense").value, 72)
		assert.equal(findStat(torsoLegendary, "SkillHealBonus").value, 2)
		assert.equal(findStat(torsoLegendary, "MaxHP").isFixed, true)

		local torsoMythic = roll("Torso", 5, 1, zeroRng())
		assert.equal(#torsoMythic, 3)
		assert.equal(findStat(torsoMythic, "MaxHP").value, 540)
		assert.equal(findStat(torsoMythic, "Defense").value, 117)
		assert.equal(findStat(torsoMythic, "SkillHealBonus").value, 2)

		local torsoEpic = roll("Torso", 3, 1, zeroRng())
		assert.equal(findStat(torsoEpic, "MaxHP").value, 181)
		assert.equal(findStat(torsoEpic, "Defense").value, 37)
		assert.equal(findStat(torsoEpic, "SkillHealBonus").value, 1)

		local legsLegendary = roll("Legs", 4, 1, zeroRng())
		assert.equal(#legsLegendary, 4)
		assert.equal(findStat(legsLegendary, "MaxHP").value, 268)
		assert.equal(findStat(legsLegendary, "Defense").value, 55)
		assert.equal(findStat(legsLegendary, "MoveSpeed").value, 2)
		assert.equal(findStat(legsLegendary, "EvadeDistance").value, 2)

		local legsMythic = roll("Legs", 5, 1, zeroRng())
		assert.equal(#legsMythic, 4)
		assert.equal(findStat(legsMythic, "MaxHP").value, 439)
		assert.equal(findStat(legsMythic, "Defense").value, 117)
		assert.equal(findStat(legsMythic, "MoveSpeed").value, 2)
		assert.equal(findStat(legsMythic, "EvadeDistance").value, 2)

		local weaponLegendary = roll("Weapon", 4, 1, zeroRng())
		assert.equal(findStat(weaponLegendary, "AttackPower").value, 69)
		local weaponMythic = roll("Weapon", 5, 1, zeroRng())
		assert.equal(#weaponMythic, 4)
		assert.equal(findStat(weaponMythic, "AttackPower").value, 147)
		assert.equal(findStat(weaponMythic, "Focus").value, 2)
		assert.equal(findStat(weaponMythic, "EnergyGain").value, 2)
		assert.near(findStat(weaponMythic, "CritRate").value, 0.04, 1e-6)

		local headLegendary = roll("Head", 4, 1, zeroRng())
		assert.equal(#headLegendary, 4)
		assert.equal(findStat(headLegendary, "Defense").value, 55)
		assert.equal(findStat(headLegendary, "MaxHP").value, 124)
		assert.equal(findStat(headLegendary, "Focus").value, 2)

		local headMythic = roll("Head", 5, 1, zeroRng())
		assert.equal(#headMythic, 4)
		assert.equal(findStat(headMythic, "Defense").value, 117)
		assert.equal(findStat(headMythic, "MaxHP").value, 203)
		assert.equal(findStat(headMythic, "Focus").value, 2)
		assert.near(findStat(headMythic, "CritRate").value, 0.04, 1e-6)

		local feetMythic = roll("Feet", 5, 1, zeroRng())
		assert.equal(#feetMythic, 4)
		assert.equal(findStat(feetMythic, "MoveSpeed").value, 2)
		assert.equal(findStat(feetMythic, "MaxHP").value, 203)
		assert.equal(findStat(feetMythic, "Defense").value, 54)
		assert.equal(findStat(feetMythic, "EvadeDistance").value, 2)
	end)

	t.test("clamps all seven staged stats and reports Focus gauge bonus", function()
		for _, spec in STAGE_CASES do
			local empty = EquipmentAffixRules.resolveStageSummary(spec.statKey, 0)
			assert.equal(empty.statKey, spec.statKey)
			assert.equal(empty.totalPoints, 0)
			assert.equal(empty.maxLevel, spec.maxLevel)
			assert.equal(empty.effectiveLevel, 0)
			assert.equal(empty.excessPoints, 0)
			assert.equal(empty.maxPerkActive, false)
			assert.near(empty.effectValue, 0, 1e-9)

			for level = 1, spec.maxLevel do
				local summary = EquipmentAffixRules.resolveStageSummary(spec.statKey, level)
				assert.equal(summary.totalPoints, level)
				assert.equal(summary.effectiveLevel, level)
				assert.equal(summary.excessPoints, 0)
				assert.equal(summary.maxPerkActive, level == spec.maxLevel)
				assert.near(summary.effectValue, spec.effects[level], 1e-9)
			end

			local overflow = EquipmentAffixRules.resolveStageSummary(spec.statKey, spec.maxLevel + 2)
			assert.equal(overflow.totalPoints, spec.maxLevel + 2)
			assert.equal(overflow.effectiveLevel, spec.maxLevel)
			assert.equal(overflow.excessPoints, 2)
			assert.equal(overflow.maxPerkActive, true)
			assert.near(overflow.effectValue, spec.effects[spec.maxLevel], 1e-9)

			local negative = EquipmentAffixRules.resolveStageSummary(spec.statKey, -4)
			assert.equal(negative.totalPoints, 0)
			assert.equal(negative.maxPerkActive, false)
			local invalid = EquipmentAffixRules.resolveStageSummary(spec.statKey, 0 / 0)
			assert.equal(invalid.totalPoints, 0)
			assert.near(invalid.effectValue, 0, 1e-9)
		end

		local fractional = EquipmentAffixRules.resolveStageSummary("EnclosureGoldRate", 7.9)
		assert.equal(fractional.totalPoints, 7)
		assert.equal(fractional.effectiveLevel, 5)
		assert.equal(fractional.excessPoints, 2)
		assert.equal(fractional.maxPerkActive, true)

		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(0), 0, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(1), 0.15, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(2), 0.30, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(3), 0.45, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(4), 0.45, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(-2), 0, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(0 / 0), 0, 1e-9)
	end)

	t.test("caps crit at 80% and applies defense diminishing returns", function()
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(0), 1, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(250), 0.5, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(-20), 1, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(0 / 0), 1, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(math.huge), 1, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(250, 0), 0.5, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(250, -5), 0.5, 1e-9)
		assert.near(EquipmentAffixRules.computeDefenseMultiplier(100, 100), 0.5, 1e-9)

		local empty = EquipmentAffixRules.aggregateAffixes({}, 10, 100)
		assert.equal(empty.attackPower, 10)
		assert.equal(empty.maxHP, 100)
		assert.equal(empty.defense, 0)
		assert.near(empty.critRate, 0.05, 1e-9)
		assert.near(empty.defenseDmgMult, 1, 1e-9)
		assert.equal(empty.stages.Focus.effectiveLevel, 0)
		assert.equal(empty.stages.DummyMasteryRate.maxLevel, 5)
		assert.equal(empty.stages.SkillHealBonus.maxPerkActive, false)

		local critLists = {}
		for _ = 1, 6 do
			table.insert(critLists, {
				{ statKey = "CritRate", value = 0.25 },
			})
		end
		local capped = EquipmentAffixRules.aggregateAffixes(critLists, 0, 0)
		assert.near(capped.critRate, 0.80, 1e-9)

		local custom = EquipmentAffixRules.aggregateAffixes(critLists, 0, 0, {
			baseCritRate = 0,
			critRateCap = 0.5,
		})
		assert.near(custom.critRate, 0.5, 1e-9)

		local defense = EquipmentAffixRules.aggregateAffixes({
			{
				{ statKey = "Defense", value = 250 },
				{ statKey = "AttackPower", value = 15 },
				{ statKey = "MaxHP", value = 40 },
			},
		}, 10, 100)
		assert.equal(defense.attackPower, 25)
		assert.equal(defense.maxHP, 140)
		assert.equal(defense.defense, 250)
		assert.near(defense.defenseDmgMult, 0.5, 1e-9)
		assert.near(defense.critRate, 0.05, 1e-9)

		local customK = EquipmentAffixRules.aggregateAffixes(
			{
				{ { statKey = "Defense", value = 100 } },
			},
			0,
			0,
			{
				defenseConstantK = 100,
			}
		)
		assert.near(customK.defenseDmgMult, 0.5, 1e-9)

		local hostile = EquipmentAffixRules.aggregateAffixes({
			{
				{ statKey = "AttackPower", value = 0 / 0 },
				{ statKey = "AttackPower", value = -50 },
				{ statKey = "Defense", value = -100 },
				{ statKey = "Defense", value = 0 / 0 },
				{ statKey = "CritRate", value = 5 },
				{ statKey = "MaxHP", value = math.huge },
			},
		}, 0 / 0, math.huge)
		assert.equal(hostile.attackPower, 0)
		assert.equal(hostile.maxHP, 0)
		assert.equal(hostile.defense, 0)
		assert.near(hostile.critRate, 0.80, 1e-9)
		assert.near(hostile.defenseDmgMult, 1, 1e-9)

		local stacked = EquipmentAffixRules.aggregateAffixes({
			{ { statKey = "Focus", value = 2 }, { statKey = "EnclosureGoldRate", value = 3 } },
			{ { statKey = "Focus", value = 2 }, { statKey = "EnclosureGoldRate", value = 3 } },
		}, 0, 0)
		assert.equal(stacked.stages.Focus.totalPoints, 4)
		assert.equal(stacked.stages.Focus.effectiveLevel, 3)
		assert.equal(stacked.stages.Focus.excessPoints, 1)
		assert.equal(stacked.stages.Focus.maxPerkActive, true)
		assert.near(stacked.stages.Focus.effectValue, 0.30, 1e-9)
		assert.equal(stacked.stages.EnclosureGoldRate.totalPoints, 6)
		assert.equal(stacked.stages.EnclosureGoldRate.effectiveLevel, 5)
		assert.equal(stacked.stages.EnclosureGoldRate.excessPoints, 1)
		assert.equal(stacked.stages.EnclosureGoldRate.maxPerkActive, true)
		assert.near(stacked.stages.EnclosureGoldRate.effectValue, 0.50, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(stacked.stages.Focus.effectiveLevel), 0.45, 1e-9)
	end)

	t.test("stays deterministic and does not mutate caller tables", function()
		local function rollNecklace()
			return roll("Necklace", 5, 3, cyclingRng(2))
		end
		assert.deepEqual(rollNecklace(), rollNecklace())

		local overrides = { AttackPower = 100 }
		local mults = { [1] = 3 }
		local input = {
			slot = "Weapon",
			gradeId = 1,
			tier = 1,
			gradeStatMultById = mults,
			fixedBaseOverrides = overrides,
		}
		local first = EquipmentAffixRules.rollAffixes(input :: any, zeroRng())
		assert.equal(first[1].value, 270)
		assert.equal(overrides.AttackPower, 100)
		assert.equal(mults[1], 3)
		assert.equal(input.slot, "Weapon")
		assert.equal(input.gradeId, 1)
		assert.equal(input.tier, 1)
		first[1].value = 1
		first[1].statKey = "Defense"
		local second = EquipmentAffixRules.rollAffixes(input :: any, zeroRng())
		assert.equal(second[1].statKey, "AttackPower")
		assert.equal(second[1].value, 270)

		local frozen = table.freeze({
			slot = "Hands",
			gradeId = 5,
			tier = 1,
			gradeStatMultById = table.freeze({ [5] = 2 }),
			fixedBaseOverrides = table.freeze({ AttackPower = 80 }),
		})
		local frozenRoll = EquipmentAffixRules.rollAffixes(frozen :: any, zeroRng())
		assert.equal(frozenRoll[1].value, 144)

		local entry = { statKey = "AttackPower", value = 10, isFixed = true }
		local list = { entry }
		local aggregated = EquipmentAffixRules.aggregateAffixes({ list }, 5, 7)
		assert.equal(aggregated.attackPower, 15)
		assert.equal(entry.value, 10)
		assert.equal(entry.statKey, "AttackPower")
		assert.equal(entry.isFixed, true)

		local bad = EquipmentAffixRules.rollAffixes(
			{
				slot = "Weapon",
				gradeId = 0 / 0,
				tier = -8,
			} :: any,
			function()
				return 0 / 0
			end
		)
		assert.equal(bad[1].value, 25)
		assert.near(bad[2].value, 0.02, 1e-6)
		for index = 1, #bad do
			assert.truthy(isFinite(bad[index].value))
		end

		local infTier = roll("Weapon", 1, math.huge :: any, zeroRng())
		assert.equal(infTier[1].value, 25)
		local hugeTier = roll("Weapon", 5, 10000, zeroRng())
		assert.truthy(isFinite(hugeTier[1].value))
		assert.truthy(hugeTier[1].value >= 147)

		local messy = EquipmentAffixRules.rollAffixes(
			{
				slot = "Bracers",
				gradeId = math.huge,
				tier = 0 / 0,
			} :: any,
			function()
				return math.huge
			end
		)
		assert.truthy(#messy >= 1)
		for index = 1, #messy do
			assert.truthy(isFinite(messy[index].value))
		end
	end)
end
