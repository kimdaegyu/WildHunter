--!strict
-- Shared client preferences. Patches go through SettingsRules, and locale is mirrored into Localization.
-- Remote hydration runs in task.spawn so require(ClientSettingsStore) never yields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Localization = require(ReplicatedStorage.Core.Localization)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local SettingsRules = require(ReplicatedStorage.Shared.Rules.SettingsRules)

local ClientSettingsStore = {}

type Listener = (SettingsRules.SettingsState) -> ()

local state = SettingsRules.defaultSettings()
local detectedLocale = Localization.currentLocale()
if string.sub(detectedLocale, 1, 2) == "ko" then
	state.locale = "ko"
end

local listeners: { Listener } = {}
local localRevision = 0
local syncedRevision = 0
local actionRemote: RemoteEvent? = nil

local function notify()
	for _, callback in table.clone(listeners) do
		callback(SettingsRules.copySettings(state))
	end
end

local function applyServerPayload(payload: any)
	if type(payload) ~= "table" or type(payload.settings) ~= "table" then
		return
	end
	local revision = payload.revision
	if type(revision) == "number" then
		local acceptedFloor = math.min(syncedRevision, localRevision)
		if revision < localRevision or revision < acceptedFloor then
			return
		end
		syncedRevision = revision
	elseif revision == nil and localRevision > 0 then
		return
	end
	state = SettingsRules.readSettings(payload.settings)
	if payload.customized == true then
		Localization.setLocale(state.locale)
	end
	notify()
end

function ClientSettingsStore.get(): SettingsRules.SettingsState
	return SettingsRules.copySettings(state)
end

function ClientSettingsStore.patch(payload: SettingsRules.SettingsPatch): (boolean, string?)
	local ok, validPatch, reason = SettingsRules.validatePatch(payload)
	if not ok or validPatch == nil then
		return false, reason
	end
	state = SettingsRules.applyPatch(state, validPatch)
	if validPatch.locale ~= nil then
		Localization.setLocale(state.locale)
	end
	notify()
	localRevision += 1
	if actionRemote ~= nil then
		actionRemote:FireServer("Patch", validPatch, localRevision)
	end
	return true, nil
end

function ClientSettingsStore.resetDefaults(): SettingsRules.SettingsState
	state = SettingsRules.defaultSettings()
	Localization.setLocale(state.locale)
	notify()
	localRevision += 1
	if actionRemote ~= nil then
		actionRemote:FireServer("Reset", nil, localRevision)
	end
	return SettingsRules.copySettings(state)
end

function ClientSettingsStore.onChanged(callback: (SettingsRules.SettingsState) -> ()): () -> ()
	table.insert(listeners, callback)
	return function()
		local index = table.find(listeners, callback)
		if index ~= nil then
			table.remove(listeners, index)
		end
	end
end

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild(RemoteNames.Folder, 30)
	if folder == nil then
		return
	end
	local actionInstance = folder:WaitForChild(RemoteNames.SettingsAction, 30)
	local syncInstance = folder:WaitForChild(RemoteNames.SettingsStateSync, 30)
	if
		actionInstance == nil
		or not actionInstance:IsA("RemoteEvent")
		or syncInstance == nil
		or not syncInstance:IsA("RemoteEvent")
	then
		return
	end
	actionRemote = actionInstance
	syncInstance.OnClientEvent:Connect(applyServerPayload)
	actionInstance:FireServer("RequestSync")
end)

return ClientSettingsStore
