--!strict
-- Server-only player document gateway backed by CoreTemplate's DocumentService v1.2.2.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local config = require(script.Parent.DataConfig)
local DocumentService = require(ServerStorage.Packages.DocumentService)

local scope = if RunService:IsStudio() then config.studioScope else config.liveScope
local store = DocumentService.DocumentStore.new({
	dataStore = DataStoreService:GetDataStore(config.storeName, scope),
	default = config.default,
	check = config.check,
	migrations = config.migrations,
	lockSessions = true,
	bindToClose = true,
})

local PlayerStore = {}

function PlayerStore.getDocument(userId: number)
	return store:GetDocument(config.keyPrefix .. tostring(userId))
end

return PlayerStore
