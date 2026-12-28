--!strict

local HunterLevelRules = require("../../src/ReplicatedStorage/Shared/Rules/HunterLevelRules")

return function(t: any)
	local assert = t.assert

	local function row(
		level: number,
		requiredExp: number,
		baseHP: number,
		baseDamage: number,
		skillPointsReward: number
	)
		return {
			level = level,
			requiredExp = requiredExp,
			baseHP = baseHP,
			baseDamage = baseDamage,
			skillPointsReward = skillPointsReward,
		}
	end

	local function curve()
		return {
			[1] = row(1, 100, 200, 15, 99),
			[2] = row(2, 165, 245, 21, 5),
			[3] = row(3, 272, 290, 27, 7),
			[4] = row(4, 449, 335, 33, 11),
		}
	end

	t.test("levels up once and grants the destination level's skill points", function()
		local state = { hunterLevel = 1, hunterExp = 0, skillPoints = 4 }
		local result = HunterLevelRules.addExp(state, curve(), 100)
		assert.equal(result.levelsGained, 1)
		assert.equal(result.skillPointsGained, 5)
		assert.equal(result.state.hunterLevel, 2)
		assert.equal(result.state.hunterExp, 0)
		assert.equal(result.state.skillPoints, 9)
		assert.equal(state.hunterLevel, 1)
		assert.equal(state.hunterExp, 0)
		assert.equal(state.skillPoints, 4)
		assert.truthy(result.state ~= state)
	end)

	t.test("keeps leftover experience below the next threshold", function()
		local result = HunterLevelRules.addExp({ hunterLevel = 1, hunterExp = 0, skillPoints = 0 }, curve(), 150)
		assert.equal(result.state.hunterLevel, 2)
		assert.equal(result.state.hunterExp, 50)
		assert.equal(result.skillPointsGained, 5)
	end)

	t.test("jumps multiple levels and sums the destination skill-point rewards", function()
		-- 100 + 165 + 272 = 537 reaches level 4. Rewards are level 2 + 3 + 4 = 5 + 7 + 11.
		local result = HunterLevelRules.addExp({ hunterLevel = 1, hunterExp = 0, skillPoints = 4 }, curve(), 537)
		assert.equal(result.levelsGained, 3)
		assert.equal(result.skillPointsGained, 23)
		assert.equal(result.state.hunterLevel, 4)
		assert.equal(result.state.hunterExp, 0)
		assert.equal(result.state.skillPoints, 27)

		local leftover = HunterLevelRules.addExp({ hunterLevel = 1, hunterExp = 0, skillPoints = 0 }, curve(), 547)
		assert.equal(leftover.state.hunterLevel, 4)
		assert.equal(leftover.state.hunterExp, 10)
		assert.equal(leftover.skillPointsGained, 23)
	end)

	t.test("ignores non-positive and non-finite experience", function()
		local levels = curve()
		local state = { hunterLevel = 2, hunterExp = 12, skillPoints = 3 }
		local nan = 0 / 0
		for _, gained in { 0, -20, nan, math.huge, -math.huge } do
			local result = HunterLevelRules.addExp(state, levels, gained)
			assert.equal(result.levelsGained, 0)
			assert.equal(result.skillPointsGained, 0)
			assert.equal(result.state.hunterLevel, 2)
			assert.equal(result.state.hunterExp, 12)
			assert.equal(result.state.skillPoints, 3)
		end
		assert.equal(state.hunterExp, 12)
	end)

	t.test("keeps leftover experience once the next level does not exist", function()
		local levels = {
			[1] = row(1, 100, 10, 1, 1),
			[2] = row(2, 50, 20, 2, 3),
			[3] = row(3, 999, 30, 3, 8),
		}
		local reached = HunterLevelRules.addExp({ hunterLevel = 1, hunterExp = 0, skillPoints = 0 }, levels, 170)
		assert.equal(reached.levelsGained, 2)
		assert.equal(reached.skillPointsGained, 11)
		assert.equal(reached.state.hunterLevel, 3)
		assert.equal(reached.state.hunterExp, 20)

		local capped = HunterLevelRules.addExp({ hunterLevel = 3, hunterExp = 5, skillPoints = 11 }, levels, 40)
		assert.equal(capped.levelsGained, 0)
		assert.equal(capped.skillPointsGained, 0)
		assert.equal(capped.state.hunterLevel, 3)
		assert.equal(capped.state.hunterExp, 45)
	end)

	t.test("sums earned skill points from level 1 through the floored hunter level", function()
		local levels = {}
		for level = 1, 99 do
			levels[level] = row(level, 10, 10, 1, 1)
		end
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(1, levels), 1)
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(5, levels), 5)
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(99, levels), 99)
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(0, levels), 1)
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(2.9, levels), 2)
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(0 / 0, levels), 1)

		local gapped = {
			[1] = row(1, 10, 10, 1, 4),
			[2] = row(2, 10, 10, 1, 0 / 0),
			[3] = row(3, 10, 10, 1, 9),
		}
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(3, gapped), 4)

		local missing = {
			[1] = row(1, 10, 10, 1, 2),
			[2] = row(2, 10, 10, 1, 3),
			[4] = row(4, 10, 10, 1, 8),
		}
		assert.equal(HunterLevelRules.getTotalEarnedSkillPoints(4, missing), 5)
	end)

	t.test("reads base stats and falls back to level 1", function()
		local levels = curve()
		local hp, damage = HunterLevelRules.getBaseStats(4, levels)
		assert.equal(hp, 335)
		assert.equal(damage, 33)

		local fallbackHp, fallbackDamage = HunterLevelRules.getBaseStats(99, levels)
		assert.equal(fallbackHp, 200)
		assert.equal(fallbackDamage, 15)
		local emptyHp, emptyDamage = HunterLevelRules.getBaseStats(1, {})
		assert.equal(emptyHp, 0)
		assert.equal(emptyDamage, 0)
	end)

	t.test("unlocks content at or above the required hunter level", function()
		assert.truthy(HunterLevelRules.isUnlocked(3, 3))
		assert.truthy(HunterLevelRules.isUnlocked(5, 1))
		assert.falsy(HunterLevelRules.isUnlocked(2, 3))
		assert.truthy(HunterLevelRules.isUnlocked(1, 0))
		assert.truthy(HunterLevelRules.isUnlocked(1, -4))
	end)

	t.test("adds BigNum hunter EXP past 1e17 and rejects NaN or Inf gains", function()
		local levels = {
			[1] = row(1, 1e17, 200, 15, 1),
			[2] = row(2, 2e17, 245, 21, 5),
			[3] = row(3, 1e250, 290, 27, 7),
		}
		local leveled = HunterLevelRules.addExp({ hunterLevel = 1, hunterExp = 0, skillPoints = 0 }, levels, 1e17)
		assert.equal(leveled.levelsGained, 1)
		assert.equal(leveled.state.hunterLevel, 2)
		assert.equal(leveled.state.hunterExp, 0)

		local huge = HunterLevelRules.addExp({ hunterLevel = 3, hunterExp = 1e249, skillPoints = 12 }, levels, 1e249)
		assert.equal(huge.state.hunterLevel, 3)
		assert.truthy(huge.state.hunterExp <= 1e250)
		assert.truthy(huge.state.hunterExp == huge.state.hunterExp)

		local state = { hunterLevel = 2, hunterExp = 12, skillPoints = 3 }
		for _, gained in { 0 / 0, math.huge, -math.huge } do
			local ignored = HunterLevelRules.addExp(state, levels, gained)
			assert.equal(ignored.state.hunterExp, 12)
			assert.equal(ignored.levelsGained, 0)
		end
	end)

	t.test("collects milestone levels crossed from oldLevel exclusive to newLevel inclusive", function()
		assert.truthy(HunterLevelRules.MILESTONE_LEVELS[5])
		assert.truthy(HunterLevelRules.MILESTONE_LEVELS[99])
		assert.equal(HunterLevelRules.MILESTONE_LEVELS[4], nil)
		local crossed = HunterLevelRules.collectReachedMilestones(4, 15)
		assert.equal(#crossed, 3)
		assert.equal(crossed[1], 5)
		assert.equal(crossed[2], 10)
		assert.equal(crossed[3], 15)
		assert.equal(#HunterLevelRules.collectReachedMilestones(5, 5), 0)
		assert.equal(#HunterLevelRules.collectReachedMilestones(98, 99), 1)
		assert.equal(HunterLevelRules.collectReachedMilestones(98, 99)[1], 99)
	end)

	t.test("computes positive base stat deltas across single and multi-level gains", function()
		local levels = {
			[1] = row(1, 606, 200, 15, 1),
			[2] = row(2, 609, 245, 21, 1),
			[5] = row(5, 1750, 380, 39, 1),
		}
		local hp1, dmg1 = HunterLevelRules.getBaseStatDelta(1, 2, levels)
		assert.equal(hp1, 45)
		assert.equal(dmg1, 6)

		local hp4, dmg4 = HunterLevelRules.getBaseStatDelta(1, 5, levels)
		assert.equal(hp4, 180)
		assert.equal(dmg4, 24)

		local hpSame, dmgSame = HunterLevelRules.getBaseStatDelta(2, 2, levels)
		assert.equal(hpSame, 0)
		assert.equal(dmgSame, 0)
	end)
end
