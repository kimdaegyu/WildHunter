--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local CageCarryRules = require("../../src/ReplicatedStorage/Shared/Rules/CageCarryRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local DataConfig = require("../../src/ServerScriptService/Server/Core/DataConfig")
local FieldMobDomain = require("../../src/ServerScriptService/Server/Domain/FieldMobDomain")
local IdleSessionDomain = require("../../src/ServerScriptService/Server/Domain/IdleSessionDomain")

local function rows(sheet: string): { { [string]: string } }
	return CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/" .. sheet .. ".txt"))
end

return function(t: any)
	local assert = t.assert
	local monsters = rows("MonsterDataSheet")
	local consts = rows("ConstDataSheet")
	local config = IdleSessionDomain.buildConfig({
		consts = consts,
		grades = rows("GradeDataSheet"),
		monsters = monsters,
		eggs = rows("EggDataSheet"),
		facilities = rows("FacilityUpgradeDataSheet"),
	})
	local dungeon = DungeonTableLoader.build({
		consts = consts,
		dungeons = rows("DungeonDataSheet"),
		monsters = monsters,
		bossParts = {},
		bossPatterns = {},
	})

	local function bossCarry(profile: DataConfig.PlayerProfile): DataConfig.PlayerProfile
		for _, floor in dungeon.floorList do
			local boss = dungeon.monstersById[floor.bossMonsterId]
			if boss ~= nil and boss.eggDropId ~= nil and boss.eggDropChance > 0 then
				local drop = FieldMobDomain.rollMonsterDrops(boss, function()
					return 0
				end)
				local eggId = drop.droppedEggIds[1]
				assert.equal(eggId, boss.eggDropId)
				local ok, carried =
					IdleSessionDomain.startCarryCage(profile, config, "boss-cage", eggId, 1200, floor.floor)
				assert.equal(ok, true)
				local nextProfile = carried :: DataConfig.PlayerProfile
				assert.deepEqual(nextProfile.carryingCage, {
					uid = "boss-cage",
					eggId = eggId,
					acquiredAt = 1200,
					sourceFloor = floor.floor,
				})
				assert.equal(DataConfig.check(nextProfile), true)
				return nextProfile
			end
		end
		error("Expected a configured dungeon boss with a Capture Cage drop")
	end

	local function assertEntry(profile: DataConfig.PlayerProfile, blocked: string?)
		local dungeonOk, dungeonReason = IdleSessionDomain.canEnterDungeon(profile, config)
		local pvpOk, pvpReason = IdleSessionDomain.canEnablePvp(profile, config)
		assert.equal(dungeonOk, blocked == nil)
		assert.equal(dungeonReason, blocked)
		assert.equal(pvpOk, blocked == nil)
		assert.equal(pvpReason, blocked)
		local snapshot = IdleSessionDomain.buildSnapshot(profile, config, 1300, false, "Greatsword", nil)
		assert.equal(snapshot.entryBlockReason, blocked)
		assert.equal(snapshot.cageInventoryMaxSlots, config.cageInventoryMaxSlots)
		assert.deepEqual(snapshot.carryingCage, profile.carryingCage)
		assert.deepEqual(snapshot.cageInventory, profile.cageInventory)
	end

	t.test("shows the carry action bar only in the lobby and rejects dungeon resolve", function()
		local carried: CageCarryRules.CarriedCage = {
			uid = "cage-1",
			eggId = 1,
			acquiredAt = 10,
			sourceFloor = 1,
		}
		assert.equal(CageCarryRules.shouldShowCarryActionBar(carried, true), false)
		assert.equal(CageCarryRules.shouldShowCarryActionBar(carried, false), true)
		assert.equal(CageCarryRules.shouldShowCarryActionBar(nil, false), false)
		assert.equal(CageCarryRules.shouldShowCarryActionBar(nil, true), false)

		local missingOk, missingReason = CageCarryRules.canResolveCarriedCageAction(nil, false)
		assert.equal(missingOk, false)
		assert.equal(missingReason, "NoCarriedCage")
		local nilDungeonOk, nilDungeonReason = CageCarryRules.canResolveCarriedCageAction(nil, true)
		assert.equal(nilDungeonOk, false)
		assert.equal(nilDungeonReason, "NoCarriedCage")
		local dungeonOk, dungeonReason = CageCarryRules.canResolveCarriedCageAction(carried, true)
		assert.equal(dungeonOk, false)
		assert.equal(dungeonReason, "MustBeInLobby")
		local lobbyOk, lobbyReason = CageCarryRules.canResolveCarriedCageAction(carried, false)
		assert.equal(lobbyOk, true)
		assert.equal(lobbyReason, nil)
	end)

	t.test("computes palm-flush overhead carry height offsets for each anchor kind", function()
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", nil), 2.05, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("Torso", nil), 2.05, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("HumanoidRootPart", nil), 3.05, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", 1.9), 2.02, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", 0 / 0), 2.05, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", math.huge), 2.05, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", 0.5), 1.75, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("UpperTorso", 5.0), 2.35, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("HumanoidRootPart", 2.9), 3.02, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("HumanoidRootPart", 1.0), 2.55, 1e-6)
		assert.near(CageCarryRules.computeCarryHeightOffset("HumanoidRootPart", 9.0), 3.35, 1e-6)
	end)

	t.test("preserves boss carry through save and rejoin until placed in the Pen", function()
		local profile = IdleSessionDomain.onJoin(DataConfig.default, config, 1000)
		assertEntry(profile, nil)
		local carrying = bossCarry(profile)
		assert.equal(profile.carryingCage, nil)
		assertEntry(carrying, "CarryingCage")

		local saved = serde.decode("json", serde.encode("json", carrying))
		assert.equal(DataConfig.check(saved), true)
		local rejoined = IdleSessionDomain.onJoin(saved, config, 1300)
		assert.equal(DataConfig.check(rejoined), true)
		assert.deepEqual(rejoined.carryingCage, carrying.carryingCage)
		assertEntry(rejoined, "CarryingCage")

		local ok, result = IdleSessionDomain.placeCarriedCageInPen(rejoined, config, 1301)
		assert.equal(ok, true)
		local placed = result :: DataConfig.PlayerProfile
		assert.equal(placed.carryingCage, nil)
		assert.equal(placed.penEggs[1].uid, "boss-cage")
		assert.equal(placed.penEggs[1].eggId, (carrying.carryingCage :: DataConfig.ProfileCarriedCage).eggId)
		assert.equal(DataConfig.check(placed), true)
		assertEntry(placed, nil)
	end)

	t.test("rolls back full Pen placements, stores the 20th cage and unlocks after freeing a bag slot", function()
		assert.equal(config.cageInventoryMaxSlots, 20)
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		for i = 1, config.pen.maxEggQueue do
			local ok, result = IdleSessionDomain.placeEgg(profile, config, config.starterEggId, "pen-" .. i, 1000)
			assert.equal(ok, true)
			profile = result :: DataConfig.PlayerProfile
		end
		for i = 1, config.cageInventoryMaxSlots - 1 do
			table.insert(profile.cageInventory, { uid = "bag-" .. i, eggId = config.starterEggId, acquiredAt = 1000 })
		end
		assertEntry(profile, nil)
		local carrying = bossCarry(profile)
		local ok, reason = IdleSessionDomain.placeCarriedCageInPen(carrying, config, 1201)
		assert.equal(ok, false)
		assert.equal(reason, "EggQueueFull")
		assert.deepEqual(carrying.penEggs, profile.penEggs)
		assert.deepEqual(carrying.cageInventory, profile.cageInventory)
		assertEntry(carrying, "CarryingCage")

		local storedOk, result = IdleSessionDomain.storeCarriedCageInInventory(carrying, config)
		assert.equal(storedOk, true)
		local full = result :: DataConfig.PlayerProfile
		assert.equal(full.carryingCage, nil)
		assert.equal(#full.cageInventory, 20)
		assert.equal(full.cageInventory[20].uid, "boss-cage")
		assert.equal(DataConfig.check(full), true)
		assertEntry(full, "CageInventoryFull")

		local moveOk, moveReason = IdleSessionDomain.placeStoredCageInPen(full, config, "boss-cage", 1202)
		assert.equal(moveOk, false)
		assert.equal(moveReason, "EggQueueFull")
		assert.deepEqual(full.penEggs, profile.penEggs)
		assert.equal(full.cageInventory[20].uid, "boss-cage")
		assertEntry(full, "CageInventoryFull")

		local readyAt = full.penEggs[1].hatchReadyAt
		local hatchOk, hatched = IdleSessionDomain.hatchEgg(
			full,
			config,
			"pen-1",
			"Inventory",
			"tamed",
			readyAt,
			function()
				return 0
			end
		)
		assert.equal(hatchOk, true)
		local penReady = hatched :: DataConfig.PlayerProfile
		assertEntry(penReady, "CageInventoryFull")
		local placeOk, placed = IdleSessionDomain.placeStoredCageInPen(penReady, config, "boss-cage", readyAt)
		assert.equal(placeOk, true)
		local unlocked = placed :: DataConfig.PlayerProfile
		assert.equal(#unlocked.cageInventory, 19)
		assert.equal(#unlocked.penEggs, config.pen.maxEggQueue)
		assert.equal(unlocked.penEggs[#unlocked.penEggs].uid, "boss-cage")
		assert.equal(DataConfig.check(unlocked), true)
		assertEntry(unlocked, nil)
	end)
end
