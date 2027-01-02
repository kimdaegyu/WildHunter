--!strict

local ResourceLifecycleRules = require("../../src/ReplicatedStorage/Shared/Rules/ResourceLifecycleRules")
local ResourceManifestRules = require("../../src/ReplicatedStorage/Shared/Rules/ResourceManifestRules")

local function keys(list: { string }): ResourceLifecycleRules.Keys
	local set: ResourceLifecycleRules.Keys = {}
	for _, key in list do
		set[key] = true
	end
	return set
end

local function keysFromAssets(assets: ResourceManifestRules.Assets): ResourceLifecycleRules.Keys
	local set: ResourceLifecycleRules.Keys = {}
	for key in assets do
		set[key] = true
	end
	return set
end

local function sortedKeys(map: { [string]: any }): { string }
	local list: { string } = {}
	for key in map do
		table.insert(list, key)
	end
	table.sort(list)
	return list
end

local function cloneKeys(set: ResourceLifecycleRules.Keys): ResourceLifecycleRules.Keys
	local copy: ResourceLifecycleRules.Keys = {}
	for key, value in set do
		copy[key] = value
	end
	return copy
end

local function refCount(state: ResourceLifecycleRules.State): number
	local count = 0
	for _ in state.refs do
		count += 1
	end
	return count
end

local BASELINE_GLOBAL = { "Sound/9113651789", "Sound/9119902088", "Image/135519797364552" }
local BASELINE_LOBBY = { "Sound/1839321582", "Animation/83397572104305" }
local DUNGEON_COMMON = { "Sound/1836715718", "Animation/78938332423139", "Sound/9119902088" }

local function stageKeys(stage: number): { string }
	local zone = ((stage - 1) % 5) + 1
	return {
		"Mesh/" .. tostring(1000 + stage),
		"Image/" .. tostring(2000 + zone),
		"Sound/9119902088",
		"Animation/78938332423139",
	}
end

local function applyBaseline(state: ResourceLifecycleRules.State)
	ResourceLifecycleRules.replace(state, "Global", keys(BASELINE_GLOBAL))
	ResourceLifecycleRules.replace(state, "Lobby", keys(BASELINE_LOBBY))
end

return function(t: any)
	local assert = t.assert

	t.test("new starts empty and replace copies true nonempty keys with sorted deltas", function()
		local state = ResourceLifecycleRules.new()
		assert.equal(state.serial, 0)
		assert.deepEqual(sortedKeys(state.owners), {})
		assert.deepEqual(sortedKeys(state.refs), {})
		assert.deepEqual(sortedKeys(state.generations), {})

		local desired = {
			["Sound/9119902088"] = true,
			["Image/135519797364552"] = true,
			["Sound/9113651789"] = true,
			["Sound/disabled"] = false,
			[""] = true,
		}
		local snapshot = cloneKeys(desired)
		local delta = ResourceLifecycleRules.replace(state, "Global", desired)
		assert.deepEqual(delta.acquire, {
			"Image/135519797364552",
			"Sound/9113651789",
			"Sound/9119902088",
		})
		assert.deepEqual(delta.release, {})
		assert.equal(delta.token, 1)
		assert.equal(state.serial, 1)
		assert.equal(state.refs["Sound/9119902088"], 1)
		assert.equal(state.refs["Sound/disabled"], nil)
		assert.equal(state.refs[""], nil)
		assert.equal(state.owners.Global["Sound/disabled"], nil)
		assert.truthy(ResourceLifecycleRules.current(state, "Global", delta.token))
		desired["Sound/9119902088"] = false
		desired["Mesh/1"] = true
		assert.equal(state.owners.Global["Sound/9119902088"], true)
		assert.equal(state.owners.Global["Mesh/1"], nil)
		assert.deepEqual(desired["Sound/9119902088"], false)
		snapshot["Mesh/1"] = true
		assert.equal(state.owners.Global["Mesh/1"], nil)
	end)

	t.test("shared ownership never evicts keys still owned and purges zero refs", function()
		local state = ResourceLifecycleRules.new()
		applyBaseline(state)
		local dungeon = ResourceLifecycleRules.replace(state, "DungeonCommon", keys(DUNGEON_COMMON))
		assert.deepEqual(dungeon.acquire, {
			"Animation/78938332423139",
			"Sound/1836715718",
		})
		assert.deepEqual(dungeon.release, {})
		assert.equal(state.refs["Sound/9119902088"], 2)

		local dropLobby = ResourceLifecycleRules.replace(state, "Lobby", {})
		assert.deepEqual(dropLobby.acquire, {})
		assert.deepEqual(dropLobby.release, {
			"Animation/83397572104305",
			"Sound/1839321582",
		})
		assert.equal(state.owners.Lobby, nil)
		assert.equal(state.generations.Lobby, nil)
		assert.equal(state.refs["Sound/9119902088"], 2)
		assert.equal(state.refs["Sound/1839321582"], nil)
		assert.falsy(ResourceLifecycleRules.current(state, "Lobby", dropLobby.token))
	end)

	t.test("identical replace yields empty arrays and a fresh token that invalidates the old one", function()
		local state = ResourceLifecycleRules.new()
		local first = ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(1)))
		local retry = ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(1)))
		assert.deepEqual(retry.acquire, {})
		assert.deepEqual(retry.release, {})
		assert.truthy(retry.token ~= first.token)
		assert.equal(retry.token, first.token + 1)
		assert.falsy(ResourceLifecycleRules.current(state, "ActiveStage", first.token))
		assert.truthy(ResourceLifecycleRules.current(state, "ActiveStage", retry.token))
		assert.equal(state.refs["Mesh/1001"], 1)
	end)

	t.test("dungeon swap prepares PendingStage then commits ActiveStage without dropping shared keys", function()
		local state = ResourceLifecycleRules.new()
		applyBaseline(state)
		ResourceLifecycleRules.replace(state, "DungeonCommon", keys(DUNGEON_COMMON))
		local stage1 = ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(1)))
		assert.truthy(ResourceLifecycleRules.current(state, "ActiveStage", stage1.token))

		local pending = ResourceLifecycleRules.replace(state, "PendingStage", keys(stageKeys(2)))
		assert.deepEqual(pending.acquire, {
			"Image/2002",
			"Mesh/1002",
		})
		assert.deepEqual(pending.release, {})
		assert.equal(state.refs["Sound/9119902088"], 4)
		assert.equal(state.refs["Mesh/1001"], 1)
		assert.truthy(ResourceLifecycleRules.current(state, "PendingStage", pending.token))

		local commit = ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(2)))
		assert.deepEqual(commit.acquire, {})
		assert.deepEqual(commit.release, {
			"Image/2001",
			"Mesh/1001",
		})
		assert.equal(state.refs["Mesh/1002"], 2)
		assert.falsy(ResourceLifecycleRules.current(state, "ActiveStage", stage1.token))

		local clearPending = ResourceLifecycleRules.replace(state, "PendingStage", {})
		assert.deepEqual(clearPending.acquire, {})
		assert.deepEqual(clearPending.release, {})
		assert.equal(state.refs["Mesh/1002"], 1)
		assert.equal(state.owners.PendingStage, nil)
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", pending.token))
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", clearPending.token))
	end)

	t.test("cancellation clears only PendingStage and keeps ActiveStage ownership", function()
		local state = ResourceLifecycleRules.new()
		applyBaseline(state)
		ResourceLifecycleRules.replace(state, "DungeonCommon", keys(DUNGEON_COMMON))
		local active = ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(1)))
		local pending = ResourceLifecycleRules.replace(state, "PendingStage", keys(stageKeys(3)))
		assert.equal(state.refs["Mesh/1003"], 1)

		local cancel = ResourceLifecycleRules.replace(state, "PendingStage", {})
		assert.deepEqual(cancel.acquire, {})
		assert.deepEqual(cancel.release, {
			"Image/2003",
			"Mesh/1003",
		})
		assert.equal(state.refs["Mesh/1001"], 1)
		assert.equal(state.refs["Mesh/1003"], nil)
		assert.truthy(ResourceLifecycleRules.current(state, "ActiveStage", active.token))
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", pending.token))
	end)

	t.test("stale tokens stay invalid after drop and reacquisition", function()
		local state = ResourceLifecycleRules.new()
		local first = ResourceLifecycleRules.replace(state, "PendingStage", keys(stageKeys(4)))
		local dropped = ResourceLifecycleRules.replace(state, "PendingStage", {})
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", first.token))
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", dropped.token))

		local again = ResourceLifecycleRules.replace(state, "PendingStage", keys(stageKeys(4)))
		assert.truthy(again.token ~= first.token)
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", first.token))
		assert.truthy(ResourceLifecycleRules.current(state, "PendingStage", again.token))
		assert.falsy(ResourceLifecycleRules.current(state, "ActiveStage", again.token))
		assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", 0))
	end)

	t.test("empty return drops dungeon owners and leaves only baseline refs", function()
		local state = ResourceLifecycleRules.new()
		applyBaseline(state)
		ResourceLifecycleRules.replace(state, "DungeonCommon", keys(DUNGEON_COMMON))
		ResourceLifecycleRules.replace(state, "ActiveStage", keys(stageKeys(1)))
		ResourceLifecycleRules.replace(state, "PendingStage", keys(stageKeys(2)))

		ResourceLifecycleRules.replace(state, "PendingStage", {})
		ResourceLifecycleRules.replace(state, "ActiveStage", {})
		local leave = ResourceLifecycleRules.replace(state, "DungeonCommon", {})
		assert.deepEqual(leave.release, {
			"Animation/78938332423139",
			"Sound/1836715718",
		})
		assert.deepEqual(sortedKeys(state.refs), {
			"Animation/83397572104305",
			"Image/135519797364552",
			"Sound/1839321582",
			"Sound/9113651789",
			"Sound/9119902088",
		})
		assert.equal(state.refs["Sound/9119902088"], 1)
		assert.equal(state.owners.ActiveStage, nil)
		assert.equal(state.owners.DungeonCommon, nil)
		assert.equal(state.owners.PendingStage, nil)
	end)

	t.test("first join tutorial and Stage1 manifests drive ownership without leftover dungeon refs", function()
		local entries = {
			{ asset = { kind = "Sound", id = "9113651789", priority = 0 }, scopes = { "Global" } },
			{ asset = { kind = "Sound", id = "9119902088", priority = 0 }, scopes = { "Global" } },
			{ asset = { kind = "Image", id = "135519797364552", priority = 0 }, scopes = { "Global" } },
			{ asset = { kind = "Sound", id = "1839321582", priority = 1 }, scopes = { "Lobby" } },
			{ asset = { kind = "Sound", id = "1836715718", priority = 1 }, scopes = { "DungeonCommon" } },
			{ asset = { kind = "Sound", id = "9118614058", priority = 1 }, scopes = { "Tutorial" } },
			{ asset = { kind = "Mesh", id = "89125221714373", priority = 1 }, scopes = { "Tutorial" } },
			{ asset = { kind = "Mesh", id = "113033466718681", priority = 1 }, scopes = { "Stage1" } },
			{ asset = { kind = "Image", id = "135511423268385", priority = 2 }, scopes = { "Zone1" } },
		}
		local state = ResourceLifecycleRules.new()
		local firstJoinGlobal = ResourceManifestRules.select(entries, { "Global" })
		local firstJoinLobby = ResourceManifestRules.select(entries, { "Lobby" })
		ResourceLifecycleRules.replace(state, "Global", keysFromAssets(firstJoinGlobal))
		ResourceLifecycleRules.replace(state, "Lobby", keysFromAssets(firstJoinLobby))
		assert.deepEqual(sortedKeys(state.refs), {
			"Image/135519797364552",
			"Sound/1839321582",
			"Sound/9113651789",
			"Sound/9119902088",
		})

		ResourceLifecycleRules.replace(state, "Lobby", {})
		local tutorial = ResourceManifestRules.select(entries, { "Global", "DungeonCommon", "Tutorial" })
		ResourceLifecycleRules.replace(
			state,
			"DungeonCommon",
			keysFromAssets(ResourceManifestRules.select(entries, { "DungeonCommon" }))
		)
		ResourceLifecycleRules.replace(state, "ActiveStage", keysFromAssets(tutorial))
		assert.equal(state.refs["Sound/9118614058"], 1)
		assert.equal(state.refs["Mesh/89125221714373"], 1)
		assert.equal(state.refs["Sound/1839321582"], nil)

		local pending = ResourceManifestRules.select(entries, { "Stage1", "Zone1" })
		ResourceLifecycleRules.replace(state, "PendingStage", keysFromAssets(pending))
		ResourceLifecycleRules.replace(state, "ActiveStage", keysFromAssets(pending))
		ResourceLifecycleRules.replace(state, "PendingStage", {})
		assert.equal(state.refs["Mesh/113033466718681"], 1)
		assert.equal(state.refs["Image/135511423268385"], 1)
		assert.equal(state.refs["Mesh/89125221714373"], nil)
		assert.equal(state.refs["Sound/9118614058"], nil)

		ResourceLifecycleRules.replace(state, "ActiveStage", {})
		ResourceLifecycleRules.replace(state, "DungeonCommon", {})
		ResourceLifecycleRules.replace(
			state,
			"Lobby",
			keysFromAssets(ResourceManifestRules.select(entries, { "Lobby" }))
		)
		assert.deepEqual(sortedKeys(state.refs), {
			"Image/135519797364552",
			"Sound/1839321582",
			"Sound/9113651789",
			"Sound/9119902088",
		})
	end)

	t.test("30 cycles of 15 stages end with only baseline refs", function()
		local state = ResourceLifecycleRules.new()
		applyBaseline(state)
		local baselineRefs = cloneKeys(state.refs :: any)
		local baselineCount = refCount(state)

		for _cycle = 1, 30 do
			ResourceLifecycleRules.replace(state, "DungeonCommon", keys(DUNGEON_COMMON))
			for stage = 1, 15 do
				local desired = keys(stageKeys(stage))
				local pending = ResourceLifecycleRules.replace(state, "PendingStage", desired)
				assert.truthy(ResourceLifecycleRules.current(state, "PendingStage", pending.token))
				local commit = ResourceLifecycleRules.replace(state, "ActiveStage", desired)
				assert.truthy(ResourceLifecycleRules.current(state, "ActiveStage", commit.token))
				assert.falsy(ResourceLifecycleRules.current(state, "PendingStage", pending.token - 1))
				local cleared = ResourceLifecycleRules.replace(state, "PendingStage", {})
				assert.deepEqual(cleared.acquire, {})
				assert.equal(state.owners.PendingStage, nil)
				assert.equal(state.refs["Mesh/" .. tostring(1000 + stage)], 1)
			end
			ResourceLifecycleRules.replace(state, "ActiveStage", {})
			ResourceLifecycleRules.replace(state, "DungeonCommon", {})
			assert.equal(refCount(state), baselineCount)
			assert.deepEqual(sortedKeys(state.refs), sortedKeys(baselineRefs))
			for key, count in baselineRefs do
				assert.equal(state.refs[key], count)
			end
		end

		assert.equal(state.owners.ActiveStage, nil)
		assert.equal(state.owners.PendingStage, nil)
		assert.equal(state.owners.DungeonCommon, nil)
		assert.truthy(state.owners.Global ~= nil)
		assert.truthy(state.owners.Lobby ~= nil)
		assert.equal(state.serial, 2 + 30 * (1 + 15 * 3 + 2))
	end)
end
