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
	"Dodge",
	"Evade",
	"BossTelegraph",
	"BossPartBreak",
	"BossStun",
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
		assert.near(hammer.playbackSpeed, 0.65 * 0.92, 1e-9)
		assert.equal(hammer.volumeMult, 0.75)

		local blades = CombatFeelRules.getSwingAudioSpec("DualBlades", "Charge1")
		assert.truthy(blades ~= nil)
		assert.equal(blades.cueId, "SwingLight")
		assert.near(blades.playbackSpeed, math.clamp(1.28 * 0.88, 0.5, 1.6), 1e-9)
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
		assert.near(charge3.playbackSpeed, 0.72 * 0.74, 1e-9)
		assert.equal(charge3.volumeMult, 1)
		local special = CombatFeelRules.getSwingAudioSpec("Hammer", "Special")
		assert.truthy(special ~= nil)
		assert.equal(special.cueId, "SwingHeavy")
		assert.near(special.playbackSpeed, math.max(0.5, 0.65 * 0.74), 1e-9)
		assert.equal(special.volumeMult, 1)

		local tackle = CombatFeelRules.getSwingAudioSpec("DualBlades", "Tackle")
		assert.truthy(tackle ~= nil)
		assert.equal(tackle.cueId, "SwingHeavy")
		assert.near(tackle.playbackSpeed, math.min(1.6, 1.28 * 0.78), 1e-9)
		assert.equal(tackle.volumeMult, 0.7)

		local unknown = CombatFeelRules.getSwingAudioSpec("Bow", "Normal1")
		assert.truthy(unknown ~= nil)
		assert.equal(unknown.cueId, "SwingLight")
		assert.near(unknown.playbackSpeed, 0.72, 1e-9)
		local omitted = CombatFeelRules.getSwingAudioSpec(nil, "Normal1")
		assert.truthy(omitted ~= nil)
		assert.equal(omitted.cueId, "SwingLight")
		assert.near(omitted.playbackSpeed, 0.72, 1e-9)
	end)
end
