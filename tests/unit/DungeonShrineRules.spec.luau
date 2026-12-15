--!strict

local DungeonShrineRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonShrineRules")

return function(t: any)
	local assert = t.assert

	t.test("activates once with clamped attack and move bonuses and does not mutate the input", function()
		local state = DungeonShrineRules.createInitial()
		local result = DungeonShrineRules.activate(state, -7, 1000, 60, 0.25, 0.2)
		assert.truthy(result.accepted)
		assert.equal(result.reason, nil)
		assert.equal(result.nextState.activated, true)
		assert.equal(result.nextState.activatedByUserId, -7)
		assert.equal(result.nextState.activatedAt, 1000)
		assert.equal(result.buff.atkMult, 1.25)
		assert.equal(result.buff.moveSpeedBonus, 0.2)
		assert.equal(result.buff.expiresAt, 1060)
		assert.equal(state.activated, false)
		assert.equal(state.activatedByUserId, nil)
		assert.equal(state.activatedAt, nil)
		assert.truthy(DungeonShrineRules.isBuffActive(result.buff, 1059.9))
		assert.falsy(DungeonShrineRules.isBuffActive(result.buff, 1060))

		local again = DungeonShrineRules.activate(result.nextState, 3, 1000, 60, 0.25, 0.2)
		assert.falsy(again.accepted)
		assert.equal(again.reason, "AlreadyActivated")
		assert.equal(again.buff, nil)
		assert.equal(again.nextState.activated, true)
		again.nextState.activated = false
		assert.equal(result.nextState.activated, true)
	end)

	t.test("rejects a non-finite clock or a non-positive duration", function()
		local state = DungeonShrineRules.createInitial()
		local badNow = DungeonShrineRules.activate(state, 1, 0 / 0, 60, 0.25, 0.2)
		assert.falsy(badNow.accepted)
		assert.equal(badNow.reason, "InvalidInput")
		assert.equal(state.activated, false)

		local zeroDuration = DungeonShrineRules.activate(state, 1, 10, 0, 0.25, 0.2)
		assert.equal(zeroDuration.reason, "InvalidInput")
		local infiniteDuration = DungeonShrineRules.activate(state, 1, 10, math.huge, 0.25, 0.2)
		assert.equal(infiniteDuration.reason, "InvalidInput")
		assert.equal(state.activated, false)
	end)

	t.test("clamps excessive attack and move bonuses", function()
		local state = DungeonShrineRules.createInitial()
		local result = DungeonShrineRules.activate(state, 4, 20, 60, 9, 4)
		assert.truthy(result.accepted)
		assert.equal(result.buff.atkMult, 2)
		assert.equal(result.buff.moveSpeedBonus, 0.5)
		assert.truthy(result.buff.atkMult <= 2)
		assert.truthy(result.buff.moveSpeedBonus <= 0.5)

		local negative = DungeonShrineRules.activate(DungeonShrineRules.createInitial(), 4, 20, 60, -3, 0 / 0)
		assert.equal(negative.buff.atkMult, 1)
		assert.equal(negative.buff.moveSpeedBonus, 0)
	end)

	t.test("resolves active multipliers before expiry and drops them at expiry or bad timestamps", function()
		local atk, move, remaining = DungeonShrineRules.resolveActiveMultipliers(1.25, 0.2, 50, 40)
		assert.equal(atk, 1.25)
		assert.equal(move, 0.2)
		assert.equal(remaining, 10)

		local hugeAtk, hugeMove, hugeRemaining = DungeonShrineRules.resolveActiveMultipliers(9, 9, 50, 40)
		assert.equal(hugeAtk, 2)
		assert.equal(hugeMove, 0.5)
		assert.equal(hugeRemaining, 10)

		local nanAtk, nanMove, nanRemaining = DungeonShrineRules.resolveActiveMultipliers(0 / 0, math.huge, 50, 40)
		assert.equal(nanAtk, 1)
		assert.equal(nanMove, 0)
		assert.equal(nanRemaining, 10)

		local function assertInactive(untilServer: unknown, nowServer: number)
			local inactiveAtk, inactiveMove, inactiveRemaining =
				DungeonShrineRules.resolveActiveMultipliers(1.25, 0.2, untilServer, nowServer)
			assert.equal(inactiveAtk, 1)
			assert.equal(inactiveMove, 0)
			assert.equal(inactiveRemaining, 0)
		end

		assertInactive(40, 40)
		assertInactive(40, 41)
		assertInactive(nil, 40)
		assertInactive(0 / 0, 40)
		assertInactive(math.huge, 40)
		assertInactive(50, 0 / 0)
		assertInactive(50, math.huge)
	end)
end
