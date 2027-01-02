--!strict
-- Global UI inventory and panel readiness in the shared resource cache.

local Manager = require(script.Parent.ResourceManager)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PreloadRules = require(ReplicatedStorage.Shared.Rules.PreloadRules)

local PANEL_ENSURE_TIMEOUT_SEC = 1.5

local UiAssetPreloader = {}

UiAssetPreloader.PANEL_SKIN_KEYS = table.freeze({ "PanelModal", "PanelCard", "PanelInset" })

local loadedModules: { [string]: any } = {}

local function requireSibling(name: string): any
	local cached = loadedModules[name]
	if cached ~= nil then
		return cached
	end
	local ok, loaded = pcall(function()
		local parent = script.Parent
		if parent == nil then
			return nil
		end
		local child = parent:FindFirstChild(name)
		if child == nil or not child:IsA("ModuleScript") then
			return nil
		end
		return require(child)
	end)
	if not ok or type(loaded) ~= "table" then
		return nil
	end
	loadedModules[name] = loaded
	return loaded
end

local function appendMethodIds(target: { number }, moduleTable: any, methodName: string)
	if type(moduleTable) ~= "table" then
		return
	end
	local method = moduleTable[methodName]
	if type(method) ~= "function" then
		return
	end
	local ok, result = pcall(method)
	if not ok or type(result) ~= "table" then
		return
	end
	for _, value in result do
		table.insert(target, value)
	end
end

local function collectPanelNumericIds(): { number }
	local ids: { number } = {}
	local skins = requireSibling("UiSkinAssets")
	if type(skins) ~= "table" or type(skins.get) ~= "function" then
		return ids
	end
	for _, key in UiAssetPreloader.PANEL_SKIN_KEYS do
		local ok, info = pcall(skins.get, key)
		if ok and type(info) == "table" and type(info.assetId) == "number" then
			table.insert(ids, info.assetId)
		end
	end
	return ids
end

local function collectAllNumericIds(): { number }
	local ids: { number } = {}
	for _, assetId in collectPanelNumericIds() do
		table.insert(ids, assetId)
	end
	appendMethodIds(ids, requireSibling("UiSkinAssets"), "getAssetIds")
	for _, id in require(script.Parent.Atlases.GymMotifsPages) do
		table.insert(ids, id)
	end
	appendMethodIds(ids, requireSibling("HudIconUtil"), "getAtlasAssetIds")
	appendMethodIds(ids, requireSibling("EquipIconUtil"), "getAtlasAssetIds")
	appendMethodIds(ids, requireSibling("ItemIconUtil"), "getAtlasAssetIds")
	appendMethodIds(ids, requireSibling("MonsterIconUtil"), "getAtlasAssetIds")
	return ids
end

function UiAssetPreloader.collectPanelSkinAssetIds(): { string }
	return PreloadRules.formatImageAssetIds(collectPanelNumericIds())
end

function UiAssetPreloader.collectAllAssetIds(): { string }
	return PreloadRules.formatImageAssetIds(collectAllNumericIds())
end

local function ready(ids: { string }): boolean
	for _, id in ids do
		if not Manager.get("Image", id) then
			return false
		end
	end
	return #ids > 0
end

function UiAssetPreloader.isLoaded(): boolean
	return ready(UiAssetPreloader.collectAllAssetIds())
end

function UiAssetPreloader.isPanelSkinsLoaded(): boolean
	return ready(UiAssetPreloader.collectPanelSkinAssetIds())
end

function UiAssetPreloader.ensurePanelSkinsLoaded(timeoutSec: number?): boolean
	local deadline = os.clock() + (timeoutSec or PANEL_ENSURE_TIMEOUT_SEC)
	while not UiAssetPreloader.isPanelSkinsLoaded() do
		if os.clock() >= deadline then
			return false
		end
		task.wait(0.05)
	end
	return true
end

return UiAssetPreloader
