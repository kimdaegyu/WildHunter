--!strict

local ResourceManifestRules = require("../../src/ReplicatedStorage/Shared/Rules/ResourceManifestRules")

local NAN = 0 / 0
local HUGE = math.huge

local function asset(kind: string, id: string, priority: number): ResourceManifestRules.Asset
	return {
		kind = kind,
		id = id,
		priority = priority,
	}
end

local function entry(kind: string, id: string, priority: number, scopes: { string }): ResourceManifestRules.Entry
	return {
		asset = asset(kind, id, priority),
		scopes = scopes,
	}
end

local function catalog(): { ResourceManifestRules.Entry }
	return {
		entry("Sound", "9113651789", 0, { "Global" }),
		entry("Sound", "9119902088", 0, { "Global" }),
		entry("Image", "135519797364552", 0, { "Global" }),
		entry("Sound", "1839321582", 1, { "Lobby" }),
		entry("Animation", "83397572104305", 1, { "Lobby" }),
		entry("Sound", "1836715718", 1, { "DungeonCommon" }),
		entry("Animation", "78938332423139", 1, { "DungeonCommon" }),
		entry("Sound", "9118614058", 1, { "Tutorial", "Global" }),
		entry("Mesh", "89125221714373", 1, { "Tutorial" }),
		entry("Image", "124133937665151", 1, { "Tutorial" }),
		entry("Sound", "9119902088", 1, { "Stage1" }),
		entry("Mesh", "113033466718681", 1, { "Stage1" }),
		entry("Image", "135511423268385", 2, { "Zone1" }),
		entry("Image", "87660444866949", 2, { "GymMotifs" }),
	}
end

local function keysOf(assets: ResourceManifestRules.Assets): { string }
	local keys: { string } = {}
	for key in assets do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function cloneEntries(entries: { ResourceManifestRules.Entry }): { ResourceManifestRules.Entry }
	local copy: { ResourceManifestRules.Entry } = {}
	for index, item in entries do
		local scopes: { string } = {}
		for scopeIndex, scope in item.scopes do
			scopes[scopeIndex] = scope
		end
		copy[index] = {
			asset = {
				kind = item.asset.kind,
				id = item.asset.id,
				priority = item.asset.priority,
			},
			scopes = scopes,
		}
	end
	return copy
end

return function(t: any)
	local assert = t.assert

	t.test("key accepts Image Mesh Animation Sound and normalizes digit strings", function()
		assert.equal(ResourceManifestRules.key(asset("Image", "135519797364552", 0)), "Image/135519797364552")
		assert.equal(ResourceManifestRules.key(asset("Mesh", "89125221714373", 1)), "Mesh/89125221714373")
		assert.equal(ResourceManifestRules.key(asset("Animation", "78938332423139", 1)), "Animation/78938332423139")
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", 1)), "Sound/9118614058")
		assert.equal(ResourceManifestRules.key(asset("Sound", "  rbxassetid://0009118614058  ", 2)), "Sound/9118614058")
		assert.equal(ResourceManifestRules.key(asset("Image", "12345678901234567890", 0)), "Image/12345678901234567890")
	end)

	t.test("key rejects invalid kinds, ids, and nonfinite or out-of-range priority", function()
		assert.equal(ResourceManifestRules.key(asset("Texture", "112673744194176", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Atlas", "135519797364552", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "0", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "000", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "abc", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "12a", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "-1", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "1.5", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Image", "rbxasset://textures/particles/smoke_main.dds", 0)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", NAN)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", HUGE)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", -HUGE)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", 1.5)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", -1)), nil)
		assert.equal(ResourceManifestRules.key(asset("Sound", "9118614058", 3)), nil)
		assert.equal(ResourceManifestRules.key(nil :: any), nil)
		assert.equal(ResourceManifestRules.key({ kind = "Sound", id = 9118614058 :: any, priority = 0 }), nil)
	end)

	t.test("select first join vs tutorial vs Stage1 without implicit scopes", function()
		local entries = catalog()
		local firstJoin = ResourceManifestRules.select(entries, { "Global", "Lobby" })
		assert.deepEqual(keysOf(firstJoin), {
			"Animation/83397572104305",
			"Image/135519797364552",
			"Sound/1839321582",
			"Sound/9113651789",
			"Sound/9118614058",
			"Sound/9119902088",
		})

		local tutorial = ResourceManifestRules.select(entries, { "Global", "DungeonCommon", "Tutorial" })
		assert.deepEqual(keysOf(tutorial), {
			"Animation/78938332423139",
			"Image/124133937665151",
			"Image/135519797364552",
			"Mesh/89125221714373",
			"Sound/1836715718",
			"Sound/9113651789",
			"Sound/9118614058",
			"Sound/9119902088",
		})

		local stage1 = ResourceManifestRules.select(entries, { "Global", "DungeonCommon", "Stage1", "Zone1" })
		assert.deepEqual(keysOf(stage1), {
			"Animation/78938332423139",
			"Image/135511423268385",
			"Image/135519797364552",
			"Mesh/113033466718681",
			"Sound/1836715718",
			"Sound/9113651789",
			"Sound/9118614058",
			"Sound/9119902088",
		})

		local stageOnly = ResourceManifestRules.select(entries, { "Stage1" })
		assert.deepEqual(keysOf(stageOnly), {
			"Mesh/113033466718681",
			"Sound/9119902088",
		})
		assert.equal(stageOnly["Sound/9113651789"], nil)
		assert.equal(stageOnly["Image/135511423268385"], nil)
	end)

	t.test("select matches mixed and feature scopes exactly and ignores empty scopes", function()
		local entries = catalog()
		local mixed = ResourceManifestRules.select(entries, { "Tutorial", "GymMotifs", "", "Stage1" })
		assert.deepEqual(keysOf(mixed), {
			"Image/124133937665151",
			"Image/87660444866949",
			"Mesh/113033466718681",
			"Mesh/89125221714373",
			"Sound/9118614058",
			"Sound/9119902088",
		})
		assert.deepEqual(keysOf(ResourceManifestRules.select(entries, {})), {})
		assert.deepEqual(keysOf(ResourceManifestRules.select(entries, { "" })), {})

		local emptyScoped = {
			entry("Sound", "1836715718", 1, {}),
			entry("Sound", "1839321582", 1, { "Lobby" }),
		}
		assert.deepEqual(keysOf(ResourceManifestRules.select(emptyScoped, { "Lobby", "DungeonCommon" })), {
			"Sound/1839321582",
		})
	end)

	t.test("select keeps distinct kinds, lowest priority, and skips invalid or duplicate rows", function()
		local entries = {
			entry("Image", "123", 2, { "Global" }),
			entry("Sound", "123", 1, { "Global" }),
			entry("Image", "rbxassetid://000123", 0, { "Global" }),
			entry("Image", "123", 2, { "Lobby" }),
			entry("Mesh", "0", 0, { "Global" }),
			entry("Texture", "123", 0, { "Global" }),
			entry("Sound", "9118614058", NAN, { "Global" }),
			entry("Animation", "78938332423139", 1, { "DungeonCommon" }),
		}
		local selected = ResourceManifestRules.select(entries, { "Global", "Lobby" })
		assert.deepEqual(keysOf(selected), {
			"Image/123",
			"Sound/123",
		})
		assert.equal(selected["Image/123"].priority, 0)
		assert.equal(selected["Image/123"].id, "123")
		assert.equal(selected["Sound/123"].kind, "Sound")
		assert.equal(selected["Animation/78938332423139"], nil)
	end)

	t.test("select returns normalized copies and never mutates or aliases inputs", function()
		local rawId = "  rbxassetid://0009119902088  "
		local scopes = { "Global", "Stage1" }
		local entries = {
			{
				asset = {
					kind = "Sound",
					id = rawId,
					priority = 1,
				},
				scopes = scopes,
			},
		}
		local snapshot = cloneEntries(entries)
		local requested = { "Global" }
		local requestedSnapshot = { "Global" }
		local selected = ResourceManifestRules.select(entries, requested)
		local stored = selected["Sound/9119902088"]
		assert.truthy(stored)
		assert.equal(stored.id, "9119902088")
		assert.equal(stored.kind, "Sound")
		assert.equal(stored.priority, 1)
		assert.truthy(stored ~= entries[1].asset)
		stored.id = "mutated"
		stored.priority = 2
		assert.equal(entries[1].asset.id, rawId)
		assert.equal(entries[1].asset.priority, 1)
		assert.deepEqual(entries, snapshot)
		assert.deepEqual(requested, requestedSnapshot)
		scopes[1] = "Lobby"
		assert.equal(selected["Sound/9119902088"].id, "mutated")
		local again = ResourceManifestRules.select(snapshot, { "Global" })
		assert.equal(again["Sound/9119902088"].id, "9119902088")
	end)
end
