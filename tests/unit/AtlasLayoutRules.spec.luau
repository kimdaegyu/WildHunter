--!strict

local AtlasLayoutRules = require("../../src/ReplicatedStorage/Core/AtlasLayoutRules")
local BigNumberRules = require("../../src/ReplicatedStorage/Shared/Rules/BigNumberRules")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local HudIconsSlots = require("../../src/ReplicatedStorage/Core/Atlases/HudIconsSlots")
local ItemIconsSlots = require("../../src/ReplicatedStorage/Core/Atlases/ItemIconsSlots")

return function(t: any)
	local assert = t.assert

	t.test("computes multi-page atlas coordinates accurately", function()
		local manifest = {
			CellSize = 64,
			Grid = 16,
			Padding = 2,
			Slots = {
				[1] = 0,
				[2] = 17, -- row 1, col 1 on page 1
				[300] = 256, -- first slot on page 2
			},
		}
		local pages = {
			[1] = 111111,
			[2] = 222222,
		}

		local c1 = AtlasLayoutRules.computeCell(manifest, pages, 2)
		assert.truthy(c1 ~= nil)
		if c1 then
			assert.equal(c1.atlasIndex, 1)
			assert.equal(c1.column, 1)
			assert.equal(c1.row, 1)
			assert.equal(c1.offsetX, 64)
			assert.equal(c1.offsetY, 64)
			assert.equal(c1.imageUrl, "rbxassetid://111111")
			assert.truthy(c1.hasAtlas)
		end

		local c2 = AtlasLayoutRules.computeCell(manifest, pages, 300)
		assert.truthy(c2 ~= nil)
		if c2 then
			assert.equal(c2.atlasIndex, 2)
			assert.equal(c2.column, 0)
			assert.equal(c2.row, 0)
			assert.equal(c2.offsetX, 0)
			assert.equal(c2.offsetY, 0)
			assert.equal(c2.imageUrl, "rbxassetid://222222")
		end
	end)

	t.test("marks hasAtlas false when page AssetId is unset", function()
		local cell = AtlasLayoutRules.computeCell(ItemIconsSlots, {}, 1)
		assert.truthy(cell ~= nil)
		if cell then
			assert.falsy(cell.hasAtlas)
			assert.equal(cell.imageUrl, "")
		end
		assert.equal(AtlasLayoutRules.computeCell(ItemIconsSlots, {}, 99999), nil)
	end)

	t.test("maps HudIcons 9001 through 9050 onto slots 0 through 49", function()
		assert.equal(HudIconsSlots.CellSize, 128)
		assert.equal(HudIconsSlots.Grid, 8)
		assert.equal(HudIconsSlots.Padding, 4)
		for id = 9001, 9050 do
			local slotIndex = HudIconsSlots.Slots[id]
			assert.equal(slotIndex, id - 9001)
			local cell = AtlasLayoutRules.computeCell(HudIconsSlots, { [1] = 1 }, id)
			assert.truthy(cell ~= nil)
			if cell then
				assert.equal(cell.slotIndex, id - 9001)
				assert.equal(cell.sizeX, 128)
				assert.equal(cell.sizeY, 128)
				assert.equal(cell.hasAtlas, true)
			end
		end
		assert.equal(AtlasLayoutRules.computeCell(HudIconsSlots, {}, 9000), nil)
		assert.equal(AtlasLayoutRules.computeCell(HudIconsSlots, {}, 9051), nil)
	end)

	t.test("validates DataConfig default profile and rejects corrupted values", function()
		local okDefault = DataConfig.check(DataConfig.default)
		assert.truthy(okDefault)
		assert.equal(DataConfig.default.schemaVersion, 5)
		assert.equal(DataConfig.default.hunterLevel, 1)
		assert.equal(DataConfig.default.penLevel, 1)
		assert.equal(DataConfig.default.dummyLevel, 1)
		assert.equal(DataConfig.default.weaponMastery.Greatsword, 0)
		assert.equal(DataConfig.default.lastActiveUnix, 0)

		local fractional = table.clone(DataConfig.default)
		fractional.gold = 12.5
		fractional.weaponMastery = table.clone(DataConfig.default.weaponMastery)
		fractional.weaponMastery.Staff = 1.5
		assert.truthy(DataConfig.check(fractional))

		local atCap = table.clone(DataConfig.default)
		atCap.gold = BigNumberRules.MAX_CAP
		assert.truthy(DataConfig.check(atCap))

		local tooLarge = table.clone(DataConfig.default)
		tooLarge.gold = BigNumberRules.MAX_CAP * 10
		assert.falsy(DataConfig.check(tooLarge))

		local nanGold = table.clone(DataConfig.default)
		nanGold.gold = 0 / 0
		assert.falsy(DataConfig.check(nanGold))
		assert.falsy(DataConfig.check(nil))

		local okNeg = DataConfig.check({
			schemaVersion = 1,
			gold = -5,
			gems = 0,
			hunterLevel = 1,
			hunterExp = 0,
			unlockedZoneId = 1,
			highestBossId = 0,
			penLevel = 1,
			dummyLevel = 1,
			weaponMastery = {
				Greatsword = 0,
				Hammer = 0,
				DualBlades = 0,
				Staff = 0,
			},
			penEggs = {},
			penMonsters = {},
			monsterInventory = {},
			lastActiveUnix = 0,
		})
		assert.falsy(okNeg)
	end)
end
