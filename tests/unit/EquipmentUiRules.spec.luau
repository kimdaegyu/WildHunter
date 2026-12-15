--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local EquipmentUiRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentUiRules")

return function(t: any)
	local assert = t.assert

	local function stage(statKey: EquipmentAffixRules.StagedStatKey, points: number)
		return EquipmentAffixRules.resolveStageSummary(statKey, points)
	end

	t.test("builds seven stage rows in canonical order with every badge state and pips", function()
		assert.deepEqual(EquipmentUiRules.STAGED_ORDER, {
			"Focus",
			"MoveSpeed",
			"EvadeDistance",
			"EnergyGain",
			"SkillHealBonus",
			"EnclosureGoldRate",
			"DummyMasteryRate",
		})

		local empty = EquipmentUiRules.buildStageRows(nil)
		assert.equal(#empty, 7)
		assert.equal(empty[1].statKey, "Focus")
		assert.equal(empty[1].status, "Inactive")
		assert.equal(empty[1].maxLevel, 3)
		assert.equal(empty[1].effectiveLevel, 0)
		assert.equal(empty[1].totalPoints, 0)
		assert.equal(empty[1].excessPoints, 0)
		assert.equal(empty[1].effectValue, 0)
		assert.equal(empty[1].maxPerkActive, false)
		assert.equal(empty[1].pipsText, "□ □ □")
		assert.equal(empty[6].statKey, "EnclosureGoldRate")
		assert.equal(empty[6].maxLevel, 5)
		assert.equal(empty[6].pipsText, "□ □ □ □ □")
		assert.equal(empty[7].statKey, "DummyMasteryRate")
		assert.equal(empty[7].status, "Inactive")

		local rows = EquipmentUiRules.buildStageRows({
			MoveSpeed = stage("MoveSpeed", 2),
			EnergyGain = stage("EnergyGain", 3),
			EnclosureGoldRate = stage("EnclosureGoldRate", 8),
		})
		assert.equal(#rows, 7)
		for index, statKey in EquipmentUiRules.STAGED_ORDER do
			assert.equal(rows[index].statKey, statKey)
		end

		assert.equal(rows[1].status, "Inactive")
		assert.equal(rows[1].pipsText, "□ □ □")

		assert.equal(rows[2].status, "Growing")
		assert.equal(rows[2].effectiveLevel, 2)
		assert.equal(rows[2].maxLevel, 3)
		assert.equal(rows[2].excessPoints, 0)
		assert.equal(rows[2].maxPerkActive, false)
		assert.equal(rows[2].pipsText, "■ ■ □")

		assert.equal(rows[3].status, "Inactive")
		assert.equal(rows[4].status, "Max")
		assert.equal(rows[4].effectiveLevel, 3)
		assert.equal(rows[4].maxLevel, 3)
		assert.equal(rows[4].excessPoints, 0)
		assert.equal(rows[4].maxPerkActive, true)
		assert.equal(rows[4].effectValue, 0.45)
		assert.equal(rows[4].pipsText, "■ ■ ■")

		assert.equal(rows[5].status, "Inactive")
		assert.equal(rows[6].status, "Excess")
		assert.equal(rows[6].effectiveLevel, 5)
		assert.equal(rows[6].maxLevel, 5)
		assert.equal(rows[6].totalPoints, 8)
		assert.equal(rows[6].excessPoints, 3)
		assert.equal(rows[6].effectValue, 0.50)
		assert.equal(rows[6].maxPerkActive, true)
		assert.equal(rows[6].pipsText, "■ ■ ■ ■ ■")
		assert.equal(rows[7].status, "Inactive")
	end)

	t.test("formats continuous attack, hp, defense DR, and the crit cap badge", function()
		local summary = EquipmentUiRules.formatContinuousSummary({
			damage = 2500,
			hp = 48,
			criRate = 0.80,
			partBreakMult = 1,
			stunMult = 1,
			critDamageAdd = 0,
			dodgeCooldownReduceAdd = 0,
			activeSets = {},
			defense = 250,
			defenseDmgMult = 0.5,
			stages = {},
		}, nil)
		assert.equal(summary.attackText, BigNumberRules.format(2500))
		assert.equal(summary.maxHpText, BigNumberRules.format(48))
		assert.equal(summary.defenseText, BigNumberRules.format(250))
		assert.equal(summary.defenseDrPctText, "50.0%")
		assert.equal(summary.critRatePctText, "80.0%")
		assert.equal(summary.critCapped, true)

		local low = EquipmentUiRules.formatContinuousSummary({
			damage = 15,
			hp = 200,
			criRate = 0.05,
			partBreakMult = 1,
			stunMult = 1,
			critDamageAdd = 0,
			dodgeCooldownReduceAdd = 0,
			activeSets = {},
			defense = 0,
			defenseDmgMult = 1,
			stages = {},
		}, 0.80)
		assert.equal(low.attackText, "15")
		assert.equal(low.maxHpText, "200")
		assert.equal(low.defenseText, "0")
		assert.equal(low.defenseDrPctText, "0.0%")
		assert.equal(low.critRatePctText, "5.0%")
		assert.equal(low.critCapped, false)

		local boundary = EquipmentUiRules.formatContinuousSummary({
			damage = 0,
			hp = 0,
			criRate = 0.50,
			partBreakMult = 1,
			stunMult = 1,
			critDamageAdd = 0,
			dodgeCooldownReduceAdd = 0,
			activeSets = {},
			defense = 750,
			defenseDmgMult = 0.25,
			stages = {},
		}, 0.50)
		assert.equal(boundary.defenseDrPctText, "75.0%")
		assert.equal(boundary.critRatePctText, "50.0%")
		assert.equal(boundary.critCapped, true)

		local underCap = EquipmentUiRules.formatContinuousSummary({
			damage = 0,
			hp = 0,
			criRate = 0.499,
			partBreakMult = 1,
			stunMult = 1,
			critDamageAdd = 0,
			dodgeCooldownReduceAdd = 0,
			activeSets = {},
			defense = 0,
			defenseDmgMult = 2,
			stages = {},
		}, 0.50)
		assert.equal(underCap.critCapped, false)
		assert.equal(underCap.defenseDrPctText, "0.0%")

		local missing = EquipmentUiRules.formatContinuousSummary(nil, nil)
		assert.equal(missing.attackText, "0")
		assert.equal(missing.maxHpText, "0")
		assert.equal(missing.defenseText, "0")
		assert.equal(missing.defenseDrPctText, "0.0%")
		assert.equal(missing.critRatePctText, "0.0%")
		assert.equal(missing.critCapped, false)
	end)

	t.test("sorts affixes Fixed, then continuous, then staged without mutating the input", function()
		local input = {
			{ statKey = "Focus", value = 1, isFixed = false },
			{ statKey = "AttackPower", value = 10, isFixed = false },
			{ statKey = "CritRate", value = 0.05, isFixed = true },
			{ statKey = "Defense", value = 20, isFixed = false },
			{ statKey = "AttackPower", value = 30, isFixed = false },
			{ statKey = "MoveSpeed", value = 2, isFixed = true },
			{ statKey = "MaxHP", value = 40, isFixed = false },
		}
		local before = {}
		for index, entry in input do
			before[index] = {
				statKey = entry.statKey,
				value = entry.value,
				isFixed = entry.isFixed,
			}
		end

		local lines = EquipmentUiRules.sortAffixesForTooltip(input)
		assert.equal(#input, #before)
		for index, entry in input do
			assert.equal(entry.statKey, before[index].statKey)
			assert.equal(entry.value, before[index].value)
			assert.equal(entry.isFixed, before[index].isFixed)
		end
		assert.truthy(lines ~= input)

		assert.equal(#lines, 7)
		assert.equal(lines[1].statKey, "CritRate")
		assert.equal(lines[1].kind, "Fixed")
		assert.equal(lines[1].isFixed, true)
		assert.equal(lines[1].isPercent, true)
		assert.equal(lines[2].statKey, "MoveSpeed")
		assert.equal(lines[2].kind, "Fixed")
		assert.equal(lines[2].isPercent, false)

		assert.equal(lines[3].statKey, "AttackPower")
		assert.equal(lines[3].value, 30)
		assert.equal(lines[3].kind, "RandomContinuous")
		assert.equal(lines[4].statKey, "AttackPower")
		assert.equal(lines[4].value, 10)
		assert.equal(lines[4].kind, "RandomContinuous")
		assert.equal(lines[5].statKey, "MaxHP")
		assert.equal(lines[5].kind, "RandomContinuous")
		assert.equal(lines[6].statKey, "Defense")
		assert.equal(lines[6].kind, "RandomContinuous")
		assert.equal(lines[6].isPercent, false)

		assert.equal(lines[7].statKey, "Focus")
		assert.equal(lines[7].kind, "Staged")
		assert.equal(lines[7].isFixed, false)
		assert.equal(lines[7].isPercent, false)

		assert.equal(#EquipmentUiRules.sortAffixesForTooltip(nil), 0)
		assert.equal(#EquipmentUiRules.sortAffixesForTooltip({}), 0)
	end)

	t.test("classifies all twelve skill-tree stat types into E, R, and utility", function()
		local skill1 = { "Skill1Unlock", "Skill1MoveDistPct", "Skill1CooldownReducePct", "Skill1DamagePct" }
		local skill2 = { "Skill2Unlock", "Skill2RangePct", "Skill2CooldownReducePct", "Skill2DamagePct" }
		local utility = { "DodgeCooldownReducePct", "PartBreakPct", "StunPct", "MagicFindPct" }
		for _, statType in skill1 do
			assert.equal(EquipmentUiRules.classifySkillBranch(statType), "Skill1")
		end
		for _, statType in skill2 do
			assert.equal(EquipmentUiRules.classifySkillBranch(statType), "Skill2")
		end
		for _, statType in utility do
			assert.equal(EquipmentUiRules.classifySkillBranch(statType), "Utility")
		end
		assert.equal(EquipmentUiRules.classifySkillBranch("AttackPower"), "Utility")
		assert.equal(EquipmentUiRules.classifySkillBranch(""), "Utility")
	end)

	local function sameField(actual: any, expected: any)
		if type(actual) == "number" and type(expected) == "number" and actual ~= actual and expected ~= expected then
			return
		end
		assert.equal(actual, expected)
	end

	local function snapshotRows(rows: { any }): { any }
		local copy = {}
		for index, row in rows do
			if type(row) == "table" then
				local fields = {}
				for key, value in row do
					fields[key] = value
				end
				copy[index] = fields
			else
				copy[index] = row
			end
		end
		return copy
	end

	t.test("hides a non-positive shield and formats a positive TempShield against MaxHP * ratio", function()
		local hidden = {
			visible = false,
			amount = 0,
			displayText = "0",
			fillRatio = 0,
		}
		assert.deepEqual(EquipmentUiRules.computeShieldHudState(nil, 100, 0.25), hidden)
		local invalid = { "12", false, {}, 0, -4, 0 / 0, math.huge, -math.huge }
		for _, value in invalid do
			assert.deepEqual(EquipmentUiRules.computeShieldHudState(value, 100, 0.25), hidden)
		end
		assert.equal(EquipmentUiRules.computeShieldHudState(10, 0, 0.25).visible, true)
		assert.equal(EquipmentUiRules.computeShieldHudState(10, -50, math.huge).visible, true)
		assert.equal(EquipmentUiRules.computeShieldHudState(10, 0 / 0, 0).visible, true)

		local quarter = EquipmentUiRules.computeShieldHudState(10, 100, nil)
		assert.equal(quarter.visible, true)
		assert.equal(quarter.amount, 10)
		assert.equal(quarter.displayText, "10")
		assert.near(quarter.fillRatio, 10 / 25, 1e-9)

		local full = EquipmentUiRules.computeShieldHudState(25, 100, 0.25)
		assert.equal(full.displayText, BigNumberRules.format(25))
		assert.near(full.fillRatio, 1, 1e-9)

		local clamped = EquipmentUiRules.computeShieldHudState(50, 100, 0.25)
		assert.equal(clamped.amount, 50)
		assert.equal(clamped.displayText, "50")
		assert.near(clamped.fillRatio, 1, 1e-9)

		local rounded = EquipmentUiRules.computeShieldHudState(999.6, 10000, 0.25)
		assert.equal(rounded.visible, true)
		assert.equal(rounded.amount, 999.6)
		assert.equal(rounded.displayText, BigNumberRules.format(1000))
		assert.equal(rounded.displayText, "1K")
		assert.near(rounded.fillRatio, 999.6 / 2500, 1e-9)

		local tiny = EquipmentUiRules.computeShieldHudState(0.4, 100, 0.25)
		assert.equal(tiny.visible, true)
		assert.equal(tiny.displayText, "1")
		assert.near(tiny.fillRatio, 0.4 / 25, 1e-9)

		local customRatio = EquipmentUiRules.computeShieldHudState(50, 200, 0.5)
		assert.near(customRatio.fillRatio, 0.5, 1e-9)
		assert.equal(customRatio.displayText, "50")

		local defaultRatio = EquipmentUiRules.computeShieldHudState(50, 200, nil)
		assert.near(defaultRatio.fillRatio, 1, 1e-9)

		local fallbackHp = EquipmentUiRules.computeShieldHudState(25, nil, nil)
		assert.equal(fallbackHp.displayText, "25")
		assert.near(fallbackHp.fillRatio, 1, 1e-9)

		local tinyCap = EquipmentUiRules.computeShieldHudState(0.5, 100, 0.001)
		assert.near(tinyCap.fillRatio, 0.5, 1e-9)
		assert.equal(tinyCap.displayText, "1")
	end)

	t.test("extracts dropped gear by grade without duplicating a legacy accessory or mutating inputs", function()
		local dropped = {
			{ category = "Weapon", templateId = 1001, gradeId = 4, nameKey = "Weapon.A", uid = "w" },
			{ category = "Armor", templateId = 2001, gradeId = 4, nameKey = "" },
			"bad",
			{ category = "Ring", templateId = 1, gradeId = 5 },
			{ category = "Accessory", templateId = 1.5, gradeId = 5 },
			{ category = "Accessory", templateId = 0, gradeId = 5 },
			{ category = "Accessory", templateId = 3001, gradeId = 0 / 0 },
			{ category = "Accessory", templateId = 3008, gradeId = 9.2, nameKey = "Accessory.Charm" },
			{ category = "Weapon", templateId = 1004, gradeId = 0.2 },
			{ category = "Armor", templateId = 2002, gradeId = 2.9, nameKey = "Armor.B" },
		}
		local legacy = { templateId = 3010, gradeId = 5, nameKey = "Accessory.Legacy", uid = "legacy" }
		local droppedBefore = snapshotRows(dropped)
		local legacyBefore = snapshotRows({ legacy })[1]

		local entries = EquipmentUiRules.extractGearDropEntries(dropped, legacy)
		assert.equal(#entries, 5)
		assert.truthy(entries[1] ~= dropped[8])
		assert.equal(entries[1].category, "Accessory")
		assert.equal(entries[1].templateId, 3008)
		assert.equal(entries[1].gradeId, 5)
		assert.equal(entries[1].nameKey, "Accessory.Charm")
		assert.equal(entries[2].category, "Weapon")
		assert.equal(entries[2].templateId, 1001)
		assert.equal(entries[2].gradeId, 4)
		assert.equal(entries[2].nameKey, "Weapon.A")
		assert.equal(entries[3].category, "Armor")
		assert.equal(entries[3].templateId, 2001)
		assert.equal(entries[3].gradeId, 4)
		assert.equal(entries[3].nameKey, nil)
		assert.equal(entries[4].category, "Armor")
		assert.equal(entries[4].templateId, 2002)
		assert.equal(entries[4].gradeId, 2)
		assert.equal(entries[4].nameKey, "Armor.B")
		assert.equal(entries[5].category, "Weapon")
		assert.equal(entries[5].templateId, 1004)
		assert.equal(entries[5].gradeId, 1)
		assert.equal(entries[5].nameKey, nil)

		assert.equal(#dropped, #droppedBefore)
		for index, row in dropped do
			local before = droppedBefore[index]
			if type(row) == "table" then
				sameField(row.category, before.category)
				sameField(row.templateId, before.templateId)
				sameField(row.gradeId, before.gradeId)
				sameField(row.nameKey, before.nameKey)
				sameField(row.uid, before.uid)
			else
				assert.equal(row, before)
			end
		end
		assert.equal(legacy.templateId, legacyBefore.templateId)
		assert.equal(legacy.gradeId, legacyBefore.gradeId)
		assert.equal(legacy.nameKey, legacyBefore.nameKey)
		assert.equal(legacy.uid, legacyBefore.uid)
		assert.equal(legacy.category, nil)
		dropped[1].gradeId = 1
		legacy.templateId = 1
		assert.equal(entries[2].gradeId, 4)
		assert.equal(entries[2].templateId, 1001)

		local ignored = EquipmentUiRules.extractGearDropEntries({
			{ category = "Weapon", templateId = 1001, gradeId = 2 },
		}, { templateId = 3010, gradeId = 5, nameKey = "Accessory.Legacy" })
		assert.equal(#ignored, 1)
		assert.equal(ignored[1].category, "Weapon")
		assert.equal(ignored[1].templateId, 1001)
		assert.equal(ignored[1].gradeId, 2)

		local sameAccessory = {
			{ category = "Accessory", templateId = 3001, gradeId = 3, nameKey = "Accessory.Same" },
		}
		local duplicated = EquipmentUiRules.extractGearDropEntries(sameAccessory, {
			templateId = 3001,
			gradeId = 3,
			nameKey = "Accessory.Same",
		})
		assert.equal(#duplicated, 1)
		assert.truthy(duplicated[1] ~= sameAccessory[1])
		assert.equal(duplicated[1].templateId, 3001)

		local fromLegacy = EquipmentUiRules.extractGearDropEntries(nil, {
			templateId = 3004,
			gradeId = 2.2,
			nameKey = "Accessory.Fallback",
		})
		assert.equal(#fromLegacy, 1)
		assert.equal(fromLegacy[1].category, "Accessory")
		assert.equal(fromLegacy[1].templateId, 3004)
		assert.equal(fromLegacy[1].gradeId, 2)
		assert.equal(fromLegacy[1].nameKey, "Accessory.Fallback")
		assert.truthy(fromLegacy[1] ~= nil)

		local fromEmpty = EquipmentUiRules.extractGearDropEntries({}, {
			templateId = 3005,
			gradeId = 1,
		})
		assert.equal(#fromEmpty, 1)
		assert.equal(fromEmpty[1].category, "Accessory")
		assert.equal(fromEmpty[1].templateId, 3005)
		assert.equal(fromEmpty[1].gradeId, 1)
		assert.equal(fromEmpty[1].nameKey, nil)

		local fromMalformed = EquipmentUiRules.extractGearDropEntries({
			{ category = "Weapon" },
			"nope",
		}, { templateId = 8, gradeId = 4 })
		assert.equal(#fromMalformed, 1)
		assert.equal(fromMalformed[1].templateId, 8)
		assert.equal(fromMalformed[1].gradeId, 4)

		assert.equal(#EquipmentUiRules.extractGearDropEntries(nil, nil), 0)
		assert.equal(#EquipmentUiRules.extractGearDropEntries({}, {}), 0)
		assert.equal(#EquipmentUiRules.extractGearDropEntries("gear", { templateId = 0, gradeId = 3 }), 0)
		assert.equal(#EquipmentUiRules.extractGearDropEntries(nil, { templateId = 4, gradeId = math.huge }), 0)
	end)

	t.test("highlights Epic+ field loot or a full equipment bag", function()
		local common = {
			{ category = "Weapon" :: "Weapon", templateId = 1, gradeId = 1 },
			{ category = "Armor" :: "Armor", templateId = 2, gradeId = 2 },
		}
		local rareOnly, rareGrade = EquipmentUiRules.shouldHighlightFieldLoot(common, false, nil)
		assert.equal(rareOnly, false)
		assert.equal(rareGrade, 2)
		local rareBag, rareBagGrade = EquipmentUiRules.shouldHighlightFieldLoot(common, true, 3)
		assert.equal(rareBag, true)
		assert.equal(rareBagGrade, 2)

		local epic = {
			{ category = "Accessory" :: "Accessory", templateId = 3, gradeId = 3 },
			{ category = "Weapon" :: "Weapon", templateId = 4, gradeId = 1 },
		}
		local epicDrop, epicGrade = EquipmentUiRules.shouldHighlightFieldLoot(epic, false, nil)
		assert.equal(epicDrop, true)
		assert.equal(epicGrade, 3)
		local mythic, mythicGrade = EquipmentUiRules.shouldHighlightFieldLoot({
			{ category = "Armor" :: "Armor", templateId = 5, gradeId = 5 },
		}, nil, 3)
		assert.equal(mythic, true)
		assert.equal(mythicGrade, 5)

		local emptyFull, emptyGrade = EquipmentUiRules.shouldHighlightFieldLoot({}, true, nil)
		assert.equal(emptyFull, true)
		assert.equal(emptyGrade, 0)
		local emptyQuiet, quietGrade = EquipmentUiRules.shouldHighlightFieldLoot({}, false, nil)
		assert.equal(emptyQuiet, false)
		assert.equal(quietGrade, 0)
		local stringFull, stringGrade = EquipmentUiRules.shouldHighlightFieldLoot(common, "true", 3)
		assert.equal(stringFull, false)
		assert.equal(stringGrade, 2)

		local belowLegend, belowGrade = EquipmentUiRules.shouldHighlightFieldLoot(epic, false, 4)
		assert.equal(belowLegend, false)
		assert.equal(belowGrade, 3)
		local atLegend, legendGrade = EquipmentUiRules.shouldHighlightFieldLoot({
			{ category = "Weapon" :: "Weapon", templateId = 6, gradeId = 4 },
		}, false, 4)
		assert.equal(atLegend, true)
		assert.equal(legendGrade, 4)

		local clampedLow, lowGrade = EquipmentUiRules.shouldHighlightFieldLoot(common, false, 0)
		assert.equal(clampedLow, true)
		assert.equal(lowGrade, 2)
		local clampedHigh, highGrade = EquipmentUiRules.shouldHighlightFieldLoot(epic, false, 9)
		assert.equal(clampedHigh, false)
		assert.equal(highGrade, 3)
		local fractional, fractionalGrade = EquipmentUiRules.shouldHighlightFieldLoot(common, false, 2.5)
		assert.equal(fractional, false)
		assert.equal(fractionalGrade, 2)
		local missingEntries, missingGrade = EquipmentUiRules.shouldHighlightFieldLoot(nil :: any, false, nil)
		assert.equal(missingEntries, false)
		assert.equal(missingGrade, 0)
	end)
end
