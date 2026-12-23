--!strict

local fs = require("@lune/fs")
local BossAggroRules = require("../../src/ReplicatedStorage/Shared/Rules/BossAggroRules")

local NAN = 0 / 0
local HUGE = math.huge

local function cand(userId: number, distance: number, alive: boolean?, inArena: boolean?): any
	return {
		userId = userId,
		distance = distance,
		alive = alive,
		inArena = inArena,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("createInitial returns empty threat maps and unlocked main target", function()
		local state = BossAggroRules.createInitial()
		assert.equal(state.mainTargetUserId, nil)
		assert.equal(state.mainTargetLockedUntil, 0)
		assert.equal(state.lastFarthestTargetUserId, nil)
		assert.equal(next(state.threatByUserId), nil)
		assert.equal(BossAggroRules.THREAT_HALF_LIFE_SEC, 12.0)
		assert.near(BossAggroRules.THREAT_DECAY_LAMBDA, math.log(2) / 12.0, 1e-12)
		assert.equal(BossAggroRules.PROXIMITY_PRESENCE_RATE, 0)
	end)

	t.test("recordHitThreat applies weapon part action multipliers and stun bonus once", function()
		local state = BossAggroRules.createInitial()
		local hammer = BossAggroRules.recordHitThreat(state, {
			userId = 1,
			appliedDamage = 100,
			weaponType = "Hammer",
			partId = "Body",
		})
		assert.near(hammer.threatByUserId[1], 120, 1e-9)
		assert.equal(state.threatByUserId[1], nil)

		local gs = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 2,
			appliedDamage = 100,
			weaponType = "Greatsword",
		})
		local db = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 3,
			appliedDamage = 100,
			weaponType = "DualBlades",
		})
		local staff = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 4,
			appliedDamage = 100,
			weaponType = "Staff",
		})
		assert.truthy(hammer.threatByUserId[1] > gs.threatByUserId[2])
		assert.truthy(gs.threatByUserId[2] > db.threatByUserId[3])
		assert.truthy(db.threatByUserId[3] > staff.threatByUserId[4])
		assert.near(staff.threatByUserId[4], 85, 1e-9)

		local tail = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 100,
			weaponType = "DualBlades",
			partId = "Tail",
		})
		assert.near(tail.threatByUserId[1], 90, 1e-9)

		local charged = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 100,
			weaponType = "DualBlades",
			isMaxChargeOrSpecial = true,
		})
		assert.near(charged.threatByUserId[1], 125, 1e-9)

		local stunned = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 100,
			weaponType = "DualBlades",
			triggeredStunOrBreak = true,
		})
		assert.near(stunned.threatByUserId[1], 100 + 15, 1e-9)

		local blocked = BossAggroRules.recordHitThreat(stunned, {
			userId = 1,
			appliedDamage = 50,
			grantHitRewards = false,
		})
		assert.near(blocked.threatByUserId[1], stunned.threatByUserId[1], 1e-9)

		local badUid = BossAggroRules.recordHitThreat(stunned, {
			userId = NAN,
			appliedDamage = 50,
		})
		assert.near(badUid.threatByUserId[1], stunned.threatByUserId[1], 1e-9)
	end)

	t.test("stepDecay halves threat every 12s and anti-kite accelerates after 4s at 48+", function()
		local state = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 7,
			appliedDamage = 100,
			weaponType = "DualBlades",
		})
		state.mainTargetUserId = 7
		local half = BossAggroRules.stepDecay(state, 12.0, { cand(7, 10) })
		assert.near(half.threatByUserId[7], 50, 1e-6)
		local quarter = BossAggroRules.stepDecay(half, 12.0, { cand(7, 10) })
		assert.near(quarter.threatByUserId[7], 25, 1e-6)
		assert.equal(BossAggroRules.stepDecay(state, 0, { cand(7, 10) }).threatByUserId[7], 100)
		assert.equal(BossAggroRules.stepDecay(state, NAN, { cand(7, 10) }).threatByUserId[7], 100)

		local kite = state
		for _ = 1, 4 do
			kite = BossAggroRules.stepDecay(kite, 1.0, { cand(7, 48) })
		end
		assert.near(kite.noDamageSecByUserId[7], 4.0, 1e-9)
		local before = kite.threatByUserId[7]
		local after = BossAggroRules.stepDecay(kite, 1.0, { cand(7, 50) })
		local expected = before * math.exp(-BossAggroRules.THREAT_DECAY_LAMBDA * 1.0 * 2.5)
		assert.near(after.threatByUserId[7], expected, 1e-9)

		local paused = BossAggroRules.stepDecay(kite, 1.0, { cand(7, 50) }, true)
		assert.near(paused.noDamageSecByUserId[7], 4.0, 1e-9)
		local normal = before * math.exp(-BossAggroRules.THREAT_DECAY_LAMBDA * 1.0)
		assert.near(paused.threatByUserId[7], normal, 1e-9)

		local reset = BossAggroRules.stepDecay(after, 0.5, { cand(7, 20) })
		assert.equal(reset.noDamageSecByUserId[7], 0)
		local damaged = BossAggroRules.recordHitThreat(after, {
			userId = 7,
			appliedDamage = 1,
			weaponType = "DualBlades",
		})
		assert.equal(damaged.noDamageSecByUserId[7], 0)
	end)

	t.test("resolveMainTarget honors 3s lock, idle-only switch, and 1.20/1.35 hysteresis", function()
		local state = BossAggroRules.createInitial()
		state = BossAggroRules.recordHitThreat(state, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		state = BossAggroRules.recordHitThreat(state, { userId = 2, appliedDamage = 1000, weaponType = "DualBlades" })
		local party = { cand(1, 18), cand(2, 28) }
		local picked, mainId = BossAggroRules.resolveMainTarget(state, party, 0, true)
		assert.equal(mainId, 2)
		assert.equal(picked.mainTargetLockedUntil, 3.0)

		picked = BossAggroRules.recordHitThreat(picked, { userId = 1, appliedDamage = 2000, weaponType = "DualBlades" })
		local locked, lockedId, lockedSwitch = BossAggroRules.resolveMainTarget(picked, party, 2.9, true)
		assert.equal(lockedId, 2)
		assert.falsy(lockedSwitch)

		local busy, busyId, busySwitch = BossAggroRules.resolveMainTarget(picked, party, 3.0, false)
		assert.equal(busyId, 2)
		assert.falsy(busySwitch)

		local closeParty = { cand(2, 18), cand(1, 28) }
		local switched, switchId, didSwitch = BossAggroRules.resolveMainTarget(locked, closeParty, 3.0, true)
		assert.equal(switchId, 1)
		assert.truthy(didSwitch)
		assert.equal(switched.mainTargetLockedUntil, 6.0)

		local base = BossAggroRules.createInitial()
		base = BossAggroRules.recordHitThreat(base, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		base.mainTargetUserId = 1
		base.mainTargetLockedUntil = 0
		local under =
			BossAggroRules.recordHitThreat(base, { userId = 2, appliedDamage = 119, weaponType = "DualBlades" })
		local _, underId = BossAggroRules.resolveMainTarget(under, { cand(1, 10), cand(2, 28) }, 1, true)
		assert.equal(underId, 1)
		local over =
			BossAggroRules.recordHitThreat(base, { userId = 2, appliedDamage = 120, weaponType = "DualBlades" })
		local _, overId = BossAggroRules.resolveMainTarget(over, { cand(1, 10), cand(2, 28) }, 1, true)
		assert.equal(overId, 2)

		local melee = BossAggroRules.createInitial()
		melee = BossAggroRules.recordHitThreat(melee, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		melee.mainTargetUserId = 1
		melee.mainTargetLockedUntil = 0
		local farUnder =
			BossAggroRules.recordHitThreat(melee, { userId = 2, appliedDamage = 134, weaponType = "DualBlades" })
		local _, farUnderId = BossAggroRules.resolveMainTarget(farUnder, { cand(1, 18), cand(2, 40) }, 1, true)
		assert.equal(farUnderId, 1)
		local farOver =
			BossAggroRules.recordHitThreat(melee, { userId = 2, appliedDamage = 135, weaponType = "DualBlades" })
		local _, farOverId = BossAggroRules.resolveMainTarget(farOver, { cand(1, 18), cand(2, 40) }, 1, true)
		assert.equal(farOverId, 2)

		local bothFar = BossAggroRules.createInitial()
		bothFar =
			BossAggroRules.recordHitThreat(bothFar, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		bothFar.mainTargetUserId = 1
		bothFar.mainTargetLockedUntil = 0
		local gap =
			BossAggroRules.recordHitThreat(bothFar, { userId = 2, appliedDamage = 120, weaponType = "DualBlades" })
		local _, gapId = BossAggroRules.resolveMainTarget(gap, { cand(1, 28), cand(2, 40) }, 1, true)
		assert.equal(gapId, 2)
	end)

	t.test("all-zero tiebreak keeps current then nearest then lowest userId", function()
		local state = BossAggroRules.createInitial()
		state.mainTargetUserId = 2
		state.mainTargetLockedUntil = 0
		local kept, keptId = BossAggroRules.resolveMainTarget(state, { cand(1, 5), cand(2, 20), cand(3, 8) }, 1, true)
		assert.equal(keptId, 2)
		assert.equal(kept.mainTargetUserId, 2)

		local fresh = BossAggroRules.createInitial()
		local _, nearestId = BossAggroRules.resolveMainTarget(fresh, { cand(9, 12), cand(4, 12), cand(7, 18) }, 0, true)
		assert.equal(nearestId, 4)
	end)

	t.test("death or arena exit bypasses lock and empty arena clears main target", function()
		local state = BossAggroRules.createInitial()
		state = BossAggroRules.recordHitThreat(state, { userId = 1, appliedDamage = 50, weaponType = "DualBlades" })
		state = BossAggroRules.recordHitThreat(state, { userId = 2, appliedDamage = 10, weaponType = "DualBlades" })
		state.mainTargetUserId = 1
		state.mainTargetLockedUntil = 99
		local nextState, nextId, switched =
			BossAggroRules.resolveMainTarget(state, { cand(1, 10, false, true), cand(2, 14) }, 1, false)
		assert.equal(nextId, 2)
		assert.truthy(switched)
		assert.equal(nextState.mainTargetLockedUntil, 4)

		local cleared, noneId, didClear = BossAggroRules.resolveMainTarget(nextState, {}, 2, true)
		assert.equal(noneId, nil)
		assert.truthy(didClear)
		assert.equal(cleared.mainTargetUserId, nil)
		assert.equal(cleared.mainTargetLockedUntil, 0)
	end)

	t.test("selectPatternTarget never mutates MainTarget and Farthest anti-repeats", function()
		local state = BossAggroRules.createInitial()
		state.mainTargetUserId = 1
		state.mainTargetLockedUntil = 12
		local party = { cand(1, 10), cand(2, 40), cand(3, 25) }
		local afterFar, farId = BossAggroRules.selectPatternTarget(state, "Farthest", party, function()
			return 0
		end)
		assert.equal(farId, 2)
		assert.equal(afterFar.mainTargetUserId, 1)
		assert.equal(afterFar.mainTargetLockedUntil, 12)
		assert.equal(afterFar.lastFarthestTargetUserId, 2)

		local again, secondId = BossAggroRules.selectPatternTarget(afterFar, "Farthest", party, function()
			return 0
		end)
		assert.equal(secondId, 3)
		assert.equal(again.mainTargetUserId, 1)

		local _, soloId = BossAggroRules.selectPatternTarget(state, "Farthest", { cand(1, 10) }, function()
			return 0
		end)
		assert.equal(soloId, 1)

		local _, mainId = BossAggroRules.selectPatternTarget(state, "MainAggro", party, function()
			return 0
		end)
		assert.equal(mainId, 1)
		local _, allId = BossAggroRules.selectPatternTarget(state, "AllInArena", party, function()
			return 0
		end)
		assert.equal(allId, 1)

		local _, subId = BossAggroRules.selectPatternTarget(state, "RandomSubTarget", party, function()
			return 0
		end)
		assert.equal(subId, 2)
		local _, subLast = BossAggroRules.selectPatternTarget(state, "RandomSubTarget", party, function()
			return 0.99
		end)
		assert.equal(subLast, 3)
	end)

	t.test("removeParticipant clears maps and resolveTargetLossOutcome follows lock", function()
		local state = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 5,
			appliedDamage = 40,
			weaponType = "DualBlades",
		})
		state.mainTargetUserId = 5
		state.mainTargetLockedUntil = 8
		state.lastFarthestTargetUserId = 5
		local removed = BossAggroRules.removeParticipant(state, 5)
		assert.equal(removed.threatByUserId[5], nil)
		assert.equal(removed.noDamageSecByUserId[5], nil)
		assert.equal(removed.mainTargetUserId, nil)
		assert.equal(removed.mainTargetLockedUntil, 0)
		assert.equal(removed.lastFarthestTargetUserId, nil)
		assert.equal(state.mainTargetUserId, 5)

		assert.equal(BossAggroRules.resolveTargetLossOutcome(false), "CancelAndRecast")
		assert.equal(BossAggroRules.resolveTargetLossOutcome(true), "HoldLockedPosition")
	end)

	t.test("rules module stays pure Luau with strict mode and no Roblox globals", function()
		local source = fs.readFile("src/ReplicatedStorage/Shared/Rules/BossAggroRules.luau") :: string
		assert.equal(string.sub(source, 1, 9), "--!strict")
		local code = string.gsub(source, "%-%-[^\n]*", "")
		for _, banned in ipairs({
			"game",
			"workspace",
			"RunService",
			"Players",
			"Instance",
			"task",
			"tick",
			"os",
			"Random",
			"Enum",
			"Vector3",
			"CFrame",
		}) do
			assert.falsy(string.find(code, "%f[%w_]" .. banned .. "%f[^%w_]"), "forbidden global " .. banned)
		end
		assert.falsy(string.find(code, "math.random", 1, true) ~= nil)
		assert.equal(HUGE > 0, true)
	end)
end
