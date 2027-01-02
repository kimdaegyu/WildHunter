--!strict
-- One client cache. A released record is never reused by a late fetch callback.
local ContentProvider = game:GetService("ContentProvider")
local Rules = game:GetService("ReplicatedStorage").Shared.Rules
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.LoadingScreenConfig)
local Life = require(Rules.ResourceLifecycleRules)
local Manifest = require(Rules.ResourceManifestRules)
local Manager = {}
local state = Life.new()
type Record = { probe: Instance, ready: boolean, worker: thread?, attempts: number }
local cache: { [string]: Record } = {}
local generation = 0
local pendingFloor: number? = nil

local function probe(asset: Manifest.Asset): Instance
	local uri = "rbxassetid://" .. asset.id
	if asset.kind == "Mesh" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = uri
		return mesh
	elseif asset.kind == "Sound" then
		local sound = Instance.new("Sound")
		sound.SoundId = uri
		return sound
	elseif asset.kind == "Animation" then
		local clip = Instance.new("Animation")
		clip.AnimationId = uri
		return clip
	end
	local image = Instance.new("ImageLabel")
	image.Image = uri
	return image
end

local function stopFetch(record: Record)
	local worker = record.worker
	record.worker = nil
	if worker and coroutine.status(worker) == "suspended" then
		pcall(task.cancel, worker)
	end
end

local function replace(owner: string, keys: Life.Keys)
	local delta = Life.replace(state, owner, keys)
	for _, key in delta.release do
		local record = cache[key]
		if record then
			cache[key] = nil
			stopFetch(record)
			record.probe:Destroy()
		end
	end
end

function Manager.cancel()
	generation += 1
	pendingFloor = nil
	replace("PendingStage", {})
	for _, record in cache do
		if record.worker then
			stopFetch(record)
		end
	end
end

function Manager.leave()
	replace("ActiveStage", {})
end

function Manager.commit(floor: number)
	if pendingFloor == floor and floor > 0 then
		replace("ActiveStage", state.owners.PendingStage or {})
	end
	Manager.cancel()
end

function Manager.get(kind: string, id: string): Instance?
	local key = Manifest.key({ kind = kind, id = id, priority = 0 })
	local record = if key then cache[key] else nil
	return if record and record.ready then record.probe else nil
end

function Manager.progress(kind: string): (number, number)
	local ready, total = 0, 0
	for key, record in cache do
		local category = key:match("^([^/]+)")
		if category == "Image" or category == "Mesh" then
			category = "Visual"
		end
		if category == kind then
			total += 1
			if record.ready then
				ready += 1
			end
		end
	end
	return ready, total
end

function Manager.stats(): (number, number)
	local count, ready = 0, 0
	for _, record in cache do
		count += 1
		if record.ready then
			ready += 1
		end
	end
	return count, ready
end

local function fetch(key: string, record: Record)
	record.attempts += 1
	record.worker = task.defer(function()
		local success = false
		local ok = pcall(function()
			ContentProvider:PreloadAsync({ record.probe }, function(_, status)
				success = status == Enum.AssetFetchStatus.Success
			end)
		end)
		if cache[key] == record and record.worker == coroutine.running() then
			record.ready = ok and success
			record.worker = nil
		end
	end)
end

-- A single active request, up to 12 typed probes in flight. Clients never send IDs.
function Manager.prepare(
	floor: number,
	groups: { [string]: Manifest.Assets },
	deadline: number,
	progress: (number, number) -> ()
): (boolean, number)
	Manager.cancel()
	local token = generation
	pendingFloor = floor
	local queue: { string } = {}
	local assets: Manifest.Assets = {}
	for owner, group in groups do
		local keys: Life.Keys = {}
		for key, asset in group do
			keys[key] = true
			if not assets[key] then
				table.insert(queue, key)
			end
			if not assets[key] or assets[key].priority > asset.priority then
				assets[key] = asset
			end
		end
		replace(owner, keys)
	end
	table.sort(queue, function(a, b)
		if assets[a].priority == assets[b].priority then
			return a < b
		end
		return assets[a].priority < assets[b].priority
	end)
	for _, key in queue do
		local record = cache[key]
		if record then
			record.attempts = 0
		else
			cache[key] = { probe = probe(assets[key]), ready = false, attempts = 0, worker = nil }
		end
	end
	while generation == token do
		local active, ready, exhausted, required = 0, 0, 0, 0
		for _, record in cache do
			if record.worker then
				active += 1
			end
		end
		for _, key in queue do
			local record = cache[key]
			if record.ready then
				ready += 1
			else
				if assets[key].priority == 0 then
					required += 1
				end
				if not record.worker then
					if record.attempts >= Config.MAX_ATTEMPTS then
						exhausted += 1
					elseif active < Config.MAX_IN_FLIGHT and os.clock() < deadline then
						active += 1
						fetch(key, record)
					end
				end
			end
		end
		progress(ready, #queue)
		if ready + exhausted == #queue or os.clock() >= deadline then
			for _, key in queue do
				local record = cache[key]
				if record.worker then
					stopFetch(record)
				end
			end
			return required == 0, #queue - ready
		end
		task.wait(0.03)
	end
	return false, 0
end

function Manager.cleanup()
	Manager.cancel()
	for owner in table.clone(state.owners) do
		replace(owner, {})
	end
end

return Manager
