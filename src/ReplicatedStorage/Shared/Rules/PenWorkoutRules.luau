--!strict
local Rules = {}

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type SquatPose = {
	bend: number,
	thighAngle: number,
	shinAngle: number,
	spineAngle: number,
	armAngle: number,
	foreArmAngle: number,
	hipX: number,
	hipY: number,
	hipZ: number,
}

export type StationKind =
	"Dumbbell"
	| "Squat"
	| "PushUp"
	| "Burpee"
	| "AirSquat"
	| "Snatch"
	| "OverheadSquat"
	| "BackSquat"
	| "KettlebellSwing"

export type ExerciseId =
	"DumbbellCurl"
	| "Squat"
	| "BicepCurl"
	| "AirSquat"
	| "PushUp"
	| "Burpee"
	| "Snatch"
	| "OverheadSquat"
	| "BackSquat"
	| "KettlebellSwing"

export type WorkoutPropType = "None" | "DualDumbbell" | "Barbell" | "Kettlebell"

export type WorkoutStation = {
	id: number,
	kind: StationKind,
	row: "Top" | "Center" | "Bottom",
	x: number,
	z: number,
	yaw: number,
	radius: number,
	anchorName: string?,
	propType: WorkoutPropType?,
	unlockFloor: number?,
}

export type WorkoutPlan = {
	point: number,
	kind: StationKind,
	situation: string,
	durationSec: number,
	restSec: number,
}

export type PatrolTrack = {
	laneHalfX: number,
	trackHalfZ: number,
	straightZ: number,
	perimeter: number,
}

Rules.approach = 18
Rules.UNIFORM_WALK_SPEED = 3.2
Rules.SLIDE_WALK_MIN_SPEED = 0.35
Rules.MAX_STATIONS = 19
Rules.MAX_ALL_STATIONS = 26
Rules.EXERCISE_STATION_START = 20
Rules.WORKOUT_MIN_SEC = 90
Rules.WORKOUT_MAX_SEC = 120
Rules.REST_MIN_SEC = 30
Rules.REST_MAX_SEC = 60
Rules.STATION_RADIUS = 1.5
Rules.BOSS_COLLISION_RADIUS = 3.0
Rules.MOB_COLLISION_RADIUS = 1.8
Rules.PATROL_LOOKAHEAD = 9.0
Rules.INITIAL_STAGGER_MIN_SEC = 1
Rules.INITIAL_STAGGER_MAX_SEC = 15
Rules.PATROL_LANE_OFFSET_MAX = 1.2
Rules.ENTRY_SWITCH_DIST = 2.0

local MAX_THIGH_RAD = math.rad(58)
local MAX_SHIN_RAD = math.rad(32)
local MAX_SPINE_RAD = -0.44
local ARM_BASE_RAD = 0.55
local ARM_BEND_RAD = 1.0
local FOREARM_RAD = 0.65
local DEFAULT_SIDE = 50
local DEFAULT_DEPTH = 130
local TOP_DUMBBELL_Z = { -0.38, -0.24, -0.10, 0.04, 0.18, 0.32 }
local BOTTOM_DUMBBELL_Z = { -0.04, 0.10, 0.24, 0.38 }

local function isFinite(v: number?): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

local function sanitizeDim(value: number, fallback: number): number
	if not isFinite(value) or value <= 0 then
		return fallback
	end
	return value
end

local function sanitizePatrolDim(value: number, fallback: number, minValue: number): number
	if not isFinite(value) or value <= 0 then
		return fallback
	end
	return math.max(value, minValue)
end

local function sanitizeRoll(roll: number): number
	if not isFinite(roll) then
		return 0
	end
	if roll < 0 then
		return 0
	end
	if roll >= 1 then
		return 1 - 1e-12
	end
	return roll
end

local function wrapDistance(track: PatrolTrack, s: number): number
	local perimeter = track.perimeter
	if not isFinite(perimeter) or perimeter <= 0 then
		return 0
	end
	local u = if isFinite(s) then s else 0
	u %= perimeter
	if u < 0 then
		u += perimeter
	end
	if u >= perimeter then
		u = 0
	end
	return u
end

local function distSq(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function rotX(v: Vec3, angle: number): (number, number, number)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return v.x, v.y * c - v.z * s, v.y * s + v.z * c
end

local function legShift(a: Vec3, b: Vec3, thigh: number, shin: number): (number, number)
	local _, ay, az = rotX(a, thigh)
	local _, by, bz = rotX(b, -shin)
	return (a.y - ay) + (b.y - by), (a.z - az) + (b.z - bz)
end

local function makeStation(
	id: number,
	kind: StationKind,
	row: "Top" | "Center" | "Bottom",
	x: number,
	z: number,
	yaw: number
): WorkoutStation
	return {
		id = id,
		kind = kind,
		row = row,
		x = x,
		z = z,
		yaw = yaw,
		radius = Rules.STATION_RADIUS,
	}
end

function Rules.buildStations(side: number, depth: number): { WorkoutStation }
	local safeSide = sanitizeDim(side, DEFAULT_SIDE)
	local safeDepth = sanitizeDim(depth, DEFAULT_DEPTH)
	local stations: { WorkoutStation } = table.create(Rules.MAX_STATIONS)
	local topX = safeSide * 0.31
	local bottomX = -safeSide * 0.31
	for index, fraction in TOP_DUMBBELL_Z do
		local id = index * 2 - 1
		stations[id] = makeStation(id, "Dumbbell", "Top", topX, safeDepth * fraction, math.pi / 2)
	end
	for index, fraction in BOTTOM_DUMBBELL_Z do
		local id = 11 + index * 2
		stations[id] = makeStation(id, "Dumbbell", "Bottom", bottomX, safeDepth * fraction, -math.pi / 2)
	end
	for k = 1, 9 do
		local id = k * 2
		local fraction = -0.28 + (k - 1) * 0.07
		stations[id] = makeStation(id, "Squat", "Center", 0, safeDepth * fraction, 0)
	end
	return stations
end

function Rules.unlockedStationCount(maxPenSlots: number?): number
	if type(maxPenSlots) ~= "number" or not isFinite(maxPenSlots) or maxPenSlots <= 0 then
		return 0
	end
	return math.clamp(math.floor(maxPenSlots), 0, Rules.MAX_STATIONS)
end

local EXERCISE_UNLOCK_FLOOR: { [ExerciseId]: number } = {
	DumbbellCurl = 0,
	Squat = 0,
	BicepCurl = 1,
	AirSquat = 3,
	PushUp = 5,
	Burpee = 7,
	Snatch = 9,
	OverheadSquat = 11,
	BackSquat = 13,
	KettlebellSwing = 15,
}

local STATION_UNLOCK_FLOOR: { [StationKind]: number } = {
	Dumbbell = 0,
	Squat = 0,
	AirSquat = 3,
	PushUp = 5,
	Burpee = 7,
	Snatch = 9,
	OverheadSquat = 11,
	BackSquat = 13,
	KettlebellSwing = 15,
}

local SPECIAL_STATION_KINDS: { [number]: StationKind } = {
	[20] = "PushUp",
	[21] = "Burpee",
	[22] = "AirSquat",
	[23] = "Snatch",
	[24] = "OverheadSquat",
	[25] = "BackSquat",
	[26] = "KettlebellSwing",
}

local STATION_SITUATION: { [StationKind]: string } = {
	Dumbbell = "PenDumbbell",
	Squat = "PenSquat",
	PushUp = "PenPushUp",
	Burpee = "PenBurpee",
	AirSquat = "PenAirSquat",
	Snatch = "PenSnatch",
	OverheadSquat = "PenOverheadSquat",
	BackSquat = "PenBackSquat",
	KettlebellSwing = "PenKettlebellSwing",
}

local function sanitizeFloor(highestClearedFloor: number?): number
	if type(highestClearedFloor) ~= "number" or not isFinite(highestClearedFloor) or highestClearedFloor < 0 then
		return 0
	end
	return math.floor(highestClearedFloor)
end

function Rules.unlockedExercisesForFloor(highestClearedFloor: number?): { [ExerciseId]: boolean }
	local floor = sanitizeFloor(highestClearedFloor)
	local unlocked: { [ExerciseId]: boolean } = {}
	for exerciseId, reqFloor in EXERCISE_UNLOCK_FLOOR do
		unlocked[exerciseId] = floor >= reqFloor
	end
	return unlocked
end

function Rules.isStationKindUnlocked(kind: StationKind, highestClearedFloor: number?): boolean
	local req = STATION_UNLOCK_FLOOR[kind]
	if req == nil then
		return false
	end
	return sanitizeFloor(highestClearedFloor) >= req
end

function Rules.pickClipForStation(
	kind: StationKind,
	highestClearedFloor: number?,
	roll: number
): (string, WorkoutPropType)
	local floor = sanitizeFloor(highestClearedFloor)
	local safeRoll = sanitizeRoll(roll)
	if kind == "Dumbbell" then
		if floor >= 1 and safeRoll >= 0.5 then
			return "Boss_Gym_Exercise_BicepCurl", "DualDumbbell"
		end
		return "Boss_Gym_Idle_DumbbellCurl", "DualDumbbell"
	elseif kind == "Squat" then
		if floor >= 3 and safeRoll >= 0.5 then
			return "Boss_Gym_Exercise_AirSquat", "None"
		end
		return "Boss_Gym_Idle_Squat", "None"
	elseif kind == "PushUp" then
		return "Boss_Gym_Exercise_PushUp", "None"
	elseif kind == "Burpee" then
		return "Boss_Gym_Exercise_Burpee", "None"
	elseif kind == "AirSquat" then
		return "Boss_Gym_Exercise_AirSquat", "None"
	elseif kind == "Snatch" then
		return "Boss_Gym_Exercise_Snatch", "Barbell"
	elseif kind == "OverheadSquat" then
		return "Boss_Gym_Exercise_OverheadSquat", "Barbell"
	elseif kind == "BackSquat" then
		return "Boss_Gym_Exercise_BackSquat", "Barbell"
	elseif kind == "KettlebellSwing" then
		return "Boss_Gym_Exercise_KettlebellSwing", "Kettlebell"
	end
	return "Boss_Gym_Idle_DumbbellCurl", "DualDumbbell"
end

function Rules.buildGymExerciseStations(side: number, depth: number): { WorkoutStation }
	local safeSide = sanitizeDim(side, DEFAULT_SIDE)
	local safeDepth = sanitizeDim(depth, DEFAULT_DEPTH)
	local topX = safeSide * 0.31
	local bottomX = -safeSide * 0.31
	return {
		{
			id = 20,
			kind = "PushUp",
			row = "Center",
			x = 0,
			z = safeDepth * -0.25,
			yaw = 0,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_PushUp1",
			propType = "None",
			unlockFloor = 5,
		},
		{
			id = 21,
			kind = "Burpee",
			row = "Center",
			x = 0,
			z = safeDepth * -0.11,
			yaw = 0,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_Burpee1",
			propType = "None",
			unlockFloor = 7,
		},
		{
			id = 22,
			kind = "AirSquat",
			row = "Center",
			x = 0,
			z = safeDepth * 0.02,
			yaw = 0,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_AirSquat1",
			propType = "None",
			unlockFloor = 3,
		},
		{
			id = 23,
			kind = "Snatch",
			row = "Top",
			x = topX,
			z = safeDepth * -0.08,
			yaw = math.pi / 2,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_Snatch1",
			propType = "Barbell",
			unlockFloor = 9,
		},
		{
			id = 24,
			kind = "OverheadSquat",
			row = "Top",
			x = topX,
			z = safeDepth * 0.19,
			yaw = math.pi / 2,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_OverheadSquat1",
			propType = "Barbell",
			unlockFloor = 11,
		},
		{
			id = 25,
			kind = "BackSquat",
			row = "Bottom",
			x = bottomX,
			z = safeDepth * -0.02,
			yaw = -math.pi / 2,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_BackSquat1",
			propType = "Barbell",
			unlockFloor = 13,
		},
		{
			id = 26,
			kind = "KettlebellSwing",
			row = "Center",
			x = 0,
			z = safeDepth * 0.24,
			yaw = 0,
			radius = Rules.STATION_RADIUS,
			anchorName = "PenWorkout_Kettlebell1",
			propType = "Kettlebell",
			unlockFloor = 15,
		},
	}
end

function Rules.buildAllStations(side: number, depth: number): { WorkoutStation }
	local stations = Rules.buildStations(side, depth)
	for _, extra in Rules.buildGymExerciseStations(side, depth) do
		stations[extra.id] = extra
	end
	return stations
end

function Rules.stationKind(stationId: number?): StationKind?
	if type(stationId) ~= "number" or not isFinite(stationId) then
		return nil
	end
	if stationId ~= math.floor(stationId) or stationId < 1 or stationId > Rules.MAX_ALL_STATIONS then
		return nil
	end
	if stationId <= Rules.MAX_STATIONS then
		if stationId % 2 == 1 then
			return "Dumbbell"
		end
		return "Squat"
	end
	return SPECIAL_STATION_KINDS[stationId]
end

function Rules.rollDurationSec(roll: number): number
	local safeRoll = sanitizeRoll(roll)
	return Rules.WORKOUT_MIN_SEC + math.clamp(math.floor(safeRoll * 31), 0, 30)
end

function Rules.rollRestSec(roll: number): number
	local safeRoll = sanitizeRoll(roll)
	return Rules.REST_MIN_SEC + math.clamp(math.floor(safeRoll * 31), 0, 30)
end

function Rules.pickStation(
	maxPenSlots: number,
	occupied: { [number]: boolean }?,
	rollStation: number,
	rollDuration: number,
	rollRest: number,
	highestClearedFloor: number?
): WorkoutPlan?
	local unlocked = Rules.unlockedStationCount(maxPenSlots)
	if unlocked <= 0 then
		return nil
	end
	local free: { number } = {}
	for id = 1, unlocked do
		if not (occupied and occupied[id]) then
			table.insert(free, id)
		end
	end
	if highestClearedFloor ~= nil then
		local floor = sanitizeFloor(highestClearedFloor)
		for id = Rules.EXERCISE_STATION_START, Rules.MAX_ALL_STATIONS do
			local specialKind = SPECIAL_STATION_KINDS[id]
			if
				specialKind ~= nil
				and Rules.isStationKindUnlocked(specialKind, floor)
				and not (occupied and occupied[id])
			then
				table.insert(free, id)
			end
		end
	end
	if #free == 0 then
		return nil
	end
	local safeRoll = sanitizeRoll(rollStation)
	local chosen = free[1 + math.clamp(math.floor(safeRoll * #free), 0, #free - 1)]
	local kind = Rules.stationKind(chosen) :: StationKind
	return {
		point = chosen,
		kind = kind,
		situation = STATION_SITUATION[kind] or "PenDumbbell",
		durationSec = Rules.rollDurationSec(rollDuration),
		restSec = Rules.rollRestSec(rollRest),
	}
end

function Rules.phase(now: number, start: number, period: number, durationSec: number): (string, number, number)
	if
		not isFinite(now)
		or not isFinite(start)
		or not isFinite(period)
		or not isFinite(durationSec)
		or period <= 0
		or durationSec <= 0
		or now >= start + durationSec
	then
		return "Done", 0, 0
	end
	if now < start then
		return "Approach", 0, 0
	end
	local cycles = (now - start) / period
	return "Exercise", math.floor(cycles) + 1, cycles % 1
end

function Rules.computeInitialDelays(count: number, rng: () -> number): { number }
	if type(count) ~= "number" or not isFinite(count) or count < 1 then
		return {}
	end
	local n = math.floor(count)
	if n < 1 then
		return {}
	end
	local function nextRoll(): number
		if type(rng) ~= "function" then
			return 0
		end
		return sanitizeRoll(rng())
	end
	local lo = Rules.INITIAL_STAGGER_MIN_SEC
	local hi = Rules.INITIAL_STAGGER_MAX_SEC
	local span = hi - lo
	if n == 1 then
		return { lo + nextRoll() * span }
	end
	local bucket = span / n
	local delays: { number } = table.create(n)
	for i = 1, n do
		delays[i] = lo + (i - 1) * bucket + nextRoll() * bucket
	end
	for i = n, 2, -1 do
		local j = 1 + math.floor(nextRoll() * i)
		if j > i then
			j = i
		end
		delays[i], delays[j] = delays[j], delays[i]
	end
	return delays
end

function Rules.laneOffsetForKey(key: string?): number
	if type(key) ~= "string" or key == "" then
		return 0
	end
	local h = 0
	for i = 1, #key do
		h = (h * 131 + string.byte(key, i)) % 65521
	end
	local unit = h / 65520
	return (unit * 2 - 1) * Rules.PATROL_LANE_OFFSET_MAX
end

function Rules.computeLaneTrack(baseTrack: PatrolTrack, laneOffset: number?): PatrolTrack
	local track = baseTrack
	if type(track) ~= "table" then
		track = Rules.buildPatrolTrack(50, 130)
	end
	local offset = if isFinite(laneOffset) then laneOffset :: number else 0
	offset = math.clamp(offset, -Rules.PATROL_LANE_OFFSET_MAX, Rules.PATROL_LANE_OFFSET_MAX)
	local fallback = Rules.buildPatrolTrack(50, 130)
	local baseLane = if isFinite(track.laneHalfX) then track.laneHalfX else fallback.laneHalfX
	local baseHalfZ = if isFinite(track.trackHalfZ) then track.trackHalfZ else fallback.trackHalfZ
	local laneHalfX = math.max(1.5, baseLane + offset)
	local trackHalfZ = math.max(laneHalfX, baseHalfZ + offset)
	local straightZ = math.max(0, trackHalfZ - laneHalfX)
	return {
		laneHalfX = laneHalfX,
		trackHalfZ = trackHalfZ,
		straightZ = straightZ,
		perimeter = 4 * straightZ + 2 * math.pi * laneHalfX,
	}
end

function Rules.buildPatrolTrack(side: number, depth: number): PatrolTrack
	local safeSide = sanitizePatrolDim(side, DEFAULT_SIDE, 10)
	local safeDepth = sanitizePatrolDim(depth, DEFAULT_DEPTH, 20)
	local laneHalfX = safeSide * 0.155
	local trackHalfZ = safeDepth * 0.41
	local straightZ = math.max(0, trackHalfZ - laneHalfX)
	return {
		laneHalfX = laneHalfX,
		trackHalfZ = trackHalfZ,
		straightZ = straightZ,
		perimeter = 4 * straightZ + 2 * math.pi * laneHalfX,
	}
end

function Rules.samplePatrolTrack(track: PatrolTrack, s: number): (number, number)
	if type(track) ~= "table" then
		return 0, 0
	end
	local laneHalfX = track.laneHalfX
	local straightZ = track.straightZ
	if not isFinite(laneHalfX) or not isFinite(straightZ) or laneHalfX <= 0 then
		return 0, 0
	end
	local u = wrapDistance(track, s)
	local topLen = 2 * straightZ
	local arcLen = math.pi * laneHalfX
	if u < topLen then
		return laneHalfX, -straightZ + u
	end
	if u < topLen + arcLen then
		local angle = (u - topLen) / laneHalfX
		return laneHalfX * math.cos(angle), straightZ + laneHalfX * math.sin(angle)
	end
	if u < topLen + arcLen + topLen then
		return -laneHalfX, straightZ - (u - topLen - arcLen)
	end
	local angle = (u - topLen - arcLen - topLen) / laneHalfX
	return -laneHalfX * math.cos(angle), -straightZ - laneHalfX * math.sin(angle)
end

local function considerCandidate(
	bestS: number,
	bestDist: number,
	s: number,
	px: number,
	pz: number,
	x: number,
	z: number,
	perimeter: number
): (number, number)
	local wrapped = s
	if wrapped >= perimeter then
		wrapped = 0
	end
	local d = distSq(x, z, px, pz)
	if d < bestDist then
		return wrapped, d
	end
	return bestS, bestDist
end

function Rules.nearestTrackDistance(track: PatrolTrack, x: number, z: number): number
	if type(track) ~= "table" then
		return 0
	end
	local laneHalfX = track.laneHalfX
	local straightZ = track.straightZ
	local perimeter = track.perimeter
	if
		not isFinite(laneHalfX)
		or not isFinite(straightZ)
		or not isFinite(perimeter)
		or laneHalfX <= 0
		or perimeter <= 0
	then
		return 0
	end
	local px = if isFinite(x) then x else 0
	local pz = if isFinite(z) then z else 0
	local bestS = 0
	local bestDist = math.huge
	local topLen = 2 * straightZ
	local arcLen = math.pi * laneHalfX

	local topZ = math.clamp(pz, -straightZ, straightZ)
	bestS, bestDist = considerCandidate(bestS, bestDist, topZ + straightZ, laneHalfX, topZ, px, pz, perimeter)

	local rightDx = px
	local rightDz = pz - straightZ
	local rightAng = math.atan2(rightDz, rightDx)
	local rightPx: number
	local rightPz: number
	local rightS: number
	if rightAng >= 0 and rightAng <= math.pi then
		rightPx = laneHalfX * math.cos(rightAng)
		rightPz = straightZ + laneHalfX * math.sin(rightAng)
		rightS = topLen + rightAng * laneHalfX
	else
		local startX, startZ = laneHalfX, straightZ
		local endX, endZ = -laneHalfX, straightZ
		if distSq(px, pz, startX, startZ) <= distSq(px, pz, endX, endZ) then
			rightPx, rightPz, rightS = startX, startZ, topLen
		else
			rightPx, rightPz, rightS = endX, endZ, topLen + arcLen
		end
	end
	bestS, bestDist = considerCandidate(bestS, bestDist, rightS, rightPx, rightPz, px, pz, perimeter)

	local bottomZ = math.clamp(pz, -straightZ, straightZ)
	local bottomS = topLen + arcLen + (straightZ - bottomZ)
	bestS, bestDist = considerCandidate(bestS, bestDist, bottomS, -laneHalfX, bottomZ, px, pz, perimeter)

	local leftAng = math.atan2(-(pz + straightZ), -px)
	local leftPx: number
	local leftPz: number
	local leftS: number
	if leftAng >= 0 and leftAng <= math.pi then
		leftPx = -laneHalfX * math.cos(leftAng)
		leftPz = -straightZ - laneHalfX * math.sin(leftAng)
		leftS = topLen + arcLen + topLen + leftAng * laneHalfX
	else
		local startX, startZ = -laneHalfX, -straightZ
		local endX, endZ = laneHalfX, -straightZ
		if distSq(px, pz, startX, startZ) <= distSq(px, pz, endX, endZ) then
			leftPx, leftPz, leftS = startX, startZ, topLen + arcLen + topLen
		else
			leftPx, leftPz, leftS = endX, endZ, perimeter
		end
	end
	bestS, bestDist = considerCandidate(bestS, bestDist, leftS, leftPx, leftPz, px, pz, perimeter)

	return wrapDistance(track, bestS)
end

function Rules.nextClockwiseTarget(track: PatrolTrack, x: number, z: number, lookAhead: number?): (number, number)
	local s = Rules.nearestTrackDistance(track, x, z)
	local step = if isFinite(lookAhead) and (lookAhead :: number) > 0
		then lookAhead :: number
		else Rules.PATROL_LOOKAHEAD
	return Rules.samplePatrolTrack(track, s + step)
end

function Rules.spawnPointOnTrack(track: PatrolTrack, index: number, totalCount: number): (number, number, number)
	local n = math.max(1, math.floor(if isFinite(totalCount) and totalCount >= 1 then totalCount else 1))
	local idx = math.clamp(math.floor(if isFinite(index) then index else 1), 1, n)
	local s = ((idx - 1) / n) * (if type(track) == "table" and isFinite(track.perimeter) then track.perimeter else 0)
	local x, z = Rules.samplePatrolTrack(track, s)
	local nx, nz = Rules.samplePatrolTrack(track, s + 2.0)
	local dx, dz = nx - x, nz - z
	local yaw = if dx * dx + dz * dz > 1e-8 then math.atan2(-dx, -dz) else 0
	return x, z, yaw
end

local function resolveStationRow(station: WorkoutStation): "Top" | "Center" | "Bottom"
	if type(station) == "table" then
		if station.row == "Top" or station.row == "Bottom" or station.row == "Center" then
			return station.row
		end
		if station.kind == "Squat" then
			return "Center"
		end
		if isFinite(station.x) and station.x < 0 then
			return "Bottom"
		end
	end
	return "Top"
end

function Rules.stationEntryDistance(
	track: PatrolTrack,
	station: WorkoutStation,
	currentX: number?,
	currentZ: number?
): number
	if type(track) ~= "table" then
		return 0
	end
	local straightZ = if isFinite(track.straightZ) then track.straightZ else 0
	local laneHalfX = if isFinite(track.laneHalfX) then track.laneHalfX else 0
	local stationZ = if type(station) == "table" and isFinite(station.z) then station.z else 0
	local clampedZ = math.clamp(stationZ, -straightZ, straightZ)
	local topS = clampedZ + straightZ
	local bottomS = 2 * straightZ + math.pi * laneHalfX + (straightZ - clampedZ)
	local row = resolveStationRow(station)
	if row == "Top" then
		return wrapDistance(track, topS)
	end
	if row == "Bottom" then
		return wrapDistance(track, bottomS)
	end
	if isFinite(currentX) and isFinite(currentZ) then
		local curS = Rules.nearestTrackDistance(track, currentX :: number, currentZ :: number)
		local fwdTop = wrapDistance(track, topS - curS)
		local fwdBottom = wrapDistance(track, bottomS - curS)
		return if fwdTop <= fwdBottom then wrapDistance(track, topS) else wrapDistance(track, bottomS)
	end
	return wrapDistance(track, topS)
end

local function isOnBranchSegment(
	px: number,
	pz: number,
	ex: number,
	ez: number,
	sx: number,
	sz: number,
	corridorHalfWidth: number
): boolean
	local vx = sx - ex
	local vz = sz - ez
	local lenSq = vx * vx + vz * vz
	if lenSq <= 1e-6 then
		return distSq(px, pz, sx, sz) <= corridorHalfWidth * corridorHalfWidth
	end
	local t = ((px - ex) * vx + (pz - ez) * vz) / lenSq
	if t < -0.05 or t > 1.15 then
		return false
	end
	local projX = ex + vx * math.clamp(t, 0, 1)
	local projZ = ez + vz * math.clamp(t, 0, 1)
	return distSq(px, pz, projX, projZ) <= corridorHalfWidth * corridorHalfWidth
end

function Rules.approachStep(
	track: PatrolTrack,
	station: WorkoutStation,
	x: number,
	z: number,
	lookAhead: number?
): (number, number, number, boolean)
	local px = if isFinite(x) then x else 0
	local pz = if isFinite(z) then z else 0
	local stationX = if type(station) == "table" and isFinite(station.x) then station.x else 0
	local stationZ = if type(station) == "table" and isFinite(station.z) then station.z else 0
	local directDist = math.sqrt((stationX - px) ^ 2 + (stationZ - pz) ^ 2)
	local curS = Rules.nearestTrackDistance(track, px, pz)
	local entryS = Rules.stationEntryDistance(track, station, px, pz)
	local arcRemaining = wrapDistance(track, entryS - curS)
	local ex, ez = Rules.samplePatrolTrack(track, entryS)
	local distToEntry = math.sqrt((ex - px) ^ 2 + (ez - pz) ^ 2)
	local offRampDist = math.sqrt((stationX - ex) ^ 2 + (stationZ - ez) ^ 2)
	if
		distToEntry <= Rules.ENTRY_SWITCH_DIST
		or (arcRemaining <= Rules.ENTRY_SWITCH_DIST and distToEntry <= Rules.ENTRY_SWITCH_DIST + 2.0)
		or isOnBranchSegment(px, pz, ex, ez, stationX, stationZ, 2.5)
	then
		return stationX, stationZ, directDist, true
	end
	local stepLimit = if isFinite(lookAhead) and (lookAhead :: number) > 0
		then lookAhead :: number
		else Rules.PATROL_LOOKAHEAD
	local step = math.min(arcRemaining, stepLimit)
	local tx, tz = Rules.samplePatrolTrack(track, curS + step)
	return tx, tz, arcRemaining + offRampDist, false
end

-- Pure rest-pose-anchored squat kinematics in character-local space (+X right, +Y up, +Z back).
-- Uses cached rest thigh/shin vectors so feet never sink underground from frame-over-frame drift.
function Rules.squatPose(u: number, aL: Vec3, bL: Vec3, aR: Vec3?, bR: Vec3?): SquatPose
	local safeU = if isFinite(u) then math.clamp(u, 0, 1) else 0
	local bend = math.sin(math.pi * safeU) ^ 2
	local thigh = MAX_THIGH_RAD * bend
	local shin = MAX_SHIN_RAD * bend

	local shiftLY, shiftLZ = legShift(aL, bL, thigh, shin)
	local shiftY = shiftLY
	local shiftZ = shiftLZ
	if aR ~= nil and bR ~= nil then
		local shiftRY, shiftRZ = legShift(aR, bR, thigh, shin)
		-- Choose the less-negative Y drop so neither foot dips below its grounded rest height.
		shiftY = math.max(shiftLY, shiftRY)
		shiftZ = (shiftLZ + shiftRZ) * 0.5
	end
	if not isFinite(shiftY) or shiftY > 0 then
		shiftY = 0
	end
	if not isFinite(shiftZ) then
		shiftZ = 0
	end

	return {
		bend = bend,
		thighAngle = thigh,
		shinAngle = shin,
		spineAngle = MAX_SPINE_RAD * bend,
		armAngle = ARM_BASE_RAD + ARM_BEND_RAD * bend,
		foreArmAngle = FOREARM_RAD,
		hipX = 0,
		hipY = shiftY,
		hipZ = shiftZ,
	}
end

function Rules.limitStep(fromX: number, fromZ: number, toX: number, toZ: number, maxDist: number): (number, number)
	local sx = if isFinite(fromX) then fromX else 0
	local sz = if isFinite(fromZ) then fromZ else 0
	local tx = if isFinite(toX) then toX else sx
	local tz = if isFinite(toZ) then toZ else sz
	local budget = if isFinite(maxDist) and maxDist > 0 then maxDist else 0
	local dx, dz = tx - sx, tz - sz
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= budget or dist <= 1e-8 then
		return tx, tz
	end
	local scale = budget / dist
	return sx + dx * scale, sz + dz * scale
end

function Rules.isVisuallyMoving(agentState: string?, movedDist: number?, dt: number?): boolean
	if isFinite(movedDist) and isFinite(dt) and (dt :: number) > 0 and (movedDist :: number) >= 0 then
		return ((movedDist :: number) / (dt :: number)) >= Rules.SLIDE_WALK_MIN_SPEED
	end
	-- Callers that only know the locomotion state still treat Walk as moving.
	return agentState == "Walk"
end

return Rules
