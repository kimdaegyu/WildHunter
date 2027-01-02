--!strict

local CombatFeelRules = require("../../src/ReplicatedStorage/Shared/Rules/CombatFeelRules")

local EVENTS = {
	"NormalHit",
	"CritHit",
	"BossPartBreak",
	"BossStun",
	"BossKnockdown",
	"PlayerDamaged",
	"PvpEvade",
}

local HITSTOP = {
	NormalHit = { durationSec = 0.02, timeScale = 0.25 },
	CritHit = { durationSec = 0.045, timeScale = 0.15 },
	BossPartBreak = { durationSec = 0.075, timeScale = 0.08 },
	BossStun = { durationSec = 0.065, timeScale = 0.1 },
	BossKnockdown = { durationSec = 0.06, timeScale = 0.12 },
	PlayerDamaged = { durationSec = 0, timeScale = 1 },
	PvpEvade = { durationSec = 0, timeScale = 1 },
}

local SHAKE = {
	NormalHit = { amplitudeStuds = 0.14, durationSec = 0.1, frequencyHz = 26 },
	CritHit = { amplitudeStuds = 0.34, durationSec = 0.16, frequencyHz = 28 },
	BossPartBreak = { amplitudeStuds = 0.72, durationSec = 0.28, frequencyHz = 22 },
	BossStun = { amplitudeStuds = 0.56, durationSec = 0.24, frequencyHz = 22 },
	BossKnockdown = { amplitudeStuds = 0.62, durationSec = 0.26, frequencyHz = 20 },
	PlayerDamaged = { amplitudeStuds = 0.42, durationSec = 0.18, frequencyHz = 24 },
	PvpEvade = { amplitudeStuds = 0.1, durationSec = 0.08, frequencyHz = 30 },
}

local CUES = {
	"HitLight",
	"HitHeavy",
	"HitCrit",
	"DummyHit",
	"Dodge",
	"Evade",
	"BossTelegraph",
	"BossPartBreak",
	"BossStun",
	"BossSwing",
	"BossSlam",
	"BossRoar",
	"Footstep",
	"CageOpen",
	"UiClick",
	"SwingLight",
	"SwingHeavy",
	"ChargeTick",
}

local HIT_CUES = { "HitLight", "HitHeavy", "HitCrit" }

return function(t: any)
	local assert = t.assert

	t.test("hitstop profiles stay short and shrink under Reduced-VFX", function()
		assert.equal(CombatFeelRules.MAX_HITSTOP_SEC, 0.085)
		for _, event in EVENTS do
			local expected = HITSTOP[event]
			local full = CombatFeelRules.getHitstop(event, false)
			local omitted = CombatFeelRules.getHitstop(event)
			assert.equal(full.durationSec, expected.durationSec)
			assert.equal(full.timeScale, expected.timeScale)
			assert.equal(omitted.durationSec, expected.durationSec)
			assert.truthy(full.durationSec <= CombatFeelRules.MAX_HITSTOP_SEC)
			assert.truthy(full ~= omitted)

			local reduced = CombatFeelRules.getHitstop(event, true)
			assert.near(reduced.durationSec, expected.durationSec * 0.5, 1e-9)
			assert.equal(reduced.timeScale, expected.timeScale)
			assert.truthy(reduced.durationSec <= CombatFeelRules.MAX_HITSTOP_SEC)
		end
	end)

	t.test("shake profiles follow the event and respect camera and Reduced-VFX flags", function()
		assert.equal(CombatFeelRules.MAX_SHAKE_AMPLITUDE, 1.25)
		for _, event in EVENTS do
			local expected = SHAKE[event]
			local full = CombatFeelRules.getShakeImpulse(event, true, false)
			local omitted = CombatFeelRules.getShakeImpulse(event)
			assert.equal(full.amplitudeStuds, expected.amplitudeStuds)
			assert.equal(full.durationSec, expected.durationSec)
			assert.equal(full.frequencyHz, expected.frequencyHz)
			assert.deepEqual(omitted, full)
			assert.truthy(full.amplitudeStuds <= CombatFeelRules.MAX_SHAKE_AMPLITUDE)

			local reduced = CombatFeelRules.getShakeImpulse(event, true, true)
			assert.near(reduced.amplitudeStuds, expected.amplitudeStuds * 0.4, 1e-9)
			assert.equal(reduced.durationSec, expected.durationSec)
			assert.equal(reduced.frequencyHz, expected.frequencyHz)

			local off = CombatFeelRules.getShakeImpulse(event, false, true)
			assert.equal(off.amplitudeStuds, 0)
			assert.equal(off.durationSec, 0)
			assert.equal(off.frequencyHz, 0)
		end
	end)

	t.test("mergeShake keeps the stronger peak and caps amplitude", function()
		local current = {
			amplitudeStuds = 0.8,
			durationSec = 1,
			frequencyHz = 10,
			elapsedSec = 0.25,
		}
		local weak = CombatFeelRules.mergeShake(current, {
			amplitudeStuds = 0.3,
			durationSec = 0.2,
			frequencyHz = 30,
		})
		assert.truthy(weak ~= nil)
		assert.near(weak.amplitudeStuds, 0.6, 1e-9)
		assert.near(weak.durationSec, 0.75, 1e-9)
		assert.equal(weak.frequencyHz, 30)
		assert.equal(weak.elapsedSec, 0)
		assert.equal(current.elapsedSec, 0.25)
		assert.equal(current.amplitudeStuds, 0.8)

		local huge = {
			amplitudeStuds = 1.2,
			durationSec = 1,
			frequencyHz = 20,
			elapsedSec = 0,
		}
		local capped = CombatFeelRules.mergeShake(huge, {
			amplitudeStuds = 2,
			durationSec = 0.4,
			frequencyHz = 18,
		})
		assert.truthy(capped ~= nil)
		assert.near(capped.amplitudeStuds, CombatFeelRules.MAX_SHAKE_AMPLITUDE, 1e-9)
		assert.near(capped.durationSec, 1, 1e-9)
		assert.equal(capped.frequencyHz, 18)
		assert.equal(capped.elapsedSec, 0)
		assert.equal(huge.amplitudeStuds, 1.2)

		local idle = CombatFeelRules.mergeShake(current, {
			amplitudeStuds = 0,
			durationSec = 1,
			frequencyHz = 5,
		})
		assert.truthy(idle ~= current)
		assert.deepEqual(idle, current)
		assert.equal(
			CombatFeelRules.mergeShake(nil, {
				amplitudeStuds = -1,
				durationSec = 0.2,
				frequencyHz = 4,
			}),
			nil
		)
		assert.deepEqual(
			CombatFeelRules.mergeShake(current, {
				amplitudeStuds = 0 / 0,
				durationSec = 0.4,
				frequencyHz = 8,
			}),
			current
		)
		assert.deepEqual(
			CombatFeelRules.mergeShake(current, {
				amplitudeStuds = 0.4,
				durationSec = math.huge,
				frequencyHz = 8,
			}),
			current
		)
	end)

	t.test("stepShake damps displacement and ends at the duration", function()
		local shake = {
			amplitudeStuds = 0.5,
			durationSec = 0.2,
			frequencyHz = 10,
			elapsedSec = 0,
		}
		local stepped, offset = CombatFeelRules.stepShake(shake, 0.05)
		assert.truthy(stepped ~= nil)
		assert.truthy(stepped ~= shake)
		assert.near(stepped.elapsedSec, 0.05, 1e-9)
		assert.equal(stepped.amplitudeStuds, 0.5)
		assert.equal(stepped.frequencyHz, 10)
		assert.equal(shake.elapsedSec, 0)
		local progress = 0.05 / 0.2
		local expected = 0.5 * ((1 - progress) ^ 2) * math.sin(0.05 * 10 * 2 * math.pi)
		assert.near(offset, expected, 1e-9)

		local held, heldOffset = CombatFeelRules.stepShake(shake, 0 / 0)
		assert.truthy(held ~= nil)
		assert.equal(held.elapsedSec, 0)
		assert.equal(heldOffset, 0)

		local done, doneOffset = CombatFeelRules.stepShake(stepped, 0.2)
		assert.equal(done, nil)
		assert.equal(doneOffset, 0)
		assert.near(stepped.elapsedSec, 0.05, 1e-9)

		local none, noneOffset = CombatFeelRules.stepShake(nil, 0.1)
		assert.equal(none, nil)
		assert.equal(noneOffset, 0)
	end)

	t.test("SFX policies use unique rows, tiered priority, and AoE hit cooldowns", function()
		assert.equal(CombatFeelRules.MAX_ACTIVE_VOICES, 14)
		assert.equal(CombatFeelRules.MAX_PER_ROW_VOICES, 3)
		local seen = {}
		local byCue = {}
		for _, cueId in CUES do
			local first = CombatFeelRules.getSfxPolicy(cueId)
			local second = CombatFeelRules.getSfxPolicy(cueId)
			assert.truthy(first ~= nil)
			assert.truthy(second ~= nil)
			assert.truthy(first ~= second)
			assert.deepEqual(first, second)
			assert.equal(first.cueId, cueId)
			assert.truthy(first.rowId >= 1)
			assert.equal(seen[first.rowId], nil)
			seen[first.rowId] = true
			assert.truthy(first.priority >= 1 and first.priority <= 100)
			assert.truthy(first.volumeScale >= 0 and first.volumeScale <= 1)
			assert.truthy(first.cooldownSec >= 0)
			byCue[cueId] = first
		end
		for rowId = 1, 10 do
			assert.equal(seen[rowId], true)
		end
		assert.equal(seen[27], true)
		assert.equal(seen[28], true)
		assert.equal(seen[29], true)
		assert.equal(seen[30], true)
		assert.equal(seen[31], true)
		assert.equal(seen[32], true)
		assert.equal(seen[33], true)
		assert.equal(seen[34], true)
		assert.deepEqual(byCue.SwingLight, {
			cueId = "SwingLight",
			rowId = 27,
			priority = 26,
			cooldownSec = 0.08,
			volumeScale = 0.72,
		})
		assert.deepEqual(byCue.SwingHeavy, {
			cueId = "SwingHeavy",
			rowId = 28,
			priority = 36,
			cooldownSec = 0.10,
			volumeScale = 0.85,
		})
		assert.deepEqual(byCue.ChargeTick, {
			cueId = "ChargeTick",
			rowId = 29,
			priority = 52,
			cooldownSec = 0.08,
			volumeScale = 0.78,
		})
		assert.deepEqual(byCue.BossSwing, {
			cueId = "BossSwing",
			rowId = 30,
			priority = 64,
			cooldownSec = 0.12,
			volumeScale = 0.85,
		})
		assert.deepEqual(byCue.BossSlam, {
			cueId = "BossSlam",
			rowId = 31,
			priority = 78,
			cooldownSec = 0.15,
			volumeScale = 0.95,
		})
		assert.deepEqual(byCue.BossRoar, {
			cueId = "BossRoar",
			rowId = 32,
			priority = 82,
			cooldownSec = 0.35,
			volumeScale = 0.90,
		})
		assert.deepEqual(byCue.Footstep, {
			cueId = "Footstep",
			rowId = 33,
			priority = 12,
			cooldownSec = 0.14,
			volumeScale = 0.32,
		})
		assert.deepEqual(byCue.DummyHit, {
			cueId = "DummyHit",
			rowId = 34,
			priority = 30,
			cooldownSec = 0.06,
			volumeScale = 0.72,
		})
		for _, cueId in HIT_CUES do
			assert.truthy(byCue[cueId].cooldownSec >= 0.04, cueId)
		end
		assert.truthy(byCue.BossPartBreak.priority > byCue.HitCrit.priority)
		assert.truthy(byCue.BossStun.priority > byCue.Evade.priority)
		assert.truthy(byCue.BossTelegraph.priority > byCue.HitCrit.priority)
		assert.truthy(byCue.HitCrit.priority > byCue.HitHeavy.priority)
		assert.truthy(byCue.Evade.priority > byCue.CageOpen.priority)
		assert.truthy(byCue.HitHeavy.priority > byCue.HitLight.priority)
		assert.truthy(byCue.CageOpen.priority > byCue.Dodge.priority)
		assert.truthy(byCue.HitLight.priority > byCue.UiClick.priority)
		assert.equal(CombatFeelRules.getSfxPolicy("NotACue" :: any), nil)
		assert.equal(CombatFeelRules.getSfxPolicy("DummyHit").cueId, "DummyHit")
	end)

	t.test("dummy hits always use DummyHit and other targets keep the existing impact split", function()
		local dummyCases = {
			{ nil, false, nil, false },
			{ "Normal1", false, "Normal", false },
			{ "Normal3", false, "Normal", false },
			{ "Charge1", false, "Normal", false },
			{ "Charge2", false, "Armored", false },
			{ "Charge3", true, "Weak", true },
			{ "Special", true, "Weak", true },
			{ "Skill1", false, "Armored", true },
		}
		for _, case in dummyCases do
			assert.equal(
				CombatFeelRules.resolveHitImpactCue(
					"Dummy",
					case[2] :: boolean,
					case[1] :: string?,
					case[3] :: string?,
					case[4] :: boolean?
				),
				"DummyHit"
			)
		end
		assert.equal(CombatFeelRules.resolveHitImpactCue("Dummy", true, "Charge3", "Weak", true), "DummyHit")

		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, true, "Normal1", "Normal", false), "HitCrit")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Boss", true, "Charge3", "Weak", true), "HitCrit")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Mob", true, nil, "Armored", false), "HitCrit")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, "Normal1", "Armored", false), "HitLight")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Boss", false, "Charge3", "Armored", false), "HitLight")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, "Special", "Armored", nil), "HitLight")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, "Normal1", "Weak", false), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Mob", false, "Charge1", "Normal", false), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Boss", false, "Charge2", "Normal", false), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, "Charge3", "Normal", false), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Mob", false, "Special", "Normal", false), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, "Normal2", "Armored", true), "HitHeavy")
		assert.equal(CombatFeelRules.resolveHitImpactCue("Boss", false, "Normal1", "Normal", false), "HitLight")
		assert.equal(CombatFeelRules.resolveHitImpactCue(nil, false, nil, nil, nil), "HitLight")
	end)

	t.test("hit-zone hitstop differentiates Weak, Normal, Armored, and broken Armored", function()
		local weak = CombatFeelRules.getHitstopForHitZone(0.09, "Weak", false, false, false)
		local normal = CombatFeelRules.getHitstopForHitZone(0.09, "Normal", false, false, false)
		local armored = CombatFeelRules.getHitstopForHitZone(0.09, "Armored", false, false, false)
		local brokenBack = CombatFeelRules.getHitstopForHitZone(0.09, "Armored", true, false, false)
		local weakCrit = CombatFeelRules.getHitstopForHitZone(0.11, "Weak", false, true, false)

		assert.truthy(weak.durationSec > normal.durationSec)
		assert.truthy(normal.durationSec > armored.durationSec)
		assert.near(weak.timeScale, 0.03, 1e-6)
		assert.near(normal.timeScale, 0.08, 1e-6)
		assert.near(armored.timeScale, 0.25, 1e-6)
		-- Broken Armored softens into a Weak hitstop.
		assert.near(brokenBack.durationSec, weak.durationSec, 1e-6)
		assert.near(brokenBack.timeScale, weak.timeScale, 1e-6)
		-- Clamped at MAX_ZONE_HITSTOP_SEC.
		assert.near(weakCrit.durationSec, CombatFeelRules.MAX_ZONE_HITSTOP_SEC, 1e-6)

		local reduced = CombatFeelRules.getHitstopForHitZone(0.09, "Weak", false, false, true)
		assert.near(reduced.durationSec, weak.durationSec * 0.5, 1e-6)
		assert.equal(CombatFeelRules.getHitstopForHitZone(0, "Weak", false, false, false).durationSec, 0)
		assert.equal(CombatFeelRules.getHitstopForHitZone(0 / 0, "Weak", false, false, false).durationSec, 0)
	end)

	t.test("FOV punch peaks inward then smoothly rebounds to zero", function()
		local heavy = CombatFeelRules.getFovPunchForPreset("Heavy", true, false)
		local ultra = CombatFeelRules.getFovPunchForPreset("Ultra", true, false)
		assert.truthy(heavy.deltaDeg < 0)
		assert.truthy(ultra.deltaDeg < heavy.deltaDeg)
		assert.equal(CombatFeelRules.getFovPunchForPreset("Heavy", false, false).deltaDeg, 0)
		assert.equal(CombatFeelRules.getFovPunchForPreset("None", true, false).deltaDeg, 0)

		local reduced = CombatFeelRules.getFovPunchForPreset("Heavy", true, true)
		assert.truthy(math.abs(reduced.deltaDeg) < math.abs(heavy.deltaDeg))

		local active = CombatFeelRules.mergeFovPunch(nil, heavy)
		assert.truthy(active ~= nil)
		local atPeak, peakDelta = CombatFeelRules.stepFovPunch(active, heavy.durationSec * 0.22)
		assert.truthy(atPeak ~= nil)
		assert.near(peakDelta, heavy.deltaDeg, 1e-4)

		local midRebound, midDelta = CombatFeelRules.stepFovPunch(atPeak, heavy.durationSec * 0.39)
		assert.truthy(midRebound ~= nil)
		assert.truthy(math.abs(midDelta) < math.abs(peakDelta) and midDelta < 0)

		local done, doneDelta = CombatFeelRules.stepFovPunch(midRebound, heavy.durationSec)
		assert.equal(done, nil)
		assert.equal(doneDelta, 0)
	end)

	t.test("boss-kill slow-mo uses finish timings and shrinks under Reduced-VFX", function()
		local full = CombatFeelRules.getBossKillSlowMo(false)
		local omitted = CombatFeelRules.getBossKillSlowMo()
		assert.equal(full.durationSec, 0.55)
		assert.equal(full.animTimeScale, 0.12)
		assert.equal(full.cameraFovDeltaDeg, -5.5)
		assert.equal(full.shakePreset, "Ultra")
		assert.deepEqual(omitted, full)
		assert.truthy(full ~= omitted)
		-- Finish duration is longer than the normal zone hitstop cap.
		assert.truthy(full.durationSec > CombatFeelRules.MAX_ZONE_HITSTOP_SEC)

		local reduced = CombatFeelRules.getBossKillSlowMo(true)
		assert.equal(reduced.durationSec, 0.25)
		assert.equal(reduced.animTimeScale, 0.25)
		assert.equal(reduced.cameraFovDeltaDeg, -2.2)
		assert.equal(reduced.shakePreset, "Medium")
		assert.truthy(reduced.durationSec > CombatFeelRules.MAX_ZONE_HITSTOP_SEC)
	end)

	t.test("corpse fade holds then linearly reaches full transparency", function()
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(0), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(2.6), 0)
		assert.near(CombatFeelRules.computeCorpseFadeTransparency(3.05), 0.5, 1e-9)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(3.5), 1)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(8), 1)

		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(-1), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(0 / 0), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(math.huge), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(-math.huge), 0)

		assert.near(CombatFeelRules.computeCorpseFadeTransparency(1.5, 1, 1, 0.2), 0.6, 1e-9)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(0.4, 1, 1, 0.2), 0.2)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(2, 1, 1, 0.2), 1)
		-- Hold wins at elapsed == hold; a zero fade then snaps to 1 on the next instant.
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(2.6, 2.6, 0, 0), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(2.61, 2.6, 0, 0), 1)
		-- Invalid hold/fade fall back to defaults; invalid base clamps to 0.
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(2.6, -1, 0 / 0, 0 / 0), 0)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(3.5, nil, nil, 1.8), 1)
		assert.equal(CombatFeelRules.computeCorpseFadeTransparency(1, nil, nil, -0.4), 0)
	end)

	t.test("charge stage feedback rises in pitch and downgrades under Reduced-VFX", function()
		local stage1 = CombatFeelRules.getChargeStageFeedback(1, false)
		assert.equal(stage1.stage, 1)
		assert.equal(stage1.pitchScale, 0.92)
		assert.equal(stage1.volumeMult, 0.65)
		assert.equal(stage1.shakePreset, "None")
		assert.equal(stage1.fovPunchPreset, "None")
		assert.equal(stage1.layerHeavyThump, false)

		local stage2 = CombatFeelRules.getChargeStageFeedback(2)
		assert.equal(stage2.stage, 2)
		assert.equal(stage2.pitchScale, 1.12)
		assert.equal(stage2.volumeMult, 0.85)
		assert.equal(stage2.shakePreset, "Light")
		assert.equal(stage2.fovPunchPreset, "None")
		assert.equal(stage2.layerHeavyThump, false)

		local stage3 = CombatFeelRules.getChargeStageFeedback(3, false)
		assert.equal(stage3.stage, 3)
		assert.equal(stage3.pitchScale, 1.35)
		assert.equal(stage3.volumeMult, 1.05)
		assert.equal(stage3.shakePreset, "Medium")
		assert.equal(stage3.fovPunchPreset, "Light")
		assert.equal(stage3.layerHeavyThump, true)

		assert.equal(CombatFeelRules.getChargeStageFeedback(0).stage, 1)
		assert.equal(CombatFeelRules.getChargeStageFeedback(-2).stage, 1)
		assert.equal(CombatFeelRules.getChargeStageFeedback(8).stage, 3)
		assert.equal(CombatFeelRules.getChargeStageFeedback(0 / 0).stage, 1)
		assert.equal(CombatFeelRules.getChargeStageFeedback(math.huge).stage, 1)
		assert.equal(CombatFeelRules.getChargeStageFeedback(-math.huge).stage, 1)

		local reduced2 = CombatFeelRules.getChargeStageFeedback(2, true)
		assert.equal(reduced2.shakePreset, "None")
		assert.equal(reduced2.fovPunchPreset, "None")
		assert.equal(reduced2.pitchScale, 1.12)
		local reduced3 = CombatFeelRules.getChargeStageFeedback(3, true)
		assert.equal(reduced3.shakePreset, "Light")
		assert.equal(reduced3.fovPunchPreset, "None")
		assert.equal(reduced3.layerHeavyThump, true)
	end)

	t.test("swing audio pitches whooshes by weapon and move weight", function()
		assert.equal(CombatFeelRules.getSwingAudioSpec("Greatsword", "Dodge"), nil)
		assert.equal(CombatFeelRules.getSwingAudioSpec("Greatsword", ""), nil)
		assert.equal(CombatFeelRules.getSwingAudioSpec("Greatsword", nil), nil)
		assert.equal(CombatFeelRules.getSwingAudioSpec(nil, "Unknown"), nil)

		local gs = CombatFeelRules.getSwingAudioSpec("Greatsword", "Normal1")
		assert.truthy(gs ~= nil)
		assert.equal(gs.cueId, "SwingHeavy")
		assert.near(gs.playbackSpeed, 0.72, 1e-9)
		assert.equal(gs.volumeMult, 0.65)
		local gs2 = CombatFeelRules.getSwingAudioSpec("Greatsword", "Normal2")
		assert.truthy(gs2 ~= nil)
		assert.equal(gs2.cueId, "SwingHeavy")
		assert.near(gs2.playbackSpeed, 0.72, 1e-9)

		local hammer = CombatFeelRules.getSwingAudioSpec("Hammer", "Normal3")
		assert.truthy(hammer ~= nil)
		assert.equal(hammer.cueId, "SwingHeavy")
		assert.near(hammer.playbackSpeed, math.clamp(0.65 * 0.92, 0.68, 1.6), 1e-9)
		assert.equal(hammer.volumeMult, 0.75)

		local blades = CombatFeelRules.getSwingAudioSpec("DualBlades", "Charge1")
		assert.truthy(blades ~= nil)
		assert.equal(blades.cueId, "SwingLight")
		assert.near(blades.playbackSpeed, math.clamp(1.28 * 0.88, 0.68, 1.6), 1e-9)
		assert.equal(blades.volumeMult, 0.8)

		local staff = CombatFeelRules.getSwingAudioSpec("Staff", "Charge2")
		assert.truthy(staff ~= nil)
		assert.equal(staff.cueId, "SwingHeavy")
		assert.near(staff.playbackSpeed, 1.05 * 0.82, 1e-9)
		assert.equal(staff.volumeMult, 0.88)

		local light = CombatFeelRules.getSwingAudioSpec("DualBlades", "Normal1")
		assert.truthy(light ~= nil)
		assert.equal(light.cueId, "SwingLight")
		assert.equal(light.volumeMult, 0.65)
		local staffLight = CombatFeelRules.getSwingAudioSpec("Staff", "Normal2")
		assert.truthy(staffLight ~= nil)
		assert.equal(staffLight.cueId, "SwingLight")

		local charge3 = CombatFeelRules.getSwingAudioSpec("Greatsword", "Charge3")
		assert.truthy(charge3 ~= nil)
		assert.equal(charge3.cueId, "SwingHeavy")
		assert.near(charge3.playbackSpeed, math.clamp(0.72 * 0.74, 0.68, 1.6), 1e-9)
		assert.equal(charge3.volumeMult, 1)
		local special = CombatFeelRules.getSwingAudioSpec("Hammer", "Special")
		assert.truthy(special ~= nil)
		assert.equal(special.cueId, "SwingHeavy")
		assert.near(special.playbackSpeed, math.clamp(0.65 * 0.74, 0.68, 1.6), 1e-9)
		assert.equal(special.volumeMult, 1)

		assert.equal(CombatFeelRules.getSwingAudioSpec("DualBlades", "Tackle"), nil)

		local skill1 = CombatFeelRules.getSwingAudioSpec("Greatsword", "Skill1")
		assert.truthy(skill1 ~= nil)
		assert.equal(skill1.cueId, "SwingHeavy")
		assert.near(skill1.playbackSpeed, math.clamp(0.72 * 0.86, 0.68, 1.6), 1e-9)
		assert.equal(skill1.volumeMult, 0.85)
		local skill2 = CombatFeelRules.getSwingAudioSpec("Hammer", "Skill2")
		assert.truthy(skill2 ~= nil)
		assert.equal(skill2.cueId, "SwingHeavy")
		assert.near(skill2.playbackSpeed, math.clamp(0.65 * 0.78, 0.68, 1.6), 1e-9)
		assert.equal(skill2.volumeMult, 0.95)
		local bladesSkill1 = CombatFeelRules.getSwingAudioSpec("DualBlades", "Skill1")
		assert.truthy(bladesSkill1 ~= nil)
		assert.equal(bladesSkill1.cueId, "SwingHeavy")
		assert.near(bladesSkill1.playbackSpeed, math.clamp(1.28 * 0.86, 0.68, 1.6), 1e-9)
		local staffSkill2 = CombatFeelRules.getSwingAudioSpec("Staff", "Skill2")
		assert.truthy(staffSkill2 ~= nil)
		assert.equal(staffSkill2.cueId, "SwingHeavy")
		assert.near(staffSkill2.playbackSpeed, math.clamp(1.05 * 0.78, 0.68, 1.6), 1e-9)
		assert.equal(staffSkill2.volumeMult, 0.95)

		local unknown = CombatFeelRules.getSwingAudioSpec("Bow", "Normal1")
		assert.truthy(unknown ~= nil)
		assert.equal(unknown.cueId, "SwingLight")
		assert.near(unknown.playbackSpeed, 0.72, 1e-9)
		local omitted = CombatFeelRules.getSwingAudioSpec(nil, "Normal1")
		assert.truthy(omitted ~= nil)
		assert.equal(omitted.cueId, "SwingLight")
		assert.near(omitted.playbackSpeed, 0.72, 1e-9)
	end)

	t.test("computeSwingCueTimeSec leads HitStart and clamps invalid timings", function()
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, nil), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0.1), 0.18, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0.25), 0.25, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0.4), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0.5), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, -0.1), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, 0 / 0), 0.2, 1e-9)
		assert.near(CombatFeelRules.computeSwingCueTimeSec(0.4, math.huge), 0.2, 1e-9)

		assert.equal(CombatFeelRules.computeSwingCueTimeSec(0), 0)
		assert.equal(CombatFeelRules.computeSwingCueTimeSec(-0.2), 0)
		assert.equal(CombatFeelRules.computeSwingCueTimeSec(0 / 0), 0)
		assert.equal(CombatFeelRules.computeSwingCueTimeSec(math.huge), 0)
		assert.equal(CombatFeelRules.computeSwingCueTimeSec(-math.huge), 0)
		assert.equal(CombatFeelRules.computeSwingCueTimeSec(0 / 0, 0.1), 0)
	end)

	t.test("shouldPlayBroadcastHitSfx debounces local multi-hit and keeps witness/crit upgrades", function()
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(false, false, true, 1, 1.01), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(false, true, false, 1, 1.01), true)

		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, true, 1, 1.2), false)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, true, true, 1, 1.01), true)

		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, true, false, nil, 10), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, true, false, 10, 10.02), false)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, true, false, 10, 10.05), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, true, false, 10, 10.02, 0.12), false)

		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, nil, 10), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.05), false)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.13), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.05, 0.04), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.05, 0 / 0), false)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.05, math.huge), false)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 10.05, -1), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 9.9), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 10, 0 / 0), true)
		assert.equal(CombatFeelRules.shouldPlayBroadcastHitSfx(true, false, false, 0 / 0, 10.05), true)
	end)

	t.test("shouldPlayConfirmedHitSfx requires positive damage then applies broadcast debounce", function()
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(0, true, false, nil, 10), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(-4, true, false, nil, 10), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(0 / 0, true, false, nil, 10), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(math.huge, true, false, nil, 10), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(nil, true, false, nil, 10), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, true, false, nil, 10), true)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, true, false, 10, 10.05), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, true, false, 10, 10.13), true)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, true, true, 10, 10.02), false)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, true, true, 10, 10.05), true)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, false, false, 10, 10.01), true)
		assert.equal(CombatFeelRules.shouldPlayConfirmedHitSfx(12, false, true, 10, 10.01), true)
	end)

	t.test("resolveBossMarkerCue maps SFX, Footstep, HitStart, and Telegraph markers", function()
		local sfxCue, sfxVol = CombatFeelRules.resolveBossMarkerCue("SFX", "  BossRoar  ")
		assert.equal(sfxCue, "BossRoar")
		assert.equal(sfxVol, 1.0)
		local emptySfx, emptySfxVol = CombatFeelRules.resolveBossMarkerCue("SFX", "   ")
		assert.equal(emptySfx, nil)
		assert.equal(emptySfxVol, nil)
		local nilSfx, nilSfxVol = CombatFeelRules.resolveBossMarkerCue("SFX", nil)
		assert.equal(nilSfx, nil)
		assert.equal(nilSfxVol, nil)

		local stepCue, stepVol = CombatFeelRules.resolveBossMarkerCue("Footstep", nil)
		assert.equal(stepCue, "Footstep")
		assert.equal(stepVol, 0.55)
		local customStep, customStepVol = CombatFeelRules.resolveBossMarkerCue("Footstep", " BossStep ")
		assert.equal(customStep, "BossStep")
		assert.equal(customStepVol, 0.55)

		local swingCue, swingVol = CombatFeelRules.resolveBossMarkerCue("HitStart", "TailSwipe")
		assert.equal(swingCue, "BossSwing")
		assert.equal(swingVol, 0.9)
		local slamCue, slamVol = CombatFeelRules.resolveBossMarkerCue("HitStart", "GroundSLAM")
		assert.equal(slamCue, "BossSlam")
		assert.equal(slamVol, 1.0)
		local roarHitCue, roarHitVol = CombatFeelRules.resolveBossMarkerCue("HitStart", "RoarBite")
		assert.equal(roarHitCue, "BossSlam")
		assert.equal(roarHitVol, 1.0)
		local emptyHitCue, emptyHitVol = CombatFeelRules.resolveBossMarkerCue("HitStart", "")
		assert.equal(emptyHitCue, "BossSwing")
		assert.equal(emptyHitVol, 0.9)

		local roarCue, roarVol = CombatFeelRules.resolveBossMarkerCue("Telegraph", "  EnrageROAR ")
		assert.equal(roarCue, "BossRoar")
		assert.equal(roarVol, 0.95)
		local otherTelegraph, otherTelegraphVol = CombatFeelRules.resolveBossMarkerCue("Telegraph", "Charge")
		assert.equal(otherTelegraph, nil)
		assert.equal(otherTelegraphVol, nil)

		local unknownCue, unknownVol = CombatFeelRules.resolveBossMarkerCue("MoveStart", "SFX")
		assert.equal(unknownCue, nil)
		assert.equal(unknownVol, nil)
		local nilKind, nilKindVol = CombatFeelRules.resolveBossMarkerCue(nil, "BossRoar")
		assert.equal(nilKind, nil)
		assert.equal(nilKindVol, nil)
		local emptyKind, emptyKindVol = CombatFeelRules.resolveBossMarkerCue("", "BossRoar")
		assert.equal(emptyKind, nil)
		assert.equal(emptyKindVol, nil)
	end)

	t.test("field mob hitstop clamps to the field cap and stays finite", function()
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(0.08, 0.025, false), 0.025)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(0.02, 0.025, false), 0.02)
		local reduced = CombatFeelRules.resolveFieldMobHitstop(0.08, 0.025, true)
		assert.truthy(reduced > 0 and reduced <= 0.025)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(0 / 0, 0.025, false), 0)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(-0.04, 0.025, false), 0)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(math.huge, 0.025, false), 0)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(0.08, 0 / 0, false), 0.025)
		assert.equal(CombatFeelRules.resolveFieldMobHitstop(0.08, -1, false), 0.025)
	end)

	t.test("soft-stop lunge travels fully in the open and stops at the boss margin", function()
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, nil, 5.5), 20)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(22, nil, nil), 22)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, 12, 5.5), 6.5)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, 4, 5.5), 0)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, 40, 5.5), 20)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, -3, 5.5), 20)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(0 / 0, 12, 5.5), 0)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(-8, 12, 5.5), 0)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(math.huge, 12, 5.5), 0)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(20, 0 / 0, 5.5), 20)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(18, 12, 0 / 0), 6.5)
		assert.equal(CombatFeelRules.computeSoftStopMoveDist(18, 12, -2), 6.5)
	end)

	t.test("full-charge burst spec and character scale pulse respect reducedVfx and settle cleanly", function()
		local normal = CombatFeelRules.getFullChargeBurstSpec(false)
		local reduced = CombatFeelRules.getFullChargeBurstSpec(true)
		assert.truthy(normal.characterScalePeak > 1.1)
		assert.truthy(reduced.characterScalePeak > 1 and reduced.characterScalePeak < normal.characterScalePeak)
		assert.truthy(normal.fovDeltaDeg < -3)
		assert.equal(reduced.blurPeakSize, 0)
		assert.truthy(normal.blurPeakSize > 0)

		assert.equal(CombatFeelRules.computeFullChargeScaleFactor(-0.1, normal), 1)
		assert.equal(CombatFeelRules.computeFullChargeScaleFactor(0, normal), 1)
		assert.near(
			CombatFeelRules.computeFullChargeScaleFactor(normal.scaleExpandSec, normal),
			normal.characterScalePeak,
			1e-6
		)
		local midRecover =
			CombatFeelRules.computeFullChargeScaleFactor(normal.scaleExpandSec + normal.scaleRecoverSec * 0.5, normal)
		assert.truthy(midRecover > 1 and midRecover < normal.characterScalePeak)
		assert.equal(
			CombatFeelRules.computeFullChargeScaleFactor(normal.scaleExpandSec + normal.scaleRecoverSec, normal),
			1
		)
		assert.equal(CombatFeelRules.computeFullChargeScaleFactor(0 / 0, normal), 1)

		local impulse = CombatFeelRules.makeFovPunchImpulse(-5.4, 0.28, true, false)
		assert.near(impulse.deltaDeg, -5.4, 1e-6)
		assert.near(impulse.durationSec, 0.28, 1e-6)
		local muted = CombatFeelRules.makeFovPunchImpulse(-5.4, 0.28, false, false)
		assert.equal(muted.deltaDeg, 0)
		local clamped = CombatFeelRules.makeFovPunchImpulse(-99, 0.3, true, false)
		assert.equal(clamped.deltaDeg, -CombatFeelRules.MAX_FOV_PUNCH_DEG)
	end)

	t.test("resolves Normal, WeakTail and BurstCrit damage popup tiers", function()
		local function tier(weak: any, crit: any, burst: any, heavy: any): string
			return CombatFeelRules.resolveDamagePopupTier(weak, crit, burst, heavy).tier
		end
		assert.equal(tier(nil, nil, nil, nil), "Normal")
		assert.equal(tier(false, true, false, false), "Normal")
		assert.equal(tier(false, false, true, false), "Normal")
		assert.equal(tier(false, false, false, true), "Normal")
		assert.equal(tier("yes", 1, 0 / 0, {}), "Normal")
		assert.equal(tier(true, false, false, false), "WeakTail")
		assert.equal(tier(true, true, false, false), "WeakTail")
		assert.equal(tier(false, true, true, false), "BurstCrit")
		assert.equal(tier(false, false, true, true), "BurstCrit")
		assert.equal(tier(true, false, false, true), "BurstCrit")
	end)

	t.test("damage popup tiers scale up in size, bounce, lifetime, hitstop and FOV", function()
		local normal = CombatFeelRules.resolveDamagePopupTier(false, false, false, false)
		local weak = CombatFeelRules.resolveDamagePopupTier(true, false, false, false)
		local burst = CombatFeelRules.resolveDamagePopupTier(true, false, true, true)
		local expected: { { any } } = {
			{ normal, 1.0, 1.12, 0.75, 0, "None", 248, 250, 252 },
			{ weak, 1.28, 1.35, 0.95, 0.015, "Light", 255, 145, 40 },
			{ burst, 1.60, 1.55, 1.15, 0.035, "Medium", 255, 215, 64 },
		}
		for _, row in expected do
			local style = row[1]
			assert.equal(style.scaleMult, row[2])
			assert.equal(style.bounceScalePeak, row[3])
			assert.equal(style.lifetimeSec, row[4])
			assert.equal(style.hitstopBoostSec, row[5])
			assert.equal(style.fovPunchPreset, row[6])
			assert.equal(style.colorRgb.r, row[7])
			assert.equal(style.colorRgb.g, row[8])
			assert.equal(style.colorRgb.b, row[9])
		end
		local function fov(style: any): number
			return math.abs(CombatFeelRules.getFovPunchForPreset(style.fovPunchPreset, true, false).deltaDeg)
		end
		assert.truthy(fov(normal) < fov(weak) and fov(weak) < fov(burst))
		normal.colorRgb.r = 0
		assert.equal(CombatFeelRules.resolveDamagePopupTier().colorRgb.r, 248)
	end)

	t.test("popup bounce settles and hitstop boost respects the cap", function()
		local bounce = CombatFeelRules.computePopupBounceScale
		assert.near(bounce(0, 1.55), 1.55, 1e-9)
		assert.truthy(bounce(0.05, 1.55) < 1.55)
		assert.equal(bounce(0.24, 1.55), 1)
		assert.equal(bounce(0 / 0, 1.55), 1)
		assert.equal(bounce(0.1, 0 / 0), 1)

		local base = { durationSec = 0.05, timeScale = 0.1 }
		assert.near(CombatFeelRules.boostHitstop(base, 0.035).durationSec, 0.085, 1e-9)
		assert.near(CombatFeelRules.boostHitstop(base, 0.04, true).durationSec, 0.07, 1e-9)
		assert.equal(CombatFeelRules.boostHitstop(base, 0).durationSec, 0.05)
		assert.equal(CombatFeelRules.boostHitstop(base, 1).durationSec, CombatFeelRules.MAX_ZONE_HITSTOP_SEC)

		assert.truthy(CombatFeelRules.isFullChargeOrSpecial("Special", "Greatsword"))
		assert.truthy(CombatFeelRules.isFullChargeOrSpecial("Charge2", "Hammer"))
		assert.falsy(CombatFeelRules.isFullChargeOrSpecial("Charge2", "Greatsword"))
		assert.falsy(CombatFeelRules.isFullChargeOrSpecial(nil, nil))
	end)

	t.test("just dodge feedback is punchier for perfect dodges and calmer under reduced VFX", function()
		local base = CombatFeelRules.resolveJustDodgeFeedbackSpec(false, false)
		local perfect = CombatFeelRules.resolveJustDodgeFeedbackSpec(true, false)
		local reduced = CombatFeelRules.resolveJustDodgeFeedbackSpec(true, true)
		assert.truthy(base.textSize >= 48 and perfect.textSize > base.textSize)
		assert.truthy(perfect.bounceScalePeak > base.bounceScalePeak)
		assert.truthy(perfect.hitstopSec > base.hitstopSec and perfect.hitstopSec <= CombatFeelRules.MAX_HITSTOP_SEC)
		assert.truthy(reduced.bounceScalePeak < perfect.bounceScalePeak)
		assert.truthy(reduced.hitstopSec < perfect.hitstopSec)
		assert.equal(reduced.tiltDeg, 0)
		assert.equal(CombatFeelRules.resolveJustDodgeFeedbackSpec().fovPunchPreset, "Medium")
	end)

	t.test("burst banner picks tail break, groggy or nothing", function()
		local resolve = CombatFeelRules.resolveBurstBanner
		assert.equal(resolve("KnockedDown", "GroggyExpose", true), "TailBreak")
		assert.equal(resolve("KnockedDown", "Vulnerable", false), "Groggy")
		assert.equal(resolve("Stunned", "GroggyExpose", false), "Groggy")
		assert.equal(resolve("Recovery", "GroggyExpose", false), "Groggy")
		assert.equal(resolve("Recovery", "Vulnerable", true), "None")
		assert.equal(resolve("Dead", "GroggyExpose", true), "None")
		assert.equal(resolve(nil, nil, nil), "None")
	end)

	t.test("fieldImpactDecision allows the first confirmed field hit", function()
		local first = CombatFeelRules.fieldImpactDecision(10, nil, nil, false, false)
		assert.truthy(first.sound)
		assert.truthy(first.spark)

		local crit = CombatFeelRules.fieldImpactDecision(10, nil, nil, true, false)
		assert.truthy(crit.sound)
		assert.truthy(crit.spark)
	end)

	t.test("fieldImpactDecision collapses a simultaneous 20-target cleave", function()
		local lastCue: number? = nil
		local lastSpark: number? = nil
		local sounds = 0
		local sparks = 0
		for _ = 1, 20 do
			local decision = CombatFeelRules.fieldImpactDecision(4.2, lastCue, lastSpark, false, false)
			if decision.sound then
				sounds += 1
				lastCue = 4.2
			end
			if decision.spark then
				sparks += 1
				lastSpark = 4.2
			end
		end
		assert.equal(sounds, 1)
		assert.equal(sparks, 1)
	end)

	t.test("fieldImpactDecision permits one crit upgrade on separate timestamps", function()
		local normal = CombatFeelRules.fieldImpactDecision(8, nil, nil, false, false)
		assert.truthy(normal.sound)
		assert.truthy(normal.spark)

		local upgrade = CombatFeelRules.fieldImpactDecision(8.01, nil, nil, true, false)
		assert.truthy(upgrade.sound)
		assert.truthy(upgrade.spark)

		local blockedNormal = CombatFeelRules.fieldImpactDecision(8.01, 8, 8, false, false)
		assert.falsy(blockedNormal.sound)
		assert.falsy(blockedNormal.spark)
	end)

	t.test("fieldImpactDecision allows only one crit cue and spark inside each window", function()
		local firstCrit = CombatFeelRules.fieldImpactDecision(12, nil, nil, true, false)
		assert.truthy(firstCrit.sound)
		assert.truthy(firstCrit.spark)

		local repeatCrit = CombatFeelRules.fieldImpactDecision(12.03, 12, 12, true, false)
		assert.falsy(repeatCrit.sound)
		assert.falsy(repeatCrit.spark)

		local laterSpark = CombatFeelRules.fieldImpactDecision(12.05, 12, 12, true, false)
		assert.falsy(laterSpark.sound)
		assert.truthy(laterSpark.spark)

		local laterSound = CombatFeelRules.fieldImpactDecision(12.08, 12, 12, true, false)
		assert.truthy(laterSound.sound)
		assert.truthy(laterSound.spark)
	end)

	t.test("fieldImpactDecision respects 0.08s sound and 0.05s spark boundaries", function()
		local beforeSound = CombatFeelRules.fieldImpactDecision(5.079, 5, 5, false, false)
		assert.falsy(beforeSound.sound)
		assert.truthy(beforeSound.spark)

		local sparkEdge = CombatFeelRules.fieldImpactDecision(5.05, 5, 5, false, false)
		assert.falsy(sparkEdge.sound)
		assert.truthy(sparkEdge.spark)

		local soundEdge = CombatFeelRules.fieldImpactDecision(5.08, 5, 5, false, false)
		assert.truthy(soundEdge.sound)
		assert.truthy(soundEdge.spark)
	end)

	t.test("fieldImpactDecision rejects nonfinite clocks and timestamps", function()
		local nanNow = CombatFeelRules.fieldImpactDecision(0 / 0, nil, nil, false, false)
		assert.falsy(nanNow.sound)
		assert.falsy(nanNow.spark)

		local infNow = CombatFeelRules.fieldImpactDecision(math.huge, nil, nil, true, false)
		assert.falsy(infNow.sound)
		assert.falsy(infNow.spark)

		local nanCue = CombatFeelRules.fieldImpactDecision(3, 0 / 0, nil, false, false)
		assert.falsy(nanCue.sound)
		assert.truthy(nanCue.spark)

		local infSpark = CombatFeelRules.fieldImpactDecision(3, nil, math.huge, false, false)
		assert.truthy(infSpark.sound)
		assert.falsy(infSpark.spark)

		local reversed = CombatFeelRules.fieldImpactDecision(2, 2.1, 2.1, false, false)
		assert.falsy(reversed.sound)
		assert.falsy(reversed.spark)
	end)

	t.test("fieldImpactDecision suppresses decorative sparks under reduced VFX", function()
		local reduced = CombatFeelRules.fieldImpactDecision(9, nil, nil, false, true)
		assert.truthy(reduced.sound)
		assert.falsy(reduced.spark)

		local reducedCrit = CombatFeelRules.fieldImpactDecision(9, nil, nil, true, true)
		assert.truthy(reducedCrit.sound)
		assert.falsy(reducedCrit.spark)
	end)

	t.test("burst banner and just dodge callout stay clear of HUD and mobile buttons", function()
		local Ui = require("../../src/ReplicatedStorage/Shared/Rules/ResponsiveUiRules")
		local layout = CombatFeelRules.BANNER_LAYOUT
		local peak = CombatFeelRules.resolveJustDodgeFeedbackSpec(true, false).bounceScalePeak
		for _, size in
			{ { 667, 375 }, { 844, 390 }, { 1024, 768 }, { 960, 540 }, { 800, 600 }, { 1920, 1080 }, { 3840, 2160 } }
		do
			local metrics = Ui.computeCanvas(size[1], size[2])
			local w, h = metrics.virtualWidth, metrics.virtualHeight
			local hud = Ui.computeDungeonHudLayout(metrics)
			local combat = Ui.computeCombatHudLayout(metrics, "Touch")
			local burst = Ui.resolveAnchoredRect(
				w,
				h,
				0.5,
				0.5,
				0.5,
				0,
				0,
				layout.burstTop + layout.burstHeight / 2,
				layout.burstWidth * layout.burstPopPeak,
				layout.burstHeight * layout.burstPopPeak
			)
			local dodge = Ui.resolveAnchoredRect(
				w,
				h,
				0.5,
				0.5,
				0.5,
				0,
				layout.dodgeCenterY,
				0,
				layout.dodgeWidth * peak,
				layout.dodgeHeight * peak
			)
			for _, rect in { burst, dodge } do
				assert.truthy(Ui.rectInsideCanvas(rect, w, h))
				assert.truthy(rect.y + rect.h < h * 0.66)
				assert.falsy(Ui.rectsOverlap(rect, hud.bossHud))
				assert.falsy(Ui.rectsOverlap(rect, hud.bossCallout))
				assert.falsy(Ui.rectsOverlap(rect, combat.touchPad))
			end
			assert.falsy(Ui.rectsOverlap(burst, dodge))
		end
	end)
end
