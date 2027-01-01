--!strict

local BossNeutralHabitRules = require("../../src/ReplicatedStorage/Shared/Rules/BossNeutralHabitRules")

return function(t: any)
	local assert = t.assert

	t.test("all 16 bosses (100..115) have valid profiles and separated approach speeds", function()
		local tut = BossNeutralHabitRules.getApproachConfig(100)
		assert.equal(tut.walkSpeed, 14)
		assert.equal(tut.approachSpeed, 24)

		for monsterId = 101, 115 do
			local profile = BossNeutralHabitRules.getProfile(monsterId)
			assert.truthy(profile ~= nil, "profile " .. tostring(monsterId))
			local cfg = BossNeutralHabitRules.getApproachConfig(monsterId)
			assert.truthy(cfg.approachSpeed >= 26 and cfg.approachSpeed <= 34, "approachSpeed " .. tostring(monsterId))
			assert.truthy(cfg.approachSpeed > cfg.walkSpeed, "approach > walk for " .. tostring(monsterId))
			assert.truthy(#(profile :: any).neutralCodes >= 3 and #(profile :: any).neutralCodes <= 4)
		end
	end)

	t.test("B7F Bull (107) and B10F Magma Rhino (110) keep distinct openers on shared N03/N06/N09/N10", function()
		-- Close front (10 studs): Bull heavily favors N03 slam; Rhino favors N09 space-maker over N03.
		local bullCloseN03 = BossNeutralHabitRules.computeWeightMultiplier(107, "N03", { distance = 10 })
		local bullCloseN09 = BossNeutralHabitRules.computeWeightMultiplier(107, "N09", { distance = 10 })
		assert.truthy(bullCloseN03 > bullCloseN09 * 3, "Bull favors N03 up close")

		local rhinoCloseN09 = BossNeutralHabitRules.computeWeightMultiplier(110, "N09", { distance = 10 })
		local rhinoCloseN03 = BossNeutralHabitRules.computeWeightMultiplier(110, "N03", { distance = 10 })
		assert.truthy(rhinoCloseN09 > rhinoCloseN03 * 2, "Rhino favors N09 up close")

		-- Mid range (18 studs): both favor the N06 charge.
		local rhinoMidN06 = BossNeutralHabitRules.computeWeightMultiplier(110, "N06", { distance = 18 })
		local rhinoMidN03 = BossNeutralHabitRules.computeWeightMultiplier(110, "N03", { distance = 18 })
		assert.truthy(rhinoMidN06 > rhinoMidN03 * 4, "Rhino commits to N06 at mid range")

		local bullMidN03 = BossNeutralHabitRules.computeWeightMultiplier(107, "N03", { distance = 18 })
		local bullMidN06 = BossNeutralHabitRules.computeWeightMultiplier(107, "N06", { distance = 18 })
		assert.truthy(bullMidN06 > bullMidN03, "Bull favors N06 at mid range")
	end)

	t.test("B2F Fox (102) and B15F Pomeranian (115) diverge on shared kit N01/N05/N06/N08", function()
		-- Overlap zone (16 studs): Fox favors N08 backstep-return; Pomeranian favors N06 through-dropkick.
		local fox16N08 = BossNeutralHabitRules.computeWeightMultiplier(102, "N08", { distance = 16 })
		local fox16N06 = BossNeutralHabitRules.computeWeightMultiplier(102, "N06", { distance = 16 })
		assert.truthy(fox16N08 > fox16N06 * 4, "Fox favors N08 at 16 studs")

		local pom16N06 = BossNeutralHabitRules.computeWeightMultiplier(115, "N06", { distance = 16 })
		local pom16N08 = BossNeutralHabitRules.computeWeightMultiplier(115, "N08", { distance = 16 })
		assert.truthy(pom16N06 > pom16N08, "Pomeranian favors N06 at 16 studs")

		-- Close quarters (10 studs): Pomeranian favors N01 quad punch; Fox favors N08.
		local pom10N01 = BossNeutralHabitRules.computeWeightMultiplier(115, "N01", { distance = 10 })
		local pom10N08 = BossNeutralHabitRules.computeWeightMultiplier(115, "N08", { distance = 10 })
		assert.truthy(pom10N01 > pom10N08 * 3, "Pomeranian favors N01 quad up close")
	end)

	t.test("N05 anti-spam suppresses back-to-back sweeps and B8F Tiger boosts N08 after N01", function()
		local repeatN05 = BossNeutralHabitRules.computeWeightMultiplier(103, "N05", {
			distance = 10,
			targetBehindBoss = true,
			lastPatternCode = "N05",
		})
		assert.truthy(repeatN05 <= 0.1, "N05 suppressed back-to-back")

		local tigerAfterN01 = BossNeutralHabitRules.computeWeightMultiplier(108, "N08", {
			distance = 10,
			lastPatternCode = "N01",
		})
		local tigerAfterN04 = BossNeutralHabitRules.computeWeightMultiplier(108, "N08", {
			distance = 10,
			lastPatternCode = "N04",
		})
		assert.near(tigerAfterN01 / tigerAfterN04, 1.55, 1e-9)
	end)

	t.test("B3F Wolf (103) uses angled lateral flank approach direction while direct bosses go straight", function()
		local wx, wz = BossNeutralHabitRules.computeApproachDirection(103, 0, 0, 0, 30, 1)
		local dx, dz = BossNeutralHabitRules.computeApproachDirection(104, 0, 0, 0, 30, 1)
		assert.truthy(math.abs(wx) > 0.3, "Wolf angles laterally")
		assert.truthy(math.abs(dx) < 0.01 and dz > 0.99, "Boar approaches directly")
	end)

	t.test("B7F Bull (107) follows N03 and N09 with an N06 charge from 8 to 42 studs", function()
		local profile = BossNeutralHabitRules.getProfile(107) :: any
		assert.equal(profile.followUpAfterCode.N03, "N06")
		assert.equal(profile.followUpAfterCode.N09, "N06")
		assert.equal(profile.followUpBoost, 2.0)
		for _, last in { "N03", "N09" } do
			for _, distance in { 8, 12, 18, 24 } do
				local best, bestWeight = "", -1
				for _, code in profile.neutralCodes do
					local weight = BossNeutralHabitRules.computeWeightMultiplier(
						107,
						code,
						{ distance = distance, lastPatternCode = last }
					)
					if weight > bestWeight then
						best, bestWeight = code, weight
					end
				end
				assert.equal(best, "N06")
			end
		end
		assert.truthy(BossNeutralHabitRules.computeWeightMultiplier(107, "N06", { distance = 42 }) >= 1)
		assert.truthy(BossNeutralHabitRules.computeWeightMultiplier(107, "N06", { distance = 6 }) < 1)
	end)

	t.test("B8F Tiger (108) N01 -> N08 follow-up boost is reduced to 1.55", function()
		local profile = BossNeutralHabitRules.getProfile(108) :: any
		assert.equal(profile.followUpAfterCode.N01, "N08")
		assert.equal(profile.followUpBoost, 1.55)
	end)

	t.test("recordObservedBehavior clamps per-tag scores to [0, 3.0] and ignores invalid tags", function()
		local memory = BossNeutralHabitRules.recordObservedBehavior(nil, "FarKite", 0, 1)
		assert.near(memory.scores.FarKite, 1, 1e-9)
		assert.equal(memory.lastUpdatedAt, 0)

		memory = BossNeutralHabitRules.recordObservedBehavior(memory, "FarKite", 0, 5)
		assert.near(memory.scores.FarKite, 3.0, 1e-9)

		memory = BossNeutralHabitRules.recordObservedBehavior(memory, "FarKite", 0, 1)
		assert.near(memory.scores.FarKite, 3.0, 1e-9)

		local reduced = BossNeutralHabitRules.recordObservedBehavior(memory, "FarKite", 0, -10)
		assert.near(reduced.scores.FarKite, 0, 1e-9)

		local ignored = BossNeutralHabitRules.recordObservedBehavior(memory, "NotATag" :: any, 1, 1)
		assert.near(ignored.scores.FarKite, 3.0, 1e-9)
		assert.equal(ignored.lastUpdatedAt, 0)
	end)

	t.test("decayBehaviorMemory linearly fades scores over elapsed time and floors at 0", function()
		assert.equal(BossNeutralHabitRules.decayBehaviorMemory(nil, 4), nil)

		local memory = BossNeutralHabitRules.recordObservedBehavior(nil, "CloseSpam", 10, 2)
		local sameTick = BossNeutralHabitRules.decayBehaviorMemory(memory, 10)
		assert.truthy(sameTick ~= nil)
		assert.near((sameTick :: any).scores.CloseSpam, 2, 1e-9)

		local faded = BossNeutralHabitRules.decayBehaviorMemory(memory, 14)
		assert.truthy(faded ~= nil)
		assert.near((faded :: any).scores.CloseSpam, 1, 1e-9)
		assert.equal((faded :: any).lastUpdatedAt, 14)

		local gone = BossNeutralHabitRules.decayBehaviorMemory(memory, 40)
		assert.truthy(gone ~= nil)
		assert.near((gone :: any).scores.CloseSpam, 0, 1e-9)

		local recordedAfterGap = BossNeutralHabitRules.recordObservedBehavior(memory, "CloseSpam", 14, 1)
		assert.near(recordedAfterGap.scores.CloseSpam, 2, 1e-9)
	end)

	t.test("habit memories stay isolated per target and never leak scores across copies", function()
		local playerA = BossNeutralHabitRules.recordObservedBehavior(nil, "FarKite", 0, 3)
		local playerB = BossNeutralHabitRules.recordObservedBehavior(nil, "CloseSpam", 0, 3)
		playerA = BossNeutralHabitRules.recordObservedBehavior(playerA, "FarKite", 0, 0)

		assert.near(playerA.scores.FarKite, 3, 1e-9)
		assert.near(playerA.scores.CloseSpam, 0, 1e-9)
		assert.near(playerB.scores.CloseSpam, 3, 1e-9)
		assert.near(playerB.scores.FarKite, 0, 1e-9)

		local aN06 = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N06", playerA, false)
		local aN08 = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N08", playerA, false)
		local bN06 = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N06", playerB, false)
		local bN08 = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N08", playerB, false)
		assert.truthy(aN06 > aN08)
		assert.truthy(bN08 > bN06)
		assert.near(aN08, 1.0, 1e-9)
		assert.near(bN06, 1.0, 1e-9)
	end)

	t.test("adaptive multipliers map habits to next-exchange patterns and cap at 2.2", function()
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N06", nil, false), 1.0, 1e-9)

		local far = BossNeutralHabitRules.recordObservedBehavior(nil, "FarKite", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N06", far, false), 2.2, 1e-9)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N04", far, false), 1.0, 1e-9)

		local rear = BossNeutralHabitRules.recordObservedBehavior(nil, "RearLinger", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(105, "N05", rear, false), 2.2, 1e-9)

		local close = BossNeutralHabitRules.recordObservedBehavior(nil, "CloseSpam", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(102, "N08", close, false), 2.2, 1e-9)

		local strafe = BossNeutralHabitRules.recordObservedBehavior(nil, "SameSideStrafe", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(103, "N04", strafe, false), 2.2, 1e-9)

		local ranged = BossNeutralHabitRules.recordObservedBehavior(nil, "RangedChargeHold", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(111, "N10", ranged, false), 2.2, 1e-9)

		local sideDodge = BossNeutralHabitRules.recordObservedBehavior(nil, "ChargeSideDodge", 0, 3)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(115, "N08", sideDodge, false), 2.2, 1e-9)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(107, "N18", sideDodge, false), 2.2, 1e-9)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(115, "N20", sideDodge, false), 2.2, 1e-9)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(115, "N06", sideDodge, false), 1.0, 1e-9)

		local stacked = BossNeutralHabitRules.recordObservedBehavior(close, "ChargeSideDodge", 0, 3)
		local stackedN08 = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(102, "N08", stacked, false)
		assert.near(stackedN08, 2.2, 1e-9)
		assert.truthy(stackedN08 <= 2.2)
		assert.truthy(stackedN08 >= 1.0)
	end)

	t.test("tail-broken RearLinger weakens the N05 adaptive boost without dropping below 1.0", function()
		local rear = BossNeutralHabitRules.recordObservedBehavior(nil, "RearLinger", 0, 3)
		local intact = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(112, "N05", rear, false)
		local broken = BossNeutralHabitRules.computeAdaptiveWeightMultiplier(112, "N05", rear, true)
		assert.near(intact, 2.2, 1e-9)
		assert.truthy(broken < intact)
		assert.truthy(broken >= 1.0)
		assert.truthy(broken <= 2.2)
		assert.near(BossNeutralHabitRules.computeAdaptiveWeightMultiplier(112, "N04", rear, true), 1.0, 1e-9)
	end)
end
