--!strict

local CageHatchCutsceneRules = require("../../src/ReplicatedStorage/Shared/Rules/CageHatchCutsceneRules")

return function(t: any)
	local assert = t.assert

	local function config(duration: number?): CageHatchCutsceneRules.CutsceneConfig
		return CageHatchCutsceneRules.defaultConfig(duration)
	end

	local function sample(elapsed: number, duration: number?, gradeId: number?): CageHatchCutsceneRules.CutsceneSample
		return CageHatchCutsceneRules.evaluate(elapsed, config(duration), gradeId)
	end

	local function atU(u: number, gradeId: number?): CageHatchCutsceneRules.CutsceneSample
		local current = config()
		return CageHatchCutsceneRules.evaluate(u * current.durationSec, current, gradeId)
	end

	t.test("default duration is 2.25 and extreme overrides clamp to 1.5..4", function()
		local standard = config()
		assert.near(standard.durationSec, 2.25, 1e-6)
		assert.near(standard.approachEndU, 0.155, 1e-6)
		assert.near(standard.wobbleEndU, 0.533, 1e-6)
		assert.near(standard.revealEndU, 0.778, 1e-6)
		assert.near(standard.failsafePadSec, 1.25, 1e-6)

		assert.near(config(0).durationSec, 1.5, 1e-6)
		assert.near(config(-8).durationSec, 1.5, 1e-6)
		assert.near(config(100).durationSec, 4, 1e-6)
		assert.near(config(0 / 0).durationSec, 2.25, 1e-6)
		assert.near(config(math.huge).durationSec, 2.25, 1e-6)

		local watchdog = CageHatchCutsceneRules.computeWatchdogSeconds(standard)
		assert.truthy(watchdog > standard.durationSec)
		assert.near(watchdog, standard.durationSec + 1.25, 1e-6)

		local short = config(0.1)
		local shortWatch = CageHatchCutsceneRules.computeWatchdogSeconds(short)
		assert.truthy(shortWatch > short.durationSec)
		assert.near(shortWatch, 1.5 + 1.25, 1e-6)
	end)

	t.test("phases run Approach, Wobble, PopReveal, Settle, then Done", function()
		assert.equal(atU(0).phase, "Approach")
		assert.equal(atU(0.155 - 0.001).phase, "Approach")
		assert.equal(atU(0.155).phase, "Wobble")
		assert.equal(atU(0.533 - 0.001).phase, "Wobble")
		assert.equal(atU(0.533).phase, "PopReveal")
		assert.equal(atU(0.778 - 0.001).phase, "PopReveal")
		assert.equal(atU(0.778).phase, "Settle")
		assert.equal(atU(0.999).phase, "Settle")
		assert.equal(atU(1).phase, "Done")
		assert.equal(sample(9).phase, "Done")
		assert.truthy(sample(9).done)
		assert.near(sample(9).u, 1, 1e-6)
	end)

	t.test("wobble beats escalate 1 to 3 and peak roll follows 12, 20, 26", function()
		local current = config()
		local span = current.wobbleEndU - current.approachEndU
		local function uForW(w: number): number
			return current.approachEndU + span * w
		end

		assert.equal(atU(0.1).wobbleBeatIndex, 0)
		assert.equal(atU(uForW(0.1)).wobbleBeatIndex, 1)
		assert.equal(atU(uForW(0.32)).wobbleBeatIndex, 2)
		assert.equal(atU(uForW(0.5)).wobbleBeatIndex, 2)
		assert.equal(atU(uForW(0.65)).wobbleBeatIndex, 3)
		assert.equal(atU(uForW(0.9)).wobbleBeatIndex, 3)
		assert.equal(atU(1).wobbleBeatIndex, 0)

		local function peakRoll(w0: number, w1: number): number
			local peak = 0
			for step = 0, 480 do
				local w = w0 + (w1 - w0) * (step / 480)
				local roll = math.abs(atU(uForW(w)).cageRollDeg)
				if roll > peak then
					peak = roll
				end
			end
			return peak
		end

		assert.near(peakRoll(0, 0.319), 12, 0.05)
		assert.near(peakRoll(0.32, 0.649), 20, 0.05)
		assert.near(peakRoll(0.65, 1), 26, 0.05)

		local early = atU(uForW(0.16))
		local late = atU(uForW(0.99))
		assert.near(early.cageScale, 1, 1e-4)
		assert.near(early.cageHopStuds, 0.35, 0.02)
		assert.truthy(late.cageScale > 1.1)
		assert.near(atU(uForW(0.995)).cageScale, 1.16, 0.015)
	end)

	t.test("cage hides and the beast pops once at wobbleEndU", function()
		local before = atU(0.533 - 0.002)
		assert.truthy(before.cageVisible)
		assert.falsy(before.beastVisible)
		assert.falsy(before.popped)

		local pop = atU(0.533)
		assert.falsy(pop.cageVisible)
		assert.truthy(pop.beastVisible)
		assert.truthy(pop.popped)
		assert.equal(pop.phase, "PopReveal")

		local transitions = 0
		local wasPopped = false
		for step = 0, 400 do
			local popped = atU(step / 400).popped
			if popped and not wasPopped then
				transitions += 1
			end
			if wasPopped then
				assert.truthy(popped)
			end
			wasPopped = popped
		end
		assert.equal(transitions, 1)
		assert.truthy(atU(1).popped)
		assert.truthy(atU(1).beastVisible)
		assert.falsy(atU(1).cageVisible)
	end)

	t.test("beast scale starts near 0.05, overshoots, then settles at 1", function()
		local start = atU(0.533)
		assert.near(start.beastScale, 0.05, 0.005)
		assert.near(start.beastHopStuds, 0, 1e-4)

		local peak = 0
		local current = config()
		for step = 0, 240 do
			local u = current.wobbleEndU + (current.revealEndU - current.wobbleEndU) * (step / 240)
			local scale = atU(u).beastScale
			if scale > peak then
				peak = scale
			end
		end
		assert.truthy(peak > 1)
		assert.near(peak, 1.15, 0.02)
		assert.near(atU(0.778).beastScale, 1, 0.01)
		assert.near(atU(1).beastScale, 1, 1e-4)

		local mid = atU(current.wobbleEndU + (current.revealEndU - current.wobbleEndU) * 0.5)
		assert.near(mid.beastHopStuds, 1.4, 0.02)
	end)

	t.test("camera fov and letterbox open at 70 and 0 and close the same way", function()
		local opened = atU(0)
		local closed = atU(1)
		assert.near(opened.cameraFov, 70, 1e-4)
		assert.near(closed.cameraFov, 70, 1e-4)
		assert.near(opened.letterboxAlpha, 0, 1e-4)
		assert.near(closed.letterboxAlpha, 0, 1e-4)
		assert.near(opened.cameraBlendIn, 0, 1e-4)
		assert.near(closed.cameraBlendIn, 0, 1e-4)
		assert.near(atU(0.4).cameraBlendIn, 1, 1e-4)
		assert.near(atU(0.4).letterboxAlpha, 1, 1e-4)

		local current = config()
		local tightest = 70
		local widest = 50
		for step = 0, 360 do
			local fov = atU(step / 360).cameraFov
			tightest = math.min(tightest, fov)
			widest = math.max(widest, fov)
		end
		assert.near(tightest, 50, 0.05)
		assert.truthy(widest >= 64 - 0.05)
		assert.truthy(widest <= 70)
	end)

	t.test("banner fades in after the pop and out during settle", function()
		assert.near(atU(0.56).bannerAlpha, 0, 1e-4)
		assert.truthy(atU(0.6).bannerAlpha > 0.2)
		assert.near(atU(0.7).bannerAlpha, 1, 1e-4)
		local settle = atU(0.9)
		assert.truthy(settle.bannerAlpha < 1)
		assert.truthy(settle.bannerAlpha > 0)
		assert.near(atU(1).bannerAlpha, 0, 1e-4)
	end)

	t.test("NaN and negative elapsed stay at the start and motion stays clamped", function()
		local nanSample = sample(0 / 0, nil, 0 / 0)
		assert.equal(nanSample.phase, "Approach")
		assert.near(nanSample.u, 0, 1e-6)
		assert.falsy(nanSample.done)
		assert.near(nanSample.cameraFov, 70, 1e-4)

		local negative = sample(-4, nil, -2)
		assert.equal(negative.phase, "Approach")
		assert.near(negative.u, 0, 1e-6)
		assert.near(negative.cageRollDeg, 0, 1e-6)

		local broken = CageHatchCutsceneRules.evaluate(1, {
			durationSec = 0 / 0,
			approachEndU = 5,
			wobbleEndU = -1,
			revealEndU = 0 / 0,
			failsafePadSec = 0,
		}, 9)
		assert.equal(broken.phase, "Wobble")
		local brokenWatch = CageHatchCutsceneRules.computeWatchdogSeconds({
			durationSec = 99,
			approachEndU = 0,
			wobbleEndU = 0,
			revealEndU = 0,
			failsafePadSec = -5,
		})
		assert.truthy(brokenWatch > 4)
		assert.near(brokenWatch, 4 + 1.25, 1e-6)

		for step = 0, 200 do
			local elapsed = (step / 200) * 2.25
			for _, gradeId in { 1, 4, 5 } do
				local frame = sample(elapsed, nil, gradeId)
				assert.truthy(frame.cageRollDeg <= 26 and frame.cageRollDeg >= -26)
				assert.truthy(frame.cageHopStuds >= 0 and frame.cageHopStuds <= 0.65)
				assert.truthy(frame.cageScale >= 1 and frame.cageScale <= 1.16)
				assert.truthy(frame.beastScale >= 0.05 and frame.beastScale <= 1.16)
				assert.truthy(frame.beastHopStuds >= 0 and frame.beastHopStuds <= 1.4)
				assert.truthy(frame.letterboxAlpha >= 0 and frame.letterboxAlpha <= 1)
				assert.truthy(frame.bannerAlpha >= 0 and frame.bannerAlpha <= 1)
				assert.truthy(frame.cageGlowAlpha >= 0 and frame.cageGlowAlpha <= 1)
				assert.truthy(frame.cameraBlendIn >= 0 and frame.cameraBlendIn <= 1)
				assert.truthy(frame.cameraFov >= 50 and frame.cameraFov <= 70)
				assert.truthy(frame.u >= 0 and frame.u <= 1)
			end
		end

		local legendary = atU(0.5, 5)
		local common = atU(0.5, 1)
		assert.truthy(legendary.cageGlowAlpha > common.cageGlowAlpha)
	end)
end
