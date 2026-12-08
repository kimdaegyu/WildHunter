--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local EquipmentStatsRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentStatsRules")

return function(t: any)
	local assert = t.assert

	local ARMOR_SLOTS = { "Head", "Torso", "Shoulder", "Hands", "UpperArm", "LowerArm", "Legs", "Feet" }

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
			Belt = armorPiece("belt", 1, "Belt", 1, 1),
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
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("EarringL", earring))
		assert.truthy(EquipmentStatsRules.canEquipAccessoryInSlot("Necklace", necklace))

		local loadout = emptyLoadout()
		loadout.accessories = {
			RingL = ring,
			RingR = other,
			EarringL = earring,
			EarringR = accessory("ear-2", "Earring", 1, 1, 0.01),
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
		local stats = EquipmentStatsRules.computeTotalStats(inputFor(loadout, {
			[1] = { id = 1, set2Stat = "DamagePct", set2Value = 0.25, set4Stat = "PartBreakPct", set4Value = 0.5 },
			[2] = { id = 2, set2Stat = "CriRateAdd", set2Value = 0.125, set4Stat = "StunPct", set4Value = 0.25 },
		}, 2, 2, 4, 0.125))

		-- Flat damage 10 + 20 + 16 + 10 = 56. (1 + 0.25) * 2 * 4 = 560.
		-- Crit uses the weapon base rate once, then grade-scaled armor crit.
		assert.equal(stats.damage, 560)
		assert.equal(stats.hp, 190)
		assert.equal(stats.criRate, 0.75)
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
		})
		assert.equal(stats.damage, 125)
		assert.equal(stats.hp, 420)
		assert.equal(stats.criRate, 0.125)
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
		assert.equal(clamped.criRate, 1)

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
		assert.equal(scaled.damage, BigNumberRules.mul(200, 1e100))
		assert.equal(scaled.hp, 50)
		assert.truthy(scaled.damage == scaled.damage)
		assert.truthy(scaled.damage < math.huge)
		assert.truthy(scaled.damage <= BigNumberRules.MAX_CAP)
	end)
end
