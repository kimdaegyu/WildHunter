--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local TutorialRules = require("../../src/ReplicatedStorage/Shared/Rules/TutorialRules")

return function(t: any)
	local assert = t.assert

	t.test("accent plate top is the walk plane and grass sits 0.22 studs below it", function()
		local accent = LegoTerrainRules.computePlateElevation(0, true)
		assert.equal(accent.topY, 0.0)
		assert.equal(accent.thickness, 0.4)
		assert.equal(accent.centerY, -0.2)

		local grass = LegoTerrainRules.computePlateElevation(0, false)
		assert.equal(grass.topY, -0.22)
		assert.equal(grass.thickness, 1.0)
		assert.equal(grass.centerY, -0.72)

		local gap = accent.topY - grass.topY
		assert.equal(gap, 0.22)
		assert.truthy(gap >= 0.22)
		assert.equal(accent.centerY, accent.topY - accent.thickness * 0.5)
		assert.equal(grass.centerY, grass.topY - grass.thickness * 0.5)
	end)

	t.test("shifts both plates with originY and treats non-finite origin as zero", function()
		local accent = LegoTerrainRules.computePlateElevation(-500, true)
		assert.equal(accent.topY, -500)
		assert.equal(accent.centerY, -500.2)
		assert.equal(accent.thickness, 0.4)

		local grass = LegoTerrainRules.computePlateElevation(10, false)
		assert.near(grass.topY, 9.78)
		assert.near(grass.centerY, 9.28)
		assert.equal(grass.thickness, 1)

		local nanAccent = LegoTerrainRules.computePlateElevation(0 / 0, true)
		assert.equal(nanAccent.topY, 0)
		assert.equal(nanAccent.centerY, -0.2)
		local hugeGrass = LegoTerrainRules.computePlateElevation(math.huge, false)
		assert.equal(hugeGrass.topY, -0.22)
		assert.equal(hugeGrass.centerY, -0.72)
	end)

	t.test("parseHexColor accepts #RRGGBB and RRGGBB and falls back without throwing", function()
		local fallback = { r = 1, g = 2, b = 3 }
		local hashed = LegoTerrainRules.parseHexColor("#48BA4A", fallback)
		assert.equal(hashed.r, 72)
		assert.equal(hashed.g, 186)
		assert.equal(hashed.b, 74)

		local plain = LegoTerrainRules.parseHexColor("BC8A58", fallback)
		assert.equal(plain.r, 188)
		assert.equal(plain.g, 138)
		assert.equal(plain.b, 88)

		local lower = LegoTerrainRules.parseHexColor("#aabbcc", fallback)
		assert.equal(lower.r, 170)
		assert.equal(lower.g, 187)
		assert.equal(lower.b, 204)

		local function sameFallback(color: { r: number, g: number, b: number })
			assert.equal(color.r, 1)
			assert.equal(color.g, 2)
			assert.equal(color.b, 3)
		end
		sameFallback(LegoTerrainRules.parseHexColor(nil, fallback))
		sameFallback(LegoTerrainRules.parseHexColor("", fallback))
		sameFallback(LegoTerrainRules.parseHexColor("#GG0000", fallback))
		sameFallback(LegoTerrainRules.parseHexColor("ABC", fallback))
		sameFallback(LegoTerrainRules.parseHexColor("#AABBCCDD", fallback))
		assert.equal(fallback.r, 1)
		assert.equal(hashed.r, 72)
	end)

	t.test("asset uris are rbxassetid with digits only", function()
		assert.truthy(LegoTerrainRules.isValidAssetUri("rbxassetid://12345"))
		assert.falsy(LegoTerrainRules.isValidAssetUri(""))
		assert.falsy(LegoTerrainRules.isValidAssetUri(nil))
		assert.falsy(LegoTerrainRules.isValidAssetUri("rbxassetid://"))
		assert.falsy(LegoTerrainRules.isValidAssetUri("rbxassetid://12ab"))
		assert.falsy(LegoTerrainRules.isValidAssetUri("http://www.roblox.com/asset/?id=1"))
	end)

	t.test("lobby mountain ring starts outside the 12-plot back wall", function()
		local spec = LegoTerrainRules.getLobbyLegoSpec(0)
		assert.truthy(spec.mountainInnerRadius > 240)
		assert.equal(spec.mountainInnerRadius, 288)
		assert.equal(spec.mountainOuterRadius, 586)
		assert.truthy(spec.mountainOuterRadius > spec.mountainInnerRadius)
		assert.equal(spec.worldSize, 520)
		assert.equal(spec.plazaRadius, 75)
		assert.equal(spec.pathWidth, 12)
		assert.equal(spec.dummyPadRadius, 9)
		assert.equal(spec.studTileSizeStuds, 4)
		assert.equal(spec.grassTopY, -0.30)
		assert.equal(spec.grassThickness, 2.6)
		assert.equal(spec.accentTopY, 0)
		assert.equal(spec.accentThickness, 0.4)
		assert.equal(spec.colors.grass.r, 72)
		assert.equal(spec.colors.grass.g, 186)
		assert.equal(spec.colors.grass.b, 74)
		assert.equal(spec.colors.dirt.r, 188)
		assert.equal(spec.colors.dirtRim.g, 108)
		assert.equal(spec.colors.mountainRock.b, 168)
		assert.equal(LegoTerrainRules.DEFAULT_STUD_TILE_STUDS, 4)
		assert.equal(LegoTerrainRules.DEFAULT_WATER_TILE_STUDS, 24)

		local shifted = LegoTerrainRules.getLobbyLegoSpec(nil)
		assert.equal(shifted.grassTopY, spec.grassTopY)
		assert.equal(shifted.accentTopY, spec.accentTopY)
	end)

	t.test("ConstDataSheet lists the lego stud and cartoon water texture ids", function()
		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/ConstDataSheet.txt"))
		local studType: string? = nil
		local waterType: string? = nil
		for _, row in rows do
			if row.Key == "LegoStudTextureId" then
				studType = row.Type
			elseif row.Key == "CartoonWaterTextureId" then
				waterType = row.Type
			end
		end
		assert.equal(studType, "string")
		assert.equal(waterType, "string")
	end)

	t.test("dungeon plates keep one walk plane and the island slab dips under the water", function()
		local accent = LegoTerrainRules.dungeonSurface(0, "Accent")
		assert.equal(accent.topY, 0)
		assert.equal(accent.thickness, 0.4)
		assert.near(accent.centerY, -0.2)

		local path = LegoTerrainRules.dungeonSurface(0, "AccentPath")
		assert.near(path.topY, -0.04)
		assert.equal(path.thickness, 0.36)
		assert.near(path.centerY, -0.22)

		local island = LegoTerrainRules.dungeonSurface(0, "Island")
		assert.near(island.topY, -0.22)
		assert.equal(island.thickness, 2.6)
		assert.near(island.centerY, -1.52)
		assert.truthy(island.centerY - island.thickness * 0.5 < -2.2)
		assert.truthy(accent.topY > path.topY and path.topY > island.topY)

		local water = LegoTerrainRules.dungeonSurface(-500, "Water")
		assert.near(water.topY, -502.2)
		assert.equal(water.thickness, 0.5)
		assert.near(water.centerY, -502.45)
		assert.equal(LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE, 2200)

		local lobby = LegoTerrainRules.getLobbyLegoSpec(0)
		local pathTop = LegoTerrainRules.LOBBY_PATH_TOP_OFFSET
		assert.near(lobby.accentTopY - pathTop, 0.05, 1e-9)
		assert.near(pathTop - lobby.grassTopY, 0.25, 1e-9)
		assert.near(lobby.accentTopY - lobby.grassTopY, 0.30, 1e-9)
		assert.equal(LegoTerrainRules.LOBBY_PATH_THICKNESS, 0.35)
		local waterPlane = LegoTerrainRules.dungeonSurface(0, "Water")
		assert.truthy(island.topY > waterPlane.topY)
		assert.near(island.centerY - island.thickness * 0.5, -2.82, 1e-6)

		assert.equal(LegoTerrainRules.normalizeLayoutVariant(nil), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant(""), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant("Nope"), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant(" WideCenter "), "WideCenter")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant("TwinBridge"), "TwinBridge")
	end)

	t.test("lobby grass is a 5x5 grid of non-overlapping 104 stud tiles", function()
		local tiles = LegoTerrainRules.computeLobbyGrassTiles(520, 5)
		assert.equal(#tiles, 25)
		local minX, maxX = math.huge, -math.huge
		local minZ, maxZ = math.huge, -math.huge
		for index, tile in tiles do
			assert.equal(tile.sizeX, 104)
			assert.equal(tile.sizeZ, 104)
			assert.equal(tile.sizeX % 4, 0)
			assert.equal(tile.name, string.format("GrassFloor_%02d", index))
			minX = math.min(minX, tile.centerX - tile.sizeX * 0.5)
			maxX = math.max(maxX, tile.centerX + tile.sizeX * 0.5)
			minZ = math.min(minZ, tile.centerZ - tile.sizeZ * 0.5)
			maxZ = math.max(maxZ, tile.centerZ + tile.sizeZ * 0.5)
			for other = 1, index - 1 do
				local previous = tiles[other]
				local overlapX = math.min(tile.centerX + tile.sizeX * 0.5, previous.centerX + previous.sizeX * 0.5)
					- math.max(tile.centerX - tile.sizeX * 0.5, previous.centerX - previous.sizeX * 0.5)
				local overlapZ = math.min(tile.centerZ + tile.sizeZ * 0.5, previous.centerZ + previous.sizeZ * 0.5)
					- math.max(tile.centerZ - tile.sizeZ * 0.5, previous.centerZ - previous.sizeZ * 0.5)
				assert.truthy(overlapX <= 1e-6 or overlapZ <= 1e-6, tile.name)
			end
		end
		assert.near(minX, -260, 1e-6)
		assert.near(maxX, 260, 1e-6)
		assert.near(minZ, -260, 1e-6)
		assert.near(maxZ, 260, 1e-6)
		assert.equal(#LegoTerrainRules.computeLobbyGrassTiles(nil, nil), 25)
	end)

	t.test("material variant names are the canonical MaterialService entries", function()
		assert.equal(LegoTerrainRules.LEGO_STUD_MATERIAL_VARIANT, "WildHunterLegoStuds")
		assert.equal(LegoTerrainRules.CARTOON_WATER_MATERIAL_VARIANT, "WildHunterCartoonWater")
	end)

	t.test("dummy dirt pad is a 14 stud interior plus four rim strips covering an 18 stud square", function()
		local tiles = LegoTerrainRules.computeDummyDirtPadTiles(16, -59, 0)
		assert.equal(#tiles, 5)
		local tan, rim = 0, 0
		for _, tile in tiles do
			assert.truthy(tile.kind == "Tan" or tile.kind == "Rim", tile.name)
			if tile.kind == "Tan" then
				tan += 1
				assert.equal(tile.name, "PadInterior")
				assert.equal(tile.sizeX, 14)
				assert.equal(tile.sizeZ, 14)
				assert.equal(tile.centerX, 16)
				assert.equal(tile.centerZ, -59)
			else
				rim += 1
			end
		end
		assert.equal(tan, 1)
		assert.equal(rim, 4)
		local area = 0
		local minX, maxX = math.huge, -math.huge
		local minZ, maxZ = math.huge, -math.huge
		for index, tile in tiles do
			assert.equal(tile.topY, 0)
			assert.equal(tile.sizeY, 0.4)
			assert.near(tile.centerY, -0.2, 1e-9)
			area += tile.sizeX * tile.sizeZ
			minX = math.min(minX, tile.centerX - tile.sizeX * 0.5)
			maxX = math.max(maxX, tile.centerX + tile.sizeX * 0.5)
			minZ = math.min(minZ, tile.centerZ - tile.sizeZ * 0.5)
			maxZ = math.max(maxZ, tile.centerZ + tile.sizeZ * 0.5)
			for other = 1, index - 1 do
				local previous = tiles[other]
				local overlapX = math.min(tile.centerX + tile.sizeX * 0.5, previous.centerX + previous.sizeX * 0.5)
					- math.max(tile.centerX - tile.sizeX * 0.5, previous.centerX - previous.sizeX * 0.5)
				local overlapZ = math.min(tile.centerZ + tile.sizeZ * 0.5, previous.centerZ + previous.sizeZ * 0.5)
					- math.max(tile.centerZ - tile.sizeZ * 0.5, previous.centerZ - previous.sizeZ * 0.5)
				assert.truthy(overlapX <= 1e-6 or overlapZ <= 1e-6, tile.name)
			end
		end
		assert.equal(area, 324)
		assert.near(minX, 7, 1e-6)
		assert.near(maxX, 25, 1e-6)
		assert.near(minZ, -68, 1e-6)
		assert.near(maxZ, -50, 1e-6)
		assert.truthy(minX >= 7)
		for _, tile in tiles do
			assert.truthy(tile.name ~= "PadCenter" and (tile.kind :: string) ~= "Center", tile.name)
		end
	end)

	t.test("dungeon props sit on the lowered island slab", function()
		local layout = DungeonLayoutRules.computeFloorLayout(1, -500, 500, {
			bossArenaDiameter = 150,
			portalToBossDist = 180,
		})
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, "Classic")
		local props = LegoTerrainRules.computeDungeonPropPlacements(layout, map)
		assert.truthy(#props > 0)
		for _, prop in props do
			assert.near(prop.y, map.originY - 0.22, 1e-6)
		end
	end)

	t.test("water tiles fit engine limits and join at a full repeat across both axes", function()
		local spans = LegoTerrainRules.waterTileSpans()
		local edge = -1100
		for i, span in spans do
			assert.truthy(span.size > 0 and span.size <= 2048)
			assert.near(span.center - span.size / 2, edge)
			edge += span.size
			if i < #spans then
				assert.equal(span.size % 24, 0)
			end
		end
		assert.near(edge, 1100)
	end)

	t.test("tutorial walls protect the four square edges without crossing the boss approach", function()
		local walls = LegoTerrainRules.computeTutorialWalls(TutorialRules.toFloorLayout(-500))
		local barriers = 0
		for _, wall in walls do
			assert.near(math.max(math.abs(wall.centerX), math.abs(wall.centerZ)), 99.9)
			if wall.isSafetyBarrier then
				barriers += 1
				assert.equal(wall.sizeX, 200)
				assert.equal(wall.sizeY, 30)
			end
		end
		assert.equal(barriers, 4)
		assert.truthy(#LegoTerrainRules.computeWallLanternPositions(walls) > 0)
	end)

	local VARIANTS = { "Classic", "NarrowCenter", "WideCenter", "TwinBridge", "PinchedGate" }

	local function standardLayout(originY: number)
		return DungeonLayoutRules.computeFloorLayout(1, originY, 500, {
			bossArenaDiameter = 150,
			portalToBossDist = 180,
		})
	end

	t.test("biome clusters replace only perimeter pines and preserve forest fallback", function()
		local layout = standardLayout(-500)
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, "Classic")
		local original = LegoTerrainRules.computeDungeonPropPlacements(layout, map)
		for _, biome in { "ForestCavern", "unknown" } do
			assert.deepEqual(original, LegoTerrainRules.computeDungeonPropPlacements(layout, map, biome))
		end
		for biome, name in
			{
				MossyMire = "Env_Mire_Props",
				SunlitCanyon = "Env_Canyon_Props",
				VolcanicDepths = "Env_Volcanic_Props",
				FrostAbyss = "Env_Frost_Props",
			}
		do
			local props = LegoTerrainRules.computeDungeonPropPlacements(layout, map, biome)
			assert.equal(#props, #original)
			local count = 0
			for i, prop in props do
				if string.find(prop.kind, "Pine") then
					count += 1
					assert.equal(prop.prefab, name)
					assert.equal(prop.x, original[i].x)
					assert.equal(prop.z, original[i].z)
					assert.truthy(math.abs(prop.x) + 10 * prop.scale <= 222)
					assert.truthy(math.sin(prop.yawRad) * prop.x < 0)
				else
					assert.deepEqual(prop, original[i])
				end
			end
			assert.truthy(count > 0)
		end
	end)

	t.test("crown sits beyond the rear rim only on B15F", function()
		local layout = standardLayout(-500)
		local map = LegoTerrainRules.computeDungeonWalkableMap(layout, "PinchedGate")
		assert.equal(LegoTerrainRules.crownPosition(14, map), nil)
		assert.equal(LegoTerrainRules.crownPosition(16, map), nil)
		local spot = LegoTerrainRules.crownPosition(15, map)
		assert.truthy(spot)
		if spot then
			assert.equal(spot.x, map.bossArenaCenterX)
			assert.near(spot.y, map.waterLevelY - 0.25)
			assert.truthy(spot.z + 9 < map.bossArenaCenterZ - map.bossArenaRadius)
		end
	end)

	t.test("arena rune fits inside each arena and leaves the tutorial untouched", function()
		local seen = {}
		for _, biome in { "ForestCavern", "MossyMire", "SunlitCanyon", "VolcanicDepths", "FrostAbyss" } do
			local rune = LegoTerrainRules.arenaRune(biome, -500, 75)
			assert.truthy(rune)
			if rune then
				assert.near(rune.topY, -499.99)
				assert.near(rune.size, 138)
				assert.truthy(rune.transparency >= 0.45 and rune.transparency <= 0.76)
				assert.truthy(LegoTerrainRules.isValidAssetUri(rune.texture))
				assert.falsy(seen[rune.texture])
				seen[rune.texture] = true
			end
		end
		for _, biome in { "Lobby", "Tutorial", "unknown" } do
			assert.equal(LegoTerrainRules.arenaRune(biome, 0, 75), nil)
		end
		for _, r in { 0, -1, math.huge, 0 / 0 } do
			assert.equal(LegoTerrainRules.arenaRune("MossyMire", 0, r), nil)
		end
		assert.equal(LegoTerrainRules.arenaRune("MossyMire", math.huge, 75), nil)
	end)

	t.test("biome surface matrix uses native bases and only matching role variants", function()
		local bases = {
			Lobby = { "Grass", "Cobblestone", "Limestone", "WoodPlanks", "Limestone" },
			WH_ForestGrass = { "Grass", "Sand", "Sandstone", "Ground", "Limestone" },
			WH_DeepForest = { "LeafyGrass", "Cobblestone", "Sandstone", "Ground", "Limestone" },
			WH_MireMoss = { "LeafyGrass", "Cobblestone", "Slate", "Mud", "Rock" },
			WH_JungleRuins = { "Ground", "Cobblestone", "Slate", "Mud", "Cobblestone" },
			WH_CanyonSand = { "Sand", "Sandstone", "Sandstone", "Sand", "Sandstone" },
			WH_GoldSandstone = { "Sandstone", "Limestone", "Limestone", "Sand", "Sandstone" },
			WH_BasaltTile = { "Basalt", "Slate", "Basalt", "Basalt", "Basalt" },
			WH_VolcanicCracks = { "Basalt", "Slate", "Slate", "Basalt", "Rock" },
			WH_SnowStuds = { "Snow", "Limestone", "Glacier", "Snow", "Glacier" },
			WH_RoyalIceTile = { "Glacier", "Ice", "Snow", "Snow", "Glacier" },
		}
		local lobby = { "WH_LobbyGrass", "WH_LobbyPath", "WH_LobbyPlaza", "WH_LobbyDirt" }
		local roles: { LegoTerrainRules.SurfaceRole } = { "Ground", "Path", "Arena", "Dirt", "Wall" }
		for i, role in roles do
			for key, row in bases do
				local spec = LegoTerrainRules.resolveSurfaceMaterial(" " .. key .. " ", role)
				assert.equal(spec.baseMaterial, row[i])
				assert.equal(spec.materialVariant, if key == "Lobby" then lobby[i] elseif i == 1 then key else nil)
				assert.truthy(spec.materialVariant ~= "WildHunterLegoStuds")
			end
			for _, spec in
				{
					LegoTerrainRules.resolveSurfaceMaterial(nil, role),
					LegoTerrainRules.resolveSurfaceMaterial("", role),
					LegoTerrainRules.resolveSurfaceMaterial("WildHunterLegoStuds", role),
				}
			do
				assert.equal(spec.baseMaterial, bases.WH_ForestGrass[i])
				assert.equal(spec.materialVariant, nil)
			end
		end
		assert.equal(LegoTerrainRules.resolveSurfaceMaterial(" WH_Custom ", nil :: any).materialVariant, "WH_Custom")
		assert.equal(LegoTerrainRules.resolveSurfaceMaterial("Lobby", "Other" :: any).materialVariant, "WH_LobbyGrass")
	end)

	t.test("bridge styles override biome and gates and banner cloth follow biome", function()
		local biomes =
			{ "ForestCavern", "MossyMire", "SunlitCanyon", "VolcanicDepths", "FrostAbyss", "Lobby", "Unknown" }
		local bridges = {
			"Env_Bridge_Zone1_Timber",
			"Env_Bridge_Zone2_MossStone",
			"Env_Bridge_Zone3_RopeSandstone",
			"Env_Bridge_Zone4_IronChain",
			"Env_Bridge_Zone5_CrystalArch",
		}
		local gates = {
			"Env_BossColosseumGate",
			"Env_BossGate_Zone2_Mire",
			"Env_BossGate_Zone3_Canyon",
			"Env_BossGate_Zone4_Volcanic",
			"Env_BossGate_Zone5_Frost",
		}
		local colors = { { 235, 46, 64 }, { 34, 168, 126 }, { 204, 44, 52 }, { 224, 88, 24 }, { 34, 96, 212 } }
		local rows = CsvParser.parseRows(fs.readFile("src/ReplicatedStorage/Shared/Table/DungeonDataSheet.txt"))
		assert.equal(#rows, 15)
		for _, row in rows do
			local floor = tonumber(row.Floor) :: number
			local zone = math.ceil(floor / 3)
			local expected = bridges[if floor == 3 then 2 else zone]
			assert.equal(LegoTerrainRules.resolveBridgePrefabName(biomes[zone], row.BridgeStyle), expected)
			assert.equal(LegoTerrainRules.resolveBridgePrefabName(nil, string.upper(row.BridgeStyle)), expected)
		end
		for i, biome in biomes do
			local zone = if i <= 5 then i else 1
			assert.equal(LegoTerrainRules.resolveBridgePrefabName(biome, "unknown"), bridges[zone])
			assert.equal(LegoTerrainRules.resolveBossGatePrefabName(biome), gates[zone])
			local color = LegoTerrainRules.resolveBannerClothColor(biome)
			for j, v in { color.r, color.g, color.b } do
				assert.equal(v, colors[zone][j])
				assert.truthy(v >= 0 and v <= 255)
			end
		end
		assert.equal(LegoTerrainRules.resolveBridgePrefabName(nil, nil), bridges[1])
		assert.equal(LegoTerrainRules.resolveBossGatePrefabName(nil), gates[1])
	end)

	t.test("arena landmarks stay on the walk plane and clear doors and racks", function()
		for _, layout in { standardLayout(-500), TutorialRules.toFloorLayout(-200) } do
			local racks = LegoTerrainRules.computeArenaGymRackPlacements(layout)
			local pillars, banners = 0, 0
			for _, spot in LegoTerrainRules.computeArenaLandmarkPlacements(layout) do
				if spot.kind == "BrazierPillar" then
					pillars += 1
				else
					assert.equal(spot.kind, "GymBanner")
					banners += 1
				end
				assert.equal(spot.y, layout.originY)
				for _, v in { spot.x, spot.y, spot.z, spot.yawRad } do
					assert.truthy(math.abs(v) < math.huge)
				end
				for _, door in layout.bossDoorways do
					assert.truthy((spot.x - door.center.x) ^ 2 + (spot.z - door.center.z) ^ 2 >= 144)
				end
				for _, rack in racks do
					assert.truthy((spot.x - rack.x) ^ 2 + (spot.z - rack.z) ^ 2 > 36)
				end
			end
			assert.equal(pillars, 2 * #layout.bossDoorways)
			assert.equal(banners, if layout.sizeStuds >= 300 then 6 else 4)
		end
	end)

	t.test("gym racks face inward and clear the spawn and doors in both arena sizes", function()
		for _, layout in { standardLayout(-500), TutorialRules.toFloorLayout(-200) } do
			local racks = LegoTerrainRules.computeArenaGymRackPlacements(layout)
			assert.equal(#racks, 2)
			local center = layout.bossArenaCenter
			for i, spot in racks do
				local dx, dz = spot.x - center.x, spot.z - center.z
				local radius = math.sqrt(dx * dx + dz * dz)
				assert.equal(spot.kind, "GymRack")
				assert.equal(spot.y, layout.originY)
				assert.truthy(dz < 0 and (if i == 1 then dx > 0 else dx < 0))
				assert.truthy(math.abs(radius - (layout.bossArenaRadius - 12)) < 1e-6)
				assert.truthy(math.abs(math.sin(spot.yawRad) - dx / radius) < 1e-6)
				assert.truthy(math.abs(math.cos(spot.yawRad) - dz / radius) < 1e-6)
				for _, door in layout.bossDoorways do
					assert.truthy(
						(spot.x - door.center.x) ^ 2 + (spot.z - door.center.z) ^ 2 > (door.widthStuds / 2 + 6) ^ 2
					)
				end
				assert.truthy((spot.x - layout.bossSpawn.x) ^ 2 + (spot.z - layout.bossSpawn.z) ^ 2 > 36)
			end
		end
	end)

	for _, variant in
		{
			"Classic",
			"NarrowCenter",
			"WideCenter",
			"TwinBridge",
			"PinchedGate",
			"SteppingIsles",
			"SunkenCourtyard",
			"ZigZagCauseway",
			"RingSanctuary",
		}
	do
		t.test(variant .. " centers timber tiles on every bridge travel axis", function()
			local map = LegoTerrainRules.computeDungeonWalkableMap(standardLayout(-500), variant)
			local spots = LegoTerrainRules.computeBridgeDecorPlacements(map)
			local index = 0
			for _, b in map.rects do
				if b.kind ~= "Bridge" then
					continue
				end
				local w, d = b.maxX - b.minX, b.maxZ - b.minZ
				local horizontal = string.match(b.id, "WestBridge") or string.match(b.id, "EastBridge") or w > d
				local scale = math.clamp((if horizontal then d else w) / 16, 1, 1.5)
				local count = math.max(1, math.round((if horizontal then w else d) / (18 * scale)))
				for i = 1, count do
					index += 1
					local spot = spots[index]
					local offset = (i - (count + 1) / 2) * 18 * scale
					assert.equal(spot.y, map.originY + 0.04)
					assert.equal(spot.scale, scale)
					assert.equal(spot.yawRad, if horizontal then math.pi / 2 else 0)
					assert.truthy(math.abs(spot.x - (b.minX + b.maxX) / 2 - (if horizontal then offset else 0)) < 1e-6)
					assert.truthy(math.abs(spot.z - (b.minZ + b.maxZ) / 2 - (if horizontal then 0 else offset)) < 1e-6)
				end
			end
			assert.truthy(index > 0)
			assert.equal(#spots, index)
		end)
		t.test(variant .. " connects every lane and gate within budget for each arena", function()
			assert.equal(LegoTerrainRules.normalizeLayoutVariant(variant), variant)
			for _, shape in { "Circle", "Octagon", "SquareCourt" } do
				local layout =
					DungeonLayoutRules.computeFloorLayout(1, -500, 500, { bossArenaDiameter = 150, arenaShape = shape })
				local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant)
				assert.equal(map.bossArenaShape, shape)
				local function check(x: number, z: number)
					assert.truthy(
						LegoTerrainRules.isWalkablePoint(x, z, map),
						string.format("%s %.2f %.2f", shape, x, z)
					)
				end
				check(0, layout.dungeonEntrance.z)
				for lane in layout.laneWaypoints do
					for i = 0, 400 do
						local p = DungeonLayoutRules.sampleLanePoint(layout, lane, i / 400)
						assert.equal(p.y, -500)
						check(p.x, p.z)
					end
				end
				for _, door in layout.bossDoorways do
					local endpoint = DungeonLayoutRules.sampleLanePoint(layout, door.lane, 1)
					for step = 0, 40 do
						local f = step / 40
						check(
							endpoint.x + (door.center.x - endpoint.x) * f,
							endpoint.z + (door.center.z - endpoint.z) * f
						)
					end
				end
				for _, block in map.rects do
					if block.kind == "Bridge" then
						check((block.minX + block.maxX) / 2, (block.minZ + block.maxZ) / 2)
					end
				end
				for _, sign in { -1, 1 } do
					assert.falsy(LegoTerrainRules.isWalkablePoint(sign * 80, 100, map))
				end
				local parts = LegoTerrainRules.estimateDungeonInstanceParts(map)
				assert.truthy(parts <= 240, shape .. " parts " .. parts)
			end
		end)
	end

	t.test("polygon clamps respect inset faces and diagonal corners", function()
		for _, shape in { "Octagon", "SquareCourt" } do
			local layout = standardLayout(0)
			layout.bossArenaShape = shape
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, "SunkenCourtyard", false)
			local z = map.bossArenaCenterZ
			local r = map.bossArenaRadius - 2
			assert.equal(LegoTerrainRules.isWalkablePoint(r, z - r, map, 2), shape == "SquareCourt")
			assert.truthy(LegoTerrainRules.isWalkablePoint(r, z - 25, map, 2))
			local x1, z1 = LegoTerrainRules.clampToWalkable(75, z - 75, map, 2)
			local expected = if shape == "Octagon" then r / math.sqrt(2) else r
			assert.near(x1, expected, 1e-6)
			assert.near(z1, z - expected, 1e-6)
			assert.truthy(LegoTerrainRules.isWalkablePoint(x1, z1, map, 2))
		end
	end)

	for _, variant in VARIANTS do
		t.test(variant .. " island keeps lanes walkable and canals blocked", function()
			local layout = standardLayout(0)
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant)
			assert.equal(map.variant, variant)
			assert.equal(map.waterLevelY, -2.2)
			assert.equal(map.bossArenaRadius, layout.bossArenaRadius)

			local function walkable(x: number, z: number)
				assert.truthy(
					LegoTerrainRules.isWalkablePoint(x, z, map),
					string.format("%s walkable %.1f,%.1f", variant, x, z)
				)
			end
			walkable(0, layout.dungeonEntrance.z)
			walkable(layout.bossEntrance.x, layout.bossEntrance.z)
			walkable(layout.bossArenaCenter.x, layout.bossArenaCenter.z)
			walkable(layout.bossArenaCenter.x + layout.bossArenaRadius * 0.5, layout.bossArenaCenter.z)
			for _, points in layout.laneWaypoints do
				for _, point in points do
					walkable(point.x, point.z)
				end
			end

			local leftInner = 0
			local centerEdge = 0
			local minBridge = math.huge
			for _, block in map.rects do
				if block.kind == "LeftLane" then
					leftInner = block.maxX
				elseif block.kind == "CenterLane" and (centerEdge == 0 or block.minX < centerEdge) then
					centerEdge = block.minX
				elseif block.kind == "Bridge" then
					local spanX = block.maxX - block.minX
					local spanZ = block.maxZ - block.minZ
					minBridge = math.min(minBridge, spanX, spanZ)
				end
			end
			assert.truthy(leftInner - centerEdge <= -22, variant .. " canal")
			assert.truthy(minBridge >= 20, variant .. " bridge")

			local canalX = (leftInner + centerEdge) * 0.5
			local canalZ = 100
			assert.falsy(LegoTerrainRules.isWalkablePoint(canalX, canalZ, map))
			assert.falsy(LegoTerrainRules.isWalkablePoint(-canalX, canalZ, map))
			assert.falsy(LegoTerrainRules.isWalkablePoint(0, -245, map))
			assert.falsy(LegoTerrainRules.isWalkablePoint(245, 0, map))
			assert.falsy(LegoTerrainRules.isWalkablePoint(0, 248, map))
			assert.falsy(LegoTerrainRules.isWalkablePoint(-245, 0, map))

			local clampedX, clampedZ = LegoTerrainRules.clampToWalkable(canalX, canalZ, map)
			assert.truthy(LegoTerrainRules.isWalkablePoint(clampedX, clampedZ, map))
			local sameX, sameZ = LegoTerrainRules.clampToWalkable(0, layout.dungeonEntrance.z, map, 2)
			assert.equal(sameX, 0)
			assert.equal(sameZ, layout.dungeonEntrance.z)

			local heights: { [number]: boolean } = {}
			local visible = 0
			for _, wall in map.waterWalls do
				if wall.isSafetyBarrier then
					assert.equal(wall.sizeY, 30)
					assert.near(wall.centerY - wall.sizeY * 0.5, map.originY)
				else
					visible += 1
					heights[wall.sizeY] = true
					assert.truthy(wall.sizeY == 3.2 or wall.sizeY == 4.2 or wall.sizeY == 5.0)
					assert.near(wall.centerY - wall.sizeY * 0.5, map.originY - 2.5)
					assert.truthy(wall.sizeX > 0 and wall.sizeX <= 36)
					local covered = false
					for _, barrier in map.waterWalls do
						if LegoTerrainRules.wallBarrierCovers(barrier, wall) then
							covered = true
							break
						end
					end
					assert.truthy(covered, wall.name)
				end
			end
			assert.truthy(visible > 0 and visible <= 180)
			local distinct = 0
			for _ in heights do
				distinct += 1
			end
			assert.truthy(distinct >= 2, variant .. " step heights")
			assert.truthy(
				LegoTerrainRules.estimateDungeonInstanceParts(map) <= LegoTerrainRules.DUNGEON_PART_BUDGET,
				string.format("%s parts %d", variant, LegoTerrainRules.estimateDungeonInstanceParts(map))
			)
		end)

		t.test(variant .. " every safety run has continuous masonry including side coasts and canals", function()
			local map = LegoTerrainRules.computeDungeonWalkableMap(standardLayout(-500), variant)
			local function covered(x: number, z: number, safety: boolean)
				for _, w in map.waterWalls do
					if w.isSafetyBarrier == safety then
						local dx, dz = x - w.centerX, z - w.centerZ
						local c, s = math.cos(w.yawRad), math.sin(w.yawRad)
						if
							math.abs(dx * c - dz * s) <= w.sizeX / 2 + 1e-4
							and math.abs(dx * s + dz * c) <= w.sizeZ / 2 + 1e-4
						then
							return true
						end
					end
				end
				return false
			end
			for _, wall in map.waterWalls do
				if wall.isSafetyBarrier then
					local n = math.ceil(wall.sizeX)
					for i = 0, n do
						local d = (i / n - 0.5) * wall.sizeX
						assert.truthy(
							covered(
								wall.centerX + d * math.cos(wall.yawRad),
								wall.centerZ - d * math.sin(wall.yawRad),
								false
							),
							wall.name
						)
					end
				end
			end
			for _, rect in map.rects do
				if rect.kind == "LeftLane" or rect.kind == "RightLane" then
					local mid = (rect.minX + rect.maxX) / 2
					for _, safety in { true, false } do
						assert.truthy(covered(mid, rect.minZ, safety))
						assert.truthy(covered(mid, rect.maxZ, safety))
						assert.truthy(covered(rect.minX, 100, safety))
						assert.truthy(covered(rect.maxX, 100, safety))
					end
				end
			end
		end)

		t.test(variant .. " lanterns are spaced on supported wall tops outside the arena and entry zones", function()
			local layout = standardLayout(-500)
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant)
			local spots = LegoTerrainRules.computeWallLanternPositions(map.waterWalls)
			assert.equal(#spots, 22)
			assert.equal(#LegoTerrainRules.computeWallLanternPositions(map.waterWalls, 50, 5), 5)
			assert.equal(#LegoTerrainRules.computeWallLanternPositions(map.waterWalls, 38, 0), 0)
			for i, spot in spots do
				assert.near(spot.y, -496.8)
				assert.truthy(LegoTerrainRules.isWalkablePoint(spot.x, spot.z, map))
				assert.falsy(DungeonLayoutRules.isSafeFromFieldMobs(spot.x, spot.z, layout))
				local supported = false
				for _, wall in map.waterWalls do
					if
						not wall.isSafetyBarrier
						and wall.centerX == spot.x
						and wall.centerZ == spot.z
						and wall.yawRad == spot.yawRad
					then
						supported = true
					end
				end
				assert.truthy(supported)
				for j = 1, i - 1 do
					assert.truthy((spot.x - spots[j].x) ^ 2 + (spot.z - spots[j].z) ^ 2 >= 38 ^ 2)
				end
			end
		end)

		t.test(variant .. " deterministic props stay on outer grass away from lanes, bridges and safe zones", function()
			local layout = standardLayout(-500)
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant)
			local props = LegoTerrainRules.computeDungeonPropPlacements(layout, map)
			assert.truthy(#props >= 16 and #props <= 24)
			assert.deepEqual(props, LegoTerrainRules.computeDungeonPropPlacements(layout, map))
			local kinds = {}
			for _, prop in props do
				kinds[prop.kind] = true
				assert.truthy(prop.scale > 0)
				assert.near(prop.y, -500.22)
				assert.truthy(math.abs(prop.x) >= 198 and math.abs(prop.x) <= 214)
				assert.truthy(LegoTerrainRules.isWalkablePoint(prop.x, prop.z, map, 4))
				assert.falsy(DungeonLayoutRules.isInWarpSafeZone(prop.x, prop.z, layout))
				assert.falsy(DungeonLayoutRules.isInBossEntranceZone(prop.x, prop.z, layout))
				assert.truthy(
					(prop.x - map.bossArenaCenterX) ^ 2 + (prop.z - map.bossArenaCenterZ) ^ 2
						> (map.bossArenaRadius + 10) ^ 2
				)
				for _, rect in map.rects do
					if rect.kind == "Bridge" or rect.kind == "CenterLane" then
						assert.truthy(prop.x < rect.minX - 4 or prop.x > rect.maxX + 4)
					end
				end
			end
			assert.truthy(kinds.PineTreeA and kinds.PineTreeB and kinds.BoulderA and kinds.BoulderB)
		end)
	end

	t.test("wall bottoms follow a lowered origin", function()
		local map = LegoTerrainRules.computeDungeonWalkableMap(standardLayout(-500), "Classic")
		assert.equal(map.originY, -500)
		assert.equal(map.waterLevelY, -502.2)
		local sawVisible = false
		for _, wall in map.waterWalls do
			if not wall.isSafetyBarrier then
				assert.near(wall.centerY - wall.sizeY * 0.5, -502.5)
				sawVisible = true
				break
			end
		end
		assert.truthy(sawVisible)
	end)
end
