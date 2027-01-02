--!strict
local RS = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local Manager = require(RS.Core.ResourceManager)
local UI = require(RS.Core.UiAssetPreloader)
local Rules = require(RS.Shared.Rules.ResourceManifestRules)
local Config = require(RS.Shared.Config.LoadingScreenConfig)
local remote = RS:WaitForChild("ResourceAdmission") :: RemoteEvent
local active = 0
local target = 0
local booting = true
local retry: thread? = nil
local worker: thread? = nil
local stopped = false

local function hello()
	if stopped or not booting then
		return
	end
	if active == 0 then
		remote:FireServer(0, true)
	end
	retry = task.delay(5, hello)
end

local function reset()
	if worker and coroutine.status(worker) == "suspended" then
		task.cancel(worker)
	end
	worker = nil
	active = 0
	Manager.cancel()
	player:SetAttribute("ResourceLoading", false)
end

local function report(done: number, total: number)
	player:SetAttribute("ResourceLoadedCount", done)
	player:SetAttribute("ResourceTotalCount", total)
	if booting then
		for _, kind in { "Sound", "Visual", "Animation" } do
			local loaded, count = Manager.progress(kind)
			player:SetAttribute("Resource" .. kind .. "Done", loaded)
			player:SetAttribute("Resource" .. kind .. "Total", count)
		end
	end
end

local function prepare(
	floor: number,
	boot: boolean,
	groups: { [string]: Rules.Assets },
	paths: { [string]: boolean }
): (boolean, number)
	if boot then
		local panels = UI.collectPanelSkinAssetIds()
		for _, id in UI.collectAllAssetIds() do
			local asset = { kind = "Image", id = id, priority = if table.find(panels, id) then 0 else 1 }
			local key = Rules.key(asset)
			if key then
				asset.id = key:sub(7)
				groups.Global[key] = asset
			end
		end
	end
	local deadline = os.clock() + (if boot then Config.BOOT_FETCH_SEC else Config.STAGE_FETCH_SEC)
	local ready, missing = Manager.prepare(floor, groups, deadline, report)
	if not ready then
		return false, missing
	end
	for path in paths do
		local root: Instance? = RS:FindFirstChild("Prefabs")
		for segment in path:gmatch("[^/]+") do
			if not root then
				break
			end
			root = root:FindFirstChild(segment) or root:WaitForChild(segment, math.max(0, deadline - os.clock()))
		end
		if not root or not root:IsA("Model") then
			return false, missing + 1
		end
	end
	return true, missing
end

local connection = remote.OnClientEvent:Connect(
	function(action: string, id: number, value: any, boot: boolean, groups: any, paths: any)
		if action == "Leave" then
			reset()
			Manager.leave()
			player:SetAttribute("ResourceFailed", false)
		elseif action == "Prepare" then
			reset()
			active = id
			target = value
			player:SetAttribute("ResourceTargetFloor", target)
			player:SetAttribute("ResourceFailed", false)
			report(0, 0)
			player:SetAttribute("ResourceLoading", true)
			worker = task.defer(function()
				local ok, ready, missing = pcall(prepare, value, boot, groups, paths)
				if active ~= id or stopped then
					return
				end
				if not ok then
					warn("[Resources] Request failed", ready)
				end
				player:SetAttribute("ResourceMissingCount", if ok then missing else -1)
				remote:FireServer(id, ok and ready == true)
			end)
		elseif action == "Finish" and active == id then
			if value then
				Manager.commit(target)
			end
			if booting and value then
				booting = false
				if retry then
					task.cancel(retry)
					retry = nil
				end
				player:SetAttribute("ResourceBootReady", player:GetAttribute("ResourceMissingCount") == 0)
				player:SetAttribute("ResourceBootFinished", true)
				player:SetAttribute("ClientAssetsLoaded", true)
			end
			player:SetAttribute("ResourceFailed", not value)
			reset()
		end
	end
)
script.Destroying:Once(function()
	stopped = true
	connection:Disconnect()
	if retry then
		task.cancel(retry)
	end
	reset()
	Manager.cleanup()
end)
hello()
