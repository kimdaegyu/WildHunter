--!strict

local OfflineGoldPileRules = require("../../src/ReplicatedStorage/Shared/Rules/OfflineGoldPileRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("returns invisible empty pile for zero, negative, NaN, or infinite pending gold", function()
		for _, value in { 0, -100, NAN, math.huge, -math.huge } do
			local pile = OfflineGoldPileRules.computePile(value, 10)
			assert.equal(pile.visible, false)
			assert.equal(pile.dumbbellCount, 0)
			assert.equal(#pile.placements, 0)
			assert.truthy(pile.pickupRadius > 0)
		end
	end)

	t.test("scales dumbbell count monotonically up to MAX_DUMBBELLS including huge 1e200 gold", function()
		local small = OfflineGoldPileRules.computePile(5, 1)
		local medium = OfflineGoldPileRules.computePile(5000, 10)
		local huge = OfflineGoldPileRules.computePile(1e200, 1e190)

		assert.equal(small.visible, true)
		assert.truthy(small.dumbbellCount >= 1)
		assert.truthy(medium.dumbbellCount >= small.dumbbellCount)
		assert.equal(huge.visible, true)
		assert.equal(huge.dumbbellCount, OfflineGoldPileRules.MAX_DUMBBELLS)
		assert.equal(#huge.placements, OfflineGoldPileRules.MAX_DUMBBELLS)
	end)

	t.test("produces deterministic finite stacked placements across layers", function()
		local a = OfflineGoldPileRules.computePile(1e12, 1000)
		local b = OfflineGoldPileRules.computePile(1e12, 1000)
		assert.deepEqual(a, b)
		assert.equal(#a.placements, a.dumbbellCount)
		local maxLayerY = 0
		for index, item in a.placements do
			assert.equal(item.index, index)
			assert.truthy(item.x == item.x and math.abs(item.x) < 10)
			assert.truthy(item.y == item.y and item.y > 0)
			assert.truthy(item.z == item.z and math.abs(item.z) < 10)
			assert.truthy(item.scale > 0)
			if item.y > maxLayerY then
				maxLayerY = item.y
			end
		end
		assert.truthy(maxLayerY > 1.0, "multi-layer stack should rise above base layer")
	end)
end
