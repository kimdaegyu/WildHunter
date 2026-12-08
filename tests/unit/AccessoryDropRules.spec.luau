--!strict

local AccessoryDropRules = require("../../src/ReplicatedStorage/Shared/Rules/AccessoryDropRules")

return function(t: any)
	local assert = t.assert

	local function mythicTemplate()
		return {
			{
				id = 3001,
				slot = "Ring",
				sourceBossId = 101,
				dropWeight = 10,
				gradeWeights = { { id = 5, weight = 1 } },
				damageMin = 1,
				damageMax = 3,
				hpMin = 2,
				hpMax = 4,
				criRateMin = 0.125,
				criRateMax = 0.25,
			},
		}
	end

	local function queueRng(samples: { number })
		local index = 0
		local calls = 0
		return function()
			calls += 1
			index += 1
			return samples[index] or 0
		end, function()
			return calls
		end
	end

	t.test("rejects a boss with no positive-weight drop pool", function()
		local rng, calls = queueRng({ 0 })
		local emptyOk, emptyReason = AccessoryDropRules.rollBossDrop(101, {}, { [5] = 4.5 }, "none", rng)
		assert.equal(emptyOk, false)
		assert.equal(emptyReason, "NoBossDropPool")
		assert.equal(calls(), 0)

		local blocked = {
			{
				id = 3001,
				slot = "Ring",
				sourceBossId = 101,
				dropWeight = 0,
				gradeWeights = { { id = 1, weight = 1 } },
				damageMin = 1,
				damageMax = 1,
				hpMin = 1,
				hpMax = 1,
				criRateMin = 0,
				criRateMax = 0,
			},
			{
				id = 3002,
				slot = "Earring",
				sourceBossId = 50,
				dropWeight = 8,
				gradeWeights = { { id = 1, weight = 1 } },
				damageMin = 1,
				damageMax = 1,
				hpMin = 1,
				hpMax = 1,
				criRateMin = 0,
				criRateMax = 0,
			},
		}
		local blockedOk, blockedReason = AccessoryDropRules.rollBossDrop(101, blocked, {}, "blocked", rng)
		assert.equal(blockedOk, false)
		assert.equal(blockedReason, "NoBossDropPool")
		assert.equal(calls(), 0)
	end)

	t.test("scales minimum rolls by a grade 5 multiplier of 4.5", function()
		local rng = queueRng({ 0, 0, 0, 0, 0 })
		local ok, drop = AccessoryDropRules.rollBossDrop(101, mythicTemplate(), { [5] = 4.5 }, "acc-min", rng)
		assert.equal(ok, true)
		assert.equal(drop.uid, "acc-min")
		assert.equal(drop.templateId, 3001)
		assert.equal(drop.slot, "Ring")
		assert.equal(drop.gradeId, 5)
		assert.equal(drop.damage, 5)
		assert.equal(drop.hp, 9)
		assert.equal(drop.criRate, 0.5625)
	end)

	t.test("hits maximum bounds and clamps crit rate at 1", function()
		local rng = queueRng({ 0, 0, 1, 1, 1 })
		local ok, drop = AccessoryDropRules.rollBossDrop(101, mythicTemplate(), { [5] = 4.5 }, "acc-max", rng)
		assert.equal(ok, true)
		assert.equal(drop.gradeId, 5)
		assert.equal(drop.damage, 14)
		assert.equal(drop.hp, 18)
		assert.equal(drop.criRate, 1)
	end)

	t.test("uses a 1x multiplier when the rolled grade is missing", function()
		local rng = queueRng({ 0, 0, 0, 0, 0 })
		local ok, drop = AccessoryDropRules.rollBossDrop(101, mythicTemplate(), {}, "acc-default", rng)
		assert.equal(ok, true)
		assert.equal(drop.gradeId, 5)
		assert.equal(drop.damage, 1)
		assert.equal(drop.hp, 2)
		assert.equal(drop.criRate, 0.125)
	end)
end
