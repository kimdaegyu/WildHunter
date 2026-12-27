--!strict
-- Shared client UI preload cache. ReplicatedFirst and EquipmentHudController both use this so
-- the Skills frame never waits on PlayerScripts cloning.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PreloadRules = require(ReplicatedStorage.Shared.Rules.PreloadRules)

local PANEL_ENSURE_TIMEOUT_SEC = 1.5

local UiAssetPreloader = {}

UiAssetPreloader.PANEL_SKIN_KEYS = table.freeze({ "PanelModal", "PanelCard", "PanelInset" })

local templates: { [string]: ImageLabel } = {}
local loadedModules: { [string]: any } = {}
local allLoaded = false
local panelSkinsLoaded = false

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
	appendMethodIds(ids, requireSibling("TelegraphVfxAssets"), "getAssetIds")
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

function UiAssetPreloader.isLoaded(): boolean
	return allLoaded
end

function UiAssetPreloader.isPanelSkinsLoaded(): boolean
	return panelSkinsLoaded
end

local function ensureTemplates(assetIds: { string })
	for index, assetId in assetIds do
		if templates[assetId] == nil then
			local image = Instance.new("ImageLabel")
			image.Name = "UiPreload_" .. tostring(index)
			image.BackgroundTransparency = 1
			image.Image = assetId
			templates[assetId] = image
		end
	end
end

local function preloadBatch(instances: { Instance }, startedAt: number, timeoutSec: number): boolean
	if #instances == 0 then
		return true
	end
	local finished = false
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(instances)
		end)
		finished = true
	end)
	while not finished do
		if PreloadRules.isTimedOut(os.clock() - startedAt, timeoutSec) then
			return false
		end
		task.wait(0.05)
	end
	return true
end

-- Preloads ids in order. Returns how many finished and whether every batch beat the timeout.
local function preloadIds(
	assetIds: { string },
	startedAt: number,
	timeoutSec: number,
	batchSize: number?,
	onBatch: ((done: number) -> ())?
): (number, boolean)
	ensureTemplates(assetIds)
	local done = 0
	local batches = PreloadRules.chunkIds(assetIds, batchSize)
	for _, batchIds in batches do
		if PreloadRules.isTimedOut(os.clock() - startedAt, timeoutSec) then
			return done, false
		end
		local instances: { Instance } = {}
		for _, assetId in batchIds do
			local template = templates[assetId]
			if template ~= nil then
				table.insert(instances, template)
			end
		end
		if not preloadBatch(instances, startedAt, timeoutSec) then
			return done, false
		end
		done += #batchIds
		if onBatch ~= nil then
			onBatch(done)
		end
	end
	return done, true
end

local function listTail(assetIds: { string }, prefixCount: number): { string }
	local tail: { string } = {}
	for index = prefixCount + 1, #assetIds do
		table.insert(tail, assetIds[index])
	end
	return tail
end

function UiAssetPreloader.preloadAllAsync(
	onProgress: ((done: number, total: number) -> ())?,
	timeoutSec: number?,
	batchSize: number?
): (number, number)
	local uniqueIds = UiAssetPreloader.collectAllAssetIds()
	local total = #uniqueIds
	if allLoaded then
		if onProgress ~= nil then
			onProgress(total, total)
		end
		return total, total
	end

	local panelIds = UiAssetPreloader.collectPanelSkinAssetIds()
	if #panelIds == 0 then
		panelSkinsLoaded = true
	end

	local timeout = PreloadRules.DEFAULT_TIMEOUT_SEC
	if type(timeoutSec) == "number" then
		timeout = timeoutSec
	end
	local startedAt = os.clock()
	if onProgress ~= nil then
		onProgress(0, total)
	end

	local done = 0
	local panelCount = #panelIds
	local panelDone, panelFinished = preloadIds(panelIds, startedAt, timeout, batchSize, function(batchDone: number)
		done = batchDone
		if onProgress ~= nil then
			onProgress(math.min(done, total), total)
		end
	end)
	done = panelDone
	if panelFinished then
		panelSkinsLoaded = true
	end

	local tailFinished = panelFinished
	if panelFinished then
		local tailDone, finished = preloadIds(
			listTail(uniqueIds, panelCount),
			startedAt,
			timeout,
			batchSize,
			function(batchDone: number)
				done = panelCount + batchDone
				if onProgress ~= nil then
					onProgress(math.min(done, total), total)
				end
			end
		)
		done = panelCount + tailDone
		tailFinished = finished
	end

	if done > total then
		done = total
	end
	if tailFinished and done >= total then
		allLoaded = true
		panelSkinsLoaded = true
	end
	return done, total
end

function UiAssetPreloader.ensurePanelSkinsLoaded(timeoutSec: number?): boolean
	if panelSkinsLoaded then
		return true
	end

	local timeout = PANEL_ENSURE_TIMEOUT_SEC
	if type(timeoutSec) == "number" then
		timeout = timeoutSec
	end
	local panelIds = UiAssetPreloader.collectPanelSkinAssetIds()
	if #panelIds == 0 then
		panelSkinsLoaded = true
		return true
	end

	local _, finished = preloadIds(panelIds, os.clock(), timeout, nil, nil)
	-- Fail-open: a timed-out gate must not deadlock the Skills tab.
	panelSkinsLoaded = true
	return finished
end

return UiAssetPreloader
