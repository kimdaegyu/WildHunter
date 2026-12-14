--!strict
-- Pure spatial layout for 500-stud vertical dungeon floors and AshWyvern telegraph shapes.
-- Zero Roblox engine globals so Lune can verify arena bounds and AoE containment.

local DungeonLayoutRules = {}

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type ZoneId = "WarpArrival" | "FieldHunting" | "BossEntrance" | "BossArena" | "DeckPerimeter"

export type Bounds2D = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type FloorLayout = {
	floor: number,
	originY: number,
	sizeStuds: number,
	deckCenter: Vec3,
	dungeonEntrance: Vec3,
	bossArenaCenter: Vec3,
	bossArenaRadius: number,
	bossEntrance: Vec3,
	bossSpawn: Vec3,
	warpSafeRadius: number,
	fieldHuntZone: Bounds2D,
	bossEntranceSafeRadius: number,
	bossGatePos: Vec3,
	bossInfoSignPos: Vec3,
	guidePathStart: Vec3,
	guidePathEnd: Vec3,
}

export type LayoutOptions = {
	bossArenaDiameter: number?,
	portalToBossDist: number?,
}

export type BorderWall = {
	name: string,
	center: Vec3,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
}

export type TelegraphShape = "Cone" | "Circle" | "Rect"

export type TelegraphSpec = {
	patternCode: string,
	shape: TelegraphShape,
	radius: number,
	length: number,
	width: number,
	halfAngleDeg: number,
}

local DEFAULT_SIZE = 500
local DEFAULT_BOSS_DIAMETER = 200
local DEFAULT_PORTAL_TO_BOSS = 180
local PORTAL_EDGE_INSET = 40
local BOSS_ENTRANCE_GAP = 14
local BORDER_HEIGHT = 30
local BORDER_THICKNESS = 10
local SLOT_ORIGIN_STRIDE = 500
local ARENA_INNER_MARGIN = 1

DungeonLayoutRules.DEFAULT_BOSS_DIAMETER = DEFAULT_BOSS_DIAMETER
DungeonLayoutRules.DEFAULT_PORTAL_TO_BOSS = DEFAULT_PORTAL_TO_BOSS
DungeonLayoutRules.PORTAL_EDGE_INSET = PORTAL_EDGE_INSET
DungeonLayoutRules.BORDER_HEIGHT = BORDER_HEIGHT
DungeonLayoutRules.BORDER_THICKNESS = BORDER_THICKNESS
DungeonLayoutRules.SLOT_ORIGIN_STRIDE = SLOT_ORIGIN_STRIDE
local FALLBACK_RADIUS = 8
local WARP_SAFE_RADIUS = 22
local BOSS_ENTRANCE_SAFE_RADIUS = 18
local HUNT_INSET = 10
local HUNT_MIN_X = -150
local HUNT_MAX_X = 150

type PatternNumbers = {
	shape: TelegraphShape,
	radius: number,
	length: number,
	width: number,
	halfAngleDeg: number,
}

local PATTERNS: { [string]: PatternNumbers } = {
	ClawSwipe = { shape = "Cone", radius = 16, length = 16, width = 14, halfAngleDeg = 55 },
	TailSweep = { shape = "Circle", radius = 22, length = 22, width = 22, halfAngleDeg = 180 },
	LungingBite = { shape = "Rect", radius = 36, length = 36, width = 12, halfAngleDeg = 20 },
	AshRoarSlam = { shape = "Circle", radius = 26, length = 26, width = 26, halfAngleDeg = 180 },
}

local FALLBACK: PatternNumbers = {
	shape = "Circle",
	radius = FALLBACK_RADIUS,
	length = FALLBACK_RADIUS,
	width = FALLBACK_RADIUS,
	halfAngleDeg = 180,
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function finiteOr(value: number, fallback: number): number
	if isFinite(value) then
		return value
	end
	return fallback
end

local function finitePositive(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) and value > 0 then
		return value
	end
	return fallback
end

local function clampSpan(low: number, high: number, limit: number): (number, number)
	if not isFinite(limit) or limit < 0 then
		return 0, 0
	end
	local minValue = math.max(low, -limit)
	local maxValue = math.min(high, limit)
	if minValue > maxValue then
		return 0, 0
	end
	return minValue, maxValue
end

function DungeonLayoutRules.originYForSlot(slotIndex: number): number?
	if type(slotIndex) ~= "number" or slotIndex ~= slotIndex or slotIndex <= 0 or slotIndex >= math.huge then
		return nil
	end
	local whole = math.floor(slotIndex)
	if whole ~= slotIndex or whole < 1 then
		return nil
	end
	return -SLOT_ORIGIN_STRIDE * whole
end

local function layoutMetrics(options: LayoutOptions?): (number, number)
	local diameter = DEFAULT_BOSS_DIAMETER
	local distance = DEFAULT_PORTAL_TO_BOSS
	if options ~= nil then
		diameter = finitePositive(options.bossArenaDiameter, DEFAULT_BOSS_DIAMETER)
		distance = finitePositive(options.portalToBossDist, DEFAULT_PORTAL_TO_BOSS)
	end
	return diameter, distance
end

function DungeonLayoutRules.computeFloorLayout(
	floor: number,
	originY: number,
	sizeStuds: number?,
	options: LayoutOptions?
): FloorLayout
	local size = finitePositive(sizeStuds, DEFAULT_SIZE)
	local deckY = finiteOr(originY, 0)
	local floorNumber = finiteOr(floor, 1)
	local half = size * 0.5
	local diameter, portalDist = layoutMetrics(options)
	local margin = 8
	local inset = math.min(PORTAL_EDGE_INSET, math.max(6, half * 0.16))
	local portalZ = half - inset
	local radius = diameter * 0.5
	local maxRadius = math.max(4, half * 0.4)
	if radius > maxRadius then
		radius = maxRadius
	end
	local gap = math.min(BOSS_ENTRANCE_GAP, math.max(2, radius * 0.2))
	local minCenter = -half + radius + margin
	local maxCenter = portalZ - gap - radius - margin
	local entranceZ = portalZ - portalDist
	local arenaZ = entranceZ - gap - radius
	if maxCenter < minCenter then
		arenaZ = minCenter
		entranceZ = math.min(portalZ - margin, arenaZ + radius + gap)
	else
		if arenaZ < minCenter then
			arenaZ = minCenter
			entranceZ = arenaZ + radius + gap
		elseif arenaZ > maxCenter then
			arenaZ = maxCenter
			entranceZ = arenaZ + radius + gap
		end
		if entranceZ > portalZ - margin then
			entranceZ = portalZ - margin
			arenaZ = math.max(minCenter, entranceZ - gap - radius)
		end
	end
	local spawnInset = math.min(14, radius * 0.5)
	local huntLimit = half - HUNT_INSET
	local huntMinX, huntMaxX = clampSpan(HUNT_MIN_X, HUNT_MAX_X, huntLimit)
	local huntMinZ, huntMaxZ =
		clampSpan(entranceZ + BOSS_ENTRANCE_SAFE_RADIUS + 8, portalZ - WARP_SAFE_RADIUS - 8, huntLimit)
	return {
		floor = floorNumber,
		originY = deckY,
		sizeStuds = size,
		deckCenter = { x = 0, y = deckY, z = 0 },
		dungeonEntrance = { x = 0, y = deckY + 4, z = portalZ },
		bossArenaCenter = { x = 0, y = deckY, z = arenaZ },
		bossArenaRadius = radius,
		bossEntrance = { x = 0, y = deckY + 4, z = entranceZ },
		bossSpawn = { x = 0, y = deckY + 4, z = arenaZ - spawnInset },
		warpSafeRadius = WARP_SAFE_RADIUS,
		fieldHuntZone = {
			minX = huntMinX,
			maxX = huntMaxX,
			minZ = huntMinZ,
			maxZ = huntMaxZ,
		},
		bossEntranceSafeRadius = BOSS_ENTRANCE_SAFE_RADIUS,
		bossGatePos = { x = 0, y = deckY, z = arenaZ + radius + 2 },
		bossInfoSignPos = { x = -14, y = deckY, z = arenaZ + radius + 12 },
		guidePathStart = { x = 0, y = deckY, z = portalZ - 18 },
		guidePathEnd = { x = 0, y = deckY, z = entranceZ + 12 },
	}
end

function DungeonLayoutRules.computeBorderWalls(layout: FloorLayout): { BorderWall }
	local height = BORDER_HEIGHT
	local thick = BORDER_THICKNESS
	local half = finitePositive(layout.sizeStuds, DEFAULT_SIZE) * 0.5
	local y = finiteOr(layout.originY, 0) + height * 0.5
	local span = half * 2 + thick * 2
	local outer = half + thick * 0.5
	return {
		{
			name = "BorderNorth",
			center = { x = 0, y = y, z = -outer },
			sizeX = span,
			sizeY = height,
			sizeZ = thick,
		},
		{
			name = "BorderSouth",
			center = { x = 0, y = y, z = outer },
			sizeX = span,
			sizeY = height,
			sizeZ = thick,
		},
		{
			name = "BorderEast",
			center = { x = outer, y = y, z = 0 },
			sizeX = thick,
			sizeY = height,
			sizeZ = half * 2,
		},
		{
			name = "BorderWest",
			center = { x = -outer, y = y, z = 0 },
			sizeX = thick,
			sizeY = height,
			sizeZ = half * 2,
		},
	}
end

function DungeonLayoutRules.isInsideBossArena(x: number, z: number, layout: FloorLayout): boolean
	if not isFinite(x) or not isFinite(z) then
		return false
	end
	local center = layout.bossArenaCenter
	if not isFinite(center.x) or not isFinite(center.z) or not isFinite(layout.bossArenaRadius) then
		return false
	end
	local inner = layout.bossArenaRadius - ARENA_INNER_MARGIN
	if inner <= 0 then
		return false
	end
	local dx = x - center.x
	local dz = z - center.z
	return dx * dx + dz * dz <= inner * inner
end

local function inCircle(x: number, z: number, centerX: number, centerZ: number, radius: number): boolean
	if
		not isFinite(x)
		or not isFinite(z)
		or not isFinite(centerX)
		or not isFinite(centerZ)
		or not isFinite(radius)
		or radius <= 0
	then
		return false
	end
	local dx = x - centerX
	local dz = z - centerZ
	return dx * dx + dz * dz <= radius * radius
end

function DungeonLayoutRules.isInWarpSafeZone(x: number, z: number, layout: FloorLayout): boolean
	local entrance = layout.dungeonEntrance
	return inCircle(x, z, entrance.x, entrance.z, layout.warpSafeRadius)
end

function DungeonLayoutRules.isInBossEntranceZone(x: number, z: number, layout: FloorLayout): boolean
	if DungeonLayoutRules.isInsideBossArena(x, z, layout) then
		return false
	end
	local entrance = layout.bossEntrance
	return inCircle(x, z, entrance.x, entrance.z, layout.bossEntranceSafeRadius)
end

function DungeonLayoutRules.isInFieldHuntZone(x: number, z: number, layout: FloorLayout): boolean
	if not isFinite(x) or not isFinite(z) then
		return false
	end
	local zone = layout.fieldHuntZone
	if not isFinite(zone.minX) or not isFinite(zone.maxX) or not isFinite(zone.minZ) or not isFinite(zone.maxZ) then
		return false
	end
	return x >= zone.minX and x <= zone.maxX and z >= zone.minZ and z <= zone.maxZ
end

function DungeonLayoutRules.isSafeFromFieldMobs(x: number, z: number, layout: FloorLayout): boolean
	return DungeonLayoutRules.isInsideBossArena(x, z, layout)
		or DungeonLayoutRules.isInWarpSafeZone(x, z, layout)
		or DungeonLayoutRules.isInBossEntranceZone(x, z, layout)
end

function DungeonLayoutRules.classifyZone(x: number, z: number, layout: FloorLayout): ZoneId
	if not isFinite(x) or not isFinite(z) then
		return "DeckPerimeter"
	end
	if DungeonLayoutRules.isInsideBossArena(x, z, layout) then
		return "BossArena"
	end
	if DungeonLayoutRules.isInWarpSafeZone(x, z, layout) then
		return "WarpArrival"
	end
	if DungeonLayoutRules.isInBossEntranceZone(x, z, layout) then
		return "BossEntrance"
	end
	if DungeonLayoutRules.isInFieldHuntZone(x, z, layout) then
		return "FieldHunting"
	end
	return "DeckPerimeter"
end

function DungeonLayoutRules.getTelegraphSpec(patternCode: string): TelegraphSpec
	local known = PATTERNS[patternCode]
	local source = if known ~= nil then known else FALLBACK
	local code = if type(patternCode) == "string" then patternCode else ""
	return {
		patternCode = code,
		shape = source.shape,
		radius = source.radius,
		length = source.length,
		width = source.width,
		halfAngleDeg = source.halfAngleDeg,
	}
end

function DungeonLayoutRules.isPointInTelegraph(
	originX: number,
	originZ: number,
	dirX: number,
	dirZ: number,
	targetX: number,
	targetZ: number,
	spec: TelegraphSpec
): boolean
	if
		not isFinite(originX)
		or not isFinite(originZ)
		or not isFinite(dirX)
		or not isFinite(dirZ)
		or not isFinite(targetX)
		or not isFinite(targetZ)
		or not isFinite(spec.radius)
		or not isFinite(spec.length)
		or not isFinite(spec.width)
		or not isFinite(spec.halfAngleDeg)
	then
		return false
	end

	local dx = targetX - originX
	local dz = targetZ - originZ
	local distSq = dx * dx + dz * dz
	if spec.shape == "Circle" then
		if spec.radius < 0 then
			return false
		end
		return distSq <= spec.radius * spec.radius
	end

	local dirLenSq = dirX * dirX + dirZ * dirZ
	if dirLenSq <= 1e-12 then
		return false
	end
	local dirLen = math.sqrt(dirLenSq)
	local forwardX = dirX / dirLen
	local forwardZ = dirZ / dirLen
	local forward = dx * forwardX + dz * forwardZ
	local lateral = dx * -forwardZ + dz * forwardX

	if spec.shape == "Cone" then
		if spec.radius < 0 then
			return false
		end
		if distSq > spec.radius * spec.radius then
			return false
		end
		if distSq <= 1e-12 then
			return true
		end
		local half = math.clamp(spec.halfAngleDeg, 0, 180)
		local cosine = forward / math.sqrt(distSq)
		return cosine >= math.cos(math.rad(half)) - 1e-6
	end

	if spec.shape == "Rect" then
		local halfWidth = spec.width * 0.5
		return forward >= 0 and forward <= spec.length and math.abs(lateral) <= halfWidth
	end

	return false
end

return DungeonLayoutRules
