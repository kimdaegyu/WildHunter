--!strict

local CageCarryRules = require("../../src/ReplicatedStorage/Shared/Rules/CageCarryRules")
local PenIdleRules = require("../../src/ReplicatedStorage/Shared/Rules/PenIdleRules")
local PenUiRules = require("../../src/ReplicatedStorage/Shared/Rules/PenUiRules")

return function(t: any)
	local assert = t.assert

	local function beast(
		uid: string,
		monsterId: number,
		gradeId: number,
		locked: boolean?
	): PenIdleRules.MonsterInstance
		return {
			uid = uid,
			monsterId = monsterId,
			gradeId = gradeId,
			locked = locked,
		}
	end

	local function config(): PenIdleRules.PenConfig
		return {
			maxEggQueue = 8,
			offlineCapSeconds = 0,
			grades = {
				[1] = { penGoldMult = 1, defaultRollWeight = 1 },
				[2] = { penGoldMult = 1.8, defaultRollWeight = 1 },
				[4] = { penGoldMult = 8, defaultRollWeight = 1 },
				[5] = { penGoldMult = 20, defaultRollWeight = 1 },
			},
			monsters = {
				[1] = { penGoldPerSec = 10 },
				[2] = { penGoldPerSec = 40 },
				[3] = { penGoldPerSec = 85 },
			},
			eggs = {},
			penLevels = {
				[3] = {
					upgradeGoldCost = 0,
					penSlots = 7,
					penGoldMult = 1.5,
					penHatchSpeedMult = 1.5,
				},
			},
		}
	end

	t.test("badge prefers a stored-cage count, turns full at the cap, else a ready dot", function()
		local none = PenUiRules.computeHudBadge(0, 20, 0)
		assert.equal(none.kind, "None")
		assert.falsy(none.visible)
		assert.equal(none.count, 0)

		local count = PenUiRules.computeHudBadge(3, 20, 2)
		assert.equal(count.kind, "CageCount")
		assert.truthy(count.visible)
		assert.equal(count.count, 3)

		local full = PenUiRules.computeHudBadge(20, 20, 1)
		assert.equal(full.kind, "CageFull")
		assert.equal(full.count, 20)

		local ready = PenUiRules.computeHudBadge(0, 20, 2)
		assert.equal(ready.kind, "ReadyDot")
		assert.equal(ready.count, 2)

		local junk = PenUiRules.computeHudBadge(-4, 0, 0)
		assert.equal(junk.kind, "None")
	end)

	t.test("opens Cages only when the pen and storage are empty and the bag is not", function()
		assert.equal(PenUiRules.resolveDefaultTab(0, 0, 4), "Cages")
		assert.equal(PenUiRules.resolveDefaultTab(1, 0, 4), "Beasts")
		assert.equal(PenUiRules.resolveDefaultTab(0, 2, 9), "Beasts")
		assert.equal(PenUiRules.resolveDefaultTab(0, 0, 0), "Beasts")
		assert.equal(PenUiRules.resolveDefaultTab(-1, 0, 3), "Cages")
	end)

	t.test("splits the pen modal about 66/34 and fits beast, cage, and incubating tiles", function()
		local desktop = PenUiRules.computeModalColumns(1600, 900, false)
		assert.equal(desktop.gap, 14)
		assert.equal(desktop.leftWidth + desktop.gap + desktop.rightWidth, 1600 - 28)
		assert.near(desktop.leftWidth / (desktop.leftWidth + desktop.rightWidth), 0.66, 0.01)
		assert.truthy(desktop.leftWidth > desktop.rightWidth)
		assert.equal(desktop.beastColumns, 6)
		assert.equal(desktop.cageColumns, 6)
		assert.truthy(desktop.beastTileSize >= 1)
		assert.equal(desktop.cageTileSize, desktop.beastTileSize)
		local tileSpan = desktop.beastColumns * desktop.beastTileSize + (desktop.beastColumns - 1) * 8
		assert.truthy(tileSpan <= desktop.leftWidth - 32)
		local slotSpan = 8 * desktop.incubatingSlotSize + 7 * 8
		assert.truthy(slotSpan <= desktop.leftWidth - 32)

		local compact = PenUiRules.computeModalColumns(1600, 900, true)
		assert.equal(compact.gap, 10)
		assert.equal(compact.leftWidth + compact.gap + compact.rightWidth, 1600 - 28)
		local compactSpan = compact.beastColumns * compact.beastTileSize + (compact.beastColumns - 1) * 8
		assert.truthy(compactSpan <= compact.leftWidth - 36)
		assert.truthy(compact.beastTileSize <= 176)
		assert.truthy(compact.incubatingSlotSize <= 132)

		local empty = PenUiRules.computeModalColumns(0, -20, false)
		assert.equal(empty.leftWidth, 0)
		assert.equal(empty.rightWidth, 0)
		assert.equal(empty.beastColumns, 1)
		assert.equal(empty.beastTileSize, 1)
		assert.equal(empty.incubatingSlotSize, 1)
	end)

	t.test("keeps pen tiles inside the inset on PC, phone, and compact windows", function()
		local function assertViewport(modalWidth: number, modalHeight: number, isCompact: boolean)
			local layout = PenUiRules.computeModalColumns(modalWidth, modalHeight, isCompact)
			local tileSpan = layout.beastColumns * layout.beastTileSize + (layout.beastColumns - 1) * 8
			assert.truthy(tileSpan <= layout.leftWidth - 36)
			local slotSpan = 8 * layout.incubatingSlotSize + 7 * 8
			assert.truthy(slotSpan <= layout.leftWidth - 36)
			assert.truthy(layout.beastTileSize <= 176)
			assert.truthy(layout.incubatingSlotSize <= 132)
			local rowBudget = math.floor((modalHeight - 106) * 0.48)
			assert.truthy(84 + (layout.beastTileSize + 30) <= rowBudget)
		end

		assertViewport(1888, 980, false)
		assertViewport(2305, 976, true)
		assertViewport(1888, 976, true)
		assertViewport(1200, 700, false)
	end)

	t.test("sorts beasts by gold or grade without mutating the caller list", function()
		local pen = config()
		local list = {
			beast("a", 1, 1),
			beast("b", 3, 2),
			beast("c", 2, 5),
			beast("d", 1, 5),
		}
		local byGold = PenUiRules.sortBeasts(list, pen, 3, "GoldDesc")
		assert.equal(list[1].uid, "a")
		assert.equal(byGold[1].uid, "c")
		assert.equal(byGold[2].uid, "d")
		assert.equal(byGold[3].uid, "b")
		assert.equal(byGold[4].uid, "a")

		local byGrade = PenUiRules.sortBeasts(list, pen, 3, "GradeDesc")
		assert.equal(byGrade[1].uid, "c")
		assert.equal(byGrade[2].uid, "d")
		assert.equal(byGrade[3].uid, "b")
		assert.equal(byGrade[4].uid, "a")
	end)

	t.test("sorts stored cages by visual grade or newest acquired time", function()
		local cages: { CageCarryRules.StoredCage } = {
			{ uid = "old-mythic", eggId = 501, acquiredAt = 10, rolledGradeId = 5 },
			{ uid = "new-common", eggId = 501, acquiredAt = 90, rolledGradeId = 1 },
			{ uid = "mid-mythic", eggId = 502, acquiredAt = 40, rolledGradeId = 5 },
			{ uid = "fallback", eggId = 503, acquiredAt = 70 },
		}
		local fallback = { [503] = 4 }
		local byGrade = PenUiRules.sortStoredCages(cages, fallback, "GradeDesc")
		assert.equal(cages[1].uid, "old-mythic")
		assert.equal(byGrade[1].uid, "mid-mythic")
		assert.equal(byGrade[2].uid, "old-mythic")
		assert.equal(byGrade[3].uid, "fallback")
		assert.equal(byGrade[4].uid, "new-common")

		local byNewest = PenUiRules.sortStoredCages(cages, fallback, "NewestDesc")
		assert.equal(byNewest[1].uid, "new-common")
		assert.equal(byNewest[2].uid, "fallback")
		assert.equal(byNewest[3].uid, "mid-mythic")
		assert.equal(byNewest[4].uid, "old-mythic")
	end)

	t.test("divides tame time by pen speed and rounds beast drop percents to one decimal", function()
		assert.near(PenUiRules.computeEffectiveTameSeconds(180, 1.5), 120, 1e-6)
		assert.near(PenUiRules.computeEffectiveTameSeconds(15, 0), 150, 1e-6)
		assert.equal(PenUiRules.computeEffectiveTameSeconds(0, 2), 0)
		assert.equal(PenUiRules.computeEffectiveTameSeconds(-5, 2), 0)

		local rows = PenUiRules.computePossibleBeasts({
			{ id = 3, weight = 30 },
			{ id = 101, weight = 70 },
		})
		assert.equal(#rows, 2)
		assert.equal(rows[1].monsterId, 101)
		assert.near(rows[1].probabilityPct, 70, 1e-6)
		assert.equal(rows[2].monsterId, 3)
		assert.near(rows[2].probabilityPct, 30, 1e-6)

		local thirds = PenUiRules.computePossibleBeasts({
			{ id = 1, weight = 1 },
			{ id = 2, weight = 1 },
			{ id = 3, weight = 0 },
			{ id = 4, weight = 1 },
		})
		assert.equal(#thirds, 3)
		assert.near(thirds[1].probabilityPct, 33.3, 1e-6)
		assert.equal(PenUiRules.computePossibleBeasts({}).monsterId, nil)
	end)

	t.test("previews dismantle gold for unlocked stored beasts up to a grade cap", function()
		local pen = config()
		local stored = {
			beast("common", 1, 1),
			beast("rare-locked", 2, 2, true),
			beast("mythic", 3, 5),
			beast("legend", 1, 4),
			beast("common", 1, 1),
		}
		local deployed = { common = false, deployed = true }
		local count, gold = PenUiRules.computeDismantlePreview(stored, deployed, 4, pen, 120)
		-- common 10*1*120 + legend 10*8*120. Locked rare and mythic are out. Duplicate uid counts once.
		assert.equal(count, 2)
		assert.equal(gold, 1200 + 9600)

		local noneCount, noneGold =
			PenUiRules.computeDismantlePreview(stored, { common = true, legend = true }, 1, pen, 120)
		assert.equal(noneCount, 0)
		assert.equal(noneGold, 0)
		assert.equal(PenUiRules.computeDismantlePreview(stored, {}, 0, pen, 120), 0)
	end)

	t.test("finds the lowest deployed beast by gold, then grade, then id", function()
		local pen = config()
		local low = beast("low", 1, 2)
		local tieWeaker = beast("tie-low", 1, 1)
		local tieStronger = beast("tie-high", 1, 1)
		tieStronger.monsterId = 2
		local rich = beast("rich", 3, 5)
		local deployed = { rich, low, tieStronger, tieWeaker }
		local picked = PenUiRules.findLowestDeployed(deployed, pen, 3)
		assert.truthy(picked ~= nil)
		if picked ~= nil then
			assert.equal(picked.uid, "tie-low")
		end
		assert.equal(PenUiRules.findLowestDeployed({}, pen, 3), nil)
	end)
end
