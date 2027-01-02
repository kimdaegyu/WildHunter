--!strict

local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local FieldRouteRules = require("../../src/ReplicatedStorage/Shared/Rules/FieldRouteRules")

local function classicMap(floor: number?)
	local layout = DungeonLayoutRules.computeFloorLayout(floor or 1, 0, 500, {
		bossArenaDiameter = 150,
		portalToBossDist = 269,
	})
	return LegoTerrainRules.computeDungeonWalkableMap(layout, "Classic", false), layout
end

local function onPlate(map, x: number, z: number): boolean
	for _, rect in map.rects do
		if x >= rect.minX and x <= rect.maxX and z >= rect.minZ and z <= rect.maxZ then
			return true
		end
	end
	return false
end

return function(t: any)
	local assert = t.assert

	t.test("build caches topology keys and nextPoint stays compatible without a graph", function()
		local map = classicMap(1)
		local graph = FieldRouteRules.build(map, 1)
		assert.equal(graph.floor, 1)
		assert.equal(graph.worldSize, map.worldSize)
		assert.equal(graph.originY, map.originY)
		assert.equal(graph.variant, map.variant)
		assert.equal(graph.rectCount, #map.rects)
		assert.truthy(FieldRouteRules.matches(graph, map, 1))
		assert.falsy(FieldRouteRules.matches(graph, map, 2))
		local px, pz = FieldRouteRules.nextPoint(map, 0, 60, 0, 80)
		assert.near(px, 0, 0.01)
		assert.near(pz, 80, 0.01)
		local gx, gz = FieldRouteRules.nextPoint(map, 0, 60, 0, 80, graph, 1, 0)
		assert.near(gx, 0, 0.01)
		assert.near(gz, 80, 0.01)
	end)

	t.test("nearby hunters across a clear deck seam do not scatter the pack into lanes", function()
		local map = classicMap(1)
		map.rects = {
			{ kind = "Deck", minX = -40, maxX = 0, minZ = 20, maxZ = 100 },
			{ kind = "Deck", minX = 0, maxX = 40, minZ = 20, maxZ = 100 },
		}
		local graph = FieldRouteRules.build(map, 1)
		for id = 1, 8 do
			local x, z = FieldRouteRules.nextPoint(map, -14, 50, 15, 55, graph, id, 0)
			assert.equal(x, 15)
			assert.equal(z, 55)
		end
	end)

	t.test("wide start bridges split lanes and keep a 2-stud walkable aim", function()
		local map = classicMap(1)
		local graph = FieldRouteRules.build(map, 1)
		local sx, sz = 0, 60
		local seen: { [string]: boolean } = {}
		local minX, maxX = math.huge, -math.huge
		local minZ, maxZ = math.huge, -math.huge
		for mobId = 1, 6 do
			local px, pz = FieldRouteRules.nextPoint(map, sx, sz, 150, 60, graph, mobId, 0)
			assert.truthy(LegoTerrainRules.isWalkablePoint(px, pz, map, 2))
			assert.truthy(onPlate(map, px, pz))
			seen[string.format("%.2f:%.2f", px, pz)] = true
			if px < minX then
				minX = px
			end
			if px > maxX then
				maxX = px
			end
			if pz < minZ then
				minZ = pz
			end
			if pz > maxZ then
				maxZ = pz
			end
		end
		local unique = 0
		for _ in seen do
			unique += 1
		end
		assert.truthy(unique >= 2, "wide bridge lanes")
		assert.truthy(math.max(maxX - minX, maxZ - minZ) > 1, "nonzero lateral spread")
	end)

	t.test("routes around canals and never aims through the boss arena", function()
		local map, layout = classicMap(1)
		local graph = FieldRouteRules.build(map, 1)
		local px, pz = FieldRouteRules.nextPoint(map, 0, 60, 150, 0, graph, 3, 0)
		assert.truthy(LegoTerrainRules.isWalkablePoint(px, pz, map, 2))
		assert.falsy(DungeonLayoutRules.isInsideBossArena(px, pz, layout))
		assert.truthy(onPlate(map, px, pz))
		local canalX, canalZ = 76, 60
		assert.falsy(LegoTerrainRules.isWalkablePoint(canalX, canalZ, map))
	end)

	t.test("banner detours still fire for both plaza signs", function()
		local map, layout = classicMap(1)
		local graph = FieldRouteRules.build(map, 1)
		local z = layout.dungeonEntrance.z
		for _, flagX in { -16, 16 } do
			local px, pz = FieldRouteRules.nextPoint(map, flagX, z - 20, flagX, z - 4, graph, 2, 0)
			local distSq = (px - flagX) ^ 2 + (pz - (z - 12)) ^ 2
			assert.truthy(distSq >= 3.5 * 3.5 or math.abs(px - flagX) > 1, "banner " .. flagX)
		end
	end)

	t.test("rebuilds when floor, origin, size, variant or arena identity changes", function()
		local map = classicMap(1)
		local graph = FieldRouteRules.build(map, 1)
		local shifted = table.clone(map)
		shifted.originY = -500
		assert.falsy(FieldRouteRules.matches(graph, shifted, 1))
		local resized = table.clone(map)
		resized.worldSize = 200
		assert.falsy(FieldRouteRules.matches(graph, resized, 1))
		local variant = table.clone(map)
		variant.variant = "WideCenter"
		assert.falsy(FieldRouteRules.matches(graph, variant, 1))
		local arena = table.clone(map)
		arena.bossArenaRadius = 80
		assert.falsy(FieldRouteRules.matches(graph, arena, 1))
		local shaped = table.clone(map)
		shaped.bossArenaShape = "SquareCourt"
		assert.falsy(FieldRouteRules.matches(graph, shaped, 1))
	end)
end
