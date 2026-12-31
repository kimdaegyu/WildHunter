--!strict

local SignboardUiRules = require("../../src/ReplicatedStorage/Shared/Rules/SignboardUiRules")

return function(t: any)
	local assert = t.assert

	t.test("evaluateUpgrade returns Affordable when gold >= nextCost", function()
		local view = SignboardUiRules.evaluateUpgrade(5, 1000, 500)
		assert.equal(view.state, "Affordable")
		assert.equal(view.currentLevel, 5)
		assert.equal(view.nextLevel, 6)
		assert.equal(view.cost, 500)
		assert.equal(view.buttonVariant, "Primary")
		assert.equal(view.canClick, true)
	end)

	t.test("evaluateUpgrade returns Affordable when gold == nextCost exactly", function()
		local view = SignboardUiRules.evaluateUpgrade(10, 2500, 2500)
		assert.equal(view.state, "Affordable")
		assert.equal(view.currentLevel, 10)
		assert.equal(view.nextLevel, 11)
		assert.equal(view.cost, 2500)
		assert.equal(view.buttonVariant, "Primary")
		assert.equal(view.canClick, true)
	end)

	t.test("evaluateUpgrade returns Unaffordable when gold < nextCost", function()
		local view = SignboardUiRules.evaluateUpgrade(3, 100, 500)
		assert.equal(view.state, "Unaffordable")
		assert.equal(view.currentLevel, 3)
		assert.equal(view.nextLevel, 4)
		assert.equal(view.cost, 500)
		assert.equal(view.buttonVariant, "Danger")
		assert.equal(view.canClick, false)
	end)

	t.test("evaluateUpgrade returns MaxLevel when nextCost is nil", function()
		local view = SignboardUiRules.evaluateUpgrade(20, 5000, nil)
		assert.equal(view.state, "MaxLevel")
		assert.equal(view.currentLevel, 20)
		assert.equal(view.nextLevel, nil)
		assert.equal(view.cost, nil)
		assert.equal(view.buttonVariant, "Neutral")
		assert.equal(view.canClick, false)
	end)

	t.test("evaluateUpgrade returns MaxLevel when nextCost is NaN", function()
		local view = SignboardUiRules.evaluateUpgrade(15, 1000, 0 / 0)
		assert.equal(view.state, "MaxLevel")
		assert.equal(view.currentLevel, 15)
		assert.equal(view.nextLevel, nil)
		assert.equal(view.cost, nil)
		assert.equal(view.buttonVariant, "Neutral")
		assert.equal(view.canClick, false)
	end)

	t.test("evaluateUpgrade returns MaxLevel when nextCost is Infinity", function()
		local view = SignboardUiRules.evaluateUpgrade(8, 2000, math.huge)
		assert.equal(view.state, "MaxLevel")
		assert.equal(view.currentLevel, 8)
		assert.equal(view.nextLevel, nil)
		assert.equal(view.cost, nil)
		assert.equal(view.buttonVariant, "Neutral")
		assert.equal(view.canClick, false)
	end)

	t.test("evaluateUpgrade returns MaxLevel when nextCost is negative", function()
		local view = SignboardUiRules.evaluateUpgrade(12, 3000, -100)
		assert.equal(view.state, "MaxLevel")
		assert.equal(view.currentLevel, 12)
		assert.equal(view.nextLevel, nil)
		assert.equal(view.cost, nil)
		assert.equal(view.buttonVariant, "Neutral")
		assert.equal(view.canClick, false)
	end)

	t.test("evaluateUpgrade normalizes invalid currentLevel to 1", function()
		local view = SignboardUiRules.evaluateUpgrade(0 / 0, 1000, 500)
		assert.equal(view.currentLevel, 1)
		local view2 = SignboardUiRules.evaluateUpgrade(-5, 1000, 500)
		assert.equal(view2.currentLevel, 1)
		local view3 = SignboardUiRules.evaluateUpgrade(0, 1000, 500)
		assert.equal(view3.currentLevel, 1)
	end)

	t.test("evaluateUpgrade normalizes invalid gold to 0", function()
		local view = SignboardUiRules.evaluateUpgrade(5, 0 / 0, 500)
		assert.equal(view.state, "Unaffordable")
		assert.equal(view.cost, 500)
		local view2 = SignboardUiRules.evaluateUpgrade(5, -100, 500)
		assert.equal(view2.state, "Unaffordable")
		assert.equal(view2.cost, 500)
	end)

	t.test("formatAvatarHeadshotUri returns empty string for invalid userId", function()
		assert.equal(SignboardUiRules.formatAvatarHeadshotUri(0 / 0), "")
		assert.equal(SignboardUiRules.formatAvatarHeadshotUri(0), "")
		assert.equal(SignboardUiRules.formatAvatarHeadshotUri(-1), "")
		assert.equal(SignboardUiRules.formatAvatarHeadshotUri(1.5), "")
		assert.equal(SignboardUiRules.formatAvatarHeadshotUri(math.huge), "")
	end)

	t.test("formatAvatarHeadshotUri returns valid URI for positive integer userId", function()
		local uri = SignboardUiRules.formatAvatarHeadshotUri(123456)
		assert.equal(uri, "rbxthumb://type=AvatarHeadShot&id=123456&w=180&h=180")
	end)

	t.test("formatAvatarHeadshotUri defaults to 180px when sizePx is nil", function()
		local uri = SignboardUiRules.formatAvatarHeadshotUri(999, nil)
		assert.equal(uri, "rbxthumb://type=AvatarHeadShot&id=999&w=180&h=180")
	end)

	t.test("formatAvatarHeadshotUri clamps sizePx to nearest allowed dimension", function()
		local uri100 = SignboardUiRules.formatAvatarHeadshotUri(1, 90)
		assert.truthy(string.find(uri100, "w=100&h=100"))
		local uri150 = SignboardUiRules.formatAvatarHeadshotUri(1, 140)
		assert.truthy(string.find(uri150, "w=150&h=150"))
		local uri180 = SignboardUiRules.formatAvatarHeadshotUri(1, 180)
		assert.truthy(string.find(uri180, "w=180&h=180"))
		local uri352 = SignboardUiRules.formatAvatarHeadshotUri(1, 300)
		assert.truthy(string.find(uri352, "w=352&h=352"))
		local uri420 = SignboardUiRules.formatAvatarHeadshotUri(1, 400)
		assert.truthy(string.find(uri420, "w=420&h=420"))
	end)

	t.test("formatAvatarHeadshotUri ignores invalid sizePx and defaults to 180", function()
		local uri1 = SignboardUiRules.formatAvatarHeadshotUri(123, 0 / 0)
		assert.truthy(string.find(uri1, "w=180&h=180"))
		local uri2 = SignboardUiRules.formatAvatarHeadshotUri(123, -50)
		assert.truthy(string.find(uri2, "w=180&h=180"))
		local uri3 = SignboardUiRules.formatAvatarHeadshotUri(123, math.huge)
		assert.truthy(string.find(uri3, "w=180&h=180"))
	end)

	t.test("resolveBorderStyle escalates thickness, ornaments, shimmer, and 3D material across Lv.1..10", function()
		local prevThickness = 0
		for lv = 1, 10 do
			local style = SignboardUiRules.resolveBorderStyle(lv, false)
			assert.equal(style.tier, lv)
			assert.truthy(style.outerThickness > prevThickness)
			prevThickness = style.outerThickness
			assert.equal(style.hasDoubleRim, lv >= 3)
			assert.equal(style.hasCornerAccents, lv >= 4)
			assert.equal(style.hasGradient, lv >= 5)
			assert.equal(style.animateShimmer, lv >= 7)
			if lv >= 7 then
				assert.truthy(style.shimmerSpeedDegPerSec > 0)
				assert.equal(style.frame3DMaterial, "Neon")
			elseif lv >= 3 then
				assert.equal(style.frame3DMaterial, "Metal")
			else
				assert.equal(style.frame3DMaterial, "Wood")
			end
		end

		-- Reduced VFX disables animated shimmer on high tiers.
		local reduced = SignboardUiRules.resolveBorderStyle(10, true)
		assert.equal(reduced.tier, 10)
		assert.equal(reduced.animateShimmer, false)
		assert.equal(reduced.shimmerSpeedDegPerSec, 0)

		-- Invalid / out-of-range levels clamp cleanly.
		assert.equal(SignboardUiRules.resolveBorderStyle(0 / 0, false).tier, 1)
		assert.equal(SignboardUiRules.resolveBorderStyle(-5, false).tier, 1)
		assert.equal(SignboardUiRules.resolveBorderStyle(99, false).tier, 10)
	end)

	t.test("computeBaseDummyExpPerSec divides EXP per hit by the tick interval", function()
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(10, 1), 10)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(25, 0.5), 50)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(100, 4), 25)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(1.39e12, 1), 1.39e12)
	end)

	t.test("computeBaseDummyExpPerSec guards invalid EXP and falls back to a 1s tick", function()
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(nil, 1), 0)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec("10" :: any, 1), 0)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(62.5, nil), 62.5)
		for _, invalid in { 0, -10, 0 / 0, math.huge, -math.huge } do
			assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(invalid, 1), 0)
			assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(62.5, invalid), 62.5)
		end
		-- Overflowing and underflowing results are rejected.
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(1e308, 0.01), 0)
		assert.equal(SignboardUiRules.computeBaseDummyExpPerSec(5e-324, 1e10), 0)
	end)
end
