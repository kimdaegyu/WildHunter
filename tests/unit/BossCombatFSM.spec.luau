--!strict

local BossCombatFSM = require("../../src/ReplicatedStorage/Shared/Rules/BossCombatFSM")

local HORN = {
	breakPartId = "Horn",
	hitZone = "Weak",
	hitZoneMult = 1.5,
	breakThresholdRatio = 0.22,
	breakRewardItemId = 105,
	breakRewardCount = 1,
}

local PARTS = {
	Horn = HORN,
}

local TAIL = {
	breakPartId = "Tail",
	hitZone = "Weak",
	hitZoneMult = 1.45,
	breakThresholdRatio = 0.17,
	breakRewardItemId = 102,
	breakRewardCount = 2,
	partBreakFlinchSec = 5.5,
}

local TAIL_PARTS = {
	Tail = TAIL,
}

local function pattern(id: number, minRange: number, maxRange: number, weight: number): any
	return {
		id = id,
		patternCode = "P" .. tostring(id),
		weight = weight,
		minRange = minRange,
		maxRange = maxRange,
		telegraphSec = 0.5,
		hitStartSec = 0.5,
		hitEndSec = 0.72,
		recoveryEndSec = 1.25,
		damageMult = 1.2,
		targetThreatWeight = 1.2,
		targetDistWeight = 1.5,
		animClipName = "Boss_Test_" .. tostring(id),
	}
end

local function hit(
	damage: number,
	stunDamage: number,
	knockdownDamage: number,
	partBreakDamage: number,
	partId: string?
): any
	return {
		damage = damage,
		stunDamage = stunDamage,
		knockdownDamage = knockdownDamage,
		partBreakDamage = partBreakDamage,
		partId = partId,
	}
end

local function hasEvent(events: { string }, name: string): boolean
	for _, eventName in events do
		if eventName == name then
			return true
		end
	end
	return false
end

return function(t: any)
	local assert = t.assert

	t.test("breaks Horn once at 1.5x and does not drop the reward again", function()
		local state = BossCombatFSM.createInitial(1000, 250, 320, { HORN })
		assert.equal(state.parts.Horn.threshold, 220)
		assert.equal(state.phase, "Idle")

		local charged = BossCombatFSM.applyHit(state, hit(100, 0, 0, 219, "Horn"), PARTS)
		assert.equal(charged.appliedHpDamage, 150)
		assert.equal(charged.state.hp, 850)
		assert.equal(state.hp, 1000)
		assert.equal(state.parts.Horn.accumulated, 0)
		assert.falsy(charged.brokenPartId)
		assert.equal(charged.bonusDrop, nil)
		assert.equal(charged.state.parts.Horn.accumulated, 219)

		local broken = BossCombatFSM.applyHit(charged.state, hit(10, 0, 0, 1, "Horn"), PARTS)
		assert.equal(broken.brokenPartId, "Horn")
		assert.equal(broken.bonusDrop.itemId, 105)
		assert.equal(broken.bonusDrop.count, 1)
		assert.truthy(broken.state.parts.Horn.broken)
		assert.equal(broken.appliedHpDamage, 15)
		assert.equal(broken.state.parts.Horn.accumulated, 220)

		local repeatHit = BossCombatFSM.applyHit(broken.state, hit(10, 0, 0, 500, "Horn"), PARTS)
		assert.equal(repeatHit.brokenPartId, nil)
		assert.equal(repeatHit.bonusDrop, nil)
		assert.equal(repeatHit.appliedHpDamage, 15)
		assert.equal(repeatHit.state.parts.Horn.accumulated, 220)
		assert.falsy(repeatHit.bossKilled)
	end)

	t.test("stuns and knocks down, then escalates both thresholds", function()
		local state = BossCombatFSM.createInitial(5000, 100, 80, {})
		local stunned = BossCombatFSM.applyHit(state, hit(0, 100, 0, 0, nil), PARTS)
		assert.truthy(stunned.triggeredStun)
		assert.falsy(stunned.triggeredKnockdown)
		assert.equal(stunned.state.phase, "Stunned")
		assert.equal(stunned.state.stunAccum, 0)
		assert.equal(stunned.state.stunThreshold, 125)
		assert.equal(stunned.state.statusDuration, 3)

		local held, heldEvents = BossCombatFSM.step(stunned.state, 2.99)
		assert.equal(held.phase, "Stunned")
		assert.equal(#heldEvents, 0)
		local recovered = BossCombatFSM.step(stunned.state, 3)
		assert.equal(recovered.phase, "Idle")

		local partial = BossCombatFSM.applyHit(stunned.state, hit(0, 124, 0, 0, nil), PARTS)
		assert.falsy(partial.triggeredStun)
		assert.equal(partial.state.stunAccum, 124)
		local second = BossCombatFSM.applyHit(partial.state, hit(0, 1, 0, 0, nil), PARTS)
		assert.truthy(second.triggeredStun)
		assert.equal(second.state.stunThreshold, 156.25)
		assert.equal(second.state.stunAccum, 0)

		local fresh = BossCombatFSM.createInitial(5000, 100, 80, {})
		local toppled = BossCombatFSM.applyHit(fresh, hit(0, 0, 80, 0, nil), PARTS)
		assert.truthy(toppled.triggeredKnockdown)
		assert.equal(toppled.state.phase, "KnockedDown")
		assert.equal(toppled.state.knockdownThreshold, 100)
		assert.equal(toppled.state.statusDuration, 3.5)
		assert.equal(BossCombatFSM.step(toppled.state, 3.49).phase, "KnockedDown")
		assert.equal(BossCombatFSM.step(toppled.state, 3.5).phase, "Idle")

		local both = BossCombatFSM.applyHit(fresh, hit(0, 100, 80, 0, nil), PARTS)
		assert.truthy(both.triggeredStun)
		assert.truthy(both.triggeredKnockdown)
		assert.equal(both.state.phase, "KnockedDown")
		assert.equal(both.state.stunThreshold, 125)
		assert.equal(both.state.knockdownThreshold, 100)

		local killed = BossCombatFSM.applyHit(fresh, hit(99999, 100, 80, 0, nil), PARTS)
		assert.truthy(killed.bossKilled)
		assert.equal(killed.state.phase, "Dead")
		assert.equal(killed.state.hp, 0)
		assert.falsy(killed.triggeredStun)
		assert.falsy(killed.triggeredKnockdown)
		local alreadyDead = BossCombatFSM.applyHit(killed.state, hit(10, 0, 0, 0, nil), PARTS)
		assert.falsy(alreadyDead.bossKilled)
		assert.equal(alreadyDead.appliedHpDamage, 0)
	end)

	t.test("walks Telegraph to Idle on the pattern timeline and rolls by range", function()
		local swipe = pattern(1, 0, 14, 35)
		local state = BossCombatFSM.createInitial(4500, 250, 320, { HORN })
		local started = BossCombatFSM.startPattern(state, swipe)
		assert.equal(started.phase, "Telegraph")
		assert.equal(started.phaseElapsed, 0)
		assert.equal(state.phase, "Idle")
		assert.equal(started.activePattern.patternCode, swipe.patternCode)

		local earlyState, earlyEvents = BossCombatFSM.step(started, swipe.hitStartSec - 0.01)
		assert.equal(earlyState.phase, "Telegraph")
		assert.equal(#earlyEvents, 0)

		local activeState, activeEvents = BossCombatFSM.step(started, swipe.hitStartSec)
		assert.equal(activeState.phase, "Active")
		assert.truthy(hasEvent(activeEvents, "HitStart"))

		local recoverState, recoverEvents = BossCombatFSM.step(started, swipe.hitEndSec)
		assert.equal(recoverState.phase, "Recovery")
		assert.truthy(hasEvent(recoverEvents, "HitStart"))
		assert.truthy(hasEvent(recoverEvents, "HitEnd"))

		local idleState, idleEvents = BossCombatFSM.step(started, swipe.recoveryEndSec)
		assert.equal(idleState.phase, "Idle")
		assert.equal(idleState.activePattern, nil)
		assert.truthy(hasEvent(idleEvents, "HitStart"))
		assert.truthy(hasEvent(idleEvents, "HitEnd"))

		local bite = pattern(2, 20, 36, 100)
		local rngZero = function()
			return 0
		end
		assert.equal(BossCombatFSM.choosePattern({ swipe, bite }, 5, rngZero).id, 1)
		assert.equal(BossCombatFSM.choosePattern({ swipe, bite }, 25, rngZero).id, 2)
		assert.equal(BossCombatFSM.choosePattern({ swipe, bite }, 100, rngZero).id, 1)
		assert.equal(BossCombatFSM.choosePattern({}, 0, rngZero), nil)
	end)

	t.test("accumulated damage triggers Flinch stagger cancelling active attack and recovers to Idle", function()
		local state = BossCombatFSM.createInitial(1000, 0, 0, {}, {
			flinchDamageRatio = 0.15,
			flinchDurationSec = 1.2,
		})
		local swipe = pattern(1, 0, 15, 100)
		state = BossCombatFSM.startPattern(state, swipe)
		assert.equal(state.phase, "Telegraph")

		local hit1 = BossCombatFSM.applyHit(state, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, {})
		assert.falsy(hit1.triggeredFlinch)
		assert.equal(hit1.state.phase, "Telegraph")

		local hit2 = BossCombatFSM.applyHit(hit1.state, {
			damage = 60,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
		}, {})
		assert.truthy(hit2.triggeredFlinch)
		assert.equal(hit2.state.phase, "Flinch")
		assert.equal(hit2.state.activePattern, nil)
		assert.equal(hit2.state.statusDuration, 1.2)

		local mid = BossCombatFSM.step(hit2.state, 0.5)
		assert.equal(mid.phase, "Flinch")
		local recovered = BossCombatFSM.step(mid, 0.8)
		assert.equal(recovered.phase, "Idle")
	end)

	t.test("resolveDamageState defaults to Vulnerable and honors phase overrides", function()
		local state = BossCombatFSM.createInitial(1000, 100, 80, {})
		assert.equal(BossCombatFSM.resolveDamageState(state), "Vulnerable")
		local swipe = pattern(1, 0, 15, 100)
		swipe.castDamageState = "HyperArmor"
		swipe.activeDamageState = "SuperArmorHard"
		swipe.recoveryDamageState = "Vulnerable"
		local started = BossCombatFSM.startPattern(state, swipe)
		assert.equal(BossCombatFSM.resolveDamageState(started), "HyperArmor")
		local active = BossCombatFSM.step(started, swipe.hitStartSec)
		assert.equal(BossCombatFSM.resolveDamageState(active), "SuperArmorHard")
		local recovery = BossCombatFSM.step(started, swipe.hitEndSec)
		assert.equal(BossCombatFSM.resolveDamageState(recovery), "Vulnerable")
		started.damageStateOverride = "Invulnerable"
		assert.equal(BossCombatFSM.resolveDamageState(started), "Invulnerable")
	end)

	t.test("Invulnerable and Reflect block HP, rewards, and accumulation", function()
		local state = BossCombatFSM.createInitial(1000, 50, 50, { HORN })
		state.damageStateOverride = "Invulnerable"
		local immune = BossCombatFSM.applyHit(state, hit(100, 50, 50, 220, "Horn"), PARTS)
		assert.equal(immune.appliedHpDamage, 0)
		assert.equal(immune.state.hp, 1000)
		assert.falsy(immune.grantHitRewards)
		assert.equal(immune.damageState, "Invulnerable")
		assert.equal(immune.reflectedDamage, 0)
		assert.equal(immune.state.stunAccum, 0)
		assert.falsy(immune.brokenPartId)

		local reflecting = BossCombatFSM.createInitial(1000, 50, 50, {})
		reflecting.damageStateOverride = "Reflect"
		reflecting.reflectStartedAt = 5
		local first = BossCombatFSM.applyHit(reflecting, {
			damage = 100,
			stunDamage = 10,
			knockdownDamage = 10,
			partBreakDamage = 0,
			attackSerial = 7,
			attackStartedAt = 5.1,
			now = 5.2,
		}, {})
		assert.equal(first.appliedHpDamage, 0)
		assert.falsy(first.grantHitRewards)
		assert.near(first.reflectedDamage, 35, 1e-9)
		local second = BossCombatFSM.applyHit(first.state, {
			damage = 100,
			stunDamage = 10,
			knockdownDamage = 10,
			partBreakDamage = 0,
			attackSerial = 7,
			attackStartedAt = 5.1,
			now = 5.3,
		}, {})
		assert.equal(second.reflectedDamage, 0)
		local third = BossCombatFSM.applyHit(second.state, {
			damage = 100,
			stunDamage = 10,
			knockdownDamage = 10,
			partBreakDamage = 0,
			attackSerial = 7,
			attackStartedAt = 5.1,
			now = 5.4,
		}, {})
		assert.equal(third.reflectedDamage, 0)
		local early = BossCombatFSM.applyHit(reflecting, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 8,
			attackStartedAt = 4.9,
			now = 5.2,
		}, {})
		assert.equal(early.reflectedDamage, 0)
		assert.falsy(early.grantHitRewards)
	end)

	t.test("Reflect dedupes per attackerUserId so two players with the same attackSerial both reflect once", function()
		local reflecting = BossCombatFSM.createInitial(1000, 50, 50, {})
		reflecting.damageStateOverride = "Reflect"
		reflecting.reflectStartedAt = 5
		local firstA = BossCombatFSM.applyHit(reflecting, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 3,
			attackerUserId = 10,
			attackStartedAt = 5.1,
			now = 5.2,
		}, {})
		assert.near(firstA.reflectedDamage, 35, 1e-9)
		local firstB = BossCombatFSM.applyHit(firstA.state, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 3,
			attackerUserId = 20,
			attackStartedAt = 5.1,
			now = 5.25,
		}, {})
		assert.near(firstB.reflectedDamage, 35, 1e-9)
		local secondA = BossCombatFSM.applyHit(firstB.state, {
			damage = 100,
			stunDamage = 0,
			knockdownDamage = 0,
			partBreakDamage = 0,
			attackSerial = 3,
			attackerUserId = 10,
			attackStartedAt = 5.1,
			now = 5.3,
		}, {})
		assert.equal(secondA.reflectedDamage, 0)
		assert.truthy(firstB.state.reflectedAttackSerials ~= nil)
		assert.equal((firstB.state.reflectedAttackSerials :: any)["10:3"], true)
		assert.equal((firstB.state.reflectedAttackSerials :: any)["20:3"], true)
	end)

	t.test("HyperArmor keeps full damage but suppresses Flinch", function()
		local state = BossCombatFSM.createInitial(1000, 0, 0, {}, {
			flinchDamageRatio = 0.15,
			flinchDurationSec = 1.2,
		})
		state.damageStateOverride = "HyperArmor"
		local first = BossCombatFSM.applyHit(state, hit(100, 0, 0, 0, nil), PARTS)
		assert.equal(first.appliedHpDamage, 100)
		assert.truthy(first.grantHitRewards)
		local second = BossCombatFSM.applyHit(first.state, hit(60, 0, 0, 0, nil), PARTS)
		assert.falsy(second.triggeredFlinch)
		assert.equal(second.state.phase, "Idle")
		assert.equal(second.appliedHpDamage, 60)
	end)

	t.test("SuperArmorHard queues pendingStatusBreak and Recovery hit releases Stun", function()
		local state = BossCombatFSM.createInitial(5000, 100, 80, {})
		local swipe = pattern(1, 0, 15, 100)
		swipe.activeDamageState = "SuperArmorHard"
		swipe.superArmorHardDmgMult = 0.85
		local started = BossCombatFSM.startPattern(state, swipe)
		local active = BossCombatFSM.step(started, swipe.hitStartSec)
		assert.equal(active.phase, "Active")
		local held = BossCombatFSM.applyHit(active, hit(100, 100, 0, 0, nil), PARTS)
		assert.near(held.appliedHpDamage, 85, 1e-9)
		assert.falsy(held.triggeredStun)
		assert.equal(held.state.phase, "Active")
		assert.equal(held.state.pendingStatusBreak, "Stun")
		assert.truthy(held.state.activePattern ~= nil)
		local recovery = BossCombatFSM.step(held.state, swipe.hitEndSec - swipe.hitStartSec)
		assert.equal(recovery.phase, "Recovery")
		assert.equal(BossCombatFSM.resolveDamageState(recovery), "Vulnerable")
		local released = BossCombatFSM.applyHit(recovery, hit(1, 0, 0, 0, nil), PARTS)
		assert.truthy(released.triggeredStun)
		assert.equal(released.state.phase, "Stunned")
		assert.equal(released.state.pendingStatusBreak, nil)
	end)

	t.test("GroggyExpose applies 1.5x damage and 1.5x stun without double rewards", function()
		local state = BossCombatFSM.createInitial(5000, 100, 400, { HORN }, {
			flinchDamageRatio = 0.01,
		})
		state.damageStateOverride = "GroggyExpose"
		local groggy = BossCombatFSM.applyHit(state, hit(80, 70, 0, state.parts.Horn.threshold, "Horn"), PARTS)
		assert.near(groggy.appliedHpDamage, 80 * 1.5 * 1.5, 1e-9)
		assert.truthy(groggy.triggeredStun)
		assert.equal(groggy.state.phase, "Stunned")
		assert.equal(groggy.brokenPartId, "Horn")
		assert.falsy(groggy.triggeredPartBreakStagger)
		assert.falsy(groggy.triggeredFlinch)
	end)

	t.test("Approach enters beyond 16, exits at 13 or 32, times out Vulnerable, and Dead stays Dead", function()
		assert.equal(BossCombatFSM.APPROACH_ENTER_DIST, 16)
		assert.equal(BossCombatFSM.APPROACH_EXIT_DIST, 13)
		assert.equal(BossCombatFSM.APPROACH_MIDRANGE_EXIT_DIST, 32)
		assert.equal(BossCombatFSM.APPROACH_TIMEOUT_SEC, 3.0)
		assert.truthy(BossCombatFSM.shouldEnterApproach(16.01))
		assert.falsy(BossCombatFSM.shouldEnterApproach(16))
		assert.falsy(BossCombatFSM.shouldEnterApproach(0 / 0))
		assert.truthy(BossCombatFSM.shouldExitApproach(13))
		assert.falsy(BossCombatFSM.shouldExitApproach(13.01))
		assert.truthy(BossCombatFSM.shouldExitApproach(32, true))
		assert.falsy(BossCombatFSM.shouldExitApproach(32.01, true))
		assert.falsy(BossCombatFSM.shouldExitApproach(20, false))

		local state = BossCombatFSM.createInitial(1000, 100, 80, {})
		local approaching = BossCombatFSM.startApproach(state)
		assert.equal(approaching.phase, "Approach")
		assert.equal(approaching.statusDuration, 3.0)
		assert.equal(approaching.activePattern, nil)
		assert.equal(state.phase, "Idle")
		assert.equal(BossCombatFSM.resolveDamageState(approaching), "Vulnerable")
		approaching.damageStateOverride = "Invulnerable"
		assert.equal(BossCombatFSM.resolveDamageState(approaching), "Invulnerable")
		approaching.damageStateOverride = nil

		local mid, midEvents = BossCombatFSM.step(approaching, 1.5)
		assert.equal(mid.phase, "Approach")
		assert.near(mid.phaseElapsed, 1.5, 1e-9)
		assert.equal(#midEvents, 0)
		local timed, events = BossCombatFSM.step(approaching, 3.0)
		assert.equal(timed.phase, "Idle")
		assert.equal(events[1], "ApproachTimeout")

		local stopped = BossCombatFSM.stopApproach(mid)
		assert.equal(stopped.phase, "Idle")
		assert.equal(stopped.phaseElapsed, 0)

		local dead = BossCombatFSM.applyHit(state, hit(99999, 0, 0, 0, nil), PARTS).state
		assert.equal(BossCombatFSM.startApproach(dead).phase, "Dead")
	end)

	t.test(
		"hasEligiblePattern matches strictRange filtering including weight, range, cooldown, and validator",
		function()
			local melee = pattern(1, 0, 16, 100)
			melee.patternCode = "P065"
			local leap = pattern(2, 18, 34, 45)
			leap.patternCode = "P066_LeapSlam"
			local zeroWeight = pattern(3, 0, 40, 0)
			zeroWeight.patternCode = "P999_Zero"

			assert.falsy(BossCombatFSM.hasEligiblePattern({ zeroWeight }, 20, { hpRatio = 1, now = 0 }))
			assert.falsy(BossCombatFSM.hasEligiblePattern({ melee, leap }, 17, { hpRatio = 1, now = 0 }))
			assert.truthy(BossCombatFSM.hasEligiblePattern({ melee, leap }, 25, { hpRatio = 1, now = 0 }))
			assert.falsy(BossCombatFSM.hasEligiblePattern({ melee, leap }, 25, {
				hpRatio = 1,
				now = 0,
				cooldownUntil = { [2] = 8 },
			}))
			assert.falsy(BossCombatFSM.hasEligiblePattern({ melee, leap }, 25, {
				hpRatio = 1,
				now = 0,
				validateCandidate = function(candidate)
					return candidate.patternCode ~= "P066_LeapSlam"
				end,
			}))
		end
	)

	t.test("strictRange choosePattern never falls back out of range and anti-repeats major patterns", function()
		local melee = pattern(1, 0, 18, 100)
		melee.patternCode = "P065"
		local beam = pattern(2, 0, 68, 100)
		beam.patternCode = "P002"
		local rngZero = function()
			return 0
		end
		assert.equal(BossCombatFSM.choosePattern({ melee, beam }, 100, rngZero).id, 1)
		assert.equal(
			BossCombatFSM.choosePattern({ melee }, 55, rngZero, {
				hpRatio = 1,
				now = 0,
				strictRange = true,
			}),
			nil
		)
		local picked = BossCombatFSM.choosePattern({ melee, beam }, 55, rngZero, {
			hpRatio = 1,
			now = 0,
			strictRange = true,
		})
		assert.equal(picked.id, 2)

		local cooled = BossCombatFSM.choosePattern({ melee, beam }, 10, rngZero, {
			hpRatio = 1,
			now = 1,
			cooldownUntil = { [1] = 5, [2] = 5 },
			strictRange = true,
		})
		assert.equal(cooled, nil)
		local legacy = BossCombatFSM.choosePattern({ melee, beam }, 10, rngZero, {
			hpRatio = 1,
			now = 1,
			cooldownUntil = { [1] = 5, [2] = 5 },
		})
		assert.truthy(legacy ~= nil)

		local anti = BossCombatFSM.choosePattern({ melee, beam }, 10, rngZero, {
			hpRatio = 1,
			now = 0,
			strictRange = true,
			lastMajorPatternCode = "P065",
		})
		assert.equal(anti.patternCode, "P002")
		local only = BossCombatFSM.choosePattern({ melee }, 10, rngZero, {
			hpRatio = 1,
			now = 0,
			strictRange = true,
			lastMajorPatternCode = "P065",
		})
		assert.equal(only.patternCode, "P065")

		local blocked = BossCombatFSM.choosePattern({ melee, beam }, 10, rngZero, {
			hpRatio = 1,
			now = 0,
			strictRange = true,
			validateCandidate = function(candidate)
				return candidate.patternCode ~= "P065"
			end,
		})
		assert.equal(blocked.patternCode, "P002")
	end)

	t.test("killing blow that also breaks Horn still grants the part reward once", function()
		local state = BossCombatFSM.createInitial(100, 250, 320, { HORN })
		local killed = BossCombatFSM.applyHit(state, hit(100, 0, 0, 220, "Horn"), PARTS)
		assert.truthy(killed.bossKilled)
		assert.equal(killed.brokenPartId, "Horn")
		assert.equal(killed.bonusDrop.itemId, 105)
		assert.truthy(killed.grantHitRewards)
		local again = BossCombatFSM.applyHit(killed.state, hit(10, 0, 0, 220, "Horn"), PARTS)
		assert.equal(again.brokenPartId, nil)
		assert.equal(again.bonusDrop, nil)
		assert.falsy(again.grantHitRewards)
	end)

	t.test("applyWallCrashStun enters 3.0s Stunned with GroggyExpose and clears override on recovery", function()
		local state = BossCombatFSM.createInitial(1000, 250, 320, { HORN })
		local stunned, applied = BossCombatFSM.applyWallCrashStun(state)
		assert.truthy(applied)
		assert.equal(stunned.phase, "Stunned")
		assert.equal(stunned.statusDuration, BossCombatFSM.WALL_CRASH_STUN_SEC)
		assert.equal(BossCombatFSM.resolveDamageState(stunned), "GroggyExpose")
		-- Does not re-trigger while already Stunned
		local _, second = BossCombatFSM.applyWallCrashStun(stunned)
		assert.falsy(second)
		-- Recovers to Idle and clears GroggyExpose override
		local recovered = BossCombatFSM.step(stunned, BossCombatFSM.WALL_CRASH_STUN_SEC + 0.05)
		assert.equal(recovered.phase, "Idle")
		assert.equal(BossCombatFSM.resolveDamageState(recovered), "Vulnerable")
	end)

	t.test("Tail break enters a 5.5s GroggyExpose knockdown without touching knockdown buildup", function()
		local state =
			BossCombatFSM.startPattern(BossCombatFSM.createInitial(1000, 250, 320, { TAIL }), pattern(1, 0, 15, 100))
		state.knockdownAccum = 40
		assert.equal(state.parts.Tail.threshold, 170)

		local broke = BossCombatFSM.applyHit(state, hit(100, 0, 0, 170, "Tail"), TAIL_PARTS)
		assert.near(broke.appliedHpDamage, 145, 1e-9)
		assert.equal(broke.brokenPartId, "Tail")
		assert.equal(broke.bonusDrop.itemId, 102)
		assert.equal(broke.bonusDrop.count, 2)
		assert.truthy(broke.triggeredPartBreakStagger)
		assert.truthy(broke.triggeredKnockdown)
		assert.falsy(broke.triggeredStun)
		assert.equal(broke.state.phase, "KnockedDown")
		assert.equal(broke.state.activePattern, nil)
		assert.equal(broke.state.statusDuration, 5.5)
		assert.equal(broke.state.damageStateOverride, "GroggyExpose")
		assert.equal(broke.state.knockdownThreshold, 320)
		assert.equal(broke.state.knockdownAccum, 40)

		local burst = BossCombatFSM.applyHit(broke.state, hit(100, 0, 0, 0, nil), TAIL_PARTS)
		assert.equal(burst.damageState, "GroggyExpose")
		assert.near(burst.appliedHpDamage, 150, 1e-9)
		assert.falsy(burst.triggeredKnockdown)

		assert.equal(BossCombatFSM.step(broke.state, 5.4).phase, "KnockedDown")
		local recovered = BossCombatFSM.step(broke.state, 5.5)
		assert.equal(recovered.phase, "Idle")
		assert.equal(BossCombatFSM.resolveDamageState(recovered), "Vulnerable")
	end)

	t.test("Tail break knockdown floors at 5.5s and yields to kills and normal knockdowns", function()
		local function breakWith(flinchSec: number?): any
			local cfg: any = table.clone(TAIL)
			cfg.partBreakFlinchSec = flinchSec
			local state = BossCombatFSM.createInitial(1000, 250, 320, { cfg })
			return BossCombatFSM.applyHit(state, hit(10, 0, 0, 170, "Tail"), { Tail = cfg })
		end
		assert.equal(breakWith(nil).state.statusDuration, 5.5)
		assert.equal(breakWith(2.5).state.statusDuration, 5.5)
		assert.equal(breakWith(0 / 0).state.statusDuration, 5.5)
		assert.equal(breakWith(math.huge).state.statusDuration, 5.5)
		assert.equal(breakWith(7).state.statusDuration, 7)

		local state = BossCombatFSM.createInitial(1000, 250, 320, { TAIL })
		local killed = BossCombatFSM.applyHit(state, hit(5000, 0, 0, 170, "Tail"), TAIL_PARTS)
		assert.truthy(killed.bossKilled)
		assert.equal(killed.state.phase, "Dead")
		assert.falsy(killed.triggeredKnockdown)
		assert.equal(killed.state.damageStateOverride, nil)

		local normal = BossCombatFSM.applyHit(state, hit(10, 0, 320, 170, "Tail"), TAIL_PARTS)
		assert.truthy(normal.triggeredKnockdown)
		assert.falsy(normal.triggeredPartBreakStagger)
		assert.equal(normal.state.statusDuration, 3.5)
	end)

	t.test("pending Tail break held by SuperArmorHard releases into a GroggyExpose knockdown", function()
		local swipe = pattern(1, 0, 15, 100)
		swipe.activeDamageState = "SuperArmorHard"
		local started = BossCombatFSM.startPattern(BossCombatFSM.createInitial(1000, 250, 320, { TAIL }), swipe)
		local active = BossCombatFSM.step(started, swipe.hitStartSec)
		local held = BossCombatFSM.applyHit(active, hit(10, 0, 0, 170, "Tail"), TAIL_PARTS)
		assert.equal(held.brokenPartId, "Tail")
		assert.equal(held.state.phase, "Active")
		assert.equal(held.state.pendingStatusBreak, "PartBreak")
		assert.falsy(held.triggeredKnockdown)

		local recovery = BossCombatFSM.step(held.state, swipe.hitEndSec - swipe.hitStartSec)
		local released = BossCombatFSM.applyHit(recovery, hit(10, 0, 0, 0, nil), TAIL_PARTS)
		assert.truthy(released.triggeredPartBreakStagger)
		assert.truthy(released.triggeredKnockdown)
		assert.equal(released.state.phase, "KnockedDown")
		assert.equal(released.state.statusDuration, 5.5)
		assert.equal(released.state.damageStateOverride, "GroggyExpose")
		assert.equal(released.state.pendingStatusBreak, nil)
		assert.equal(released.state.knockdownThreshold, 320)
	end)

	t.test("resolveTurnRate maps heavy, agile, and medium bosses", function()
		for _, id in { 104, 105, 106, 107, 110, 111, 113, 114 } do
			assert.equal(BossCombatFSM.resolveTurnRate(id), 1.8)
		end
		for _, id in { 101, 102, 103, 108, 109, 115 } do
			assert.equal(BossCombatFSM.resolveTurnRate(id), 2.8)
		end
		assert.equal(BossCombatFSM.resolveTurnRate(100), 2.2)
		assert.equal(BossCombatFSM.resolveTurnRate(112), 2.2)
		assert.equal(BossCombatFSM.resolveTurnRate(nil), 2.2)
		assert.equal(BossCombatFSM.resolveTurnRate(0 / 0), 2.2)
		assert.equal(BossCombatFSM.resolveTurnRate(math.huge), 2.2)
	end)

	t.test("computePostRecoveryTurnDelay adds heavy and tail-broken inertia inside the clamp", function()
		local delay = BossCombatFSM.computePostRecoveryTurnDelay
		assert.near(delay(nil, nil), 0.55, 1e-9)
		assert.near(delay("Combo", false), 0.55, 1e-9)
		assert.near(delay("Roar", true), 0.70, 1e-9)
		for _, category in { "Melee", "Charge", "LeapSlam", "AoE" } do
			assert.near(delay(category, false), 0.70, 1e-9)
			assert.near(delay(category, true), 0.85, 1e-9)
		end
		for _, category in { "", "Unknown", "Melee", "Combo" } do
			for _, broken in { false, true } do
				local value = delay(category, broken)
				assert.truthy(value >= 0.45 and value <= 0.95)
			end
		end
	end)

	t.test("computeLockAtFromLeadTime clamps hitStart minus lead into the stage window", function()
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(1.20, 0.40, 0.55), 0.80, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(0.45, 0.40, 0), 0.05, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(0.78, 0.40, 0.45), 0.45, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(1.05, 0.50, 0), 0.55, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(0.90, 0, 0), 0.90, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(0.90, 2.00, 0.20), 0.20, 1e-9)
		assert.near(BossCombatFSM.computeLockAtFromLeadTime(0 / 0, 0.40, 0.10), 0.10, 1e-9)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(101), 0.65)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(102), 0.40)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(104), 0.55)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(107), 0.45)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(108), 0.35)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(110), 0.50)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(115), 0.30)
		assert.equal(BossCombatFSM.resolveAimLeadTimeSec(100), nil)
		assert.truthy(BossCombatFSM.shouldApplyPilotAimLeadTime(102))
		assert.falsy(BossCombatFSM.shouldApplyPilotAimLeadTime(101))
		assert.falsy(BossCombatFSM.shouldApplyPilotAimLeadTime(100))
	end)

	t.test("tracking turn-rate clamps before lock and stops after lock", function()
		local rate = BossCombatFSM.resolveTurnRate(102)
		local dt = 0.10
		local before = BossCombatFSM.computeTrackingTurnDelta(0, 1.0, rate, dt, false)
		assert.near(before, rate * dt, 1e-9)
		local small = BossCombatFSM.computeTrackingTurnDelta(0, 0.05, rate, dt, false)
		assert.near(small, 0.05, 1e-9)
		local after = BossCombatFSM.computeTrackingTurnDelta(0, 1.0, rate, dt, true)
		assert.equal(after, 0)
		local heavy = BossCombatFSM.computeTrackingTurnDelta(0, -2.0, BossCombatFSM.resolveTurnRate(110), dt, false)
		assert.near(heavy, -BossCombatFSM.resolveTurnRate(110) * dt, 1e-9)
		assert.equal(BossCombatFSM.computeTrackingTurnDelta(0 / 0, 1, rate, dt, false), 0)
	end)

	t.test("attack interval scales post-recovery idle wait and recovery keeps guaranteed floors", function()
		assert.near(BossCombatFSM.computeAttackIntervalWait(0.80, 0.85), 0.68, 1e-9)
		assert.near(BossCombatFSM.computeAttackIntervalWait(0.80, 1.10), 0.88, 1e-9)
		assert.near(BossCombatFSM.computeAttackIntervalWait(0.80, 1), 0.80, 1e-9)
		assert.near(BossCombatFSM.computeAttackIntervalWait(0.80, 0), 0.80, 1e-9)
		assert.near(BossCombatFSM.computeAttackIntervalWait(0, 0.80), 0, 1e-9)
		assert.near(BossCombatFSM.computeAttackIntervalWait(1.24, 0.80), 0.992, 1e-9)
		assert.near(BossCombatFSM.computeFinalRecovery(1.80, 1.10, 1.80), 1.98, 1e-9)
		assert.near(BossCombatFSM.computeFinalRecovery(1.80, 0.50, 1.80), 1.80, 1e-9)
		assert.near(BossCombatFSM.computeFinalRecovery(2.70, 1.05, 2.70), 2.835, 1e-9)
		assert.near(BossCombatFSM.computeFinalRecovery(2.50, 0.50, 2.50), 2.50, 1e-9)
		assert.near(BossCombatFSM.computeFinalRecovery(1.80, 0 / 0, 1.40), 1.80, 1e-9)
	end)

	t.test(
		"resolveAttackOutcomeExposure separates AllMissed, HitAny, and WallCrash without stacking bonuses",
		function()
			local missed = BossCombatFSM.resolveAttackOutcomeExposure("AllMissed", 1.80, 0.70, 1.20)
			assert.equal(missed.outcome, "AllMissed")
			assert.near(missed.baseRecoverySec, 1.80, 1e-9)
			assert.near(missed.bonusExposureSec, 0.70, 1e-9)
			assert.near(missed.totalRecoverySec, 2.50, 1e-9)

			local hitAny = BossCombatFSM.resolveAttackOutcomeExposure("HitAny", 1.80, 0.70, 1.20)
			assert.equal(hitAny.outcome, "HitAny")
			assert.near(hitAny.baseRecoverySec, 1.80, 1e-9)
			assert.near(hitAny.bonusExposureSec, 0, 1e-9)
			assert.near(hitAny.totalRecoverySec, 1.80, 1e-9)

			local wall = BossCombatFSM.resolveAttackOutcomeExposure("WallCrash", 1.80, 0.70, 1.20)
			assert.equal(wall.outcome, "WallCrash")
			assert.near(wall.baseRecoverySec, 1.80, 1e-9)
			assert.near(wall.bonusExposureSec, 1.20, 1e-9)
			assert.near(wall.totalRecoverySec, 3.00, 1e-9)
			assert.truthy(wall.bonusExposureSec ~= 0.70 + 1.20)
			assert.truthy(wall.totalRecoverySec < 1.80 + 0.70 + 1.20)

			local invalid = BossCombatFSM.resolveAttackOutcomeExposure("AllMissed", 0 / 0, -1, math.huge)
			assert.near(invalid.baseRecoverySec, 0, 1e-9)
			assert.near(invalid.bonusExposureSec, 0, 1e-9)
			assert.near(invalid.totalRecoverySec, 0, 1e-9)
		end
	)
end
