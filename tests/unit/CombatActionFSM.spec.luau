--!strict

local CombatActionFSM = require("../../src/ReplicatedStorage/Shared/Rules/CombatActionFSM")
local SoftAimRules = require("../../src/ReplicatedStorage/Shared/Rules/SoftAimRules")

local IDENTITY = {
	attackSpeedMult = 1,
	chargeTimeMult = 1,
	damageMult = 1,
	dodgeCooldownMult = 1,
	criRateAdd = 0,
	gaugeGainMult = 1,
}

local function makeMove(
	slot: string,
	attackMoveDist: number,
	comboWindowSec: number,
	chargeSec: number,
	cooldownSec: number,
	gaugeDelta: number
): any
	return {
		id = 1,
		weaponType = "Greatsword",
		moveSlot = slot,
		motionValue = 1,
		stunDamage = 1,
		knockdownDamage = 1,
		partBreakMult = 1,
		gaugeDelta = gaugeDelta,
		chargeSec = chargeSec,
		cooldownSec = cooldownSec,
		attackMoveDist = attackMoveDist,
		hitStartSec = 0.2,
		hitEndSec = 0.4,
		comboWindowSec = comboWindowSec,
		dodgeCancelSec = 0.55,
		recoveryEndSec = 0.8,
		animClipName = "Player_Test_" .. slot,
	}
end

local function baseConfig(): any
	return {
		weaponType = "Greatsword",
		gaugeMax = 100,
		modifiers = IDENTITY,
		inputBufferWindowSec = 0.2,
		baseDodgeCooldownSec = 1.2,
		dodgeIFrameStartSec = 0.05,
		dodgeIFrameEndSec = 0.32,
		dodgeDurationSec = 0.45,
		dodgeMoveDist = 11,
		moves = {
			Normal1 = makeMove("Normal1", 4, 0.5, 0, 0, 25),
			Normal2 = makeMove("Normal2", 5, 0.5, 0, 0, 25),
			Normal3 = makeMove("Normal3", 6, 0, 0, 0, 50),
			Charge1 = makeMove("Charge1", 5.5, 0, 0.65, 0, 40),
			Charge2 = makeMove("Charge2", 7.5, 0, 1.35, 0, 100),
			Special = makeMove("Special", 9, 0, 0, 0, -100),
			Skill1 = makeMove("Skill1", 8, 0, 0, 6, 15),
			Skill2 = makeMove("Skill2", 10, 0, 0, 10, 20),
		},
	}
end

local function withMove(config: any, slot: string, fields: { [string]: any }): any
	local moves = table.clone(config.moves)
	local move = table.clone(moves[slot])
	for key, value in fields do
		move[key] = value
	end
	moves[slot] = move
	local copy = table.clone(config)
	copy.moves = moves
	return copy
end

local function withModifiers(config: any, modifiers: any): any
	local copy = table.clone(config)
	copy.modifiers = modifiers
	return copy
end

local function dirX(): { x: number, z: number }
	return { x = 1, z = 0 }
end

local function dirZ(): { x: number, z: number }
	return { x = 0, z = 1 }
end

local function hasEvent(events: { string }, name: string): boolean
	for _, eventName in events do
		if eventName == name then
			return true
		end
	end
	return false
end

local function press(state: any, cfg: any, inputType: string, desired: any, targets: any?, aim: any?): any
	local nextState = CombatActionFSM.submitInput(state, cfg, inputType, desired, targets, aim)
	return nextState
end

return function(t: any)
	local assert = t.assert
	local config = baseConfig()

	t.test("locks facing during a swing and changes it at each combo step", function()
		local state = CombatActionFSM.createInitial(dirZ(), 0)
		local started, startedEvents = CombatActionFSM.submitInput(state, config, "NormalAttack", dirZ())
		assert.equal(startedEvents[1], "MoveStarted:Normal1")
		assert.equal(state.phase, "Idle", "submit does not mutate the caller")
		assert.near(started.facing.z, 1)
		assert.falsy(CombatActionFSM.step(started, config, 0.016).canFreeMove)

		local mid = CombatActionFSM.step(started, config, 0.2).state
		local locked, _lockedEvents = CombatActionFSM.submitInput(mid, config, "NormalAttack", dirX())
		assert.equal(locked.activeMove, "Normal1")
		assert.equal(locked.buffered, nil)
		assert.near(locked.facing.z, 1)
		assert.near(locked.facing.x, 0)

		local atWindow = CombatActionFSM.step(started, config, 0.5).state
		local second, secondEvents = CombatActionFSM.submitInput(atWindow, config, "NormalAttack", dirX())
		assert.equal(second.activeMove, "Normal2")
		assert.equal(second.phaseElapsed, 0)
		assert.near(second.facing.x, 1)
		assert.near(second.facing.z, 0)
		assert.truthy(hasEvent(secondEvents, "MoveEnded"))
		assert.truthy(hasEvent(secondEvents, "MoveStarted:Normal2"))

		local secondMid = CombatActionFSM.step(second, config, 0.2).state
		local stillLocked = press(secondMid, config, "NormalAttack", { x = 0, z = -1 })
		assert.equal(stillLocked.activeMove, "Normal2")
		assert.near(stillLocked.facing.x, 1)

		local secondWindow = CombatActionFSM.step(second, config, 0.5).state
		local third = press(secondWindow, config, "NormalAttack", { x = 0, z = -1 })
		assert.equal(third.activeMove, "Normal3")
		assert.near(third.facing.z, -1)
		assert.near(third.facing.x, 0)

		local idleStep = CombatActionFSM.step(CombatActionFSM.createInitial(dirZ(), 0), config, 0)
		assert.truthy(idleStep.canFreeMove)
		assert.falsy(idleStep.directionLocked)
		local attackStep = CombatActionFSM.step(started, config, 0.1)
		assert.falsy(attackStep.canFreeMove)
		assert.truthy(attackStep.directionLocked)
		assert.equal(attackStep.state.phase, "Attacking")
	end)

	t.test("sums attack movement to the move distance for tiny and uneven steps", function()
		local moveConfig = withMove(config, "Normal1", { attackMoveDist = 3.5, comboWindowSec = 0 })
		local state = press(CombatActionFSM.createInitial(dirX(), 0), moveConfig, "NormalAttack", dirX())

		local function travel(dts: { number }): (number, number, any)
			local cursor = state
			local totalX = 0
			local totalZ = 0
			for _, dt in dts do
				local result = CombatActionFSM.step(cursor, moveConfig, dt)
				totalX += result.displacement.x
				totalZ += result.displacement.z
				cursor = result.state
				if cursor.phase ~= "Idle" then
					assert.falsy(result.canFreeMove)
				end
			end
			return totalX, totalZ, cursor
		end

		local tiny = {}
		for _ = 1, 60 do
			table.insert(tiny, 0.016)
		end
		local tinyX, tinyZ, tinyState = travel(tiny)
		assert.equal(tinyState.phase, "Idle")
		assert.truthy(CombatActionFSM.step(tinyState, moveConfig, 0).canFreeMove)
		assert.near(tinyX, 3.5, 1e-4)
		assert.near(tinyZ, 0, 1e-4)

		local unevenX, unevenZ, unevenState = travel({ 0.016, 0.05, 0.007, 0.2, 0.033, 0.5 })
		assert.equal(unevenState.phase, "Idle")
		assert.near(unevenX, 3.5, 1e-4)
		assert.near(unevenZ, 0, 1e-4)

		local half = CombatActionFSM.step(state, moveConfig, 0.2)
		assert.near(half.displacement.x, 1.75, 1e-4)
		assert.near(half.state.movedDistInPhase, 1.75, 1e-4)
		local rest = CombatActionFSM.step(half.state, moveConfig, 0.2)
		assert.near(half.displacement.x + rest.displacement.x, 3.5, 1e-4)
		local afterHit = CombatActionFSM.step(rest.state, moveConfig, 0.1)
		assert.near(afterHit.displacement.x, 0, 1e-4)
		assert.equal(afterHit.state.phase, "Attacking")
	end)

	t.test("buffers a combo pressed 0.10s early and ignores a press 0.40s early", function()
		local state = press(CombatActionFSM.createInitial(dirZ(), 0), config, "NormalAttack", dirZ())
		local tooEarly = CombatActionFSM.step(state, config, 0.1).state
		local ignored = press(tooEarly, config, "NormalAttack", dirX())
		assert.equal(ignored.buffered, nil)
		assert.equal(ignored.activeMove, "Normal1")
		local stillFirst = CombatActionFSM.step(ignored, config, 0.4).state
		assert.equal(stillFirst.activeMove, "Normal1")
		assert.near(stillFirst.phaseElapsed, 0.5, 1e-4)

		local primed = CombatActionFSM.step(state, config, 0.4).state
		local buffered = press(primed, config, "NormalAttack", dirX())
		assert.equal(buffered.activeMove, "Normal1")
		assert.near(buffered.facing.z, 1)
		assert.truthy(buffered.buffered ~= nil)
		assert.equal(buffered.buffered.inputType, "NormalAttack")
		local chained = CombatActionFSM.step(buffered, config, 0.1)
		assert.equal(chained.state.activeMove, "Normal2")
		assert.near(chained.state.phaseElapsed, 0, 1e-4)
		assert.near(chained.state.now, 0.5, 1e-4)
		assert.near(chained.state.facing.x, 1)
		assert.equal(chained.state.buffered, nil)
		assert.truthy(hasEvent(chained.events, "MoveStarted:Normal2"))

		local narrow = table.clone(config)
		narrow.inputBufferWindowSec = 0.01
		local expired = CombatActionFSM.step(buffered, narrow, 0.1)
		assert.equal(expired.state.activeMove, "Normal1")
		assert.equal(expired.state.buffered, nil)
	end)

	t.test("releases charge tiers, cancels instantly, and dodges out of a charge into i-frames", function()
		local function releaseAfter(dt: number): any
			local charging = press(CombatActionFSM.createInitial(dirZ(), 0), config, "ChargeStart", dirZ())
			charging = CombatActionFSM.step(charging, config, dt).state
			assert.equal(charging.phase, "Charging")
			assert.falsy(CombatActionFSM.step(charging, config, 0).canFreeMove)
			assert.falsy(CombatActionFSM.step(charging, config, 0).directionLocked)
			return press(charging, config, "ChargeRelease", dirX())
		end

		assert.equal(releaseAfter(0.1).activeMove, "Normal1")
		assert.equal(releaseAfter(0.65).activeMove, "Charge1")
		assert.equal(releaseAfter(1).activeMove, "Charge1")
		local charged = releaseAfter(1.35)
		assert.equal(charged.activeMove, "Charge2")
		assert.near(charged.facing.x, 1)

		local charging = press(CombatActionFSM.createInitial(dirZ(), 0), config, "ChargeStart", dirZ())
		charging = CombatActionFSM.step(charging, config, 0.4).state
		local cancelled, cancelEvents = CombatActionFSM.submitInput(charging, config, "ChargeCancel", dirZ())
		assert.equal(cancelled.phase, "Idle")
		assert.equal(cancelled.chargeElapsed, 0)
		assert.deepEqual(cancelEvents, { "ChargeCancelled" })
		assert.truthy(CombatActionFSM.step(cancelled, config, 0).canFreeMove)

		local dodgeCharging = press(CombatActionFSM.createInitial(dirZ(), 0), config, "ChargeStart", dirZ())
		local dodged, dodgeEvents = CombatActionFSM.submitInput(dodgeCharging, config, "Dodge", dirX())
		assert.deepEqual(dodgeEvents, { "ChargeCancelled", "DodgeStarted" })
		assert.equal(dodged.phase, "Dodging")
		assert.near(dodged.facing.x, 1)
		local iframe = CombatActionFSM.step(dodged, config, 0.05)
		assert.truthy(iframe.state.hasIFrame)
		assert.truthy(iframe.hasIFrame)
		assert.falsy(iframe.canFreeMove)
		assert.truthy(iframe.directionLocked)
		local closed = CombatActionFSM.step(dodged, config, 0.32)
		assert.falsy(closed.state.hasIFrame)
		assert.equal(closed.state.phase, "Dodging")
		local finished = CombatActionFSM.step(dodged, config, 0.45)
		assert.equal(finished.state.phase, "Idle")
		assert.near(finished.displacement.x, 11, 1e-4)
	end)

	t.test("spends special gauge and enforces skill and dodge cooldowns", function()
		local idle = CombatActionFSM.createInitial(dirZ(), 0)
		local denied = press(idle, config, "Special", dirZ())
		assert.equal(denied.phase, "Idle")
		assert.equal(denied.combatGauge, 0)
		assert.equal(idle.combatGauge, 0)

		local half = CombatActionFSM.applyGaugeOnHit(idle, config, "Normal3")
		assert.equal(half.combatGauge, 50)
		assert.equal(idle.combatGauge, 0)
		local stillDenied = press(half, config, "Special", dirZ())
		assert.equal(stillDenied.phase, "Idle")
		assert.equal(stillDenied.combatGauge, 50)

		local full = CombatActionFSM.applyGaugeOnHit(half, config, "Normal3")
		assert.equal(full.combatGauge, 100)
		local capped = CombatActionFSM.applyGaugeOnHit(full, config, "Charge2")
		assert.equal(capped.combatGauge, 100)
		local special, specialEvents = CombatActionFSM.submitInput(full, config, "Special", dirX())
		assert.equal(special.activeMove, "Special")
		assert.equal(special.combatGauge, 0)
		assert.equal(specialEvents[1], "MoveStarted:Special")
		local unchanged = CombatActionFSM.applyGaugeOnHit(special, config, "Special")
		assert.equal(unchanged.combatGauge, 0)

		local skill, skillEvents = CombatActionFSM.submitInput(idle, config, "Skill1", dirZ())
		assert.equal(skill.activeMove, "Skill1")
		assert.equal(skill.skill1CooldownEnd, 6)
		assert.equal(skill.skill2CooldownEnd, 0)
		assert.equal(skillEvents[1], "MoveStarted:Skill1")
		local during = press(skill, config, "Skill1", dirZ())
		assert.equal(during.activeMove, "Skill1")
		local afterSwing = CombatActionFSM.step(skill, config, 1).state
		assert.equal(afterSwing.phase, "Idle")
		local cooled = press(afterSwing, config, "Skill1", dirZ())
		assert.equal(cooled.phase, "Idle")
		local ready = CombatActionFSM.step(afterSwing, config, 5).state
		assert.near(ready.now, 6, 1e-4)
		assert.equal(press(ready, config, "Skill1", dirZ()).activeMove, "Skill1")
		local other = press(idle, config, "Skill2", dirZ())
		assert.equal(other.activeMove, "Skill2")
		assert.equal(other.skill2CooldownEnd, 10)

		local dodge = press(idle, config, "Dodge", dirX())
		local dodgeIdle = CombatActionFSM.step(dodge, config, 0.45).state
		assert.equal(dodgeIdle.phase, "Idle")
		assert.equal(press(dodgeIdle, config, "Dodge", dirZ()).phase, "Idle")
		local dodgeReady = CombatActionFSM.step(dodge, config, 1.2).state
		assert.equal(press(dodgeReady, config, "Dodge", dirZ()).phase, "Dodging")
	end)

	t.test("scales attack timestamps and charge thresholds without scaling dodge i-frames", function()
		local fast = withModifiers(config, {
			attackSpeedMult = 2,
			chargeTimeMult = 0.5,
			damageMult = 1,
			dodgeCooldownMult = 0.5,
			criRateAdd = 0,
			gaugeGainMult = 2,
		})
		local state = press(CombatActionFSM.createInitial(dirZ(), 0), fast, "NormalAttack", dirZ())
		local beforeHit = CombatActionFSM.step(state, fast, 0.09)
		assert.falsy(hasEvent(beforeHit.events, "HitStart"))
		local hit = CombatActionFSM.step(state, fast, 0.1)
		assert.deepEqual(hit.events, { "HitStart" })
		assert.truthy(hit.hitActive)
		local ended = CombatActionFSM.step(state, fast, 0.4)
		assert.equal(ended.state.phase, "Idle")
		assert.truthy(hasEvent(ended.events, "HitStart"))
		assert.truthy(hasEvent(ended.events, "HitEnd"))
		assert.truthy(hasEvent(ended.events, "MoveEnded"))

		local charging = press(CombatActionFSM.createInitial(dirZ(), 0), fast, "ChargeStart", dirZ())
		local short = CombatActionFSM.step(charging, fast, 0.2).state
		assert.equal(press(short, fast, "ChargeRelease", dirZ()).activeMove, "Normal1")
		local tier1 = CombatActionFSM.step(charging, fast, 0.325).state
		assert.equal(press(tier1, fast, "ChargeRelease", dirZ()).activeMove, "Charge1")
		local tier2 = CombatActionFSM.step(charging, fast, 0.675).state
		assert.equal(press(tier2, fast, "ChargeRelease", dirZ()).activeMove, "Charge2")

		local dodge = press(CombatActionFSM.createInitial(dirZ(), 0), fast, "Dodge", dirZ())
		assert.near(dodge.dodgeCooldownEnd, 0.6, 1e-4)
		assert.equal(CombatActionFSM.step(dodge, fast, 0.3).state.phase, "Dodging")
		assert.truthy(CombatActionFSM.step(dodge, fast, 0.05).state.hasIFrame)
		assert.equal(CombatActionFSM.step(dodge, fast, 0.45).state.phase, "Idle")

		local gained = CombatActionFSM.applyGaugeOnHit(CombatActionFSM.createInitial(), fast, "Normal3")
		assert.equal(gained.combatGauge, 100)
	end)

	t.test("applies soft aim on the swing that starts, including a buffered combo", function()
		local aim = { origin = { x = 0, z = 0 }, maxAngleDeg = 30, maxDist = 18, assistStrength = 0.65 }
		local pos = { x = math.sin(math.rad(15)) * 8, z = math.cos(math.rad(15)) * 8 }
		local targets = { { id = "mob", pos = pos, alive = true } }
		local expected = SoftAimRules.resolveAim(aim.origin, dirZ(), targets, 30, 18, 0.65)
		local aimed = press(CombatActionFSM.createInitial(dirZ(), 0), config, "NormalAttack", dirZ(), targets, aim)
		assert.near(aimed.facing.x, expected.dir.x, 1e-4)
		assert.near(aimed.facing.z, expected.dir.z, 1e-4)

		local outside = press(CombatActionFSM.createInitial(dirZ(), 0), config, "NormalAttack", dirZ(), {
			{ id = "wide", pos = { x = 8, z = 0 }, alive = false },
		}, aim)
		assert.near(outside.facing.x, 0)
		assert.near(outside.facing.z, 1)

		local primed = CombatActionFSM.step(aimed, config, 0.4).state
		local bufferedAim = press(primed, config, "NormalAttack", dirZ())
		local chained = CombatActionFSM.step(bufferedAim, config, 0.1, targets, aim)
		assert.equal(chained.state.activeMove, "Normal2")
		assert.near(chained.state.facing.x, expected.dir.x, 1e-4)
	end)

	t.test("buffers a recovery input and keeps dodge movement on the locked facing", function()
		local finisher = withMove(config, "Normal3", { comboWindowSec = 0 })
		local full = CombatActionFSM.applyGaugeOnHit(
			CombatActionFSM.applyGaugeOnHit(CombatActionFSM.createInitial(dirZ(), 0), finisher, "Normal3"),
			finisher,
			"Normal3"
		)
		local swinging = press(full, finisher, "NormalAttack", dirZ())
		local atSecond = press(CombatActionFSM.step(swinging, finisher, 0.5).state, finisher, "NormalAttack", dirZ())
		local atThird = press(CombatActionFSM.step(atSecond, finisher, 0.5).state, finisher, "NormalAttack", dirZ())
		assert.equal(atThird.activeMove, "Normal3")
		local open = CombatActionFSM.step(atThird, finisher, 0.6).state
		local buffered = press(open, finisher, "Special", dirX())
		assert.equal(buffered.buffered.inputType, "Special")
		assert.near(buffered.facing.z, 1)
		local fired = CombatActionFSM.step(buffered, finisher, 0.2)
		assert.equal(fired.state.activeMove, "Special")
		assert.equal(fired.state.combatGauge, 0)
		assert.near(fired.state.facing.x, 1)

		local dodge = press(CombatActionFSM.createInitial(dirZ(), 0), config, "Dodge", dirZ())
		local first = CombatActionFSM.step(dodge, config, 0.225)
		assert.near(first.displacement.z, 5.5, 1e-4)
		assert.falsy(first.canFreeMove)
		local second = CombatActionFSM.step(first.state, config, 0.225)
		assert.equal(second.state.phase, "Idle")
		assert.near(first.displacement.z + second.displacement.z, 11, 1e-4)
	end)

	t.test("cancels allowed skills at HitEndSec and keeps Normal1/Normal2 on recovery", function()
		local cancelConfig = withMove(config, "Normal1", { cancelToSlots = { "Dodge" } })
		cancelConfig = withMove(cancelConfig, "Normal2", { cancelToSlots = { "Dodge" } })
		cancelConfig = withMove(cancelConfig, "Normal3", { cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Charge2", { cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Skill1", { cancelToSlots = { "Dodge", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Skill2", { cancelToSlots = { "Dodge", "Skill1", "Special" } })
		cancelConfig = withMove(cancelConfig, "Special", { cancelToSlots = { "Dodge", "Skill1", "Skill2" } })

		local function comboToNormal3(cfg: any, gauge: number): any
			local state = CombatActionFSM.createInitial(dirZ(), 0)
			state.combatGauge = gauge
			local first = press(state, cfg, "NormalAttack", dirZ())
			local second = press(CombatActionFSM.step(first, cfg, 0.5).state, cfg, "NormalAttack", dirZ())
			return press(CombatActionFSM.step(second, cfg, 0.5).state, cfg, "NormalAttack", dirZ())
		end

		local normal1 = press(CombatActionFSM.createInitial(dirZ(), 0), cancelConfig, "NormalAttack", dirZ())
		local normal1HitEnd = CombatActionFSM.step(normal1, cancelConfig, 0.4).state
		local blockedNormal1 = press(normal1HitEnd, cancelConfig, "Skill1", dirX())
		assert.equal(blockedNormal1.activeMove, "Normal1")
		assert.equal(blockedNormal1.buffered, nil)

		local first = press(CombatActionFSM.createInitial(dirZ(), 0), cancelConfig, "NormalAttack", dirZ())
		local normal2 =
			press(CombatActionFSM.step(first, cancelConfig, 0.5).state, cancelConfig, "NormalAttack", dirZ())
		local normal2HitEnd = CombatActionFSM.step(normal2, cancelConfig, 0.4).state
		local blockedNormal2 = press(normal2HitEnd, cancelConfig, "Special", dirX())
		assert.equal(blockedNormal2.activeMove, "Normal2")

		local third = comboToNormal3(cancelConfig, 100)
		assert.equal(third.activeMove, "Normal3")
		local tooEarly = CombatActionFSM.step(third, cancelConfig, 0.15).state
		local ignored = press(tooEarly, cancelConfig, "Skill1", dirX())
		assert.equal(ignored.activeMove, "Normal3")
		assert.equal(ignored.buffered, nil)

		local primed = CombatActionFSM.step(third, cancelConfig, 0.25).state
		local buffered = press(primed, cancelConfig, "Skill1", dirX())
		assert.equal(buffered.activeMove, "Normal3")
		assert.truthy(buffered.buffered ~= nil)
		assert.equal(buffered.buffered.inputType, "Skill1")
		local cancelled = CombatActionFSM.step(CombatActionFSM.markHitConnected(buffered), cancelConfig, 0.15)
		assert.equal(cancelled.state.activeMove, "Skill1")
		assert.near(cancelled.state.phaseElapsed, 0, 1e-4)
		assert.truthy(hasEvent(cancelled.events, "MoveEnded"))
		assert.truthy(hasEvent(cancelled.events, "MoveStarted:Skill1"))

		local atHitEnd = CombatActionFSM.step(third, cancelConfig, 0.4).state
		local confirmedHitEnd = CombatActionFSM.markHitConnected(atHitEnd)
		local skillCancel, skillEvents = CombatActionFSM.submitInput(confirmedHitEnd, cancelConfig, "Skill2", dirX())
		assert.equal(skillCancel.activeMove, "Skill2")
		assert.truthy(hasEvent(skillEvents, "MoveStarted:Skill2"))

		local specialCancel = press(confirmedHitEnd, cancelConfig, "Special", dirX())
		assert.equal(specialCancel.activeMove, "Special")
		assert.equal(specialCancel.combatGauge, 0)

		local broke = comboToNormal3(cancelConfig, 50)
		local brokeHitEnd = CombatActionFSM.step(broke, cancelConfig, 0.4).state
		local deniedSpecial = press(brokeHitEnd, cancelConfig, "Special", dirX())
		assert.equal(deniedSpecial.activeMove, "Normal3")
		assert.equal(deniedSpecial.combatGauge, 50)

		local skill1 = press(CombatActionFSM.createInitial(dirZ(), 0), cancelConfig, "Skill1", dirZ())
		local skill1HitEnd = CombatActionFSM.step(skill1, cancelConfig, 0.4).state
		assert.equal(press(skill1HitEnd, cancelConfig, "Skill2", dirX()).activeMove, "Skill2")
		assert.equal(press(skill1HitEnd, cancelConfig, "Skill1", dirX()).activeMove, "Skill1")
		local cooledSkill1 = CombatActionFSM.step(skill1, cancelConfig, 6).state
		assert.equal(cooledSkill1.phase, "Idle")
		local skill2 = press(cooledSkill1, cancelConfig, "Skill2", dirZ())
		local skill2HitEnd = CombatActionFSM.step(skill2, cancelConfig, 0.4).state
		assert.equal(
			press(CombatActionFSM.markHitConnected(skill2HitEnd), cancelConfig, "Skill1", dirX()).activeMove,
			"Skill1"
		)
		local deniedRepeat = press(skill2HitEnd, cancelConfig, "Skill2", dirX())
		assert.equal(deniedRepeat.activeMove, "Skill2")

		local charged = press(CombatActionFSM.createInitial(dirZ(), 0), cancelConfig, "ChargeStart", dirZ())
		charged = CombatActionFSM.step(charged, cancelConfig, 1.35).state
		local charge2 = press(charged, cancelConfig, "ChargeRelease", dirZ())
		assert.equal(charge2.activeMove, "Charge2")
		local chargeHitEnd = CombatActionFSM.step(charge2, cancelConfig, 0.4).state
		assert.equal(
			press(CombatActionFSM.markHitConnected(chargeHitEnd), cancelConfig, "Skill1", dirX()).activeMove,
			"Skill1"
		)

		assert.truthy(CombatActionFSM.isMaxChargeSlot(cancelConfig, "Charge2"))
		assert.falsy(CombatActionFSM.isMaxChargeSlot(cancelConfig, "Charge1"))
		local withCharge3 = table.clone(cancelConfig)
		local chargeMoves = table.clone(cancelConfig.moves)
		chargeMoves.Charge3 = makeMove("Charge3", 9.5, 0, 2.05, 0, 55)
		withCharge3.moves = chargeMoves
		assert.truthy(CombatActionFSM.isMaxChargeSlot(withCharge3, "Charge3"))
		assert.falsy(CombatActionFSM.isMaxChargeSlot(withCharge3, "Charge2"))

		local cooling = CombatActionFSM.createInitial(dirZ(), 10)
		cooling.skill1CooldownEnd = 14
		cooling.skill2CooldownEnd = 12
		local reduced = CombatActionFSM.reduceSkillCooldowns(cooling, 1.5)
		assert.equal(cooling.skill1CooldownEnd, 14)
		assert.equal(reduced.skill1CooldownEnd, 12.5)
		assert.equal(reduced.skill2CooldownEnd, 10.5)
		local clamped = CombatActionFSM.reduceSkillCooldowns(cooling, 9)
		assert.equal(clamped.skill1CooldownEnd, 10)
		assert.equal(clamped.skill2CooldownEnd, 10)
		local ignoredReduce = CombatActionFSM.reduceSkillCooldowns(cooling, 0 / 0)
		assert.equal(ignoredReduce.skill1CooldownEnd, 14)
		assert.equal(CombatActionFSM.reduceSkillCooldowns(cooling, 0).skill2CooldownEnd, 12)
	end)

	t.test("requires a connected hit before HitEndSec skill cancel except Skill1", function()
		local cancelConfig = withMove(config, "Normal1", { cancelToSlots = { "Dodge" } })
		cancelConfig = withMove(cancelConfig, "Normal2", { cancelToSlots = { "Dodge" } })
		cancelConfig = withMove(cancelConfig, "Normal3", { cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Charge2", { cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Skill1", { cancelToSlots = { "Dodge", "Skill2", "Special" } })
		cancelConfig = withMove(cancelConfig, "Skill2", { cancelToSlots = { "Dodge", "Skill1", "Special" } })
		cancelConfig = withMove(cancelConfig, "Special", { cancelToSlots = { "Dodge", "Skill1", "Skill2" } })

		local function comboToNormal3(cfg: any, gauge: number): any
			local state = CombatActionFSM.createInitial(dirZ(), 0)
			state.combatGauge = gauge
			local first = press(state, cfg, "NormalAttack", dirZ())
			local second = press(CombatActionFSM.step(first, cfg, 0.5).state, cfg, "NormalAttack", dirZ())
			return press(CombatActionFSM.step(second, cfg, 0.5).state, cfg, "NormalAttack", dirZ())
		end

		local function releaseHeld(cfg: any, hold: number): any
			local charging = press(CombatActionFSM.createInitial(dirZ(), 0), cfg, "ChargeStart", dirZ())
			charging = CombatActionFSM.step(charging, cfg, hold).state
			return press(charging, cfg, "ChargeRelease", dirZ())
		end

		local function beginMove(cfg: any, inputType: string, gauge: number): any
			local state = CombatActionFSM.createInitial(dirZ(), 0)
			state.combatGauge = gauge
			return press(state, cfg, inputType, dirZ())
		end

		local function atHitEnd(state: any, cfg: any): any
			return CombatActionFSM.step(state, cfg, 0.4).state
		end

		local idle = CombatActionFSM.createInitial(dirZ(), 4)
		assert.equal(idle.hitConnectedInPhase, false)
		idle.hitConnectedInPhase = true
		idle.combatGauge = 12
		local clearedIdle = CombatActionFSM.markHitConnected(idle)
		assert.equal(idle.hitConnectedInPhase, true)
		assert.equal(idle.combatGauge, 12)
		assert.equal(clearedIdle.phase, "Idle")
		assert.equal(clearedIdle.hitConnectedInPhase, false)
		assert.equal(clearedIdle.combatGauge, 12)
		assert.near(clearedIdle.now, 4)

		local dirtyIdle = CombatActionFSM.createInitial(dirZ(), 0)
		dirtyIdle.hitConnectedInPhase = true
		local enteredCharge = press(dirtyIdle, cancelConfig, "ChargeStart", dirZ())
		assert.equal(dirtyIdle.hitConnectedInPhase, true)
		assert.equal(enteredCharge.phase, "Charging")
		assert.equal(enteredCharge.hitConnectedInPhase, false)
		enteredCharge.hitConnectedInPhase = true
		local clearedCharge = CombatActionFSM.markHitConnected(enteredCharge)
		assert.equal(enteredCharge.phase, "Charging")
		assert.equal(enteredCharge.hitConnectedInPhase, true)
		assert.equal(clearedCharge.phase, "Charging")
		assert.equal(clearedCharge.hitConnectedInPhase, false)

		local dodging = press(CombatActionFSM.createInitial(dirZ(), 0), cancelConfig, "Dodge", dirX())
		dodging.hitConnectedInPhase = true
		local clearedDodge = CombatActionFSM.markHitConnected(dodging)
		assert.equal(dodging.phase, "Dodging")
		assert.equal(dodging.hitConnectedInPhase, true)
		assert.equal(clearedDodge.phase, "Dodging")
		assert.equal(clearedDodge.hitConnectedInPhase, false)
		assert.near(clearedDodge.facing.x, 1)

		local third = comboToNormal3(cancelConfig, 100)
		local normal3End = atHitEnd(third, cancelConfig)
		assert.equal(normal3End.hitConnectedInPhase, false)
		assert.equal(press(normal3End, cancelConfig, "Skill1", dirX()).activeMove, "Normal3")
		assert.equal(press(normal3End, cancelConfig, "Skill2", dirX()).activeMove, "Normal3")
		assert.equal(press(normal3End, cancelConfig, "Special", dirX()).activeMove, "Normal3")
		assert.equal(press(normal3End, cancelConfig, "Skill2", dirX()).buffered, nil)
		local confirmedNormal3 = CombatActionFSM.markHitConnected(normal3End)
		assert.equal(normal3End.hitConnectedInPhase, false)
		assert.equal(confirmedNormal3.hitConnectedInPhase, true)
		assert.equal(press(confirmedNormal3, cancelConfig, "Skill1", dirX()).activeMove, "Skill1")
		assert.equal(press(confirmedNormal3, cancelConfig, "Skill2", dirX()).activeMove, "Skill2")
		local specialFromNormal3 = press(confirmedNormal3, cancelConfig, "Special", dirX())
		assert.equal(specialFromNormal3.activeMove, "Special")
		assert.equal(specialFromNormal3.hitConnectedInPhase, false)
		assert.equal(specialFromNormal3.combatGauge, 0)

		local swinging = CombatActionFSM.step(third, cancelConfig, 0.2).state
		local markedSwing = CombatActionFSM.markHitConnected(swinging)
		local stillMarked = CombatActionFSM.step(markedSwing, cancelConfig, 0.05).state
		assert.equal(swinging.hitConnectedInPhase, false)
		assert.equal(stillMarked.activeMove, "Normal3")
		assert.equal(stillMarked.hitConnectedInPhase, true)

		local early = CombatActionFSM.step(third, cancelConfig, 0.3).state
		local whiffBuffered = press(early, cancelConfig, "Skill2", dirX())
		assert.equal(whiffBuffered.hitConnectedInPhase, false)
		assert.equal(whiffBuffered.buffered.inputType, "Skill2")
		local whiffPast = CombatActionFSM.step(whiffBuffered, cancelConfig, 0.1)
		assert.equal(whiffPast.state.activeMove, "Normal3")
		assert.near(whiffPast.state.phaseElapsed, 0.4, 1e-4)
		assert.equal(whiffPast.state.hitConnectedInPhase, false)

		local primed = press(early, cancelConfig, "Skill2", dirX())
		local beforeConnect = CombatActionFSM.step(primed, cancelConfig, 0.04).state
		assert.equal(beforeConnect.activeMove, "Normal3")
		assert.near(beforeConnect.phaseElapsed, 0.34, 1e-4)
		assert.equal(beforeConnect.buffered.inputType, "Skill2")
		local connectedEarly = CombatActionFSM.markHitConnected(beforeConnect)
		assert.equal(connectedEarly.buffered.inputType, "Skill2")
		local firedEarly = CombatActionFSM.step(connectedEarly, cancelConfig, 0.06)
		assert.equal(firedEarly.state.activeMove, "Skill2")
		assert.near(firedEarly.state.phaseElapsed, 0, 1e-4)
		assert.equal(firedEarly.state.hitConnectedInPhase, false)

		local nearRecovery = CombatActionFSM.step(third, cancelConfig, 0.65).state
		local recoveryBuffer = press(nearRecovery, cancelConfig, "Skill2", dirX())
		assert.equal(recoveryBuffer.activeMove, "Normal3")
		assert.equal(recoveryBuffer.buffered.inputType, "Skill2")
		local recovered = CombatActionFSM.step(recoveryBuffer, cancelConfig, 0.2)
		assert.equal(recovered.state.activeMove, "Skill2")

		local atDodge = CombatActionFSM.step(third, cancelConfig, 0.55).state
		assert.equal(atDodge.hitConnectedInPhase, false)
		local dodged = press(atDodge, cancelConfig, "Dodge", dirX())
		assert.equal(dodged.phase, "Dodging")
		assert.equal(dodged.hitConnectedInPhase, false)

		local seeded = CombatActionFSM.createInitial(dirZ(), 0)
		seeded.combatGauge = 100
		local normal1End = atHitEnd(press(seeded, cancelConfig, "NormalAttack", dirZ()), cancelConfig)
		local markedNormal1 = CombatActionFSM.markHitConnected(normal1End)
		assert.equal(markedNormal1.activeMove, "Normal1")
		assert.equal(markedNormal1.hitConnectedInPhase, true)
		assert.equal(press(markedNormal1, cancelConfig, "Skill1", dirX()).activeMove, "Normal1")
		assert.equal(press(markedNormal1, cancelConfig, "Skill2", dirX()).activeMove, "Normal1")
		assert.equal(press(markedNormal1, cancelConfig, "Special", dirX()).activeMove, "Normal1")

		local normal2 = press(
			CombatActionFSM.step(press(seeded, cancelConfig, "NormalAttack", dirZ()), cancelConfig, 0.5).state,
			cancelConfig,
			"NormalAttack",
			dirZ()
		)
		local markedNormal2 = CombatActionFSM.markHitConnected(atHitEnd(normal2, cancelConfig))
		assert.equal(markedNormal2.activeMove, "Normal2")
		assert.equal(markedNormal2.hitConnectedInPhase, true)
		assert.equal(press(markedNormal2, cancelConfig, "Skill1", dirX()).activeMove, "Normal2")
		assert.equal(press(markedNormal2, cancelConfig, "Special", dirX()).activeMove, "Normal2")

		local hammer = table.clone(cancelConfig)
		hammer.weaponType = "Hammer"
		assert.equal(hammer.moves.Charge3, nil)
		assert.truthy(CombatActionFSM.isMaxChargeSlot(hammer, "Charge2"))
		local charge2End = atHitEnd(releaseHeld(hammer, 1.35), hammer)
		assert.equal(charge2End.activeMove, "Charge2")
		assert.equal(charge2End.hitConnectedInPhase, false)
		assert.equal(press(charge2End, hammer, "Skill1", dirX()).activeMove, "Charge2")
		assert.equal(press(charge2End, hammer, "Skill2", dirX()).activeMove, "Charge2")
		assert.equal(press(charge2End, hammer, "Special", dirX()).activeMove, "Charge2")
		assert.equal(press(CombatActionFSM.markHitConnected(charge2End), hammer, "Skill1", dirX()).activeMove, "Skill1")

		local charge3Move = makeMove("Charge3", 9.5, 0, 2.05, 0, 55)
		charge3Move.cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" }
		local greatsword = table.clone(cancelConfig)
		greatsword.weaponType = "Greatsword"
		local chargeMoves = table.clone(cancelConfig.moves)
		chargeMoves.Charge3 = charge3Move
		greatsword.moves = chargeMoves
		assert.truthy(CombatActionFSM.isMaxChargeSlot(greatsword, "Charge3"))
		local charge3End = atHitEnd(releaseHeld(greatsword, 2.05), greatsword)
		assert.equal(charge3End.activeMove, "Charge3")
		assert.equal(press(charge3End, greatsword, "Skill2", dirX()).activeMove, "Charge3")
		assert.equal(press(charge3End, greatsword, "Special", dirX()).activeMove, "Charge3")
		local charge3Cancel = press(CombatActionFSM.markHitConnected(charge3End), greatsword, "Skill2", dirX())
		assert.equal(charge3Cancel.activeMove, "Skill2")
		assert.equal(charge3Cancel.hitConnectedInPhase, false)

		local skill2End = atHitEnd(beginMove(cancelConfig, "Skill2", 100), cancelConfig)
		assert.equal(skill2End.hitConnectedInPhase, false)
		local deniedSpecial = press(skill2End, cancelConfig, "Special", dirX())
		assert.equal(deniedSpecial.activeMove, "Skill2")
		assert.equal(deniedSpecial.combatGauge, 100)
		local skill2Cancel = press(CombatActionFSM.markHitConnected(skill2End), cancelConfig, "Special", dirX())
		assert.equal(skill2Cancel.activeMove, "Special")
		assert.equal(skill2Cancel.combatGauge, 0)
		assert.equal(skill2Cancel.hitConnectedInPhase, false)

		local specialEnd = atHitEnd(beginMove(cancelConfig, "Special", 100), cancelConfig)
		assert.equal(specialEnd.activeMove, "Special")
		assert.equal(specialEnd.hitConnectedInPhase, false)
		assert.equal(press(specialEnd, cancelConfig, "Skill1", dirX()).activeMove, "Special")
		assert.equal(press(specialEnd, cancelConfig, "Skill2", dirX()).activeMove, "Special")
		assert.equal(
			press(CombatActionFSM.markHitConnected(specialEnd), cancelConfig, "Skill2", dirX()).activeMove,
			"Skill2"
		)

		local gapCloser = beginMove(cancelConfig, "Skill1", 100)
		assert.equal(gapCloser.hitConnectedInPhase, false)
		local gapEarly = CombatActionFSM.step(gapCloser, cancelConfig, 0.3).state
		local gapBuffered = press(gapEarly, cancelConfig, "Skill2", dirX())
		assert.equal(gapBuffered.hitConnectedInPhase, false)
		assert.equal(gapBuffered.buffered.inputType, "Skill2")
		local gapFired = CombatActionFSM.step(gapBuffered, cancelConfig, 0.1)
		assert.equal(gapFired.state.activeMove, "Skill2")
		local gapEnd = atHitEnd(gapCloser, cancelConfig)
		assert.equal(gapEnd.hitConnectedInPhase, false)
		assert.equal(press(gapEnd, cancelConfig, "Skill2", dirX()).activeMove, "Skill2")
		local gapSpecial = press(gapEnd, cancelConfig, "Special", dirX())
		assert.equal(gapSpecial.activeMove, "Special")
		assert.equal(gapSpecial.hitConnectedInPhase, false)

		local chained = press(confirmedNormal3, cancelConfig, "Skill2", dirX())
		assert.equal(chained.activeMove, "Skill2")
		assert.equal(chained.hitConnectedInPhase, false)
		local chainedEnd = atHitEnd(chained, cancelConfig)
		assert.equal(chainedEnd.hitConnectedInPhase, false)
		assert.equal(press(chainedEnd, cancelConfig, "Special", dirX()).activeMove, "Skill2")
		assert.equal(press(chainedEnd, cancelConfig, "Special", dirX()).combatGauge, 100)
	end)

	t.test("syncs combat gauge from the server without mutating the caller", function()
		local state = CombatActionFSM.createInitial(dirZ(), 4)
		state.combatGauge = 40
		state.phase = "Attacking"
		state.activeMove = "Normal1"
		state.skill1CooldownEnd = 9
		state.chargeStep = 2
		local synced = CombatActionFSM.syncGaugeFromServer(state, config, 75)
		assert.truthy(synced ~= state)
		assert.equal(state.combatGauge, 40)
		assert.equal(synced.combatGauge, 75)
		assert.equal(synced.phase, "Attacking")
		assert.equal(synced.activeMove, "Normal1")
		assert.equal(synced.skill1CooldownEnd, 9)
		assert.equal(synced.chargeStep, 2)
		assert.near(synced.now, 4)
		assert.near(synced.facing.z, 1)

		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, -12).combatGauge, 0)
		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, 140).combatGauge, 100)
		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, 0).combatGauge, 0)
		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, 100).combatGauge, 100)

		local nan = 0 / 0
		local ignoredNan = CombatActionFSM.syncGaugeFromServer(state, config, nan)
		assert.equal(ignoredNan.combatGauge, 40)
		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, math.huge).combatGauge, 40)
		assert.equal(CombatActionFSM.syncGaugeFromServer(state, config, -math.huge).combatGauge, 40)
		assert.equal(state.combatGauge, 40)
		assert.equal(state.phase, "Attacking")
	end)

	t.test("locked skills cannot trigger or buffer, and unlocked skills scale cooldown and dash", function()
		local locked = withModifiers(config, {
			attackSpeedMult = 1,
			chargeTimeMult = 1,
			damageMult = 1,
			dodgeCooldownMult = 1,
			criRateAdd = 0,
			gaugeGainMult = 1,
			skill1Unlocked = false,
			skill2Unlocked = false,
		})
		local idle = CombatActionFSM.createInitial(dirZ(), 0)
		local denied1 = press(idle, locked, "Skill1", dirZ())
		assert.equal(denied1.phase, "Idle")
		assert.equal(denied1.activeMove, nil)
		assert.equal(denied1.buffered, nil)
		assert.equal(denied1.skill1CooldownEnd, 0)
		local denied2 = press(idle, locked, "Skill2", dirZ())
		assert.equal(denied2.phase, "Idle")
		assert.equal(denied2.skill2CooldownEnd, 0)
		assert.equal(idle.phase, "Idle")

		local cancelConfig = withMove(locked, "Normal3", {
			cancelToSlots = { "Dodge", "Skill1", "Skill2", "Special" },
		})
		local swinging = CombatActionFSM.createInitial(dirZ(), 1)
		swinging.phase = "Attacking"
		swinging.activeMove = "Normal3"
		swinging.phaseElapsed = 0.25
		swinging.hitConnectedInPhase = true
		local notBuffered = press(swinging, cancelConfig, "Skill1", dirX())
		assert.equal(notBuffered.activeMove, "Normal3")
		assert.equal(notBuffered.buffered, nil)
		swinging.phaseElapsed = 0.4
		local notCancelled = press(swinging, cancelConfig, "Skill2", dirX())
		assert.equal(notCancelled.activeMove, "Normal3")
		assert.equal(notCancelled.buffered, nil)
		assert.equal(swinging.phaseElapsed, 0.4)

		local scaled = withModifiers(config, {
			attackSpeedMult = 1,
			chargeTimeMult = 1,
			damageMult = 1,
			dodgeCooldownMult = 1,
			criRateAdd = 0,
			gaugeGainMult = 1,
			skill1Unlocked = true,
			skill2Unlocked = true,
			skill1CooldownMult = 0.7,
			skill1MoveDistMult = 1.25,
			skill2CooldownMult = 0.8,
		})
		local skill = press(idle, scaled, "Skill1", dirZ())
		assert.equal(skill.activeMove, "Skill1")
		assert.near(skill.skill1CooldownEnd, 6 * 0.7, 1e-6)
		local moved = CombatActionFSM.step(skill, scaled, 0.4)
		assert.near(moved.displacement.z, 8 * 1.25, 1e-4)
		local skill2 = press(idle, scaled, "Skill2", dirZ())
		assert.equal(skill2.activeMove, "Skill2")
		assert.near(skill2.skill2CooldownEnd, 10 * 0.8, 1e-6)
	end)

	t.test("shortens greatsword charge time and leaves dual blades unchanged", function()
		local reduced = table.clone(config)
		reduced.focusChargeReduce = 0.30
		local charging = press(CombatActionFSM.createInitial(dirZ(), 0), reduced, "ChargeStart", dirZ())
		local early = CombatActionFSM.step(charging, reduced, 1.35 * 0.70 - 0.02)
		assert.falsy(hasEvent(early.events, "ChargeFlash:2"))
		local reached = CombatActionFSM.step(charging, reduced, 1.35 * 0.70)
		assert.truthy(hasEvent(reached.events, "ChargeFlash:2"))
		local plain = CombatActionFSM.step(charging, config, 1.35 * 0.70)
		assert.falsy(hasEvent(plain.events, "ChargeFlash:2"))

		local blades = table.clone(config)
		blades.weaponType = "DualBlades"
		blades.focusChargeReduce = 0.30
		local bladeCharge = press(CombatActionFSM.createInitial(dirZ(), 0), blades, "ChargeStart", dirZ())
		assert.falsy(hasEvent(CombatActionFSM.step(bladeCharge, blades, 1.35 * 0.70).events, "ChargeFlash:2"))
		assert.truthy(hasEvent(CombatActionFSM.step(bladeCharge, blades, 1.35).events, "ChargeFlash:2"))
	end)

	t.test("scales dodge distance, keeps duration, and emits DodgeEnded", function()
		local stretched = table.clone(config)
		stretched.evadeDistanceMult = 1.45
		local dodge = press(CombatActionFSM.createInitial(dirZ(), 0), stretched, "Dodge", dirX())
		local mid = CombatActionFSM.step(dodge, stretched, 0.2)
		assert.equal(mid.state.phase, "Dodging")
		assert.falsy(hasEvent(mid.events, "DodgeEnded"))
		local finished = CombatActionFSM.step(dodge, stretched, 0.45)
		assert.equal(finished.state.phase, "Idle")
		assert.near(finished.displacement.x, 11 * 1.45, 1e-4)
		assert.truthy(hasEvent(finished.events, "DodgeEnded"))
		assert.equal(stretched.dodgeDurationSec, 0.45)
	end)

	t.test("allows a free special at zero gauge without spending it", function()
		local freeConfig = table.clone(config)
		freeConfig.freeSpecial = true
		local idle = CombatActionFSM.createInitial(dirZ(), 0)
		assert.equal(press(idle, config, "Special", dirZ()).phase, "Idle")
		local started = press(idle, freeConfig, "Special", dirZ())
		assert.equal(started.activeMove, "Special")
		assert.equal(started.combatGauge, 0)

		local cancelConfig = withMove(freeConfig, "Normal3", { cancelToSlots = { "Special" } })
		cancelConfig.freeSpecial = true
		local swinging = CombatActionFSM.createInitial(dirZ(), 1)
		swinging.phase = "Attacking"
		swinging.activeMove = "Normal3"
		swinging.phaseElapsed = 0.4
		swinging.hitConnectedInPhase = true
		swinging.combatGauge = 0
		local cancelled = press(swinging, cancelConfig, "Special", dirX())
		assert.equal(cancelled.activeMove, "Special")
		assert.equal(cancelled.combatGauge, 0)
		assert.equal(press(swinging, config, "Special", dirX()).activeMove, "Normal3")
	end)
end
