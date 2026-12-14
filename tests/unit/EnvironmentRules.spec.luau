--!strict

local EnvironmentRules = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")

local NAN = 0 / 0

return function(t: any)
	local assert = t.assert

	t.test("keeps dungeon and lobby floor-layer tops strictly ascending", function()
		local layers = EnvironmentRules.DUNGEON_FLOOR_LAYERS
		assert.truthy(layers.deckTopOffset < layers.fieldHuntTopOffset)
		assert.truthy(layers.fieldHuntTopOffset < layers.guidePathTopOffset)
		assert.truthy(layers.guidePathTopOffset < layers.bossArenaTopOffset)
		assert.truthy(layers.bossArenaTopOffset < layers.safePadTopOffset)
		assert.truthy(layers.safePadTopOffset < layers.telegraphBaseTopOffset)
		assert.truthy(layers.telegraphBaseTopOffset < layers.telegraphFillTopOffset)
		assert.equal(layers.deckTopOffset, 0.0)
		assert.equal(layers.fieldHuntTopOffset, 0.04)
		assert.equal(layers.guidePathTopOffset, 0.08)
		assert.equal(layers.bossArenaTopOffset, 0.10)
		assert.equal(layers.safePadTopOffset, 0.12)
		assert.equal(layers.telegraphBaseTopOffset, 0.65)
		assert.equal(layers.telegraphFillTopOffset, 0.95)
		assert.equal(layers.deckThickness, 2.0)
		assert.equal(layers.fieldHuntThickness, 0.04)
		assert.equal(layers.guidePathThickness, 0.04)
		assert.equal(layers.bossArenaThickness, 0.04)
		assert.equal(layers.safePadThickness, 0.04)
		assert.equal(layers.telegraphBaseThickness, 0.18)
		assert.equal(layers.telegraphFillThickness, 0.18)

		local lobby = EnvironmentRules.LOBBY_FLOOR_LAYERS
		assert.truthy(lobby.plazaTopOffset < lobby.plotGroundTopOffset)
		assert.equal(lobby.plazaTopOffset, -0.04)
		assert.equal(lobby.plazaThickness, 1.0)
		assert.equal(lobby.plotGroundTopOffset, 0.0)
		assert.equal(lobby.plotGroundThickness, 1.0)
		assert.equal(EnvironmentRules.TERRAIN_VOXEL_SIZE, 4)
		assert.equal(EnvironmentRules.TERRAIN_SLAB_THICKNESS, 8)
		assert.equal(EnvironmentRules.DEFAULT_WORLD_SIZE, 500)
	end)

	t.test("computes slab centers from top offsets and guards non-finite or negative thickness", function()
		assert.near(EnvironmentRules.computeSlabCenterY(0, -0.04, 1.0), -0.54)
		assert.near(EnvironmentRules.computeSlabCenterY(-500, 0.0, 2.0), -501)
		assert.near(EnvironmentRules.computeSlabCenterY(-500, 0.18, 0.06), -499.85)
		assert.near(EnvironmentRules.computeSlabCenterY(NAN, 0.04, 0.04), 0.02)
		assert.near(EnvironmentRules.computeSlabCenterY(10, NAN, 2), 9)
		assert.near(EnvironmentRules.computeSlabCenterY(0, 0.1, NAN), 0.1)
		assert.near(EnvironmentRules.computeSlabCenterY(0, 0.1, -4), 0.1)
		assert.near(EnvironmentRules.computeSlabCenterY(math.huge, 0, 2), -1)
	end)

	t.test("snaps terrain slab boxes to 4-stud voxels with finite fallbacks", function()
		local origin = EnvironmentRules.computeTerrainSlabBox(0)
		assert.equal(origin.topY, 0)
		assert.equal(origin.centerY, -4)
		assert.equal(origin.sizeX, 500)
		assert.equal(origin.sizeY, 8)
		assert.equal(origin.sizeZ, 500)

		local dungeon = EnvironmentRules.computeTerrainSlabBox(-500, 500, 8)
		assert.equal(dungeon.topY, -500)
		assert.equal(dungeon.centerY, -504)
		assert.equal(dungeon.sizeX, 500)
		assert.equal(dungeon.sizeY, 8)
		assert.equal(dungeon.sizeZ, 500)

		assert.equal(EnvironmentRules.TERRAIN_FILL_SINK, 2)
		local lobbyFill = EnvironmentRules.computeTerrainFillBox(0)
		assert.equal(lobbyFill.topY, 0)
		assert.equal(lobbyFill.centerY, -6)
		assert.equal(lobbyFill.sizeY, 8)
		local dungeonFill = EnvironmentRules.computeTerrainFillBox(-500, 500, 8)
		assert.equal(dungeonFill.topY, -500)
		assert.equal(dungeonFill.centerY, -506)
		assert.equal(dungeonFill.sizeX, 500)

		local snapped = EnvironmentRules.computeTerrainSlabBox(-501, 501, 7)
		assert.equal(snapped.topY, -500)
		assert.equal(snapped.sizeX, 504)
		assert.equal(snapped.sizeY, 8)
		assert.equal(snapped.sizeZ, 504)
		assert.equal(snapped.centerY, -504)

		local fallback = EnvironmentRules.computeTerrainSlabBox(NAN, NAN, NAN)
		assert.equal(fallback.topY, 0)
		assert.equal(fallback.centerY, -4)
		assert.equal(fallback.sizeX, 500)
		assert.equal(fallback.sizeY, 8)

		local tiny = EnvironmentRules.computeTerrainSlabBox(2, -10, 0)
		assert.equal(tiny.topY, 4)
		assert.equal(tiny.sizeX, 4)
		assert.equal(tiny.sizeY, 4)
		assert.equal(tiny.centerY, 2)
	end)

	t.test("uses a terrain raycast for telegraph height only when it is near the floor", function()
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, nil), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, NAN), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(NAN, nil), 0)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -498), -498)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -500), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -502), -502)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -494), -494)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -503), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(-500, -490), -500)
		assert.equal(EnvironmentRules.resolveTelegraphSurfaceY(0, 1.8), 1.8)
	end)

	t.test("flattens a boss arena onto one voxel plane", function()
		local cap = EnvironmentRules.flatTerrainCap(-500)
		assert.equal(cap.surfaceY, -500)
		assert.equal(cap.solidMinY, -504)
		assert.equal(cap.airMaxY, -496)
		local snapped = EnvironmentRules.flatTerrainCap(-501)
		assert.equal(snapped.surfaceY, -500)
		assert.equal(EnvironmentRules.flatTerrainCap(NAN).surfaceY, 0)

		local stageLayers = EnvironmentRules.flatFillLayers(-500)
		assert.equal(#stageLayers, 3)
		assert.equal(stageLayers[1].voxelY, -512)
		assert.equal(stageLayers[1].occupancy, 0.5)
		assert.equal(stageLayers[2].voxelY, -508)
		assert.equal(stageLayers[2].occupancy, 1)
		assert.equal(stageLayers[3].voxelY, -504)
		assert.equal(stageLayers[3].occupancy, 0.5)
		local lobbyLayers = EnvironmentRules.flatFillLayers(0)
		assert.equal(lobbyLayers[1].voxelY, -12)
		assert.equal(lobbyLayers[1].occupancy, 0.5)
		assert.equal(lobbyLayers[2].voxelY, -8)
		assert.equal(lobbyLayers[3].voxelY, -4)
		assert.equal(EnvironmentRules.flatFillLayers(NAN)[2].voxelY, -8)

		assert.truthy(EnvironmentRules.voxelOverlapsDisc(0, -112, 0, -110, 64))
		assert.truthy(EnvironmentRules.voxelOverlapsDisc(60, -110, 0, -110, 64))
		assert.falsy(EnvironmentRules.voxelOverlapsDisc(80, -110, 0, -110, 64))
		assert.falsy(EnvironmentRules.voxelOverlapsDisc(0, -110, 0, -110, 0))
		assert.falsy(EnvironmentRules.voxelOverlapsDisc(0, -110, 0, -110, NAN))

		local layout = {
			dungeonEntrance = { x = 0, z = 210 },
			bossEntrance = { x = 0, z = 30 },
			bossArenaCenter = { x = 0, z = -84 },
			bossArenaRadius = 100,
			warpSafeRadius = 22,
			bossEntranceSafeRadius = 18,
			guidePathStart = { z = 192 },
			guidePathEnd = { z = 42 },
		}
		assert.equal(EnvironmentRules.dungeonTerrainKind(0, -84, layout), "arena")
		assert.equal(EnvironmentRules.dungeonTerrainKind(90, -84, layout), "arena")
		assert.equal(EnvironmentRules.dungeonTerrainKind(0, 210, layout), "path")
		assert.equal(EnvironmentRules.dungeonTerrainKind(0, 120, layout), "path")
		assert.equal(EnvironmentRules.dungeonTerrainKind(0, 30, layout), "path")
		assert.equal(EnvironmentRules.dungeonTerrainKind(40, 120, layout), "field")
		assert.equal(EnvironmentRules.dungeonTerrainKind(0, -200, layout), "field")
		assert.equal(EnvironmentRules.dungeonTerrainKind(0 / 0, 0, layout), "field")
	end)

	t.test("requires a 60 percent solid Terrain sample majority", function()
		assert.truthy(EnvironmentRules.hasAuthoredTerrainFloor(3, 5))
		assert.falsy(EnvironmentRules.hasAuthoredTerrainFloor(2, 5))
		assert.falsy(EnvironmentRules.hasAuthoredTerrainFloor(0, 0))
		assert.falsy(EnvironmentRules.hasAuthoredTerrainFloor(0, 5))
		assert.falsy(EnvironmentRules.hasAuthoredTerrainFloor(NAN, 5))
		assert.falsy(EnvironmentRules.hasAuthoredTerrainFloor(3, NAN))
		assert.truthy(EnvironmentRules.hasAuthoredTerrainFloor(5, 5))
	end)

	t.test("resolves biome ids and returns defensive atmosphere copies", function()
		assert.equal(EnvironmentRules.resolveBiomeId(nil), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(0), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(-2), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(NAN), "Lobby")
		assert.equal(EnvironmentRules.resolveBiomeId(1), "ForestCavern")
		assert.equal(EnvironmentRules.resolveBiomeId(3), "ForestCavern")
		assert.equal(EnvironmentRules.resolveBiomeId(4), "MossyMire")
		assert.equal(EnvironmentRules.resolveBiomeId(6), "MossyMire")
		assert.equal(EnvironmentRules.resolveBiomeId(7), "SunlitCanyon")
		assert.equal(EnvironmentRules.resolveBiomeId(9), "SunlitCanyon")
		assert.equal(EnvironmentRules.resolveBiomeId(10), "VolcanicDepths")
		assert.equal(EnvironmentRules.resolveBiomeId(12), "VolcanicDepths")
		assert.equal(EnvironmentRules.resolveBiomeId(13), "FrostAbyss")
		assert.equal(EnvironmentRules.resolveBiomeId(15), "FrostAbyss")
		assert.equal(EnvironmentRules.resolveBiomeId(99), "FrostAbyss")
		assert.equal(EnvironmentRules.borderMaterial(nil), "Rock")
		assert.equal(EnvironmentRules.borderMaterial(1), "Grass")
		assert.equal(EnvironmentRules.borderMaterial(4), "Grass")
		assert.equal(EnvironmentRules.borderMaterial(7), "Rock")
		assert.equal(EnvironmentRules.borderMaterial(13), "Rock")

		local lobby = EnvironmentRules.getAtmospherePreset(nil)
		assert.equal(lobby.biomeId, "Lobby")
		assert.equal(lobby.clockTime, 14.2)
		assert.equal(lobby.brightness, 2.6)
		assert.equal(lobby.ambient.r, 112)
		assert.equal(lobby.terrainMaterials.primary, "LeafyGrass")
		assert.equal(lobby.terrainMaterials.path, "Pavement")
		assert.equal(lobby.terrainMaterials.arena, "Ground")

		for floor = 1, 15 do
			local preset = EnvironmentRules.getAtmospherePreset(floor)
			assert.equal(preset.biomeId, EnvironmentRules.resolveBiomeId(floor))
		end

		local deep = EnvironmentRules.getAtmospherePreset(99)
		assert.equal(deep.biomeId, "FrostAbyss")
		assert.equal(deep.terrainMaterials.primary, "Snow")
		assert.equal(deep.terrainMaterials.arena, "Glacier")

		local forest = EnvironmentRules.getAtmospherePreset(2)
		assert.equal(forest.clockTime, 13.5)
		assert.equal(forest.terrainMaterials.arena, "Limestone")

		local mire = EnvironmentRules.getAtmospherePreset(5)
		assert.equal(mire.terrainMaterials.path, "Mud")

		local canyon = EnvironmentRules.getAtmospherePreset(8)
		assert.equal(canyon.terrainMaterials.primary, "Sand")

		local volcanic = EnvironmentRules.getAtmospherePreset(11)
		assert.equal(volcanic.terrainMaterials.arena, "CrackedLava")

		local mutated = EnvironmentRules.getAtmospherePreset(1)
		mutated.clockTime = 0
		mutated.ambient.r = 1
		mutated.terrainMaterials.primary = "Air"
		local again = EnvironmentRules.getAtmospherePreset(1)
		assert.equal(again.clockTime, 13.5)
		assert.equal(again.ambient.r, 92)
		assert.equal(again.terrainMaterials.primary, "Grass")
		assert.truthy(mutated ~= again)
		assert.truthy(mutated.ambient ~= again.ambient)
		assert.truthy(mutated.terrainMaterials ~= again.terrainMaterials)
	end)

	t.test("lobby floor paint uses leafy grass, stone, and reference dirt without decoration", function()
		local paint = EnvironmentRules.getLobbyFloorPaint()
		assert.equal(paint.decorationEnabled, false)
		assert.equal(paint.lawnMaterial, "LeafyGrass")
		assert.equal(paint.stoneMaterial, "Pavement")
		assert.equal(paint.dirtMaterial, "Ground")
		assert.equal(paint.plazaRadius, 75)
		assert.equal(paint.pathWidth, 12)
		assert.equal(paint.dummyPadRadius, 10)
		assert.equal(paint.lawnColor.r, 37)
		assert.equal(paint.lawnColor.g, 166)
		assert.equal(paint.lawnColor.b, 51)
		assert.equal(paint.dirtColor.r, 151)
		assert.equal(paint.dirtColor.g, 107)
		assert.equal(paint.dirtColor.b, 86)
		assert.equal(paint.stoneColor.r, 164)
		assert.equal(paint.stoneColor.g, 158)
		assert.equal(paint.stoneColor.b, 146)

		paint.decorationEnabled = true
		paint.lawnMaterial = "Grass"
		paint.lawnColor.r = 1
		paint.dirtColor.g = 1
		paint.stoneColor.b = 1
		local again = EnvironmentRules.getLobbyFloorPaint()
		assert.equal(again.decorationEnabled, false)
		assert.equal(again.lawnMaterial, "LeafyGrass")
		assert.equal(again.lawnColor.r, 37)
		assert.equal(again.dirtColor.g, 107)
		assert.equal(again.stoneColor.b, 146)
		assert.truthy(paint ~= again)
		assert.truthy(paint.lawnColor ~= again.lawnColor)
		assert.truthy(paint.dirtColor ~= again.dirtColor)
		assert.truthy(paint.stoneColor ~= again.stoneColor)

		assert.equal(EnvironmentRules.lobbyPenYardSize(19, 44), 38)
		assert.equal(EnvironmentRules.lobbyPenYardSize(nil, 44), 38)
		assert.equal(EnvironmentRules.lobbyPenYardSize(nil, nil), 38)
		assert.equal(EnvironmentRules.lobbyPenYardSize(0, 0), 38)
		assert.equal(EnvironmentRules.lobbyPenYardSize(NAN, NAN), 38)
		assert.equal(EnvironmentRules.lobbyPenYardSize(nil, 10), 8)
	end)
end
