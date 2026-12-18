--!strict

local BossPoseRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPoseRules")

return function(t: any)
	local assert = t.assert

	t.test("dead fall-back returns 0 when bone depth is missing so frame 0 never drops underground", function()
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, nil, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, nil, nil), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 0 / 0, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, math.huge, 1.2), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, -math.huge, 1.2), 0)
	end)

	t.test("dead fall-back lifts a sinking back and clamps the lift to the standing foot offset", function()
		-- lowest surface 8.4 is 1.2 below the 7.2 standing soles.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 7.2, 1.2), 1.2, 1e-6)
		assert.truthy(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 8.0, 1.2) > 0)
		-- Huge sink still cannot lift more than the standing offset.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 40, 4), 7.2, 1e-6)
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, 1.2), 2.2, 1e-6)
	end)

	t.test("dead fall-back lowers a floating body without sinking past the back surface", function()
		-- Surface depth 1.5 is 3.5 above the 5-stud soles. maxDrop = 5 - 0.6 = 4.4.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 1, 0.5), -3.5, 1e-6)
		local extreme = BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 0, 0)
		assert.truthy(extreme <= 0)
		assert.near(extreme, -4.4, 1e-6)
		assert.truthy(extreme >= -(5 - math.max(0.6, 0)))
		-- Thicker back shortens the allowed drop: maxDrop = 7.2 - 1.5 = 5.7.
		local padded = BossPoseRules.resolveDeadFallBackGroundOffsetY(7.2, 0, 1.5)
		assert.truthy(padded <= 0)
		assert.near(padded, -(7.2 - 1.5), 1e-6)
	end)

	t.test("dead fall-back ignores a small float and rejects bad standing or thickness input", function()
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.9, 0), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.85, 0), 0)
		assert.truthy(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 4.5, 0) < 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(0, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(-2, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(0 / 0, 4, 1), 0)
		assert.equal(BossPoseRules.resolveDeadFallBackGroundOffsetY(math.huge, 4, 1), 0)
		-- Negative / non-finite thickness is treated as 0, so this still lifts.
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, -3), 1, 1e-6)
		assert.near(BossPoseRules.resolveDeadFallBackGroundOffsetY(5, 6, 0 / 0), 1, 1e-6)
	end)

	t.test("skinned dead fall-back pose tilts backward to -88 deg on top of floor with bounce", function()
		local p0, y0 = BossPoseRules.resolveSkinnedDeadFallBackPose(0, 6.0, 2.2)
		assert.near(p0, 0, 1e-6)
		assert.near(y0, 0, 1e-6)

		local pMid, yMid = BossPoseRules.resolveSkinnedDeadFallBackPose(0.50, 6.0, 2.2)
		assert.truthy(pMid < 0 and pMid > -88)
		assert.truthy(yMid < 0 and yMid > (2.2 - 6.0))

		local pBounce, yBounce = BossPoseRules.resolveSkinnedDeadFallBackPose(0.95, 6.0, 2.2)
		assert.near(pBounce, -88, 1e-6)
		assert.truthy(yBounce > (2.2 - 6.0))

		local pRest, yRest = BossPoseRules.resolveSkinnedDeadFallBackPose(2.5, 6.0, 2.2)
		assert.near(pRest, -88, 1e-6)
		assert.near(yRest, 2.2 - 6.0, 1e-6)
	end)
end
