--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local EquipmentTableLoader = require("../../src/ReplicatedStorage/Shared/Config/EquipmentTableLoader")
local SkillTreeUiRules = require("../../src/ReplicatedStorage/Shared/Rules/SkillTreeUiRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		weapons = readRows("WeaponItemDataSheet.txt"),
		armorParts = readRows("ArmorPartDataSheet.txt"),
		armorSets = readRows("ArmorSetDataSheet.txt"),
		accessories = readRows("AccessoryDataSheet.txt"),
		skillTree = readRows("SkillTreeDataSheet.txt"),
		grades = readRows("GradeDataSheet.txt"),
		hunterLevels = readRows("HunterLevelDataSheet.txt"),
		items = readRows("ItemDataSheet.txt"),
	}
end

local function rankOf(session: SkillTreeUiRules.DraftSession, nodeId: number): number
	return session.draftRanks[nodeId] or 0
end

return function(t: any)
	local assert = t.assert
	local data = EquipmentTableLoader.build(loadTables())
	local nodes = data.skillNodesById

	t.test("draft increments, decrements below the committed rank, and discards", function()
		local committed = { [13] = 2, [14] = 1 }
		local original = SkillTreeUiRules.createDraft(20, 8, committed, nodes, false, nil)
		assert.equal(original.selectedNodeId, 13)
		assert.equal(original.draftRanks[13], 2)
		committed[13] = 9
		assert.equal(original.committedRanks[13], 2)
		assert.equal(original.draftRanks[13], 2)

		local raised = SkillTreeUiRules.increment(original, nodes, 13)
		assert.equal(rankOf(original, 13), 2)
		assert.equal(rankOf(raised, 13), 3)
		local summary = SkillTreeUiRules.summarize(raised, nodes)
		assert.equal(summary.usedCommitted, 3)
		assert.equal(summary.usedDraft, 4)
		assert.equal(summary.freePoints, 4)
		assert.equal(summary.pendingAdded, 1)
		assert.equal(summary.pendingChangedCount, 1)
		assert.truthy(summary.isDirty)
		assert.truthy(summary.canApply)
		assert.equal(SkillTreeUiRules.toApplyPayload(raised)["13"], 3)
		assert.equal(SkillTreeUiRules.toApplyPayload(raised)["14"], 1)

		local lowered = SkillTreeUiRules.decrement(raised, nodes, 14)
		lowered = SkillTreeUiRules.decrement(lowered, nodes, 14)
		assert.equal(rankOf(lowered, 14), 0)
		local refunded = SkillTreeUiRules.summarize(lowered, nodes)
		assert.equal(refunded.usedDraft, 3)
		assert.equal(refunded.freePoints, 5)
		assert.equal(refunded.pendingAdded, 1)
		assert.equal(refunded.pendingChangedCount, 2)
		assert.truthy(refunded.canApply)
		assert.equal(SkillTreeUiRules.toApplyPayload(lowered)["14"], nil)

		local clean = SkillTreeUiRules.discardDraft(lowered)
		assert.equal(rankOf(clean, 13), 2)
		assert.equal(rankOf(clean, 14), 1)
		assert.falsy(SkillTreeUiRules.summarize(clean, nodes).isDirty)
		assert.equal(clean.selectedNodeId, 13)
	end)

	t.test("blocks spending when the node is locked, maxed, or unaffordable", function()
		local locked = SkillTreeUiRules.createDraft(1, 10, {}, nodes, false, 4)
		assert.equal(locked.selectedNodeId, 4)
		local blocked = SkillTreeUiRules.increment(locked, nodes, 4)
		assert.equal(rankOf(blocked, 4), 0)
		assert.falsy(SkillTreeUiRules.getNodeViewModel(locked, nodes, 4).canIncrement)

		local poor = SkillTreeUiRules.createDraft(20, 0, {}, nodes, false, 13)
		assert.equal(rankOf(SkillTreeUiRules.increment(poor, nodes, 13), 13), 0)

		local maxed = SkillTreeUiRules.createDraft(20, 30, { [13] = 10 }, nodes, false, 13)
		assert.equal(rankOf(SkillTreeUiRules.increment(maxed, nodes, 13), 13), 10)
		local view = SkillTreeUiRules.getNodeViewModel(maxed, nodes, 13)
		assert.equal(view.visualState, "Maxed")
		assert.equal(view.nextEffectPct, nil)
		assert.equal(view.currentEffectPct, 10)
		assert.falsy(view.canIncrement)
		assert.truthy(view.canDecrement)

		local unknown = SkillTreeUiRules.increment(poor, nodes, 999)
		assert.equal(unknown.selectedNodeId, 13)
		assert.equal(SkillTreeUiRules.getNodeViewModel(poor, nodes, 999), nil)
	end)

	t.test("dungeon read-only blocks increment, decrement, apply, and reset", function()
		local session = SkillTreeUiRules.createDraft(20, 10, { [13] = 2 }, nodes, true, 13)
		assert.equal(rankOf(SkillTreeUiRules.increment(session, nodes, 13), 13), 2)
		assert.equal(rankOf(SkillTreeUiRules.decrement(session, nodes, 13), 13), 2)
		local summary = SkillTreeUiRules.summarize(session, nodes)
		assert.falsy(summary.isDirty)
		assert.falsy(summary.canApply)
		assert.falsy(summary.canReset)
		assert.equal(summary.usedCommitted, 2)

		local dirty: SkillTreeUiRules.DraftSession = {
			hunterLevel = 20,
			totalEarnedPoints = 10,
			committedRanks = { [13] = 1 },
			draftRanks = { [13] = 3 },
			selectedNodeId = 13,
			inDungeon = true,
		}
		local locked = SkillTreeUiRules.summarize(dirty, nodes)
		assert.truthy(locked.isDirty)
		assert.falsy(locked.canApply)
		assert.falsy(locked.canReset)
		assert.equal(rankOf(SkillTreeUiRules.increment(dirty, nodes, 13), 13), 3)
		assert.equal(rankOf(SkillTreeUiRules.decrement(dirty, nodes, 13), 13), 3)
	end)

	t.test("lobby reset is allowed only after points are committed", function()
		local empty = SkillTreeUiRules.createDraft(20, 6, {}, nodes, false, nil)
		assert.falsy(SkillTreeUiRules.summarize(empty, nodes).canReset)
		assert.falsy(SkillTreeUiRules.summarize(empty, nodes).canApply)
		local invested = SkillTreeUiRules.createDraft(20, 6, { [13] = 1 }, nodes, false, nil)
		assert.truthy(SkillTreeUiRules.summarize(invested, nodes).canReset)
	end)

	t.test("constellation is 7 hubs, 6 spines, and 18 non-overlapping hub branches", function()
		local hubs, segments = SkillTreeUiRules.buildConstellation(nodes, 12, { [13] = 2 })
		assert.equal(#hubs, 7)
		assert.equal(#data.skillNodeList, 18)
		local expectedLevels = { 1, 5, 10, 15, 35, 50, 75 }
		local expectedX = { 0.06, 0.206667, 0.353333, 0.50, 0.646667, 0.793333, 0.94 }
		for index, hub in hubs do
			assert.equal(hub.unlockHunterLv, expectedLevels[index])
			assert.near(hub.posX, expectedX[index], 1e-6)
			assert.near(hub.posY, 0.50, 1e-6)
		end
		assert.truthy(hubs[1].unlocked)
		assert.truthy(hubs[2].unlocked)
		assert.truthy(hubs[3].unlocked)
		assert.falsy(hubs[4].unlocked)
		assert.falsy(hubs[5].unlocked)

		local nodeAt: { [string]: boolean } = {}
		local minDist = math.huge
		for index, node in data.skillNodeList do
			nodeAt[string.format("%.4f,%.4f", node.posX, node.posY)] = true
			for otherIndex = index + 1, #data.skillNodeList do
				local other = data.skillNodeList[otherIndex]
				local dx = node.posX - other.posX
				local dy = node.posY - other.posY
				local dist = math.sqrt(dx * dx + dy * dy)
				if dist < minDist then
					minDist = dist
				end
			end
		end
		-- Paired bottom nodes stay tightly grouped under their own hub so neighboring tiers never collide.
		assert.truthy(minDist >= 0.06)

		local function isNodePoint(x: number, y: number): boolean
			return nodeAt[string.format("%.4f,%.4f", x, y)] == true
		end

		local spines = 0
		local branches = 0
		local litBranches = 0
		for index, segment in segments do
			if segment.kind == "Spine" then
				spines += 1
				assert.falsy(isNodePoint(segment.fromX, segment.fromY))
				assert.falsy(isNodePoint(segment.toX, segment.toY))
				assert.near(segment.fromY, 0.50, 1e-6)
				assert.near(segment.toY, 0.50, 1e-6)
				local lit = index < 3
				assert.equal(segment.lit, lit)
			else
				branches += 1
				assert.equal(segment.kind, "Branch")
				assert.falsy(isNodePoint(segment.fromX, segment.fromY))
				assert.truthy(isNodePoint(segment.toX, segment.toY))
				assert.near(segment.fromY, 0.50, 1e-6)
				if segment.lit then
					litBranches += 1
					assert.near(segment.toX, 0.06, 1e-6)
					assert.near(segment.toY, 0.22, 1e-6)
				end
			end
		end
		assert.equal(spines, 6)
		assert.equal(branches, 18)
		assert.equal(litBranches, 1)
	end)

	t.test("getLayoutPos keeps PC coordinates and lifts mobile rows above the drawer band", function()
		local seenTop, seenBottom = false, false
		for _, node in data.skillNodeList do
			local pcX, pcY = SkillTreeUiRules.getLayoutPos(node, false)
			assert.near(pcX, node.posX, 1e-6)
			assert.near(pcY, node.posY, 1e-6)
			local mobileX, mobileY = SkillTreeUiRules.getLayoutPos(node, true)
			assert.near(mobileX, node.posX, 1e-6)
			assert.truthy(mobileY < SkillTreeUiRules.MOBILE_DRAWER_TOP_Y)
			if node.posY < 0.5 then
				assert.near(pcY, 0.22, 1e-6)
				assert.near(mobileY, 0.18, 1e-6)
				seenTop = true
			else
				assert.near(pcY, 0.78, 1e-6)
				assert.near(mobileY, 0.66, 1e-6)
				seenBottom = true
			end
		end
		assert.truthy(seenTop and seenBottom)
		local spineX, spineY = SkillTreeUiRules.getLayoutPos({ posX = 0.3, posY = 0.5 }, true)
		assert.near(spineX, 0.3, 1e-6)
		assert.near(spineY, 0.43, 1e-6)
		local _, pcSpineY = SkillTreeUiRules.getLayoutPos({ posX = 0.3, posY = 0.5 }, false)
		assert.near(pcSpineY, 0.5, 1e-6)
		local _, fallbackY = SkillTreeUiRules.getLayoutPos({}, false)
		assert.near(fallbackY, 0.5, 1e-6)
	end)

	t.test("mobile constellation re-centers hubs and branches on the remapped rows", function()
		local hubs, segments = SkillTreeUiRules.buildConstellation(nodes, 12, { [13] = 2 }, true)
		assert.equal(#hubs, 7)
		for _, hub in hubs do
			assert.near(hub.posY, 0.43, 1e-6)
		end
		local branches = 0
		for _, segment in segments do
			if segment.kind == "Spine" then
				assert.near(segment.fromY, 0.43, 1e-6)
				assert.near(segment.toY, 0.43, 1e-6)
			else
				branches += 1
				assert.near(segment.fromY, 0.43, 1e-6)
				assert.truthy(segment.toY == 0.18 or segment.toY == 0.66)
			end
		end
		assert.equal(branches, 18)
		local _, pcSegments = SkillTreeUiRules.buildConstellation(nodes, 12, {}, false)
		for _, segment in pcSegments do
			assert.near(segment.fromY, 0.5, 1e-6)
		end
	end)

	t.test("resolveTotalEarnedPoints never reports 0 SP for Lv 1+ even on stale snapshots", function()
		assert.truthy(SkillTreeUiRules.resolveTotalEarnedPoints(1, 0, 0, data.hunterLevelsByLevel) >= 1)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(1, 0, 0, data.hunterLevelsByLevel), 1)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(1, 0, 0, {}), 1)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(7, 0, 0, nil), 7)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(5, 0, 0, data.hunterLevelsByLevel), 5)
		-- The server stays authoritative once SP exist or have been spent.
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(5, 2, 3, data.hunterLevelsByLevel), 5)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(5, 0, 4, data.hunterLevelsByLevel), 4)
		assert.equal(SkillTreeUiRules.resolveTotalEarnedPoints(20, 1, 0, data.hunterLevelsByLevel), 1)
		assert.truthy(SkillTreeUiRules.resolveTotalEarnedPoints(0 / 0, -5, 0 / 0, nil) >= 1)
	end)

	t.test("view model exposes draftRank separately from committedRank after +/-", function()
		local session = SkillTreeUiRules.createDraft(1, 1, {}, nodes, false, 13)
		local before = SkillTreeUiRules.getNodeViewModel(session, nodes, 13)
		assert.equal(before.draftRank, 0)
		assert.equal(before.committedRank, 0)
		assert.truthy(before.canIncrement)
		local raised = SkillTreeUiRules.increment(session, nodes, 13)
		local after = SkillTreeUiRules.getNodeViewModel(raised, nodes, 13)
		assert.equal(after.draftRank, 1)
		assert.equal(after.committedRank, 0)
		assert.equal(after.delta, 1)
		assert.falsy(after.canIncrement)
		assert.equal(SkillTreeUiRules.summarize(raised, nodes).freePoints, 0)
		local undone = SkillTreeUiRules.getNodeViewModel(SkillTreeUiRules.decrement(raised, nodes, 13), nodes, 13)
		assert.equal(undone.draftRank, 0)
		assert.equal(undone.delta, 0)
	end)

	t.test("spendable red-dot is false when points are gone or every unlocked node is maxed", function()
		assert.falsy(SkillTreeUiRules.hasSpendablePoints(99, 0, {}, nodes))
		assert.truthy(SkillTreeUiRules.hasSpendablePoints(1, 1, {}, nodes))

		local tierOneMax = { [13] = 10, [14] = 10 }
		assert.falsy(SkillTreeUiRules.hasSpendablePoints(4, 20, tierOneMax, nodes))
		assert.truthy(SkillTreeUiRules.hasSpendablePoints(5, 1, tierOneMax, nodes))

		local allMax: { [number]: number } = {}
		for _, node in data.skillNodeList do
			allMax[node.id] = node.maxRank
		end
		assert.falsy(SkillTreeUiRules.hasSpendablePoints(99, 40, allMax, nodes))

		local pricey = {
			[1] = {
				id = 1,
				valuePerRank = 0.1,
				maxRank = 5,
				unlockHunterLv = 1,
				baseCost = 3,
				costGrowth = 1,
				tier = 1,
				posX = 0.5,
				posY = 0.5,
			},
		}
		assert.falsy(SkillTreeUiRules.hasSpendablePoints(10, 2, {}, pricey))
		assert.truthy(SkillTreeUiRules.hasSpendablePoints(10, 3, {}, pricey))
		assert.falsy(SkillTreeUiRules.hasSpendablePoints(10, 3, { [1] = 5 }, pricey))
	end)

	t.test("builds 7-hub 18-node constellation with scrollbar-free horizontal canvas scaling", function()
		local hubs, segments = SkillTreeUiRules.buildConstellation(nodes, 75, {}, false)
		assert.equal(#hubs, 7)
		assert.equal(#data.skillNodeList, 18)
		local expectedLevels = { 1, 5, 10, 15, 35, 50, 75 }
		for i, hub in ipairs(hubs) do
			assert.equal(hub.unlockHunterLv, expectedLevels[i])
			assert.equal(hub.unlocked, true)
			assert.truthy(hub.posX > 0 and hub.posX < 1)
		end
		-- 6 spine segments + 18 branch segments = 24 segments
		assert.equal(#segments, 24)
		assert.equal(SkillTreeUiRules.SCROLL_BAR_THICKNESS, 0)
		assert.equal(SkillTreeUiRules.computeBoardCanvasScale(5, false), 1.0)
		assert.truthy(SkillTreeUiRules.computeBoardCanvasScale(7, false) > 1.2)
		assert.truthy(
			SkillTreeUiRules.computeBoardCanvasScale(7, true) > SkillTreeUiRules.computeBoardCanvasScale(7, false)
		)
	end)
end
