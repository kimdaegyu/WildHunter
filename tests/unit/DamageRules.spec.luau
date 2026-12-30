--!strict

local DamageRules = require("../../src/ReplicatedStorage/Shared/Rules/DamageRules")

return function(t: any)
	local assert = t.assert

	t.test("evades completely when target has active i-frame", function()
		local result = DamageRules.calculateHit({
			baseAttack = 500,
			motionValue = 2.0,
			isCritical = true,
			targetHasIFrame = true,
		})
		assert.truthy(result.evaded, "should evade")
		assert.equal(result.damage, 0)
		assert.falsy(result.isCritical)
	end)

	t.test("applies idle multiplier, weakpoint, critical, and defense mitigation", function()
		-- 100 * 1.2 * 2.0 * 1.5 * 1.5 * (100 / 200) = 270
		local result = DamageRules.calculateHit({
			baseAttack = 100,
			motionValue = 1.2,
			idlePowerMultiplier = 2.0,
			weakPointMultiplier = 1.5,
			isCritical = true,
			critMultiplier = 1.5,
			targetDefense = 100,
		})
		assert.falsy(result.evaded)
		assert.truthy(result.isCritical)
		assert.equal(result.damage, 270)
	end)

	t.test("clamps positive mitigated damage to minimum 1", function()
		local result = DamageRules.calculateHit({
			baseAttack = 1,
			motionValue = 0.1,
			targetDefense = 10000,
		})
		assert.equal(result.damage, 1)
	end)

	t.test("keeps defense constant 100 by default and uses an explicit K of 250", function()
		local legacy = DamageRules.calculateHit({
			baseAttack = 100,
			motionValue = 1,
			targetDefense = 250,
		})
		-- 100 * 100 / (100 + 250) = 28.571 -> 29
		assert.equal(legacy.damage, 29)

		local hunter = DamageRules.calculateHit({
			baseAttack = 100,
			motionValue = 1,
			targetDefense = 250,
			defenseConstant = 250,
		})
		-- 100 * 250 / (250 + 250) = 50
		assert.equal(hunter.damage, 50)
		assert.equal(250 / (250 + 250), 0.5)
	end)

	local function expectNone(input: any)
		local bonus = DamageRules.computeConditionalSkillBonus(input)
		assert.equal(bonus.hpDamageMult, 1.0)
		assert.equal(bonus.partBreakMult, 1.0)
		assert.equal(bonus.bonusTag, "None")
	end

	t.test("Q grants BurstFinisher only inside a burst window", function()
		for _, input in
			{
				{ moveKey = "Special", bossPhase = "KnockedDown" },
				{ moveKey = "Special", bossPhase = "Stunned" },
				{ moveKey = "Special", bossPhase = "Recovery", bossDamageState = "GroggyExpose" },
			} :: { any }
		do
			local bonus = DamageRules.computeConditionalSkillBonus(input)
			assert.equal(bonus.hpDamageMult, 1.35)
			assert.equal(bonus.partBreakMult, 1.0)
			assert.equal(bonus.bonusTag, "BurstFinisher")
		end
		expectNone({ moveKey = "Special", bossPhase = "Recovery", bossDamageState = "Vulnerable" })
		expectNone({ moveKey = "Special", bossPhase = "PartBreak" })
		expectNone({ moveKey = "Special", startDistanceStuds = 30, hitPartId = "Tail" })
	end)

	t.test("E grants GapClose from 12 studs at cast start", function()
		expectNone({ moveKey = "Skill1", startDistanceStuds = 11.9 })
		local bonus = DamageRules.computeConditionalSkillBonus({ moveKey = "Skill1", startDistanceStuds = 12.0 })
		assert.equal(bonus.hpDamageMult, 1.30)
		assert.equal(bonus.partBreakMult, 1.0)
		assert.equal(bonus.bonusTag, "GapClose")
		for _, bad in { 0 / 0, math.huge, -math.huge, -20, "20" } :: { any } do
			expectNone({ moveKey = "Skill1", startDistanceStuds = bad })
		end
		expectNone({ moveKey = "Skill1" })
	end)

	t.test("R doubles part break on an intact tail only", function()
		local bonus = DamageRules.computeConditionalSkillBonus({
			moveKey = "Skill2",
			hitPartId = "Tail",
			partAlreadyBroken = false,
		})
		assert.equal(bonus.hpDamageMult, 1.0)
		assert.equal(bonus.partBreakMult, 2.0)
		assert.equal(bonus.bonusTag, "TailBreaker")
		assert.equal(
			DamageRules.computeConditionalSkillBonus({ moveKey = "Skill2", hitPartId = "Tail" }).partBreakMult,
			2.0
		)
		expectNone({ moveKey = "Skill2", hitPartId = "Tail", partAlreadyBroken = true })
		expectNone({ moveKey = "Skill2", hitPartId = "Tail", partAlreadyBroken = 0 / 0 })
		expectNone({ moveKey = "Skill2", hitPartId = "Head" })
		expectNone({ moveKey = "Skill2" })
	end)

	t.test("normal moves and invalid inputs get no conditional bonus", function()
		expectNone({
			moveKey = "Normal1",
			bossPhase = "Stunned",
			bossDamageState = "GroggyExpose",
			startDistanceStuds = 40,
			hitPartId = "Tail",
		})
		expectNone({ moveKey = "Unknown", bossPhase = "Stunned" })
		expectNone({ moveKey = 0 / 0 })
		expectNone({ moveKey = "Special", bossPhase = 0 / 0, bossDamageState = 0 / 0 })
		expectNone({})
		expectNone(nil)
	end)

	t.test("caps the combined external multiplier at 1.85x", function()
		assert.equal(DamageRules.capSkillBonusMult(1.30, 1.0), 1.30)
		assert.near(DamageRules.capSkillBonusMult(1.35, 1.5) * 1.5, 1.85, 1e-9)
		assert.near(DamageRules.capSkillBonusMult(1.30, 1.65) * 1.65, 1.85, 1e-9)
		assert.equal(DamageRules.capSkillBonusMult(1.35, 2.0), 1.0)
		assert.equal(DamageRules.capSkillBonusMult(9, 1.0), 1.45)
		assert.equal(DamageRules.capSkillBonusMult(0 / 0, 1.5), 1.0)
		assert.equal(DamageRules.capSkillBonusMult(1.30, 0 / 0), 1.30)
	end)
end
