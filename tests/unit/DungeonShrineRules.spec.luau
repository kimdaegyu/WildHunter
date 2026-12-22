--!strict

local DungeonShrineRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonShrineRules")

return function(t: any)
	local assert = t.assert

	t.test("activates once with clamped attack and move bonuses and does not mutate the input", function()
		local state = DungeonShrineRules.createInitial()
		local result = DungeonShrineRules.activate(state, -7, 1000, 0.25, 0.2)
		assert.truthy(result.accepted)
		assert.equal(result.reason, nil)
		assert.equal(result.nextState.activated, true)
		assert.equal(result.nextState.activatedByUserId, -7)
		assert.equal(result.nextState.activatedAt, 1000)
		assert.equal(result.buff.atkMult, 1.25)
		assert.equal(result.buff.moveSpeedBonus, 0.2)
		assert.equal(state.activated, false)
		assert.equal(state.activatedByUserId, nil)
		assert.equal(state.activatedAt, nil)

		local again = DungeonShrineRules.activate(result.nextState, 3, 5000, 0.9, 0.4)
		assert.falsy(again.accepted)
		assert.equal(again.reason, "AlreadyActivated")
		assert.equal(again.buff, nil)
		assert.equal(again.nextState.activated, true)
		assert.equal(again.nextState.activatedByUserId, -7)
		again.nextState.activated = false
		assert.equal(result.nextState.activated, true)
	end)

	t.test("rejects a non-finite clock and clamps abnormal bonuses", function()
		local state = DungeonShrineRules.createInitial()
		local badNow = DungeonShrineRules.activate(state, 1, 0 / 0, 0.25, 0.2)
		assert.falsy(badNow.accepted)
		assert.equal(badNow.reason, "InvalidInput")
		assert.equal(badNow.buff, nil)
		assert.equal(state.activated, false)

		local infiniteNow = DungeonShrineRules.activate(state, 1, math.huge, 0.25, 0.2)
		assert.equal(infiniteNow.reason, "InvalidInput")
		assert.equal(state.activated, false)

		local negative = DungeonShrineRules.activate(DungeonShrineRules.createInitial(), 4, 20, -3, 0 / 0)
		assert.truthy(negative.accepted)
		assert.equal(negative.buff.atkMult, 1)
		assert.equal(negative.buff.moveSpeedBonus, 0)

		local huge = DungeonShrineRules.activate(DungeonShrineRules.createInitial(), 4, 20, 9, 4)
		assert.truthy(huge.accepted)
		assert.equal(huge.buff.atkMult, 2)
		assert.equal(huge.buff.moveSpeedBonus, 0.5)
		assert.truthy(huge.buff.atkMult <= 2)
		assert.truthy(huge.buff.moveSpeedBonus <= 0.5)
	end)

	t.test("buff strength does not depend on how much time has passed", function()
		local early = DungeonShrineRules.activate(DungeonShrineRules.createInitial(), 1, 10, 0.25, 0.2)
		local late = DungeonShrineRules.activate(DungeonShrineRules.createInitial(), 1, 100000, 0.25, 0.2)
		assert.equal(early.buff.atkMult, late.buff.atkMult)
		assert.equal(early.buff.moveSpeedBonus, late.buff.moveSpeedBonus)
		assert.equal(early.buff.atkMult, 1.25)
		assert.equal(early.buff.moveSpeedBonus, 0.2)
		assert.truthy(DungeonShrineRules.isBuffActive(early.buff, 10))
		assert.truthy(DungeonShrineRules.isBuffActive(early.buff, 100000))
		assert.truthy(DungeonShrineRules.isBuffActive(early.buff, -50))
		assert.falsy(DungeonShrineRules.isBuffActive(early.buff, 0 / 0))
		assert.falsy(DungeonShrineRules.isBuffActive(nil, 10))

		local atk, move, active =
			DungeonShrineRules.resolveActiveMultipliers(early.buff.atkMult, early.buff.moveSpeedBonus, true)
		local laterAtk, laterMove, laterActive =
			DungeonShrineRules.resolveActiveMultipliers(early.buff.atkMult, early.buff.moveSpeedBonus, true)
		assert.equal(atk, 1.25)
		assert.equal(move, 0.2)
		assert.equal(active, true)
		assert.equal(laterAtk, atk)
		assert.equal(laterMove, move)
		assert.equal(laterActive, active)
	end)

	t.test("restores base multipliers after the buff is cleared", function()
		local activeAtk, activeMove, active = DungeonShrineRules.resolveActiveMultipliers(1.25, 0.2, true)
		assert.equal(activeAtk, 1.25)
		assert.equal(activeMove, 0.2)
		assert.equal(active, true)

		local hugeAtk, hugeMove, hugeActive = DungeonShrineRules.resolveActiveMultipliers(9, 9, true)
		assert.equal(hugeAtk, 2)
		assert.equal(hugeMove, 0.5)
		assert.equal(hugeActive, true)

		local nanAtk, nanMove, nanActive = DungeonShrineRules.resolveActiveMultipliers(0 / 0, math.huge, true)
		assert.equal(nanAtk, 1)
		assert.equal(nanMove, 0)
		assert.equal(nanActive, true)

		local function assertCleared(flag: unknown)
			local atk, move, on = DungeonShrineRules.resolveActiveMultipliers(1.25, 0.2, flag)
			assert.equal(atk, 1)
			assert.equal(move, 0)
			assert.equal(on, false)
		end

		assertCleared(false)
		assertCleared(nil)
		assertCleared(0)
		assertCleared(1)
		assertCleared(50)
		assertCleared("true")
		assertCleared(0 / 0)
	end)
end
