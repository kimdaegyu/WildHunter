--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local EquipmentStatsRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules")

return function(t: any)
	local assert = t.assert

	local ARMOR_SLOTS = { "Head", "Shoulder", "Torso", "Bracers", "Hands", "Belt", "Legs", "Feet" }

	local function armorPiece(uid: string, templateId: number, slot: string, setId: number, gradeId: number?)
		return {
			uid = uid,
			templateId = templateId,
			slot = slot,
			setId = setId,
			gradeId = gradeId or 1,
		}
	end

	local function accessory(uid: string, slot: string, damage: number, hp: number, criRate: number)
		return {
			uid = uid,
			templateId = 3001,
			slot = slot,
			gradeId = 1,
			damage = damage,
			hp = hp,
			criRate = criRate,
		}
	end

	local function emptyLoadout()
		return {
			weapon = nil,
			armor = {},
			accessories = {},
		}
	end

	local function inputFor(
		loadout,
		armorSets,
		gradeMult: number?,
		skillDamageMult: number?,
		masteryDamageMult: number?,
		skillCri: number?
	)
		local armorTemplates = {}
		local shared = {
			bonusDamage = 1,
			bonusHP = 5,
			bonusCriRate = 1 / 128,
		}
		for id = 1, 8 do
			armorTemplates[id] = shared
		end
		return {
			hunterBaseDamage = 10,
			hunterBaseHP = 100,
			loadout = loadout,
			weaponTemplates = {
				[9] = { baseDamage = 10, baseCriRate = 0.25 },
			},
			armorTemplates = armorTemplates,
			gradeStatMultById = { [2] = gradeMult or 2 },
			armorSets = armorSets,
			skillDamageMult = skillDamageMult,
			skillCriRateAdd = skillCri,
			masteryDamageMult = masteryDamageMult,
		}
	end

	t.test("accepts the eight armor slots and rejects a mismatched piece", function()
		for _, slot in ARMOR_SLOTS do
			assert.truthy(EquipmentStatsRules.isValidArmorSlot(slot))
		end
		assert.falsy(EquipmentStatsRules.isValidArmorSlot("Ring"))
		assert.falsy(EquipmentStatsRules.isValidArmorSlot("Cape"))
		assert.falsy(EquipmentStatsRules.isValidArmorSlot("UpperArm"))
		assert.falsy(EquipmentStatsRules.isValidArmorSlot("LowerArm"))

		local armor = {}
		for index, slot in ARMOR_SLOTS do
			armor[slot] = armorPiece("a" .. tostring(index), index, slot, if index <= 4 then 1 else 2, 1)
		end
		local loadout = emptyLoadout()
		loadout.armor = armor
		local ok, reason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(ok, true)
		assert.equal(reason, nil)

		armor.Head = armorPiece("bad", 1, "Torso", 1, 1)
		local mismatch, mismatchReason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(mismatch, false)
		assert.equal(mismatchReason, "ArmorSlotMismatch")

		armor.Head = nil
		local unknown: any = emptyLoadout()
		unknown.armor = {
			UpperArm = armorPiece("legacy", 1, "UpperArm", 1, 1),
		}
		local unknownOk, unknownReason = EquipmentStatsRules.validateLoadout(unknown)
		assert.equal(unknownOk, false)
		assert.equal(unknownReason, "ArmorSlotMismatch")
	end)

	t.test("equips rings into both ring slots and rejects duplicates or the necklace slot", function()
		local ring = accessory("ring-a", "Ring", 3, 4, 0.0625)
		local other = accessory("ring-b", "Ring", 7, 6, 0.0625)
		local earring = accessory("ear", "Earring", 1, 1, 0.01)
		local necklace = accessory("neck", "Necklace", 1, 1, 0.01)
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("RingL", ring))
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("RingR", other))
		assert.falsy(EquipmentStatsRules.canEquipAccessoryInSlot("Necklace", ring))
		assert.falsy(EquipmentStatsRules.canEquipAccessoryInSlot("RingL", earring))
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("Earring", earring))
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("Necklace", necklace))
		local charm = accessory("charm", "Charm", 0, 0, 0)
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("Charm", charm))
		assert.falsy(EquipmentStatsRules.canEquipAccessoryInSlot("Earring", charm))
		assert.falsy(EquipmentStatsRules.canEquipAccessoryInSlot("Charm", earring))
		assert.truthy(EquipmentStatsRules.isValidAccessoryEquipSlot("Charm"))
		assert.falsy(EquipmentStatsRules.isValidAccessoryEquipSlot("EarringL"))
		assert.falsy(EquipmentStatsRules.isValidAccessoryEquipSlot("EarringR"))

		local loadout = emptyLoadout()
		loadout.accessories = {
			RingL = ring,
			RingR = other,
			Earring = earring,
			Charm = charm,
			Necklace = necklace,
		}
		local ok, reason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(ok, true)
		assert.equal(reason, nil)

		loadout.accessories.Necklace = ring
		local slotOk, slotReason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(slotOk, false)
		assert.equal(slotReason, "AccessorySlotMismatch")

		loadout.accessories.Necklace = necklace
		loadout.accessories.RingR = accessory("ring-a", "Ring", 7, 6, 0.0625)
		local duplicateOk, duplicateReason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(duplicateOk, false)
		assert.equal(duplicateReason, "DuplicateAccessoryUid")
	end)

	t.test("activates both 2-piece and 4-piece bonuses on a 4+4 hybrid", function()
		local armor = {}
		for index, slot in ARMOR_SLOTS do
			armor[slot] = armorPiece("p" .. tostring(index), index, slot, if index <= 4 then 1 else 2, 2)
		end
		local loadout = emptyLoadout()
		loadout.weapon = {
			uid = "weapon",
			templateId = 9,
			weaponType = "Greatsword",
			gradeId = 2,
		}
		loadout.armor = armor
		loadout.accessories = {
			RingL = accessory("ring-a", "Ring", 3, 4, 0.0625),
			RingR = accessory("ring-b", "Ring", 7, 6, 0.0625),
		}
		local input = inputFor(loadout, {
			[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.25, set4Stat = "PartBreakPct", set4Value = 0.5 },
			[2] = { id = 2, set2Stat = "CriRateAdd", set2Value = 0.125, set4Stat = "StunPct", set4Value = 0.25 },
		}, 2, 2, 4, 0.125)
		local deferred = EquipmentStatsRules.computeTotalStats(input)
		assert.deepEqual(deferred.activeSets, {})
		assert.equal(deferred.damage, 112)
		assert.equal(deferred.hp, 190)
		assert.near(deferred.criRate, 0.675, 1e-9)
		assert.equal(deferred.partBreakMult, 1)
		assert.equal(deferred.stunMult, 1)
		assert.equal(deferred.critDamageAdd, 0)
		assert.equal(deferred.dodgeCooldownReduceAdd, 0)
		input.enableSetBonuses = false
		assert.deepEqual(EquipmentStatsRules.computeTotalStats(input).activeSets, {})
		input.enableSetBonuses = true
		local stats = EquipmentStatsRules.computeTotalStats(input)

		-- Flat damage 10 + 20 + 16 + 10 = 56. (1 + 0.25) * 2 = 140. MasteryMult is ignored.
		-- Crit: 0.05 base + 0.25 weapon + 0.125 armor + 0.125 accessories + 0.125 set + 0.125 skill = 0.80 cap.
		assert.equal(stats.damage, 140)
		assert.equal(stats.hp, 190)
		assert.near(stats.criRate, 0.8, 1e-9)
		assert.equal(stats.partBreakMult, 1.5)
		assert.equal(stats.stunMult, 1.25)
		assert.equal(stats.critDamageAdd, 0)
		assert.equal(stats.dodgeCooldownReduceAdd, 0)
		assert.deepEqual(stats.activeSets, { [1] = 4, [2] = 4 })
		assert.deepEqual(EquipmentStatsRules.resolveSetCounts(armor), { [1] = 4, [2] = 4 })
	end)

	t.test("applies 2-piece bonuses only on the pairs of a 4+2+2 hybrid", function()
		local armor = {}
		local setByIndex = { 1, 1, 1, 1, 2, 2, 3, 3 }
		for index, slot in ARMOR_SLOTS do
			armor[slot] = armorPiece("h" .. tostring(index), index, slot, setByIndex[index], 1)
		end
		local loadout = emptyLoadout()
		loadout.armor = armor
		local zeroBonus = { bonusDamage = 0, bonusHP = 10, bonusCriRate = 0 }
		local armorTemplates = {}
		for id = 1, 8 do
			armorTemplates[id] = zeroBonus
		end
		local stats = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 100,
			hunterBaseHP = 200,
			loadout = loadout,
			weaponTemplates = {},
			armorTemplates = armorTemplates,
			gradeStatMultById = { [1] = 1 },
			armorSets = {
				[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.25, set4Stat = "PartBreakPct", set4Value = 0.5 },
				[2] = { id = 2, set2Stat = "HPPct", set2Value = 0.5, set4Stat = "StunPct", set4Value = 0.25 },
				[3] = {
					id = 3,
					set2Stat = "CriRateAdd",
					set2Value = 0.125,
					set4Stat = "CritDamageAdd",
					set4Value = 0.5,
				},
			},
			enableSetBonuses = true,
		})
		assert.equal(stats.damage, 125)
		assert.equal(stats.hp, 420)
		assert.near(stats.criRate, 0.175, 1e-9)
		assert.equal(stats.partBreakMult, 1.5)
		assert.equal(stats.stunMult, 1)
		assert.equal(stats.critDamageAdd, 0)
		assert.deepEqual(stats.activeSets, { [1] = 4, [2] = 2, [3] = 2 })
	end)

	t.test("withholds the 4-piece bonus below four pieces and returns additive set stats", function()
		local three = emptyLoadout()
		three.armor = {
			Head = armorPiece("1", 1, "Head", 1, 1),
			Torso = armorPiece("2", 1, "Torso", 1, 1),
			Shoulder = armorPiece("3", 1, "Shoulder", 1, 1),
		}
		local sets = {
			[1] = {
				id = 1,
				set2Stat = "DodgeCooldownReducePct",
				set2Value = 0.25,
				set4Stat = "CritDamageAdd",
				set4Value = 0.5,
			},
		}
		local partial = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 10,
			hunterBaseHP = 10,
			loadout = three,
			weaponTemplates = {},
			armorTemplates = { [1] = { bonusDamage = 0, bonusHP = 0, bonusCriRate = 0 } },
			gradeStatMultById = { [1] = 1 },
			armorSets = sets,
			enableSetBonuses = true,
		})
		assert.equal(partial.damage, 10)
		assert.equal(partial.partBreakMult, 1)
		assert.equal(partial.critDamageAdd, 0)
		assert.equal(partial.dodgeCooldownReduceAdd, 0.25)
		assert.deepEqual(partial.activeSets, { [1] = 3 })

		local four = emptyLoadout()
		four.armor = {
			Head = armorPiece("1", 1, "Head", 1, 1),
			Torso = armorPiece("2", 1, "Torso", 1, 1),
			Shoulder = armorPiece("3", 1, "Shoulder", 1, 1),
			Hands = armorPiece("4", 1, "Hands", 1, 1),
		}
		local complete = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 0,
			hunterBaseHP = 0,
			loadout = four,
			weaponTemplates = {},
			armorTemplates = { [1] = { bonusDamage = 0, bonusHP = 0, bonusCriRate = 0 } },
			gradeStatMultById = { [1] = 1 },
			armorSets = sets,
			enableSetBonuses = true,
		})
		assert.equal(complete.critDamageAdd, 0.5)
		assert.equal(complete.dodgeCooldownReduceAdd, 0.25)
		assert.equal(complete.partBreakMult, 1)
		assert.equal(complete.stunMult, 1)
	end)

	t.test("clamps crit rate and keeps a 1e100 mastery multiplier finite", function()
		local loadout = emptyLoadout()
		loadout.weapon = {
			uid = "weapon",
			templateId = 9,
			weaponType = "Staff",
			gradeId = 1,
		}
		local clamped = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 0,
			hunterBaseHP = 0,
			loadout = loadout,
			weaponTemplates = { [9] = { baseDamage = 0, baseCriRate = 0.75 } },
			armorTemplates = {},
			gradeStatMultById = {},
			armorSets = {},
			skillCriRateAdd = 0.5,
		})
		assert.equal(clamped.criRate, 0.8)

		local drained = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 0,
			hunterBaseHP = 0,
			loadout = emptyLoadout(),
			weaponTemplates = {},
			armorTemplates = {},
			gradeStatMultById = {},
			armorSets = {},
			skillCriRateAdd = -2,
		})
		assert.equal(drained.criRate, 0)

		local scaled = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 100,
			hunterBaseHP = 50,
			loadout = emptyLoadout(),
			weaponTemplates = {},
			armorTemplates = {},
			gradeStatMultById = {},
			armorSets = {},
			skillDamageMult = 2,
			masteryDamageMult = 1e100,
		})
		assert.equal(scaled.damage, 200)
		assert.equal(scaled.hp, 50)
		assert.truthy(scaled.damage == scaled.damage)
		assert.truthy(scaled.damage < math.huge)
		assert.truthy(scaled.damage <= BigNumberRules.MAX_CAP)
	end)

	local function affixed(uid: string, slot: string, setId: number, affixes: { any }, gradeId: number?)
		local piece: any = armorPiece(uid, 1, slot, setId, gradeId)
		piece.affixes = affixes
		return piece
	end

	local function affixedAccessory(uid: string, slot: string, affixes: { any })
		return {
			uid = uid,
			templateId = 3001,
			slot = slot,
			gradeId = 1,
			affixes = affixes,
		}
	end

	local function plainInput(loadout: any, armorSets: any?)
		return {
			hunterBaseDamage = 10,
			hunterBaseHP = 100,
			loadout = loadout,
			weaponTemplates = { [9] = { baseDamage = 48, baseCriRate = 0.08 } },
			armorTemplates = {},
			gradeStatMultById = { [1] = 1, [2] = 2 },
			armorSets = armorSets or {},
		}
	end

	local function fullFourteenSlotLoadout()
		local loadout: any = emptyLoadout()
		loadout.weapon = {
			uid = "w",
			templateId = 9,
			weaponType = "Greatsword",
			gradeId = 1,
			affixes = {
				{ statKey = "AttackPower", value = 30, isFixed = true },
				{ statKey = "CritRate", value = 0.05, isFixed = false },
				{ statKey = "Focus", value = 1, isFixed = false },
			},
		}
		loadout.armor = {
			Head = affixed("h", "Head", 1, {
				{ statKey = "Defense", value = 20, isFixed = true },
				{ statKey = "Focus", value = 1, isFixed = false },
			}),
			Shoulder = affixed("s", "Shoulder", 1, {
				{ statKey = "Defense", value = 20, isFixed = true },
				{ statKey = "MaxHP", value = 40, isFixed = false },
			}),
			Torso = affixed("t", "Torso", 1, {
				{ statKey = "MaxHP", value = 100, isFixed = true },
				{ statKey = "Defense", value = 30, isFixed = true },
				{ statKey = "SkillHealBonus", value = 1, isFixed = false },
			}),
			Bracers = affixed("br", "Bracers", 1, {
				{ statKey = "EvadeDistance", value = 1, isFixed = false },
				{ statKey = "Defense", value = 10, isFixed = false },
			}),
			Hands = affixed("ha", "Hands", 1, {
				{ statKey = "AttackPower", value = 20, isFixed = true },
				{ statKey = "CritRate", value = 0.03, isFixed = false },
			}),
			Belt = affixed("be", "Belt", 1, {
				{ statKey = "EnergyGain", value = 1, isFixed = false },
				{ statKey = "MaxHP", value = 50, isFixed = false },
			}),
			Legs = affixed("l", "Legs", 1, {
				{ statKey = "MaxHP", value = 80, isFixed = true },
				{ statKey = "Defense", value = 20, isFixed = true },
				{ statKey = "MoveSpeed", value = 1, isFixed = false },
			}),
			Feet = affixed("f", "Feet", 1, {
				{ statKey = "MoveSpeed", value = 1, isFixed = true },
				{ statKey = "Defense", value = 10, isFixed = false },
			}),
		}
		loadout.accessories = {
			Necklace = affixedAccessory("n", "Necklace", {
				{ statKey = "AttackPower", value = 15, isFixed = false },
				{ statKey = "EnclosureGoldRate", value = 1, isFixed = false },
			}),
			Earring = affixedAccessory("e", "Earring", {
				{ statKey = "EnclosureGoldRate", value = 1, isFixed = false },
				{ statKey = "DummyMasteryRate", value = 1, isFixed = false },
			}),
			RingL = affixedAccessory("rl", "Ring", {
				{ statKey = "CritRate", value = 0.02, isFixed = false },
				{ statKey = "MoveSpeed", value = 1, isFixed = false },
			}),
			RingR = affixedAccessory("rr", "Ring", {
				{ statKey = "AttackPower", value = 10, isFixed = false },
			}),
			Charm = affixedAccessory("c", "Charm", {
				{ statKey = "Focus", value = 1, isFixed = false },
				{ statKey = "DummyMasteryRate", value = 1, isFixed = false },
			}),
		}
		return loadout
	end

	t.test("aggregates continuous and staged hybrid stats across all 14 slots", function()
		local loadout = fullFourteenSlotLoadout()
		local valid, reason = EquipmentStatsRules.validateLoadout(loadout)
		assert.equal(valid, true)
		assert.equal(reason, nil)

		local stats = EquipmentStatsRules.computeTotalStats(plainInput(loadout))
		-- Attack: 10 hunter + 30 weapon + 20 hands + 15 necklace + 10 ring.
		assert.equal(stats.damage, 85)
		-- HP: 100 hunter + 40 + 100 + 50 + 80.
		assert.equal(stats.hp, 370)
		-- Defense: 20 + 20 + 30 + 10 + 20 + 10.
		assert.equal(stats.defense, 110)
		assert.near(stats.defenseDmgMult, 250 / 360, 1e-9)
		-- Crit: 0.05 base + 0.05 weapon + 0.03 hands + 0.02 ring.
		assert.near(stats.criRate, 0.15, 1e-9)

		assert.equal(stats.stages.Focus.totalPoints, 3)
		assert.equal(stats.stages.Focus.effectiveLevel, 3)
		assert.equal(stats.stages.Focus.excessPoints, 0)
		assert.equal(stats.stages.Focus.maxPerkActive, false)
		assert.near(stats.stages.Focus.effectValue, 0.18, 1e-9)
		assert.equal(stats.stages.MoveSpeed.totalPoints, 3)
		assert.near(stats.stages.MoveSpeed.effectValue, 0.108, 1e-9)
		assert.equal(EquipmentStatsRules.hasMythicDropDouble(stats), false)
		assert.equal(stats.stages.EvadeDistance.effectiveLevel, 1)
		assert.equal(stats.stages.EnergyGain.effectiveLevel, 1)
		assert.equal(stats.stages.SkillHealBonus.effectiveLevel, 1)
		assert.equal(stats.stages.EnclosureGoldRate.totalPoints, 2)
		assert.near(stats.stages.EnclosureGoldRate.effectValue, 0.20, 1e-9)
		assert.equal(stats.stages.DummyMasteryRate.totalPoints, 2)
		assert.equal(stats.stages.DummyMasteryRate.maxLevel, 5)
		assert.deepEqual(stats.activeSets, {})
	end)

	t.test("clamps staged stats at their stage cap and reports excess points", function()
		local loadout: any = emptyLoadout()
		loadout.accessories = {
			Charm = affixedAccessory("c", "Charm", { { statKey = "Focus", value = 4, isFixed = false } }),
			Earring = affixedAccessory("e", "Earring", {
				{ statKey = "EnclosureGoldRate", value = 2, isFixed = false },
			}),
			Necklace = affixedAccessory("n", "Necklace", {
				{ statKey = "EnclosureGoldRate", value = 6, isFixed = false },
				{ statKey = "Focus", value = 1, isFixed = false },
			}),
		}
		local stats = EquipmentStatsRules.computeTotalStats(plainInput(loadout))
		assert.equal(stats.stages.Focus.totalPoints, 5)
		assert.equal(stats.stages.Focus.effectiveLevel, 5)
		assert.equal(stats.stages.Focus.excessPoints, 0)
		assert.equal(stats.stages.Focus.maxPerkActive, true)
		assert.near(stats.stages.Focus.effectValue, 0.30, 1e-9)
		assert.equal(EquipmentStatsRules.hasMythicDropDouble(stats), false)
		loadout.accessories.RingL = affixedAccessory("double", "Ring", {
			{ statKey = "MythicDropDouble", value = 1, isFixed = true },
		})
		local withDouble = EquipmentStatsRules.computeTotalStats(plainInput(loadout))
		assert.equal(withDouble.stages.MythicDropDouble.effectiveLevel, 1)
		assert.equal(EquipmentStatsRules.hasMythicDropDouble(withDouble), true)
		assert.equal(EquipmentStatsRules.hasMythicDropDouble(nil), false)
		assert.equal(stats.stages.EnclosureGoldRate.totalPoints, 8)
		assert.equal(stats.stages.EnclosureGoldRate.effectiveLevel, 5)
		assert.equal(stats.stages.EnclosureGoldRate.excessPoints, 3)
		assert.near(stats.stages.EnclosureGoldRate.effectValue, 0.50, 1e-9)
		assert.equal(stats.stages.MoveSpeed.totalPoints, 0)
		assert.equal(stats.stages.MoveSpeed.effectValue, 0)
	end)

	t.test("hard-caps crit rate at 0.80 after skill and set crit and honors overrides", function()
		local loadout: any = emptyLoadout()
		loadout.weapon = {
			uid = "w",
			templateId = 9,
			weaponType = "Staff",
			gradeId = 1,
			affixes = { { statKey = "CritRate", value = 0.25, isFixed = false } },
		}
		loadout.accessories = {
			RingL = affixedAccessory("a", "Ring", { { statKey = "CritRate", value = 0.25, isFixed = false } }),
			RingR = affixedAccessory("b", "Ring", { { statKey = "CritRate", value = 0.25, isFixed = false } }),
		}
		local input: any = plainInput(loadout)
		input.skillCriRateAdd = 0.2
		local capped = EquipmentStatsRules.computeTotalStats(input)
		assert.equal(capped.criRate, 0.8)

		-- 0.05 base + 0.75 affixes = 0.80 exactly before skill crit would push it over.
		input.skillCriRateAdd = nil
		local atCap = EquipmentStatsRules.computeTotalStats(input)
		assert.near(atCap.criRate, 0.8, 1e-9)

		input.baseCritRate = 0
		input.critRateCap = 0.5
		local custom = EquipmentStatsRules.computeTotalStats(input)
		assert.equal(custom.criRate, 0.5)
		input.critRateCap = nil
		input.baseCritRate = 0
		input.skillCriRateAdd = -2
		local floored = EquipmentStatsRules.computeTotalStats(input)
		assert.equal(floored.criRate, 0)
	end)

	t.test("applies Defense diminishing returns with K=250 and a custom constant", function()
		local loadout: any = emptyLoadout()
		loadout.armor = {
			Torso = affixed("t", "Torso", 1, { { statKey = "Defense", value = 250, isFixed = true } }),
		}
		local stats = EquipmentStatsRules.computeTotalStats(plainInput(loadout))
		assert.equal(stats.defense, 250)
		assert.equal(stats.defenseDmgMult, 0.5)

		local input: any = plainInput(loadout)
		input.defenseConstantK = 750
		local custom = EquipmentStatsRules.computeTotalStats(input)
		assert.equal(custom.defenseDmgMult, 0.75)

		local naked = EquipmentStatsRules.computeTotalStats(plainInput(emptyLoadout()))
		assert.equal(naked.defense, 0)
		assert.equal(naked.defenseDmgMult, 1)
		assert.equal(naked.stages.Focus.totalPoints, 0)
		assert.equal(naked.stages.Focus.effectValue, 0)
		assert.near(naked.criRate, 0.05, 1e-9)
	end)

	t.test("falls back to template stats for legacy gear without affixes", function()
		local loadout: any = emptyLoadout()
		loadout.weapon = { uid = "w", templateId = 9, weaponType = "Greatsword", gradeId = 2 }
		loadout.armor = {
			Head = armorPiece("h", 1, "Head", 1, 2),
			Belt = affixed("be", "Belt", 1, {}, 2),
		}
		loadout.accessories = {
			RingL = accessory("ring", "Ring", 3, 4, 0.0625),
		}
		local input: any = plainInput(loadout)
		input.armorTemplates = {
			[1] = { bonusDamage = 5, bonusHP = 20, bonusDefense = 30, bonusCriRate = 0.01 },
		}
		local stats = EquipmentStatsRules.computeTotalStats(input)
		-- Damage: 10 hunter + 48*2 weapon + (5*2)*2 armor (Head + empty-affix Belt) + 3 ring.
		assert.equal(stats.damage, 10 + 96 + 20 + 3)
		-- HP: 100 hunter + (20*2)*2 armor + 4 ring.
		assert.equal(stats.hp, 100 + 80 + 4)
		-- Defense: (30*2)*2 armor.
		assert.equal(stats.defense, 120)
		assert.near(stats.defenseDmgMult, 250 / 370, 1e-9)
		-- Crit: 0.05 base + 0.08 weapon + (0.01*2)*2 armor + 0.0625 ring.
		assert.near(stats.criRate, 0.05 + 0.08 + 0.04 + 0.0625, 1e-9)

		-- A legacy template with no BonusDefense still resolves.
		input.armorTemplates = { [1] = { bonusDamage = 0, bonusHP = 0, bonusCriRate = 0 } }
		assert.equal(EquipmentStatsRules.computeTotalStats(input).defense, 0)
	end)

	t.test("preserves 4+4 set bonuses on affix-rolled gear", function()
		local armor: any = {}
		for index, slot in ARMOR_SLOTS do
			armor[slot] = affixed(
				"p" .. tostring(index),
				slot,
				if index <= 4 then 1 else 2,
				{ { statKey = "AttackPower", value = 10, isFixed = false } }
			)
		end
		local loadout: any = emptyLoadout()
		loadout.armor = armor
		local rolledInput = plainInput(loadout, {
			[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.25, set4Stat = "PartBreakPct", set4Value = 0.5 },
			[2] = { id = 2, set2Stat = "CriRateAdd", set2Value = 0.125, set4Stat = "StunPct", set4Value = 0.25 },
		})
		rolledInput.enableSetBonuses = true
		local stats = EquipmentStatsRules.computeTotalStats(rolledInput)
		-- (10 hunter + 8 * 10) * 1.25 set-1 damage.
		assert.equal(stats.damage, 112.5)
		assert.equal(stats.partBreakMult, 1.5)
		assert.equal(stats.stunMult, 1.25)
		assert.near(stats.criRate, 0.175, 1e-9)
		assert.deepEqual(stats.activeSets, { [1] = 4, [2] = 4 })
	end)

	t.test("preserves 4+2+2 set bonuses on affix-rolled gear and scales HP by set percent", function()
		local armor: any = {}
		local setByIndex = { 1, 1, 1, 1, 2, 2, 3, 3 }
		for index, slot in ARMOR_SLOTS do
			armor[slot] = affixed("q" .. tostring(index), slot, setByIndex[index], {
				{ statKey = "MaxHP", value = 10, isFixed = false },
				{ statKey = "Defense", value = 5, isFixed = false },
			})
		end
		local loadout: any = emptyLoadout()
		loadout.armor = armor
		local rolledInput = plainInput(loadout, {
			[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.25, set4Stat = "PartBreakPct", set4Value = 0.5 },
			[2] = { id = 2, set2Stat = "HPPct", set2Value = 0.5, set4Stat = "StunPct", set4Value = 0.25 },
			[3] = {
				id = 3,
				set2Stat = "CriRateAdd",
				set2Value = 0.125,
				set4Stat = "CritDamageAdd",
				set4Value = 0.5,
			},
		})
		rolledInput.enableSetBonuses = true
		local stats = EquipmentStatsRules.computeTotalStats(rolledInput)
		-- (100 hunter + 8 * 10) * 1.5 = 270 HP; Defense stays unscaled by sets.
		assert.equal(stats.hp, 270)
		assert.equal(stats.defense, 40)
		assert.equal(stats.damage, 12.5)
		assert.equal(stats.partBreakMult, 1.5)
		assert.equal(stats.stunMult, 1)
		assert.equal(stats.critDamageAdd, 0)
		assert.near(stats.criRate, 0.175, 1e-9)
		assert.deepEqual(stats.activeSets, { [1] = 4, [2] = 2, [3] = 2 })
	end)

	t.test("option B multiplies base plus gear by one plus set percent plus skill percent", function()
		local loadout = emptyLoadout()
		loadout.weapon = {
			uid = "weapon",
			templateId = 9,
			weaponType = "Greatsword",
			gradeId = 1,
		}
		loadout.armor.Head = armorPiece("h", 1, "Head", 1, 1)
		loadout.armor.Torso = armorPiece("t", 2, "Torso", 1, 1)
		local function stats(skillDamage: number?, skillHp: number?, legacyDamage: number?)
			return EquipmentStatsRules.computeTotalStats({
				hunterBaseDamage = 100,
				hunterBaseHP = 200,
				loadout = loadout,
				weaponTemplates = { [9] = { baseDamage = 50, baseCriRate = 0 } },
				armorTemplates = {
					[1] = { bonusDamage = 10, bonusHP = 40, bonusCriRate = 0 },
					[2] = { bonusDamage = 0, bonusHP = 60, bonusCriRate = 0 },
				},
				gradeStatMultById = { [1] = 1 },
				armorSets = {
					[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.10, set4Stat = "HPPct", set4Value = 0.20 },
				},
				enableSetBonuses = true,
				skillDamagePctAdd = skillDamage,
				skillHpPctAdd = skillHp,
				skillDamageMult = legacyDamage,
			})
		end
		local attack = 160
		local hp = 300
		local rank0 = stats(0, 0, 9)
		assert.near(rank0.damage, attack * 1.10, 1e-6)
		assert.equal(rank0.hp, hp)
		local partial = stats(0.05, 0.10, nil)
		assert.near(partial.damage, attack * (1 + 0.10 + 0.05), 1e-6)
		assert.equal(partial.hp, math.floor(hp * 1.10 + 0.5))
		local maxed = stats(0.35, 0.35, nil)
		assert.near(maxed.damage, attack * (1 + 0.10 + 0.35), 1e-6)
		assert.equal(maxed.hp, math.floor(hp * 1.35 + 0.5))
		local legacy = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 100,
			hunterBaseHP = 200,
			loadout = emptyLoadout(),
			weaponTemplates = {},
			armorTemplates = {},
			gradeStatMultById = {},
			armorSets = {},
			skillDamageMult = 2,
			skillHpMult = 2,
		})
		assert.equal(legacy.damage, 200)
		assert.equal(legacy.hp, 400)
	end)

	t.test("ignores masteryDamageMult and applies SkillTree critDamageAdd", function()
		local ignored = EquipmentStatsRules.computeTotalStats({
			hunterBaseDamage = 100,
			hunterBaseHP = 50,
			loadout = emptyLoadout(),
			weaponTemplates = {},
			armorTemplates = {},
			gradeStatMultById = {},
			armorSets = {},
			masteryDamageMult = 4,
			skillCritDamageAdd = 0.3,
			dummyExpRate = 0.2,
			dummyMasteryRate = 0.5,
		})
		assert.equal(ignored.damage, 100)
		assert.near(ignored.critDamageAdd, 0.3, 1e-9)
	end)
end
