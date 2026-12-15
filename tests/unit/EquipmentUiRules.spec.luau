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
end
