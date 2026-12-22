--!strict
-- TASK-136/149: check the routes and the decoration plan on the same B1F–B15F maps.
-- Grid search uses the union of plates. Insetting each plate by its own margin would open a gap
-- along a shared edge and report a false disconnect.

local fs = require("@lune/fs")
local CsvParser = require("../../src/ReplicatedStorage/Core/CsvParser")
local DungeonLayoutRules = require("../../src/ReplicatedStorage/Shared/Rules/DungeonLayoutRules")
local DungeonTableLoader = require("../../src/ReplicatedStorage/Shared/Config/DungeonTableLoader")
local LegoTerrainRules = require("../../src/ReplicatedStorage/Shared/Rules/LegoTerrainRules")
local Profiles = require("../../src/ReplicatedStorage/Shared/Config/EnvironmentProfiles")
local Paths = require("../../src/ReplicatedStorage/Shared/Rules/BiomePathRules")
local Environment = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentRules")
local Placements = require("../../src/ReplicatedStorage/Shared/Rules/EnvironmentPlacementRules")
local Boxes = require("../../src/ReplicatedStorage/Shared/Rules/SceneryBoxRules")
local Water = require("../../src/ReplicatedStorage/Shared/Rules/WaterFlowRules")
local Garden = require("../../src/ReplicatedStorage/Shared/Rules/LobbyGardenRules")

local TABLE_ROOT = "src/ReplicatedStorage/Shared/Table/"
local GRID = 2
local SLOT_HEIGHTS = { -500, -1500 }
local EXPECTED_VARIANTS = {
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
local EXPECTED_ARENAS = { "Circle", "Octagon", "SquareCourt" }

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

local function gridIndex(value: number): number
	return math.round(value / GRID)
end

local function cacheKey(x: number, z: number): number
	return math.round(x * 2) * 8192 + math.round(z * 2)
end

local function reachable(
	map: LegoTerrainRules.DungeonWalkableMap,
	from: DungeonLayoutRules.Vec3,
	to: DungeonLayoutRules.Vec3
): boolean
	local cache: { [number]: boolean } = {}
	local function occupied(x: number, z: number): boolean
		local key = cacheKey(x, z)
		local hit = cache[key]
		if hit ~= nil then
			return hit
		end
		local value = LegoTerrainRules.isWalkablePoint(x, z, map)
		cache[key] = value
		return value
	end

	local function nearestCell(point: DungeonLayoutRules.Vec3): (number?, number?)
		local ix = gridIndex(point.x)
		local iz = gridIndex(point.z)
		local bestIx: number? = nil
		local bestIz: number? = nil
		local bestDist = math.huge
		for dx = -1, 1 do
			for dz = -1, 1 do
				local cx = (ix + dx) * GRID
				local cz = (iz + dz) * GRID
				if occupied(cx, cz) then
					local dist = (cx - point.x) ^ 2 + (cz - point.z) ^ 2
					if dist < bestDist then
						bestDist = dist
						bestIx = ix + dx
						bestIz = iz + dz
					end
				end
			end
		end
		return bestIx, bestIz
	end

	local sx, sz = nearestCell(from)
	local gx, gz = nearestCell(to)
	if sx == nil or sz == nil or gx == nil or gz == nil then
		return false
	end
	if sx == gx and sz == gz then
		return true
	end

	local visited: { [number]: boolean } = {}
	local function mark(ix: number, iz: number): number
		return ix * 8192 + iz
	end
	local qx = { sx }
	local qz = { sz }
	visited[mark(sx, sz)] = true
	local head = 1
	while head <= #qx do
		local ix = qx[head]
		local iz = qz[head]
		head += 1
		local ax = ix * GRID
		local az = iz * GRID
		local neighbors = { ix + 1, iz, ix - 1, iz, ix, iz + 1, ix, iz - 1 }
		for step = 0, 3 do
			local jx = neighbors[step * 2 + 1]
			local jz = neighbors[step * 2 + 2]
			local id = mark(jx, jz)
			if visited[id] ~= true then
				visited[id] = true
				local bx = jx * GRID
				local bz = jz * GRID
				if occupied(bx, bz) and occupied((ax + bx) * 0.5, (az + bz) * 0.5) then
					if jx == gx and jz == gz then
						return true
					end
					table.insert(qx, jx)
					table.insert(qz, jz)
				end
			end
		end
	end
	return false
end

return function(t: any)
	local assert = t.assert
	local data = DungeonTableLoader.build(loadTables())
	local byFloor: { [number]: DungeonTableLoader.FloorConfig } = {}
	for _, row in data.floorList do
		byFloor[row.floor] = row
	end

	local function layoutOptions(row: DungeonTableLoader.FloorConfig): DungeonLayoutRules.LayoutOptions
		return {
			bossArenaDiameter = row.bossArenaDiameter,
			portalToBossDist = row.portalToBossDist,
			arenaShape = row.arenaShape,
		}
	end

	local function buildLayout(row: DungeonTableLoader.FloorConfig, originY: number): DungeonLayoutRules.FloorLayout
		return DungeonLayoutRules.computeFloorLayout(row.floor, originY, 500, layoutOptions(row))
	end

	local function cloneMap(
		map: LegoTerrainRules.DungeonWalkableMap,
		rects: { LegoTerrainRules.Rect2D },
		arenaRadius: number
	): LegoTerrainRules.DungeonWalkableMap
		return {
			originY = map.originY,
			worldSize = map.worldSize,
			variant = map.variant,
			rects = rects,
			bossArenaCenterX = map.bossArenaCenterX,
			bossArenaCenterZ = map.bossArenaCenterZ,
			bossArenaRadius = arenaRadius,
			bossArenaShape = map.bossArenaShape,
			waterLevelY = map.waterLevelY,
			waterWalls = {},
		}
	end

	local function filterLane(
		map: LegoTerrainRules.DungeonWalkableMap,
		laneKind: LegoTerrainRules.RectKind,
		tokens: { string }
	): LegoTerrainRules.DungeonWalkableMap
		local rects: { LegoTerrainRules.Rect2D } = {}
		for _, block in map.rects do
			local keep = block.kind == "StartPlaza" or block.kind == laneKind
			if not keep and block.kind == "Bridge" then
				for _, token in tokens do
					if string.find(block.id, token, 1, true) ~= nil then
						keep = true
						break
					end
				end
			end
			if keep then
				table.insert(rects, block)
			end
		end
		-- Arena interior is omitted so a route cannot cut across the boss floor.
		return cloneMap(map, rects, 0)
	end

	local function doorway(
		layout: DungeonLayoutRules.FloorLayout,
		id: DungeonLayoutRules.BossDoorwayId
	): DungeonLayoutRules.BossArenaDoorway
		for _, door in layout.bossDoorways do
			if door.id == id then
				return door
			end
		end
		error("missing doorway " .. id, 2)
	end

	local function routeLabel(
		floor: number,
		originY: number,
		segment: string,
		from: DungeonLayoutRules.Vec3,
		to: DungeonLayoutRules.Vec3
	): string
		return string.format(
			"floor %d slot %.0f %s (%.2f, %.2f) -> (%.2f, %.2f)",
			floor,
			originY,
			segment,
			from.x,
			from.z,
			to.x,
			to.z
		)
	end

	local function requireReach(
		map: LegoTerrainRules.DungeonWalkableMap,
		from: DungeonLayoutRules.Vec3,
		to: DungeonLayoutRules.Vec3,
		floor: number,
		originY: number,
		segment: string
	)
		assert.truthy(reachable(map, from, to), routeLabel(floor, originY, segment, from, to))
	end

	local function requireLine(
		map: LegoTerrainRules.DungeonWalkableMap,
		from: DungeonLayoutRules.Vec3,
		to: DungeonLayoutRules.Vec3,
		floor: number,
		originY: number,
		segment: string
	)
		local dx = to.x - from.x
		local dz = to.z - from.z
		local length = math.sqrt(dx * dx + dz * dz)
		local steps = math.max(1, math.ceil(length / GRID))
		for step = 0, steps do
			local factor = step / steps
			local x = from.x + dx * factor
			local z = from.z + dz * factor
			assert.truthy(
				LegoTerrainRules.isWalkablePoint(x, z, map),
				string.format("floor %d slot %.0f %s line (%.2f, %.2f)", floor, originY, segment, x, z)
			)
		end
	end

	local function nearlyEqual(a: number, b: number): boolean
		return math.abs(a - b) <= 1e-4
	end

	local function sharedSpan(a0: number, a1: number, b0: number, b1: number): (number?, number?)
		local lo = math.max(a0, b0)
		local hi = math.min(a1, b1)
		if hi - lo >= GRID then
			return lo, hi
		end
		return nil, nil
	end

	local function blocked(map: LegoTerrainRules.DungeonWalkableMap, x: number, z: number): boolean
		for _, w in map.waterWalls do
			if w.isSafetyBarrier then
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

	local function assertSharedEdges(map: LegoTerrainRules.DungeonWalkableMap, floor: number, originY: number)
		local function contact(
			first: LegoTerrainRules.Rect2D,
			second: LegoTerrainRules.Rect2D,
			edgeX: number?,
			edgeZ: number?
		)
			local spanLo: number? = nil
			local spanHi: number? = nil
			if edgeX ~= nil then
				spanLo, spanHi = sharedSpan(first.minZ, first.maxZ, second.minZ, second.maxZ)
			else
				spanLo, spanHi = sharedSpan(first.minX, first.maxX, second.minX, second.maxX)
			end
			if spanLo == nil or spanHi == nil or edgeX == nil and edgeZ == nil then
				return
			end
			local mid = (spanLo + spanHi) * 0.5
			local seamX = if edgeX ~= nil then edgeX else mid
			local seamZ = if edgeZ ~= nil then edgeZ else mid
			local label = string.format(
				"floor %d slot %.0f shared %s|%s (%.2f, %.2f)",
				floor,
				originY,
				first.id,
				second.id,
				seamX,
				seamZ
			)
			assert.truthy(LegoTerrainRules.isWalkablePoint(seamX, seamZ, map), label)
			if spanHi - spanLo >= 6 then
				assert.falsy(blocked(map, seamX, seamZ), label .. " internal wall")
				assert.truthy(LegoTerrainRules.isWalkablePoint(seamX, seamZ, map, 2.5), label .. " spawn margin")
				local cx, cz = LegoTerrainRules.clampToWalkable(seamX, seamZ, map, 2)
				assert.equal(cx, seamX, label .. " move X")
				assert.equal(cz, seamZ, label .. " move Z")
			end
			local leftX = seamX
			local leftZ = seamZ
			local rightX = seamX
			local rightZ = seamZ
			if edgeX ~= nil then
				leftX = seamX - 1
				rightX = seamX + 1
			else
				leftZ = seamZ - 1
				rightZ = seamZ + 1
			end
			assert.truthy(LegoTerrainRules.isWalkablePoint(leftX, leftZ, map), label .. " inward")
			assert.truthy(LegoTerrainRules.isWalkablePoint(rightX, rightZ, map), label .. " inward")
			local lix, liz = gridIndex(leftX), gridIndex(leftZ)
			local rix, riz = gridIndex(rightX), gridIndex(rightZ)
			local adjacent = math.abs(lix - rix) + math.abs(liz - riz) <= 1
			assert.truthy(adjacent, label .. " grid")
			if lix ~= rix or liz ~= riz then
				assert.truthy(
					LegoTerrainRules.isWalkablePoint((leftX + rightX) * 0.5, (leftZ + rightZ) * 0.5, map),
					label .. " step"
				)
			end
		end

		local rects = map.rects
		for index, first in rects do
			for other = index + 1, #rects do
				local second = rects[other]
				if nearlyEqual(first.maxX, second.minX) then
					contact(first, second, first.maxX, nil)
				elseif nearlyEqual(second.maxX, first.minX) then
					contact(second, first, second.maxX, nil)
				end
				if nearlyEqual(first.maxZ, second.minZ) then
					contact(first, second, nil, first.maxZ)
				elseif nearlyEqual(second.maxZ, first.minZ) then
					contact(second, first, nil, second.maxZ)
				end
			end
		end
	end

	local function checkCoasts(map: LegoTerrainRules.DungeonWalkableMap, layout: DungeonLayoutRules.FloorLayout)
		local label = "B" .. layout.floor .. " " .. map.variant
		-- Floor zero preserves the pre-reshape variant and its existing cutouts.
		local original = table.clone(layout)
		original.floor = 0
		local before = LegoTerrainRules.computeDungeonWalkableMap(original, map.variant, false)
		for _, side in { -1, 1 } do
			local kind = if side < 0 then "LeftLane" else "RightLane"
			local innerChanged, outerChanged = false, false
			for _, r in map.rects do
				if r.kind ~= kind then
					continue
				end
				local inner, outer = if side < 0 then -r.maxX else r.minX, if side < 0 then -r.minX else r.maxX
				assert.truthy(outer <= 222 and r.minZ >= -216 and r.maxZ <= 230, label .. " moat")
				for _, old in before.rects do
					if old.kind == kind and old.minZ < r.maxZ and old.maxZ > r.minZ then
						local oldInner = if side < 0 then -old.maxX else old.minX
						local oldOuter = if side < 0 then -old.minX else old.maxX
						innerChanged = innerChanged or inner >= oldInner + 6
						outerChanged = outerChanged or outer <= oldOuter - 4
					end
				end
				for _, center in map.rects do
					if center.kind ~= "CenterLane" then
						continue
					end
					local lo, hi = math.max(r.minZ, center.minZ), math.min(r.maxZ, center.maxZ)
					if hi > lo then
						local bank = if side < 0 then -center.minX else center.maxX
						assert.truthy(inner - bank >= 22, label .. " canal width")
						assert.falsy(
							LegoTerrainRules.isWalkablePoint(side * (inner + bank) / 2, (lo + hi) / 2, map),
							label .. " canal"
						)
					end
				end
			end
			assert.truthy(innerChanged and outerChanged, label .. " both edges " .. kind)
		end
		for _, door in layout.bossDoorways do
			for i = 0, 14 do
				local x = door.center.x + math.cos(door.angleRad) * i
				local z = door.center.z + math.sin(door.angleRad) * i
				assert.falsy(blocked(map, x, z), label .. " " .. door.id .. " door")
			end
		end
		-- Probe each exposed side of each plate, including returns shorter than four studs.
		-- The arena uses its own curved rim, checked at the three doors above.
		local function edge(x: number, z: number, nx: number, nz: number, length: number)
			local n = math.ceil(length)
			for i = 1, n do
				local d = length * (i - 0.5) / n
				local px, pz = x + math.abs(nz) * d, z + math.abs(nx) * d
				if not LegoTerrainRules.isWalkablePoint(px + nx * 0.01, pz + nz * 0.01, map) then
					assert.truthy(blocked(map, px, pz), string.format("%s safety %.2f %.2f", label, px, pz))
				end
			end
		end
		for _, r in map.rects do
			edge(r.minX, r.minZ, -1, 0, r.maxZ - r.minZ)
			edge(r.maxX, r.minZ, 1, 0, r.maxZ - r.minZ)
			edge(r.minX, r.minZ, 0, -1, r.maxX - r.minX)
			edge(r.minX, r.maxZ, 0, 1, r.maxX - r.minX)
		end
	end

	local function checkWater(biome: string)
		local spans = LegoTerrainRules.waterTileSpans()
		local layers = Water.layers(biome, false)
		assert.equal(#spans, 2)
		assert.equal(#layers, if biome == "VolcanicDepths" then 1 else 2, biome)
		assert.truthy(#spans * #spans * #layers <= 8, biome)
		assert.equal(#Water.layers(biome, true), 0, biome)
		for _, layer in layers do
			for _, x in spans do
				for _, z in spans do
					local u, v = x.center - x.size / 2, z.center - z.size / 2
					local a, b = Water.offset(layer, 0, u, v)
					local c, d = Water.offset(layer, 5, u, v)
					assert.truthy(c >= 0 and c < layer.period and d >= 0 and d < (layer.periodV or layer.period), biome)
					assert.truthy(a ~= c or b ~= d, biome .. " stationary")
					assert.near(c, (5 * layer.u - u) % layer.period, 1e-6)
					assert.near(d, (5 * layer.v - v) % (layer.periodV or layer.period), 1e-6)
				end
			end
		end
	end

	local function checkPlan(
		row: DungeonTableLoader.FloorConfig,
		layout: DungeonLayoutRules.FloorLayout,
		map: LegoTerrainRules.DungeonWalkableMap
	)
		local label = string.format("B%d slot %d ", layout.floor, map.originY)
		local biome = Environment.resolveBiomeId(layout.floor)
		checkWater(biome)
		local function point(x: number, y: number, z: number)
			assert.truthy(math.abs(x) <= map.worldSize / 2 and math.abs(z) <= map.worldSize / 2, label .. "XZ")
			assert.truthy(math.abs(y - map.originY) < 10, label .. "Y")
		end
		local reserved: { Boxes.Box } = {}
		local function reserve(p: DungeonLayoutRules.Vec3, r: number)
			table.insert(reserved, { x = p.x, y = p.y, z = p.z, w = 2 * r, h = 1, d = 2 * r, yaw = 0 })
		end
		reserve(layout.dungeonEntrance, layout.warpSafeRadius)
		reserve(layout.bossEntrance, layout.bossEntranceSafeRadius)
		reserve(layout.bossArenaCenter, layout.bossArenaRadius + 12)
		reserve(layout.leftElitePos, 16)
		reserve(layout.rightShrinePos, 16)
		for _, door in layout.bossDoorways do
			reserve(door.outsidePos, door.widthStuds / 2 + 4)
		end
		-- Reserve the pack corridor along each segment, including both end caps.
		for _, lane in layout.laneWaypoints do
			for i = 2, #lane do
				local a, b = lane[i - 1], lane[i]
				local dx, dz = b.x - a.x, b.z - a.z
				local diameter = 2 * (14 + 12) -- lateral pack offset + home radius
				table.insert(reserved, {
					x = (a.x + b.x) / 2,
					y = map.originY,
					z = (a.z + b.z) / 2,
					w = diameter,
					h = 1,
					d = math.sqrt(dx * dx + dz * dz) + diameter,
					yaw = math.atan2(dx, dz),
				})
			end
		end
		local rects: { [string]: LegoTerrainRules.Rect2D } = {}
		for _, r in map.rects do
			assert.truthy(r.id ~= "" and rects[r.id] == nil, label .. "duplicate " .. r.id)
			rects[r.id] = r
			point(r.minX, map.originY, r.minZ)
			point(r.maxX, map.originY, r.maxZ)
			assert.truthy(r.minX < r.maxX and r.minZ < r.maxZ, label .. r.id)
			if r.kind == "Bridge" then
				table.insert(reserved, {
					x = (r.minX + r.maxX) / 2,
					y = map.originY,
					z = (r.minZ + r.maxZ) / 2,
					w = r.maxX - r.minX,
					h = 1,
					d = r.maxZ - r.minZ,
					yaw = 0,
				})
			end
		end

		-- Decorative plates are outside the legacy terrain estimator.
		local patches = Paths.plan(layout, map)
		assert.truthy(#patches > 0 and #patches <= 72, label .. "patches " .. #patches)
		for _, p in patches do
			point(p.x, p.topY, p.z)
			assert.truthy(p.w > 0 and p.d > 0 and p.w + p.d + math.abs(p.yaw) < math.huge, label .. "patch")
			if p.role ~= "Patch" then
				table.insert(reserved, { x = p.x, y = p.topY, z = p.z, w = p.w, h = 1, d = p.d, yaw = p.yaw })
			end
		end
		local deck = LegoTerrainRules.bridgeSurface(biome, row.bridgeStyle)
		assert.truthy(#deck.baseMaterial > 0)
		local props: { [string]: boolean } = {}
		for _, spot in Placements.plan(layout, map, patches) do
			local id, pose = spot.id, spot.pose
			point(pose.x, pose.y, pose.z)
			assert.truthy(pose.scale > 0 and pose.scale + math.abs(pose.yaw) < math.huge, label .. id)
			assert.equal(spot.kind, "Prop")
			local boxes = Boxes.worldBoxes(Profiles.get(spot.name), pose)
			assert.truthy(#boxes > 0 and #boxes <= 3, label .. id .. " boxes")
			for _, box in boxes do
				point(box.x, box.y, box.z)
			end
			if spot.kind == "Prop" then
				assert.truthy(id ~= "" and not props[id] and not rects[id], label .. "duplicate " .. id)
				props[id] = true
				assert.truthy(Boxes.allowed(boxes, reserved, 2), label .. "reserved " .. id)
				for _, box in boxes do
					table.insert(reserved, box)
				end
			end
		end
		assert.truthy(next(props) ~= nil, label .. "no props")
	end

	t.test("lobby garden and active water have separate budgets", function()
		local values: { [string]: number } = {}
		for _, row in readRows("ConstDataSheet.txt") do
			local n = tonumber(row.Value)
			if n then
				values[row.Key] = n
			end
		end
		local plan = Garden.plan({
			maxPlayers = values.LobbyMaxPlayers,
			plotCenterDist = values.LobbyPlotCenterDist,
			plotSideLength = values.LobbyPlotSideLength,
			plotDepth = values.LobbyPlotDepth,
			dummyOffset = values.LobbyPlotDummyOffset,
			dummyLateralOffset = values.LobbyPlotDummyLateralOffset,
			groundY = 0,
		}, values.DummyExitOffsetRightStuds)
		assert.truthy(#plan.patches > 0 and #plan.patches <= 96)
		checkWater("Lobby")
	end)

	local function checkFloor(floor: number, originY: number)
		local row = byFloor[floor]
		assert.truthy(row, "missing floor " .. tostring(floor))
		if row == nil then
			return
		end
		local layout = buildLayout(row, originY)
		assert.equal(layout.floor, floor, "floor number")
		assert.equal(layout.originY, originY, "slot height")
		local full = LegoTerrainRules.computeDungeonWalkableMap(layout, row.layoutVariant, true)
		local bare = LegoTerrainRules.computeDungeonWalkableMap(layout, row.layoutVariant, false)
		assert.equal(full.variant, row.layoutVariant)
		assert.equal(bare.variant, row.layoutVariant)
		assert.equal(full.bossArenaShape, row.arenaShape)
		assert.deepEqual(full.rects, bare.rects, string.format("floor %d slot %.0f walls", floor, originY))
		assert.equal(full.bossArenaCenterX, bare.bossArenaCenterX)
		assert.equal(full.bossArenaCenterZ, bare.bossArenaCenterZ)
		assert.equal(full.bossArenaRadius, bare.bossArenaRadius)
		assert.equal(#bare.waterWalls, 0)
		assert.truthy(#full.waterWalls > 0, string.format("floor %d walls", floor))
		local parts = LegoTerrainRules.estimateDungeonInstanceParts(full)
		assert.truthy(parts <= 240, string.format("floor %d slot %.0f parts %d", floor, originY, parts))
		checkPlan(row, layout, full)

		for _, side in { -1, 1 } do
			local canalX = side * 80
			local canalZ = 100
			assert.falsy(
				LegoTerrainRules.isWalkablePoint(canalX, canalZ, full),
				string.format("floor %d canal (%.1f, %.1f)", floor, canalX, canalZ)
			)
			local clampedX, clampedZ = LegoTerrainRules.clampToWalkable(canalX, canalZ, full)
			assert.truthy(
				LegoTerrainRules.isWalkablePoint(clampedX, clampedZ, full),
				string.format("floor %d clamp (%.2f, %.2f)", floor, clampedX, clampedZ)
			)
		end

		local entrance = layout.dungeonEntrance
		local south = doorway(layout, "South")
		local west = doorway(layout, "West")
		local east = doorway(layout, "East")
		local centerMap = filterLane(full, "CenterLane", { "Center" })
		local leftMap = filterLane(full, "LeftLane", { "West", "Left" })
		local rightMap = filterLane(full, "RightLane", { "East", "Right" })

		requireReach(centerMap, entrance, south.outsidePos, floor, originY, "Center-South")
		requireReach(leftMap, entrance, layout.leftElitePos, floor, originY, "Left-Elite")
		requireReach(leftMap, layout.leftElitePos, west.outsidePos, floor, originY, "Left-West")
		requireReach(rightMap, entrance, layout.rightShrinePos, floor, originY, "Right-Shrine")
		requireReach(rightMap, layout.rightShrinePos, east.outsidePos, floor, originY, "Right-East")
		assert.falsy(
			reachable(centerMap, entrance, west.outsidePos),
			routeLabel(floor, originY, "Center detour", entrance, west.outsidePos)
		)
		assert.falsy(
			reachable(leftMap, entrance, east.outsidePos),
			routeLabel(floor, originY, "Left detour", entrance, east.outsidePos)
		)
		assert.falsy(
			reachable(rightMap, entrance, west.outsidePos),
			routeLabel(floor, originY, "Right detour", entrance, west.outsidePos)
		)

		local lanes: { DungeonLayoutRules.DungeonLaneId } = { "Center", "Left", "Right" }
		for _, lane in lanes do
			local points = layout.laneWaypoints[lane]
			for index = 1, #points - 1 do
				requireLine(full, points[index], points[index + 1], floor, originY, lane .. "-segment")
			end
		end
		requireLine(full, south.outsidePos, south.center, floor, originY, "Door-South")
		requireLine(full, west.outsidePos, west.center, floor, originY, "Door-West")
		requireLine(full, east.outsidePos, east.center, floor, originY, "Door-East")
		requireReach(full, south.outsidePos, south.center, floor, originY, "Door-South")
		requireReach(full, west.outsidePos, west.center, floor, originY, "Door-West")
		requireReach(full, east.outsidePos, east.center, floor, originY, "Door-East")

		assertSharedEdges(full, floor, originY)
		if originY == SLOT_HEIGHTS[1] then
			checkCoasts(full, layout)
		end

		-- Sample the rear route directly, so the plaza and boss doors cannot
		-- mask a disconnected shore. Include room for characters at each end.
		local rearCount = 0
		for _, deck in full.rects do
			if deck.id ~= "RearBridge" then
				continue
			end
			rearCount += 1
			assert.equal(deck.kind, "Bridge")
			assert.equal(deck.minZ, -216)
			assert.equal(deck.maxZ, -168)
			assert.truthy(deck.maxZ < full.bossArenaCenterZ - full.bossArenaRadius - 30)
			local crown = LegoTerrainRules.crownPosition(floor, full)
			if crown then
				assert.truthy(crown.z - 9 - deck.maxZ >= 8)
			end
			for _, z in { deck.minZ + 8, (deck.minZ + deck.maxZ) / 2, deck.maxZ - 8 } do
				for x = -150, 150, 2 do
					assert.truthy(LegoTerrainRules.isWalkablePoint(x, z, full, 3), "rear gap B" .. floor)
					assert.falsy(blocked(full, x, z), "rear wall B" .. floor)
				end
			end
		end
		assert.equal(rearCount, 1, "rear crossing B" .. floor)

		local bridgeId = "StartWestBridge"
		local found = false
		for _, block in leftMap.rects do
			if block.id == bridgeId then
				found = true
				assert.equal(block.kind, "Bridge")
			end
		end
		assert.truthy(found, string.format("floor %d missing %s", floor, bridgeId))
		local kept: { LegoTerrainRules.Rect2D } = {}
		for _, block in leftMap.rects do
			if block.id ~= bridgeId then
				table.insert(kept, block)
			end
		end
		local severed = cloneMap(leftMap, kept, 0)
		assert.truthy(LegoTerrainRules.isWalkablePoint(entrance.x, entrance.z, severed))
		assert.truthy(LegoTerrainRules.isWalkablePoint(layout.leftElitePos.x, layout.leftElitePos.z, severed))
		assert.falsy(
			reachable(severed, entrance, layout.leftElitePos),
			string.format("floor %d slot %.0f Left-Elite stayed open without %s", floor, originY, bridgeId)
		)
	end

	t.test("all floors connect the elite and shrine via the rear crossing without the plaza or arena", function()
		for _, row in data.floorList do
			local layout = buildLayout(row, SLOT_HEIGHTS[1])
			local map = LegoTerrainRules.computeDungeonWalkableMap(layout, row.layoutVariant, false)
			local banks = {}
			local rear = nil
			for _, r in map.rects do
				if r.id == "RearBridge" then
					rear = r
				elseif
					r.kind == "LeftLane"
					or r.kind == "RightLane"
					or r.id:match("^Left.*Bridge$")
					or r.id:match("^Right.*Bridge$")
				then
					table.insert(banks, r)
				end
			end
			assert.truthy(rear)
			local isolated = cloneMap(map, banks, 0)
			assert.falsy(reachable(isolated, layout.leftElitePos, layout.rightShrinePos))
			table.insert(banks, rear)
			requireReach(
				isolated,
				layout.leftElitePos,
				layout.rightShrinePos,
				row.floor,
				layout.originY,
				"Elite-Rear-Shrine"
			)
		end
	end)

	t.test("real sheets include 15 floors, 9 variants, and 3 arenas", function()
		assert.equal(data.dungeonSizeStuds, 500)
		assert.equal(LegoTerrainRules.DUNGEON_PART_BUDGET, 240)
		assert.equal(#data.floorList, 15)
		local variants: { [string]: boolean } = {}
		local arenas: { [string]: boolean } = {}
		for index, row in data.floorList do
			assert.equal(row.floor, index)
			variants[row.layoutVariant] = true
			arenas[row.arenaShape] = true
		end
		for _, variant in EXPECTED_VARIANTS do
			assert.truthy(variants[variant], variant)
		end
		for _, shape in EXPECTED_ARENAS do
			assert.truthy(arenas[shape], shape)
		end
		local variantCount = 0
		local arenaCount = 0
		for _ in variants do
			variantCount += 1
		end
		for _ in arenas do
			arenaCount += 1
		end
		assert.equal(variantCount, #EXPECTED_VARIANTS)
		assert.equal(arenaCount, #EXPECTED_ARENAS)
	end)

	t.test("walkable XZ matches at slots -500 and -1500 with or without walls", function()
		for _, row in data.floorList do
			local low = buildLayout(row, -500)
			local high = buildLayout(row, -1500)
			assert.equal(low.floor, row.floor)
			assert.equal(high.floor, row.floor)
			assert.equal(low.originY, -500)
			assert.equal(high.originY, -1500)
			local function samePoint(a: DungeonLayoutRules.Vec3, b: DungeonLayoutRules.Vec3, label: string)
				assert.equal(a.x, b.x, label)
				assert.equal(a.z, b.z, label)
				assert.equal(b.y - a.y, -1000, label)
			end
			samePoint(low.dungeonEntrance, high.dungeonEntrance, "entrance")
			samePoint(low.leftElitePos, high.leftElitePos, "left elite")
			samePoint(low.rightShrinePos, high.rightShrinePos, "right shrine")
			samePoint(low.bossArenaCenter, high.bossArenaCenter, "arena")
			assert.equal(#low.bossDoorways, #high.bossDoorways)
			for index, door in low.bossDoorways do
				local other = high.bossDoorways[index]
				assert.equal(door.id, other.id)
				samePoint(door.center, other.center, door.id)
				samePoint(door.outsidePos, other.outsidePos, door.id .. " outside")
			end
			for _, lane in { "Center", "Left", "Right" } do
				local laneId: DungeonLayoutRules.DungeonLaneId = lane :: DungeonLayoutRules.DungeonLaneId
				local points = low.laneWaypoints[laneId]
				local otherPoints = high.laneWaypoints[laneId]
				assert.equal(#points, #otherPoints, lane)
				for index, point in points do
					samePoint(point, otherPoints[index], lane)
				end
			end

			local lowBare = LegoTerrainRules.computeDungeonWalkableMap(low, row.layoutVariant, false)
			local highBare = LegoTerrainRules.computeDungeonWalkableMap(high, row.layoutVariant, false)
			local label = string.format("floor %d bare", row.floor)
			assert.deepEqual(lowBare.rects, highBare.rects, label)
			assert.equal(lowBare.bossArenaCenterX, highBare.bossArenaCenterX, label)
			assert.equal(lowBare.bossArenaCenterZ, highBare.bossArenaCenterZ, label)
			assert.equal(lowBare.bossArenaRadius, highBare.bossArenaRadius, label)
			assert.equal(lowBare.bossArenaShape, highBare.bossArenaShape, label)
			assert.equal(lowBare.variant, highBare.variant, label)
			assert.equal(lowBare.worldSize, highBare.worldSize, label)
			assert.equal(#lowBare.waterWalls, 0, label)
			assert.equal(#highBare.waterWalls, 0, label)
			assert.equal(lowBare.originY, -500, label)
			assert.equal(highBare.originY, -1500, label)
			assert.equal(highBare.waterLevelY - lowBare.waterLevelY, -1000, label)
		end
	end)

	for _, originY in SLOT_HEIGHTS do
		for _, row in data.floorList do
			t.test(string.format("B%d slot %d keeps its three routes", row.floor, originY), function()
				checkFloor(row.floor, originY)
			end)
		end
	end
end
