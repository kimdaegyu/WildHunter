--!strict

local CurrencyFeedbackRules = require("../../src/ReplicatedStorage/Shared/Rules/CurrencyFeedbackRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("computeDummySubTickExp divides per-second EXP into 1/5s chunks and guards invalid inputs", function()
		assert.equal(CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT, 5)
		assert.near(CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC, 0.2, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(30), 6, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(100), 20, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(30, 3), 10, 1e-6)
		assert.equal(CurrencyFeedbackRules.computeDummySubTickExp(0), 0)
		assert.equal(CurrencyFeedbackRules.computeDummySubTickExp(-50), 0)
		assert.equal(CurrencyFeedbackRules.computeDummySubTickExp(NAN), 0)
		assert.equal(CurrencyFeedbackRules.computeDummySubTickExp(math.huge), 0)
	end)

	t.test("computeFloatingPopupOffset scatters popups around character within bounded radius and height", function()
		local seenDistinct = false
		local first = CurrencyFeedbackRules.computeFloatingPopupOffset(1)
		for i = 1, 12 do
			local p = CurrencyFeedbackRules.computeFloatingPopupOffset(i)
			local distXZ = math.sqrt(p.x * p.x + p.z * p.z)
			assert.truthy(distXZ >= 1.49 and distXZ <= 3.31, "radius out of range")
			assert.truthy(p.y >= 0.69 and p.y <= 3.51, "height out of range")
			if math.abs(p.x - first.x) > 0.5 or math.abs(p.z - first.z) > 0.5 then
				seenDistinct = true
			end
		end
		assert.truthy(seenDistinct, "consecutive popups should spread around character")
	end)

	t.test("computePunchScale peaks during punch and settles back to 1", function()
		assert.equal(CurrencyFeedbackRules.computePunchScale(0), 1)
		assert.equal(CurrencyFeedbackRules.computePunchScale(-1), 1)
		local peakAt = CurrencyFeedbackRules.computePunchScale(CurrencyFeedbackRules.HUD_PUNCH_UP_SEC)
		assert.near(peakAt, CurrencyFeedbackRules.HUD_PUNCH_PEAK_SCALE, 1e-4)
		local midDown = CurrencyFeedbackRules.computePunchScale(CurrencyFeedbackRules.HUD_PUNCH_UP_SEC + 0.05)
		assert.truthy(midDown > 1 and midDown < peakAt)
		assert.equal(CurrencyFeedbackRules.computePunchScale(1), 1)
	end)

	t.test("formatExpMultiplierBadge hides 1x and formats integer and decimal multipliers", function()
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(0), nil)
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(1), nil)
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(NAN), nil)
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(2), "(x2)")
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(8), "(x8)")
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(64), "(x64)")
		assert.equal(CurrencyFeedbackRules.formatExpMultiplierBadge(2.5), "(x2.5)")
	end)

	t.test("computeDisplayedExpMultiplier combines step-up pass, monthly boost, and extra bonus", function()
		assert.equal(CurrencyFeedbackRules.computeDisplayedExpMultiplier(0, 0, 1000, nil), 1)
		assert.equal(CurrencyFeedbackRules.computeDisplayedExpMultiplier(2, 0, 1000, nil), 4)
		assert.equal(CurrencyFeedbackRules.computeDisplayedExpMultiplier(2, 5000, 1000, nil), 8)
		assert.near(CurrencyFeedbackRules.computeDisplayedExpMultiplier(2, 5000, 1000, 1.5), 12, 1e-6)
		-- Expired monthly boost contributes 1x.
		assert.equal(CurrencyFeedbackRules.computeDisplayedExpMultiplier(3, 500, 1000, nil), 8)
	end)

	t.test("computeCoinFlightSpecs builds randomized curved Bezier trajectories ending at target", function()
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(0, false), 0)
		assert.equal(
			CurrencyFeedbackRules.computeCoinFlightCount(1e6, true),
			CurrencyFeedbackRules.REDUCED_VFX_COIN_COUNT
		)
		local normalCount = CurrencyFeedbackRules.computeCoinFlightCount(1e6, false)
		assert.truthy(
			normalCount >= CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT
				and normalCount <= CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT
		)

		local specs = CurrencyFeedbackRules.computeCoinFlightSpecs(960, 540, 120, 1000, normalCount)
		assert.equal(#specs, normalCount)
		for _, spec in ipairs(specs) do
			local sx, sy = CurrencyFeedbackRules.sampleQuadraticBezier(
				spec.startX,
				spec.startY,
				spec.ctrlX,
				spec.ctrlY,
				spec.targetX,
				spec.targetY,
				0
			)
			local ex, ey = CurrencyFeedbackRules.sampleQuadraticBezier(
				spec.startX,
				spec.startY,
				spec.ctrlX,
				spec.ctrlY,
				spec.targetX,
				spec.targetY,
				1
			)
			local mx, my = CurrencyFeedbackRules.sampleQuadraticBezier(
				spec.startX,
				spec.startY,
				spec.ctrlX,
				spec.ctrlY,
				spec.targetX,
				spec.targetY,
				0.5
			)
			assert.near(sx, spec.startX, 1e-4)
			assert.near(sy, spec.startY, 1e-4)
			assert.near(ex, spec.targetX, 1e-4)
			assert.near(ey, spec.targetY, 1e-4)
			assert.truthy(mx == mx and my == my)
		end
	end)

	t.test("computeGoldRollValue interpolates monotonically and handles 1e200 safely", function()
		assert.equal(CurrencyFeedbackRules.computeGoldRollValue(100, 1100, 0), 100)
		assert.equal(CurrencyFeedbackRules.computeGoldRollValue(100, 1100, 1), 1100)
		local mid = CurrencyFeedbackRules.computeGoldRollValue(100, 1100, 0.5)
		assert.truthy(mid > 100 and mid < 1100)

		local hugeMid = CurrencyFeedbackRules.computeGoldRollValue(1e199, 1e200, 0.5)
		assert.truthy(hugeMid == hugeMid and hugeMid < math.huge and hugeMid > 1e199 and hugeMid < 1e200)
		assert.equal(CurrencyFeedbackRules.computeGoldRollValue(1e199, 1e200, 1), 1e200)
	end)
end
