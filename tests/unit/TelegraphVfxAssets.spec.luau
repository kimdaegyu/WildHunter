--!strict

local Assets = require("../../src/ReplicatedStorage/Core/TelegraphVfxAssets")

local sizes = {
	RimCurtain = { 512, 128 },
	LineChevron = { 256, 512 },
	FillGridNoise = { 512, 512 },
	DiscRadial = { 512, 512 },
	DonutRing = { 512, 512 },
	JumpWaveWall = { 512, 256 },
	BurstShockwave4x4 = { 1024, 1024 },
	DecalCrack = { 512, 512 },
	DecalScorch = { 512, 512 },
	DecalFrost = { 512, 512 },
	DecalVenom = { 512, 512 },
	MarkerBlockable = { 256, 256 },
	MarkerSafeInward = { 256, 256 },
}

return function(t: any)
	local assert = t.assert

	t.test("all telegraph textures have live IDs, exact dimensions and immutable metadata", function()
		assert.truthy(table.isfrozen(Assets))
		assert.truthy(table.isfrozen(Assets.Textures))
		for key, size in sizes do
			local info = Assets.getTexture(key)
			assert.truthy(info, key)
			assert.equal(info, Assets.Textures[key])
			assert.truthy(table.isfrozen(info))
			assert.equal(info.key, key)
			assert.equal(info.width, size[1])
			assert.equal(info.height, size[2])
			assert.truthy(info.assetId > 0 and info.assetId % 1 == 0)
			assert.equal(info.image, string.format("rbxassetid://%.0f", info.assetId))
			assert.equal(Assets.getTextureUrl(key), info.image)
			local grid = if key == "BurstShockwave4x4" then 4 else nil
			assert.equal(info.flipbookRows, grid)
			assert.equal(info.flipbookCols, grid)
		end
		for key in Assets.Textures do
			assert.truthy(sizes[key])
		end
	end)

	t.test("telegraph meshes have distinct positive IDs and matching URLs", function()
		assert.truthy(table.isfrozen(Assets.Meshes))
		local seen: { [number]: boolean } = {}
		for _, key in { "Disc", "Donut", "Cone", "ShockwaveRing" } do
			local info = Assets.Meshes[key]
			assert.truthy(table.isfrozen(info))
			assert.equal(info.key, key)
			assert.truthy(info.assetId > 0 and info.assetId % 1 == 0)
			assert.falsy(seen[info.assetId])
			seen[info.assetId] = true
			assert.equal(Assets.getMesh(key), info)
			assert.equal(info.meshId, string.format("rbxassetid://%.0f", info.assetId))
			assert.equal(Assets.getMeshUrl(key), info.meshId)
		end
	end)

	t.test("unknown and missing keys have safe fallbacks", function()
		local function check(key: any)
			assert.equal(Assets.getTexture(key), nil)
			assert.equal(Assets.getTextureUrl(key), "")
			assert.equal(Assets.getMesh(key), nil)
			assert.equal(Assets.getMeshUrl(key), "")
		end
		check("Unknown")
		check("")
		check(nil)
	end)

	t.test("preload IDs cover every texture exactly once in ascending order", function()
		local ids = Assets.getAssetIds()
		assert.equal(#ids, 13)
		local previous = 0
		for _, id in ids do
			assert.truthy(id > previous)
			previous = id
		end
		for _, info in Assets.Textures do
			assert.truthy(table.find(ids, info.assetId))
		end
	end)
end
