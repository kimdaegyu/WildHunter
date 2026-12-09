--!strict

local SettingsRules = require("../../src/ReplicatedStorage/Shared/Rules/SettingsRules")

local function snapshot(settings)
	return {
		sfxVolume = settings.sfxVolume,
		bgmVolume = settings.bgmVolume,
		reducedVfx = settings.reducedVfx,
		showDamageText = settings.showDamageText,
		cameraShake = settings.cameraShake,
		locale = settings.locale,
	}
end

return function(t: any)
	local assert = t.assert

	t.test("defaultSettings is the English full-feel preset", function()
		local first = SettingsRules.defaultSettings()
		local second = SettingsRules.defaultSettings()
		assert.equal(first.sfxVolume, 0.8)
		assert.equal(first.bgmVolume, 0.5)
		assert.equal(first.reducedVfx, false)
		assert.equal(first.showDamageText, true)
		assert.equal(first.cameraShake, true)
		assert.equal(first.locale, "en-us")
		assert.equal(SettingsRules.DECORATIVE_VFX_FACTOR, 0.5)
		assert.equal(SettingsRules.REDUCED_SHAKE_FACTOR, 0.4)
		assert.equal(SettingsRules.MAX_PATCH_KEYS, 6)
		first.sfxVolume = 0
		assert.equal(second.sfxVolume, 0.8)
		assert.truthy(first ~= second)
	end)

	t.test("normalizeVolume clamps to 0.01 steps and rejects non-finite values", function()
		assert.equal(SettingsRules.normalizeVolume(0.804), 0.8)
		assert.equal(SettingsRules.normalizeVolume(0.805), 0.81)
		assert.equal(SettingsRules.normalizeVolume(1.004), 1)
		assert.equal(SettingsRules.normalizeVolume(-0.2), 0)
		assert.equal(SettingsRules.normalizeVolume(4), 1)
		assert.equal(SettingsRules.normalizeVolume(0 / 0), 0)
		assert.equal(SettingsRules.normalizeVolume(math.huge), 0)
		assert.equal(SettingsRules.normalizeVolume(-math.huge), 0)
		assert.equal(SettingsRules.volumeToPercent(0.8), 80)
		assert.equal(SettingsRules.volumeToPercent(0.335), 34)
		assert.equal(SettingsRules.percentToVolume(80), 0.8)
		assert.equal(SettingsRules.percentToVolume(155), 1)
		assert.equal(SettingsRules.percentToVolume(0 / 0), 0)
		assert.equal(SettingsRules.percentToVolume(math.huge), 0)
	end)

	t.test("readSettings fills defaults and normalizes a partial save", function()
		local defaults = SettingsRules.readSettings(nil)
		assert.deepEqual(defaults, SettingsRules.defaultSettings())
		assert.deepEqual(SettingsRules.readSettings("nope"), SettingsRules.defaultSettings())

		local raw = {
			sfxVolume = 2,
			bgmVolume = 0 / 0,
			reducedVfx = true,
			showDamageText = "yes",
			cameraShake = false,
			locale = "ko",
			ignored = 1,
		}
		local read = SettingsRules.readSettings(raw)
		assert.equal(raw.sfxVolume, 2)
		assert.equal(read.sfxVolume, 1)
		assert.equal(read.bgmVolume, 0.5)
		assert.equal(read.reducedVfx, true)
		assert.equal(read.showDamageText, true)
		assert.equal(read.cameraShake, false)
		assert.equal(read.locale, "ko")

		local invalidLocale = SettingsRules.readSettings({
			locale = "fr",
			sfxVolume = 0.855,
		})
		assert.equal(invalidLocale.locale, "en-us")
		assert.equal(invalidLocale.sfxVolume, 0.86)
	end)

	t.test("validatePatch accepts a full patch and normalizes volume", function()
		local payload = {
			sfxVolume = 0.855,
			bgmVolume = -1,
			reducedVfx = false,
			showDamageText = false,
			cameraShake = true,
			locale = "ko",
		}
		local ok, patch, reason = SettingsRules.validatePatch(payload)
		assert.equal(ok, true)
		assert.equal(reason, nil)
		assert.truthy(patch ~= nil)
		assert.equal(patch.sfxVolume, 0.86)
		assert.equal(patch.bgmVolume, 0)
		assert.equal(patch.reducedVfx, false)
		assert.equal(patch.showDamageText, false)
		assert.equal(patch.cameraShake, true)
		assert.equal(patch.locale, "ko")
		assert.equal(payload.sfxVolume, 0.855)
		assert.equal(SettingsRules.isValidLocale("en-us"), true)
		assert.equal(SettingsRules.isValidLocale("ko"), true)
		assert.equal(SettingsRules.isValidLocale("en"), false)
	end)

	t.test("validatePatch rejects type, empty, size, key, volume, boolean, and locale", function()
		local function reasonOf(payload): string?
			local ok, _patch, reason = SettingsRules.validatePatch(payload)
			assert.equal(ok, false)
			assert.equal(_patch, nil)
			return reason
		end

		assert.equal(reasonOf(nil), "type")
		assert.equal(reasonOf("sfx"), "type")
		assert.equal(reasonOf(1), "type")
		assert.equal(reasonOf({}), "empty")
		assert.equal(
			reasonOf({
				sfxVolume = 0.5,
				bgmVolume = 0.5,
				reducedVfx = true,
				showDamageText = true,
				cameraShake = true,
				locale = "en-us",
				extra = 1,
			}),
			"size"
		)
		assert.equal(reasonOf({ nope = 1 }), "key")
		assert.equal(reasonOf({ [1] = true }), "key")
		assert.equal(reasonOf({ sfxVolume = 0 / 0 }), "volume")
		assert.equal(reasonOf({ bgmVolume = math.huge }), "volume")
		assert.equal(reasonOf({ bgmVolume = -math.huge }), "volume")
		assert.equal(reasonOf({ sfxVolume = "loud" }), "volume")
		assert.equal(reasonOf({ reducedVfx = "true" }), "boolean")
		assert.equal(reasonOf({ showDamageText = 1 }), "boolean")
		assert.equal(reasonOf({ cameraShake = nil }), "empty")
		assert.equal(reasonOf({ locale = "jp" }), "locale")
		assert.equal(reasonOf({ locale = "EN-US" }), "locale")
	end)

	t.test("applyPatch returns a fresh state and leaves both inputs intact", function()
		local current = SettingsRules.defaultSettings()
		local before = snapshot(current)
		local patch = {
			sfxVolume = 1.4,
			showDamageText = false,
			locale = "ko",
		}
		local applied = SettingsRules.applyPatch(current, patch)
		assert.deepEqual(current, before)
		assert.equal(patch.sfxVolume, 1.4)
		assert.equal(patch.locale, "ko")
		assert.truthy(applied ~= current)
		assert.equal(applied.sfxVolume, 1)
		assert.equal(applied.bgmVolume, 0.5)
		assert.equal(applied.reducedVfx, false)
		assert.equal(applied.showDamageText, false)
		assert.equal(applied.cameraShake, true)
		assert.equal(applied.locale, "ko")

		local copy = SettingsRules.copySettings(applied)
		copy.bgmVolume = 0
		assert.equal(applied.bgmVolume, 0.5)
	end)

	t.test("Reduced-VFX and shake helpers scale finite positive values", function()
		assert.equal(SettingsRules.effectiveVfxCount(7, true), 3)
		assert.equal(SettingsRules.effectiveVfxCount(7, false), 7)
		assert.equal(SettingsRules.effectiveVfxCount(3.9, false), 3)
		assert.equal(SettingsRules.effectiveVfxCount(1, true), 0)
		assert.equal(SettingsRules.effectiveVfxCount(0, true), 0)
		assert.equal(SettingsRules.effectiveVfxCount(-4, false), 0)
		assert.equal(SettingsRules.effectiveVfxCount(0 / 0, true), 0)
		assert.equal(SettingsRules.effectiveVfxCount(math.huge, false), 0)

		assert.equal(SettingsRules.effectiveVfxRate(8, true), 4)
		assert.equal(SettingsRules.effectiveVfxRate(8, false), 8)
		assert.equal(SettingsRules.effectiveVfxRate(0, true), 0)
		assert.equal(SettingsRules.effectiveVfxRate(-math.huge, false), 0)

		assert.near(
			SettingsRules.effectiveShakeIntensity(1.5, true, true),
			1.5 * SettingsRules.REDUCED_SHAKE_FACTOR,
			1e-9
		)
		assert.equal(SettingsRules.effectiveShakeIntensity(1.5, true, false), 1.5)
		assert.equal(SettingsRules.effectiveShakeIntensity(1.5, false, true), 0)
		assert.equal(SettingsRules.effectiveShakeIntensity(0, true, false), 0)
		assert.equal(SettingsRules.effectiveShakeIntensity(0 / 0, true, true), 0)
		assert.equal(SettingsRules.effectiveShakeIntensity(math.huge, true, false), 0)
	end)
end
