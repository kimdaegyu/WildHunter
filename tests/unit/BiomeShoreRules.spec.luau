--!strict
local Shore = require("../../src/ReplicatedStorage/Shared/Rules/BiomeShoreRules")
local Terrain = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local Layout = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local Tutorial = require("../../src/ReplicatedStorage/Shared/Rules/TutorialRules")

local function mapFor(floor: number, variant: string, shape: Layout.ArenaShapeId)
	local layout = Layout.computeFloorLayout(
		floor,
		-500,
		500,
		{ bossArenaDiameter = 150, portalToBossDist = 180, arenaShape = shape }
	)
	return Terrain.computeDungeonWalkableMap(layout, variant)
end

local function anchors(rects: { Terrain.Rect2D }): { [string]: Terrain.Rect2D }
	local out = {}
	for _, r in rects do
		if r.kind == "StartPlaza" or r.kind == "Bridge" then
			out[r.id] = r
		end
	end
	return out
end

return function(t: any)
	local check = t.assert
	t.test("invalid floors, lobby and tutorial keep their input geometry", function()
		local original = mapFor(0, "Classic", "Circle").rects
		for _, floor in { -1, 0, 1.5, 16, math.huge, -math.huge, 0 / 0 } do
			check.deepEqual(Shore.reshape(floor, "Classic", original), original)
		end
		local tutorial = Tutorial.toFloorLayout(0)
		local untouched = Terrain.computeDungeonWalkableMap(tutorial, "Classic", false)
		tutorial.floor = 0
		check.deepEqual(untouched.rects, Terrain.computeDungeonWalkableMap(tutorial, "Classic", false).rects)
	end)

	t.test("Classic has five distinct coastlines without modifying its source", function()
		local original = mapFor(0, "Classic", "Circle").rects
		local signatures = {}
		for floor = 1, 13, 3 do
			local shaped = Shore.reshape(floor, "Classic", original)
			local signature = {}
			for _, b in shaped do
				if b.kind == "LeftLane" or b.kind == "RightLane" then
					table.insert(signature, string.format("%g:%g:%g:%g", b.minX, b.maxX, b.minZ, b.maxZ))
				end
			end
			local key = table.concat(signature, "|")
			check.falsy(signatures[key], tostring(floor))
			signatures[key] = true
			check.deepEqual(shaped, mapFor(floor, "Classic", "Circle").rects)
		end
		check.deepEqual(original, mapFor(0, "Classic", "Circle").rects)
	end)

	t.test("a mob footprint crosses a seam but cannot span a water notch", function()
		local map = mapFor(1, "Classic", "Circle")
		map.bossArenaRadius = 0
		map.rects = {
			{ id = "North", kind = "CenterLane", minX = -8, maxX = 8, minZ = -8, maxZ = 0 },
			{ id = "South", kind = "CenterLane", minX = -8, maxX = 8, minZ = 0, maxZ = 8 },
		}
		check.truthy(Terrain.isWalkablePoint(0, 0, map, 2.5))
		map.rects[2].minZ = 1
		check.falsy(Terrain.isWalkablePoint(0, 0, map, 2.5))
		local x, z = Terrain.clampToWalkable(0, 0, map, 2)
		check.truthy(Terrain.isWalkablePoint(x, z, map, 2))
		check.equal(z, -2)
	end)

	local shapes: { Layout.ArenaShapeId } = { "Circle", "Octagon", "SquareCourt" }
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
		t.test(
			variant .. " keeps bridge extents, unique plates and the wall budget in every biome and arena",
			function()
				local before = mapFor(0, variant, "Circle")
				before.bossArenaRadius = 0
				local fixed = anchors(before.rects)
				for floor = 1, 13, 3 do
					for _, shape in shapes do
						local map = mapFor(floor, variant, shape)
						local label = string.format("B%d %s %s", floor, variant, shape)
						check.deepEqual(anchors(map.rects), fixed, label)
						local ids = {}
						for index, a in map.rects do
							check.falsy(ids[a.id], label .. " " .. a.id)
							ids[a.id] = true
							check.truthy(a.maxX - a.minX >= 1 and a.maxZ - a.minZ >= 1, label)
							for _, x in { a.minX + 0.01, a.maxX - 0.01 } do
								for _, z in { a.minZ + 0.01, a.maxZ - 0.01 } do
									check.truthy(
										Terrain.isWalkablePoint(x, z, before),
										label .. " outside original " .. a.id
									)
								end
							end
							for j = 1, index - 1 do
								local b = map.rects[j]
								check.truthy(
									a.maxX <= b.minX or b.maxX <= a.minX or a.maxZ <= b.minZ or b.maxZ <= a.minZ,
									label .. " overlap " .. a.id .. " " .. b.id
								)
							end
						end
						local parts = Terrain.estimateDungeonInstanceParts(map)
						check.truthy(parts <= 240, label .. " parts " .. parts)
					end
				end
			end
		)
	end
end
