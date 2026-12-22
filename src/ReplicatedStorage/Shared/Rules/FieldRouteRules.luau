--!strict
-- Field lanes meet on rectangular seams. Walk to the next seam instead of
-- repeatedly projecting a diagonal chase onto the same canal bank.
local loadModule = require :: any
local Terrain = if script then require((script.Parent :: any).LegoTerrainRules) else loadModule("./LegoTerrainRules")
type Rect = Terrain.Rect2D
type Map = Terrain.DungeonWalkableMap
local FieldRouteRules = {}

local function contains(r: Rect, x: number, z: number): boolean
	return x >= r.minX and x <= r.maxX and z >= r.minZ and z <= r.maxZ
end

local function seam(a: Rect, b: Rect): (number, number, number, number)
	return math.max(a.minX, b.minX), math.min(a.maxX, b.maxX), math.max(a.minZ, b.minZ), math.min(a.maxZ, b.maxZ)
end

-- Reverse breadth-first search. Seed all overlapping plates at the target
-- so that a mob standing on a seam always progresses onto the next plate.
local function viaLand(map: Map, x: number, z: number, tx: number, tz: number): (number, number)
	-- Keep short moves straight across adjacent terrain strips.
	if (tx - x) ^ 2 + (tz - z) ^ 2 < 4 ^ 2 then
		return tx, tz
	end
	local queue: { Rect } = {}
	local seen: { [Rect]: boolean } = {}
	for _, r in map.rects do
		if contains(r, tx, tz) then
			if contains(r, x, z) then
				return tx, tz
			end
			table.insert(queue, r)
			seen[r] = true
		end
	end
	local i = 1
	while i <= #queue do
		local nextRect = queue[i]
		i += 1
		for _, r in map.rects do
			if seen[r] then
				continue
			end
			local left, right, near, far = seam(r, nextRect)
			if left > right or near > far or math.max(right - left, far - near) < 4 then
				continue
			end
			if contains(r, x, z) then
				local px, pz = (left + right) / 2, (near + far) / 2
				-- Step through shared edges; stopping exactly on them can
				-- leave a stationary mob on the wrong side after separation.
				if right - left < 4 then
					px = math.clamp(
						px,
						nextRect.minX + math.min(2, (nextRect.maxX - nextRect.minX) / 2),
						nextRect.maxX - math.min(2, (nextRect.maxX - nextRect.minX) / 2)
					)
				elseif far - near < 4 then
					pz = math.clamp(
						pz,
						nextRect.minZ + math.min(2, (nextRect.maxZ - nextRect.minZ) / 2),
						nextRect.maxZ - math.min(2, (nextRect.maxZ - nextRect.minZ) / 2)
					)
				end
				return px, pz
			end
			seen[r] = true
			table.insert(queue, r)
		end
	end
	return tx, tz
end

function FieldRouteRules.nextPoint(map: Map, x: number, z: number, tx: number, tz: number): (number, number)
	if x == tx and z == tz then
		return tx, tz
	end
	local px, pz = viaLand(map, x, z, tx, tz)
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

return FieldRouteRules
