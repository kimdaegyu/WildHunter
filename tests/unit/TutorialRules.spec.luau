--!strict

local fs = require("@lune/fs")

local BossScaleRules = require("../../src/ReplicatedStorage/Shared/Rules/BossScaleRules")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")
local PrefabContractRules = require("../../src/ReplicatedStorage/Shared/Rules/PrefabContractRules")
local TutorialRules = require("../../src/ReplicatedStorage/Shared/Rules/TutorialRules")

local function readRows(sheetName: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. sheetName .. ".txt"))
end

local function insideSquare(x: number, z: number, half: number): boolean
	return math.abs(x) <= half and math.abs(z) <= half
end

return function(t: any)
	local assert = t.assert

	t.test("200 walkable square contains the spawn, the boss, and the arena", function()
		local layout = TutorialRules.computeLayout(-500)
		local half = layout.walkableSizeStuds * 0.5
		assert.equal(layout.walkableSizeStuds, 200)
		assert.equal(half, 100)
		assert.equal(layout.originY, -500)
		assert.equal(layout.bossArenaRadius, 62)
		assert.truthy(insideSquare(layout.playerSpawn.x, layout.playerSpawn.z, half))
		assert.truthy(insideSquare(layout.bossSpawn.x, layout.bossSpawn.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x - layout.bossArenaRadius, layout.bossArenaCenter.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x + layout.bossArenaRadius, layout.bossArenaCenter.z, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x, layout.bossArenaCenter.z - layout.bossArenaRadius, half))
		assert.truthy(insideSquare(layout.bossArenaCenter.x, layout.bossArenaCenter.z + layout.bossArenaRadius, half))
		assert.equal(layout.playerSpawn.x, 0)
		assert.equal(layout.playerSpawn.y, -496)
		assert.equal(layout.playerSpawn.z, 54)
		assert.equal(layout.bossSpawn.z, -36)
		assert.equal(layout.bossArenaCenter.z, -24)
		assert.equal(layout.guaranteedCageEggId, 504)
		assert.equal(layout.bossHpMult, 0.35)
		assert.equal(layout.bossDamageMult, 0.45)
	end)

	t.test("player spawn stands in front of the south gate and outside the arena", function()
		local floorLayout = TutorialRules.toFloorLayout(0)
		local tutorial = TutorialRules.computeLayout(0)
		assert.equal(#floorLayout.bossDoorways, 1)
		assert.equal(floorLayout.bossDoorways[1].id, "South")
		assert.near(floorLayout.bossDoorways[1].angleRad, math.pi * 0.5, 1e-9)
		assert.equal(floorLayout.bossDoorways[1].widthStuds, 20)
		assert.equal(floorLayout.floor, 1)
		assert.equal(floorLayout.sizeStuds, 200)
		assert.equal(floorLayout.dungeonEntrance.z, 54)
		assert.equal(floorLayout.bossEntrance.z, 50)
		assert.equal(floorLayout.bossGatePos.z, 38)
		assert.equal(floorLayout.bossSpawn.z, -36)
		assert.truthy(tutorial.playerSpawn.z > tutorial.bossGatePos.z)
		assert.falsy(DungeonLayoutRules.isInsideBossArena(tutorial.playerSpawn.x, tutorial.playerSpawn.z, floorLayout))
		local gateDistance = tutorial.playerSpawn.z - tutorial.bossGatePos.z
		assert.equal(gateDistance, 16)
	end)

	t.test("new profiles enter, completed profiles skip, and progressed legacy saves skip", function()
		assert.equal(TutorialRules.shouldEnterTutorial(false, 0, 0, 0, false), true)
		assert.equal(TutorialRules.shouldEnterTutorial(false, 4, 2, 1, true), true)
		assert.equal(TutorialRules.shouldEnterTutorial(true, 0, 0, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 0, false), true)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 1, 0, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 1, 0, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 1, false), false)
		assert.equal(TutorialRules.shouldEnterTutorial(nil, 0, 0, 0, true), false)
	end)

	t.test("resolveBossMonsterId selects Buff Chick (100) for tutorial and preserves floor boss otherwise", function()
		assert.equal(TutorialRules.BOSS_MONSTER_ID, 100)
		assert.equal(TutorialRules.resolveBossMonsterId(true, 101, true), 100)
		assert.equal(TutorialRules.resolveBossMonsterId(true, 101, false), 101)
		assert.equal(TutorialRules.resolveBossMonsterId(false, 101, true), 101)
		assert.equal(TutorialRules.resolveBossMonsterId(nil, 101, true), 101)
		assert.equal(PrefabContractRules.inferCategory("Tutorial/Boss"), "Boss")
	end)

	t.test("serialized tables define TutorialBoss (Id=100, Tutorial/Boss) with Tail break and 4 patterns", function()
		local data = DungeonTableLoader.build({
			consts = readRows("ConstDataSheet"),
			dungeons = readRows("DungeonDataSheet"),
			monsters = readRows("MonsterDataSheet"),
			bossParts = readRows("BossPartDataSheet"),
			bossPatterns = readRows("BossPatternDataSheet"),
			mobWeapons = readRows("MobWeaponDataSheet"),
		})
		local chick = data.monstersById[100]
		assert.truthy(chick ~= nil)
		assert.equal(chick.isBoss, true)
		assert.equal(chick.nameKey, "Monster.BuffChick.Name")
		assert.equal(chick.prefabName, "Tutorial/Boss")
		local parts = data.bossPartsByMonsterId[100]
		assert.truthy(parts ~= nil and #parts == 1)
		assert.equal(parts[1].breakPartId, "Tail")
		local patterns = data.bossPatternsByMonsterId[100]
		assert.truthy(patterns ~= nil and #patterns == 6)
	end)

	t.test("tutorial Buff Chick cage (504) always tames as Common (Grade 1) with minimum pen scale", function()
		local eggRows = readRows("EggDataSheet")
		local gradeRows = readRows("GradeDataSheet")
		local monsterRows = readRows("MonsterDataSheet")
		local config = IdleSessionDomain.buildConfig({
			consts = readRows("ConstDataSheet"),
			grades = gradeRows,
			monsters = monsterRows,
			eggs = eggRows,
			facilities = readRows("FacilityUpgradeDataSheet"),
		})

		local chickEggRow: { [string]: string }? = nil
		for _, row in eggRows do
			if tonumber(row.Id) == TutorialRules.GUARANTEED_CAGE_EGG_ID then
				chickEggRow = row
				break
			end
		end
		assert.truthy(chickEggRow ~= nil)
		assert.equal((chickEggRow :: { [string]: string }).GradeId, "1")
		assert.equal((chickEggRow :: { [string]: string }).MonsterWeights, "100:100")
		assert.equal((chickEggRow :: { [string]: string }).MonsterGradeWeights, "1:100")

		local chickBodyScale = 0
		for _, row in monsterRows do
			if tonumber(row.Id) == TutorialRules.BOSS_MONSTER_ID then
				chickBodyScale = tonumber(row.PenBodyScale) or 0
				break
			end
		end
		local gradeScales: { [number]: number } = {}
		local minPenScale = math.huge
		for _, row in gradeRows do
			local gradeId = tonumber(row.Id)
			if gradeId ~= nil then
				local scale = BossScaleRules.pen(true, row.PenBossScale, chickBodyScale)
				gradeScales[gradeId] = scale
				if scale < minPenScale then
					minPenScale = scale
				end
			end
		end

		for index, rollValue in { 0, 0.5, 0.999999 } do
			local rng = function(): number
				return rollValue
			end
			local rolledGrade = IdleSessionDomain.rollCageGrade(TutorialRules.GUARANTEED_CAGE_EGG_ID, config, rng)
			assert.equal(rolledGrade, 1)

			local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
			local carryOk, carryingOrReason = IdleSessionDomain.startCarryCage(
				profile,
				config,
				"tut-cage-" .. tostring(index),
				TutorialRules.GUARANTEED_CAGE_EGG_ID,
				1000,
				1,
				rolledGrade
			)
			assert.equal(carryOk, true)
			local carrying = carryingOrReason :: DataConfig.PlayerProfile
			assert.equal((carrying.carryingCage :: DataConfig.ProfileCarriedCage).rolledGradeId, 1)

			local placeOk, placedOrReason = IdleSessionDomain.placeCarriedCageInPen(carrying, config, 1000)
			assert.equal(placeOk, true)
			local placed = placedOrReason :: DataConfig.PlayerProfile
			assert.equal(placed.penEggs[1].rolledGradeId, 1)

			local hatchOk, _, monster = IdleSessionDomain.hatchEgg(
				placed,
				config,
				placed.penEggs[1].uid,
				"Pen",
				"tut-chick-" .. tostring(index),
				placed.penEggs[1].hatchReadyAt,
				rng
			)
			assert.equal(hatchOk, true)
			assert.truthy(monster ~= nil)
			local hatched = monster :: any
			assert.equal(hatched.monsterId, TutorialRules.BOSS_MONSTER_ID)
			assert.equal(hatched.gradeId, 1)
			assert.near(gradeScales[hatched.gradeId], minPenScale, 1e-6)
			assert.near(gradeScales[hatched.gradeId], 0.45, 1e-6)
		end

		-- Legacy unrolled cage 504 still hatches as Grade 1 across extreme RNG values.
		local legacyProfile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local legacyPlaceOk, legacyPlacedOrReason = IdleSessionDomain.placeEgg(
			legacyProfile,
			config,
			TutorialRules.GUARANTEED_CAGE_EGG_ID,
			"legacy-tut-504",
			2000
		)
		assert.equal(legacyPlaceOk, true)
		local legacyPlaced = legacyPlacedOrReason :: DataConfig.PlayerProfile
		local legacyHatchOk, _, legacyMonster = IdleSessionDomain.hatchEgg(
			legacyPlaced,
			config,
			"legacy-tut-504",
			"Pen",
			"legacy-chick",
			legacyPlaced.penEggs[1].hatchReadyAt,
			function()
				return 0.999999
			end
		)
		assert.equal(legacyHatchOk, true)
		assert.equal((legacyMonster :: any).monsterId, TutorialRules.BOSS_MONSTER_ID)
		assert.equal((legacyMonster :: any).gradeId, 1)
	end)
end
