--!strict

local DismantleRules = require("../../src/ReplicatedStorage/Shared/Rules/DismantleRules")

local function sampleCageConfig(): DismantleRules.CageSellConfig
	return {
		cageSellGoldSec = 60,
		grades = {
			[1] = { penGoldMult = 1 },
			[2] = { penGoldMult = 2 },
			[3] = { penGoldMult = 4 },
			[4] = { penGoldMult = 8 },
			[5] = { penGoldMult = 20 },
		},
		monsters = {
			[1] = { penGoldPerSec = 10 },
			[2] = { penGoldPerSec = 30 },
			[101] = { penGoldPerSec = 100 },
		},
		eggs = {
			[501] = {
				gradeId = 1,
				monsterWeights = {
					{ id = 1, weight = 50 },
					{ id = 2, weight = 50 },
				},
			},
			[505] = {
				gradeId = 4,
				monsterWeights = {
					{ id = 101, weight = 100 },
				},
			},
		},
	}
end

return function(t: any)
	local assert = t.assert

	t.test("computes expected weighted gold refund for unhatched cages", function()
		local cfg = sampleCageConfig()
		-- Weighted avg for egg 501 = (10*50 + 30*50)/100 = 20; grade 1 mult=1; 60 sec -> 1200
		assert.equal(DismantleRules.computeCageSellGold(501, nil, cfg), 1200)
		-- Rolled grade overrides egg default grade (grade 3 mult=4 -> 4800)
		assert.equal(DismantleRules.computeCageSellGold(501, 3, cfg), 4800)
		-- Boss cage 505: 100/s * grade 4 (8) * 60 = 48000
		assert.equal(DismantleRules.computeCageSellGold(505, nil, cfg), 48000)
		-- Unknown egg returns 0
		assert.equal(DismantleRules.computeCageSellGold(999, 2, cfg), 0)
	end)

	t.test("sellCages skips locked cages, deduplicates UIDs, and does not mutate input", function()
		local cfg = sampleCageConfig()
		local bag = {
			{ uid = "c1", eggId = 501, acquiredAt = 1, rolledGradeId = 1 },
			{ uid = "c2", eggId = 501, acquiredAt = 2, rolledGradeId = 2, locked = true },
			{ uid = "c3", eggId = 505, acquiredAt = 3, rolledGradeId = 4 },
		}
		local ok, res, err = DismantleRules.sellCages(bag, { "c1", "c1", "c2", "missing" }, cfg)
		assert.equal(ok, true)
		assert.equal(err, nil)
		assert.equal(#bag, 3)
		assert.equal(#res.remainingCages, 2)
		assert.deepEqual(res.soldUids, { "c1" })
		assert.equal(res.goldGained, 1200)
		assert.equal(res.skippedCount, 2)
	end)

	t.test("sellCagesByMaxGrade sells unlocked cages up to max grade and preserves higher or locked ones", function()
		local cfg = sampleCageConfig()
		local bag = {
			{ uid = "c1", eggId = 501, acquiredAt = 1, rolledGradeId = 1 },
			{ uid = "c2", eggId = 501, acquiredAt = 2, rolledGradeId = 2 },
			{ uid = "c3", eggId = 501, acquiredAt = 3, rolledGradeId = 2, locked = true },
			{ uid = "c4", eggId = 505, acquiredAt = 4, rolledGradeId = 4 },
		}
		local ok, res, err = DismantleRules.sellCagesByMaxGrade(bag, 2, cfg)
		assert.equal(ok, true)
		assert.equal(err, nil)
		assert.deepEqual(res.soldUids, { "c1", "c2" })
		assert.equal(res.goldGained, 1200 + 2400)
		assert.equal(#res.remainingCages, 2)
		assert.equal(res.remainingCages[1].uid, "c3")
		assert.equal(res.remainingCages[2].uid, "c4")

		local okNone, _, errNone = DismantleRules.sellCagesByMaxGrade(res.remainingCages, 2, cfg)
		assert.equal(okNone, false)
		assert.equal(errNone, "NothingToSell")
	end)
end
