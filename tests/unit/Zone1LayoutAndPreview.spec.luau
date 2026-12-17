--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local BossDropPreviewRules = require("../../src/ReplicatedStorage/Shared/Rules/BossDropPreviewRules")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonRuntimeDomain = require("../../src/ServerScriptService/Server/Domain/DungeonRuntimeDomain")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"

local function readRows(fileName: string): { { [string]: string } }
	local content = fs.readFile(TABLE_ROOT .. fileName) :: string
	return CsvParser.parseRows(content)
end

local function loadData()
	return DungeonTableLoader.build({
		consts = readRows("ConstDataSheet.txt"),
		dungeons = readRows("DungeonDataSheet.txt"),
		monsters = readRows("MonsterDataSheet.txt"),
		bossParts = readRows("BossPartDataSheet.txt"),
		bossPatterns = readRows("BossPatternDataSheet.txt"),
	})
end

local function labelsFrom(fileName: string): { [number]: BossDropPreviewRules.DropLabel }
	local labels: { [number]: BossDropPreviewRules.DropLabel } = {}
	for _, row in readRows(fileName) do
		local id = tonumber(row.Id)
		local gradeId = tonumber(row.GradeId)
		if id ~= nil and gradeId ~= nil and type(row.NameKey) == "string" then
			labels[id] = { nameKey = row.NameKey, gradeId = gradeId }
		end
	end
	return labels
end

local function accessoryRows(): { BossDropPreviewRules.AccessoryRowInput }
	local rows: { BossDropPreviewRules.AccessoryRowInput } = {}
	for _, row in readRows("AccessoryDataSheet.txt") do
		local id = tonumber(row.Id)
		local sourceBossId = tonumber(row.SourceBossId)
		local dropWeight = tonumber(row.DropWeight)
		if id ~= nil and sourceBossId ~= nil and type(row.NameKey) == "string" and type(row.Slot) == "string" then
			table.insert(rows, {
				id = id,
				slot = row.Slot,
				nameKey = row.NameKey,
				sourceBossId = sourceBossId,
				dropWeight = if dropWeight ~= nil then dropWeight else 0,
			})
		end
	end
	return rows
end

local function zeroRng(): number
	return 0
end

return function(t: any)
	local assert = t.assert
	local data = loadData()
	local floorCfg = table.clone(data.floorsByNumber[1])
	floorCfg.lanePacks = {}
	floorCfg.mobRespawnSec = 5
	local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500)

	t.test("B1F keeps the existing anchors and adds the four official zones", function()
		assert.equal(layout.bossArenaCenter.x, 0)
		assert.equal(layout.bossArenaCenter.y, -500)
		assert.equal(layout.bossArenaCenter.z, -84)
		assert.equal(layout.bossArenaRadius, 100)
		assert.equal(layout.dungeonEntrance.x, 0)
		assert.equal(layout.dungeonEntrance.y, -496)
		assert.equal(layout.dungeonEntrance.z, 210)
		assert.equal(layout.bossEntrance.x, 0)
		assert.equal(layout.bossEntrance.y, -496)
		assert.equal(layout.bossEntrance.z, 30)
		assert.equal(layout.bossSpawn.x, 0)
		assert.equal(layout.bossSpawn.y, -496)
		assert.equal(layout.bossSpawn.z, -98)

		assert.equal(layout.warpSafeRadius, 22)
		assert.equal(layout.bossEntranceSafeRadius, 18)
		assert.deepEqual(layout.fieldHuntZone, { minX = -150, maxX = 150, minZ = 56, maxZ = 180 })
		assert.equal(layout.bossGatePos.x, 0)
		assert.equal(layout.bossGatePos.y, -500)
		assert.equal(layout.bossGatePos.z, 18)
		assert.equal(layout.bossInfoSignPos.x, -14)
		assert.equal(layout.bossInfoSignPos.y, -500)
		assert.equal(layout.bossInfoSignPos.z, 28)
		assert.equal(layout.guidePathStart.z, 192)
		assert.equal(layout.guidePathEnd.z, 42)
	end)

	t.test("classifyZone follows arena, warp, entrance, then field priority", function()
		assert.equal(DungeonLayoutRules.classifyZone(0, 210, layout), "WarpArrival")
		assert.equal(DungeonLayoutRules.classifyZone(0, 120, layout), "FieldHunting")
		assert.equal(DungeonLayoutRules.classifyZone(0, 30, layout), "BossEntrance")
		assert.equal(DungeonLayoutRules.classifyZone(layout.bossSpawn.x, layout.bossSpawn.z, layout), "BossArena")
		assert.equal(
			DungeonLayoutRules.classifyZone(layout.bossInfoSignPos.x, layout.bossInfoSignPos.z, layout),
			"BossEntrance"
		)
		assert.truthy(
			DungeonLayoutRules.isSafeFromFieldMobs(layout.bossInfoSignPos.x, layout.bossInfoSignPos.z, layout)
		)
		assert.falsy(DungeonLayoutRules.isInsideBossArena(0, 30, layout))
		assert.truthy(DungeonLayoutRules.isSafeFromFieldMobs(0, 30, layout))

		-- The entrance circle kisses the arena; arena wins and the entrance query is clipped.
		assert.equal(DungeonLayoutRules.classifyZone(0, -50, layout), "BossArena")
		assert.falsy(DungeonLayoutRules.isInBossEntranceZone(0, -50, layout))
		assert.equal(DungeonLayoutRules.classifyZone(0, 240, layout), "DeckPerimeter")
	end)

	t.test("zone queries reject NaN and Inf", function()
		local nan = 0 / 0
		assert.equal(DungeonLayoutRules.classifyZone(nan, 0, layout), "DeckPerimeter")
		assert.equal(DungeonLayoutRules.classifyZone(0, math.huge, layout), "DeckPerimeter")
		assert.falsy(DungeonLayoutRules.isInWarpSafeZone(nan, 140, layout))
		assert.falsy(DungeonLayoutRules.isInBossEntranceZone(0, nan, layout))
		assert.falsy(DungeonLayoutRules.isInFieldHuntZone(math.huge, 54, layout))
		assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(nan, nan, layout))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(-math.huge, 0, layout))
	end)

	t.test("a smaller deck clamps the hunt zone inside the inset", function()
		local small = DungeonLayoutRules.computeFloorLayout(1, 0, 100)
		assert.deepEqual(small.fieldHuntZone, { minX = -40, maxX = 40, minZ = 0, maxZ = 0 })
		local collapsed = DungeonLayoutRules.computeFloorLayout(1, 0, 10)
		assert.deepEqual(collapsed.fieldHuntZone, { minX = 0, maxX = 0, minZ = 0, maxZ = 0 })
	end)

	t.test("B1F mobs spawn inside the hunt zone and ignore both safe zones", function()
		local swarm = FieldMobDomain.createFloorSwarm(floorCfg, data)
		assert.equal(#swarm.mobs, 16)
		for _, mob in swarm.mobs do
			assert.truthy(DungeonLayoutRules.isInFieldHuntZone(mob.x, mob.z, layout))
			assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(mob.x, mob.z, layout))
		end

		local function noAggro(x: number, z: number)
			local stepped, attacks = FieldMobDomain.stepSwarm(swarm, floorCfg, data, {
				{ userId = 7, x = x, z = z, alive = true },
			}, 1, 0.2, zeroRng)
			assert.equal(#attacks, 0)
			for _, mob in stepped.mobs do
				assert.equal(mob.targetUserId, nil)
				assert.equal(mob.state, "Idle")
			end
		end

		noAggro(layout.dungeonEntrance.x, layout.dungeonEntrance.z)
		noAggro(layout.bossEntrance.x, layout.bossEntrance.z)
	end)

	t.test("dying in the boss arena respawns at the safe boss entrance", function()
		local world = DungeonRuntimeDomain.createWorld(data)
		local enteredOk, entered = DungeonRuntimeDomain.enterFloor(world, data, 1, 1, 10, 0)
		assert.truthy(enteredOk)
		local zonedOk, zoned = DungeonRuntimeDomain.enterBossZone(entered, data, 1, 0)
		assert.truthy(zonedOk)
		local _dead, destination = DungeonRuntimeDomain.onPlayerDeath(zoned, data, 1, 1)
		assert.equal(destination, "BossEntrance")
		assert.truthy(DungeonLayoutRules.isSafeFromFieldMobs(layout.bossEntrance.x, layout.bossEntrance.z, layout))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(layout.bossEntrance.x, layout.bossEntrance.z, layout))
		assert.equal(layout.bossEntrance.x, 0)
		assert.equal(layout.bossEntrance.z, 30)
	end)

	t.test("AshWyvern entrance preview matches the B1F tables", function()
		local monster = data.monstersById[floorCfg.bossMonsterId]
		local preview = BossDropPreviewRules.build({
			floorCfg = floorCfg,
			bossMonster = monster,
			bossParts = data.bossPartsByMonsterId[monster.id] or {},
			accessories = accessoryRows(),
			eggLabels = labelsFrom("EggDataSheet.txt"),
			itemLabels = labelsFrom("ItemDataSheet.txt"),
		})
		assert.equal(preview.baseHp, 4500)
		assert.equal(preview.goldDrop, 450)
		assert.equal(preview.hunterExp, 350)
		assert.truthy(preview.captureCage ~= nil)
		assert.equal(preview.captureCage.eggId, 503)
		assert.equal(preview.captureCage.chancePct, 100)
		assert.equal(preview.captureCage.nameKey, "Egg.WyvernBossEgg.Name")
		assert.equal(preview.captureCage.gradeId, 4)

		assert.equal(#preview.partBreakRewards, 1)
		assert.equal(preview.partBreakRewards[1].partId, "Tail")

		assert.equal(#preview.materials, 3)
		assert.equal(preview.materials[1].itemId, 101)
		assert.equal(preview.materials[1].minCount, 5)
		assert.equal(preview.materials[1].maxCount, 8)
		assert.equal(preview.materials[1].chancePct, 100)
		assert.equal(preview.materials[2].itemId, 102)
		assert.equal(preview.materials[2].chancePct, 90)
		assert.equal(preview.materials[3].itemId, 105)
		assert.equal(preview.materials[3].chancePct, 65)

		assert.equal(#preview.accessories, 6)
		local share = 0
		for _, accessory in preview.accessories do
			share += accessory.dropSharePct
			assert.truthy(accessory.accessoryId >= 3001 and accessory.accessoryId <= 3006)
			assert.equal(accessory.slot == "Charm", false)
		end
		assert.truthy(math.abs(share - 100) <= 0.5)
		assert.truthy(preview.accessories[1].accessoryId < preview.accessories[2].accessoryId)
	end)

	t.test("preview build tolerates missing labels and bad weights", function()
		local monster = data.monstersById[floorCfg.bossMonsterId]
		local preview = BossDropPreviewRules.build({
			floorCfg = floorCfg,
			bossMonster = monster,
			bossParts = {},
			accessories = {
				{
					id = 1,
					slot = "Ring",
					nameKey = "Acc.Nan",
					sourceBossId = monster.id,
					dropWeight = 0 / 0,
				},
				{
					id = 2,
					slot = "Ring",
					nameKey = "Acc.Negative",
					sourceBossId = monster.id,
					dropWeight = -4,
				},
				{
					id = 3,
					slot = "Ring",
					nameKey = "Acc.OtherBoss",
					sourceBossId = 999,
					dropWeight = 8,
				},
			},
			eggLabels = {},
			itemLabels = {},
		})
		assert.equal(#preview.accessories, 0)
		assert.equal(#preview.partBreakRewards, 0)
		assert.truthy(preview.captureCage ~= nil)
		assert.equal(preview.captureCage.nameKey, "Carry.Cage.Name")
		assert.equal(preview.captureCage.gradeId, 1)
		assert.equal(preview.captureCage.chancePct, 100)
		assert.equal(preview.materials[1].nameKey, "")
		assert.equal(preview.baseHp, 4500)

		local quiet = {}
		for key, value in monster do
			quiet[key] = value
		end
		quiet.eggDropChance = 0 / 0
		quiet.matDrops = {
			{ itemId = 101, minCount = 1, maxCount = 0 / 0, chance = 1 },
			{ itemId = 102, minCount = 1, maxCount = 2, chance = 0 },
			{ itemId = 0 / 0, minCount = 1, maxCount = 2, chance = 1 },
			{ itemId = 9, minCount = -2, maxCount = 3, chance = 1.4 },
		}
		local cleaned = BossDropPreviewRules.build({
			floorCfg = floorCfg,
			bossMonster = quiet,
			bossParts = {
				{
					breakPartId = "Horn",
					hitZone = "Weak",
					hitZoneMult = 1,
					breakThresholdRatio = 0.2,
					breakRewardItemId = 0,
					breakRewardCount = 4,
				},
				{
					breakPartId = "Tail",
					hitZone = "Normal",
					hitZoneMult = 1,
					breakThresholdRatio = 0.2,
					breakRewardItemId = 102,
					breakRewardCount = -1,
				},
			},
			accessories = {},
			eggLabels = {},
			itemLabels = {},
		})
		assert.equal(cleaned.captureCage, nil)
		assert.equal(#cleaned.partBreakRewards, 0)
		assert.equal(#cleaned.materials, 1)
		assert.equal(cleaned.materials[1].itemId, 9)
		assert.equal(cleaned.materials[1].chancePct, 100)
		assert.equal(cleaned.materials[1].minCount, -2)
	end)

	t.test("droppable accessories carry BaseAttackPower and charms stay at zero", function()
		for _, row in readRows("AccessoryDataSheet.txt") do
			local attack = tonumber(row.BaseAttackPower)
			assert.truthy(attack ~= nil, row.NameKey)
			if row.Slot == "Charm" then
				assert.equal(attack, 0, row.NameKey)
			else
				assert.truthy(attack ~= nil and attack > 0, row.NameKey)
			end
		end
	end)
end
