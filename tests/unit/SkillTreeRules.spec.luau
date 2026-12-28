--!strict

local SkillTreeRules = require("../../src/ReplicatedStorage/Shared/Rules/SkillTreeRules")

local EQUIPMENT_STATS = {
	AttackPower = true,
	CritRate = true,
	Focus = true,
	MaxHP = true,
	Defense = true,
	MoveSpeed = true,
	EvadeDistance = true,
	EnergyGain = true,
	SkillHealBonus = true,
	EnclosureGoldRate = true,
	DummyMasteryRate = true,
}

local function node(
	id: number,
	weaponType: string,
	statType: string,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number,
	costType: string,
	baseCost: number,
	costGrowth: number,
	unlockHunterLv: number?
): any
	return {
		id = id,
		weaponType = weaponType,
		statType = statType,
		valuePerRank = valuePerRank,
		maxRank = maxRank,
		prereqNodeId = prereqNodeId,
		unlockHunterLv = unlockHunterLv,
		costType = costType,
		baseCost = baseCost,
		costGrowth = costGrowth,
	}
end

local function starterNodes(): { [number]: any }
	return {
		[1] = node(1, "All", "Skill1Unlock", 1, 1, 0, "SkillPoint", 1, 1, 2),
		[2] = node(2, "All", "Skill1MoveDistPct", 0.06, 5, 1, "SkillPoint", 1, 1, 2),
		[3] = node(3, "All", "Skill1CooldownReducePct", 0.06, 5, 1, "SkillPoint", 1, 1, 3),
		[4] = node(4, "All", "Skill1DamagePct", 0.10, 5, 1, "SkillPoint", 1, 1, 3),
		[5] = node(5, "All", "Skill2Unlock", 1, 1, 0, "SkillPoint", 1, 1, 4),
		[6] = node(6, "All", "Skill2RangePct", 0.05, 5, 5, "SkillPoint", 1, 1, 4),
		[9] = node(9, "All", "DodgeCooldownReducePct", 0.06, 5, 0, "SkillPoint", 1, 1, 1),
		[20] = node(20, "All", "MagicFindPct", 10, 5, 0, "Gold", 10, 1.5, 1),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("rounds upgrade cost and keeps a minimum of 1 when base cost is positive", function()
		local cheap = node(1, "All", "Skill1DamagePct", 0.1, 5, 0, "SkillPoint", 0.4, 1, 1)
		assert.equal(SkillTreeRules.getUpgradeCost(cheap, 0), 1)
		local growing = node(1, "All", "Skill1DamagePct", 0.1, 5, 0, "Gold", 10, 1.5, 1)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 0), 10)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 1), 15)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 2), 23)
		local free = node(1, "All", "Skill1DamagePct", 0.1, 1, 0, "Gold", 0, 1, 1)
		assert.equal(SkillTreeRules.getUpgradeCost(free, 0), 0)
	end)

	t.test("gates Skill1 at hunter level 2 and Skill2 at hunter level 4", function()
		local nodes = starterNodes()
		local low = { hunterLevel = 1, skillPoints = 5, gold = 0, ranks = {} }
		local skill1Ok, skill1Reason = SkillTreeRules.canUpgrade(low, nodes, 1)
		assert.falsy(skill1Ok)
		assert.equal(skill1Reason, "HunterLevelTooLow")
		local almost, almostReason = SkillTreeRules.canUpgrade({
			hunterLevel = 3,
			skillPoints = 5,
			gold = 0,
			ranks = {},
		}, nodes, 5)
		assert.falsy(almost)
		assert.equal(almostReason, "HunterLevelTooLow")

		local ready, readyReason = SkillTreeRules.canUpgrade({
			hunterLevel = 2,
			skillPoints = 5,
			gold = 0,
			ranks = {},
		}, nodes, 1)
		assert.truthy(ready)
		assert.equal(readyReason, nil)
		local bought, nextState = SkillTreeRules.upgrade({
			hunterLevel = 2,
			skillPoints = 5,
			gold = 0,
			ranks = {},
		}, nodes, 1)
		assert.truthy(bought)
		assert.equal(nextState.hunterLevel, 2)
		assert.equal(nextState.ranks[1], 1)
		assert.equal(nextState.skillPoints, 4)
		assert.equal(low.skillPoints, 5, "caller state is unchanged")
		assert.equal(low.ranks[1], nil)

		local skill2, skill2State = SkillTreeRules.upgrade({
			hunterLevel = 4,
			skillPoints = 1,
			gold = 0,
			ranks = {},
		}, nodes, 5)
		assert.truthy(skill2)
		assert.equal(skill2State.ranks[5], 1)
		assert.equal(skill2State.skillPoints, 0)
	end)

	t.test("requires Skill1Unlock before Skill1MoveDist", function()
		local nodes = starterNodes()
		local state = { hunterLevel = 4, skillPoints = 5, gold = 0, ranks = {} }
		local ok, reason = SkillTreeRules.canUpgrade(state, nodes, 2)
		assert.falsy(ok)
		assert.equal(reason, "MissingPrerequisite")

		local bought, nextState = SkillTreeRules.upgrade(state, nodes, 1)
		assert.truthy(bought)
		assert.equal(nextState.ranks[1], 1)
		assert.equal(state.ranks[1], nil)
		local ready, readyReason = SkillTreeRules.canUpgrade(nextState, nodes, 2)
		assert.truthy(ready)
		assert.equal(readyReason, nil)
		local chained, after = SkillTreeRules.upgrade(nextState, nodes, 2)
		assert.truthy(chained)
		assert.equal(after.ranks[2], 1)
		assert.equal(after.ranks[1], 1)
		assert.equal(nextState.ranks[2], nil)
	end)

	t.test("rejects unknown nodes, max rank, and missing currency", function()
		local nodes = starterNodes()
		local broke = { hunterLevel = 4, skillPoints = 0, gold = 0, ranks = {} }
		local unknownOk, unknownReason = SkillTreeRules.canUpgrade(broke, nodes, 99)
		assert.falsy(unknownOk)
		assert.equal(unknownReason, "UnknownNode")

		local pointsOk, pointsReason = SkillTreeRules.canUpgrade(broke, nodes, 1)
		assert.falsy(pointsOk)
		assert.equal(pointsReason, "InsufficientSkillPoints")

		local noGold = { hunterLevel = 4, skillPoints = 5, gold = 9, ranks = {} }
		local goldOk, goldReason = SkillTreeRules.canUpgrade(noGold, nodes, 20)
		assert.falsy(goldOk)
		assert.equal(goldReason, "InsufficientGold")

		local paid, afterGold = SkillTreeRules.upgrade({
			hunterLevel = 4,
			skillPoints = 5,
			gold = 10,
			ranks = {},
		}, nodes, 20)
		assert.truthy(paid)
		assert.equal(afterGold.gold, 0)
		assert.equal(afterGold.skillPoints, 5)
		assert.equal(afterGold.ranks[20], 1)
		assert.equal(afterGold.hunterLevel, 4)

		local maxed = { hunterLevel = 1, skillPoints = 5, gold = 0, ranks = { [1] = 1 } }
		local maxOk, maxReason = SkillTreeRules.canUpgrade(maxed, nodes, 1)
		assert.falsy(maxOk)
		assert.equal(maxReason, "MaxRank")
	end)

	t.test("omitted hunter level defaults to 1 and omitted unlock level defaults to 1", function()
		local nodes = {
			[1] = node(1, "All", "DodgeCooldownReducePct", 0.06, 5, 0, "SkillPoint", 1, 1, nil),
		}
		local blocked, reason = SkillTreeRules.canUpgrade({ skillPoints = 1, gold = 0, ranks = {} }, starterNodes(), 1)
		assert.falsy(blocked)
		assert.equal(reason, "HunterLevelTooLow")
		local allowed, allowedReason = SkillTreeRules.canUpgrade({ skillPoints = 1, gold = 0, ranks = {} }, nodes, 1)
		assert.truthy(allowed)
		assert.equal(allowedReason, nil)
	end)

	t.test("applies All nodes to every weapon and ignores a different weapon branch", function()
		local nodes = {
			[1] = node(1, "All", "Skill1DamagePct", 0.10, 5, 0, "SkillPoint", 1, 1, 1),
			[2] = node(2, "Greatsword", "Skill1MoveDistPct", 0.06, 5, 0, "SkillPoint", 1, 1, 1),
		}
		local ranks = { [1] = 2, [2] = 5 }
		local greatsword = SkillTreeRules.computeModifiers(ranks, nodes, "Greatsword")
		local staff = SkillTreeRules.computeModifiers(ranks, nodes, "Staff")
		assert.near(greatsword.skill1DamageMult, 1.2)
		assert.near(greatsword.skill1MoveDistMult, 1.30)
		assert.near(staff.skill1DamageMult, 1.2)
		assert.equal(staff.skill1MoveDistMult, 1)
		assert.equal(ranks[2], 5, "ranks table is unchanged")
	end)

	t.test("clamps cooldown, dash distance, cleave range, and dodge cooldown", function()
		local nodes = {
			[1] = node(1, "All", "Skill1CooldownReducePct", 1, 5, 0, "SkillPoint", 1, 1, 1),
			[2] = node(2, "All", "Skill1MoveDistPct", 1, 5, 0, "SkillPoint", 1, 1, 1),
			[3] = node(3, "All", "Skill2RangePct", 1, 5, 0, "SkillPoint", 1, 1, 1),
			[4] = node(4, "All", "DodgeCooldownReducePct", 1, 5, 0, "SkillPoint", 1, 1, 1),
			[5] = node(5, "All", "Skill1DamagePct", 5, 5, 0, "SkillPoint", 1, 1, 1),
			[6] = node(6, "All", "Skill2DamagePct", -1, 5, 0, "SkillPoint", 1, 1, 1),
		}
		local mods = SkillTreeRules.computeModifiers({
			[1] = 5,
			[2] = 5,
			[3] = 5,
			[4] = 5,
			[5] = 5,
			[6] = 5,
		}, nodes, "Staff")
		assert.equal(mods.skill1CooldownMult, 0.65)
		assert.equal(mods.skill1MoveDistMult, 1.35)
		assert.equal(mods.skill2RangeMult, 1.30)
		assert.equal(mods.dodgeCooldownMult, 0.30)
		assert.equal(mods.skill1DamageMult, 2)
		assert.equal(mods.skill2DamageMult, 1)
	end)

	t.test("sheet-sized ranks stay inside the caps and do not touch the 11 equipment stats", function()
		local nodes = starterNodes()
		nodes[6] = node(6, "All", "Skill2RangePct", 0.05, 5, 0, "SkillPoint", 1, 1, 1)
		nodes[7] = node(7, "All", "Skill2CooldownReducePct", 0.06, 5, 0, "SkillPoint", 1, 1, 1)
		nodes[8] = node(8, "All", "PartBreakPct", 0.08, 5, 0, "SkillPoint", 1, 1, 1)
		nodes[10] = node(10, "All", "StunPct", 0.08, 5, 0, "SkillPoint", 1, 1, 1)
		nodes[11] = node(11, "All", "MagicFindPct", 0.10, 5, 0, "SkillPoint", 1, 1, 1)
		nodes[12] = node(12, "All", "AttackPower", 0.5, 5, 0, "SkillPoint", 1, 1, 1)
		local ranks = {
			[1] = 1,
			[2] = 5,
			[3] = 5,
			[4] = 5,
			[5] = 1,
			[6] = 5,
			[7] = 5,
			[8] = 5,
			[9] = 5,
			[10] = 5,
			[11] = 5,
			[12] = 5,
		}
		local mods = SkillTreeRules.computeModifiers(ranks, nodes, "Hammer")
		assert.equal(mods.skill1Unlocked, true)
		assert.equal(mods.skill2Unlocked, true)
		assert.near(mods.skill1MoveDistMult, 1.30)
		assert.truthy(mods.skill1MoveDistMult <= 1.35)
		assert.near(mods.skill1CooldownMult, 0.70)
		assert.truthy(mods.skill1CooldownMult >= 0.65)
		assert.near(mods.skill2RangeMult, 1.25)
		assert.truthy(mods.skill2RangeMult <= 1.30)
		assert.near(mods.skill2CooldownMult, 0.70)
		assert.near(mods.skill1DamageMult, 1.50)
		assert.near(mods.partBreakMult, 1.40)
		assert.near(mods.stunMult, 1.40)
		assert.equal(mods.magicFindBonus, 0)
		assert.equal(mods.attackSpeedMult, 1)
		assert.equal(mods.chargeTimeMult, 1)
		assert.equal(mods.damageMult, 1)
		assert.equal(mods.criRateAdd, 0)
		assert.equal(mods.gaugeGainMult, 1)
		for statName in EQUIPMENT_STATS do
			assert.equal((mods :: any)[statName], nil, statName)
		end
		assert.equal((mods :: any).AttackPower, nil)
	end)

	t.test("empty ranks leave combat modifiers at identity and skills locked", function()
		local mods = SkillTreeRules.computeModifiers({}, starterNodes(), "DualBlades")
		assert.equal(mods.attackSpeedMult, 1)
		assert.equal(mods.chargeTimeMult, 1)
		assert.equal(mods.damageMult, 1)
		assert.equal(mods.dodgeCooldownMult, 1)
		assert.equal(mods.criRateAdd, 0)
		assert.equal(mods.gaugeGainMult, 1)
		assert.equal(mods.skill1Unlocked, false)
		assert.equal(mods.skill2Unlocked, false)
		assert.equal(mods.skill1MoveDistMult, 1)
		assert.equal(mods.skill1CooldownMult, 1)
		assert.equal(mods.skill1DamageMult, 1)
		assert.equal(mods.skill2RangeMult, 1)
		assert.equal(mods.skill2CooldownMult, 1)
		assert.equal(mods.skill2DamageMult, 1)
		assert.equal(mods.partBreakMult, 1)
		assert.equal(mods.stunMult, 1)
		assert.equal(mods.magicFindBonus, 0)
		assert.equal(mods.hpMult, 1)
		assert.equal(mods.baseDamagePct, 0)
		assert.equal(mods.baseHpPct, 0)
	end)

	t.test("auto-unlocks skill 1 at level 5 and skill 2 at level 10", function()
		assert.equal(SkillTreeRules.SKILL1_UNLOCK_LEVEL, 5)
		assert.equal(SkillTreeRules.SKILL2_UNLOCK_LEVEL, 10)
		local nodes = {
			[13] = node(13, "All", "BaseDamagePct", 0.01, 10, 0, "SkillPoint", 1, 1, 1),
			[15] = node(15, "All", "BaseDamagePct", 0.025, 10, 0, "SkillPoint", 1, 1, 35),
			[14] = node(14, "All", "BaseHPPct", 0.01, 10, 0, "SkillPoint", 1, 1, 1),
			[16] = node(16, "All", "BaseHPPct", 0.025, 10, 0, "SkillPoint", 1, 1, 35),
		}
		local below = SkillTreeRules.computeModifiers({}, nodes, "Greatsword", 4)
		assert.equal(below.skill1Unlocked, false)
		assert.equal(below.skill2Unlocked, false)
		assert.equal(below.damageMult, 1)
		local skill1 = SkillTreeRules.computeModifiers({}, nodes, "Staff", 5)
		assert.equal(skill1.skill1Unlocked, true)
		assert.equal(skill1.skill2Unlocked, false)
		local skill2 =
			SkillTreeRules.computeModifiers({ [13] = 10, [15] = 10, [14] = 10, [16] = 10 }, nodes, "Hammer", 10)
		assert.equal(skill2.skill1Unlocked, true)
		assert.equal(skill2.skill2Unlocked, true)
		assert.near(skill2.baseDamagePct, 0.35, 1e-9)
		assert.near(skill2.baseHpPct, 0.35, 1e-9)
		assert.near(skill2.damageMult, 1.35, 1e-9)
		assert.near(skill2.hpMult, 1.35, 1e-9)
		assert.equal(skill2.magicFindBonus, 0)
		local legacy = SkillTreeRules.computeModifiers({ [1] = 1 }, starterNodes(), "DualBlades")
		assert.equal(legacy.skill1Unlocked, true)
		assert.equal(legacy.skill2Unlocked, false)
	end)

	t.test("reconciles deleted nodes, clamps ranks, and refunds points to the earned total", function()
		local nodes = {
			[4] = node(4, "All", "Skill1DamagePct", 0.06, 10, 0, "SkillPoint", 1, 1, 5),
			[13] = node(13, "All", "BaseDamagePct", 0.01, 10, 0, "SkillPoint", 1, 1, 1),
			[16] = node(16, "All", "BaseHPPct", 0.025, 10, 0, "SkillPoint", 1, 1, 35),
		}
		local reconciled = SkillTreeRules.reconcileRanks({
			[1] = 1,
			[5] = 1,
			[12] = 3,
			[13] = 12,
			[4] = 2,
			[16] = 10,
			[9] = 0,
		}, nodes, 10, 10)
		assert.equal(reconciled.changed, true)
		assert.equal(reconciled.ranks[1], nil)
		assert.equal(reconciled.ranks[5], nil)
		assert.equal(reconciled.ranks[12], nil)
		assert.equal(reconciled.ranks[16], nil)
		assert.equal(reconciled.ranks[13], 8)
		assert.equal(reconciled.ranks[4], 2)
		assert.equal(reconciled.spentPoints, 10)
		assert.equal(reconciled.remainingPoints, 0)
		assert.equal(reconciled.spentPoints + reconciled.remainingPoints, 10)
	end)

	t.test("rejects illegal snapshots and resets every rank", function()
		local nodes = {
			[2] = node(2, "All", "Skill1MoveDistPct", 0.035, 10, 13, "SkillPoint", 1, 1, 5),
			[13] = node(13, "All", "BaseDamagePct", 0.01, 10, 0, "SkillPoint", 1, 1, 1),
		}
		local payloadOk, payloadReason = SkillTreeRules.applySnapshot(5, 5, nodes, nil :: any)
		assert.equal(payloadOk, false)
		assert.equal(payloadReason, "InvalidPayload")
		local unknownOk, unknownReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [1] = 1 })
		assert.equal(unknownOk, false)
		assert.equal(unknownReason, "UnknownNode")
		local negativeOk, negativeReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = -1 })
		assert.equal(negativeOk, false)
		assert.equal(negativeReason, "InvalidRank")
		local floatOk, floatReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = 1.5 })
		assert.equal(floatOk, false)
		assert.equal(floatReason, "InvalidRank")
		local nanOk, nanReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = 0 / 0 })
		assert.equal(nanOk, false)
		assert.equal(nanReason, "InvalidRank")
		local infOk, infReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = math.huge })
		assert.equal(infOk, false)
		assert.equal(infReason, "InvalidRank")
		local levelOk, levelReason = SkillTreeRules.applySnapshot(4, 4, nodes, { [2] = 1, [13] = 1 })
		assert.equal(levelOk, false)
		assert.equal(levelReason, "HunterLevelTooLow")
		local maxOk, maxReason = SkillTreeRules.applySnapshot(5, 20, nodes, { [13] = 11 })
		assert.equal(maxOk, false)
		assert.equal(maxReason, "MaxRank")
		local prereqOk, prereqReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [2] = 1 })
		assert.equal(prereqOk, false)
		assert.equal(prereqReason, "MissingPrerequisite")
		local pointsOk, pointsReason = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = 6 })
		assert.equal(pointsOk, false)
		assert.equal(pointsReason, "InsufficientSkillPoints")
		local appliedOk, applied = SkillTreeRules.applySnapshot(5, 5, nodes, { [13] = 2, [2] = 0 })
		assert.equal(appliedOk, true)
		assert.equal(applied.ranks[13], 2)
		assert.equal(applied.ranks[2], nil)
		assert.equal(applied.spentPoints, 2)
		assert.equal(applied.remainingPoints, 3)
		local reset = SkillTreeRules.resetRanks(5)
		assert.equal(next(reset.ranks), nil)
		assert.equal(reset.spentPoints, 0)
		assert.equal(reset.remainingPoints, 5)
		assert.equal(reset.changed, true)
	end)

	t.test("sums Tier 6 and Tier 7 modifiers additively per rank", function()
		local nodes = {
			[17] = node(17, "All", "SpecialDamagePct", 0.05, 10, 0, "SkillPoint", 1, 1, 50),
			[18] = node(18, "All", "KnockdownPct", 0.05, 10, 0, "SkillPoint", 1, 1, 50),
			[19] = node(19, "All", "OverdriveDurationPct", 0.05, 10, 0, "SkillPoint", 1, 1, 50),
			[20] = node(20, "All", "BossDamagePct", 0.03, 10, 0, "SkillPoint", 1, 1, 75),
			[21] = node(21, "All", "CritDamageAdd", 0.03, 10, 0, "SkillPoint", 1, 1, 75),
		}
		local empty = SkillTreeRules.computeModifiers({}, nodes, "Greatsword", 75)
		assert.equal(empty.specialDamagePct, 0)
		assert.equal(empty.knockdownPct, 0)
		assert.equal(empty.overdriveDurationPct, 0)
		assert.equal(empty.bossDamagePct, 0)
		assert.equal(empty.critDamageAdd, 0)
		local ranked = SkillTreeRules.computeModifiers({
			[17] = 2,
			[18] = 4,
			[19] = 1,
			[20] = 5,
			[21] = 3,
		}, nodes, "Staff", 75)
		assert.near(ranked.specialDamagePct, 0.10, 1e-9)
		assert.near(ranked.knockdownPct, 0.20, 1e-9)
		assert.near(ranked.overdriveDurationPct, 0.05, 1e-9)
		assert.near(ranked.bossDamagePct, 0.15, 1e-9)
		assert.near(ranked.critDamageAdd, 0.09, 1e-9)
	end)
end
