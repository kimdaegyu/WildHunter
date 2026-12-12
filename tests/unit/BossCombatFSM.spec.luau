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
end
