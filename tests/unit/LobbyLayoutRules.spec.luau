--!strict

local LobbyLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/LobbyLayoutRules")

local CONFIG = {
	maxPlayers = 12,
	plotCenterDist = 130,
	plotSideLength = 44,
	dummyOffset = 28,
}

local function xzLength(point: { x: number, z: number }): number
	return math.sqrt(point.x * point.x + point.z * point.z)
end

local function dotTowardOrigin(center: { x: number, z: number }, facing: { x: number, z: number }): number
	local length = xzLength(center)
	return facing.x * (-center.x / length) + facing.z * (-center.z / length)
end

return function(t: any)
	local assert = t.assert

	t.test("places 12 inward-facing plots on the configured radius", function()
		local plots = LobbyLayoutRules.computeAllPlots(CONFIG)
		assert.equal(#plots, 12)
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, CONFIG.plotSideLength))
		assert.equal(plots[1].penInnerHalfSize, 19)
		assert.near(plots[1].angleRad, 0)
		assert.near(plots[2].angleRad, 2 * math.pi / 12)
		assert.near(plots[1].plotCenter.x, 130)
		assert.near(plots[1].plotCenter.z, 0)
		assert.equal(plots[1].plotCenter.y, 0)

		for _, plot in plots do
			assert.near(xzLength(plot.plotCenter), CONFIG.plotCenterDist)
			assert.near(xzLength(plot.dummyPos), CONFIG.plotCenterDist - CONFIG.dummyOffset)
			assert.near(dotTowardOrigin(plot.plotCenter, plot.facingToOrigin), 1, 1e-9)
			assert.near(dotTowardOrigin(plot.plotCenter, plot.dummyFacing), 1, 1e-9)
			assert.equal(plot.dummyFacing.x, plot.facingToOrigin.x)
			assert.equal(plot.dummyFacing.z, plot.facingToOrigin.z)
			assert.equal(#plot.eggLocalOffsets, 4)
			local seen: { [string]: boolean } = {}
			for _, offset in plot.eggLocalOffsets do
				assert.truthy(math.abs(offset.x) < plot.penInnerHalfSize)
				assert.truthy(math.abs(offset.z) < plot.penInnerHalfSize)
				assert.truthy(offset.z > 0)
				seen[string.format("%.3f,%.3f", offset.x, offset.z)] = true
			end
			local unique = 0
			for _ in seen do
				unique += 1
			end
			assert.equal(unique, 4)
		end

		local raised = LobbyLayoutRules.computeAllPlots({
			maxPlayers = 12,
			plotCenterDist = 130,
			plotSideLength = 44,
			dummyOffset = 28,
			groundY = 5,
		})
		assert.equal(raised[1].plotCenter.y, 5)
		assert.equal(raised[1].dummyPos.y, 5)
	end)

	t.test("rejects overlapping plots and a duplicated center", function()
		local plots = LobbyLayoutRules.computeAllPlots(CONFIG)
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping(plots, 80))
		assert.falsy(LobbyLayoutRules.checkPlotsNonOverlapping({ plots[1], plots[1] }, 44))
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping({ plots[1] }, 44))
		assert.truthy(LobbyLayoutRules.checkPlotsNonOverlapping({}, 44))
	end)

	t.test("assigns the lowest free slot and rejects the 13th player", function()
		local state = LobbyLayoutRules.createState(12)
		for userId = 1, 12 do
			local ok, nextState, slotIndex = LobbyLayoutRules.assignSlot(state, userId)
			assert.truthy(ok)
			assert.equal(slotIndex, userId)
			assert.equal(state.slotByUser[userId], nil)
			state = nextState
		end

		local fullOk, reason = LobbyLayoutRules.assignSlot(state, 99)
		assert.falsy(fullOk)
		assert.equal(reason, "LobbyFull")
		assert.equal(state.slotByUser[99], nil)

		local occupied = state.slotByUser[4]
		local againOk, againState, againSlot = LobbyLayoutRules.assignSlot(state, 4)
		assert.truthy(againOk)
		assert.equal(againSlot, occupied)
		assert.equal(againState.ownerBySlot[5], 5)

		state = LobbyLayoutRules.releaseSlot(state, 1)
		assert.equal(state.slotByUser[1], nil)
		assert.equal(state.ownerBySlot[1], nil)
		local reusedOk, reusedState, reusedSlot = LobbyLayoutRules.assignSlot(state, 99)
		assert.truthy(reusedOk)
		assert.equal(reusedSlot, 1)
		assert.equal(reusedState.ownerBySlot[1], 99)
		assert.equal(reusedState.slotByUser[2], 2)
	end)

	t.test("allows PVP damage only when both hunters opted in", function()
		local _, withFirst, firstSlot = LobbyLayoutRules.assignSlot(LobbyLayoutRules.createState(12), 10)
		local _, state = LobbyLayoutRules.assignSlot(withFirst, 20)
		assert.equal(firstSlot, 1)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 10))

		state = LobbyLayoutRules.setPvpEnabled(state, 10, true)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.equal(LobbyLayoutRules.getWeaponAttachmentName(false), "WeaponSheath")
		assert.equal(LobbyLayoutRules.getWeaponAttachmentName(true), "WeaponGrip")

		state = LobbyLayoutRules.setPvpEnabled(state, 20, true)
		assert.truthy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.truthy(LobbyLayoutRules.canPvpDamage(state, 20, 10))
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 10))

		state = LobbyLayoutRules.setPvpEnabled(state, 20, false)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))

		state = LobbyLayoutRules.setPvpEnabled(state, 20, true)
		state = LobbyLayoutRules.releaseSlot(state, 20)
		assert.falsy(LobbyLayoutRules.canPvpDamage(state, 10, 20))
		assert.equal(state.pvpEnabledByUser[20], nil)
	end)
end
