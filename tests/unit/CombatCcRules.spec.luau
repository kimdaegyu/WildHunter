--!strict

local CombatCcRules = require("../../src/ReplicatedStorage/Shared/Rules/CombatCcRules")

local DIR = { x = 1, z = 0 }

local function hasEvent(events: { string }, name: string): boolean
	for _, eventName in events do
		if eventName == name then
			return true
		end
	end
	return false
end

local function impact(impactType: any, extra: { [string]: any }?): any
	local input: { [string]: any } = {
		impactType = impactType,
		rawDamage = 100,
		impactDir = DIR,
	}
	if extra ~= nil then
		for key, value in extra do
			input[key] = value
		end
	end
	return input
end

return function(t: any)
	local assert = t.assert

	t.test("createNone is idle, can act, and has no clip", function()
		local state = CombatCcRules.createNone()
		assert.equal(state.phase, "None")
		assert.truthy(state.canAct)
		assert.falsy(state.hasIFrame)
		assert.equal(state.animClipName, "")
	end)

	t.test("every impact type enters its CC phase with the mapped clip and full damage", function()
		local cases = {
			{ "Flinch", "Flinch", "Player_Common_Hit", CombatCcRules.FLINCH_SEC },
			{ "Knockback", "Knockback", "Player_Common_Hit", CombatCcRules.KNOCKBACK_SEC },
			{ "RoarStun", "RoarStun", "Player_Common_Hit", CombatCcRules.ROAR_STUN_SEC },
			{ "Launch", "Launched", "Player_Common_Launch", CombatCcRules.LAUNCH_AIR_SEC },
			{ "Knockdown", "KnockedDown", "Player_Common_Knockdown", CombatCcRules.DEFAULT_DOWN_SEC },
		}
		for _, case in cases do
			local base = CombatCcRules.createNone()
			local result = CombatCcRules.applyImpact(base, impact(case[1], { knockbackDist = 10, launchHeight = 6 }))
			assert.equal(result.state.phase, case[2], case[1])
			assert.equal(result.state.animClipName, case[3], case[1])
			assert.near(result.state.durationSec, case[4], 1e-9, case[1])
			assert.equal(result.appliedDamage, 100)
			assert.truthy(result.interruptedAction)
			assert.falsy(result.evaded)
			assert.falsy(result.resistedBySuperArmor)
			assert.falsy(result.state.canAct)
			assert.truthy(hasEvent(result.events, "CcEntered:" .. case[2]))
			assert.equal(base.phase, "None", "input state is never mutated")
		end
	end)

	t.test("dodge i-frames evade without changing state", function()
		local base = CombatCcRules.createNone()
		local result = CombatCcRules.applyImpact(base, impact("Launch", { targetHasIFrame = true }))
		assert.truthy(result.evaded)
		assert.equal(result.appliedDamage, 0)
		assert.equal(result.state.phase, "None")
		assert.falsy(result.interruptedAction)
		assert.truthy(hasEvent(result.events, "CcEvaded"))
	end)

	t.test("super-armor tanks CC with reduced damage and clamps the multiplier", function()
		local base = CombatCcRules.createNone()
		local half = CombatCcRules.applyImpact(
			base,
			impact("Launch", { targetHasSuperArmor = true, targetSuperArmorDmgMult = 0.5 })
		)
		assert.truthy(half.resistedBySuperArmor)
		assert.equal(half.appliedDamage, 50)
		assert.equal(half.state.phase, "None")
		assert.falsy(half.interruptedAction)
		assert.truthy(hasEvent(half.events, "SuperArmorTanked"))

		local over = CombatCcRules.applyImpact(
			base,
			impact("Flinch", { targetHasSuperArmor = true, targetSuperArmorDmgMult = 4 })
		)
		assert.equal(over.appliedDamage, 100)
		local negative = CombatCcRules.applyImpact(
			base,
			impact("Flinch", { targetHasSuperArmor = true, targetSuperArmorDmgMult = -3 })
		)
		assert.equal(negative.appliedDamage, 0)
		local nan = CombatCcRules.applyImpact(
			base,
			impact("Flinch", { targetHasSuperArmor = true, targetSuperArmorDmgMult = 0 / 0 })
		)
		assert.equal(nan.appliedDamage, 100)

		-- i-frames outrank super-armor
		local both = CombatCcRules.applyImpact(
			base,
			impact("Launch", { targetHasIFrame = true, targetHasSuperArmor = true, targetSuperArmorDmgMult = 0.5 })
		)
		assert.truthy(both.evaded)
		assert.falsy(both.resistedBySuperArmor)
	end)

	t.test("Flinch, RoarStun and Knockback end at None", function()
		local flinch = CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Flinch")).state
		local held = CombatCcRules.step(flinch, CombatCcRules.FLINCH_SEC - 0.01)
		assert.equal(held.state.phase, "Flinch")
		assert.falsy(held.canAct)
		assert.equal(held.displacementX, 0)
		local done = CombatCcRules.step(flinch, CombatCcRules.FLINCH_SEC)
		assert.equal(done.state.phase, "None")
		assert.truthy(done.canAct)
		assert.truthy(hasEvent(done.events, "CcEnded"))

		local roar = CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("RoarStun")).state
		assert.equal(CombatCcRules.step(roar, CombatCcRules.ROAR_STUN_SEC - 0.01).state.phase, "RoarStun")
		assert.equal(CombatCcRules.step(roar, CombatCcRules.ROAR_STUN_SEC).state.phase, "None")

		local knock =
			CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Knockback", { knockbackDist = 10 })).state
		local half = CombatCcRules.step(knock, CombatCcRules.KNOCKBACK_SEC / 2)
		assert.near(half.displacementX, 5, 1e-6)
		assert.near(half.displacementZ, 0, 1e-6)
		assert.equal(half.heightY, 0)
		local rest = CombatCcRules.step(half.state, CombatCcRules.KNOCKBACK_SEC)
		assert.near(rest.displacementX, 5, 1e-6)
		assert.near(rest.state.movedDist, 10, 1e-6)
		assert.equal(rest.state.phase, "None")
	end)

	t.test("Launch -> Knockdown -> Getup -> None full timeline with parabolic arc", function()
		local launched = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact("Launch", { knockbackDist = 22, launchHeight = 10, downDurationSec = 1.4 })
		).state
		assert.equal(launched.phase, "Launched")

		local peak = CombatCcRules.step(launched, CombatCcRules.LAUNCH_AIR_SEC / 2)
		assert.near(peak.heightY, 10, 1e-6)
		assert.near(peak.displacementX, 11, 1e-6)
		assert.equal(peak.state.phase, "Launched")
		assert.falsy(peak.hasIFrame)

		local landed = CombatCcRules.step(peak.state, CombatCcRules.LAUNCH_AIR_SEC / 2)
		assert.near(landed.displacementX, 11, 1e-6)
		assert.near(landed.state.movedDist, 22, 1e-6)
		assert.equal(landed.heightY, 0)
		assert.equal(landed.state.phase, "KnockedDown")
		assert.equal(landed.state.animClipName, "Player_Common_Knockdown")
		assert.truthy(hasEvent(landed.events, "Landed"))

		local almost = CombatCcRules.step(landed.state, 1.39)
		assert.equal(almost.state.phase, "KnockedDown")
		assert.falsy(almost.canAct)
		local getup = CombatCcRules.step(landed.state, 1.4)
		assert.equal(getup.state.phase, "Getup")
		assert.truthy(getup.hasIFrame)
		assert.equal(getup.state.animClipName, "Player_Common_Getup")
		assert.truthy(hasEvent(getup.events, "GetupStarted"))

		local iframeEnd = CombatCcRules.step(getup.state, CombatCcRules.GETUP_IFRAME_END_SEC)
		assert.equal(iframeEnd.state.phase, "Getup")
		assert.falsy(iframeEnd.hasIFrame)
		assert.falsy(iframeEnd.canAct)
		assert.truthy(hasEvent(iframeEnd.events, "GetupIFrameEnd"))

		local recovered = CombatCcRules.step(iframeEnd.state, CombatCcRules.GETUP_SEC)
		assert.equal(recovered.state.phase, "None")
		assert.truthy(recovered.canAct)
		assert.falsy(recovered.hasIFrame)
		assert.truthy(hasEvent(recovered.events, "CcEnded"))

		-- One big dt crosses every phase in a single bounded loop.
		local all = CombatCcRules.step(launched, 10)
		assert.equal(all.state.phase, "None")
		assert.truthy(all.canAct)
		assert.near(all.state.movedDist, 22, 1e-6)
		assert.truthy(hasEvent(all.events, "Landed"))
		assert.truthy(hasEvent(all.events, "GetupStarted"))
		assert.truthy(hasEvent(all.events, "GetupIFrameEnd"))
		assert.truthy(hasEvent(all.events, "CcEnded"))
		assert.equal(launched.phase, "Launched", "input state is never mutated")
	end)

	t.test("Launch with no down time goes straight to Getup; Knockdown is stationary", function()
		local launched = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact("Launch", { knockbackDist = 8, launchHeight = 4, downDurationSec = 0 })
		).state
		local result = CombatCcRules.step(launched, CombatCcRules.LAUNCH_AIR_SEC)
		assert.equal(result.state.phase, "Getup")
		assert.truthy(result.hasIFrame)
		assert.truthy(hasEvent(result.events, "GetupStarted"))

		local down = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact("Knockdown", { knockbackDist = 16, downDurationSec = 1.2 })
		).state
		local stepped = CombatCcRules.step(down, 0.6)
		assert.equal(stepped.displacementX, 0)
		assert.equal(stepped.heightY, 0)
		assert.equal(stepped.state.phase, "KnockedDown")
	end)

	t.test("Getup i-frames evade a second launch until they expire", function()
		local launched = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact("Launch", { launchHeight = 10, downDurationSec = 0 })
		).state
		local getup = CombatCcRules.step(launched, CombatCcRules.LAUNCH_AIR_SEC + 0.2).state
		assert.equal(getup.phase, "Getup")
		assert.truthy(getup.hasIFrame)

		local second = CombatCcRules.applyImpact(getup, impact("Launch", { launchHeight = 10 }))
		assert.truthy(second.evaded)
		assert.equal(second.appliedDamage, 0)
		assert.equal(second.state.phase, "Getup")

		local expired = CombatCcRules.step(getup, 0.3).state
		assert.equal(expired.phase, "Getup")
		assert.falsy(expired.hasIFrame)
		local third = CombatCcRules.applyImpact(expired, impact("Launch", { launchHeight = 10 }))
		assert.falsy(third.evaded)
		assert.equal(third.state.phase, "Launched")
	end)

	t.test("invalid, NaN, negative and infinite inputs are sanitized", function()
		local nan = 0 / 0
		local result = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact(
				"Knockback",
				{ rawDamage = nan, knockbackDist = -5, launchHeight = nan, impactDir = { x = nan, z = 0 } }
			)
		)
		assert.equal(result.appliedDamage, 0)
		assert.equal(result.state.knockbackDist, 0)
		assert.equal(result.state.launchHeight, 0)
		assert.equal(result.state.impactDir.x, 0)
		assert.equal(result.state.impactDir.z, 1)

		local negative = CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Flinch", { rawDamage = -50 }))
		assert.equal(negative.appliedDamage, 0)
		local infinite =
			CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Flinch", { rawDamage = math.huge }))
		assert.equal(infinite.appliedDamage, 0)
		local zeroDir =
			CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Knockback", { impactDir = { x = 0, z = 0 } }))
		assert.equal(zeroDir.state.impactDir.z, 1)
		local unnormalized = CombatCcRules.applyImpact(
			CombatCcRules.createNone(),
			impact("Knockback", { impactDir = { x = 3, z = 4 }, knockbackDist = 10 })
		).state
		assert.near(unnormalized.impactDir.x, 0.6, 1e-9)
		assert.near(unnormalized.impactDir.z, 0.8, 1e-9)

		local badDown =
			CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Knockdown", { downDurationSec = nan }))
		assert.equal(badDown.state.durationSec, CombatCcRules.DEFAULT_DOWN_SEC)

		local state = CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Flinch")).state
		for _, badDt in { nan, -1, math.huge } do
			local stepped = CombatCcRules.step(state, badDt)
			assert.equal(stepped.state.phase, "Flinch")
			assert.equal(stepped.state.elapsedSec, 0)
			assert.equal(stepped.displacementX, 0)
		end
		local idle = CombatCcRules.step(CombatCcRules.createNone(), 5)
		assert.equal(idle.state.phase, "None")
		assert.truthy(idle.canAct)
		assert.equal(#idle.events, 0)
	end)

	t.test("resolveClash: Tackle super-armor lands the hit and tanks the boss launch", function()
		local clash = CombatCcRules.resolveClash(CombatCcRules.createNone(), {
			playerDamage = 400,
			playerStunDamage = 42,
			playerHasIFrame = false,
			playerHasSuperArmor = true,
			playerSuperArmorDmgMult = 0.5,
			bossRawDamage = 123.5,
			bossImpactType = "Launch",
			bossKnockbackDist = 22,
			bossLaunchHeight = 10,
			bossDownDurationSec = 1.4,
			bossImpactDir = DIR,
		})
		assert.truthy(clash.clashedWithSuperArmor)
		assert.truthy(clash.playerHitLanded)
		assert.equal(clash.playerDamageDealt, 400)
		assert.equal(clash.playerStunDealt, 42)
		assert.equal(clash.playerOutcome.appliedDamage, 61.75)
		assert.equal(clash.playerOutcome.state.phase, "None")
	end)

	t.test("resolveClash: unprotected player is launched and the swing is interrupted", function()
		local clash = CombatCcRules.resolveClash(CombatCcRules.createNone(), {
			playerDamage = 400,
			playerStunDamage = 42,
			playerHasIFrame = false,
			playerHasSuperArmor = false,
			bossRawDamage = 100,
			bossImpactType = "Launch",
			bossKnockbackDist = 22,
			bossLaunchHeight = 10,
		})
		assert.falsy(clash.playerHitLanded)
		assert.falsy(clash.clashedWithSuperArmor)
		assert.equal(clash.playerDamageDealt, 0)
		assert.equal(clash.playerStunDealt, 0)
		assert.equal(clash.playerOutcome.appliedDamage, 100)
		assert.equal(clash.playerOutcome.state.phase, "Launched")
	end)

	t.test("resolveClash: dodge i-frames evade the boss and still land the player hit", function()
		local clash = CombatCcRules.resolveClash(CombatCcRules.createNone(), {
			playerDamage = 250,
			playerStunDamage = 10,
			playerHasIFrame = true,
			playerHasSuperArmor = false,
			bossRawDamage = 100,
			bossImpactType = "Knockdown",
		})
		assert.truthy(clash.playerOutcome.evaded)
		assert.truthy(clash.playerHitLanded)
		assert.equal(clash.playerDamageDealt, 250)
		assert.equal(clash.playerOutcome.appliedDamage, 0)
		assert.falsy(clash.clashedWithSuperArmor)
	end)

	t.test("resolveClash: Getup i-frames count as evasion", function()
		local getup = CombatCcRules.step(
			CombatCcRules.applyImpact(CombatCcRules.createNone(), impact("Launch", { downDurationSec = 0 })).state,
			CombatCcRules.LAUNCH_AIR_SEC
		).state
		local clash = CombatCcRules.resolveClash(getup, {
			playerDamage = 100,
			playerStunDamage = 5,
			playerHasIFrame = false,
			playerHasSuperArmor = false,
			bossRawDamage = 80,
			bossImpactType = "Launch",
		})
		assert.truthy(clash.playerOutcome.evaded)
		assert.equal(clash.playerOutcome.state.phase, "Getup")
	end)

	t.test("damageOnly ticks deal HP damage without interrupting, knocking back, or mutating CC state", function()
		local base = CombatCcRules.createNone()
		local tick = CombatCcRules.applyImpact(
			base,
			impact("Knockback", { rawDamage = 45, knockbackDist = 12, damageOnly = true })
		)
		assert.equal(tick.appliedDamage, 45)
		assert.falsy(tick.evaded)
		assert.falsy(tick.resistedBySuperArmor)
		assert.falsy(tick.interruptedAction)
		assert.equal(tick.state.phase, "None")
		assert.truthy(tick.state.canAct)
		assert.equal(tick.state.animClipName, "")
		assert.truthy(hasEvent(tick.events, "DamageOnlyTick"))

		-- Respects dodge i-frames.
		local evaded = CombatCcRules.applyImpact(
			base,
			impact("Flinch", { rawDamage = 45, targetHasIFrame = true, damageOnly = true })
		)
		assert.truthy(evaded.evaded)
		assert.equal(evaded.appliedDamage, 0)
		assert.falsy(evaded.interruptedAction)

		-- Respects Super-Armor damage reduction without interrupting.
		local armored = CombatCcRules.applyImpact(
			base,
			impact("Flinch", {
				rawDamage = 60,
				targetHasSuperArmor = true,
				targetSuperArmorDmgMult = 0.5,
				damageOnly = true,
			})
		)
		assert.truthy(armored.resistedBySuperArmor)
		assert.equal(armored.appliedDamage, 30)
		assert.falsy(armored.interruptedAction)
		assert.equal(armored.state.phase, "None")

		-- Preserves active KnockedDown state and timers untouched.
		local down = CombatCcRules.applyImpact(base, impact("Knockdown", { downDurationSec = 1.2 })).state
		local midDown = CombatCcRules.step(down, 0.5).state
		local downTick = CombatCcRules.applyImpact(midDown, impact("Flinch", { rawDamage = 25, damageOnly = true }))
		assert.equal(downTick.appliedDamage, 25)
		assert.falsy(downTick.interruptedAction)
		assert.equal(downTick.state.phase, "KnockedDown")
		assert.near(downTick.state.elapsedSec, 0.5, 1e-9)

		-- Getup i-frames evade damageOnly ticks.
		local getup = CombatCcRules.step(down, 1.2).state
		assert.equal(getup.phase, "Getup")
		local getupTick = CombatCcRules.applyImpact(getup, impact("Flinch", { rawDamage = 25, damageOnly = true }))
		assert.truthy(getupTick.evaded)
		assert.equal(getupTick.appliedDamage, 0)
		assert.equal(getupTick.state.phase, "Getup")
	end)
end
