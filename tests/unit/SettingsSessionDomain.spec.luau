--!strict

local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")
local SettingsRules = require("../../src/ReplicatedStorage/Shared/Rules/SettingsRules")
local SettingsSessionDomain = require("../../src/ServerScriptService/Server/Domain/SettingsSessionDomain")

local function legacyV1Profile()
	return {
		schemaVersion = 1,
		gold = 80,
		gems = 2,
		hunterLevel = 4,
		hunterExp = 10,
		unlockedZoneId = 2,
		highestBossId = 3,
		penLevel = 2,
		dummyLevel = 2,
		weaponMastery = {
			Greatsword = 3,
			Hammer = 0,
			DualBlades = 0,
			Staff = 1.5,
		},
		penEggs = {},
		penMonsters = {
			{ uid = "pen-1", monsterId = 1, gradeId = 2 },
		},
		monsterInventory = {},
		lastActiveUnix = 50,
	}
end

local function validSettings()
	return {
		sfxVolume = 0.8,
		bgmVolume = 0.5,
		reducedVfx = false,
		showDamageText = true,
		cameraShake = true,
		locale = "ko",
	}
end

local function profileWith(settings: any)
	local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
	profile.settings = settings
	return profile
end

return function(t: any)
	local assert = t.assert

	t.test("accepts a v4 default with unset settings", function()
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.equal(DataConfig.default.settings, nil)
		assert.equal(DataConfig.default.carryingCage, nil)
		assert.equal(#DataConfig.default.cageInventory, 0)
		assert.truthy(DataConfig.check(DataConfig.default))
		assert.equal(DataConfig.migrations[1].backwardsCompatible, false)
		assert.equal(DataConfig.migrations[2].backwardsCompatible, false)
		assert.equal(DataConfig.migrations[3].backwardsCompatible, false)
	end)

	t.test("migrates v1 to v2 to v3 without mutating sources and stays idempotent", function()
		local legacy = legacyV1Profile()
		local v2 = DataConfig.migrations[1].migrate(legacy)
		assert.truthy(v2 ~= legacy)
		assert.equal(legacy.schemaVersion, 1)
		assert.equal(legacy.gold, 80)
		assert.equal(v2.schemaVersion, 2)
		assert.equal(v2.gold, 80)
		assert.equal(v2.weaponMastery.Staff, 1.5)
		assert.equal(v2.penMonsters[1].uid, "pen-1")
		assert.truthy(v2.penMonsters ~= legacy.penMonsters)

		local v3 = DataConfig.migrations[2].migrate(v2)
		assert.truthy(v3 ~= v2)
		assert.equal(v2.schemaVersion, 2)
		assert.equal(v2.gold, 80)
		assert.equal(v3.schemaVersion, 3)
		assert.equal(v3.settings, nil)
		assert.equal(v3.gold, 80)
		assert.equal(v3.penMonsters[1].gradeId, 2)
		assert.truthy(v3.penMonsters ~= v2.penMonsters)
		assert.truthy(v3.weaponMastery ~= v2.weaponMastery)
		local v4 = DataConfig.migrations[3].migrate(v3)
		assert.truthy(v4 ~= v3)
		assert.equal(v3.schemaVersion, 3)
		assert.equal(v4.schemaVersion, 4)
		assert.equal(v4.gold, 80)
		assert.equal(v4.settings, nil)
		assert.equal(v4.carryingCage, nil)
		assert.equal(#v4.cageInventory, 0)
		assert.equal(v4.penMonsters[1].gradeId, 2)
		assert.truthy(v4.penMonsters ~= v3.penMonsters)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(v4)))
		v3.gold = 1
		assert.equal(v2.gold, 80)
		assert.equal(v4.gold, 80)

		local dirty = DataConfig.migrations[1].migrate(legacy)
		dirty.settings = "bad"
		local cleaned = DataConfig.migrations[2].migrate(dirty)
		assert.equal(dirty.settings, "bad")
		assert.equal(cleaned.settings, nil)
		assert.equal(cleaned.schemaVersion, 3)
		local cleanedV4 = DataConfig.migrations[3].migrate(cleaned)
		assert.equal(cleanedV4.schemaVersion, 4)
		assert.equal(cleanedV4.settings, nil)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(cleanedV4)))

		v3.settings = validSettings()
		local again = DataConfig.migrations[2].migrate(v3)
		assert.truthy(again ~= v3)
		assert.equal(again.schemaVersion, 3)
		assert.equal(v3.schemaVersion, 3)
		assert.equal(again.settings.sfxVolume, 0.8)
		assert.equal(again.settings.locale, "ko")
		assert.equal(again.settings.reducedVfx, false)
		assert.equal(again.gold, 1)
		assert.truthy(again.settings ~= v3.settings)
		local againV4 = DataConfig.migrations[3].migrate(again)
		assert.equal(again.schemaVersion, 3)
		assert.equal(againV4.schemaVersion, 4)
		assert.equal(againV4.settings.sfxVolume, 0.8)
		assert.equal(againV4.settings.locale, "ko")
		assert.equal(againV4.gold, 1)
		assert.truthy(againV4.settings ~= again.settings)
		assert.truthy(DataConfig.check(DataConfig.migrations[4].migrate(againV4)))
		again.settings.sfxVolume = 0
		assert.equal(v3.settings.sfxVolume, 0.8)
		assert.equal(againV4.settings.sfxVolume, 0.8)
	end)

	t.test("rejects corrupted settings", function()
		local edges = profileWith({
			sfxVolume = 0,
			bgmVolume = 1,
			reducedVfx = true,
			showDamageText = false,
			cameraShake = false,
			locale = "en-us",
		})
		assert.truthy(DataConfig.check(edges))

		local lowSfx = profileWith(validSettings())
		lowSfx.settings.sfxVolume = -0.1
		assert.falsy(DataConfig.check(lowSfx))

		local highBgm = profileWith(validSettings())
		highBgm.settings.bgmVolume = 1.5
		assert.falsy(DataConfig.check(highBgm))

		local nanSfx = profileWith(validSettings())
		nanSfx.settings.sfxVolume = 0 / 0
		assert.falsy(DataConfig.check(nanSfx))

		local badFlag = profileWith(validSettings())
		badFlag.settings.reducedVfx = "yes"
		assert.falsy(DataConfig.check(badFlag))

		local badLocale = profileWith(validSettings())
		badLocale.settings.locale = "jp"
		assert.falsy(DataConfig.check(badLocale))

		assert.falsy(DataConfig.check(profileWith("bad")))
	end)

	t.test("cloneProfile deep-copies settings and keeps an absent table nil", function()
		local bare = IdleSessionDomain.cloneProfile(DataConfig.default)
		assert.equal(bare.settings, nil)
		bare.settings = validSettings()
		assert.equal(DataConfig.default.settings, nil)

		local profile = profileWith(validSettings())
		local clone = IdleSessionDomain.cloneProfile(profile)
		assert.truthy(clone.settings ~= nil)
		assert.truthy(clone.settings ~= profile.settings)
		clone.settings.sfxVolume = 0.1
		clone.settings.locale = "en-us"
		assert.equal(profile.settings.sfxVolume, 0.8)
		assert.equal(profile.settings.locale, "ko")
		assert.truthy(DataConfig.check(profile))
		assert.truthy(DataConfig.check(clone))
	end)

	t.test("maps Korean locale ids and falls back to English", function()
		assert.equal(SettingsSessionDomain.defaultLocaleForId("ko-kr"), "ko")
		assert.equal(SettingsSessionDomain.defaultLocaleForId("KO"), "ko")
		assert.equal(SettingsSessionDomain.defaultLocaleForId("ko"), "ko")
		assert.equal(SettingsSessionDomain.defaultLocaleForId("en-us"), "en-us")
		assert.equal(SettingsSessionDomain.defaultLocaleForId("ja-jp"), "en-us")
		assert.equal(SettingsSessionDomain.defaultLocaleForId(""), "en-us")
		assert.equal(SettingsSessionDomain.defaultLocaleForId(nil), "en-us")
	end)

	t.test("keeps an uncustomized Korean account in Korean", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local state, customized = SettingsSessionDomain.effectiveSettings(profile, "ko-kr")
		assert.equal(state.locale, "ko")
		assert.equal(state.sfxVolume, 0.8)
		assert.equal(customized, false)
		state.locale = "en-us"
		local again, againCustom = SettingsSessionDomain.effectiveSettings(profile, "ko-kr")
		assert.equal(again.locale, "ko")
		assert.equal(againCustom, false)

		local payload = SettingsSessionDomain.buildSyncPayload(profile, "ko-kr", nil)
		assert.equal(payload.customized, false)
		assert.equal(payload.revision, nil)
		assert.equal(payload.settings.locale, "ko")
	end)

	t.test("persists a volume patch while keeping the Korean locale", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local ok, nextProfile, nextSettings, reason =
			SettingsSessionDomain.applyPatch(profile, { sfxVolume = 0.6 }, "ko-kr")
		assert.truthy(ok)
		assert.equal(reason, nil)
		assert.truthy(nextProfile ~= profile)
		assert.equal(profile.settings, nil)
		assert.equal(nextSettings.sfxVolume, 0.6)
		assert.equal(nextSettings.bgmVolume, 0.5)
		assert.equal(nextSettings.locale, "ko")
		assert.equal(nextSettings.reducedVfx, false)
		assert.equal(nextSettings.showDamageText, true)
		assert.equal(nextSettings.cameraShake, true)
		assert.equal(nextProfile.settings.sfxVolume, 0.6)
		assert.equal(nextProfile.settings.locale, "ko")
		assert.equal(nextProfile.schemaVersion, 5)
		assert.truthy(DataConfig.check(nextProfile))

		local stored, customized = SettingsSessionDomain.effectiveSettings(nextProfile, "en-us")
		assert.equal(stored.locale, "ko")
		assert.equal(stored.sfxVolume, 0.6)
		assert.equal(customized, true)

		nextProfile.settings.sfxVolume = 0
		assert.equal(nextSettings.sfxVolume, 0.6)
	end)

	t.test("rejects invalid patches without mutating the profile", function()
		local profile = profileWith(validSettings())
		local before = profile.settings
		local cases = {
			{ {}, "empty" },
			{ { mystery = true }, "key" },
			{ { sfxVolume = 0 / 0 }, "volume" },
			{ { locale = "jp" }, "locale" },
		}
		for _, case in cases do
			local ok, returned, current, reason = SettingsSessionDomain.applyPatch(profile, case[1], "ko-kr")
			assert.falsy(ok)
			assert.equal(returned, profile)
			assert.equal(reason, case[2])
			assert.equal(returned.settings, before)
			assert.equal(current.locale, "ko")
			assert.equal(current.sfxVolume, 0.8)
			assert.equal(profile.settings.sfxVolume, 0.8)
		end
	end)

	t.test("resetDefaults stores the English preset on a valid v4 profile", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local nextProfile, defaults = SettingsSessionDomain.resetDefaults(profile)
		local expected = SettingsRules.defaultSettings()
		assert.equal(profile.settings, nil)
		assert.truthy(nextProfile ~= profile)
		assert.truthy(nextProfile.settings ~= defaults)
		assert.equal(nextProfile.schemaVersion, 5)
		assert.equal(defaults.sfxVolume, expected.sfxVolume)
		assert.equal(defaults.bgmVolume, expected.bgmVolume)
		assert.equal(defaults.reducedVfx, expected.reducedVfx)
		assert.equal(defaults.showDamageText, expected.showDamageText)
		assert.equal(defaults.cameraShake, expected.cameraShake)
		assert.equal(defaults.locale, expected.locale)
		assert.equal(nextProfile.settings.locale, "en-us")
		assert.equal(nextProfile.settings.sfxVolume, 0.8)
		assert.truthy(DataConfig.check(nextProfile))
		local _, customized = SettingsSessionDomain.effectiveSettings(nextProfile, "ko-kr")
		assert.equal(customized, true)
		nextProfile.settings.sfxVolume = 0
		assert.equal(defaults.sfxVolume, 0.8)
	end)
end
