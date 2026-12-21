--!strict

local BiomePathRules = require("../../src/ReplicatedStorage/Shared/Rules/BiomePathRules")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local GroundPatchRules = require("../../src/ReplicatedStorage/Shared/Rules/GroundPatchRules")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")

local FLOORS = {
	{ 1, "Classic", "Circle" },
	{ 2, "NarrowCenter", "Circle" },
	{ 3, "WideCenter", "Octagon" },
	{ 4, "TwinBridge", "Circle" },
	{ 5, "SteppingIsles", "SquareCourt" },
	{ 6, "RingSanctuary", "Octagon" },
	{ 7, "ZigZagCauseway", "Circle" },
	{ 8, "SunkenCourtyard", "SquareCourt" },
	{ 9, "TwinBridge", "Octagon" },
	{ 10, "PinchedGate", "Octagon" },
	{ 11, "ZigZagCauseway", "SquareCourt" },
	{ 12, "RingSanctuary", "Circle" },
	{ 13, "SteppingIsles", "Circle" },
	{ 14, "SunkenCourtyard", "SquareCourt" },
	{ 15, "PinchedGate", "Octagon" },
}

local WIDTHS = { 14, 12, 14, 16, 14 }
local BOWS = {
	{ 10, -6 },
	{ -8, 12 },
	{ 12, -10 },
	{ 8, 8 },
	{ 12, 4 },
}

type Point = { x: number, z: number }

local function zoneOf(floor: number): number
	return math.ceil(floor / 3)
end

local function build(floor: number, variant: string, shape: string)
	local layout = DungeonLayoutRules.computeFloorLayout(floor, -500 * floor, 500, {
		bossArenaDiameter = 150,
		portalToBossDist = 180,
		arenaShape = shape :: any,
	})
	local map = LegoTerrainRules.computeDungeonWalkableMap(layout, variant, false)
	return layout, map
end

local function dist(a: Point, b: Point): number
	local dx = a.x - b.x
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function ends(patch: GroundPatchRules.Patch): (Point, Point)
	local dirX = math.sin(patch.yaw)
	local dirZ = math.cos(patch.yaw)
	local half = patch.d * 0.5
	return { x = patch.x - dirX * half, z = patch.z - dirZ * half }, {
		x = patch.x + dirX * half,
		z = patch.z + dirZ * half,
	}
end

local function findRect(map: LegoTerrainRules.DungeonWalkableMap, id: string): LegoTerrainRules.Rect2D?
	for _, rect in map.rects do
		if rect.id == id then
			return rect
		end
	end
	return nil
end

local function blocked(map: LegoTerrainRules.DungeonWalkableMap, x: number, z: number): boolean
	local dx = x - map.bossArenaCenterX
	local dz = z - map.bossArenaCenterZ
	if DungeonLayoutRules.containsArenaOffset(map.bossArenaShape, dx, dz, map.bossArenaRadius) then
		return true
	end
	local rune = map.bossArenaRadius * 0.92
	if math.abs(dx) <= rune and math.abs(dz) <= rune then
		return true
	end
	local onLand = false
	for _, rect in map.rects do
		local inside = x >= rect.minX - 1e-4
			and x <= rect.maxX + 1e-4
			and z >= rect.minZ - 1e-4
			and z <= rect.maxZ + 1e-4
		if inside and (rect.kind == "Bridge" or rect.kind == "StartPlaza") then
			return true
		end
		if inside and (rect.kind == "CenterLane" or rect.kind == "LeftLane" or rect.kind == "RightLane") then
			onLand = true
		end
	end
	return not onLand
end

local function footprintSamples(patch: GroundPatchRules.Patch): { Point }
	local outline = GroundPatchRules.footprint(patch)
	local samples: { Point } = {}
	for index = 1, #outline do
		local nextPoint = outline[index % #outline + 1]
		local span = dist(outline[index], nextPoint)
		local steps = math.max(1, math.ceil(span))
		for step = 0, steps do
			local t = step / steps
			table.insert(samples, {
				x = outline[index].x + (nextPoint.x - outline[index].x) * t,
				z = outline[index].z + (nextPoint.z - outline[index].z) * t,
			})
		end
	end
	return samples
end

local function project(points: { Point }, axisX: number, axisZ: number): (number, number)
	local lo = math.huge
	local hi = -math.huge
	for _, point in points do
		local value = point.x * axisX + point.z * axisZ
		lo = math.min(lo, value)
		hi = math.max(hi, value)
	end
	return lo, hi
end

local function overlaps(left: { Point }, right: { Point }): boolean
	local function separate(poly: { Point }, other: { Point }): boolean
		for index = 1, #poly do
			local nextPoint = poly[index % #poly + 1]
			local edgeX = nextPoint.x - poly[index].x
			local edgeZ = nextPoint.z - poly[index].z
			local length = math.sqrt(edgeX * edgeX + edgeZ * edgeZ)
			if length > 1e-8 then
				local axisX = -edgeZ / length
				local axisZ = edgeX / length
				local loA, hiA = project(poly, axisX, axisZ)
				local loB, hiB = project(other, axisX, axisZ)
				if hiA <= loB + 0.12 or hiB <= loA + 0.12 then
					return true
				end
			end
		end
		return false
	end
	return not separate(left, right) and not separate(right, left)
end

local function nearestEnd(patches: { GroundPatchRules.Patch }, target: Point): number
	local best = math.huge
	for _, patch in patches do
		if patch.shape == "Strip" then
			local a, b = ends(patch)
			best = math.min(best, dist(a, target), dist(b, target))
		end
	end
	return best
end

local function outward(dx: number, dz: number, side: number): Point
	local length = math.sqrt(dx * dx + dz * dz)
	local px = -dz / length
	local pz = dx / length
	if px * side < 0 then
		px = -px
		pz = -pz
	end
	return { x = px, z = pz }
end

local function signature(patches: { GroundPatchRules.Patch }): string
	local parts = {}
	for _, patch in patches do
		table.insert(
			parts,
			string.format(
				"%s:%s:%.4f:%.4f:%.4f:%.4f:%.5f:%.4f",
				patch.shape,
				patch.role,
				patch.x,
				patch.z,
				patch.w,
				patch.d,
				patch.yaw,
				patch.topY
			)
		)
	end
	return table.concat(parts, "|")
end

local function rectSignature(map: LegoTerrainRules.DungeonWalkableMap): string
	local parts = {}
	for _, rect in map.rects do
		table.insert(
			parts,
			string.format("%s:%.4f:%.4f:%.4f:%.4f", rect.id, rect.minX, rect.maxX, rect.minZ, rect.maxZ)
		)
	end
	return table.concat(parts, "|")
end

return function(t: any)
	local assert = t.assert

	t.test("rejects an invalid map without touching a valid layout", function()
		local layout, map = build(1, "Classic", "Circle")
		local before = rectSignature(map)
		local eliteX = layout.leftElitePos.x
		assert.equal(#BiomePathRules.plan(nil :: any, map), 0)
		assert.equal(#BiomePathRules.plan(layout, nil :: any), 0)
		assert.equal(#BiomePathRules.plan(layout, { rects = {} } :: any), 0)
		local broken = table.clone(map)
		broken.originY = 0 / 0
		assert.equal(#BiomePathRules.plan(layout, broken), 0)
		local lobby = table.clone(layout)
		lobby.floor = 0
		assert.equal(#BiomePathRules.plan(lobby, map), 0)
		lobby.floor = 16
		assert.equal(#BiomePathRules.plan(lobby, map), 0)
		assert.equal(rectSignature(map), before)
		assert.equal(layout.leftElitePos.x, eliteX)
		assert.equal(layout.floor, 1)
	end)

	t.test("paves all 15 floors once, wide, and off the decks", function()
		for _, row in FLOORS do
			local floor, variant, shape = row[1], row[2], row[3]
			local layout, map = build(floor, variant, shape)
			local before = rectSignature(map)
			local elite = layout.leftElitePos.x
			local patches = BiomePathRules.plan(layout, map)
			assert.equal(signature(patches), signature(BiomePathRules.plan(layout, map)), "stable " .. floor)
			assert.equal(rectSignature(map), before, "map " .. floor)
			assert.equal(layout.leftElitePos.x, elite, "layout " .. floor)
			assert.truthy(#patches > 0 and #patches <= 72, "budget " .. floor)

			local zone = zoneOf(floor)
			local width = WIDTHS[zone]
			local baseY = LegoTerrainRules.dungeonSurface(map.originY, "Island").topY
			local lanes = { left = false, center = false, right = false }
			local shapes: { [string]: boolean } = {}
			local heights: { [string]: boolean } = {}
			local small = 0
			local wideDisc = false
			local byLayer: { [number]: { GroundPatchRules.Patch } } = { {}, {}, {} }
			for _, patch in patches do
				shapes[patch.shape] = true
				local layer = math.floor((patch.topY - baseY) / 0.035 + 0.5)
				heights[tostring(layer)] = true
				assert.truthy(layer >= 1 and layer <= 3, "layer " .. floor)
				assert.near(patch.topY, baseY + 0.035 * layer, 1e-6)
				assert.equal(patch.thickness, 0.05)
				if patch.role == "Path" then
					assert.equal(patch.w, width, "path width " .. floor)
					if patch.x < -40 then
						lanes.left = true
					elseif patch.x > 40 then
						lanes.right = true
					else
						lanes.center = true
						local a, b = ends(patch)
						assert.near(a.x, map.bossArenaCenterX, 0.05, "center line " .. floor)
						assert.near(b.x, map.bossArenaCenterX, 0.05, "center line " .. floor)
					end
				elseif patch.role == "Rim" then
					assert.equal(patch.w, width + 4, "rim width " .. floor)
				end
				if patch.shape == "Disc" and patch.w >= width then
					wideDisc = true
				end
				if patch.role == "Patch" and patch.w <= 8 then
					small += 1
				end
				table.insert(byLayer[layer], patch)
				for _, sample in footprintSamples(patch) do
					assert.truthy(
						not blocked(map, sample.x, sample.z),
						string.format("deck %d %.2f %.2f", floor, sample.x, sample.z)
					)
				end
			end
			assert.truthy(lanes.left and lanes.center and lanes.right, "lanes " .. floor)
			local shapeCount = 0
			for _ in shapes do
				shapeCount += 1
			end
			local heightCount = 0
			for _ in heights do
				heightCount += 1
			end
			assert.truthy(shapeCount >= 2, "shapes " .. floor)
			assert.equal(heightCount, 3, "heights " .. floor)
			assert.truthy(wideDisc, "plaza " .. floor)
			assert.truthy(small <= 2, "sprinkle " .. floor)
			for layer = 1, 3 do
				local group = byLayer[layer]
				for index = 1, #group do
					for other = index + 1, #group do
						local hit =
							overlaps(GroundPatchRules.footprint(group[index]), GroundPatchRules.footprint(group[other]))
						assert.truthy(not hit, string.format("overlap %d L%d", floor, layer))
					end
				end
			end
		end
	end)

	t.test("bows the outer lanes and keeps the listed offsets when they fit", function()
		local layout, map = build(1, "Classic", "Circle")
		local patches = BiomePathRules.plan(layout, map)
		local bridge = findRect(map, "StartWestBridge")
		assert.truthy(bridge)
		local mouth = { x = (bridge :: any).minX - 0.4, z = ((bridge :: any).minZ + (bridge :: any).maxZ) * 0.5 }
		local goal = { x = layout.leftElitePos.x, z = layout.leftElitePos.z }
		local perp = outward(goal.x - mouth.x, goal.z - mouth.z, -1)
		local expected = {
			{
				x = mouth.x + (goal.x - mouth.x) / 3 + perp.x * BOWS[1][1],
				z = mouth.z + (goal.z - mouth.z) / 3 + perp.z * BOWS[1][1],
			},
			{
				x = mouth.x + (goal.x - mouth.x) * 2 / 3 + perp.x * BOWS[1][2],
				z = mouth.z + (goal.z - mouth.z) * 2 / 3 + perp.z * BOWS[1][2],
			},
		}
		for _, point in expected do
			local best = math.huge
			for _, patch in patches do
				best = math.min(best, dist({ x = patch.x, z = patch.z }, point))
			end
			assert.truthy(best <= 1.5, "bow")
		end
		local right = findRect(map, "StartEastBridge")
		assert.truthy(right)
		local rightMouth = { x = (right :: any).maxX + 0.4, z = ((right :: any).minZ + (right :: any).maxZ) * 0.5 }
		local shrine = { x = layout.rightShrinePos.x, z = layout.rightShrinePos.z }
		local rightPerp = outward(shrine.x - rightMouth.x, shrine.z - rightMouth.z, 1)
		local rightBow = {
			x = rightMouth.x + (shrine.x - rightMouth.x) / 3 + rightPerp.x * BOWS[1][1],
			z = rightMouth.z + (shrine.z - rightMouth.z) / 3 + rightPerp.z * BOWS[1][1],
		}
		local best = math.huge
		for _, patch in patches do
			best = math.min(best, dist({ x = patch.x, z = patch.z }, rightBow))
		end
		assert.truthy(best <= 1.5, "right bow")
	end)

	t.test("meets split-island, zigzag, and offset-door land edges within 1 stud", function()
		local function checkMouth(
			floor: number,
			variant: string,
			shape: string,
			id: string,
			axis: string,
			high: boolean
		)
			local layout, map = build(floor, variant, shape)
			local patches = BiomePathRules.plan(layout, map)
			local rect = findRect(map, id)
			assert.truthy(rect, id)
			local block = rect :: LegoTerrainRules.Rect2D
			local target: Point
			if axis == "X" then
				target = {
					x = if high then block.maxX else block.minX,
					z = (block.minZ + block.maxZ) * 0.5,
				}
			else
				target = {
					x = (block.minX + block.maxX) * 0.5,
					z = if high then block.maxZ else block.minZ,
				}
			end
			local gap = nearestEnd(patches, target)
			assert.truthy(gap <= 1, string.format("%s %s %.2f", id, floor, gap))
		end

		for _, floor in { 5, 13 } do
			local variant = "SteppingIsles"
			local shape = if floor == 5 then "SquareCourt" else "Circle"
			for _, id in
				{
					"CenterNorthBridge",
					"CenterSouthBridge",
					"LeftNorthBridge",
					"LeftSouthBridge",
					"RightNorthBridge",
					"RightSouthBridge",
				}
			do
				checkMouth(floor, variant, shape, id, "Z", true)
				checkMouth(floor, variant, shape, id, "Z", false)
			end
			checkMouth(floor, variant, shape, "StartWestBridge", "X", false)
			checkMouth(floor, variant, shape, "BossWestBridge", "X", false)
		end

		for _, floor in { 7, 11 } do
			local shape = if floor == 7 then "Circle" else "SquareCourt"
			checkMouth(floor, "ZigZagCauseway", shape, "StartWestBridge", "X", false)
			checkMouth(floor, "ZigZagCauseway", shape, "BossEastBridge", "X", true)
			local layout, map = build(floor, "ZigZagCauseway", shape)
			local patches = BiomePathRules.plan(layout, map)
			local bridge = findRect(map, "StartWestBridge") :: LegoTerrainRules.Rect2D
			local mouth = { x = bridge.minX - 0.4, z = (bridge.minZ + bridge.maxZ) * 0.5 }
			local goal = { x = layout.leftElitePos.x, z = layout.leftElitePos.z }
			local side = -1
			local perp = outward(goal.x - mouth.x, goal.z - mouth.z, side)
			local chord = { x = goal.x - mouth.x, z = goal.z - mouth.z }
			local length = math.sqrt(chord.x * chord.x + chord.z * chord.z)
			local peak = 0
			for _, patch in patches do
				if patch.role == "Patch" and patch.x < -40 then
					local along = ((patch.x - mouth.x) * chord.x + (patch.z - mouth.z) * chord.z) / length
					local lateral = (patch.x - mouth.x) * perp.x + (patch.z - mouth.z) * perp.z
					if along > 10 and along < length - 10 then
						peak = math.max(peak, math.abs(lateral))
					end
				end
			end
			assert.truthy(peak >= 4, "bend " .. floor)
		end

		for _, floor in { 4, 9 } do
			local shape = if floor == 4 then "Circle" else "Octagon"
			checkMouth(floor, "TwinBridge", shape, "BossWestBridge", "X", false)
			checkMouth(floor, "TwinBridge", shape, "BossEastBridge", "X", true)
			local _, map = build(floor, "TwinBridge", shape)
			local west = findRect(map, "BossWestBridge") :: LegoTerrainRules.Rect2D
			local east = findRect(map, "BossEastBridge") :: LegoTerrainRules.Rect2D
			assert.near((east.minZ + east.maxZ) * 0.5 - (west.minZ + west.maxZ) * 0.5, 20, 1e-6)
		end
	end)

	t.test("counts one part per patch at the default height with rotated corners", function()
		local function world(patch: GroundPatchRules.Patch, lx: number, lz: number): Point
			local cosine = math.cos(patch.yaw)
			local sine = math.sin(patch.yaw)
			return {
				x = patch.x + lx * cosine + lz * sine,
				z = patch.z - lx * sine + lz * cosine,
			}
		end

		local function expectOutline(patch: GroundPatchRules.Patch): { Point }
			local points: { Point } = {}
			local function push(lx: number, lz: number)
				table.insert(points, world(patch, lx, lz))
			end
			if patch.shape == "Strip" then
				local halfW = patch.w * 0.5
				local halfD = patch.d * 0.5
				push(-halfW, -halfD)
				push(halfW, -halfD)
				push(halfW, halfD)
				push(-halfW, halfD)
			elseif patch.shape == "Wedge" then
				local halfW = patch.w * 0.5
				local halfD = patch.d * 0.5
				push(-halfW, -halfD)
				push(halfW, -halfD)
				push(-halfW, halfD)
			else
				local radius = patch.w * 0.5
				local step = (2 * math.pi) / 16
				for index = 0, 15 do
					local theta = index * step
					push(radius * math.cos(theta), radius * math.sin(theta))
				end
			end
			return points
		end

		local function assertOutline(patch: GroundPatchRules.Patch, expected: { Point })
			local outline = GroundPatchRules.footprint(patch)
			assert.equal(#outline, #expected)
			for index, point in expected do
				assert.near(outline[index].x, point.x, 1e-6)
				assert.near(outline[index].z, point.z, 1e-6)
			end
		end

		local diagonal = GroundPatchRules.segment({ x = 0, z = 0 }, { x = 3, z = 4 }, 2, -0.22, 2, "Path")
		assert.truthy(diagonal)
		local strip = diagonal :: GroundPatchRules.Patch
		assert.equal(strip.thickness, 0.05)
		assert.near(strip.topY, -0.15, 1e-9)
		assert.near(strip.topY - strip.thickness * 0.5, -0.175, 1e-9)
		assertOutline(strip, {
			{ x = -0.8, z = 0.6 },
			{ x = 0.8, z = -0.6 },
			{ x = 3.8, z = 3.4 },
			{ x = 2.2, z = 4.6 },
		})

		local cut = GroundPatchRules.corner({ x = 10, z = -4 }, 8, 6, math.pi * 0.5, -0.22, 3, "Patch")
		assert.truthy(cut)
		local wedge = cut :: GroundPatchRules.Patch
		assert.near(wedge.topY, -0.115, 1e-9)
		assert.near(wedge.topY - wedge.thickness * 0.5, -0.14, 1e-9)
		assertOutline(wedge, {
			{ x = 7, z = 0 },
			{ x = 7, z = -8 },
			{ x = 13, z = 0 },
		})

		local cap = GroundPatchRules.cap({ x = 2, z = 5 }, 8, -0.22, 1, "Rim")
		assert.truthy(cap)
		local disc = cap :: GroundPatchRules.Patch
		assert.equal(#GroundPatchRules.footprint(disc), 16)
		assert.near(disc.topY - disc.thickness * 0.5, -0.21, 1e-9)
		assertOutline(disc, expectOutline(disc))
		local cardinal = GroundPatchRules.footprint(disc)
		assert.near(cardinal[1].x, 6, 1e-6)
		assert.near(cardinal[1].z, 5, 1e-6)
		assert.near(cardinal[5].x, 2, 1e-6)
		assert.near(cardinal[5].z, 9, 1e-6)
		assert.near(cardinal[9].x, -2, 1e-6)
		assert.near(cardinal[9].z, 5, 1e-6)
		assert.near(cardinal[13].x, 2, 1e-6)
		assert.near(cardinal[13].z, 1, 1e-6)

		for _, row in FLOORS do
			local floor, variant, shape = row[1], row[2], row[3]
			local layout, map = build(floor, variant, shape)
			local budget = LegoTerrainRules.estimateDungeonInstanceParts(map)
			local patches = BiomePathRules.plan(layout, map)
			local partCount = 0
			assert.equal(LegoTerrainRules.estimateDungeonInstanceParts(map), budget, "plates " .. floor)
			assert.truthy(budget <= 240, "budget " .. floor)
			local baseY = LegoTerrainRules.dungeonSurface(map.originY, "Island").topY
			for _, patch in patches do
				if patch.shape == "Disc" or patch.shape == "Strip" or patch.shape == "Wedge" then
					partCount += 1
				end
				assert.equal(patch.thickness, 0.05, "thickness " .. floor)
				local layer = math.floor((patch.topY - baseY) / 0.035 + 0.5)
				assert.near(patch.topY, baseY + 0.035 * layer, 1e-6, "height " .. floor)
				assert.near(patch.topY - patch.thickness * 0.5, patch.topY - 0.025, 1e-9, "center " .. floor)
				assertOutline(patch, expectOutline(patch))
			end
			assert.truthy(partCount > 0 and partCount <= 72, "parts " .. floor)
			assert.equal(partCount, #patches, "one part " .. floor)
		end
	end)
end
