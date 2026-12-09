--!strict
-- Thin settings runtime. Profile reads and writes go through IdleLoopAdapter only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(script.Parent.Parent.Core.DataConfig)
local RemoteNames = require(ReplicatedStorage.Shared.Config.RemoteNames)
local RequestGate = require(script.Parent.Parent.Domain.RequestGate)
local SettingsSessionDomain = require(script.Parent.Parent.Domain.SettingsSessionDomain)
local IdleLoopAdapter = require(script.Parent.IdleLoopAdapter)

local SettingsRuntimeAdapter = {}

local started = false
local boundClose = false
local requestGate: RequestGate.RequestGate<number>? = nil
local stateEvent: RemoteEvent? = nil
local actionConnection: RBXScriptConnection? = nil
local removingConnection: RBXScriptConnection? = nil
local sessionReadyDisconnect: (() -> ())? = nil

local function ensureRemote(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(RemoteNames.Folder)
	local folder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		folder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = RemoteNames.Folder
		folder.Parent = ReplicatedStorage
	end
	return ensureRemote(folder, RemoteNames.SettingsAction), ensureRemote(folder, RemoteNames.SettingsStateSync)
end

local function readRevision(value: unknown): (boolean, number?)
	if value == nil then
		return true, nil
	end
	if type(value) ~= "number" or value ~= value or value < 0 or value >= math.huge or value % 1 ~= 0 then
		return false, nil
	end
	return true, value
end

local function reply(player: Player, profile: DataConfig.PlayerProfile, revision: number?)
	local sync = stateEvent
	if sync == nil then
		return
	end
	sync:FireClient(player, SettingsSessionDomain.buildSyncPayload(profile, player.LocaleId, revision))
end

local function onSettingsAction(player: Player, action: unknown, payload: unknown, clientRevision: unknown)
	if player.Parent == nil or type(action) ~= "string" or requestGate == nil then
		return
	end
	if requestGate:check(player.UserId, action) ~= true then
		return
	end
	local revisionOk, revision = readRevision(clientRevision)
	if not revisionOk then
		return
	end
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		return
	end
	if action == "RequestSync" then
		reply(player, profile, revision)
	elseif action == "Patch" then
		local patchedOk, nextProfile = SettingsSessionDomain.applyPatch(profile, payload, player.LocaleId)
		if patchedOk and IdleLoopAdapter.updateProfile(player.UserId, nextProfile) == true then
			reply(player, nextProfile, revision)
		else
			reply(player, profile, revision)
		end
	elseif action == "Reset" then
		local nextProfile = SettingsSessionDomain.resetDefaults(profile)
		if IdleLoopAdapter.updateProfile(player.UserId, nextProfile) == true then
			reply(player, nextProfile, revision)
		else
			reply(player, profile, revision)
		end
	end
end

local function onSessionReady(player: Player)
	local profile = IdleLoopAdapter.getProfile(player.UserId)
	if profile == nil then
		return
	end
	reply(player, profile, nil)
end

function SettingsRuntimeAdapter.stop()
	if actionConnection ~= nil then
		actionConnection:Disconnect()
		actionConnection = nil
	end
	if removingConnection ~= nil then
		removingConnection:Disconnect()
		removingConnection = nil
	end
	if sessionReadyDisconnect ~= nil then
		sessionReadyDisconnect()
		sessionReadyDisconnect = nil
	end
	started = false
end

function SettingsRuntimeAdapter.init()
	if started then
		return
	end
	started = true
	local actionEvent: RemoteEvent
	actionEvent, stateEvent = ensureRemotes()
	-- Actions are the per-call minimum intervals. Capacity 8 refills over a 1 second burst window.
	requestGate = RequestGate.new({
		Actions = {
			RequestSync = 0.25,
			Patch = 0.08,
			Reset = 0.25,
		},
		Capacity = 8,
		RefillPerSecond = 8,
		MaxActionLength = 32,
		Clock = os.clock,
	})
	actionConnection = actionEvent.OnServerEvent:Connect(onSettingsAction)
	sessionReadyDisconnect = IdleLoopAdapter.onSessionReady(onSessionReady)
	removingConnection = Players.PlayerRemoving:Connect(function(player)
		if requestGate ~= nil then
			requestGate:forget(player.UserId)
		end
	end)
	if not boundClose then
		boundClose = true
		game:BindToClose(function()
			SettingsRuntimeAdapter.stop()
		end)
	end
end

return SettingsRuntimeAdapter
