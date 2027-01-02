--!strict
-- Field lanes meet on rectangular seams. Cache plate topology once per floor
-- and spread groups across wide bridges instead of stacking on the midpoint.
local loadModule = require :: any
local Terrain = if script then require((script.Parent :: any).LegoTerrainRules) else loadModule("./LegoTerrainRules")
type Rect = Terrain.Rect2D
type Map = Terrain.DungeonWalkableMap

export type Graph = {
	floor: number,
	worldSize: number,
	originY: number,
	variant: string,
	arenaX: number,
	arenaZ: number,
	arenaRadius: number,
	arenaShape: string,
	rectCount: number,
	nextHop: { { number } },
	cost: { { number } },
}

local FieldRouteRules = {}

local INF = 1e12
local FOOTPRINT = 2
local SEAM_INSET = 2.5
local LANE_PITCH = 4.5

local function contains(r: Rect, x: number, z: number): boolean
	return x >= r.minX and x <= r.maxX and z >= r.minZ and z <= r.maxZ
end

local function seam(a: Rect, b: Rect): (number, number, number, number)
	return math.max(a.minX, b.minX), math.min(a.maxX, b.maxX), math.max(a.minZ, b.minZ), math.min(a.maxZ, b.maxZ)
end

local function centroid(r: Rect): (number, number)
	return (r.minX + r.maxX) * 0.5, (r.minZ + r.maxZ) * 0.5
end

local function dist(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function onPlate(map: Map, x: number, z: number): boolean
	for _, rect in map.rects do
		if contains(rect, x, z) then
			return true
		end
	end
	return false
end

local function platesAt(map: Map, x: number, z: number): { number }
	local ids: { number } = {}
	for index, rect in map.rects do
		if contains(rect, x, z) then
			table.insert(ids, index)
		end
	end
	return ids
end

local function nearestPlate(map: Map, x: number, z: number): number
	local best = 1
	local bestDist = math.huge
	for index, rect in map.rects do
		local cx, cz = centroid(rect)
		local d = dist(x, z, cx, cz)
		if d < bestDist then
			bestDist = d
			best = index
		end
	end
	return best
end

local function connected(a: Rect, b: Rect): (boolean, number, number, number)
	local left, right, near, far = seam(a, b)
	if left > right or near > far then
		return false, 0, 0, 0
	end
	local length = math.max(right - left, far - near)
	if length < 4 then
		return false, 0, 0, 0
	end
	local mx, mz = (left + right) * 0.5, (near + far) * 0.5
	local ax, az = centroid(a)
	local bx, bz = centroid(b)
	return true, dist(ax, az, mx, mz) + dist(mx, mz, bx, bz), mx, mz
end

local function footprintClear(map: Map, x: number, z: number, tx: number, tz: number): boolean
	local dx, dz = tx - x, tz - z
	local span = math.sqrt(dx * dx + dz * dz)
	local steps = math.max(1, math.ceil(span / 1.5))
	for i = 0, steps do
		local t = i / steps
		local px, pz = x + dx * t, z + dz * t
		if not Terrain.isWalkablePoint(px, pz, map, FOOTPRINT) or not onPlate(map, px, pz) then
			return false
		end
	end
	return true
end

local function clampAim(map: Map, x: number, z: number): (number, number)
	if Terrain.isWalkablePoint(x, z, map, FOOTPRINT) and onPlate(map, x, z) then
		return x, z
	end
	local cx, cz = Terrain.clampToWalkable(x, z, map, FOOTPRINT)
	if onPlate(map, cx, cz) then
		return cx, cz
	end
	return x, z
end

function FieldRouteRules.build(map: Map, floor: number?): Graph
	local rects = map.rects
	local n = #rects
	local nextHop: { { number } } = {}
	local cost: { { number } } = {}
	for i = 1, n do
		nextHop[i] = {}
		cost[i] = {}
		for j = 1, n do
			nextHop[i][j] = if i == j then i else 0
			cost[i][j] = if i == j then 0 else INF
		end
	end
	for i = 1, n do
		for j = i + 1, n do
			local ok, weight = connected(rects[i], rects[j])
			if ok then
				cost[i][j] = weight
				cost[j][i] = weight
				nextHop[i][j] = j
				nextHop[j][i] = i
			end
		end
	end
	for k = 1, n do
		for i = 1, n do
			if i ~= k then
				local dik = cost[i][k]
				if dik < INF then
					for j = 1, n do
						if j ~= k and j ~= i then
							local via = dik + cost[k][j]
							local hop = nextHop[i][k]
							if
								hop > 0
								and (
									via < cost[i][j] - 1e-9
									or (
										math.abs(via - cost[i][j]) <= 1e-9
										and (nextHop[i][j] == 0 or hop < nextHop[i][j])
									)
								)
							then
								cost[i][j] = via
								nextHop[i][j] = hop
							end
						end
					end
				end
			end
		end
	end
	return {
		floor = if floor ~= nil then floor else 0,
		worldSize = map.worldSize,
		originY = map.originY,
		variant = map.variant,
		arenaX = map.bossArenaCenterX,
		arenaZ = map.bossArenaCenterZ,
		arenaRadius = map.bossArenaRadius,
		arenaShape = tostring(map.bossArenaShape or ""),
		rectCount = n,
		nextHop = nextHop,
		cost = cost,
	}
end

function FieldRouteRules.matches(graph: Graph?, map: Map, floor: number?): boolean
	if graph == nil or type(graph) ~= "table" or type(map) ~= "table" then
		return false
	end
	local wantFloor = if floor ~= nil then floor else 0
	return graph.floor == wantFloor
		and graph.worldSize == map.worldSize
		and graph.originY == map.originY
		and graph.variant == map.variant
		and graph.arenaX == map.bossArenaCenterX
		and graph.arenaZ == map.bossArenaCenterZ
		and graph.arenaRadius == map.bossArenaRadius
		and graph.arenaShape == tostring(map.bossArenaShape or "")
		and graph.rectCount == #map.rects
end

local function lanePoint(fromRect: Rect, toRect: Rect, mobId: number, offset: number): (number, number, number)
	local left, right, near, far = seam(fromRect, toRect)
	local widthX = right - left
	local widthZ = far - near
	local alongX = widthX >= widthZ
	local length = if alongX then widthX else widthZ
	local lo = if alongX then left else near
	local hi = if alongX then right else far
	local inset = math.min(SEAM_INSET, math.max(0, length * 0.5 - 0.05))
	local lanes = math.clamp(math.floor((length - 5) / LANE_PITCH), 1, 4)
	local slot = (math.max(1, math.floor(mobId)) - 1 + math.floor(offset)) % lanes
	if slot < 0 then
		slot += lanes
	end
	local a = lo + inset
	local b = hi - inset
	if b < a then
		a = (lo + hi) * 0.5
		b = a
	end
	local along = a + (b - a) * ((slot + 0.5) / lanes)
	local px = if alongX then along else (left + right) * 0.5
	local pz = if alongX then (near + far) * 0.5 else along
	return px, pz, lanes
end

local function aimThrough(map: Map, px: number, pz: number, toRect: Rect): (number, number)
	local cx, cz = centroid(toRect)
	local dx, dz = cx - px, cz - pz
	local span = math.sqrt(dx * dx + dz * dz)
	if span > 1e-6 then
		local push = math.min(3, span)
		px += dx / span * push
		pz += dz / span * push
	end
	return clampAim(map, px, pz)
end

local function chooseHop(graph: Graph, starts: { number }, dests: { number }, hopSkip: number): (number, number)
	local bestStart, bestDest = starts[1] or 1, dests[1] or 1
	local bestCost = INF
	for _, startId in starts do
		for _, destId in dests do
			local value = graph.cost[startId][destId]
			if
				value < bestCost - 1e-9
				or (
					math.abs(value - bestCost) <= 1e-9
					and (startId < bestStart or (startId == bestStart and destId < bestDest))
				)
			then
				bestCost = value
				bestStart = startId
				bestDest = destId
			end
		end
	end
	if bestStart == bestDest or bestCost >= INF then
		return bestStart, bestStart
	end
	local hop = graph.nextHop[bestStart][bestDest]
	if hopSkip > 0 then
		local ranked: { { number } } = {}
		for neighbor = 1, graph.rectCount do
			if
				neighbor ~= bestStart
				and graph.nextHop[bestStart][neighbor] == neighbor
				and graph.cost[neighbor][bestDest] + 1e-6 < graph.cost[bestStart][bestDest]
			then
				table.insert(ranked, { neighbor, graph.cost[bestStart][neighbor] + graph.cost[neighbor][bestDest] })
			end
		end
		table.sort(ranked, function(a, b)
			if math.abs(a[2] - b[2]) > 1e-9 then
				return a[2] < b[2]
			end
			return a[1] < b[1]
		end)
		if #ranked > 0 then
			local pick = ranked[(hopSkip % #ranked) + 1]
			hop = pick[1]
		end
	end
	if hop == 0 then
		hop = bestStart
	end
	return bestStart, hop
end

local function sharePlate(map: Map, x: number, z: number, tx: number, tz: number): boolean
	for _, rect in map.rects do
		if contains(rect, x, z) and contains(rect, tx, tz) then
			return true
		end
	end
	return false
end

local function throughSeam(map: Map, px: number, pz: number, fromRect: Rect, toRect: Rect): (number, number)
	local left, right, near, far = seam(fromRect, toRect)
	if right - left < 4 then
		px = math.clamp(
			px,
			toRect.minX + math.min(2, (toRect.maxX - toRect.minX) / 2),
			toRect.maxX - math.min(2, (toRect.maxX - toRect.minX) / 2)
		)
	elseif far - near < 4 then
		pz = math.clamp(
			pz,
			toRect.minZ + math.min(2, (toRect.maxZ - toRect.minZ) / 2),
			toRect.maxZ - math.min(2, (toRect.maxZ - toRect.minZ) / 2)
		)
	end
	return clampAim(map, px, pz)
end

local function routePoint(
	map: Map,
	x: number,
	z: number,
	tx: number,
	tz: number,
	graph: Graph,
	mobId: number?,
	offset: number,
	hopSkip: number,
	staging: boolean
): (number, number)
	if (tx - x) ^ 2 + (tz - z) ^ 2 < 4 ^ 2 then
		return tx, tz
	end
	-- Keep nearby packs together across walkable deck seams. Long crossings,
	-- water and recovery still use the bridge lanes.
	if sharePlate(map, x, z, tx, tz) then
		return tx, tz
	end
	if
		not staging
		and offset == 0
		and hopSkip == 0
		and (tx - x) ^ 2 + (tz - z) ^ 2 <= 48 ^ 2
		and footprintClear(map, x, z, tx, tz)
	then
		return tx, tz
	end
	local starts = platesAt(map, x, z)
	if #starts == 0 then
		table.insert(starts, nearestPlate(map, x, z))
	end
	local dests = platesAt(map, tx, tz)
	if #dests == 0 then
		table.insert(dests, nearestPlate(map, tx, tz))
	end
	local startId, hop = chooseHop(graph, starts, dests, hopSkip)
	if hop == startId or hop == 0 then
		if sharePlate(map, x, z, tx, tz) or footprintClear(map, x, z, tx, tz) then
			return clampAim(map, tx, tz)
		end
		local plate = map.rects[startId]
		local cx, cz = centroid(plate)
		return clampAim(map, cx, cz)
	end
	local fromRect = map.rects[startId]
	local toRect = map.rects[hop]
	local px, pz
	if mobId ~= nil then
		px, pz = lanePoint(fromRect, toRect, mobId, if staging then offset + 1 else offset)
		px, pz = aimThrough(map, px, pz, toRect)
	else
		local left, right, near, far = seam(fromRect, toRect)
		px, pz = (left + right) * 0.5, (near + far) * 0.5
	end
	return throughSeam(map, px, pz, fromRect, toRect)
end

local function bannerDetour(map: Map, x: number, z: number, px: number, pz: number): (number, number)
	for _, r in map.rects do
		if r.kind ~= "StartPlaza" then
			continue
		end
		local flagZ = r.maxZ - Terrain.PLAZA_BACK - Terrain.BANNER_INSET
		for _, flagX in { -Terrain.BANNER_X, Terrain.BANNER_X } do
			local dx, dz = px - x, pz - z
			local lenSq = dx * dx + dz * dz
			if lenSq < 1e-6 then
				return px, pz
			end
			local t = ((flagX - x) * dx + (flagZ - z) * dz) / lenSq
			if t <= 0 or t >= 1 then
				continue
			end
			local ox, oz = x + dx * t - flagX, z + dz * t - flagZ
			if ox * ox + oz * oz < 3.5 ^ 2 then
				local side = if ox * dz - oz * dx >= 0 then 1 else -1
				local k = side * 5 / math.sqrt(lenSq)
				return flagX + dz * k, flagZ - dx * k
			end
		end
		break
	end
	return px, pz
end

function FieldRouteRules.nextPoint(
	map: Map,
	x: number,
	z: number,
	tx: number,
	tz: number,
	graph: Graph?,
	mobId: number?,
	offset: number?,
	hopSkip: number?,
	staging: boolean?
): (number, number)
	if x == tx and z == tz then
		return tx, tz
	end
	local resolved = graph
	if resolved == nil or not FieldRouteRules.matches(resolved, map, resolved.floor) then
		resolved = FieldRouteRules.build(map, if resolved ~= nil then resolved.floor else 0)
	end
	local px, pz = routePoint(
		map,
		x,
		z,
		tx,
		tz,
		resolved,
		mobId,
		if offset ~= nil then offset else 0,
		if hopSkip ~= nil then hopSkip else 0,
		staging == true
	)
	return bannerDetour(map, x, z, px, pz)
end

function FieldRouteRules.stagingPoint(
	map: Map,
	x: number,
	z: number,
	tx: number,
	tz: number,
	graph: Graph?,
	mobId: number?
): (number, number)
	local resolved = graph
	if resolved == nil or not FieldRouteRules.matches(resolved, map, resolved.floor) then
		resolved = FieldRouteRules.build(map, if resolved ~= nil then resolved.floor else 0)
	end
	local starts = platesAt(map, x, z)
	if #starts == 0 then
		table.insert(starts, nearestPlate(map, x, z))
	end
	local plate = map.rects[starts[1]]
	local cx, cz = centroid(plate)
	local dx, dz = tx - x, tz - z
	local span = math.sqrt(dx * dx + dz * dz)
	local sx, sz = cx, cz
	if span > 1e-6 then
		sx = x + dx / span * 6
		sz = z + dz / span * 6
	end
	sx, sz = clampAim(map, sx, sz)
	if (sx - x) ^ 2 + (sz - z) ^ 2 < 1 then
		sx, sz = clampAim(map, cx, cz)
	end
	if mobId ~= nil then
		return routePoint(map, x, z, sx, sz, resolved, mobId, 1, 0, true)
	end
	return sx, sz
end

return FieldRouteRules
