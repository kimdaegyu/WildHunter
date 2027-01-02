--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadTables()
	return {
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	}
end

return function(t: any)
	local assert = t.assert

	t.test("trims art fields and bounds lighting tiers", function()
		local tables = loadTables()
		for i, raw in { "-2", "8", "NaN", "2.9" } do
			local row = tables.dungeons[i]
			row.LightingTier = raw
			row.ArenaShape = " Octagon "
			row.FloorMatVariant = " Test "
			row.BridgeStyle = " Rope "
		end
		local floors = DungeonTableLoader.build(tables).floorList
		for i, tier in { 1, 3, 1, 2 } do
			assert.equal(floors[i].lightingTier, tier)
			assert.equal(floors[i].arenaShape, "Octagon")
			assert.equal(floors[i].floorMatVariant, "Test")
			assert.equal(floors[i].bridgeStyle, "Rope")
		end
	end)

	t.test("accepts the 9 telegraph shapes, rejects unknown ones, and parses damage states", function()
		local tables = loadTables()
		local shapes = {
			"Circle",
			"Cone",
			"Rect",
			"Line",
			"Donut",
			"Cross",
			"Star",
			"Pizza",
			"ExpandingJumpRing",
		}
		local template = tables.bossPatterns[1]
		local rows = {}
		for index, shape in shapes do
			local row = table.clone(template)
			row.Id = tostring(index)
			row.MonsterId = "900"
			row.PatternCode = "Shape" .. shape
			row.TelegraphShape = shape
			row.CastDamageState = "SuperArmorHard"
			row.ActiveDamageState = "NotAState"
			row.RecoveryDamageState = ""
			table.insert(rows, row)
		end
		local typo = table.clone(template)
		typo.Id = "100"
		typo.MonsterId = "900"
		typo.TelegraphShape = "Dount"
		table.insert(rows, typo)
		local blank = table.clone(template)
		blank.Id = "101"
		blank.MonsterId = "900"
		blank.TelegraphShape = ""
		table.insert(rows, blank)
		tables.bossPatterns = rows

		local patterns = DungeonTableLoader.build(tables).bossPatternsByMonsterId[900]
		assert.equal(#patterns, #shapes + 1)
		for index, shape in shapes do
			assert.equal(patterns[index].telegraphShape, shape)
			assert.equal(patterns[index].castDamageState, "SuperArmorHard")
			assert.equal(patterns[index].activeDamageState, nil)
			assert.equal(patterns[index].recoveryDamageState, nil)
		end
		assert.equal(patterns[#patterns].telegraphShape, "Cone")
	end)

	t.test("loads all 15 floors, AshWyvern parts, and patterns from the real sheets", function()
		local data = DungeonTableLoader.build(loadTables())
		assert.equal(data.scaleDownDelaySec, 10)
		assert.equal(data.dungeonSizeStuds, 500)
		assert.equal(#data.floorList, 15)

		local expected = {
			{ "Classic", "Circle", "TimberBridge", 1, "WH_ForestGrass" },
			{ "NarrowCenter", "Circle", "BambooBridge", 2, "WH_ForestGrass" },
			{ "WideCenter", "Octagon", "MossStoneBridge", 3, "WH_DeepForest" },
			{ "TwinBridge", "Circle", "RottedPlankBridge", 1, "WH_MireMoss" },
			{ "SteppingIsles", "SquareCourt", "SunkenStoneBridge", 2, "WH_MireMoss" },
			{ "RingSanctuary", "Octagon", "VineStoneBridge", 3, "WH_JungleRuins" },
			{ "ZigZagCauseway", "Circle", "RopeCanyonBridge", 1, "WH_CanyonSand" },
			{ "SunkenCourtyard", "SquareCourt", "SandstoneArchBridge", 2, "WH_CanyonSand" },
			{ "TwinBridge", "Octagon", "GoldenColosseumBridge", 3, "WH_GoldSandstone" },
			{ "PinchedGate", "Octagon", "IronChainBridge", 1, "WH_BasaltTile" },
			{ "ZigZagCauseway", "SquareCourt", "ObsidianForgeBridge", 2, "WH_BasaltTile" },
			{ "RingSanctuary", "Circle", "BoneChainBridge", 3, "WH_VolcanicCracks" },
			{ "SteppingIsles", "Circle", "IcePlankBridge", 1, "WH_SnowStuds" },
			{ "SunkenCourtyard", "SquareCourt", "CrystalArchBridge", 2, "WH_SnowStuds" },
			{ "PinchedGate", "Octagon", "RoyalCrystalBridge", 3, "WH_RoyalIceTile" },
		}
		for index, floorCfg in data.floorList do
			assert.equal(floorCfg.floor, index)
			assert.equal(floorCfg.originY, 0)
			assert.equal(floorCfg.entryMode, if index == 1 then "Solo" else "Party")
			assert.equal(floorCfg.bossArenaDiameter, 150)
			assert.equal(floorCfg.portalToBossDist, 180)
			local recommendedLv = { 1, 8, 14, 20, 26, 32, 38, 44, 50, 58, 66, 74, 82, 88, 94 }
			assert.equal(floorCfg.unlockHunterLv, recommendedLv[index])
			assert.equal(floorCfg.recommendedHunterLv, recommendedLv[index])
			assert.truthy(floorCfg.floorMaxItemLv >= 1)
			if index == 1 then
				assert.equal(floorCfg.floorMaxItemLv, 10)
				assert.equal(floorCfg.unlockEquipSlot, "Head")
			elseif index == 12 then
				assert.equal(floorCfg.unlockEquipSlot, "RingR")
			elseif index >= 13 then
				assert.equal(floorCfg.unlockEquipSlot, "")
			end
			assert.equal(floorCfg.maxPlayers, 4)
			assert.equal(floorCfg.mobRespawnSec, 0)
			local expectedBossId = 100 + index
			assert.equal(floorCfg.bossMonsterId, expectedBossId)
			local bossRow = data.monstersById[expectedBossId]
			assert.truthy(bossRow ~= nil and bossRow.isBoss, "missing boss row " .. tostring(expectedBossId))
			assert.truthy(
				#(data.bossPartsByMonsterId[expectedBossId] or {}) >= 1,
				"missing boss parts " .. tostring(expectedBossId)
			)
			assert.truthy(
				#(data.bossPatternsByMonsterId[expectedBossId] or {}) >= 3,
				"missing boss patterns " .. tostring(expectedBossId)
			)
			assert.equal(floorCfg.bossRespawnSec, 0)
			assert.equal(floorCfg.nameKey, "Dungeon.Floor" .. tostring(index) .. ".Name")
			assert.equal(floorCfg.hpMults[1], 1)
			assert.equal(floorCfg.hpMults[2], 1.7)
			assert.equal(floorCfg.hpMults[3], 2.4)
			assert.equal(floorCfg.hpMults[4], 3.2)
			assert.equal(data.floorsByNumber[index], floorCfg)
			local floorHex, pathHex, wallHex, waterHex, mountainHex
			if index <= 3 then
				floorHex, pathHex, wallHex, waterHex, mountainHex =
					"#49BA4E", "#C79B68", "#A9B4C2", "#38C6F4", "#3EA654"
			elseif index <= 6 then
				floorHex, pathHex, wallHex, waterHex, mountainHex =
					"#3E9958", "#8F7A54", "#84948C", "#2AA89A", "#2D6E4E"
			elseif index <= 9 then
				floorHex, pathHex, wallHex, waterHex, mountainHex =
					"#D9B468", "#B87A4B", "#B59876", "#3AB4D8", "#B86B43"
			elseif index <= 12 then
				floorHex, pathHex, wallHex, waterHex, mountainHex =
					"#4A4348", "#6E5852", "#5C545E", "#F06424", "#4A3432"
			else
				floorHex, pathHex, wallHex, waterHex, mountainHex =
					"#DCE8F5", "#9EC2E0", "#B2C6DB", "#60B4F0", "#8BAAC8"
			end
			assert.equal(floorCfg.floorColorHex, floorHex)
			assert.equal(floorCfg.pathAccentColorHex, pathHex)
			assert.equal(floorCfg.wallColorHex, wallHex)
			assert.equal(floorCfg.waterColorHex, waterHex)
			assert.equal(floorCfg.mountainColorHex, mountainHex)
			local row = expected[index]
			assert.equal(floorCfg.layoutVariant, row[1])
			assert.equal(floorCfg.arenaShape, row[2])
			assert.equal(floorCfg.bridgeStyle, row[3])
			assert.equal(floorCfg.lightingTier, row[4])
			assert.equal(floorCfg.floorMatVariant, row[5])
		end

		local floor1 = data.floorList[1]
		assert.equal(#floor1.mobPool, 3)
		assert.equal(floor1.mobPool[1].monsterId, 1)
		assert.equal(floor1.mobPool[1].count, 6)
		assert.equal(floor1.mobPool[2].monsterId, 2)
		assert.equal(floor1.mobPool[2].count, 6)
		assert.equal(floor1.mobPool[3].monsterId, 3)
		assert.equal(floor1.mobPool[3].count, 4)

		local floor3 = data.floorList[3]
		assert.equal(#floor3.mobPool, 3)
		assert.equal(floor3.mobPool[1].monsterId, 301)
		assert.equal(floor3.mobPool[1].count, 6)
		assert.equal(floor3.mobPool[2].monsterId, 302)
		assert.equal(floor3.mobPool[2].count, 6)
		assert.equal(floor3.mobPool[3].monsterId, 303)
		assert.equal(floor3.mobPool[3].count, 6)

		local floor6 = data.floorList[6]
		assert.equal(#floor6.mobPool, 3)
		assert.equal(floor6.mobPool[3].monsterId, 603)
		assert.equal(floor6.mobPool[3].count, 10)

		local moss = data.monstersById[1]
		assert.equal(moss.nameKey, "Monster.MossSlime.Name")
		assert.falsy(moss.isBoss)
		assert.falsy(moss.isElite)
		assert.equal(moss.baseHp, 113)
		assert.equal(moss.baseDamage, 8)
		assert.equal(moss.eggDropId, nil)
		assert.equal(moss.eggDropChance, 0)
		assert.equal(moss.prefabName, "Stage1/Normal1")
		-- Normal field monsters do not drop materials; only mid-bosses (Elites) and floor Bosses do.
		assert.equal(#moss.matDrops, 0)

		local fang = data.monstersById[2]
		assert.falsy(fang.isElite)
		assert.equal(#fang.matDrops, 0)

		local eliteMoss = data.monstersById[11]
		assert.equal(eliteMoss.isElite, true)
		assert.equal(#eliteMoss.matDrops, 2)
		assert.equal(eliteMoss.matDrops[1].itemId, 101)
		assert.equal(eliteMoss.matDrops[1].minCount, 2)
		assert.equal(eliteMoss.matDrops[1].maxCount, 4)
		assert.equal(eliteMoss.matDrops[1].chance, 1.0)
		assert.equal(eliteMoss.matDrops[2].itemId, 102)
		assert.equal(eliteMoss.matDrops[2].minCount, 1)
		assert.equal(eliteMoss.matDrops[2].maxCount, 2)
		assert.equal(eliteMoss.matDrops[2].chance, 0.65)

		local ash = data.monstersById[101]
		assert.equal(ash.nameKey, "Monster.AshWyvern.Name")
		assert.truthy(ash.isBoss)
		assert.equal(ash.baseHp, 4500)
		assert.equal(ash.baseDamage, 65)
		assert.equal(ash.hunterExp, 450)
		assert.equal(ash.stunThreshold, 250)
		assert.equal(ash.knockdownThreshold, 320)
		assert.equal(ash.eggDropId, 505)
		assert.equal(ash.eggDropChance, 1)
		assert.equal(ash.prefabName, "Stage1/Boss")
		assert.equal(#ash.matDrops, 3)
		assert.equal(ash.matDrops[1].itemId, 101)
		assert.equal(ash.matDrops[1].minCount, 5)
		assert.equal(ash.matDrops[1].maxCount, 8)
		assert.equal(ash.matDrops[1].chance, 1)
		assert.equal(ash.matDrops[2].itemId, 102)
		assert.equal(ash.matDrops[2].minCount, 3)
		assert.equal(ash.matDrops[2].maxCount, 5)
		assert.equal(ash.matDrops[2].chance, 0.9)
		assert.equal(ash.matDrops[3].itemId, 105)
		assert.equal(ash.matDrops[3].minCount, 1)
		assert.equal(ash.matDrops[3].maxCount, 2)
		assert.equal(ash.matDrops[3].chance, 0.65)

		local parts = data.bossPartsByMonsterId[101]
		assert.equal(#parts, 1)
		assert.equal(parts[1].breakPartId, "Tail")
		assert.equal(parts[1].hitZone, "Weak")
		assert.equal(parts[1].hitZoneMult, 1.45)
		assert.equal(parts[1].breakThresholdRatio, 0.17)
		assert.equal(parts[1].breakRewardItemId, 102)
		assert.equal(parts[1].breakRewardCount, 2)
		assert.equal(parts[1].brokenHitZoneMult, 1.1)
		assert.equal(parts[1].stunMult, nil)
		assert.equal(parts[1].knockdownMult, nil)
		assert.equal(parts[1].partBreakFlinchSec, 5.5)
		assert.equal(parts[1].breakFxStyle, "TailShackle")
		assert.equal(parts[1].breakRewardDrops, "102:2-2:1.0")
		assert.equal(data.bossPartsByMonsterId[1], nil)

		assert.equal(#data.bossPatternsByMonsterId[101], 5)
		local foxPatterns = data.bossPatternsByMonsterId[102]
		assert.equal(#foxPatterns, 6)
		assert.equal(foxPatterns[1].patternCode, "P002")
		assert.equal(foxPatterns[1].targetRule, "Farthest")
		assert.equal(foxPatterns[2].patternCode, "P015")
		assert.equal(foxPatterns[2].targetRule, "AllInArena")
		local wolfPatterns = data.bossPatternsByMonsterId[103]
		assert.equal(#wolfPatterns, 5)
		assert.equal(wolfPatterns[1].patternCode, "P047")
		assert.equal(wolfPatterns[1].castDamageState, "SuperArmorHard")
		assert.equal(wolfPatterns[1].recoveryDamageState, "GroggyExpose")
		local boarPatterns = data.bossPatternsByMonsterId[104]
		assert.equal(#boarPatterns, 5)
		assert.equal(boarPatterns[1].patternCode, "P023")
		local crocPatterns = data.bossPatternsByMonsterId[105]
		assert.equal(#crocPatterns, 5)
		assert.equal(crocPatterns[1].patternCode, "P042")
		assert.equal(crocPatterns[1].targetRule, "RandomSubTarget")
		local gorillaPatterns = data.bossPatternsByMonsterId[106]
		assert.equal(#gorillaPatterns, 5)
		assert.equal(gorillaPatterns[1].patternCode, "P056")
		local bullPatterns = data.bossPatternsByMonsterId[107]
		assert.equal(#bullPatterns, 5)
		assert.equal(bullPatterns[1].patternCode, "P058")
		local tigerPatterns = data.bossPatternsByMonsterId[108]
		assert.equal(#tigerPatterns, 6)
		assert.equal(tigerPatterns[1].patternCode, "P046")
		assert.equal(tigerPatterns[1].activeDamageState, "Reflect")
		assert.equal(tigerPatterns[2].patternCode, "P059")
		local lionPatterns = data.bossPatternsByMonsterId[109]
		assert.equal(#lionPatterns, 6)
		assert.equal(lionPatterns[1].patternCode, "P044")
		assert.equal(lionPatterns[1].targetRule, "Farthest")
		assert.equal(lionPatterns[2].patternCode, "P054")
		assert.equal(lionPatterns[2].targetRule, "RandomSubTarget")
		local rhinoPatterns = data.bossPatternsByMonsterId[110]
		assert.equal(#rhinoPatterns, 5)
		assert.equal(rhinoPatterns[1].patternCode, "P002_Magma")
		local bearPatterns = data.bossPatternsByMonsterId[111]
		assert.equal(#bearPatterns, 6)
		assert.equal(bearPatterns[1].patternCode, "P028")
		assert.equal(bearPatterns[2].patternCode, "P032")
		local dragonPatterns = data.bossPatternsByMonsterId[112]
		assert.equal(#dragonPatterns, 6)
		assert.equal(dragonPatterns[1].patternCode, "P034")
		assert.equal(dragonPatterns[2].patternCode, "P014")
		local bearB13Patterns = data.bossPatternsByMonsterId[113]
		assert.equal(#bearB13Patterns, 6)
		assert.equal(bearB13Patterns[1].patternCode, "P022")
		assert.equal(bearB13Patterns[2].patternCode, "P031")
		local mammothPatterns = data.bossPatternsByMonsterId[114]
		assert.equal(#mammothPatterns, 6)
		assert.equal(mammothPatterns[1].patternCode, "P006")
		assert.equal(mammothPatterns[2].patternCode, "P025")
		assert.equal(mammothPatterns[2].maxHpRatio, 0.2)
		local pomPatterns = data.bossPatternsByMonsterId[115]
		assert.equal(#pomPatterns, 6)
		assert.equal(pomPatterns[1].patternCode, "P035")
		assert.equal(pomPatterns[1].maxHpRatio, 0.3)
		assert.equal(pomPatterns[2].patternCode, "P044_Hyper")
		assert.equal(pomPatterns[1].recoveryDamageState, "GroggyExpose")
		assert.equal(pomPatterns[2].recoveryDamageState, "GroggyExpose")
		assert.equal(data.monstersById[114].prefabName, "Stage14/Boss")
		assert.equal(data.monstersById[114].eggDropId, 518)
		assert.equal(data.monstersById[115].prefabName, "Stage15/Boss")
		assert.equal(data.monstersById[115].eggDropId, 519)
		assert.equal(bearB13Patterns[1].weakenedByBrokenPart, "")
		assert.equal(bearB13Patterns[1].brokenDamageMult, 1)
		assert.equal(bearB13Patterns[1].brokenRangeMult, 1)
	end)

	t.test("defaults missing consts, skips malformed rows, and sorts floors", function()
		local data = DungeonTableLoader.build({
			consts = {
				{ Key = "HpScaleDownDelaySec", Value = "nope" },
			},
			dungeons = {
				{
					Floor = "3",
					NameKey = "Dungeon.Floor3.Name",
					UnlockHunterLv = "3",
					MaxPlayers = "4",
					MobPool = " 1:10 ; bad ; 2: ; :5 ; 0:4 ; -3:2 ; 3:0 ; 4:8 ",
					BossMonsterId = "101",
				},
				{
					Floor = "nope",
					NameKey = "Dungeon.Skip.Name",
				},
				{
					Floor = "1",
					NameKey = "Dungeon.Floor1.Name",
					UnlockHunterLv = "1",
					OriginY = "-123",
					EntryMode = "개인용",
					FloorColorHex = "nope",
					PathAccentColorHex = "",
					LayoutVariant = "Sideways",
					BossArenaDiameter = "80",
					PortalToBossDist = "40",
					MaxPlayers = "4",
					MobPool = "",
					MobRespawnSec = "5",
					BossMonsterId = "101",
					BossRespawnSec = "30",
					HpMult2P = "1.7",
					HpMult3P = "2.4",
					HpMult4P = "3.2",
				},
			},
			monsters = {
				{
					Id = "9",
					NameKey = "Monster.Partial.Name",
					IsBoss = "TRUE",
					BaseHP = "10",
					BaseDamage = "1",
					HunterExp = "2",
					StunThreshold = "3",
					KnockdownThreshold = "4",
					EggDropId = "",
					EggDropChance = "",
					MatDrops = "bad;0:1-1:1;4:0-2:0.5;5:4-2:0.4;6:1-2:1.4;7:2-2:-0.25;;8:1-3:0.5",
					PrefabName = "Mob_Partial",
				},
				{
					Id = "10",
					NameKey = "Monster.EmptyDrop.Name",
					IsBoss = "FALSE",
					BaseHP = "10",
					BaseDamage = "1",
					HunterExp = "2",
					StunThreshold = "0",
					KnockdownThreshold = "0",
					EggDropChance = "0",
					MatDrops = "",
					PrefabName = "Mob_EmptyDrop",
				},
				{
					Id = "11",
					NameKey = "Monster.MissingDrop.Name",
					IsBoss = "FALSE",
					BaseHP = "10",
					BaseDamage = "1",
					HunterExp = "2",
					StunThreshold = "0",
					KnockdownThreshold = "0",
					EggDropChance = "0",
					PrefabName = "Mob_MissingDrop",
				},
				{
					Id = "bad",
					NameKey = "Monster.Skip.Name",
				},
			},
			bossParts = {
				{
					MonsterId = "101",
					BreakPartId = "Horn",
					HitZone = "Weak",
					HitZoneMult = "1.5",
					BreakThresholdRatio = "0.22",
					BreakRewardItemId = "105",
					BreakRewardCount = "1",
				},
				{
					MonsterId = "101",
					BreakPartId = "Bad",
					HitZone = "Magic",
					HitZoneMult = "1",
					BreakThresholdRatio = "0.1",
					BreakRewardItemId = "1",
					BreakRewardCount = "1",
				},
			},
			bossPatterns = {
				{
					Id = "1",
					MonsterId = "101",
					PatternCode = "ClawSwipe",
					Weight = "35",
					MinRange = "0",
					MaxRange = "14",
					TelegraphSec = "0.5",
					HitStartSec = "0.5",
					HitEndSec = "0.72",
					RecoveryEndSec = "1.25",
					DamageMult = "1.2",
					TargetThreatWeight = "1.2",
					TargetDistWeight = "1.5",
					AnimClipName = "Boss_AshWyvern_ClawSwipe_01",
				},
				{
					Id = "2",
					MonsterId = "101",
					PatternCode = "",
					Weight = "1",
				},
			},
		})

		assert.equal(data.scaleDownDelaySec, 10)
		assert.equal(data.dungeonSizeStuds, 500)
		assert.equal(#data.floorList, 2)
		assert.equal(data.floorList[1].floor, 1)
		assert.equal(data.floorList[1].originY, 0)
		assert.equal(data.floorList[1].entryMode, "Solo")
		assert.equal(data.floorList[1].bossArenaDiameter, 80)
		assert.equal(data.floorList[1].portalToBossDist, 40)
		assert.equal(data.floorList[1].arenaShape, "Circle")
		assert.equal(data.floorList[1].bridgeStyle, "TimberBridge")
		assert.equal(data.floorList[1].lightingTier, 1)
		assert.equal(data.floorList[1].floorMatVariant, "WildHunterLegoStuds")
		assert.equal(data.floorList[1].layoutVariant, "Classic")
		assert.equal(data.floorList[1].floorColorHex, "#49BA4E")
		assert.equal(data.floorList[1].pathAccentColorHex, "#C79B68")
		assert.equal(data.floorList[1].wallColorHex, "#A9B4C2")
		assert.equal(data.floorList[1].waterColorHex, "#38C6F4")
		assert.equal(data.floorList[1].mountainColorHex, "#3EA654")
		assert.equal(data.floorList[2].layoutVariant, "Classic")
		assert.equal(data.floorList[2].floorColorHex, "#49BA4E")
		assert.equal(#data.floorList[1].mobPool, 0)
		assert.equal(#data.floorList[1].lanePacks, 0)
		assert.equal(#data.floorList[1].sideFeatures, 0)
		assert.equal(#data.floorList[2].lanePacks, 0)
		assert.equal(data.packTriggerRadiusStuds, 95)
		assert.equal(data.packSleepRadiusStuds, 165)
		assert.equal(data.bossClearReturnDelaySec, 10)
		assert.equal(data.eliteEquipDropCount, 1)
		assert.equal(data.buffShrineDurationSec, 60)
		assert.equal(data.buffShrineAtkBonus, 0.25)
		assert.equal(data.buffShrineMoveSpeedBonus, 0.2)
		assert.falsy(data.monstersById[9].isElite)
		assert.equal(data.floorList[2].floor, 3)
		assert.equal(data.floorList[2].originY, 0)
		assert.equal(data.floorList[2].entryMode, "Party")
		assert.equal(data.floorList[2].bossArenaDiameter, 200)
		assert.equal(data.floorList[2].portalToBossDist, 180)
		assert.equal(#data.floorList[2].mobPool, 2)
		assert.equal(data.floorList[2].mobPool[1].monsterId, 1)
		assert.equal(data.floorList[2].mobPool[1].count, 10)
		assert.equal(data.floorList[2].mobPool[2].monsterId, 4)
		assert.equal(data.floorList[2].mobPool[2].count, 8)
		assert.equal(data.floorList[2].hpMults[1], 1)
		assert.equal(data.floorList[2].hpMults[2], 1)
		assert.equal(data.floorList[2].mobRespawnSec, 0)
		assert.equal(data.monstersById[9].eggDropId, nil)
		assert.equal(data.monstersById[9].eggDropChance, 0)
		assert.truthy(data.monstersById[9].isBoss)
		assert.equal(#data.monstersById[9].matDrops, 3)
		assert.equal(data.monstersById[9].matDrops[1].itemId, 6)
		assert.equal(data.monstersById[9].matDrops[1].minCount, 1)
		assert.equal(data.monstersById[9].matDrops[1].maxCount, 2)
		assert.equal(data.monstersById[9].matDrops[1].chance, 1)
		assert.equal(data.monstersById[9].matDrops[2].itemId, 7)
		assert.equal(data.monstersById[9].matDrops[2].minCount, 2)
		assert.equal(data.monstersById[9].matDrops[2].maxCount, 2)
		assert.equal(data.monstersById[9].matDrops[2].chance, 0)
		assert.equal(data.monstersById[9].matDrops[3].itemId, 8)
		assert.equal(data.monstersById[9].matDrops[3].minCount, 1)
		assert.equal(data.monstersById[9].matDrops[3].maxCount, 3)
		assert.equal(data.monstersById[9].matDrops[3].chance, 0.5)
		assert.equal(#data.monstersById[10].matDrops, 0)
		assert.equal(#data.monstersById[11].matDrops, 0)
		assert.equal(#data.bossPartsByMonsterId[101], 1)
		assert.equal(data.bossPartsByMonsterId[101][1].breakPartId, "Horn")
		assert.equal(data.bossPartsByMonsterId[101][1].brokenHitZoneMult, 1.5)
		assert.equal(data.bossPartsByMonsterId[101][1].stunMult, nil)
		assert.equal(data.bossPartsByMonsterId[101][1].knockdownMult, nil)
		assert.equal(data.bossPartsByMonsterId[101][1].partBreakFlinchSec, 0)
		assert.equal(data.bossPartsByMonsterId[101][1].breakFxStyle, "None")
		assert.equal(data.bossPartsByMonsterId[101][1].breakRewardDrops, "")
		assert.equal(#data.bossPatternsByMonsterId[101], 1)
		assert.equal(data.bossPatternsByMonsterId[101][1].patternCode, "ClawSwipe")
		assert.equal(data.bossPatternsByMonsterId[101][1].requiredBrokenPart, "")
		assert.equal(data.bossPatternsByMonsterId[101][1].weakenedByBrokenPart, "")
		assert.equal(data.bossPatternsByMonsterId[101][1].brokenDamageMult, 1)
		assert.equal(data.bossPatternsByMonsterId[101][1].brokenRangeMult, 1)
	end)

	t.test("loads lane packs, side features, elites, and pack consts", function()
		local data = DungeonTableLoader.build(loadTables())
		assert.equal(data.packTriggerRadiusStuds, 95)
		assert.equal(data.packSleepRadiusStuds, 165)
		assert.equal(data.bossClearReturnDelaySec, 10)
		assert.equal(data.eliteEquipDropCount, 1)
		assert.equal(data.buffShrineDurationSec, 60)
		assert.near(data.buffShrineAtkBonus, 0.25, 1e-9)
		assert.near(data.buffShrineMoveSpeedBonus, 0.2, 1e-9)
		assert.falsy(data.monstersById[1].isElite)
		assert.falsy(data.monstersById[101].isElite)
		assert.equal(data.monstersById[101].aggroRadius, 48)

		local moss = data.monstersById[11]
		assert.truthy(moss.isElite)
		assert.equal(moss.baseHp, 810)
		assert.equal(moss.nameKey, "Monster.EliteMossSlime.Name")
		assert.equal(moss.prefabName, "Stage1/Normal1")
		assert.equal(moss.aggroRadius, 55)
		assert.equal(data.monstersById[12].baseHp, 810)
		assert.equal(data.monstersById[12].prefabName, "Stage1/Normal2")
		assert.truthy(data.monstersById[12].isElite)
		assert.equal(data.monstersById[13].baseHp, 810)
		assert.equal(data.monstersById[13].prefabName, "Stage1/Normal3")
		assert.equal(data.monstersById[13].aggroRadius, 60)
		assert.truthy(data.monstersById[13].isElite)

		local function packsOn(floorCfg, lane: string)
			local list = {}
			for _, pack in floorCfg.lanePacks do
				if pack.lane == lane then
					table.insert(list, pack)
				end
			end
			return list
		end

		local function hasSpawn(pack, monsterId: number): boolean
			for _, entry in pack.spawns do
				if entry.monsterId == monsterId then
					return true
				end
			end
			return false
		end

		for _, floorCfg in data.floorList do
			assert.equal(floorCfg.mobRespawnSec, 0)
			assert.equal(floorCfg.bossRespawnSec, 0)
			assert.equal(#floorCfg.sideFeatures, 2)
			assert.equal(floorCfg.sideFeatures[1].lane, "Left")
			assert.equal(floorCfg.sideFeatures[1].kind, "Elite")
			assert.equal(floorCfg.sideFeatures[1].pathT, 0.5)
			assert.equal(floorCfg.sideFeatures[2].lane, "Right")
			assert.equal(floorCfg.sideFeatures[2].kind, "BuffShrine")
			assert.equal(floorCfg.sideFeatures[2].pathT, 0.5)

			local center = packsOn(floorCfg, "Center")
			local left = packsOn(floorCfg, "Left")
			local right = packsOn(floorCfg, "Right")
			local packCounts: { [number]: { number } } = {
				[1] = { 3, 4, 4 },
				[2] = { 2, 4, 5 },
				[3] = { 4, 4, 3 },
				[4] = { 2, 5, 4 },
				[5] = { 3, 3, 5 },
				[6] = { 4, 3, 4 },
				[7] = { 3, 5, 3 },
				[8] = { 2, 5, 4 },
				[9] = { 4, 4, 4 },
				[10] = { 3, 4, 4 },
				[11] = { 2, 4, 5 },
				[12] = { 4, 3, 5 },
				[13] = { 3, 5, 3 },
				[14] = { 4, 4, 3 },
				[15] = { 4, 4, 4 },
			}
			local expectedPacks = packCounts[floorCfg.floor]
			assert.equal(#center, expectedPacks[1])
			assert.equal(#left, expectedPacks[2])
			assert.equal(#right, expectedPacks[3])
			assert.truthy(center[1].pathT ~= nil)
			assert.truthy(left[1].pathT ~= nil)
			assert.equal(left[1].order, 1)
			assert.equal(left[#left].order, #left)
			for _, pack in center do
				for _, entry in pack.spawns do
					local mob = data.monstersById[entry.monsterId]
					assert.falsy(mob ~= nil and mob.isElite)
				end
			end
			for _, pack in right do
				for _, entry in pack.spawns do
					local mob = data.monstersById[entry.monsterId]
					assert.falsy(mob ~= nil and mob.isElite)
				end
			end

			local eliteByFloor: { [number]: number } = {
				[1] = 11,
				[2] = 211,
				[3] = 311,
				[4] = 411,
				[5] = 511,
				[6] = 611,
				[7] = 711,
				[8] = 811,
				[9] = 911,
				[10] = 1011,
				[11] = 1111,
				[12] = 1211,
				[13] = 1311,
				[14] = 1411,
				[15] = 1511,
			}
			local eliteId = eliteByFloor[floorCfg.floor] or 13
			local elitePack = nil
			for _, pack in left do
				if hasSpawn(pack, eliteId) then
					elitePack = pack
				end
			end
			assert.truthy(elitePack ~= nil)
			local eliteCount = 0
			for _, entry in elitePack.spawns do
				if entry.monsterId == eliteId then
					eliteCount = entry.count
				end
			end
			assert.equal(eliteCount, 1)
		end

		for stage = 1, 15 do
			local stageFloor = data.floorList[stage]
			local seenPrefabs: { [string]: boolean } = {}
			for _, pack in stageFloor.lanePacks do
				for _, entry in pack.spawns do
					local monster = data.monstersById[entry.monsterId]
					assert.truthy(monster ~= nil, "missing monster " .. tostring(entry.monsterId))
					assert.truthy(
						string.sub(monster.prefabName, 1, #("Stage" .. stage .. "/")) == "Stage" .. stage .. "/",
						"floor " .. stage .. " unexpected prefab " .. monster.prefabName
					)
					seenPrefabs[monster.prefabName] = true
				end
			end
			for n = 1, 3 do
				local expectedPrefab = "Stage" .. stage .. "/Normal" .. n
				assert.truthy(seenPrefabs[expectedPrefab], "floor " .. stage .. " missing " .. expectedPrefab)
			end
		end

		local floorOneLeft = packsOn(data.floorList[1], "Left")
		assert.equal(floorOneLeft[3].spawns[1].monsterId, 11)
		assert.equal(floorOneLeft[3].spawns[2].monsterId, 1)
		assert.equal(floorOneLeft[3].spawns[2].count, 3)
		assert.equal(data.floorList[1].mobPool[1].monsterId, 1)
		assert.equal(data.floorList[1].mobPool[1].count, 6)
		assert.equal(data.floorList[3].mobPool[1].monsterId, 301)
		assert.equal(data.floorList[3].mobPool[2].count, 6)
		assert.equal(#data.floorList[6].mobPool, 3)
		assert.equal(data.floorList[6].mobPool[3].monsterId, 603)
		assert.equal(data.floorList[6].mobPool[3].count, 10)
	end)

	t.test("skips malformed pack segments and clamps pathT", function()
		local parsed = DungeonTableLoader.build({
			consts = {
				{ Key = "MobPackTriggerRadiusStuds", Value = "nope" },
			},
			dungeons = {
				{
					Floor = "4",
					NameKey = "Dungeon.Floor4.Name",
					UnlockHunterLv = "1",
					MaxPlayers = "4",
					BossMonsterId = "1",
					CenterPacks = "1:6@0.22; bad ; 2:4,3:2@0.5 ; 1:1@0.01 ; 9:0 ; 3:1@nope",
					LeftPacks = "1:2;2:2",
					RightPacks = "",
					SideFeatures = "Left:Elite;Right:BuffShrine@1.4;NoLane:Elite@0.2;Left:@0.2;Center:Shrine@-0.2",
				},
			},
			monsters = {
				{
					Id = "1",
					NameKey = "Monster.Test.Name",
					PrefabName = "Stage1/Normal1",
					BaseHP = "10",
					BaseDamage = "1",
					HunterExp = "1",
					StunThreshold = "0",
					KnockdownThreshold = "0",
				},
			},
			bossParts = {},
			bossPatterns = {},
		})
		assert.equal(parsed.packTriggerRadiusStuds, 95)
		assert.falsy(parsed.monstersById[1].isElite)
		local floorCfg = parsed.floorList[1]
		local center = {}
		local left = {}
		for _, pack in floorCfg.lanePacks do
			if pack.lane == "Center" then
				table.insert(center, pack)
			elseif pack.lane == "Left" then
				table.insert(left, pack)
			end
		end
		assert.equal(#center, 3)
		assert.near(center[1].pathT, 0.22, 1e-9)
		assert.equal(center[1].spawns[1].count, 6)
		assert.equal(#center[2].spawns, 2)
		assert.equal(center[2].pathT, 0.5)
		assert.equal(center[3].pathT, 0.05)
		assert.equal(#left, 2)
		assert.equal(left[1].pathT, nil)
		assert.equal(left[2].order, 2)
		assert.equal(#floorCfg.sideFeatures, 3)
		assert.equal(floorCfg.sideFeatures[1].lane, "Left")
		assert.equal(floorCfg.sideFeatures[1].kind, "Elite")
		assert.equal(floorCfg.sideFeatures[1].pathT, 0.5)
		assert.equal(floorCfg.sideFeatures[2].kind, "BuffShrine")
		assert.equal(floorCfg.sideFeatures[2].pathT, 1)
		assert.equal(floorCfg.sideFeatures[3].lane, "Center")
		assert.equal(floorCfg.sideFeatures[3].kind, "Shrine")
		assert.equal(floorCfg.sideFeatures[3].pathT, 0)
	end)

	t.test("loaded mob weapon profiles keep clips, full shot paths, ranges and radius", function()
		local tables = loadTables()
		tables.mobWeapons = readRows("MobWeaponDataSheet.txt")
		tables.monsters = readRows("MonsterDataSheet.txt")
		local data = DungeonTableLoader.build(tables)
		local hammer = DungeonTableLoader.resolveMobCombatProfile(data.monstersById[2], data.mobWeaponsById)
		assert.equal(hammer.weaponId, 2)
		assert.equal(hammer.weaponPrefabName, "DumbbellHammer")
		assert.equal(hammer.attackAnimClip, "Mob_R15_Attack_Slam")
		assert.equal(hammer.attackRange, 6.5)
		assert.equal(hammer.hitRadius, 4)
		assert.equal(hammer.hitTimingSec, 0.46)

		local wandMonster = data.monstersById[3]
		local wand = DungeonTableLoader.resolveMobCombatProfile(wandMonster, data.mobWeaponsById)
		assert.equal(wand.weaponId, 3)
		assert.equal(wand.weaponPrefabName, "ProteinWand")
		assert.equal(wand.attackMode, "Projectile")
		assert.equal(wand.projectilePrefabName, "MonsterWeapon/ShotProtein")
		assert.equal(wand.attackAnimClip, "Mob_R15_Attack_Ranged")
		assert.equal(wand.attackRange, 26)
		assert.equal(wand.hitRadius, 1.8)

		local kettle = data.mobWeaponsById[4]
		assert.equal(kettle.attackMode, "Lob")
		assert.equal(kettle.projectilePrefabName, "MonsterWeapon/ShotKettlebell")
		assert.equal(kettle.attackAnimClip, "Mob_R15_Attack_Throw")
		assert.equal(kettle.attackRange, 28)
		assert.equal(kettle.hitRadius, 5)

		local spear = data.mobWeaponsById[5]
		assert.equal(spear.attackAnimClip, "Mob_R15_Attack_Thrust")
		assert.equal(spear.attackRange, 11)
		assert.equal(spear.hitRadius, 2)

		local crossbow = data.mobWeaponsById[6]
		assert.equal(crossbow.attackMode, "Projectile")
		assert.equal(crossbow.projectilePrefabName, "MonsterWeapon/ShotBolt")
		assert.equal(crossbow.attackAnimClip, "Mob_R15_Attack_Shoot")
		assert.equal(crossbow.attackRange, 32)
		assert.equal(crossbow.hitRadius, 1)

		local charge = data.mobWeaponsById[7]
		assert.equal(charge.attackAnimClip, "Mob_R15_Attack_Charge")
		assert.equal(charge.prefabName, "BarbellSpear")
		assert.equal(charge.attackRange, 11)
		assert.equal(charge.hitRadius, 2)
	end)
end
