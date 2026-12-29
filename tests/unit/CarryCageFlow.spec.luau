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

	t.test("reads CageInventoryMaxSlots as 100 from the const sheet", function()
		assert.equal(config.cageInventoryMaxSlots, 100)
		local sheetValue: number? = nil
		for _, row in consts do
			if row.Key == "CageInventoryMaxSlots" then
				sheetValue = tonumber(row.Value)
				break
			end
		end
		assert.equal(sheetValue, 100)
	end)

	t.test("checks Pen bounds with swapped min/max, margin, and non-finite rejection", function()
		assert.equal(CageCarryRules.isPointInsidePenBounds(0, 0, -10, -8, 10, 8), true)
		assert.equal(CageCarryRules.isPointInsidePenBounds(10, 8, -10, -8, 10, 8), true)
		assert.equal(CageCarryRules.isPointInsidePenBounds(10.01, 0, -10, -8, 10, 8), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(0, 0, 10, 8, -10, -8), true)
		assert.equal(CageCarryRules.isPointInsidePenBounds(11, 0, -10, -8, 10, 8, 1.5), true)
		assert.equal(CageCarryRules.isPointInsidePenBounds(11.6, 0, -10, -8, 10, 8, 1.5), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(11, 0, -10, -8, 10, 8, -4), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(11, 0, -10, -8, 10, 8, 0 / 0), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(0 / 0, 0, -10, -8, 10, 8), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(0, math.huge, -10, -8, 10, 8), false)
		assert.equal(CageCarryRules.isPointInsidePenBounds(0, 0, -math.huge, -8, 10, 8), false)
	end)

	t.test("computes a Pen guide target only while carrying outside the Pen in the lobby", function()
		local carried: CageCarryRules.CarriedCage = {
			uid = "cage-guide",
			eggId = 1,
			acquiredAt = 10,
			sourceFloor = 1,
		}
		local outside = CageCarryRules.computePenGuideTarget(carried, false, 20, 0, -10, -8, 10, 8)
		assert.equal(outside.active, true)
		assert.truthy(outside.distance > 0)
		assert.equal(CageCarryRules.isPointInsidePenBounds(outside.targetX, outside.targetZ, -10, -8, 10, 8), true)
		assert.near(outside.targetX, 8, 1e-6)
		assert.near(outside.targetZ, 0, 1e-6)

		local inside = CageCarryRules.computePenGuideTarget(carried, false, 0, 0, -10, -8, 10, 8)
		assert.equal(inside.active, false)
		assert.equal(inside.distance, 0)
		assert.near(inside.targetX, 0, 1e-6)
		assert.near(inside.targetZ, 0, 1e-6)

		local dungeon = CageCarryRules.computePenGuideTarget(carried, true, 20, 0, -10, -8, 10, 8)
		assert.equal(dungeon.active, false)
		local noCage = CageCarryRules.computePenGuideTarget(nil, false, 20, 0, -10, -8, 10, 8)
		assert.equal(noCage.active, false)
		local nanGuide = CageCarryRules.computePenGuideTarget(carried, false, 0 / 0, 0, -10, -8, 10, 8)
		assert.equal(nanGuide.active, false)
	end)

	t.test("blocks carried cage resolve outside the Pen and keeps 2-arg callers compatible", function()
		local carried: CageCarryRules.CarriedCage = {
			uid = "cage-pen",
			eggId = 1,
			acquiredAt = 10,
			sourceFloor = 1,
		}
		local blockedOk, blockedReason = CageCarryRules.canResolveCarriedCageAction(carried, false, false)
		assert.equal(blockedOk, false)
		assert.equal(blockedReason, "MustBeInsidePen")
		local insideOk, insideReason = CageCarryRules.canResolveCarriedCageAction(carried, false, true)
		assert.equal(insideOk, true)
		assert.equal(insideReason, nil)
		local compatOk, compatReason = CageCarryRules.canResolveCarriedCageAction(carried, false, nil)
		assert.equal(compatOk, true)
		assert.equal(compatReason, nil)
		local twoArgOk, twoArgReason = CageCarryRules.canResolveCarriedCageAction(carried, false)
		assert.equal(twoArgOk, true)
		assert.equal(twoArgReason, nil)
		assert.equal(CageCarryRules.canActivateCarryActionMenu(carried, false, true), true)
		assert.equal(CageCarryRules.canActivateCarryActionMenu(carried, false, false), false)
		assert.equal(CageCarryRules.canActivateCarryActionMenu(carried, true, true), false)
		assert.equal(CageCarryRules.canActivateCarryActionMenu(nil, false, true), false)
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

	t.test("rolls back full Pen placements, stores the 100th cage and unlocks after freeing a bag slot", function()
		assert.equal(config.cageInventoryMaxSlots, 100)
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
		assert.equal(#full.cageInventory, 100)
		assert.equal(full.cageInventory[100].uid, "boss-cage")
		assert.equal(DataConfig.check(full), true)
		assertEntry(full, "CageInventoryFull")

		local moveOk, moveReason = IdleSessionDomain.placeStoredCageInPen(full, config, "boss-cage", 1202)
		assert.equal(moveOk, false)
		assert.equal(moveReason, "EggQueueFull")
		assert.deepEqual(full.penEggs, profile.penEggs)
		assert.equal(full.cageInventory[100].uid, "boss-cage")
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
		assert.equal(#unlocked.cageInventory, 99)
		assert.equal(#unlocked.penEggs, config.pen.maxEggQueue)
		assert.equal(unlocked.penEggs[#unlocked.penEggs].uid, "boss-cage")
		assert.equal(DataConfig.check(unlocked), true)
		assertEntry(unlocked, nil)
	end)

	t.test("keeps a pre-rolled grade from carry through bag, pen, and hatch", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local startedOk, started = IdleSessionDomain.startCarryCage(profile, config, "mythic-cage", 501, 1000, 3, 5)
		assert.equal(startedOk, true)
		local carrying = started :: DataConfig.PlayerProfile
		assert.equal((carrying.carryingCage :: any).rolledGradeId, 5)
		assert.equal(DataConfig.default.schemaVersion, 6)
		assert.equal(carrying.schemaVersion, 6)
		assert.equal(DataConfig.check(carrying), true)

		local saved = serde.decode("json", serde.encode("json", carrying))
		assert.equal(DataConfig.check(saved), true)
		assert.equal(saved.carryingCage.rolledGradeId, 5)

		local storedOk, storedOrReason = IdleSessionDomain.storeCarriedCageInInventory(carrying, config)
		assert.equal(storedOk, true)
		local stored = storedOrReason :: DataConfig.PlayerProfile
		assert.equal(stored.cageInventory[1].rolledGradeId, 5)

		local placedOk, placedOrReason = IdleSessionDomain.placeStoredCageInPen(stored, config, "mythic-cage", 1000)
		assert.equal(placedOk, true)
		local placed = placedOrReason :: DataConfig.PlayerProfile
		assert.equal(placed.penEggs[1].rolledGradeId, 5)
		assert.equal(placed.penEggs[1].eggId, 501)

		local calls = 0
		local hatchOk, _, monster, slotIndex, destination, eggId = IdleSessionDomain.hatchEgg(
			placed,
			config,
			"mythic-cage",
			"Pen",
			"beast-1",
			placed.penEggs[1].hatchReadyAt,
			function()
				calls += 1
				return 0
			end
		)
		assert.equal(hatchOk, true)
		assert.equal(calls, 1)
		assert.equal((monster :: any).gradeId, 5)
		assert.equal((monster :: any).uid, "beast-1")
		assert.equal(eggId, 501)
		assert.equal(destination, "Pen")
		assert.equal(type(slotIndex), "number")
		assert.equal(DataConfig.check(_), true)
	end)

	t.test("legacy cages without a rolled grade still roll grade weights at hatch", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local placedOk, placedOrReason = IdleSessionDomain.placeEgg(profile, config, 501, "legacy-egg", 1000)
		assert.equal(placedOk, true)
		local placed = placedOrReason :: DataConfig.PlayerProfile
		assert.equal(placed.penEggs[1].rolledGradeId, nil)
		local calls = 0
		local hatchOk, _, monster = IdleSessionDomain.hatchEgg(
			placed,
			config,
			"legacy-egg",
			"Inventory",
			"beast-legacy",
			placed.penEggs[1].hatchReadyAt,
			function()
				calls += 1
				if calls == 1 then
					return 0
				end
				return 0.999
			end
		)
		assert.equal(hatchOk, true)
		assert.equal(calls, 2)
		assert.equal((monster :: any).monsterId, 1)
		assert.equal((monster :: any).gradeId, 5)
	end)

	t.test("rejects invalid rolled grades and clamps the visual grade", function()
		local profile = IdleSessionDomain.cloneProfile(DataConfig.default)
		local cases = { 0, 6, 1.5, 0 / 0, math.huge }
		for _, bad in cases do
			local carryOk, carryReason = IdleSessionDomain.startCarryCage(profile, config, "bad", 501, 10, 1, bad)
			assert.equal(carryOk, false)
			assert.equal(carryReason, "InvalidGradeId")
			local placeOk, placeReason = IdleSessionDomain.placeEgg(profile, config, 501, "bad-egg", 10, bad)
			assert.equal(placeOk, false)
			assert.equal(placeReason, "InvalidGradeId")
		end
		assert.equal(profile.carryingCage, nil)
		assert.equal(#profile.penEggs, 0)

		assert.equal(CageCarryRules.resolveCageVisualGrade(5, 1), 5)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 4), 4)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, nil), 1)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 0), 1)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 6), 5)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 1.5), 1)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 4.8), 4)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, 0 / 0), 1)
		assert.equal(CageCarryRules.resolveCageVisualGrade(nil, math.huge), 1)
		assert.equal(CageCarryRules.resolveCageVisualGrade(1.5, 3), 3)
		assert.equal(CageCarryRules.resolveCageVisualGrade(0, 2), 2)
		assert.equal(CageCarryRules.resolveCageVisualGrade(6, 2), 2)
		assert.equal(CageCarryRules.resolveCageVisualGrade(4, 0 / 0), 4)

		local source = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Client/Systems/VfxManager.luau")
		assert.truthy(string.find(source, "Color3.fromRGB(184, 192, 204)", 1, true) ~= nil)
		assert.truthy(string.find(source, "Color3.fromRGB(59, 130, 246)", 1, true) ~= nil)
		assert.truthy(string.find(source, "Color3.fromRGB(168, 85, 247)", 1, true) ~= nil)
		assert.truthy(string.find(source, "Color3.fromRGB(245, 158, 11)", 1, true) ~= nil)
		assert.truthy(string.find(source, "Color3.fromRGB(239, 68, 68)", 1, true) ~= nil)
	end)

	t.test(
		"orients pen guide beam flat on the ground with horizontal secondary axis (width) and skyward normal",
		function()
			local basis = CageCarryRules.computeGuideBeamBasis(3, 4)
			assert.near(basis.axisX, 0.6, 1e-6)
			assert.near(basis.axisY, 0, 1e-6)
			assert.near(basis.axisZ, 0.8, 1e-6)
			assert.near(basis.secondaryAxisX, 0.8, 1e-6)
			assert.near(basis.secondaryAxisY, 0, 1e-6)
			assert.near(basis.secondaryAxisZ, -0.6, 1e-6)
			assert.near(basis.widthX, 0.8, 1e-6)
			assert.near(basis.widthY, 0, 1e-6)
			assert.near(basis.widthZ, -0.6, 1e-6)
			-- Orthonormality: axis . secondary == 0, |secondary| == 1, and axis x secondary == (0, 1, 0)
			assert.near(basis.axisX * basis.secondaryAxisX + basis.axisZ * basis.secondaryAxisZ, 0, 1e-6)
			assert.near(
				math.sqrt(basis.secondaryAxisX * basis.secondaryAxisX + basis.secondaryAxisZ * basis.secondaryAxisZ),
				1,
				1e-6
			)
			local normalY = basis.axisZ * basis.secondaryAxisX - basis.axisX * basis.secondaryAxisZ
			assert.near(normalY, 1, 1e-6)

			-- Degenerate / non-finite directions fall back cleanly to flat -Z with horizontal secondary axis
			local fallback = CageCarryRules.computeGuideBeamBasis(0, 0)
			assert.near(fallback.axisX, 0, 1e-6)
			assert.near(fallback.axisZ, -1, 1e-6)
			assert.near(fallback.secondaryAxisY, 0, 1e-6)
			assert.near(fallback.widthY, 0, 1e-6)
		end
	)

	t.test("carry Sell button shows only when both Pen cage slots and cage bag are full in lobby", function()
		local carried: CageCarryRules.CarriedCage = {
			uid = "carry_1",
			eggId = 505,
			acquiredAt = 100,
			sourceFloor = 1,
		}
		local twoBag: { CageCarryRules.StoredCage } = {
			{ uid = "s1", eggId = 505, acquiredAt = 10 },
			{ uid = "s2", eggId = 505, acquiredAt = 20 },
		}
		local oneBag: { CageCarryRules.StoredCage } = {
			{ uid = "s1", eggId = 505, acquiredAt = 10 },
		}
		-- Neither full -> hidden
		assert.equal(CageCarryRules.shouldShowCarrySellButton(carried, false, 1, 4, oneBag, 2), false)
		-- Only bag full (Pen has open slots) -> hidden
		assert.equal(CageCarryRules.shouldShowCarrySellButton(carried, false, 2, 4, twoBag, 2), false)
		-- Only Pen full (bag has open slots) -> hidden
		assert.equal(CageCarryRules.shouldShowCarrySellButton(carried, false, 4, 4, oneBag, 2), false)
		-- Both Pen and bag full in lobby -> shown
		assert.equal(CageCarryRules.shouldShowCarrySellButton(carried, false, 4, 4, twoBag, 2), true)
		-- Inside dungeon or not carrying -> hidden even when full
		assert.equal(CageCarryRules.shouldShowCarrySellButton(carried, true, 4, 4, twoBag, 2), false)
		assert.equal(CageCarryRules.shouldShowCarrySellButton(nil, false, 4, 4, twoBag, 2), false)
	end)
end
