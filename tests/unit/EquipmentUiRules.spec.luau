--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local EquipmentAffixRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentAffixRules")
local EquipmentUiRules = require("../../src/ReplicatedStorage/Shared/Rules/EquipmentUiRules")

return function(t: any)
	local assert = t.assert

	local function stage(statKey: EquipmentAffixRules.StagedStatKey, points: number)
		return EquipmentAffixRules.resolveStageSummary(statKey, points)
	end

	t.test("builds eight stage rows in canonical order with every badge state and pips", function()
		assert.deepEqual(EquipmentUiRules.STAGED_ORDER, {
			"Focus",
			"MoveSpeed",
			"EvadeDistance",
			"EnergyGain",
			"SkillHealBonus",
			"EnclosureGoldRate",
			"DummyMasteryRate",
			"MythicDropDouble",
		})

		local empty = EquipmentUiRules.buildStageRows(nil)
		assert.equal(#empty, 8)
		assert.equal(empty[1].statKey, "Focus")
		assert.equal(empty[1].status, "Inactive")
		assert.equal(empty[1].maxLevel, 5)
		assert.equal(empty[1].effectiveLevel, 0)
		assert.equal(empty[1].totalPoints, 0)
		assert.equal(empty[1].excessPoints, 0)
		assert.equal(empty[1].effectValue, 0)
		assert.equal(empty[1].maxPerkActive, false)
		assert.equal(empty[1].pipsText, "□ □ □ □ □")
		assert.equal(empty[6].statKey, "EnclosureGoldRate")
		assert.equal(empty[6].maxLevel, 5)
		assert.equal(empty[6].pipsText, "□ □ □ □ □")
		assert.equal(empty[7].statKey, "DummyMasteryRate")
		assert.equal(empty[7].status, "Inactive")
		assert.equal(empty[8].statKey, "MythicDropDouble")
		assert.equal(empty[8].status, "Inactive")
		assert.equal(empty[8].maxLevel, 1)
		assert.equal(empty[8].effectiveLevel, 0)
		assert.equal(empty[8].pipsText, "□")

		local rows = EquipmentUiRules.buildStageRows({
			MoveSpeed = stage("MoveSpeed", 2),
			EnergyGain = stage("EnergyGain", 3),
			EnclosureGoldRate = stage("EnclosureGoldRate", 8),
			MythicDropDouble = stage("MythicDropDouble", 2),
		})
		assert.equal(#rows, 8)
		for index, statKey in EquipmentUiRules.STAGED_ORDER do
			assert.equal(rows[index].statKey, statKey)
		end

		assert.equal(rows[1].status, "Inactive")
		assert.equal(rows[1].pipsText, "□ □ □ □ □")

		assert.equal(rows[2].status, "Growing")
		assert.equal(rows[2].effectiveLevel, 2)
		assert.equal(rows[2].maxLevel, 5)
		assert.equal(rows[2].excessPoints, 0)
		assert.equal(rows[2].maxPerkActive, false)
		assert.equal(rows[2].pipsText, "■ ■ □ □ □")

		assert.equal(rows[3].status, "Inactive")
		assert.equal(rows[4].status, "Growing")
		assert.equal(rows[4].effectiveLevel, 3)
		assert.equal(rows[4].maxLevel, 5)
		assert.equal(rows[4].excessPoints, 0)
		assert.equal(rows[4].maxPerkActive, false)
		assert.equal(rows[4].effectValue, 0.27)
		assert.equal(rows[4].pipsText, "■ ■ ■ □ □")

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
		assert.equal(rows[8].statKey, "MythicDropDouble")
		assert.equal(rows[8].status, "Excess")
		assert.equal(rows[8].effectiveLevel, 1)
		assert.equal(rows[8].maxLevel, 1)
		assert.equal(rows[8].totalPoints, 2)
		assert.equal(rows[8].excessPoints, 1)
		assert.equal(rows[8].effectValue, 2)
		assert.equal(rows[8].maxPerkActive, true)
		assert.equal(rows[8].pipsText, "■")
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

	t.test("classifies skill-tree stat types into core, E, R, and utility", function()
		local core = { "BaseDamagePct", "BaseHPPct" }
		local skill1 = { "Skill1Unlock", "Skill1MoveDistPct", "Skill1CooldownReducePct", "Skill1DamagePct" }
		local skill2 = { "Skill2Unlock", "Skill2RangePct", "Skill2CooldownReducePct", "Skill2DamagePct" }
		local utility = { "DodgeCooldownReducePct", "PartBreakPct", "StunPct", "MagicFindPct" }
		for _, statType in core do
			assert.equal(EquipmentUiRules.classifySkillBranch(statType), "Core")
		end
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

	local function line(statKey: string, value: number, isFixed: boolean): EquipmentAffixRules.AffixEntry
		return {
			statKey = statKey :: EquipmentAffixRules.EquipmentStatKey,
			value = value,
			isFixed = isFixed,
		}
	end

	local function gear(
		uid: string,
		category: EquipmentUiRules.GearCategory,
		slot: string,
		gradeId: number,
		affixes: { EquipmentAffixRules.AffixEntry },
		tier: number?,
		setId: number?
	): EquipmentUiRules.GearSummaryItem
		return {
			uid = uid,
			category = category,
			templateId = 1,
			slot = slot,
			gradeId = gradeId,
			tier = tier,
			setId = setId,
			affixes = affixes,
		}
	end

	local function findRow(
		rows: { EquipmentUiRules.InlineAffixDiffRow },
		statKey: string
	): EquipmentUiRules.InlineAffixDiffRow?
		for _, row in rows do
			if row.statKey == statKey then
				return row
			end
		end
		return nil
	end

	local function findSet(
		changes: { EquipmentUiRules.SetDeltaPreview },
		setId: number
	): EquipmentUiRules.SetDeltaPreview?
		for _, change in changes do
			if change.setId == setId then
				return change
			end
		end
		return nil
	end

	t.test("resolves compare slots for weapons, armor, charms, and both rings", function()
		local weapon = gear("w", "Weapon", "Head", 1, {}, nil, nil)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(weapon, {}, nil), "Weapon")

		local head = gear("h", "Armor", "Head", 2, {}, nil, 11)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(head, {}, nil), "Head")
		local charm = gear("c", "Accessory", "Charm", 4, {}, nil, nil)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(charm, {}, nil), "Charm")
		local earring = gear("e", "Accessory", "Earring", 2, {}, nil, nil)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(earring, {}, nil), "Earring")

		local ring = gear("bag", "Accessory", "Ring", 5, { line("AttackPower", 99, true) }, 1, nil)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(ring, {}, nil), "RingL")
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = gear("left", "Accessory", "Ring", 1, {}, nil, nil),
			}, nil),
			"RingR"
		)
		assert.equal(EquipmentUiRules.resolveCompareTargetSlot(ring, {}, "RingR"), "RingR")
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = nil,
				RingR = gear("right", "Accessory", "Ring", 5, {}, nil, nil),
			}, "RingR"),
			"RingR"
		)

		local lowGradeLeft = gear("left", "Accessory", "Ring", 2, { line("AttackPower", 500, true) }, nil, nil)
		local highGradeRight = gear("right", "Accessory", "Ring", 4, { line("AttackPower", 1, true) }, nil, nil)
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = lowGradeLeft,
				RingR = highGradeRight,
			}, nil),
			"RingL"
		)
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = lowGradeLeft,
				RingR = highGradeRight,
			}, "RingR"),
			"RingR"
		)

		local tiedLeft = gear("left", "Accessory", "Ring", 3, {
			line("AttackPower", 10, true),
			line("AttackPower", 5, false),
		}, nil, nil)
		local tiedRight = gear("right", "Accessory", "Ring", 3, { line("AttackPower", 20, true) }, nil, nil)
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = tiedLeft,
				RingR = tiedRight,
			}, nil),
			"RingL"
		)

		local equalRight = gear("right", "Accessory", "Ring", 3, { line("AttackPower", 15, true) }, nil, nil)
		assert.equal(
			EquipmentUiRules.resolveCompareTargetSlot(ring, {
				RingL = tiedLeft,
				RingR = equalRight,
			}, nil),
			"RingR"
		)
		assert.equal(lowGradeLeft.gradeId, 2)
		assert.equal(tiedLeft.affixes[1].value, 10)
	end)

	t.test("diffs continuous up down and same rows, lost affixes, and staged level changes", function()
		local candidate = gear("next", "Weapon", "Weapon", 4, {
			line("CritRate", 0.10, true),
			line("MythicDropDouble", 1, true),
			line("AttackPower", 30, false),
			line("AttackPower", 9, false),
			line("MaxHP", 15, false),
			line("Focus", 3, false),
		}, 2, nil)
		local equipped = gear("worn", "Weapon", "Weapon", 2, {
			line("CritRate", 0.10, true),
			line("AttackPower", 20, false),
			line("Defense", 12, false),
			line("Focus", 1, false),
		}, 1, nil)
		local beforeAffix = candidate.affixes[3].value
		local diff = EquipmentUiRules.computeInlineDiff(candidate, { Weapon = equipped }, {
			Focus = stage("Focus", 5),
			MythicDropDouble = stage("MythicDropDouble", 0),
		}, nil, nil)

		assert.equal(diff.targetSlot, "Weapon")
		assert.equal(diff.compareEquippedUid, "worn")
		assert.equal(diff.isSameItem, false)
		assert.equal(#diff.setChanges, 0)
		assert.equal(candidate.affixes[3].value, beforeAffix)
		assert.deepEqual({
			diff.rows[1].statKey,
			diff.rows[2].statKey,
			diff.rows[3].statKey,
			diff.rows[4].statKey,
			diff.rows[5].statKey,
			diff.rows[6].statKey,
		}, {
			"CritRate",
			"MythicDropDouble",
			"AttackPower",
			"MaxHP",
			"Defense",
			"Focus",
		})

		local crit = findRow(diff.rows, "CritRate")
		assert.truthy(crit)
		assert.equal(crit.direction, "Same")
		assert.equal(crit.delta, 0)
		assert.equal(crit.candidateValue, 0.10)
		assert.equal(crit.equippedValue, 0.10)
		assert.equal(crit.isPercent, true)
		assert.equal(crit.isFixed, true)
		assert.equal(crit.isStaged, false)
		assert.equal(crit.stageAfterLv, nil)

		local attack = findRow(diff.rows, "AttackPower")
		assert.truthy(attack)
		assert.equal(attack.candidateValue, 39)
		assert.equal(attack.equippedValue, 20)
		assert.equal(attack.delta, 19)
		assert.equal(attack.direction, "Up")
		assert.equal(attack.isFixed, false)
		assert.equal(attack.isPercent, false)

		local hp = findRow(diff.rows, "MaxHP")
		assert.truthy(hp)
		assert.equal(hp.candidateValue, 15)
		assert.equal(hp.equippedValue, 0)
		assert.equal(hp.delta, 15)
		assert.equal(hp.direction, "Up")

		local defense = findRow(diff.rows, "Defense")
		assert.truthy(defense)
		assert.equal(defense.candidateValue, 0)
		assert.equal(defense.equippedValue, 12)
		assert.equal(defense.delta, -12)
		assert.equal(defense.direction, "Down")

		local focus = findRow(diff.rows, "Focus")
		assert.truthy(focus)
		assert.equal(focus.isStaged, true)
		assert.equal(focus.candidateValue, 3)
		assert.equal(focus.equippedValue, 1)
		assert.equal(focus.delta, 2)
		assert.equal(focus.direction, "Up")
		assert.equal(focus.stageBeforeLv, 5)
		assert.equal(focus.stageAfterLv, 5)
		assert.equal(focus.stageMaxLv, 5)
		assert.equal(focus.stageAfterExcess, 2)

		local mythic = findRow(diff.rows, "MythicDropDouble")
		assert.truthy(mythic)
		assert.equal(mythic.isFixed, true)
		assert.equal(mythic.isStaged, true)
		assert.equal(mythic.direction, "Up")
		assert.equal(mythic.delta, 1)
		assert.equal(mythic.stageBeforeLv, 0)
		assert.equal(mythic.stageAfterLv, 1)
		assert.equal(mythic.stageMaxLv, 1)
		assert.equal(mythic.stageAfterExcess, 0)

		local same = EquipmentUiRules.computeInlineDiff(equipped, { Weapon = equipped }, {
			Focus = stage("Focus", 1),
		}, nil, nil)
		assert.equal(same.isSameItem, true)
		assert.equal(same.compareEquippedUid, "worn")
		for _, row in same.rows do
			assert.equal(row.direction, "Same")
			assert.equal(row.delta, 0)
		end
		local sameFocus = findRow(same.rows, "Focus")
		assert.truthy(sameFocus)
		assert.equal(sameFocus.stageBeforeLv, 1)
		assert.equal(sameFocus.stageAfterLv, 1)
		assert.equal(sameFocus.stageAfterExcess, 0)
	end)

	t.test("previews armor set gains and losses across 2-piece and 4-piece thresholds", function()
		local deferred = EquipmentUiRules.computeInlineDiff(
			gear("bone", "Armor", "Head", 4, { line("MaxHP", 40, true) }, 2, 22),
			{
				Head = gear("ash", "Armor", "Head", 3, { line("MaxHP", 20, true) }, 1, 11),
			},
			nil,
			{ [11] = 4, [22] = 3 },
			nil
		)
		assert.equal(#deferred.setChanges, 0)

		local swap = EquipmentUiRules.computeInlineDiff(
			gear("bone", "Armor", "Head", 4, { line("MaxHP", 40, true) }, 2, 22),
			{
				Head = gear("ash", "Armor", "Head", 3, { line("MaxHP", 20, true) }, 1, 11),
			},
			nil,
			{ [11] = 4, [22] = 3 },
			nil,
			true
		)
		assert.equal(swap.targetSlot, "Head")
		assert.equal(#swap.setChanges, 2)
		local gained = findSet(swap.setChanges, 22)
		local lost = findSet(swap.setChanges, 11)
		assert.truthy(gained)
		assert.truthy(lost)
		assert.equal(swap.setChanges[1].setId, 22)
		assert.equal(gained.beforeCount, 3)
		assert.equal(gained.afterCount, 4)
		assert.equal(gained.tierChange, "Gain4")
		assert.equal(lost.beforeCount, 4)
		assert.equal(lost.afterCount, 3)
		assert.equal(lost.tierChange, "Lose4")

		local gain2 = EquipmentUiRules.computeInlineDiff(
			gear("new", "Armor", "Feet", 2, {}, 1, 44),
			{},
			nil,
			{ [44] = 1 },
			nil,
			true
		)
		assert.equal(#gain2.setChanges, 1)
		assert.equal(gain2.setChanges[1].beforeCount, 1)
		assert.equal(gain2.setChanges[1].afterCount, 2)
		assert.equal(gain2.setChanges[1].tierChange, "Gain2")

		local lose2 = EquipmentUiRules.computeInlineDiff(gear("other", "Armor", "Legs", 1, {}, 1, 99), {
			Legs = gear("old", "Armor", "Legs", 2, {}, 1, 33),
		}, nil, { [33] = 2 }, nil, true)
		assert.equal(#lose2.setChanges, 2)
		local dropped = findSet(lose2.setChanges, 33)
		local added = findSet(lose2.setChanges, 99)
		assert.truthy(dropped)
		assert.truthy(added)
		assert.equal(dropped.tierChange, "Lose2")
		assert.equal(dropped.beforeCount, 2)
		assert.equal(dropped.afterCount, 1)
		assert.equal(added.tierChange, "None")
		assert.equal(added.beforeCount, 0)
		assert.equal(added.afterCount, 1)

		local held = EquipmentUiRules.computeInlineDiff(gear("same-set", "Armor", "Torso", 3, {}, 1, 11), {
			Torso = gear("worn-set", "Armor", "Torso", 2, {}, 1, 11),
		}, nil, { [11] = 4 }, nil, true)
		assert.equal(#held.setChanges, 1)
		assert.equal(held.setChanges[1].beforeCount, 4)
		assert.equal(held.setChanges[1].afterCount, 4)
		assert.equal(held.setChanges[1].tierChange, "None")

		local complete = EquipmentUiRules.computeInlineDiff(gear("finish", "Armor", "Hands", 5, {}, 3, 22), {
			Hands = gear("stray", "Armor", "Hands", 1, {}, 1, 55),
		}, nil, { [11] = 4, [22] = 3, [55] = 1 }, nil, true)
		local finished = findSet(complete.setChanges, 22)
		local stray = findSet(complete.setChanges, 55)
		assert.truthy(finished)
		assert.truthy(stray)
		assert.equal(finished.tierChange, "Gain4")
		assert.equal(finished.afterCount, 4)
		assert.equal(stray.tierChange, "None")
		assert.equal(stray.afterCount, 0)
		assert.equal(findSet(complete.setChanges, 11), nil)

		local weaponSet = EquipmentUiRules.computeInlineDiff(
			gear("w", "Weapon", "Weapon", 5, {}, 1, 11),
			{},
			nil,
			{ [11] = 3 },
			nil
		)
		assert.equal(#weaponSet.setChanges, 0)
	end)

	t.test("picks a deterministic best loadout with two distinct rings and uid tie-breaks", function()
		local function ids(list: { EquipmentUiRules.GearSummaryItem }): { string }
			local copy = {}
			for index, item in list do
				copy[index] = item.uid
			end
			return copy
		end

		local weapons = {
			gear("w-low", "Weapon", "Weapon", 4, { line("AttackPower", 999, true), line("MaxHP", 1, false) }, 9, nil),
			gear("w-tier", "Weapon", "Weapon", 5, { line("AttackPower", 1, true), line("MaxHP", 500, false) }, 2, nil),
			gear("w-atk", "Weapon", "Weapon", 5, { line("AttackPower", 40, true) }, 1, nil),
		}
		local armors = {
			gear("head-b", "Armor", "Head", 3, { line("MaxHP", 10, true), line("AttackPower", 500, false) }, 1, 1),
			gear("head-a", "Armor", "Head", 3, { line("MaxHP", 10, true), line("AttackPower", 1, false) }, 1, 1),
			gear("head-hp", "Armor", "Head", 3, { line("MaxHP", 40, true), line("AttackPower", 1, false) }, 1, 1),
			gear("feet", "Armor", "Feet", 2, { line("MaxHP", 8, true) }, 1, 2),
		}
		local accessories = {
			gear("ring-z", "Accessory", "Ring", 4, { line("AttackPower", 100, true) }, 9, nil),
			gear("ring-b", "Accessory", "Ring", 5, { line("AttackPower", 20, true) }, 1, nil),
			gear("ring-b", "Accessory", "Ring", 1, { line("AttackPower", 1, true) }, 1, nil),
			gear("ring-a", "Accessory", "Ring", 5, { line("AttackPower", 10, true) }, 1, nil),
			gear("neck", "Accessory", "Necklace", 3, { line("AttackPower", 12, true) }, 1, nil),
			gear("ear-b", "Accessory", "Earring", 4, { line("AttackPower", 5, true) }, 1, nil),
			gear("ear-a", "Accessory", "Earring", 4, { line("AttackPower", 5, true) }, 1, nil),
			gear("charm-b", "Accessory", "Charm", 4, {
				line("EnclosureGoldRate", 2, true),
				line("DummyMasteryRate", 2, true),
			}, 1, nil),
			gear("charm-a", "Accessory", "Charm", 5, {
				line("EnclosureGoldRate", 2, true),
				line("MythicDropDouble", 1, true),
			}, 1, nil),
		}
		local weaponOrder = ids(weapons)
		local best = EquipmentUiRules.pickBestLoadoutUids(weapons, armors, accessories)
		assert.deepEqual(ids(weapons), weaponOrder)
		assert.equal(best.weaponUid, "w-tier")
		assert.equal(best.armorBySlot.Head, "head-hp")
		assert.equal(best.armorBySlot.Feet, "feet")
		assert.equal(best.armorBySlot.Torso, nil)
		assert.equal(best.accessoryBySlot.RingL, "ring-b")
		assert.equal(best.accessoryBySlot.RingR, "ring-a")
		assert.equal(best.accessoryBySlot.Necklace, "neck")
		assert.equal(best.accessoryBySlot.Earring, "ear-a")
		assert.equal(best.accessoryBySlot.Charm, "charm-a")

		local tiedHeads = {
			gear("head-b", "Armor", "Head", 3, { line("MaxHP", 10, true) }, 1, nil),
			gear("head-a", "Armor", "Head", 3, { line("MaxHP", 10, true) }, 1, nil),
		}
		local tied = EquipmentUiRules.pickBestLoadoutUids({}, tiedHeads, {
			gear("only-ring", "Accessory", "Ring", 2, { line("AttackPower", 4, true) }, 1, nil),
		})
		assert.equal(tied.weaponUid, nil)
		assert.equal(tied.armorBySlot.Head, "head-a")
		assert.equal(tied.accessoryBySlot.RingL, "only-ring")
		assert.equal(tied.accessoryBySlot.RingR, nil)
		assert.equal(tied.accessoryBySlot.Charm, nil)

		local reversed = EquipmentUiRules.pickBestLoadoutUids({
			weapons[3],
			weapons[1],
			weapons[2],
		}, {
			armors[2],
			armors[4],
			armors[1],
			armors[3],
		}, {
			accessories[4],
			accessories[1],
			accessories[3],
			accessories[2],
		})
		assert.equal(reversed.weaponUid, "w-tier")
		assert.equal(reversed.armorBySlot.Head, "head-hp")
		assert.equal(reversed.accessoryBySlot.RingL, "ring-b")
		assert.equal(reversed.accessoryBySlot.RingR, "ring-a")

		local greatsword = gear("gs", "Weapon", "Weapon", 3, { line("AttackPower", 10, true) }, 1, nil)
		greatsword.weaponType = "Greatsword"
		local hammer = gear("ham", "Weapon", "Weapon", 5, { line("AttackPower", 500, true) }, 9, nil)
		hammer.weaponType = "Hammer"
		local kept = EquipmentUiRules.pickBestLoadoutUids({ hammer, greatsword }, {}, {}, "Greatsword")
		assert.equal(kept.weaponUid, "gs")
		local open = EquipmentUiRules.pickBestLoadoutUids({ hammer, greatsword }, {}, {}, nil)
		assert.equal(open.weaponUid, "ham")
		local unmatched = EquipmentUiRules.pickBestLoadoutUids({ hammer, greatsword }, {}, {}, "Staff")
		assert.equal(unmatched.weaponUid, "ham")
	end)

	t.test("resolves B1..B12 slot lock state, item level tags, DummyExpRate, and quick-equip upgrades", function()
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("Weapon"), nil)
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("Charm"), nil)
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("Head"), 1)
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("Torso"), 2)
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("Necklace"), 9)
		assert.equal(EquipmentUiRules.getSlotUnlockFloor("RingR"), 12)

		local freshHead = EquipmentUiRules.getSlotLockState("Head", 0)
		assert.equal(freshHead.locked, false)
		local freshTorso = EquipmentUiRules.getSlotLockState("Torso", 0)
		assert.equal(freshTorso.locked, true)
		assert.equal(freshTorso.unlockFloor, 2)
		local clearedB1Torso = EquipmentUiRules.getSlotLockState("Torso", 1)
		assert.equal(clearedB1Torso.locked, false)
		local lockedRingR = EquipmentUiRules.getSlotLockState("RingR", 10)
		assert.equal(lockedRingR.locked, true)
		assert.equal(lockedRingR.unlockFloor, 12)
		local unlockedRingR = EquipmentUiRules.getSlotLockState("RingR", 11)
		assert.equal(unlockedRingR.locked, false)

		assert.equal(EquipmentUiRules.formatItemLevelTag(nil), "Lv.1")
		assert.equal(EquipmentUiRules.formatItemLevelTag(0), "Lv.1")
		assert.equal(EquipmentUiRules.formatItemLevelTag(27), "Lv.27")
		assert.equal(EquipmentUiRules.formatItemLevelTag(150), "Lv.99")

		assert.equal(EquipmentUiRules.formatDummyExpRate(0), "")
		assert.equal(EquipmentUiRules.formatDummyExpRate(-5), "")
		assert.equal(EquipmentUiRules.formatDummyExpRate(1500), "+1.5K/s")

		local w1 = gear("w1", "Weapon", "Weapon", 1, { line("AttackPower", 10, true) }, 1, nil)
		local torso = gear("t1", "Armor", "Torso", 3, { line("MaxHP", 50, true) }, 1, nil)
		-- Locked Torso slot must not trigger quick-equip upgrade prompt at highestClearedFloor = 0
		assert.equal(EquipmentUiRules.hasBetterGearUpgrade({ w1 }, { torso }, {}, "w1", {}, {}, 0, nil), false)
		-- Once B1 is cleared (highestClearedFloor = 1), Torso unlocks and triggers quick-equip upgrade
		assert.equal(EquipmentUiRules.hasBetterGearUpgrade({ w1 }, { torso }, {}, "w1", {}, {}, 1, nil), true)

		-- Quick-equip floating Auto Best toast hides inside the boss zone or while modal is open
		assert.equal(EquipmentUiRules.shouldShowQuickEquipToast(true, false, false), true)
		assert.equal(EquipmentUiRules.shouldShowQuickEquipToast(true, false, nil), true)
		assert.equal(EquipmentUiRules.shouldShowQuickEquipToast(true, false, true), false)
		assert.equal(EquipmentUiRules.shouldShowQuickEquipToast(true, true, false), false)
		assert.equal(EquipmentUiRules.shouldShowQuickEquipToast(false, false, false), false)
	end)
end
