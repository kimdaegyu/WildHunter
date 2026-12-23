--!strict

local BossAggroRules = require("../../src/ReplicatedStorage/Shared/Rules/BossAggroRules")
local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")
local BossMultiStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossMultiStageRules")
local BossPatternStageRules = require("../../src/ReplicatedStorage/Shared/Rules/BossPatternStageRules")

local function cand(userId: number, distance: number, alive: boolean?, inArena: boolean?): any
	return {
		userId = userId,
		distance = distance,
		alive = alive,
		inArena = inArena,
	}
end

local function pattern(id: number, code: string, minRange: number, maxRange: number): any
	return {
		id = id,
		patternCode = code,
		weight = 100,
		minRange = minRange,
		maxRange = maxRange,
		telegraphSec = 0.5,
		hitStartSec = 0.5,
		hitEndSec = 0.72,
		recoveryEndSec = 1.25,
		damageMult = 1.2,
		targetThreatWeight = 1.2,
		targetDistWeight = 1.5,
		animClipName = "Boss_Test_" .. code,
	}
end

local function ctx(overrides: { [string]: any }?): any
	local value = {
		resetSeq = 1,
		castId = 1,
		originX = 0,
		originZ = 0,
		dirX = 0,
		dirZ = 1,
		floorY = 0,
		startServerTime = 0,
		baseDamage = 100,
		arenaRadius = 75,
	}
	if overrides ~= nil then
		for key, child in overrides do
			value[key] = child
		end
	end
	return value
end

return function(t: any)
	local assert = t.assert
	local rngZero = function()
		return 0
	end

	t.test("12s half-life decay is 50 percent then 25 percent", function()
		local state = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 80,
			weaponType = "DualBlades",
		})
		state.mainTargetUserId = 1
		local after12 = BossAggroRules.stepDecay(state, 12.0, { cand(1, 12) })
		assert.near(after12.threatByUserId[1], 40, 1e-6)
		local after24 = BossAggroRules.stepDecay(after12, 12.0, { cand(1, 12) })
		assert.near(after24.threatByUserId[1], 20, 1e-6)
	end)

	t.test("3s lock and 22/30/48 hysteresis block premature MainTarget steals", function()
		local state = BossAggroRules.createInitial()
		state = BossAggroRules.recordHitThreat(state, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		state.mainTargetUserId = 1
		state.mainTargetLockedUntil = 3
		state = BossAggroRules.recordHitThreat(state, { userId = 2, appliedDamage = 1000, weaponType = "DualBlades" })
		local _, lockedId = BossAggroRules.resolveMainTarget(state, { cand(1, 18), cand(2, 28) }, 2.99, true)
		assert.equal(lockedId, 1)
		local _, busyId = BossAggroRules.resolveMainTarget(state, { cand(1, 18), cand(2, 28) }, 3.0, false)
		assert.equal(busyId, 1)

		local idle = BossAggroRules.createInitial()
		idle = BossAggroRules.recordHitThreat(idle, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		idle.mainTargetUserId = 1
		idle.mainTargetLockedUntil = 0
		local almost =
			BossAggroRules.recordHitThreat(idle, { userId = 2, appliedDamage = 119, weaponType = "DualBlades" })
		local _, almostId = BossAggroRules.resolveMainTarget(almost, { cand(1, 12), cand(2, 28) }, 4, true)
		assert.equal(almostId, 1)
		local steal =
			BossAggroRules.recordHitThreat(idle, { userId = 2, appliedDamage = 120, weaponType = "DualBlades" })
		local _, stealId = BossAggroRules.resolveMainTarget(steal, { cand(1, 12), cand(2, 28) }, 4, true)
		assert.equal(stealId, 2)

		local melee = BossAggroRules.createInitial()
		melee = BossAggroRules.recordHitThreat(melee, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		melee.mainTargetUserId = 1
		melee.mainTargetLockedUntil = 0
		local farAlmost =
			BossAggroRules.recordHitThreat(melee, { userId = 2, appliedDamage = 134, weaponType = "DualBlades" })
		local _, farAlmostId = BossAggroRules.resolveMainTarget(farAlmost, { cand(1, 18), cand(2, 40) }, 4, true)
		assert.equal(farAlmostId, 1)
		local farSteal =
			BossAggroRules.recordHitThreat(melee, { userId = 2, appliedDamage = 135, weaponType = "DualBlades" })
		local _, farStealId = BossAggroRules.resolveMainTarget(farSteal, { cand(1, 18), cand(2, 40) }, 4, true)
		assert.equal(farStealId, 2)

		local open = BossAggroRules.createInitial()
		open = BossAggroRules.recordHitThreat(open, { userId = 1, appliedDamage = 100, weaponType = "DualBlades" })
		open.mainTargetUserId = 1
		open.mainTargetLockedUntil = 0
		local openSteal =
			BossAggroRules.recordHitThreat(open, { userId = 2, appliedDamage = 120, weaponType = "DualBlades" })
		local _, openId = BossAggroRules.resolveMainTarget(openSteal, { cand(1, 28), cand(2, 40) }, 4, true)
		assert.equal(openId, 2)
	end)

	t.test("all-zero threats keep current MainTarget or pick nearest then lowest userId", function()
		local state = BossAggroRules.createInitial()
		state.mainTargetUserId = 3
		state.mainTargetLockedUntil = 0
		local _, kept = BossAggroRules.resolveMainTarget(state, { cand(1, 4), cand(3, 30), cand(2, 4) }, 1, true)
		assert.equal(kept, 3)
		local _, nearest = BossAggroRules.resolveMainTarget(BossAggroRules.createInitial(), {
			cand(8, 9),
			cand(2, 9),
			cand(5, 11),
		}, 0, true)
		assert.equal(nearest, 2)
	end)

	t.test("anti-kiting accelerates decay at 48+ after 4s and pauses under excludeAntiKite", function()
		local state = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 100,
			weaponType = "DualBlades",
		})
		state.mainTargetUserId = 1
		local tracked = state
		for _ = 1, 8 do
			tracked = BossAggroRules.stepDecay(tracked, 0.5, { cand(1, 48) })
		end
		assert.truthy((tracked.noDamageSecByUserId[1] or 0) >= 4.0)
		local before = tracked.threatByUserId[1]
		local fast = BossAggroRules.stepDecay(tracked, 2.0, { cand(1, 60) })
		assert.near(fast.threatByUserId[1], before * math.exp(-BossAggroRules.THREAT_DECAY_LAMBDA * 2.0 * 2.5), 1e-9)

		local pausedClock = BossAggroRules.stepDecay(tracked, 2.0, { cand(1, 60) }, true)
		assert.near(pausedClock.noDamageSecByUserId[1], tracked.noDamageSecByUserId[1], 1e-9)
		assert.near(pausedClock.threatByUserId[1], before * math.exp(-BossAggroRules.THREAT_DECAY_LAMBDA * 2.0), 1e-9)

		local closed = BossAggroRules.stepDecay(tracked, 0.25, { cand(1, 47.9) })
		assert.equal(closed.noDamageSecByUserId[1], 0)
		local hit =
			BossAggroRules.recordHitThreat(tracked, { userId = 1, appliedDamage = 5, weaponType = "DualBlades" })
		assert.equal(hit.noDamageSecByUserId[1], 0)
	end)

	t.test("weapon part action and stun-break threat math ignores invuln reflect hits", function()
		local hammer = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			weaponType = "Hammer",
		}).threatByUserId[1]
		local greatsword = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			weaponType = "Greatsword",
		}).threatByUserId[1]
		local dual = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			weaponType = "DualBlades",
		}).threatByUserId[1]
		local staff = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			weaponType = "Staff",
		}).threatByUserId[1]
		assert.truthy(hammer > greatsword and greatsword > dual and dual > staff)

		local tail = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			partId = "Tail",
		}).threatByUserId[1]
		assert.near(tail, 45, 1e-9)
		local special = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 50,
			isMaxChargeOrSpecial = true,
		}).threatByUserId[1]
		assert.near(special, 62.5, 1e-9)

		local both = BossAggroRules.recordHitThreat(BossAggroRules.createInitial(), {
			userId = 1,
			appliedDamage = 100,
			triggeredStunOrBreak = true,
		})
		assert.near(both.threatByUserId[1], 115, 1e-9)
		local immune = BossAggroRules.recordHitThreat(both, {
			userId = 1,
			appliedDamage = 100,
			grantHitRewards = false,
			triggeredStunOrBreak = true,
		})
		assert.near(immune.threatByUserId[1], 115, 1e-9)
	end)

	t.test("Farthest PatternTarget never rewrites MainTarget and rotates on N>=2", function()
		local state = BossAggroRules.createInitial()
		state.mainTargetUserId = 1
		state.mainTargetLockedUntil = 20
		local party = { cand(1, 8), cand(2, 33), cand(3, 21) }
		local nextState, first = BossAggroRules.selectPatternTarget(state, "Farthest", party, rngZero)
		assert.equal(first, 2)
		assert.equal(nextState.mainTargetUserId, 1)
		local again, second = BossAggroRules.selectPatternTarget(nextState, "Farthest", party, rngZero)
		assert.equal(second, 3)
		assert.equal(again.mainTargetUserId, 1)
		local _, solo = BossAggroRules.selectPatternTarget(state, "RandomSubTarget", { cand(1, 8) }, rngZero)
		assert.equal(solo, 1)
	end)

	t.test("target loss before lock cancels and after lock holds the confirmed position", function()
		assert.equal(BossAggroRules.resolveTargetLossOutcome(false), "CancelAndRecast")
		assert.equal(BossAggroRules.resolveTargetLossOutcome(true), "HoldLockedPosition")
	end)

	t.test("strict choosePattern at 55 studs enters Approach then re-evaluates P002 after timeout", function()
		local melee = pattern(1, "P065", 0, 22)
		local beam = pattern(2, "P002", 0, 68)
		local strict = {
			hpRatio = 1,
			now = 0,
			strictRange = true,
			lastMajorPatternCode = "P065",
		}
		assert.equal(BossCombatFSM.choosePattern({ melee }, 55, rngZero, strict), nil)
		assert.truthy(BossCombatFSM.shouldEnterApproach(55))
		local boss = BossCombatFSM.createInitial(1000, 100, 80, {})
		boss = BossCombatFSM.startApproach(boss)
		assert.equal(boss.phase, "Approach")
		assert.equal(BossCombatFSM.resolveDamageState(boss), "Vulnerable")
		local mid, midEvents = BossCombatFSM.step(boss, 2.99)
		assert.equal(mid.phase, "Approach")
		assert.equal(#midEvents, 0)
		local timed, events = BossCombatFSM.step(boss, 3.0)
		assert.equal(timed.phase, "Idle")
		assert.equal(events[1], "ApproachTimeout")
		local recast = BossCombatFSM.choosePattern({ melee, beam }, 55, rngZero, {
			hpRatio = 1,
			now = 3,
			strictRange = true,
		})
		assert.truthy(recast ~= nil)
		assert.equal((recast :: any).patternCode, "P002")

		local other = BossCombatFSM.choosePattern({ melee, beam }, 10, rngZero, {
			hpRatio = 1,
			now = 0,
			strictRange = true,
			lastMajorPatternCode = "P065",
		})
		assert.equal((other :: any).patternCode, "P002")
	end)

	t.test("party 4 to 0 plus barrier re-entry updates MainTarget immediately and stale resetSeq drops", function()
		local state = BossAggroRules.createInitial()
		state = BossAggroRules.recordHitThreat(state, { userId = 1, appliedDamage = 40, weaponType = "DualBlades" })
		state = BossAggroRules.recordHitThreat(state, { userId = 2, appliedDamage = 30, weaponType = "DualBlades" })
		state = BossAggroRules.recordHitThreat(state, { userId = 3, appliedDamage = 20, weaponType = "DualBlades" })
		state = BossAggroRules.recordHitThreat(state, { userId = 4, appliedDamage = 10, weaponType = "DualBlades" })
		local four = { cand(1, 10), cand(2, 12), cand(3, 14), cand(4, 16) }
		state = BossAggroRules.resolveMainTarget(state, four, 0, true)
		assert.equal(state.mainTargetUserId, 1)
		state.mainTargetLockedUntil = 99

		state = BossAggroRules.removeParticipant(state, 4)
		state = BossAggroRules.removeParticipant(state, 3)
		local two = { cand(1, 10), cand(2, 12) }
		local afterTwo, twoId = BossAggroRules.resolveMainTarget(state, two, 1, false)
		assert.equal(twoId, 1)

		afterTwo = BossAggroRules.removeParticipant(afterTwo, 1)
		local one = { cand(2, 12) }
		local afterOne, oneId, switched = BossAggroRules.resolveMainTarget(afterTwo, one, 1.1, false)
		assert.equal(oneId, 2)
		assert.truthy(switched)

		local empty, zeroId = BossAggroRules.resolveMainTarget(afterOne, {}, 1.2, true)
		assert.equal(zeroId, nil)
		assert.equal(empty.mainTargetUserId, nil)

		local left = { cand(2, 12, true, false) }
		local outside, outsideId = BossAggroRules.resolveMainTarget(afterOne, left, 1.3, true)
		assert.equal(outsideId, nil)

		local reentry, reentryId = BossAggroRules.resolveMainTarget(outside, { cand(2, 12, true, true) }, 1.4, true)
		assert.equal(reentryId, 2)
		assert.equal(reentry.mainTargetUserId, 2)

		assert.truthy(BossPatternStageRules.isPacketStale(1, 2, 1, nil, 10, 1))
		assert.falsy(BossPatternStageRules.isPacketStale(2, 2, 1, nil, 10, 1))
	end)

	t.test("Phase 3 pattern contracts keep post-lock grace, burst counts, zero overlap, and groggy", function()
		local p002 = BossMultiStageRules.buildCastPlan("P002", ctx({ speedMult = 1.5 }))
		assert.truthy(p002 ~= nil)
		local laser = (p002 :: any).stages[1].stage
		assert.truthy(laser.hitStartServerTime - laser.lockAtServerTime >= 0.80 - 1e-9)

		local first = BossMultiStageRules.buildCastPlan(
			"P015",
			ctx({
				isFirstCast = true,
				targetPositions = {
					{ userId = 2, x = 4, z = 0 },
					{ userId = 1, x = -4, z = 0 },
				},
			})
		)
		assert.truthy(first ~= nil)
		assert.equal(#(first :: any).stages, 4)
		assert.equal((first :: any).activeDamageState, "Vulnerable")
		local burst1 = (first :: any).stages[1].stage
		local burst2 = (first :: any).stages[3].stage
		assert.near(burst2.startServerTime - burst1.startServerTime, 0.90, 1e-9)
		assert.near(burst1.hitStartServerTime - burst1.lockAtServerTime, 1.10, 1e-9)

		local normal = BossMultiStageRules.buildCastPlan(
			"P015",
			ctx({
				targetPositions = { { userId = 1, x = 0, z = 6 } },
			})
		)
		assert.equal(#(normal :: any).stages, 5)

		local p036 = BossMultiStageRules.buildCastPlan(
			"P036",
			ctx({
				speedMult = 1.5,
				arenaCenterX = 0,
				arenaCenterZ = 0,
			})
		)
		assert.truthy(p036 ~= nil)
		assert.equal((p036 :: any).stages[1].sequenceIndex, 1)
		assert.equal((p036 :: any).stages[2].sequenceIndex, 2)
		assert.equal((p036 :: any).stages[3].sequenceIndex, 3)
		local function dist(a: any, b: any): number
			local dx = a.stage.originX - b.stage.originX
			local dz = a.stage.originZ - b.stage.originZ
			return math.sqrt(dx * dx + dz * dz)
		end
		assert.truthy(dist((p036 :: any).stages[1], (p036 :: any).stages[2]) > 32)
		assert.truthy(dist((p036 :: any).stages[2], (p036 :: any).stages[3]) > 32)
		assert.truthy(dist((p036 :: any).stages[3], (p036 :: any).stages[1]) > 32)
		local gap12 = (p036 :: any).stages[2].stage.hitStartServerTime
			- (p036 :: any).stages[1].stage.hitStartServerTime
		local gap23 = (p036 :: any).stages[3].stage.hitStartServerTime
			- (p036 :: any).stages[2].stage.hitStartServerTime
		assert.truthy(gap12 >= 1.30 - 1e-9)
		assert.truthy(gap23 >= 1.30 - 1e-9)

		local waves, flag70, flag35 = BossMultiStageRules.resolveP047Threshold(0.30, false, false)
		assert.equal(waves, 3)
		assert.truthy(flag70)
		assert.truthy(flag35)
		local again = BossMultiStageRules.resolveP047Threshold(0.30, flag70, flag35)
		assert.equal(again, nil)
		local p047 = BossMultiStageRules.buildCastPlan("P047", ctx({ p047Threshold = 35 }))
		assert.truthy(p047 ~= nil)
		assert.equal(#(p047 :: any).stages, 3)
		local lastHit = (p047 :: any).stages[3].stage.hitStartServerTime
		assert.truthy((p047 :: any).postLandingGroggyStartServerTime >= lastHit + 0.85 - 1e-9)
		assert.truthy((p047 :: any).postLandingGroggyDurationSec >= 3.0)
		assert.truthy((p047 :: any).postLandingGroggyDurationSec > 2.41)
	end)
end
