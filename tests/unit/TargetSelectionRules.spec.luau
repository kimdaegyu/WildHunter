--!strict

local TargetSelectionRules = require("../../src/ReplicatedStorage/Shared/Rules/TargetSelectionRules")

local PROFILE = {
	baseWeight = 10,
	threatWeight = 1,
	distWeight = 1,
	maxRange = 60,
}

return function(t: any)
	local assert = t.assert

	t.test("gives closer and higher-threat hunters a proportionally higher weight", function()
		local far = {
			userId = 1,
			distance = 60,
			recentThreat = 0,
			alive = true,
		}
		local close = {
			userId = 2,
			distance = 0,
			recentThreat = 40,
			alive = true,
		}
		local farWeight = TargetSelectionRules.computeWeight(far, PROFILE)
		local closeWeight = TargetSelectionRules.computeWeight(close, PROFILE)
		assert.near(farWeight, 10)
		assert.near(closeWeight, 150)
		assert.truthy(closeWeight > farWeight * 10)

		local heavy = TargetSelectionRules.selectTarget({ far, close }, PROFILE, function()
			return 0.5
		end)
		local light = TargetSelectionRules.selectTarget({ far, close }, PROFILE, function()
			return 0
		end)
		assert.equal(heavy, 2)
		assert.equal(light, 1)
	end)

	t.test("never selects a dead hunter", function()
		local dead = {
			userId = 9,
			distance = 0,
			recentThreat = 9999,
			alive = false,
		}
		local living = {
			userId = 4,
			distance = 30,
			recentThreat = 0,
			alive = true,
		}
		local implicit = {
			userId = 5,
			distance = 0,
			recentThreat = 0,
		}
		assert.equal(TargetSelectionRules.computeWeight(dead, PROFILE), 0)
		assert.equal(
			TargetSelectionRules.selectTarget({ dead, living }, PROFILE, function()
				return 0
			end),
			4
		)
		assert.equal(
			TargetSelectionRules.selectTarget({ dead }, PROFILE, function()
				return 0.25
			end),
			nil
		)
		assert.equal(
			TargetSelectionRules.selectTarget({ implicit }, PROFILE, function()
				return 0
			end),
			5
		)
		assert.equal(
			TargetSelectionRules.selectTarget({}, PROFILE, function()
				return 0
			end),
			nil
		)
	end)
end
