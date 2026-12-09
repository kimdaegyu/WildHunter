--!strict
-- Pure client preferences: volume steps, locale, Reduced-VFX counts, and shake scaling.
-- Patches are validated and applied onto a fresh copy. Caller tables are never mutated.

export type LocaleCode = "en-us" | "ko"

export type SettingsState = {
	sfxVolume: number,
	bgmVolume: number,
	reducedVfx: boolean,
	showDamageText: boolean,
	cameraShake: boolean,
	locale: LocaleCode,
}

export type SettingsPatch = {
	sfxVolume: number?,
	bgmVolume: number?,
	reducedVfx: boolean?,
	showDamageText: boolean?,
	cameraShake: boolean?,
	locale: LocaleCode?,
}

local SettingsRules = {
	DECORATIVE_VFX_FACTOR = 0.5,
	REDUCED_SHAKE_FACTOR = 0.4,
	MAX_PATCH_KEYS = 6,
}

local VOLUME_KEYS = {
	sfxVolume = true,
	bgmVolume = true,
}

local BOOLEAN_KEYS = {
	reducedVfx = true,
	showDamageText = true,
	cameraShake = true,
}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function SettingsRules.defaultSettings(): SettingsState
	return {
		sfxVolume = 0.8,
		bgmVolume = 0.5,
		reducedVfx = false,
		showDamageText = true,
		cameraShake = true,
		locale = "en-us",
	}
end

function SettingsRules.copySettings(settings: SettingsState): SettingsState
	return {
		sfxVolume = settings.sfxVolume,
		bgmVolume = settings.bgmVolume,
		reducedVfx = settings.reducedVfx,
		showDamageText = settings.showDamageText,
		cameraShake = settings.cameraShake,
		locale = settings.locale,
	}
end

function SettingsRules.normalizeVolume(value: number): number
	if not isFinite(value) then
		return 0
	end
	local clamped = math.clamp(value, 0, 1)
	return math.floor(clamped * 100 + 0.5) / 100
end

function SettingsRules.volumeToPercent(volume: number): number
	return math.floor(SettingsRules.normalizeVolume(volume) * 100 + 0.5)
end

function SettingsRules.percentToVolume(percent: number): number
	if not isFinite(percent) then
		return 0
	end
	return SettingsRules.normalizeVolume(percent / 100)
end

function SettingsRules.isValidLocale(value: unknown): boolean
	return value == "en-us" or value == "ko"
end

function SettingsRules.readSettings(raw: unknown): SettingsState
	local defaults = SettingsRules.defaultSettings()
	if type(raw) ~= "table" then
		return defaults
	end
	local source = raw :: { [string]: unknown }
	local sfx = source.sfxVolume
	local bgm = source.bgmVolume
	local locale = source.locale
	return {
		sfxVolume = if isFinite(sfx) then SettingsRules.normalizeVolume(sfx :: number) else defaults.sfxVolume,
		bgmVolume = if isFinite(bgm) then SettingsRules.normalizeVolume(bgm :: number) else defaults.bgmVolume,
		reducedVfx = if type(source.reducedVfx) == "boolean" then source.reducedVfx :: boolean else defaults.reducedVfx,
		showDamageText = if type(source.showDamageText) == "boolean"
			then source.showDamageText :: boolean
			else defaults.showDamageText,
		cameraShake = if type(source.cameraShake) == "boolean"
			then source.cameraShake :: boolean
			else defaults.cameraShake,
		locale = if SettingsRules.isValidLocale(locale) then locale :: LocaleCode else defaults.locale,
	}
end

function SettingsRules.validatePatch(payload: unknown): (boolean, SettingsPatch?, string?)
	if type(payload) ~= "table" then
		return false, nil, "type"
	end

	local source = payload :: { [any]: any }
	local count = 0
	for _ in source do
		count += 1
	end
	if count == 0 then
		return false, nil, "empty"
	end
	if count > SettingsRules.MAX_PATCH_KEYS then
		return false, nil, "size"
	end

	local patch: SettingsPatch = {}
	for key, value in source do
		if type(key) ~= "string" then
			return false, nil, "key"
		end
		if VOLUME_KEYS[key] == true then
			if not isFinite(value) then
				return false, nil, "volume"
			end
			local volume = SettingsRules.normalizeVolume(value)
			if key == "sfxVolume" then
				patch.sfxVolume = volume
			else
				patch.bgmVolume = volume
			end
		elseif BOOLEAN_KEYS[key] == true then
			if type(value) ~= "boolean" then
				return false, nil, "boolean"
			end
			if key == "reducedVfx" then
				patch.reducedVfx = value
			elseif key == "showDamageText" then
				patch.showDamageText = value
			else
				patch.cameraShake = value
			end
		elseif key == "locale" then
			if not SettingsRules.isValidLocale(value) then
				return false, nil, "locale"
			end
			patch.locale = value :: LocaleCode
		else
			return false, nil, "key"
		end
	end

	return true, patch, nil
end

function SettingsRules.applyPatch(current: SettingsState, patch: SettingsPatch): SettingsState
	local nextState = SettingsRules.copySettings(current)
	if type(patch.sfxVolume) == "number" then
		nextState.sfxVolume = SettingsRules.normalizeVolume(patch.sfxVolume)
	end
	if type(patch.bgmVolume) == "number" then
		nextState.bgmVolume = SettingsRules.normalizeVolume(patch.bgmVolume)
	end
	if type(patch.reducedVfx) == "boolean" then
		nextState.reducedVfx = patch.reducedVfx
	end
	if type(patch.showDamageText) == "boolean" then
		nextState.showDamageText = patch.showDamageText
	end
	if type(patch.cameraShake) == "boolean" then
		nextState.cameraShake = patch.cameraShake
	end
	if SettingsRules.isValidLocale(patch.locale) then
		nextState.locale = patch.locale :: LocaleCode
	end
	return nextState
end

function SettingsRules.effectiveVfxCount(count: number, reducedVfx: boolean): number
	if not isFinite(count) or count <= 0 then
		return 0
	end
	if reducedVfx then
		return math.floor(count * SettingsRules.DECORATIVE_VFX_FACTOR)
	end
	return math.floor(count)
end

function SettingsRules.effectiveVfxRate(rate: number, reducedVfx: boolean): number
	if not isFinite(rate) or rate <= 0 then
		return 0
	end
	if reducedVfx then
		return rate * SettingsRules.DECORATIVE_VFX_FACTOR
	end
	return rate
end

function SettingsRules.effectiveShakeIntensity(baseIntensity: number, cameraShake: boolean, reducedVfx: boolean): number
	if not cameraShake or not isFinite(baseIntensity) or baseIntensity <= 0 then
		return 0
	end
	if reducedVfx then
		return baseIntensity * SettingsRules.REDUCED_SHAKE_FACTOR
	end
	return baseIntensity
end

return SettingsRules
