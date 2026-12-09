--!strict
-- Pure player-settings session transitions. Caller profiles are never mutated.
-- Shared rules resolve through script ancestry in Roblox and relative requires under Lune.

local loadModule = require :: any
local rulesRoot = if script then (script.Parent.Parent.Parent.Parent :: any).ReplicatedStorage.Shared.Rules else nil
local coreRoot = if script then (script.Parent.Parent :: any).Core else nil

local SettingsRules = if rulesRoot
	then require(rulesRoot.SettingsRules)
	else loadModule("../../../ReplicatedStorage/Shared/Rules/SettingsRules")
local DataConfig = if coreRoot then require(coreRoot.DataConfig) else loadModule("../Core/DataConfig")
local IdleSessionDomain = if script then require(script.Parent.IdleSessionDomain) else loadModule("./IdleSessionDomain")

local SettingsSessionDomain = {}

export type SettingsSyncPayload = {
	settings: SettingsRules.SettingsState,
	customized: boolean,
	revision: number?,
}

function SettingsSessionDomain.defaultLocaleForId(localeId: string?): SettingsRules.LocaleCode
	if type(localeId) == "string" and string.sub(string.lower(localeId), 1, 2) == "ko" then
		return "ko"
	end
	return "en-us"
end

function SettingsSessionDomain.effectiveSettings(
	profile: DataConfig.PlayerProfile,
	localeId: string?
): (SettingsRules.SettingsState, boolean)
	if type(profile.settings) == "table" then
		return SettingsRules.readSettings(profile.settings), true
	end
	local state = SettingsRules.defaultSettings()
	state.locale = SettingsSessionDomain.defaultLocaleForId(localeId)
	return state, false
end

function SettingsSessionDomain.buildSyncPayload(
	profile: DataConfig.PlayerProfile,
	localeId: string?,
	revision: number?
): SettingsSyncPayload
	local settings, customized = SettingsSessionDomain.effectiveSettings(profile, localeId)
	return {
		settings = settings,
		customized = customized,
		revision = revision,
	}
end

function SettingsSessionDomain.applyPatch(
	profile: DataConfig.PlayerProfile,
	patchPayload: unknown,
	localeId: string?
): (boolean, DataConfig.PlayerProfile, SettingsRules.SettingsState, string?)
	local currentSettings = SettingsSessionDomain.effectiveSettings(profile, localeId)
	local ok, validPatch, reason = SettingsRules.validatePatch(patchPayload)
	if not ok or validPatch == nil then
		return false, profile, currentSettings, reason
	end
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	local nextSettings = SettingsRules.applyPatch(currentSettings, validPatch)
	nextProfile.settings = SettingsRules.copySettings(nextSettings)
	return true, nextProfile, nextSettings, nil
end

function SettingsSessionDomain.resetDefaults(
	profile: DataConfig.PlayerProfile
): (DataConfig.PlayerProfile, SettingsRules.SettingsState)
	local nextProfile = IdleSessionDomain.cloneProfile(profile)
	local defaults = SettingsRules.defaultSettings()
	nextProfile.settings = SettingsRules.copySettings(defaults)
	return nextProfile, defaults
end

return SettingsSessionDomain
