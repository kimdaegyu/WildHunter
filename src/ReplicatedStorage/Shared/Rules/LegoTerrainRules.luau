--!strict
-- Pure Lego walk-plane contract. The 1F lobby keeps accent plates 0.08 studs above the grass.
-- Dungeon floors use the 3-lane island from DungeonLayoutRules plus a water moat. Zero Roblox globals.

local loadModule = require :: any
local DungeonLayoutRules = if script
	then require((script.Parent :: any).DungeonLayoutRules)
	else loadModule("./DungeonLayoutRules")

local LegoTerrainRules = {}

export type RgbColor = { r: number, g: number, b: number }

export type PlateElevation = {
	topY: number,
	centerY: number,
	thickness: number,
}

export type LobbyLegoSpec = {
	worldSize: number,
	grassTopY: number,
	grassThickness: number,
	accentTopY: number,
	accentThickness: number,
	plazaRadius: number,
	pathWidth: number,
	dummyPadRadius: number,
	studTileSizeStuds: number,
	mountainInnerRadius: number,
	mountainOuterRadius: number,
	colors: {
		grass: RgbColor,
		plaza: RgbColor,
		path: RgbColor,
		dirt: RgbColor,
		dirtRim: RgbColor,
		mountainGrass: RgbColor,
		mountainRock: RgbColor,
	},
}

export type LayoutVariantId = "Classic" | "NarrowCenter" | "WideCenter" | "TwinBridge" | "PinchedGate"

export type RectKind = "StartPlaza" | "CenterLane" | "LeftLane" | "RightLane" | "Bridge"

export type Rect2D = {
	id: string,
	kind: RectKind,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type LegoWallBlock = {
	name: string,
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yawRad: number,
	isSafetyBarrier: boolean,
}

export type DungeonWalkableMap = {
	originY: number,
	worldSize: number,
	variant: LayoutVariantId,
	rects: { Rect2D },
	bossArenaCenterX: number,
	bossArenaCenterZ: number,
	bossArenaRadius: number,
	waterLevelY: number,
	waterWalls: { LegoWallBlock },
}

export type DungeonSurfaceKind = "Island" | "Accent" | "Water"

LegoTerrainRules.BASE_GRASS_TOP_OFFSET = -0.08
LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET = 0.0
LegoTerrainRules.BASE_GRASS_THICKNESS = 1.0
LegoTerrainRules.ACCENT_PLATE_THICKNESS = 0.2
LegoTerrainRules.DEFAULT_STUD_TILE_STUDS = 8
LegoTerrainRules.DEFAULT_WATER_TILE_STUDS = 24
LegoTerrainRules.DUNGEON_WATER_PLANE_SIZE = 560
LegoTerrainRules.DUNGEON_PART_BUDGET = 240
LegoTerrainRules.MOUNTAIN_RING_PART_BUDGET = 80

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) then
		return value
	end
	return fallback
end

local function channel(value: any): number
	if type(value) == "number" and isFinite(value) then
		return value
	end
	return 0
end

local function copyRgb(color: RgbColor?): RgbColor
	if type(color) ~= "table" then
		return { r = 0, g = 0, b = 0 }
	end
	return {
		r = channel(color.r),
		g = channel(color.g),
		b = channel(color.b),
	}
end

local function rgb(r: number, g: number, b: number): RgbColor
	return { r = r, g = g, b = b }
end

function LegoTerrainRules.computePlateElevation(originY: number, isAccentPlate: boolean): PlateElevation
	local origin = finiteOr(originY, 0)
	if isAccentPlate == true then
		local topY = origin + LegoTerrainRules.ACCENT_PLATE_TOP_OFFSET
		local thickness = LegoTerrainRules.ACCENT_PLATE_THICKNESS
		return {
			topY = topY,
			centerY = topY - thickness * 0.5,
			thickness = thickness,
		}
	end
	local topY = origin + LegoTerrainRules.BASE_GRASS_TOP_OFFSET
	local thickness = LegoTerrainRules.BASE_GRASS_THICKNESS
	return {
		topY = topY,
		centerY = topY - thickness * 0.5,
		thickness = thickness,
	}
end

function LegoTerrainRules.parseHexColor(hex: string?, fallback: RgbColor): RgbColor
	local safe = copyRgb(fallback)
	if type(hex) ~= "string" then
		return safe
	end
	local trimmed = string.match(hex, "^%s*(.-)%s*$") or ""
	if string.sub(trimmed, 1, 1) == "#" then
		trimmed = string.sub(trimmed, 2)
	end
	if #trimmed ~= 6 or string.match(trimmed, "^[0-9A-Fa-f]+$") == nil then
		return safe
	end
	local r = tonumber(string.sub(trimmed, 1, 2), 16)
	local g = tonumber(string.sub(trimmed, 3, 4), 16)
	local b = tonumber(string.sub(trimmed, 5, 6), 16)
	if r == nil or g == nil or b == nil then
		return safe
	end
	return { r = r, g = g, b = b }
end

function LegoTerrainRules.isValidAssetUri(raw: string?): boolean
	if type(raw) ~= "string" then
		return false
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	return string.match(trimmed, "^rbxassetid://%d+$") ~= nil
end

function LegoTerrainRules.getLobbyLegoSpec(originY: number?): LobbyLegoSpec
	local origin = finiteOr(originY, 0)
	local grass = LegoTerrainRules.computePlateElevation(origin, false)
	local accent = LegoTerrainRules.computePlateElevation(origin, true)
	return {
		worldSize = 500,
		grassTopY = grass.topY,
		grassThickness = grass.thickness,
		accentTopY = accent.topY,
		accentThickness = accent.thickness,
		plazaRadius = 75,
		pathWidth = 12,
		dummyPadRadius = 10,
		studTileSizeStuds = LegoTerrainRules.DEFAULT_STUD_TILE_STUDS,
		mountainInnerRadius = 258,
		mountainOuterRadius = 355,
		colors = {
			grass = rgb(72, 186, 74),
			plaza = rgb(182, 178, 168),
			path = rgb(170, 165, 152),
			dirt = rgb(188, 138, 88),
			dirtRim = rgb(156, 108, 66),
			mountainGrass = rgb(64, 164, 78),
			mountainRock = rgb(146, 156, 168),
		},
	}
end

local VARIANTS: { [string]: LayoutVariantId } = {
	Classic = "Classic",
	NarrowCenter = "NarrowCenter",
	WideCenter = "WideCenter",
	TwinBridge = "TwinBridge",
	PinchedGate = "PinchedGate",
}

local CENTER_HALF: { [LayoutVariantId]: number } = {
	Classic = 56,
	NarrowCenter = 42,
	WideCenter = 66,
	TwinBridge = 52,
	PinchedGate = 58,
}

-- Inner edge of the side islands. Narrow centers keep a wider moat so the gap stays >= 22.
local SIDE_INNER: { [LayoutVariantId]: number } = {
	Classic = 96,
	NarrowCenter = 104,
	WideCenter = 90,
	TwinBridge = 98,
	PinchedGate = 94,
}

local CANAL_MIN = 22
local BRIDGE_HALF_Z = 14
local WALL_THICKNESS = 2.6
local WALL_HEIGHTS = { 3.2, 4.2, 5.0 }
local VISIBLE_CAP = 72
local SAFETY_HEIGHT = 30

local function rect(id: string, kind: RectKind, minX: number, maxX: number, minZ: number, maxZ: number): Rect2D
	if minX > maxX then
		minX, maxX = maxX, minX
	end
	if minZ > maxZ then
		minZ, maxZ = maxZ, minZ
	end
	return {
		id = id,
		kind = kind,
		minX = minX,
		maxX = maxX,
		minZ = minZ,
		maxZ = maxZ,
	}
end

function LegoTerrainRules.normalizeLayoutVariant(raw: string?): LayoutVariantId
	if type(raw) ~= "string" then
		return "Classic"
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	local known = VARIANTS[trimmed]
	if known ~= nil then
		return known
	end
	return "Classic"
end

function LegoTerrainRules.dungeonSurface(originY: number, kind: DungeonSurfaceKind): PlateElevation
	local origin = finiteOr(originY, 0)
	local topOffset = 0
	local thickness = LegoTerrainRules.ACCENT_PLATE_THICKNESS
	if kind == "Island" then
		topOffset = -0.08
		thickness = 2.6
	elseif kind == "Water" then
		topOffset = -2.2
		thickness = 0.5
	end
	local topY = origin + topOffset
	return {
		topY = topY,
		centerY = topY - thickness * 0.5,
		thickness = thickness,
	}
end

local function rectContains(block: Rect2D, x: number, z: number, margin: number): boolean
	local minX = block.minX + margin
	local maxX = block.maxX - margin
	local minZ = block.minZ + margin
	local maxZ = block.maxZ - margin
	if minX > maxX or minZ > maxZ then
		return false
	end
	return x >= minX - 1e-4 and x <= maxX + 1e-4 and z >= minZ - 1e-4 and z <= maxZ + 1e-4
end

local function arenaContains(map: DungeonWalkableMap, x: number, z: number, margin: number): boolean
	local radius = map.bossArenaRadius - margin
	if radius <= 0 then
		return false
	end
	local dx = x - map.bossArenaCenterX
	local dz = z - map.bossArenaCenterZ
	return dx * dx + dz * dz <= radius * radius + 1e-3
end

function LegoTerrainRules.isWalkablePoint(x: number, z: number, map: DungeonWalkableMap, margin: number?): boolean
	if not isFinite(x) or not isFinite(z) or type(map) ~= "table" then
		return false
	end
	local inset = 0
	if margin ~= nil and isFinite(margin) and margin > 0 then
		inset = margin
	end
	local rects = map.rects
	if type(rects) == "table" then
		for _, block in rects do
			if rectContains(block, x, z, inset) then
				return true
			end
		end
	end
	return arenaContains(map, x, z, inset)
end

local function fallbackPoint(map: DungeonWalkableMap): (number, number)
	local rects = map.rects
	if type(rects) == "table" then
		for _, block in rects do
			if block.kind == "StartPlaza" then
				return (block.minX + block.maxX) * 0.5, (block.minZ + block.maxZ) * 0.5
			end
		end
	end
	return map.bossArenaCenterX, map.bossArenaCenterZ
end

function LegoTerrainRules.clampToWalkable(
	x: number,
	z: number,
	map: DungeonWalkableMap,
	margin: number?
): (number, number)
	if type(map) ~= "table" then
		return 0, 0
	end
	if not isFinite(x) or not isFinite(z) then
		return fallbackPoint(map)
	end
	if LegoTerrainRules.isWalkablePoint(x, z, map, margin) then
		return x, z
	end
	local inset = 0
	if margin ~= nil and isFinite(margin) and margin > 0 then
		inset = margin
	end
	local bestX, bestZ = fallbackPoint(map)
	local bestDist = math.huge
	local function consider(cx: number, cz: number)
		if not LegoTerrainRules.isWalkablePoint(cx, cz, map, inset) then
			return
		end
		local dx = cx - x
		local dz = cz - z
		local dist = dx * dx + dz * dz
		if dist < bestDist then
			bestDist = dist
			bestX = cx
			bestZ = cz
		end
	end
	local rects = map.rects
	if type(rects) == "table" then
		for _, block in rects do
			local minX = block.minX + inset
			local maxX = block.maxX - inset
			local minZ = block.minZ + inset
			local maxZ = block.maxZ - inset
			if minX <= maxX and minZ <= maxZ then
				consider(math.clamp(x, minX, maxX), math.clamp(z, minZ, maxZ))
			end
		end
	end
	local radius = map.bossArenaRadius - inset
	if radius > 0 then
		local dx = x - map.bossArenaCenterX
		local dz = z - map.bossArenaCenterZ
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist <= radius then
			consider(x, z)
		elseif dist > 1e-8 then
			consider(map.bossArenaCenterX + dx / dist * radius, map.bossArenaCenterZ + dz / dist * radius)
		else
			consider(map.bossArenaCenterX, map.bossArenaCenterZ)
		end
	end
	if bestDist == math.huge and inset > 0 then
		return LegoTerrainRules.clampToWalkable(x, z, map, 0)
	end
	return bestX, bestZ
end

type EdgeRun = {
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	nx: number,
	nz: number,
	priority: number,
	length: number,
}

local function addEdge(
	runs: { EdgeRun },
	map: DungeonWalkableMap,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	nx: number,
	nz: number,
	priority: number
)
	local dx = x1 - x0
	local dz = z1 - z0
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 4 then
		return
	end
	local tx = dx / length
	local tz = dz / length
	local leftX = -tz
	local leftZ = tx
	if leftX * nx + leftZ * nz < 0 then
		x0, x1 = x1, x0
		z0, z1 = z1, z0
		tx = -tx
		tz = -tz
	end
	local steps = math.max(1, math.floor(length / 2))
	local step = length / steps
	local runStart: number? = nil
	local function closeRun(endIndex: number)
		if runStart == nil then
			return
		end
		local s0 = (runStart - 1) * step
		local s1 = endIndex * step
		if s1 - s0 >= 4 then
			table.insert(runs, {
				x0 = x0 + tx * s0,
				z0 = z0 + tz * s0,
				x1 = x0 + tx * s1,
				z1 = z0 + tz * s1,
				nx = nx,
				nz = nz,
				priority = priority,
				length = s1 - s0,
			})
		end
		runStart = nil
	end
	for index = 1, steps do
		local distance = (index - 0.5) * step
		local probeX = x0 + tx * distance + nx * 1.8
		local probeZ = z0 + tz * distance + nz * 1.8
		if not LegoTerrainRules.isWalkablePoint(probeX, probeZ, map, 0) then
			if runStart == nil then
				runStart = index
			end
		else
			closeRun(index - 1)
		end
	end
	closeRun(steps)
end

local function addRectEdges(runs: { EdgeRun }, map: DungeonWalkableMap, block: Rect2D)
	local northP, southP, eastP, westP = 4, 4, 4, 4
	if block.kind == "CenterLane" then
		eastP, westP = 1, 1
	elseif block.kind == "LeftLane" then
		eastP = 1
	elseif block.kind == "RightLane" then
		westP = 1
	elseif block.kind == "Bridge" then
		northP, southP, eastP, westP = 2, 2, 2, 2
	end
	local minX, maxX, minZ, maxZ = block.minX, block.maxX, block.minZ, block.maxZ
	addEdge(runs, map, minX, maxZ, maxX, maxZ, 0, 1, southP)
	addEdge(runs, map, maxX, minZ, minX, minZ, 0, -1, northP)
	addEdge(runs, map, maxX, maxZ, maxX, minZ, 1, 0, eastP)
	addEdge(runs, map, minX, minZ, minX, maxZ, -1, 0, westP)
end

local function pushWall(
	walls: { LegoWallBlock },
	name: string,
	centerX: number,
	centerY: number,
	centerZ: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	yawRad: number,
	isSafetyBarrier: boolean
)
	table.insert(walls, {
		name = name,
		centerX = centerX,
		centerY = centerY,
		centerZ = centerZ,
		sizeX = sizeX,
		sizeY = sizeY,
		sizeZ = sizeZ,
		yawRad = yawRad,
		isSafetyBarrier = isSafetyBarrier,
	})
end

local function emitRun(
	walls: { LegoWallBlock },
	run: EdgeRun,
	originY: number,
	state: { safety: number, segment: number }
)
	local tx = run.x1 - run.x0
	local tz = run.z1 - run.z0
	local span = math.sqrt(tx * tx + tz * tz)
	if span < 4 then
		return
	end
	tx /= span
	tz /= span
	local yawRad = math.atan2(-tz, tx)
	local midX = (run.x0 + run.x1) * 0.5 + run.nx * (WALL_THICKNESS * 0.5)
	local midZ = (run.z0 + run.z1) * 0.5 + run.nz * (WALL_THICKNESS * 0.5)
	state.safety += 1
	pushWall(
		walls,
		string.format("Safety_%03d", state.safety),
		midX,
		originY + SAFETY_HEIGHT * 0.5,
		midZ,
		span,
		SAFETY_HEIGHT,
		WALL_THICKNESS,
		yawRad,
		true
	)
	if run.priority > 2 or state.segment >= VISIBLE_CAP then
		return
	end
	local cursor = 0
	while cursor < span - 7.99 and state.segment < VISIBLE_CAP do
		local remain = span - cursor
		local piece = math.min(12, remain)
		if piece < 8 then
			break
		end
		local along = cursor + piece * 0.5
		local height = WALL_HEIGHTS[(state.segment * 7) % 3 + 1]
		state.segment += 1
		pushWall(
			walls,
			string.format("LegoWall_%03d", state.segment),
			run.x0 + tx * along + run.nx * (WALL_THICKNESS * 0.5),
			originY - 2.5 + height * 0.5,
			run.z0 + tz * along + run.nz * (WALL_THICKNESS * 0.5),
			piece,
			height,
			WALL_THICKNESS,
			yawRad,
			false
		)
		cursor += piece
	end
end

function LegoTerrainRules.computeSteppedBorderWalls(map: DungeonWalkableMap): { LegoWallBlock }
	local walls: { LegoWallBlock } = {}
	if type(map) ~= "table" or type(map.rects) ~= "table" then
		return walls
	end
	local runs: { EdgeRun } = {}
	for _, block in map.rects do
		addRectEdges(runs, map, block)
	end
	local radius = map.bossArenaRadius
	if isFinite(radius) and radius > 4 then
		local samples = 20
		for index = 0, samples - 1 do
			local a0 = (index / samples) * math.pi * 2
			local a1 = ((index + 1) / samples) * math.pi * 2
			local am = (a0 + a1) * 0.5
			addEdge(
				runs,
				map,
				map.bossArenaCenterX + math.cos(a0) * radius,
				map.bossArenaCenterZ + math.sin(a0) * radius,
				map.bossArenaCenterX + math.cos(a1) * radius,
				map.bossArenaCenterZ + math.sin(a1) * radius,
				math.cos(am),
				math.sin(am),
				3
			)
		end
	end
	table.sort(runs, function(a: EdgeRun, b: EdgeRun): boolean
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.length > b.length
	end)
	local state = { safety = 0, segment = 0 }
	for _, run in runs do
		emitRun(walls, run, finiteOr(map.originY, 0), state)
	end
	return walls
end

function LegoTerrainRules.wallBarrierCovers(barrier: LegoWallBlock, brick: LegoWallBlock): boolean
	if type(barrier) ~= "table" or type(brick) ~= "table" then
		return false
	end
	if barrier.isSafetyBarrier ~= true or brick.isSafetyBarrier == true then
		return false
	end
	local yaw = if isFinite(barrier.yawRad) then barrier.yawRad else 0
	local dx = brick.centerX - barrier.centerX
	local dz = brick.centerZ - barrier.centerZ
	local cosine = math.cos(yaw)
	local sine = math.sin(yaw)
	local localX = dx * cosine - dz * sine
	local localZ = dx * sine + dz * cosine
	return math.abs(localX) <= barrier.sizeX * 0.5 + 0.8 and math.abs(localZ) <= barrier.sizeZ * 0.5 + 0.8
end

function LegoTerrainRules.estimateDungeonInstanceParts(map: DungeonWalkableMap, mountainParts: number?): number
	local mountains = LegoTerrainRules.MOUNTAIN_RING_PART_BUDGET
	if mountainParts ~= nil and isFinite(mountainParts) and mountainParts >= 0 then
		mountains = mountainParts
	end
	local rectCount = if type(map.rects) == "table" then #map.rects else 0
	local wallCount = if type(map.waterWalls) == "table" then #map.waterWalls else 0
	return wallCount + rectCount + 2 + math.floor(mountains)
end

local function bridgeOuter(sideInner: number, doorwayX: number): number
	local outer = sideInner
	if outer < doorwayX + 20 then
		outer = doorwayX + 20
	end
	return outer
end

function LegoTerrainRules.computeDungeonWalkableMap(
	layout: DungeonLayoutRules.FloorLayout,
	variant: string?,
	includeWalls: boolean?
): DungeonWalkableMap
	local resolved = LegoTerrainRules.normalizeLayoutVariant(variant)
	local originY = 0
	local worldSize = 500
	local portalZ = 210
	local arenaX = 0
	local arenaZ = -59
	local radius = 75
	if type(layout) == "table" then
		originY = finiteOr(layout.originY, 0)
		worldSize = finiteOr(layout.sizeStuds, 500)
		if worldSize <= 0 then
			worldSize = 500
		end
		if type(layout.dungeonEntrance) == "table" then
			portalZ = finiteOr(layout.dungeonEntrance.z, portalZ)
		end
		if type(layout.bossArenaCenter) == "table" then
			arenaX = finiteOr(layout.bossArenaCenter.x, 0)
			arenaZ = finiteOr(layout.bossArenaCenter.z, arenaZ)
		end
		radius = finiteOr(layout.bossArenaRadius, radius)
		if radius <= 0 then
			radius = 75
		end
	end
	local centerHalf = CENTER_HALF[resolved]
	local sideInner = SIDE_INNER[resolved]
	if sideInner < centerHalf + CANAL_MIN then
		sideInner = centerHalf + CANAL_MIN
	end
	local doorwayX = math.max(8, radius - 4)
	local outer = bridgeOuter(sideInner, doorwayX)
	local centerMinZ = arenaZ + radius - 4
	local centerMaxZ = portalZ - 26
	if centerMaxZ < centerMinZ + 8 then
		centerMaxZ = centerMinZ + 8
	end
	local laneMinZ = -216
	local laneMaxZ = portalZ + 20
	local rects: { Rect2D } = {}
	if resolved == "PinchedGate" then
		local neckMax = math.min(centerMaxZ, centerMinZ + 52)
		local bodyMin = math.min(centerMaxZ - 8, centerMinZ + 48)
		table.insert(rects, rect("CenterLaneNeck", "CenterLane", -24, 24, centerMinZ, neckMax))
		table.insert(rects, rect("CenterLane", "CenterLane", -centerHalf, centerHalf, bodyMin, centerMaxZ))
	else
		table.insert(rects, rect("CenterLane", "CenterLane", -centerHalf, centerHalf, centerMinZ, centerMaxZ))
	end
	table.insert(rects, rect("LeftLane", "LeftLane", -222, -sideInner, laneMinZ, laneMaxZ))
	table.insert(rects, rect("RightLane", "RightLane", sideInner, 222, laneMinZ, laneMaxZ))
	table.insert(rects, rect("StartPlaza", "StartPlaza", -32, 32, portalZ - 30, portalZ + 22))
	local westShift = if resolved == "TwinBridge" then -10 else 0
	local eastShift = if resolved == "TwinBridge" then 10 else 0
	table.insert(
		rects,
		rect("StartWestBridge", "Bridge", -outer, -32, portalZ - BRIDGE_HALF_Z, portalZ + BRIDGE_HALF_Z)
	)
	table.insert(rects, rect("StartEastBridge", "Bridge", 32, outer, portalZ - BRIDGE_HALF_Z, portalZ + BRIDGE_HALF_Z))
	table.insert(
		rects,
		rect(
			"BossWestBridge",
			"Bridge",
			-outer,
			arenaX - doorwayX,
			arenaZ - BRIDGE_HALF_Z + westShift,
			arenaZ + BRIDGE_HALF_Z + westShift
		)
	)
	table.insert(
		rects,
		rect(
			"BossEastBridge",
			"Bridge",
			arenaX + doorwayX,
			outer,
			arenaZ - BRIDGE_HALF_Z + eastShift,
			arenaZ + BRIDGE_HALF_Z + eastShift
		)
	)
	local map: DungeonWalkableMap = {
		originY = originY,
		worldSize = worldSize,
		variant = resolved,
		rects = rects,
		bossArenaCenterX = arenaX,
		bossArenaCenterZ = arenaZ,
		bossArenaRadius = radius,
		waterLevelY = originY - 2.2,
		waterWalls = {},
	}
	if includeWalls ~= false then
		map.waterWalls = LegoTerrainRules.computeSteppedBorderWalls(map)
	end
	return map
end

return LegoTerrainRules
