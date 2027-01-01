--!strict
local Rules = require("../../src/ReplicatedStorage/Shared/Rules/CagePlaceCutsceneRules")

return function(t: any)
	local cfg = Rules.defaultConfig()
	local function at(u: number, grade: number?)
		return Rules.evaluate(u * cfg.durationSec, cfg, grade)
	end
	t.test("placement defaults, duration bounds and watchdog", function()
		t.assert.truthy(
			cfg.durationSec == 2.05 and cfg.approachEndU == 0.14 and cfg.flyInEndU == 0.48 and cfg.impactEndU == 0.78
		)
		t.assert.truthy(cfg.failsafePadSec == 1.25)
		t.assert.near(Rules.computeWatchdogSeconds(cfg), 3.3, 1e-6)
		t.assert.truthy(Rules.defaultConfig(-1).durationSec == 1.4 and Rules.defaultConfig(99).durationSec == 3.5)
		for _, bad in { 0 / 0, math.huge, -math.huge } do
			t.assert.truthy(Rules.defaultConfig(bad).durationSec == 2.05)
			t.assert.truthy(Rules.evaluate(bad, cfg, bad).u == 0)
		end
	end)
	t.test("phase boundaries and visibility", function()
		for _, pair in
			{
				{ 0, "Approach" },
				{ 0.13999, "Approach" },
				{ 0.14, "FlyIn" },
				{ 0.47999, "FlyIn" },
				{ 0.48, "Impact" },
				{ 0.77999, "Impact" },
				{ 0.78, "Settle" },
				{ 1, "Done" },
			}
		do
			local s = at(pair[1] :: number)
			t.assert.truthy(
				s.phase == pair[2] and s.cageVisible == (s.phase ~= "Approach") and s.done == (s.phase == "Done")
			)
		end
	end)
	t.test("flight peaks midway and lands exactly once", function()
		t.assert.truthy(at(0.31).flyArcHeightStuds > 10.99)
		local landed = false
		local transitions = 0
		for i = 0, 1100 do
			local s = at(i / 1000)
			if s.landed ~= landed then
				transitions += 1
			end
			landed = s.landed
			t.assert.truthy(landed == (i >= 480))
			if landed then
				t.assert.truthy(s.flyAlpha == 1 and s.flyArcHeightStuds == 0 and s.cageSpinDeg == 0)
			end
		end
		t.assert.truthy(transitions == 1)
	end)
	t.test("landing compresses, rebounds and settles", function()
		local hit = at(0.48)
		t.assert.truthy(hit.cageScaleX > 1 and hit.cageScaleY < 1 and not hit.tamingActive)
		t.assert.truthy(at(0.52).cageHopStuds > 0.4 and at(0.52).cageScaleY > 1)
		t.assert.truthy(at(0.56).tamingActive and at(0.7).bannerAlpha == 1)
		for _, u in { 0.78, 0.9, 1 } do
			local s = at(u)
			t.assert.truthy(s.cageScaleX == 1 and s.cageScaleY == 1 and s.cageRollDeg == 0 and s.cageHopStuds == 0)
		end
		t.assert.truthy(at(1).bannerAlpha == 0 and at(1).cameraBlendIn == 0 and at(1).letterboxAlpha == 0)
	end)
	t.test("camera and fades stay bounded at every duration", function()
		for _, seconds in { 1.4, 2.05, 3.5 } do
			local config = Rules.defaultConfig(seconds)
			t.assert.truthy(Rules.computeWatchdogSeconds(config) > seconds)
			for i = 0, 1000 do
				local s = Rules.evaluate(i / 1000 * seconds, config, 5)
				for _, alpha in
					{ s.cameraBlendIn, s.letterboxAlpha, s.padRingAlpha, s.bannerAlpha, s.flyAlpha, s.cageGlowAlpha }
				do
					t.assert.truthy(alpha >= 0 and alpha <= 1)
				end
				t.assert.truthy(s.cameraFov >= 54 and s.cameraFov <= 70)
			end
		end
	end)
	t.test("shouldPlayForAction only allows carried cage and starter egg placement", function()
		t.assert.truthy(Rules.shouldPlayForAction("PlaceCarriedCage"))
		t.assert.truthy(Rules.shouldPlayForAction("PlaceStarterEgg"))
		t.assert.falsy(Rules.shouldPlayForAction("PlaceStoredCage"))
		t.assert.falsy(Rules.shouldPlayForAction(nil))
		t.assert.falsy(Rules.shouldPlayForAction(""))
		t.assert.falsy(Rules.shouldPlayForAction("HatchEgg"))
		t.assert.falsy(Rules.shouldPlayForAction("UnknownAction"))
	end)
	t.test("high grade impact glow peaks above standard glow", function()
		for i = 1, 5 do
			t.assert.truthy(at(0.3, i).cageGlowAlpha == 0)
			t.assert.truthy(at(0.48, i).cageGlowAlpha == (if i >= 4 then 1 else 0.75))
			t.assert.truthy(at(1, i).cageGlowAlpha == 0.55)
		end
	end)
end
