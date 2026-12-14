--!strict
-- Shared client audio preload cache. ReplicatedFirst and SoundManager both use this so
-- first-entry loading never waits on PlayerScripts cloning.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local TableData = require(script.Parent.TableData)
local PreloadRules = require(ReplicatedStorage.Shared.Rules.PreloadRules)
local SoundTableLoader = require(ReplicatedStorage.Shared.Config.SoundTableLoader)

local CACHE_FOLDER_NAME = "WildHunterPreloadCache"

local SoundPreloader = {}

local preloadedTemplates: { [string]: Sound } = {}
local preloadedFlag = false
local catalog: SoundTableLoader.LoadedSoundCatalog? = nil

local function ensureCatalog(): SoundTableLoader.LoadedSoundCatalog?
	local loaded = catalog
	if loaded ~= nil then
		return loaded
	end
	local ok, built = pcall(function()
		return SoundTableLoader.build(TableData.rows("SoundDataSheet"))
	end)
	if not ok or type(built) ~= "table" then
		return nil
	end
	catalog = built
	return built
end

local function ensureCacheFolder(): Folder?
	local existing = SoundService:FindFirstChild(CACHE_FOLDER_NAME)
	if existing ~= nil then
		if existing:IsA("Folder") then
			return existing
		end
		return nil
	end
	local created = Instance.new("Folder")
	created.Name = CACHE_FOLDER_NAME
	created.Parent = SoundService
	return created
end

local function collectEnabledAssetIds(): { string }
	local loaded = ensureCatalog()
	if loaded == nil then
		return {}
	end
	local ids: { string } = {}
	for _, row in loaded.orderedRows do
		if row.Enabled == true and row.AssetId ~= "" then
			table.insert(ids, row.AssetId)
		end
	end
	return PreloadRules.collectUniqueAssetIds(ids)
end

local function ensureTemplates(assetIds: { string })
	local folder = ensureCacheFolder()
	if folder == nil then
		return
	end
	for index, assetId in assetIds do
		local existing = preloadedTemplates[assetId]
		if existing == nil or existing.Parent == nil then
			local sound = Instance.new("Sound")
			sound.Name = "Preload_" .. tostring(index)
			sound.SoundId = assetId
			sound.Volume = 0
			sound.Parent = folder
			preloadedTemplates[assetId] = sound
		end
	end
end

local function preloadBatch(instances: { Instance }, startedAt: number, timeoutSec: number)
	if #instances == 0 then
		return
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
			return
		end
		task.wait(0.05)
	end
end

function SoundPreloader.preloadAllAsync(
	onProgress: ((done: number, total: number) -> ())?,
	timeoutSec: number?,
	batchSize: number?
): (number, number)
	local uniqueIds = collectEnabledAssetIds()
	local total = #uniqueIds
	if preloadedFlag then
		if onProgress ~= nil then
			onProgress(total, total)
		end
		return total, total
	end

	local timeout = PreloadRules.DEFAULT_TIMEOUT_SEC
	if type(timeoutSec) == "number" then
		timeout = timeoutSec
	end
	local startedAt = os.clock()
	ensureTemplates(uniqueIds)
	if onProgress ~= nil then
		onProgress(0, total)
	end

	local done = 0
	local batches = PreloadRules.chunkIds(uniqueIds, batchSize)
	for _, batchIds in batches do
		if PreloadRules.isTimedOut(os.clock() - startedAt, timeout) then
			break
		end
		local instances: { Instance } = {}
		for _, assetId in batchIds do
			local template = preloadedTemplates[assetId]
			if template ~= nil then
				table.insert(instances, template)
			end
		end
		preloadBatch(instances, startedAt, timeout)
		done += #batchIds
		if done > total then
			done = total
		end
		if onProgress ~= nil then
			onProgress(done, total)
		end
		if PreloadRules.isTimedOut(os.clock() - startedAt, timeout) then
			break
		end
	end

	preloadedFlag = true
	return done, total
end

function SoundPreloader.getTemplate(assetId: string): Sound?
	if type(assetId) ~= "string" or assetId == "" then
		return nil
	end
	local template = preloadedTemplates[assetId]
	if template == nil or template.Parent == nil then
		return nil
	end
	return template
end

function SoundPreloader.isPreloaded(): boolean
	return preloadedFlag
end

function SoundPreloader.cleanup()
	for _, sound in preloadedTemplates do
		pcall(function()
			sound:Destroy()
		end)
	end
	table.clear(preloadedTemplates)
	preloadedFlag = false
	catalog = nil
	local folder = SoundService:FindFirstChild(CACHE_FOLDER_NAME)
	if folder ~= nil then
		pcall(function()
			folder:Destroy()
		end)
	end
end

return SoundPreloader
