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
end
