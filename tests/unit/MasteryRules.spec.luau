--!strict

local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local MasteryRules = require("../../src/ReplicatedStorage/Shared/Rules/MasteryRules")

return function(t: any)
	local assert = t.assert

	local function freshState()
		return {
			dummyLevel = 1,
			gold = 0,
			masteryByWeapon = {
				Greatsword = 0,
				Hammer = 0,
				DualBlades = 0,
				Staff = 0,
			},
		}
	end

	local function baseConfig()
		return {
			damagePctPerPoint = 1,
			dummyLevels = {
				[1] = { upgradeGoldCost = 0, masteryPerHit = 2 },
				[2] = { upgradeGoldCost = 80, masteryPerHit = 1.45 },
			},
		}
	end

	t.test("keeps weapon mastery pools separate", function()
		local state = freshState()
		local config = baseConfig()
		assert.truthy(MasteryRules.isValidWeaponType("Greatsword"))
		assert.falsy(MasteryRules.isValidWeaponType("Bow"))

		local ok, nextState, updated = MasteryRules.applyDummyHit(state, config, "Greatsword", 3)
		assert.truthy(ok)
		assert.equal(updated, 6)
		assert.equal(nextState.masteryByWeapon.Greatsword, 6)
		assert.equal(nextState.masteryByWeapon.Staff, 0)
		assert.equal(nextState.masteryByWeapon.Hammer, 0)
		assert.equal(nextState.masteryByWeapon.DualBlades, 0)
		assert.equal(state.masteryByWeapon.Greatsword, 0)

		local invalid, reason = MasteryRules.applyDummyHit(state, config, "Bow", 1)
		assert.falsy(invalid)
		assert.equal(reason, "InvalidWeapon")
	end)

	t.test("counts a fractional hit as whole hits and defaults a missing count to one", function()
		local state = freshState()
		local config = baseConfig()
		local _, fromNil = MasteryRules.applyDummyHit(state, config, "Hammer", nil)
		assert.equal(fromNil.masteryByWeapon.Hammer, 2)

		local _, fromFraction = MasteryRules.applyDummyHit(state, config, "DualBlades", 2.9)
		assert.equal(fromFraction.masteryByWeapon.DualBlades, 4)
	end)

	t.test("keeps a 1e100 mastery pool finite and scales the damage multiplier", function()
		local state = freshState()
		state.masteryByWeapon.Greatsword = 1e100
		local multiplier = MasteryRules.getDamageMultiplier(state.masteryByWeapon.Greatsword, 1)
		assert.equal(multiplier, 1 + (1e100 * 1) / 100)
		assert.truthy(multiplier == multiplier)
		assert.truthy(multiplier < math.huge)
		assert.equal(MasteryRules.getDamageMultiplier(0, nil), 1)
		assert.equal(MasteryRules.getDamageMultiplier(100, 1), 2)

		local config = baseConfig()
		config.dummyLevels[1].masteryPerHit = 1e100
		local ok, nextState, updated = MasteryRules.applyDummyHit(freshState(), config, "Staff", 1)
		assert.truthy(ok)
		assert.equal(updated, 1e100)
		assert.truthy(updated <= BigNumberRules.MAX_CAP)
		assert.equal(nextState.masteryByWeapon.Greatsword, 0)
		assert.truthy(MasteryRules.getDamageMultiplier(updated, 1) < math.huge)
	end)

	t.test("upgrades the dummy for exact gold and rejects a short or maxed wallet", function()
		local config = baseConfig()
		local state = freshState()
		state.gold = 80
		state.dummyLevel = 1
		local ok, upgraded = MasteryRules.upgradeDummy(state, config)
		assert.truthy(ok)
		assert.equal(upgraded.dummyLevel, 2)
		assert.equal(upgraded.gold, 0)
		assert.equal(state.dummyLevel, 1)
		assert.equal(state.gold, 80)

		state.gold = 79
		local poor, poorReason = MasteryRules.upgradeDummy(state, config)
		assert.falsy(poor)
		assert.equal(poorReason, "InsufficientGold")

		local maxed = freshState()
		maxed.dummyLevel = 2
		maxed.gold = 100000
		local capped, cappedReason = MasteryRules.upgradeDummy(maxed, config)
		assert.falsy(capped)
		assert.equal(cappedReason, "MaxLevel")
	end)

	t.test("scales dummy mastery gain by the equipment bonus", function()
		local config = baseConfig()
		local state = freshState()
		local ok, nextState, updated = MasteryRules.applyDummyHit(state, config, "Greatsword", 1, 1.5)
		assert.truthy(ok)
		assert.equal(updated, 3)
		assert.equal(nextState.masteryByWeapon.Greatsword, 3)
		assert.equal(state.masteryByWeapon.Greatsword, 0)

		local _, plain = MasteryRules.applyDummyHit(state, config, "Staff", 2, 0)
		assert.equal(plain.masteryByWeapon.Staff, 4)
		local _, invalid = MasteryRules.applyDummyHit(state, config, "Hammer", 1, 0 / 0)
		assert.equal(invalid.masteryByWeapon.Hammer, 2)
	end)
end
