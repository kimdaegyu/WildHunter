--!strict

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")

return function(t: any)
	local assert = t.assert

	t.test("accent plate top is the walk plane and grass sits 0.08 studs below it", function()
		local accent = LegoTerrainRules.computePlateElevation(0, true)
		assert.equal(accent.topY, 0.0)
		assert.equal(accent.thickness, 0.2)
		assert.equal(accent.centerY, -0.1)

		local grass = LegoTerrainRules.computePlateElevation(0, false)
		assert.equal(grass.topY, -0.08)
		assert.equal(grass.thickness, 1.0)
		assert.equal(grass.centerY, -0.58)

		local gap = accent.topY - grass.topY
		assert.equal(gap, 0.08)
		assert.truthy(gap >= 0.08)
		assert.truthy(gap <= 0.1)
		assert.equal(accent.centerY, accent.topY - accent.thickness * 0.5)
		assert.equal(grass.centerY, grass.topY - grass.thickness * 0.5)
	end)

	t.test("shifts both plates with originY and treats non-finite origin as zero", function()
		local accent = LegoTerrainRules.computePlateElevation(-500, true)
		assert.equal(accent.topY, -500)
		assert.equal(accent.centerY, -500.1)
		assert.equal(accent.thickness, 0.2)

		local grass = LegoTerrainRules.computePlateElevation(10, false)
		assert.near(grass.topY, 9.92)
		assert.near(grass.centerY, 9.42)
		assert.equal(grass.thickness, 1)

		local nanAccent = LegoTerrainRules.computePlateElevation(0 / 0, true)
		assert.equal(nanAccent.topY, 0)
		assert.equal(nanAccent.centerY, -0.1)
		local hugeGrass = LegoTerrainRules.computePlateElevation(math.huge, false)
		assert.equal(hugeGrass.topY, -0.08)
		assert.equal(hugeGrass.centerY, -0.58)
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
		assert.equal(spec.mountainInnerRadius, 258)
		assert.equal(spec.mountainOuterRadius, 355)
		assert.truthy(spec.mountainOuterRadius > spec.mountainInnerRadius)
		assert.equal(spec.worldSize, 500)
		assert.equal(spec.plazaRadius, 75)
		assert.equal(spec.pathWidth, 12)
		assert.equal(spec.dummyPadRadius, 10)
		assert.equal(spec.studTileSizeStuds, 8)
		assert.equal(spec.grassTopY, -0.08)
		assert.equal(spec.accentTopY, 0)
		assert.equal(spec.accentThickness, 0.2)
		assert.equal(spec.colors.grass.r, 72)
		assert.equal(spec.colors.grass.g, 186)
		assert.equal(spec.colors.grass.b, 74)
		assert.equal(spec.colors.dirt.r, 188)
		assert.equal(spec.colors.dirtRim.g, 108)
		assert.equal(spec.colors.mountainRock.b, 168)
		assert.equal(LegoTerrainRules.DEFAULT_STUD_TILE_STUDS, 8)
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
		assert.equal(accent.thickness, 0.2)
		assert.near(accent.centerY, -0.1)

		local island = LegoTerrainRules.dungeonSurface(0, "Island")
		assert.near(island.topY, -0.08)
		assert.equal(island.thickness, 2.6)
		assert.near(island.centerY, -1.38)
		assert.truthy(island.centerY - island.thickness * 0.5 < -2.2)

		local water = LegoTerrainRules.dungeonSurface(-500, "Water")
		assert.near(water.topY, -502.2)
		assert.equal(water.thickness, 0.5)
		assert.near(water.centerY, -502.45)
		assert.equal(LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE, 560)

		assert.equal(LegoTerrainRules.normalizeLayoutVariant(nil), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant(""), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant("Nope"), "Classic")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant(" WideCenter "), "WideCenter")
		assert.equal(LegoTerrainRules.normalizeLayoutVariant("TwinBridge"), "TwinBridge")
	end)

	local VARIANTS = { "Classic", "NarrowCenter", "WideCenter", "TwinBridge", "PinchedGate" }

	local function standardLayout(originY: number)
		return DungeonLayoutRules.computeFloorLayout(1, originY, 500, {
			bossArenaDiameter = 150,
			portalToBossDist = 180,
		})
	end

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
					assert.truthy(wall.sizeX >= 8 and wall.sizeX <= 12)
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
			assert.truthy(visible > 0)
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
