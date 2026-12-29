--!strict

local BossSignatureBudgetRules = require("../../src/ReplicatedStorage/Shared/Rules/BossSignatureBudgetRules")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")

return function(t: any)
	local assert = t.assert

	t.test("Tutorial (100) is neutral-only and B1F..B15F (101..115) have 1-3 signature slots", function()
		assert.equal(#BossSignatureBudgetRules.getSchedule(100), 0)
		for monsterId = 101, 115 do
			local schedule = BossSignatureBudgetRules.getSchedule(monsterId)
			assert.truthy(#schedule >= 1 and #schedule <= 3, "monster " .. tostring(monsterId))
			local codes = BossSignatureBudgetRules.getSignatureCodeSet(monsterId)
			for _, slot in schedule do
				assert.truthy(codes[slot.patternCode], "code set includes " .. slot.patternCode)
			end
		end
		assert.equal(#BossSignatureBudgetRules.getSchedule(999), 0)
		assert.equal(next(BossSignatureBudgetRules.getSignatureCodeSet(999)), nil)
	end)

	t.test("B2F Fox (102): start P002 -> neutral gate -> 65% P015 -> 30% P002 (max 3 casts)", function()
		local state = BossSignatureBudgetRules.createInitial(102)
		state = BossSignatureBudgetRules.onEncounterStart(state)
		local slot1 = BossSignatureBudgetRules.peekReadySlot(state, 1.0)
		assert.truthy(slot1 ~= nil)
		assert.equal((slot1 :: any).patternCode, "P002")
		assert.equal((slot1 :: any).slotIndex, 1)

		-- Consuming slot 1 sets neutral exchange gate.
		state = BossSignatureBudgetRules.markSlotConsumed(state, 1)
		assert.equal(state.consumedCount, 1)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.90), nil)

		-- Crossing 65% queues P015, but stays gated until 1 neutral exchange occurs.
		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.80, 0.60)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.60), nil)
		state = BossSignatureBudgetRules.markNeutralExchangeStarted(state)
		local slot2 = BossSignatureBudgetRules.peekReadySlot(state, 0.60)
		assert.truthy(slot2 ~= nil)
		assert.equal((slot2 :: any).patternCode, "P015")
		state = BossSignatureBudgetRules.markSlotConsumed(state, 2)

		-- Healing back above 65% and dropping again never re-triggers slot 2.
		state = BossSignatureBudgetRules.markNeutralExchangeStarted(state)
		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.70, 0.60)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.60), nil)

		-- Crossing 30% queues final P002.
		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.40, 0.28)
		local slot3 = BossSignatureBudgetRules.peekReadySlot(state, 0.28)
		assert.truthy(slot3 ~= nil)
		assert.equal((slot3 :: any).patternCode, "P002")
		assert.equal((slot3 :: any).slotIndex, 3)
		state = BossSignatureBudgetRules.markSlotConsumed(state, 3)
		assert.equal(state.consumedCount, 3)
	end)

	t.test("multi-threshold burst (72% -> 24%) collapses to lowest remaining threshold only", function()
		local state = BossSignatureBudgetRules.createInitial(102)
		state = BossSignatureBudgetRules.onEncounterStart(state)
		state = BossSignatureBudgetRules.markSlotConsumed(state, 1)
		state = BossSignatureBudgetRules.markNeutralExchangeStarted(state)

		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.72, 0.24)
		local slot = BossSignatureBudgetRules.peekReadySlot(state, 0.24)
		assert.truthy(slot ~= nil)
		assert.equal((slot :: any).slotIndex, 3)
		assert.equal((slot :: any).patternCode, "P002")
		assert.truthy(state.triggeredSlots[2])
		assert.truthy(state.triggeredSlots[3])
	end)

	t.test(
		"B5F Crocodile (105): sequential 75% -> 40% crossings queue two P042 slots and collapsePendingToLowest keeps lowest",
		function()
			local state = BossSignatureBudgetRules.createInitial(105)
			-- First hit crosses 75% -> slot 1 P042 queued as pendingSlot.
			state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.80, 0.70)
			local first = BossSignatureBudgetRules.peekReadySlot(state, 0.70)
			assert.truthy(first ~= nil)
			assert.equal((first :: any).patternCode, "P042")
			assert.equal((first :: any).slotIndex, 1)

			-- Second hit crosses 40% while slot 1 is still unstarted -> slot 2 queued in FIFO.
			state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.50, 0.38)
			local stillFirst = BossSignatureBudgetRules.peekReadySlot(state, 0.38)
			assert.truthy(stillFirst ~= nil)
			assert.equal((stillFirst :: any).slotIndex, 1)

			-- Collapsing at punish-window end keeps only the lowest remaining threshold (slot 2).
			local collapsed = BossSignatureBudgetRules.collapsePendingToLowest(state)
			local lowest = BossSignatureBudgetRules.peekReadySlot(collapsed, 0.38)
			assert.truthy(lowest ~= nil)
			assert.equal((lowest :: any).slotIndex, 2)
			assert.equal((lowest :: any).patternCode, "P042")

			-- Consuming slot 1 without collapsing promotes slot 2 behind the neutral exchange gate.
			state = BossSignatureBudgetRules.markSlotConsumed(state, 1)
			assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.38), nil)
			state = BossSignatureBudgetRules.markNeutralExchangeStarted(state)
			local second = BossSignatureBudgetRules.peekReadySlot(state, 0.38)
			assert.truthy(second ~= nil)
			assert.equal((second :: any).slotIndex, 2)
			assert.equal((second :: any).patternCode, "P042")
		end
	)

	t.test("near-death suppression (<= 10% HP) withholds late signature casts without HP locks", function()
		local state = BossSignatureBudgetRules.createInitial(102)
		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.40, 0.08)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.08), nil)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, 0.10), nil)
		assert.truthy(BossSignatureBudgetRules.peekReadySlot(state, 0.11) ~= nil)
	end)

	t.test("B3F Wolf (103) preserves P047 waveCount 1 at 70% and 3 at 35%, and reset clears history", function()
		local state = BossSignatureBudgetRules.createInitial(103)
		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.75, 0.68)
		local w1 = BossSignatureBudgetRules.peekReadySlot(state, 0.68)
		assert.truthy(w1 ~= nil)
		assert.equal((w1 :: any).patternCode, "P047")
		assert.equal((w1 :: any).waveCount, 1)
		state = BossSignatureBudgetRules.markSlotConsumed(state, 1)
		state = BossSignatureBudgetRules.markNeutralExchangeStarted(state)

		state = BossSignatureBudgetRules.onHpRatioChanged(state, 0.40, 0.32)
		local w3 = BossSignatureBudgetRules.peekReadySlot(state, 0.32)
		assert.truthy(w3 ~= nil)
		assert.equal((w3 :: any).patternCode, "P047")
		assert.equal((w3 :: any).waveCount, 3)

		local fresh = BossSignatureBudgetRules.reset(103)
		assert.equal(fresh.consumedCount, 0)
		assert.equal(fresh.pendingSlot, nil)
		assert.equal(next(fresh.triggeredSlots), nil)
	end)

	t.test("NaN and infinite HP ratios are ignored safely", function()
		local state = BossSignatureBudgetRules.createInitial(102)
		local nan = 0 / 0
		local afterNan = BossSignatureBudgetRules.onHpRatioChanged(state, nan, 0.5)
		assert.equal(afterNan.pendingSlot, nil)
		local afterInf = BossSignatureBudgetRules.onHpRatioChanged(state, 1.0, -math.huge)
		assert.equal(afterInf.pendingSlot, nil)
		assert.equal(BossSignatureBudgetRules.peekReadySlot(state, nan), nil)
	end)

	t.test("BossCombatFSM excludedPatternCodes filters signature patterns from neutral rolls", function()
		local patterns: { BossCombatFSM.BossPatternConfig } = {
			{
				id = 9,
				patternCode = "P065",
				weight = 35,
				minRange = 0,
				maxRange = 16,
				telegraphSec = 1.15,
				hitStartSec = 1.15,
				hitEndSec = 1.35,
				recoveryEndSec = 2.55,
				damageMult = 1.15,
				targetThreatWeight = 1.2,
				targetDistWeight = 1.5,
				animClipName = "Boss_AshWyvern_ClawSwipe_01",
			},
			{
				id = 10,
				patternCode = "P002",
				weight = 999,
				minRange = 0,
				maxRange = 68,
				telegraphSec = 1.6,
				hitStartSec = 1.6,
				hitEndSec = 1.85,
				recoveryEndSec = 3.2,
				damageMult = 1.45,
				targetThreatWeight = 1.5,
				targetDistWeight = 1.0,
				animClipName = "Boss_AshWyvern_LungingBite_01",
			},
		}
		local excluded = BossSignatureBudgetRules.getSignatureCodeSet(102)
		local picked = BossCombatFSM.choosePattern(patterns, 10, function()
			return 0.99
		end, {
			strictRange = true,
			excludedPatternCodes = excluded,
		})
		assert.truthy(picked ~= nil)
		assert.equal((picked :: any).patternCode, "P065")
		assert.falsy(BossCombatFSM.hasEligiblePattern(patterns, 40, {
			strictRange = true,
			excludedPatternCodes = excluded,
		}))
	end)
end
