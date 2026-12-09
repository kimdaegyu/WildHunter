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
			assert.truthy(first.rowId >= 1 and first.rowId <= 10)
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
end
