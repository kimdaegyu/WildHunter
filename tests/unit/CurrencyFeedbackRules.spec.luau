--!strict

local CurrencyFeedbackRules = require("../../src/ReplicatedStorage/Shared/Rules/CurrencyFeedbackRules")

local NAN = 0 / 0
local INVALID_PILE_VALUES = { 0, -0.5, -10, NAN, math.huge, -math.huge }

local function fixedRng(): number
	return 0.5
end

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) ~= math.huge
end

local function flightSpan(specs: { CurrencyFeedbackRules.CoinFlightSpec }): number
	local span = 0
	for _, spec in ipairs(specs) do
		span = math.max(span, spec.delaySec + spec.durationSec)
	end
	return span
end

return function(t: any)
	local assert = t.assert

	t.test("computeDummySubTickExp divides per-second EXP into 1/10s chunks and guards invalid inputs", function()
		assert.equal(CurrencyFeedbackRules.DUMMY_SUB_TICK_COUNT, 10)
		assert.near(CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC, 0.1, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(30), 3, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(100), 10, 1e-6)
		assert.near(CurrencyFeedbackRules.computeDummySubTickExp(100, 5), 20, 1e-6)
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

	t.test("computePunchScale keeps the default 0.20s / 1.24x punch for existing callers", function()
		assert.near(CurrencyFeedbackRules.HUD_PUNCH_UP_SEC + CurrencyFeedbackRules.HUD_PUNCH_DOWN_SEC, 0.2, 1e-9)
		assert.near(CurrencyFeedbackRules.computePunchScale(0.055), 1.24, 1e-6)
		assert.truthy(CurrencyFeedbackRules.computePunchScale(0.1) > 1)
		assert.equal(CurrencyFeedbackRules.computePunchScale(0.2), 1)
		for _, elapsed in { 0.02, 0.055, 0.1, 0.19 } do
			local expected = CurrencyFeedbackRules.computePunchScale(elapsed, 1.24)
			assert.equal(CurrencyFeedbackRules.computePunchScale(elapsed, 1.24, 0.055, 0.145), expected)
			assert.equal(CurrencyFeedbackRules.computePunchScale(elapsed, 1.24, nil, nil), expected)
			for _, invalid in { 0, -1, NAN, math.huge } do
				assert.equal(CurrencyFeedbackRules.computePunchScale(elapsed, 1.24, invalid, invalid), expected)
			end
		end
	end)

	t.test("computePunchScale runs the Dummy EXP micro-pulse (1.12x, 0.09s) inside one visual tick", function()
		local peak = CurrencyFeedbackRules.DUMMY_EXP_PUNCH_PEAK_SCALE
		local up = CurrencyFeedbackRules.DUMMY_EXP_PUNCH_UP_SEC
		local down = CurrencyFeedbackRules.DUMMY_EXP_PUNCH_DOWN_SEC
		assert.equal(peak, 1.12)
		assert.equal(up, 0.025)
		assert.equal(down, 0.065)
		assert.near(up + down, 0.09, 1e-9)
		assert.truthy(up + down < CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC)

		local function sample(elapsed: number): number
			return CurrencyFeedbackRules.computePunchScale(elapsed, peak, up, down)
		end
		assert.equal(sample(0), 1)
		local rising = sample(up * 0.5)
		assert.truthy(rising > 1 and rising < peak)
		assert.near(sample(up), 1.12, 1e-6)
		local falling = sample(up + down * 0.5)
		assert.truthy(falling > 1 and falling < peak)
		assert.equal(sample(up + down), 1)
		assert.equal(sample(CurrencyFeedbackRules.DUMMY_VISUAL_TICK_SEC), 1)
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

	t.test("computeCoinFlightCount keeps legacy counts when no pile args are given", function()
		assert.equal(CurrencyFeedbackRules.COIN_FLIGHT_ICON_SIZE, 115)
		assert.equal(CurrencyFeedbackRules.MIN_COIN_FLIGHT_COUNT, 14)
		assert.equal(CurrencyFeedbackRules.MAX_COIN_FLIGHT_COUNT, 22)
		assert.equal(CurrencyFeedbackRules.REDUCED_VFX_COIN_COUNT, 6)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false), 17)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true), 6)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, nil, nil), 17)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1, false), 14)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e100, false), 22)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(0, false), 0)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(NAN, false), 0)
	end)

	t.test("computeCoinFlightCount scales with pile fill ratio and dumbbell count", function()
		assert.equal(CurrencyFeedbackRules.PILE_MIN_COIN_FLIGHT_COUNT, 7)
		assert.equal(CurrencyFeedbackRules.PILE_MAX_COIN_FLIGHT_COUNT, 58)

		local function byRatio(ratio: number): number
			return CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, ratio)
		end
		local function byDumbbells(dumbbells: number): number
			return CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, nil, dumbbells)
		end

		-- The specified curve 7 + (ratio ^ 0.85) * 51 rounds to 9 at fillRatio 0.02.
		assert.equal(byRatio(0.001), 7)
		assert.equal(byRatio(0.02), 9)
		assert.equal(byRatio(0.5), 35)
		assert.equal(byRatio(1), 58)
		assert.equal(byRatio(5), 58)
		assert.truthy(byRatio(0.02) < byRatio(0.5) and byRatio(0.5) < byRatio(1))

		assert.equal(byDumbbells(1), 7)
		assert.equal(byDumbbells(37), byRatio(0.5))
		assert.equal(byDumbbells(73), 58)
		assert.equal(byDumbbells(500), 58)
		assert.truthy(byDumbbells(1) < byDumbbells(37) and byDumbbells(37) < byDumbbells(73))

		local previous = 0
		for dumbbells = 1, 73 do
			local count = byDumbbells(dumbbells)
			assert.truthy(count >= previous and count >= 7 and count <= 58)
			previous = count
		end

		-- A valid fill ratio wins over dumbbell count; pile size, not gold amount, drives the count.
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, 1, 1), 58)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e200, false, 0.5), 35)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(0, false, 1, 73), 0)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(NAN, true, 1, 73), 0)
	end)

	t.test("computeCoinFlightCount scales 4..12 with pile size under reduced VFX", function()
		assert.equal(CurrencyFeedbackRules.REDUCED_VFX_MAX_COIN_COUNT, 12)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, 0.02), 4)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, nil, 1), 4)
		local medium = CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, 0.5)
		assert.truthy(medium > 4 and medium < 12)
		assert.equal(medium, 8)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, 1), 12)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, nil, 73), 12)
		assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, 3), 12)
	end)

	t.test("computeCoinFlightStaggerSec grows from 0.16s to 1.45s with pile size", function()
		assert.equal(CurrencyFeedbackRules.COIN_STAGGER_MIN_SEC, 0.16)
		assert.equal(CurrencyFeedbackRules.COIN_STAGGER_MAX_SEC, 1.45)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(7), 0.16, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(32), 0.16 + 1.29 * (25 / 51), 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(58), 1.45, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(3), 0.16, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(100), 1.45, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(10, 0.5), 0.805, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(10, 1), 1.45, 1e-9)
		assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(10, 4), 1.45, 1e-9)
	end)

	t.test("computeCoinFlightSpecs stretches stagger and flight time for taller piles", function()
		local function specsFor(count: number, ratio: number?): { CurrencyFeedbackRules.CoinFlightSpec }
			return CurrencyFeedbackRules.computeCoinFlightSpecs(960, 540, 120, 1000, count, fixedRng, ratio)
		end

		local small = specsFor(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, 0.02), 0.02)
		local full = specsFor(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, 1), 1)
		assert.equal(#full, 58)
		assert.equal(#specsFor(200, 1), 58)
		assert.truthy(flightSpan(full) > flightSpan(small))
		assert.near(full[58].delaySec, 1.45 + 0.025, 1e-9)
		assert.near(full[1].durationSec, 0.48 + 0.24 + 0.11, 1e-9)
		assert.near(small[1].durationSec, 0.48 + 0.02 * 0.24 + 0.11, 1e-9)

		-- Same coin count (e.g. reduced VFX) still lasts longer for a fuller pile.
		assert.truthy(flightSpan(specsFor(10, 1)) > flightSpan(specsFor(10, 0.02)))

		-- Legacy callers keep the 0.28s stagger and unscaled duration.
		local legacy = specsFor(22, nil)
		assert.near(legacy[22].delaySec, 0.28 + 0.025, 1e-9)
		assert.near(legacy[1].durationSec, 0.48 + 0.11, 1e-9)

		-- Counts above the legacy max use the count-derived stagger.
		local large = specsFor(58, nil)
		assert.near(large[58].delaySec, 1.45 + 0.025, 1e-9)
		assert.near(large[1].durationSec, 0.48 + 0.11, 1e-9)
	end)

	t.test("invalid pile args degrade gracefully without NaN outputs", function()
		for _, invalid in INVALID_PILE_VALUES do
			assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, invalid, invalid), 17)
			assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, true, invalid, invalid), 6)
			assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, invalid, 73), 58)
			assert.equal(CurrencyFeedbackRules.computeCoinFlightCount(1e6, false, 1, invalid), 58)

			assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(58, invalid), 1.45, 1e-9)
			assert.near(CurrencyFeedbackRules.computeCoinFlightStaggerSec(invalid, invalid), 0.16, 1e-9)

			local specs = CurrencyFeedbackRules.computeCoinFlightSpecs(960, 540, 120, 1000, 12, fixedRng, invalid)
			assert.equal(#specs, 12)
			for _, spec in ipairs(specs) do
				assert.truthy(isFiniteNumber(spec.delaySec) and spec.delaySec >= 0)
				assert.near(spec.durationSec, 0.48 + 0.11, 1e-9)
			end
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
