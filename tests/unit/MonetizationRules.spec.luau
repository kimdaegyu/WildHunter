--!strict

local MonetizationRules = require("../../src/ReplicatedStorage/Shared/Rules/MonetizationRules")

return function(t: any)
	local assert = t.assert

	t.test("exposes all 5 Step-Up EXP Gamepass tiers and sequential progression", function()
		local tiers = MonetizationRules.getStepUpTiers()
		assert.equal(#tiers, 5)

		local expectedPrices = { 3, 19, 79, 249, 599 }
		local expectedMults = { 2, 4, 8, 16, 32 }
		for i = 1, 5 do
			assert.equal(tiers[i].tier, i)
			assert.equal(tiers[i].priceRobux, expectedPrices[i])
			assert.equal(tiers[i].totalMult, expectedMults[i])
			assert.equal(MonetizationRules.getStepUpMultiplier(i), expectedMults[i])
		end

		assert.equal(MonetizationRules.getStepUpMultiplier(0), 1)
		assert.equal(MonetizationRules.getStepUpMultiplier(-3), 1)
		assert.equal(MonetizationRules.getStepUpMultiplier(99), 32)
		assert.equal(MonetizationRules.getStepUpMultiplier(0 / 0), 1)

		for current = 0, 4 do
			local nextTier = MonetizationRules.getNextStepUpTier(current)
			assert.truthy(nextTier ~= nil)
			if nextTier ~= nil then
				assert.equal(nextTier.tier, current + 1)
				assert.equal(nextTier.priceRobux, expectedPrices[current + 1])
				assert.equal(nextTier.totalMult, expectedMults[current + 1])
			end
		end
		assert.equal(MonetizationRules.getNextStepUpTier(5), nil)
		assert.equal(MonetizationRules.getNextStepUpTier(10), nil)

		-- Mutation safety: modifying returned copy does not corrupt config
		tiers[1].priceRobux = 9999
		assert.equal(MonetizationRules.getStepUpTiers()[1].priceRobux, 3)
	end)

	t.test("computes multiplicative 1x..64x EXP stacking and 2x Elite/Boss drop multiplier", function()
		local now = 1_700_000_000
		local activeExpiry = now + 86400
		local expired = now - 1

		-- Without Monthly Boost: 1x .. 32x
		assert.equal(MonetizationRules.getTotalExpMultiplier(0, 0, now), 1)
		assert.equal(MonetizationRules.getTotalExpMultiplier(1, expired, now), 2)
		assert.equal(MonetizationRules.getTotalExpMultiplier(5, now, now), 32)
		assert.equal(MonetizationRules.getEliteBossDropMultiplier(0, now), 1)
		assert.equal(MonetizationRules.getEliteBossDropMultiplier(now, now), 1)

		-- With Monthly Boost active: 2x .. 64x EXP and 2x Elite/Boss drops
		assert.equal(MonetizationRules.getTotalExpMultiplier(0, activeExpiry, now), 2)
		assert.equal(MonetizationRules.getTotalExpMultiplier(1, activeExpiry, now), 4)
		assert.equal(MonetizationRules.getTotalExpMultiplier(3, activeExpiry, now), 16)
		assert.equal(MonetizationRules.getTotalExpMultiplier(5, activeExpiry, now), 64)
		assert.equal(MonetizationRules.getEliteBossDropMultiplier(activeExpiry, now), 2)
	end)

	t.test("handles 30-day Monthly Boost renewal stacking, expiration boundaries, and remaining D-XX days", function()
		local daySec = 86400
		local now = 1_700_000_000

		assert.equal(MonetizationRules.isMonthlyBoostActive(0, now), false)
		assert.equal(MonetizationRules.isMonthlyBoostActive(now, now), false)
		assert.equal(MonetizationRules.isMonthlyBoostActive(now + 1, now), true)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(now, now), 0)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(now + 1, now), 1)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(now + daySec, now), 1)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(now + daySec + 1, now), 2)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(now + 30 * daySec, now), 30)

		-- First purchase from expired/zero
		local firstExpiry = MonetizationRules.extendMonthlyBoost(0, now)
		assert.equal(firstExpiry, now + 30 * daySec)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(firstExpiry, now), 30)

		-- Renewal while active stacks +30 days on top of existing expiry
		local stackedExpiry = MonetizationRules.extendMonthlyBoost(firstExpiry, now + 5 * daySec)
		assert.equal(stackedExpiry, firstExpiry + 30 * daySec)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(stackedExpiry, now + 5 * daySec), 55)

		-- Renewal after expiration resets from nowSec
		local afterExpireNow = firstExpiry + 10 * daySec
		local freshExpiry = MonetizationRules.extendMonthlyBoost(firstExpiry, afterExpireNow)
		assert.equal(freshExpiry, afterExpireNow + 30 * daySec)
		assert.equal(MonetizationRules.getMonthlyBoostRemainingDays(freshExpiry, afterExpireNow), 30)
	end)

	t.test("records receipts idempotently without mutating input and prunes oldest entries past max cap", function()
		local original: { [string]: number } = { ["r-1"] = 100 }
		local ok1, ledger1 = MonetizationRules.recordReceiptIdempotent(original, "r-2", 200, 100)
		assert.equal(ok1, true)
		assert.equal(original["r-2"], nil)
		assert.equal(ledger1["r-1"], 100)
		assert.equal(ledger1["r-2"], 200)

		-- Duplicate purchaseId rejected
		local dupOk, ledgerDup = MonetizationRules.recordReceiptIdempotent(ledger1, "r-2", 250, 100)
		assert.equal(dupOk, false)
		assert.equal(ledgerDup["r-2"], 200)

		-- Blank purchaseId rejected
		local emptyOk = MonetizationRules.recordReceiptIdempotent(ledger1, "", 300, 100)
		assert.equal(emptyOk, false)

		-- Bounded pruning keeps newest maxEntries
		local capped: { [string]: number } = {}
		for i = 1, 5 do
			local ok, nextLedger = MonetizationRules.recordReceiptIdempotent(capped, "rec-" .. tostring(i), i * 10, 3)
			assert.equal(ok, true)
			capped = nextLedger
		end
		local count = 0
		for _ in pairs(capped) do
			count += 1
		end
		assert.equal(count, 3)
		assert.equal(capped["rec-1"], nil)
		assert.equal(capped["rec-2"], nil)
		assert.equal(capped["rec-3"], 30)
		assert.equal(capped["rec-4"], 40)
		assert.equal(capped["rec-5"], 50)
	end)
end
