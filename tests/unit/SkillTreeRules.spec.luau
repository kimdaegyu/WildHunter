--!strict

local SkillTreeRules = require("../../src/ReplicatedStorage/Shared/Rules/SkillTreeRules")

local function node(
	id: number,
	weaponType: string,
	statType: string,
	valuePerRank: number,
	maxRank: number,
	prereqNodeId: number,
	costType: string,
	baseCost: number,
	costGrowth: number
): any
	return {
		id = id,
		weaponType = weaponType,
		statType = statType,
		valuePerRank = valuePerRank,
		maxRank = maxRank,
		prereqNodeId = prereqNodeId,
		costType = costType,
		baseCost = baseCost,
		costGrowth = costGrowth,
	}
end

local function starterNodes(): { [number]: any }
	return {
		[1] = node(1, "All", "DamagePct", 0.06, 5, 0, "SkillPoint", 1, 1),
		[2] = node(2, "All", "AttackSpeedPct", 0.05, 5, 0, "SkillPoint", 1, 1),
		[3] = node(3, "All", "ChargeTimeReducePct", 0.06, 5, 2, "SkillPoint", 1, 1),
		[4] = node(4, "All", "DodgeCooldownReducePct", 0.06, 5, 0, "SkillPoint", 1, 1),
		[5] = node(5, "All", "CriRateAdd", 0.02, 5, 1, "SkillPoint", 1, 1),
		[6] = node(6, "All", "GaugeGainPct", 0.08, 5, 2, "SkillPoint", 1, 1),
		[7] = node(7, "Greatsword", "ChargeTimeReducePct", 0.08, 3, 3, "SkillPoint", 1, 1),
		[8] = node(8, "Hammer", "DamagePct", 0.08, 3, 1, "SkillPoint", 1, 1),
		[9] = node(9, "DualBlades", "AttackSpeedPct", 0.07, 3, 2, "SkillPoint", 1, 1),
		[10] = node(10, "Staff", "GaugeGainPct", 0.12, 3, 6, "SkillPoint", 1, 1),
		[20] = node(20, "All", "DamagePct", 10, 5, 0, "Gold", 10, 1.5),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("rounds upgrade cost and keeps a minimum of 1 when base cost is positive", function()
		local cheap = node(1, "All", "DamagePct", 0.1, 5, 0, "SkillPoint", 0.4, 1)
		assert.equal(SkillTreeRules.getUpgradeCost(cheap, 0), 1)
		local growing = node(1, "All", "DamagePct", 0.1, 5, 0, "Gold", 10, 1.5)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 0), 10)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 1), 15)
		assert.equal(SkillTreeRules.getUpgradeCost(growing, 2), 23)
		local free = node(1, "All", "DamagePct", 0.1, 1, 0, "Gold", 0, 1)
		assert.equal(SkillTreeRules.getUpgradeCost(free, 0), 0)
	end)

	t.test("cannot buy QuickCharge before SwiftHands", function()
		local nodes = starterNodes()
		local state = { skillPoints = 5, gold = 0, ranks = {} }
		local ok, reason = SkillTreeRules.canUpgrade(state, nodes, 3)
		assert.falsy(ok)
		assert.equal(reason, "MissingPrerequisite")

		local bought, nextState = SkillTreeRules.upgrade(state, nodes, 2)
		assert.truthy(bought)
		assert.equal(nextState.ranks[2], 1)
		assert.equal(nextState.skillPoints, 4)
		assert.equal(state.skillPoints, 5, "caller state is unchanged")
		assert.equal(state.ranks[2], nil)

		local ready, readyReason = SkillTreeRules.canUpgrade(nextState, nodes, 3)
		assert.truthy(ready)
		assert.equal(readyReason, nil)
		local chained, after = SkillTreeRules.upgrade(nextState, nodes, 3)
		assert.truthy(chained)
		assert.equal(after.ranks[3], 1)
		assert.equal(after.ranks[2], 1)
		assert.equal(nextState.ranks[3], nil)
	end)

	t.test("rejects unknown nodes, max rank, and missing currency", function()
		local nodes = starterNodes()
		local broke = { skillPoints = 0, gold = 0, ranks = {} }
		local unknownOk, unknownReason = SkillTreeRules.canUpgrade(broke, nodes, 99)
		assert.falsy(unknownOk)
		assert.equal(unknownReason, "UnknownNode")

		local pointsOk, pointsReason = SkillTreeRules.canUpgrade(broke, nodes, 1)
		assert.falsy(pointsOk)
		assert.equal(pointsReason, "InsufficientSkillPoints")

		local noGold = { skillPoints = 5, gold = 9, ranks = {} }
		local goldOk, goldReason = SkillTreeRules.canUpgrade(noGold, nodes, 20)
		assert.falsy(goldOk)
		assert.equal(goldReason, "InsufficientGold")

		local paid, afterGold = SkillTreeRules.upgrade({ skillPoints = 5, gold = 10, ranks = {} }, nodes, 20)
		assert.truthy(paid)
		assert.equal(afterGold.gold, 0)
		assert.equal(afterGold.skillPoints, 5)
		assert.equal(afterGold.ranks[20], 1)

		local maxed = { skillPoints = 5, gold = 0, ranks = { [1] = 5 } }
		local maxOk, maxReason = SkillTreeRules.canUpgrade(maxed, nodes, 1)
		assert.falsy(maxOk)
		assert.equal(maxReason, "MaxRank")
	end)

	t.test("GreatswordFocus does not buff Staff and sums All plus the equipped weapon", function()
		local nodes = starterNodes()
		local ranks = { [1] = 2, [7] = 3, [8] = 3 }
		local greatsword = SkillTreeRules.computeModifiers(ranks, nodes, "Greatsword")
		local staff = SkillTreeRules.computeModifiers(ranks, nodes, "Staff")
		local hammer = SkillTreeRules.computeModifiers(ranks, nodes, "Hammer")
		assert.near(greatsword.chargeTimeMult, 1 - 0.24)
		assert.near(staff.chargeTimeMult, 1)
		assert.near(greatsword.damageMult, 1.12)
		assert.near(staff.damageMult, 1.12)
		assert.near(hammer.damageMult, 1.12 + 0.24)
		assert.equal(ranks[7], 3, "ranks table is unchanged")
	end)

	t.test("clamps charge time, dodge cooldown, and attack speed multipliers", function()
		local nodes = {
			[1] = node(1, "All", "ChargeTimeReducePct", 1, 5, 0, "SkillPoint", 1, 1),
			[2] = node(2, "All", "DodgeCooldownReducePct", 1, 5, 0, "SkillPoint", 1, 1),
			[3] = node(3, "All", "AttackSpeedPct", -1, 5, 0, "SkillPoint", 1, 1),
		}
		local mods = SkillTreeRules.computeModifiers({ [1] = 5, [2] = 5, [3] = 5 }, nodes, "Staff")
		assert.equal(mods.chargeTimeMult, 0.25)
		assert.equal(mods.dodgeCooldownMult, 0.30)
		assert.equal(mods.attackSpeedMult, 0.5)
	end)

	t.test("empty ranks leave combat modifiers at identity", function()
		local mods = SkillTreeRules.computeModifiers({}, starterNodes(), "DualBlades")
		assert.equal(mods.attackSpeedMult, 1)
		assert.equal(mods.chargeTimeMult, 1)
		assert.equal(mods.damageMult, 1)
		assert.equal(mods.dodgeCooldownMult, 1)
		assert.equal(mods.criRateAdd, 0)
		assert.equal(mods.gaugeGainMult, 1)
	end)
end
