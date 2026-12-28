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
		MythicDropDouble = true,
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
			fixed = { "MaxHP" },
			random = { "Defense", "EnergyGain", "SkillHealBonus" },
		},
		Shoulder = {
			fixed = { "MaxHP" },
			random = { "Defense", "EvadeDistance", "EnergyGain" },
		},
		Torso = {
			fixed = { "MaxHP" },
			random = { "Defense", "EvadeDistance", "SkillHealBonus" },
		},
		Bracers = {
			fixed = { "MaxHP" },
			random = { "Defense", "Focus", "EnergyGain" },
		},
		Hands = {
			fixed = { "MaxHP" },
			random = { "Defense", "Focus", "SkillHealBonus" },
		},
		Belt = {
			fixed = { "MaxHP" },
			random = { "Defense", "MoveSpeed", "SkillHealBonus" },
		},
		Legs = {
			fixed = { "MaxHP" },
			random = { "Defense", "MoveSpeed", "EvadeDistance" },
		},
		Feet = {
			fixed = { "MaxHP" },
			random = { "Defense", "MoveSpeed", "EvadeDistance" },
		},
		Necklace = {
			fixed = { "AttackPower" },
			random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
		},
		Earring = {
			fixed = { "AttackPower" },
			random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
		},
		Ring = {
			fixed = { "AttackPower" },
			random = { "CritRate", "EnclosureGoldRate", "DummyMasteryRate" },
		},
		Charm = {
			fixed = { "EnclosureGoldRate", "DummyMasteryRate", "MythicDropDouble" },
			random = {},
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
		{ statKey = "Focus", maxLevel = 5, effects = { 0.06, 0.12, 0.18, 0.24, 0.30 } },
		{ statKey = "MoveSpeed", maxLevel = 5, effects = { 0.036, 0.072, 0.108, 0.144, 0.18 } },
		{ statKey = "EvadeDistance", maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } },
		{ statKey = "EnergyGain", maxLevel = 5, effects = { 0.09, 0.18, 0.27, 0.36, 0.45 } },
		{ statKey = "SkillHealBonus", maxLevel = 5, effects = { 0.12, 0.24, 0.36, 0.48, 0.60 } },
		{ statKey = "EnclosureGoldRate", maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
		{ statKey = "DummyMasteryRate", maxLevel = 5, effects = { 0.10, 0.20, 0.30, 0.40, 0.50 } },
		{ statKey = "MythicDropDouble", maxLevel = 1, effects = { 2.0 } },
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
			"MythicDropDouble",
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
			randomAffixCount = 0,
			combatStagedPoints = 0,
			productionStagedPoints = 0,
			continuousGradeMult = 1.0,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(2), {
			gradeId = 2,
			randomAffixCount = 0,
			combatStagedPoints = 0,
			productionStagedPoints = 0,
			continuousGradeMult = 1.35,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(3), {
			gradeId = 3,
			randomAffixCount = 1,
			combatStagedPoints = 1,
			productionStagedPoints = 1,
			continuousGradeMult = 1.85,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(4), {
			gradeId = 4,
			randomAffixCount = 2,
			combatStagedPoints = 1,
			productionStagedPoints = 1,
			continuousGradeMult = 2.75,
		})
		assert.deepEqual(EquipmentAffixRules.getGradeProfile(5), {
			gradeId = 5,
			randomAffixCount = 3,
			combatStagedPoints = 1,
			productionStagedPoints = 1,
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
		assert.equal(EquipmentAffixRules.getGradeProfile(5).randomAffixCount, 3)
		assert.equal(EquipmentAffixRules.getGradeProfile(5).continuousGradeMult, 4.5)
	end)

	t.test("keeps every roll inside its slot pool at every grade", function()
		local units = { 0, 0.17, 0.5, 0.83, 0.999 }
		for _, slot in ROLL_SLOTS do
			if slot == "Charm" then
				for gradeId = 1, 5 do
					assert.deepEqual(roll(slot, gradeId, 1, constRng(0.5)), EquipmentAffixRules.createCharmAffixes())
					assert.deepEqual(
						roll(slot, gradeId, 3, cyclingRng(gradeId)),
						EquipmentAffixRules.createCharmAffixes()
					)
				end
				continue
			end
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
								assert.equal(entry.value, 1)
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
		assert.equal(#commonWeapon, 1)

		local highWeapon = roll("Weapon", 1, 1, constRng(1))
		assert.equal(#highWeapon, 1)
		assert.equal(highWeapon[1].value, 32)

		assert.equal(roll("Weapon", 1, 2, zeroRng())[1].value, 38)
		assert.equal(roll("Weapon", 1, 3, zeroRng())[1].value, 56)
		assert.equal(roll("Weapon", 1, 2.9, zeroRng())[1].value, 38)
		assert.equal(#roll("Weapon", 1, 4, zeroRng()), 1)
		assert.equal(roll("Weapon", 1, 4, zeroRng())[1].value, 84)

		local rareWeapon = roll("Weapon", 2, 1, scripted({ 0, 0.5 }))
		assert.equal(#rareWeapon, 1)
		assert.equal(rareWeapon[1].value, 34)
		assert.equal(rareWeapon[1].isFixed, true)

		local epicWeapon = roll("Weapon", 3, 1, zeroRng())
		assert.equal(epicWeapon[1].value, 46)
		assert.equal(#epicWeapon, 2)
		assert.equal(epicWeapon[2].statKey, "CritRate")
		assert.near(epicWeapon[2].value, 0.03, 1e-6)

		local legendaryWeapon = roll("Weapon", 4, 1, zeroRng())
		assert.equal(legendaryWeapon[1].value, 69)
		assert.equal(#legendaryWeapon, 3)
		assert.near(findStat(legendaryWeapon, "CritRate").value, 0.035, 1e-6)
		assert.equal(findStat(legendaryWeapon, "Focus").value, 1)
		assert.equal(findStat(legendaryWeapon, "EnergyGain"), nil)

		local mythicWeapon = roll("Weapon", 5, 1, zeroRng())
		assert.equal(#mythicWeapon, 4)
		assert.equal(mythicWeapon[1].value, 113)
		assert.near(findStat(mythicWeapon, "CritRate").value, 0.04, 1e-6)
		assert.equal(findStat(mythicWeapon, "Focus").value, 1)
		assert.equal(findStat(mythicWeapon, "EnergyGain").value, 1)

		local hands = {}
		local expectedHandsHp = { 75, 101, 139, 206, 338 }
		for gradeId = 1, 5 do
			hands[gradeId] = roll("Hands", gradeId, 1, zeroRng())
			assert.equal(hands[gradeId][1].statKey, "MaxHP")
			assert.equal(hands[gradeId][1].value, expectedHandsHp[gradeId])
			assert.equal(hands[gradeId][1].isFixed, true)
		end
		assert.equal(#hands[5], 4)
		assert.equal(findStat(hands[5], "Defense").value, 54)
		assert.equal(findStat(hands[5], "Focus").value, 1)
		assert.equal(findStat(hands[5], "SkillHealBonus").value, 1)

		local overridden = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = 2 },
		})
		assert.equal(overridden[1].statKey, "MaxHP")
		assert.equal(overridden[1].value, 150)
		assert.equal(findStat(overridden, "Focus").value, 1)

		local ignored = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = 0 / 0 },
		})
		assert.equal(ignored[1].value, 338)
		local negativeMult = roll("Hands", 5, 1, zeroRng(), {
			gradeStatMultById = { [5] = -4 },
		})
		assert.equal(negativeMult[1].value, 338)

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
		assert.equal(#shoulder, 1)
		assert.equal(shoulder[1].statKey, "MaxHP")
		assert.equal(shoulder[1].value, 75)

		local headHp = roll("Head", 1, 1, scripted({ 0, 0.5, 0 }))
		assert.deepEqual(headHp, {
			{ statKey = "MaxHP", value = 75, isFixed = true },
		})

		assert.deepEqual(roll("Earring", 1, 1, zeroRng()), {
			{ statKey = "AttackPower", value = 8, isFixed = true },
		})
		assert.deepEqual(roll("Earring", 2, 1, zeroRng()), {
			{ statKey = "AttackPower", value = 11, isFixed = true },
		})
		assert.deepEqual(roll("Earring", 3, 1, zeroRng()), {
			{ statKey = "AttackPower", value = 15, isFixed = true },
			{ statKey = "CritRate", value = 0.03, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 4, 1, zeroRng()), {
			{ statKey = "AttackPower", value = 22, isFixed = true },
			{ statKey = "CritRate", value = 0.035, isFixed = false },
			{ statKey = "EnclosureGoldRate", value = 1, isFixed = false },
		})
		assert.deepEqual(roll("Earring", 5, 1, zeroRng()), {
			{ statKey = "AttackPower", value = 36, isFixed = true },
			{ statKey = "CritRate", value = 0.04, isFixed = false },
			{ statKey = "EnclosureGoldRate", value = 1, isFixed = false },
			{ statKey = "DummyMasteryRate", value = 1, isFixed = false },
		})

		local commonBoots = roll("Feet", 1, 1, zeroRng())
		assert.deepEqual(commonBoots, {
			{ statKey = "MaxHP", value = 75, isFixed = true },
		})
		local legendaryBoots = roll("Feet", 4, 1, zeroRng())
		assert.equal(legendaryBoots[1].statKey, "MaxHP")
		assert.equal(legendaryBoots[1].value, 206)
		assert.equal(findStat(legendaryBoots, "MoveSpeed").value, 1)
		assert.equal(roll("Feet", 5, 1, zeroRng())[1].value, 338)

		local torsoCommon = roll("Torso", 1, 1, zeroRng())
		assert.deepEqual(torsoCommon, {
			{ statKey = "MaxHP", value = 75, isFixed = true },
		})

		assert.deepEqual(roll("Cape", 5, 9, zeroRng()), {})
		local ringL = roll("RingL", 3, 2, cyclingRng(1))
		local ring = roll("Ring", 3, 2, cyclingRng(1))
		assert.deepEqual(ringL, ring)
		assert.deepEqual(roll("RingR", 5, 1, zeroRng()), roll("Ring", 5, 1, zeroRng()))
	end)

	t.test("mythic matches each 3-stat random pool once with no duplicate lines", function()
		for _, slot in ROLL_SLOTS do
			if slot == "Charm" then
				continue
			end
			local identity = EXPECTED_IDENTITY[slot]
			local affixes = roll(slot, 5, 1, zeroRng())
			assert.equal(#identity.fixed, 1)
			assert.equal(#identity.random, 3)
			assert.equal(#affixes, 4)
			local seen = {}
			for _, statKey in identity.random do
				local entry = findStat(affixes, statKey)
				assert.truthy(entry ~= nil, slot .. " missing " .. statKey)
				assert.equal(entry.isFixed, false)
				assert.falsy(seen[statKey])
				seen[statKey] = true
			end
		end

		local mutated = EquipmentAffixRules.createCharmAffixes()
		mutated[1].value = 9
		mutated[3].statKey = "Focus"
		local fresh = EquipmentAffixRules.createCharmAffixes()
		assert.equal(fresh[1].value, 1)
		assert.equal(fresh[2].value, 1)
		assert.equal(fresh[3].statKey, "MythicDropDouble")
		assert.equal(fresh[3].value, 1)
	end)

	t.test("clamps combat staged stats at max level 5 and MythicDropDouble at level 1", function()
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
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(1), 0.09, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(2), 0.18, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(3), 0.27, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(4), 0.36, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(5), 0.45, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(6), 0.45, 1e-9)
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
		assert.equal(empty.stages.MythicDropDouble.maxLevel, 1)
		assert.equal(empty.stages.MythicDropDouble.effectiveLevel, 0)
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
		assert.equal(stacked.stages.Focus.effectiveLevel, 4)
		assert.equal(stacked.stages.Focus.excessPoints, 0)
		assert.equal(stacked.stages.Focus.maxPerkActive, false)
		assert.near(stacked.stages.Focus.effectValue, 0.24, 1e-9)
		assert.equal(stacked.stages.EnclosureGoldRate.totalPoints, 6)
		assert.equal(stacked.stages.EnclosureGoldRate.effectiveLevel, 5)
		assert.equal(stacked.stages.EnclosureGoldRate.excessPoints, 1)
		assert.equal(stacked.stages.EnclosureGoldRate.maxPerkActive, true)
		assert.near(stacked.stages.EnclosureGoldRate.effectValue, 0.50, 1e-9)
		assert.near(EquipmentAffixRules.getFocusDualBladesGaugeBonus(stacked.stages.Focus.effectiveLevel), 0.36, 1e-9)
		local doubled = EquipmentAffixRules.aggregateAffixes({
			{ { statKey = "MythicDropDouble", value = 1 } },
			{ { statKey = "MythicDropDouble", value = 1 } },
		}, 0, 0)
		assert.equal(doubled.stages.MythicDropDouble.totalPoints, 2)
		assert.equal(doubled.stages.MythicDropDouble.effectiveLevel, 1)
		assert.equal(doubled.stages.MythicDropDouble.excessPoints, 1)
		assert.equal(doubled.stages.MythicDropDouble.maxPerkActive, true)
		assert.near(doubled.stages.MythicDropDouble.effectValue, 2.0, 1e-9)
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
			fixedBaseOverrides = table.freeze({ MaxHP = 80 }),
		})
		local frozenRoll = EquipmentAffixRules.rollAffixes(frozen :: any, zeroRng())
		assert.equal(frozenRoll[1].statKey, "MaxHP")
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
		assert.equal(#bad, 1)
		assert.equal(bad[1].value, 25)
		for index = 1, #bad do
			assert.truthy(isFinite(bad[index].value))
		end

		local infTier = roll("Weapon", 1, math.huge :: any, zeroRng())
		assert.equal(infTier[1].value, 25)
		local hugeTier = roll("Weapon", 5, 10000, zeroRng())
		assert.truthy(isFinite(hugeTier[1].value))
		assert.truthy(hugeTier[1].value >= 113)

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

	t.test("doubles mythic weight by taking the same amount from common", function()
		local source = {
			{ id = 1, weight = 50 },
			{ id = 2, weight = 30 },
			{ id = 3, weight = 14 },
			{ id = 4, weight = 5 },
			{ id = 5, weight = 1 },
		}
		local doubled = EquipmentAffixRules.applyMythicDoubleWeights(source, true)
		assert.deepEqual(doubled, {
			{ id = 1, weight = 49 },
			{ id = 2, weight = 30 },
			{ id = 3, weight = 14 },
			{ id = 4, weight = 5 },
			{ id = 5, weight = 2 },
		})
		assert.equal(source[1].weight, 50)
		assert.equal(source[5].weight, 1)
		assert.equal(doubled[1] ~= source[1], true)

		local clamped = EquipmentAffixRules.applyMythicDoubleWeights({
			{ id = 1, weight = 2 },
			{ id = 5, weight = 10 },
		}, true)
		assert.deepEqual(clamped, {
			{ id = 1, weight = 0 },
			{ id = 5, weight = 12 },
		})
		local sum = 0
		for _, entry in clamped do
			assert.truthy(entry.weight >= 0)
			sum += entry.weight
		end
		assert.equal(sum, 12)

		local untouched = EquipmentAffixRules.applyMythicDoubleWeights(source, false)
		assert.equal(untouched ~= source, true)
		assert.equal(untouched[1], source[1])
		assert.equal(untouched[5].weight, 1)

		local mythicOnly = {
			{ id = 5, weight = 4 },
			{ id = 3, weight = 6 },
		}
		local noCommon = EquipmentAffixRules.applyMythicDoubleWeights(mythicOnly, true)
		assert.equal(noCommon[1], mythicOnly[1])
		assert.equal(noCommon[1].weight, 4)
		assert.equal(noCommon[2].weight, 6)
	end)

	t.test("base player walk speed is 130% of Roblox default (20.8 studs/s)", function()
		assert.near(EquipmentAffixRules.BASE_WALK_SPEED, 20.8, 1e-6)
	end)
end
