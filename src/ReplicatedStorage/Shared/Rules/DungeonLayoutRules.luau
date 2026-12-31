--!strict
-- Pure spatial layout for 500-stud vertical dungeon floors and AshWyvern telegraph shapes.
-- Zero Roblox engine globals so Lune can verify arena bounds and AoE containment.

local DungeonLayoutRules = {}

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type DungeonLaneId = "Center" | "Left" | "Right"
export type ArenaShapeId = "Circle" | "Octagon" | "SquareCourt"
export type BossDoorwayId = "South" | "West" | "East"

export type BossArenaDoorway = {
	id: BossDoorwayId,
	lane: DungeonLaneId,
	angleRad: number,
	widthStuds: number,
	center: Vec3,
	outsidePos: Vec3,
}

export type ArenaPerimeterSegment = {
	name: string,
	kind: "Wall" | "Door",
	doorwayId: BossDoorwayId?,
	angleRad: number,
	center: Vec3,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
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
	bossArenaShape: ArenaShapeId,
	bossEntrance: Vec3,
	bossSpawn: Vec3,
	warpSafeRadius: number,
	fieldHuntZone: Bounds2D,
	bossEntranceSafeRadius: number,
	bossGatePos: Vec3,
	bossInfoSignPos: Vec3,
	guidePathStart: Vec3,
	guidePathEnd: Vec3,
	bossDoorways: { BossArenaDoorway },
	laneWaypoints: { [DungeonLaneId]: { Vec3 } },
	leftElitePos: Vec3,
	rightShrinePos: Vec3,
}

export type LayoutOptions = {
	bossArenaDiameter: number?,
	arenaShape: ArenaShapeId?,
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
local ARENA_EDGE_CLAMP_INSET = 2.5

DungeonLayoutRules.DEFAULT_BOSS_DIAMETER = DEFAULT_BOSS_DIAMETER
DungeonLayoutRules.DEFAULT_PORTAL_TO_BOSS = DEFAULT_PORTAL_TO_BOSS
DungeonLayoutRules.PORTAL_EDGE_INSET = PORTAL_EDGE_INSET
DungeonLayoutRules.BORDER_HEIGHT = BORDER_HEIGHT
DungeonLayoutRules.BORDER_THICKNESS = BORDER_THICKNESS
DungeonLayoutRules.SLOT_ORIGIN_STRIDE = SLOT_ORIGIN_STRIDE
DungeonLayoutRules.ARENA_EDGE_CLAMP_INSET = ARENA_EDGE_CLAMP_INSET
local FALLBACK_RADIUS = 8
local WARP_SAFE_RADIUS = 22
local BOSS_ENTRANCE_SAFE_RADIUS = 18
local HUNT_INSET = 10
local HUNT_MIN_X = -150
local HUNT_MAX_X = 150
local DOOR_WIDTH_STUDS = 16
local DOOR_OUTSIDE_STUDS = 14
local LANE_EDGE_INSET = 24
local LANE_SAMPLE_INSET = 16
local LANE_ARENA_CLEARANCE = 12
local ARENA_SEGMENT_COUNT = 36
local ARENA_WALL_HEIGHT = 22
local ARENA_WALL_THICKNESS = 3
local ARENA_DOOR_THICKNESS = 2.2
local ARENA_DOOR_LIP = 1.5
local ARENA_CHORD_SCALE = 1.08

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

local function clampAbs(value: number, limit: number): number
	if not isFinite(value) or not isFinite(limit) or limit < 0 then
		return 0
	end
	return math.clamp(value, -limit, limit)
end

local function copyVec(point: Vec3): Vec3
	return { x = point.x, y = point.y, z = point.z }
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

function DungeonLayoutRules.sampleLanePoint(
	layout: FloorLayout,
	lane: DungeonLaneId,
	t: number,
	lateralOffset: number?
): Vec3
	local clampedT = 0.5
	if isFinite(t) then
		clampedT = math.clamp(t, 0, 1)
	end
	local points = layout.laneWaypoints[lane]
	if #points == 0 then
		return copyVec(layout.dungeonEntrance)
	end
	local anchor = points[1]
	local toward = if #points >= 2 then points[2] else points[1]
	local along = 0
	if #points >= 2 then
		local total = 0
		local lengths: { number } = {}
		for index = 1, #points - 1 do
			local fromPoint = points[index]
			local toPoint = points[index + 1]
			local dx = toPoint.x - fromPoint.x
			local dz = toPoint.z - fromPoint.z
			local len = math.sqrt(dx * dx + dz * dz)
			lengths[index] = len
			total += len
		end
		if total > 1e-8 then
			local travelled = clampedT * total
			local acc = 0
			local chosen = #lengths
			if travelled < total then
				for index = 1, #lengths do
					local len = lengths[index]
					if index == #lengths or acc + len >= travelled then
						chosen = index
						break
					end
					acc += len
				end
			else
				acc = total - lengths[#lengths]
			end
			local len = lengths[chosen]
			along = 1
			if len > 1e-8 and travelled < total then
				along = math.clamp((travelled - acc) / len, 0, 1)
			end
			anchor = points[chosen]
			toward = points[chosen + 1]
		end
	end
	local x = anchor.x + (toward.x - anchor.x) * along
	local y = anchor.y + (toward.y - anchor.y) * along
	local z = anchor.z + (toward.z - anchor.z) * along
	if lateralOffset ~= nil and isFinite(lateralOffset) and lateralOffset ~= 0 then
		local tangentX = toward.x - anchor.x
		local tangentZ = toward.z - anchor.z
		local tangentLen = math.sqrt(tangentX * tangentX + tangentZ * tangentZ)
		if tangentLen > 1e-8 then
			x += (-tangentZ / tangentLen) * lateralOffset
			z += (tangentX / tangentLen) * lateralOffset
		end
		local deckHalf = finitePositive(layout.sizeStuds, DEFAULT_SIZE) * 0.5
		local limit = deckHalf - LANE_SAMPLE_INSET
		if limit < 0 then
			limit = 0
		end
		x = clampAbs(x, limit)
		z = clampAbs(z, limit)
		local arenaCenter = layout.bossArenaCenter
		local minRadius = layout.bossArenaRadius + LANE_ARENA_CLEARANCE
		if isFinite(arenaCenter.x) and isFinite(arenaCenter.z) and isFinite(minRadius) and minRadius > 0 then
			local dx = x - arenaCenter.x
			local dz = z - arenaCenter.z
			local distSq = dx * dx + dz * dz
			if distSq < minRadius * minRadius then
				local dist = math.sqrt(distSq)
				if dist <= 1e-8 then
					dx = 0
					dz = 1
					dist = 1
				end
				x = arenaCenter.x + (dx / dist) * minRadius
				z = arenaCenter.z + (dz / dist) * minRadius
				x = clampAbs(x, limit)
				z = clampAbs(z, limit)
			end
		end
	end
	return { x = x, y = y, z = z }
end

function DungeonLayoutRules.normalizeArenaShape(raw: string?): ArenaShapeId
	local shape = if type(raw) == "string" then string.match(raw, "^%s*(.-)%s*$") else nil
	if shape == "SquareCourt" or shape == "Octagon" then
		return shape
	end
	return "Circle"
end

function DungeonLayoutRules.computeArenaPerimeterSegments(
	layout: FloorLayout,
	segmentCount: number?,
	wallHeight: number?,
	pierOffset: number?
): { ArenaPerimeterSegment }
	local radius = layout.bossArenaRadius
	local arenaCenter = layout.bossArenaCenter
	if not isFinite(radius) or radius <= 0 or not isFinite(arenaCenter.x) or not isFinite(arenaCenter.z) then
		return {}
	end
	local count = ARENA_SEGMENT_COUNT
	if segmentCount ~= nil and isFinite(segmentCount) and segmentCount >= 3 then
		count = math.max(3, math.floor(segmentCount))
	end
	local height = ARENA_WALL_HEIGHT
	if wallHeight ~= nil and isFinite(wallHeight) and wallHeight > 0 then
		height = wallHeight
	end
	local midY = finiteOr(layout.originY, 0) + height * 0.5
	local tau = math.pi * 2
	local baseStep = tau / count
	local segments: { ArenaPerimeterSegment } = {}

	local function pushSegment(
		name: string,
		kind: "Wall" | "Door",
		doorwayId: BossDoorwayId?,
		angle: number,
		sizeX: number,
		sizeZ: number,
		offset: number?
	)
		table.insert(segments, {
			name = name,
			kind = kind,
			doorwayId = doorwayId,
			angleRad = angle,
			center = {
				x = arenaCenter.x + math.cos(angle) * radius - math.sin(angle) * (offset or 0),
				y = midY,
				z = arenaCenter.z + math.sin(angle) * radius + math.cos(angle) * (offset or 0),
			},
			sizeX = sizeX,
			sizeY = height,
			sizeZ = sizeZ,
		})
	end

	-- End the wall inside each physical pier. The seal shares that opening,
	-- while targeting, spawn positions and the tutorial keep their own widths.
	local function opening(door: BossArenaDoorway): number
		local width = if isFinite(door.widthStuds) and door.widthStuds > 0 then door.widthStuds else DOOR_WIDTH_STUDS
		if pierOffset and isFinite(pierOffset) and pierOffset > 0 and pierOffset < radius * (math.sqrt(2) - 1) then
			return math.max(width, 2 * pierOffset)
		end
		return width
	end

	local function emitCircle()
		-- Inflated chords overlap their neighbors by ~8% and stop flush with each doorway arc.
		local function inflatedHalf(step: number): number
			return math.atan(ARENA_CHORD_SCALE * math.sin(step * 0.5))
		end

		local function emitArc(a0: number, a1: number)
			local arc = a1 - a0
			if arc <= 1e-5 then
				return
			end
			local pieces = math.max(1, math.floor(arc / baseStep + 0.5))
			if pieces == 1 then
				local sizeX = 2 * radius * math.tan(arc * 0.5)
				pushSegment("ArenaWall", "Wall", nil, (a0 + a1) * 0.5, sizeX, ARENA_WALL_THICKNESS)
				return
			end
			local step = arc / (pieces + (ARENA_CHORD_SCALE - 1))
			local guard = 0
			while guard < 10 do
				guard += 1
				local covered = (pieces - 1) * step + 2 * inflatedHalf(step)
				if covered <= 1e-9 then
					break
				end
				local nextStep = step * arc / covered
				if math.abs(nextStep - step) <= 1e-9 then
					step = nextStep
					break
				end
				step = nextStep
			end
			local halfCov = inflatedHalf(step)
			local sizeX = 2 * radius * math.sin(step * 0.5) * ARENA_CHORD_SCALE
			for piece = 1, pieces do
				pushSegment("ArenaWall", "Wall", nil, a0 + halfCov + (piece - 1) * step, sizeX, ARENA_WALL_THICKNESS)
			end
		end

		local function doorHalfAngle(width: number): number
			local ratio = (width * 0.5) / math.max(1, radius)
			return math.asin(math.clamp(ratio, 0, 0.9))
		end

		local gaps: { { start: number, stop: number } } = {}
		for _, door in layout.bossDoorways do
			if isFinite(door.angleRad) and isFinite(door.widthStuds) and door.widthStuds > 0 then
				local half = doorHalfAngle(opening(door))
				local startAngle = door.angleRad - half
				local stopAngle = door.angleRad + half
				if startAngle < 0 then
					table.insert(gaps, { start = startAngle + tau, stop = tau })
					table.insert(gaps, { start = 0, stop = stopAngle })
				elseif stopAngle > tau then
					table.insert(gaps, { start = startAngle, stop = tau })
					table.insert(gaps, { start = 0, stop = stopAngle - tau })
				else
					table.insert(gaps, { start = startAngle, stop = stopAngle })
				end
			end
		end
		table.sort(gaps, function(a, b)
			return a.start < b.start
		end)
		local merged: { { start: number, stop: number } } = {}
		for _, gap in gaps do
			if gap.stop > gap.start then
				local last = merged[#merged]
				if last ~= nil and gap.start <= last.stop + 1e-9 then
					if gap.stop > last.stop then
						last.stop = gap.stop
					end
				else
					table.insert(merged, { start = gap.start, stop = gap.stop })
				end
			end
		end
		local cursor = 0
		for _, gap in merged do
			if gap.start > cursor + 1e-8 then
				emitArc(cursor, gap.start)
			end
			if gap.stop > cursor then
				cursor = gap.stop
			end
		end
		if cursor < tau - 1e-8 then
			emitArc(cursor, tau)
		end
	end

	local shape = layout.bossArenaShape
	if shape == "SquareCourt" or shape == "Octagon" then
		local edges = if shape == "SquareCourt" then 4 else 8
		local halfEdge = if edges == 4 then radius else radius * (math.sqrt(2) - 1)
		for i = 0, edges - 1 do
			local angle = i * tau / edges
			local halfGap = 0
			for _, door in layout.bossDoorways do
				if door.angleRad == angle then
					halfGap = opening(door) / 2
					break
				end
			end
			if halfGap == 0 then
				pushSegment("ArenaWall", "Wall", nil, angle, 2 * halfEdge, ARENA_WALL_THICKNESS)
			elseif halfGap < halfEdge then
				for _, sign in { -1, 1 } do
					pushSegment(
						"ArenaWall",
						"Wall",
						nil,
						angle,
						halfEdge - halfGap,
						ARENA_WALL_THICKNESS,
						sign * (halfEdge + halfGap) / 2
					)
				end
			end
		end
	else
		emitCircle()
	end

	for _, door in layout.bossDoorways do
		if isFinite(door.angleRad) then
			local width = opening(door)
			pushSegment(
				"ArenaDoor_" .. door.id,
				"Door",
				door.id,
				door.angleRad,
				width + ARENA_DOOR_LIP,
				ARENA_DOOR_THICKNESS
			)
		end
	end

	table.sort(segments, function(a, b)
		return a.angleRad < b.angleRad
	end)
	local wallIndex = 0
	for _, segment in segments do
		if segment.kind == "Wall" then
			wallIndex += 1
			segment.name = string.format("ArenaWall_%02d", wallIndex)
		end
	end
	return segments
end

-- Existing runtime callers use the original name.
DungeonLayoutRules.computeArenaPerimeter = DungeonLayoutRules.computeArenaPerimeterSegments

function DungeonLayoutRules.nearestDoorOutsidePos(x: number, z: number, layout: FloorLayout): Vec3
	if not isFinite(x) or not isFinite(z) then
		return copyVec(layout.bossEntrance)
	end
	local best: Vec3? = nil
	local bestDist = math.huge
	for _, door in layout.bossDoorways do
		local pos = door.outsidePos
		if isFinite(pos.x) and isFinite(pos.z) then
			local dx = x - pos.x
			local dz = z - pos.z
			local dist = dx * dx + dz * dz
			if best == nil or dist < bestDist then
				best = pos
				bestDist = dist
			end
		end
	end
	if best == nil then
		return copyVec(layout.bossEntrance)
	end
	return copyVec(best)
end

function DungeonLayoutRules.isNearBossDoorway(x: number, z: number, layout: FloorLayout, padStuds: number?): boolean
	if not isFinite(x) or not isFinite(z) then
		return false
	end
	local pad = 6
	if padStuds ~= nil and isFinite(padStuds) then
		pad = padStuds
	end
	for _, door in layout.bossDoorways do
		local width = if isFinite(door.widthStuds) then door.widthStuds else 0
		local reach = width * 0.5 + pad
		if reach >= 0 then
			local reachSq = reach * reach
			local center = door.center
			if isFinite(center.x) and isFinite(center.z) then
				local dx = x - center.x
				local dz = z - center.z
				if dx * dx + dz * dz <= reachSq then
					return true
				end
			end
			local outside = door.outsidePos
			if isFinite(outside.x) and isFinite(outside.z) then
				local dx = x - outside.x
				local dz = z - outside.z
				if dx * dx + dz * dz <= reachSq then
					return true
				end
			end
		end
	end
	return false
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
	local arenaX = 0
	local sideX = math.min(half - 55, math.max(radius + 65, 145))
	local borderLimit = half - LANE_EDGE_INSET
	local function waypoint(x: number, z: number): Vec3
		return {
			x = clampAbs(x, borderLimit),
			y = deckY,
			z = clampAbs(z, borderLimit),
		}
	end
	local centerLane = {
		waypoint(arenaX, portalZ - 28),
		waypoint(arenaX, entranceZ + 18),
	}
	-- Turn over the bridge decks so interpolated points never cut across the canals.
	local leftLane = {
		waypoint(-28, portalZ - 14),
		waypoint(-sideX, portalZ),
		waypoint(-sideX - 10, (portalZ + arenaZ) * 0.5),
		waypoint(-sideX, arenaZ),
		waypoint(arenaX - radius - 24, arenaZ),
	}
	local rightLane: { Vec3 } = {}
	for index = 1, #leftLane do
		local point = leftLane[index]
		rightLane[index] = { x = -point.x, y = point.y, z = point.z }
	end
	local function makeDoor(id: BossDoorwayId, lane: DungeonLaneId, angle: number): BossArenaDoorway
		local cosine = math.cos(angle)
		local sine = math.sin(angle)
		return {
			id = id,
			lane = lane,
			angleRad = angle,
			widthStuds = DOOR_WIDTH_STUDS,
			center = {
				x = arenaX + cosine * radius,
				y = deckY,
				z = arenaZ + sine * radius,
			},
			outsidePos = {
				x = arenaX + cosine * (radius + DOOR_OUTSIDE_STUDS),
				y = deckY + 4,
				z = arenaZ + sine * (radius + DOOR_OUTSIDE_STUDS),
			},
		}
	end
	local layout: FloorLayout = {
		floor = floorNumber,
		originY = deckY,
		sizeStuds = size,
		deckCenter = { x = 0, y = deckY, z = 0 },
		dungeonEntrance = { x = 0, y = deckY + 4, z = portalZ },
		bossArenaCenter = { x = arenaX, y = deckY, z = arenaZ },
		bossArenaRadius = radius,
		bossArenaShape = DungeonLayoutRules.normalizeArenaShape(if options then options.arenaShape else nil),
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
		bossInfoSignPos = { x = -11, y = deckY, z = arenaZ + radius + 22 },
		guidePathStart = { x = 0, y = deckY, z = portalZ - 18 },
		guidePathEnd = { x = 0, y = deckY, z = entranceZ + 12 },
		bossDoorways = {
			makeDoor("South", "Center", math.pi * 0.5),
			makeDoor("West", "Left", math.pi),
			makeDoor("East", "Right", 0),
		},
		laneWaypoints = {
			Center = centerLane,
			Left = leftLane,
			Right = rightLane,
		},
		leftElitePos = { x = 0, y = deckY, z = 0 },
		rightShrinePos = { x = 0, y = deckY, z = 0 },
	}
	layout.leftElitePos = DungeonLayoutRules.sampleLanePoint(layout, "Left", 0.5)
	layout.rightShrinePos = DungeonLayoutRules.sampleLanePoint(layout, "Right", 0.5)
	return layout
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

local INV_SQRT2 = 0.7071067811865476

function DungeonLayoutRules.containsArenaOffset(shape: ArenaShapeId?, dx: number, dz: number, inner: number): boolean
	if shape == "SquareCourt" or shape == "Octagon" then
		local x, z = math.abs(dx), math.abs(dz)
		return x <= inner and z <= inner and (shape == "SquareCourt" or (x + z) * INV_SQRT2 <= inner)
	end
	return dx * dx + dz * dz <= inner * inner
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
	return DungeonLayoutRules.containsArenaOffset(layout.bossArenaShape, dx, dz, inner)
end

-- Clamps an XZ position to the nearest point inside the boss arena edge (inset from the barrier wall).
-- Used when knockback pushes a player past the active boss arena barrier so they stay at the edge
-- instead of teleporting back to the arena center.
function DungeonLayoutRules.clampInsideBossArena(x: number, z: number, layout: FloorLayout, inset: number?): Vec3
	local originY = finiteOr(layout.originY, 0)
	local center = layout.bossArenaCenter
	local centerX = if type(center) == "table" then finiteOr(center.x, 0) else 0
	local centerZ = if type(center) == "table" then finiteOr(center.z, 0) else 0
	local radius = finiteOr(layout.bossArenaRadius, 0)
	if not isFinite(x) or not isFinite(z) or radius <= 0 then
		return { x = centerX, y = originY, z = centerZ }
	end
	local rawInset = if inset ~= nil and isFinite(inset) then inset :: number else ARENA_EDGE_CLAMP_INSET
	local safeInset = math.clamp(rawInset, 0, math.max(0, radius - 1))
	local safeR = math.max(0, radius - safeInset)
	if safeR <= 0 then
		return { x = centerX, y = originY, z = centerZ }
	end

	local dx = x - centerX
	local dz = z - centerZ
	local shape = layout.bossArenaShape
	if DungeonLayoutRules.containsArenaOffset(shape, dx, dz, safeR) then
		return { x = x, y = originY, z = z }
	end

	local clampedDx = dx
	local clampedDz = dz
	if shape == "SquareCourt" then
		clampedDx = math.clamp(dx, -safeR, safeR)
		clampedDz = math.clamp(dz, -safeR, safeR)
	elseif shape == "Octagon" then
		local ax = math.abs(dx)
		local az = math.abs(dz)
		local diagLimit = safeR / INV_SQRT2
		if diagLimit > 1e-5 then
			diagLimit -= 1e-6
		end
		local cx = ax
		local cz = az
		local excess = (ax + az) - diagLimit
		if excess > 0 then
			local px = ax - excess * 0.5
			local pz = az - excess * 0.5
			if px > safeR then
				cx = safeR
				cz = math.min(az, math.max(0, diagLimit - safeR))
			elseif pz > safeR then
				cz = safeR
				cx = math.min(ax, math.max(0, diagLimit - safeR))
			else
				cx = px
				cz = pz
			end
		else
			cx = math.min(ax, safeR)
			cz = math.min(az, safeR)
		end
		clampedDx = if dx < 0 then -cx else cx
		clampedDz = if dz < 0 then -cz else cz
	else
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist > 1e-6 then
			local scale = safeR / dist
			clampedDx = dx * scale
			clampedDz = dz * scale
		else
			clampedDx = 0
			clampedDz = 0
		end
	end

	return {
		x = centerX + clampedDx,
		y = originY,
		z = centerZ + clampedDz,
	}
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

-- Offset along +Z (behind the -Z-facing player spawn at dungeonEntrance).
-- Env_DungeonWarpGate has half-depth 6.5 studs; +11 studs places its front edge at portalZ + 4.5
-- (4.5 studs clear behind player spawn) and rear edge at portalZ + 17.5 (4.5 studs inside StartPlaza back edge portalZ + 22).
DungeonLayoutRules.WARP_GATE_BACK_OFFSET_STUDS = 11

-- Computes the world position for the visual/collidable warp portal prop slightly behind dungeonEntrance.
function DungeonLayoutRules.computeWarpGatePos(layout: FloorLayout): Vec3
	local entrance = if type(layout) == "table" then layout.dungeonEntrance else nil
	local x = 0
	local y = 0
	local z = 0
	if type(layout) == "table" then
		y = finiteOr(layout.originY, 0)
	end
	if type(entrance) == "table" then
		x = finiteOr(entrance.x, 0)
		z = finiteOr(entrance.z, 0)
	end
	return {
		x = x,
		y = y,
		z = z + DungeonLayoutRules.WARP_GATE_BACK_OFFSET_STUDS,
	}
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
