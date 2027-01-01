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

export type PullUpStage = "Approach" | "Enter" | "HangPause" | "Loop" | "Exit" | "Done"

export type PullUpPose = {
	pull: number,
	armRaiseAngle: number,
	foreArmBendAngle: number,
	kneeBendAngle: number,
	spineArchAngle: number,
	liftStuds: number,
}

export type StationKind =
	"Dumbbell"
	| "Barbell"
	| "Squat"
	| "Kettlebell"
	| "PullUp"
	| "PushUp"
	| "Burpee"
	| "AirSquat"
	| "AirSquatBentArms"
	| "OverheadSquat"
	| "BackSquat"
	| "KettlebellSwing"

export type ExerciseId =
	"DumbbellCurl"
	| "Squat"
	| "BicepCurl"
	| "AirSquat"
	| "AirSquatBentArms"
	| "PushUp"
	| "Burpee"
	| "OverheadSquat"
	| "BackSquat"
	| "KettlebellSwing"

export type WorkoutPropType = "None" | "DualDumbbell" | "Barbell" | "Kettlebell" | "PullUpBar"

export type WorkoutStation = {
	id: number,
	kind: StationKind,
	row: "Top" | "Center" | "Bottom" | "Back",
	x: number,
	z: number,
	yaw: number,
	radius: number,
	anchorName: string?,
	propType: WorkoutPropType?,
	unlockFloor: number?,
	unlockPenLevel: number?,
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
Rules.MAX_STATIONS = 20
Rules.MAX_ALL_STATIONS = 20
Rules.EXERCISE_STATION_START = 21
Rules.PULL_UP_BAR_HEIGHT_STUDS = 19.5
Rules.PULL_UP_BAR_WIDTH_STUDS = 18.0
Rules.PULL_UP_STROKE_STUDS = 2.6
Rules.PULL_UP_MIN_LOOP_SEC = 90
Rules.PULL_UP_MAX_LOOP_SEC = 150
Rules.PULL_UP_ENTER_SEC = 1.6
Rules.PULL_UP_HANG_PAUSE_SEC = 1.2
Rules.PULL_UP_EXIT_SEC = 1.5
Rules.PULL_UP_CLIP_ENTER = "Boss_Gym_PullUp_Enter"
Rules.PULL_UP_CLIP_LOOP = "Boss_Gym_PullUp_Loop"
Rules.PULL_UP_CLIP_EXIT = "Boss_Gym_PullUp_Exit"
Rules.BARBELL_REAR_UNLOCK_PEN_LEVEL = 15
Rules.PULL_UP_UNLOCK_PEN_LEVEL = 10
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
type StationLayoutSpec = {
	id: number,
	kind: StationKind,
	propType: WorkoutPropType,
	zFrac: number,
	unlockPenLevel: number?,
}

local TOP_STATION_SPECS: { StationLayoutSpec } = {
	{ id = 1, kind = "Dumbbell", propType = "DualDumbbell", zFrac = -0.38 },
	{ id = 3, kind = "Dumbbell", propType = "DualDumbbell", zFrac = -0.24 },
	{ id = 5, kind = "Barbell", propType = "Barbell", zFrac = -0.10 },
	{ id = 7, kind = "Dumbbell", propType = "DualDumbbell", zFrac = 0.04 },
	{ id = 9, kind = "Barbell", propType = "Barbell", zFrac = 0.18 },
	{ id = 11, kind = "Dumbbell", propType = "DualDumbbell", zFrac = 0.32 },
}
local BOTTOM_STATION_SPECS: { StationLayoutSpec } = {
	{ id = 13, kind = "Barbell", propType = "Barbell", zFrac = -0.04 },
	{ id = 15, kind = "Dumbbell", propType = "DualDumbbell", zFrac = 0.10 },
	{ id = 17, kind = "Dumbbell", propType = "DualDumbbell", zFrac = 0.24 },
	{
		id = 19,
		kind = "Barbell",
		propType = "Barbell",
		zFrac = 0.38,
		unlockPenLevel = Rules.BARBELL_REAR_UNLOCK_PEN_LEVEL,
	},
}
local CENTER_STATION_SPECS: { StationLayoutSpec } = {
	{ id = 2, kind = "Squat", propType = "None", zFrac = -0.28 },
	{ id = 4, kind = "Squat", propType = "None", zFrac = -0.21 },
	{ id = 6, kind = "Squat", propType = "None", zFrac = -0.14 },
	{ id = 8, kind = "Squat", propType = "None", zFrac = -0.07 },
	{ id = 10, kind = "Kettlebell", propType = "Kettlebell", zFrac = 0.21 },
	{ id = 12, kind = "Squat", propType = "None", zFrac = 0.00 },
	{ id = 14, kind = "Squat", propType = "None", zFrac = 0.07 },
	{ id = 16, kind = "Kettlebell", propType = "Kettlebell", zFrac = 0.14 },
	{ id = 18, kind = "Squat", propType = "None", zFrac = 0.28 },
}
local BACK_STATION_SPECS: { StationLayoutSpec } = {
	{
		id = 20,
		kind = "PullUp",
		propType = "PullUpBar",
		zFrac = 0.445,
		unlockPenLevel = Rules.PULL_UP_UNLOCK_PEN_LEVEL,
	},
}
local STATION_KIND_BY_ID: { [number]: StationKind } = {}
local STATION_UNLOCK_PEN_LEVEL: { [number]: number } = {}
for _, list in { TOP_STATION_SPECS, BOTTOM_STATION_SPECS, CENTER_STATION_SPECS, BACK_STATION_SPECS } do
	for _, spec in list do
		STATION_KIND_BY_ID[spec.id] = spec.kind
		if spec.unlockPenLevel ~= nil then
			STATION_UNLOCK_PEN_LEVEL[spec.id] = spec.unlockPenLevel
		end
	end
end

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
	row: "Top" | "Center" | "Bottom" | "Back",
	x: number,
	z: number,
	yaw: number,
	propType: WorkoutPropType,
	unlockPenLevel: number?
): WorkoutStation
	return {
		id = id,
		kind = kind,
		row = row,
		x = x,
		z = z,
		yaw = yaw,
		radius = Rules.STATION_RADIUS,
		propType = propType,
		unlockPenLevel = unlockPenLevel,
	}
end

function Rules.buildStations(side: number, depth: number): { WorkoutStation }
	local safeSide = sanitizeDim(side, DEFAULT_SIDE)
	local safeDepth = sanitizeDim(depth, DEFAULT_DEPTH)
	local stations: { WorkoutStation } = table.create(Rules.MAX_STATIONS)
	local topX = safeSide * 0.31
	local bottomX = -safeSide * 0.31
	for _, spec in TOP_STATION_SPECS do
		stations[spec.id] = makeStation(
			spec.id,
			spec.kind,
			"Top",
			topX,
			safeDepth * spec.zFrac,
			math.pi / 2,
			spec.propType,
			spec.unlockPenLevel
		)
	end
	for _, spec in BOTTOM_STATION_SPECS do
		stations[spec.id] = makeStation(
			spec.id,
			spec.kind,
			"Bottom",
			bottomX,
			safeDepth * spec.zFrac,
			-math.pi / 2,
			spec.propType,
			spec.unlockPenLevel
		)
	end
	for _, spec in CENTER_STATION_SPECS do
		stations[spec.id] =
			makeStation(spec.id, spec.kind, "Center", 0, safeDepth * spec.zFrac, 0, spec.propType, spec.unlockPenLevel)
	end
	for _, spec in BACK_STATION_SPECS do
		stations[spec.id] = makeStation(
			spec.id,
			spec.kind,
			"Back",
			0,
			safeDepth * spec.zFrac,
			math.pi,
			spec.propType,
			spec.unlockPenLevel
		)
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
	OverheadSquat = 1,
	AirSquat = 3,
	BicepCurl = 5,
	KettlebellSwing = 7,
	AirSquatBentArms = 9,
	PushUp = 11,
	BackSquat = 13,
	Burpee = 15,
}

local STATION_UNLOCK_FLOOR: { [StationKind]: number } = {
	Dumbbell = 0,
	Squat = 0,
	Barbell = 1,
	Kettlebell = 7,
	PullUp = 0,
	AirSquat = 3,
	AirSquatBentArms = 9,
	OverheadSquat = 1,
	BackSquat = 13,
	KettlebellSwing = 7,
}

local STATION_SITUATION: { [StationKind]: string } = {
	Dumbbell = "PenDumbbell",
	Barbell = "PenOverheadSquat",
	Squat = "PenSquat",
	Kettlebell = "PenKettlebellSwing",
	PullUp = "PenPullUp",
	AirSquat = "PenAirSquat",
	AirSquatBentArms = "PenAirSquatBentArms",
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

local function sanitizePenLevel(penLevel: number?): number?
	if type(penLevel) ~= "number" or not isFinite(penLevel) or penLevel < 1 then
		return nil
	end
	return math.floor(penLevel)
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

local function pickFromPool(pool: { string }, roll: number): string
	if #pool == 0 then
		return ""
	end
	local safeRoll = sanitizeRoll(roll)
	local idx = 1 + math.clamp(math.floor(safeRoll * #pool), 0, #pool - 1)
	return pool[idx]
end

function Rules.pickClipForStation(
	kind: StationKind,
	highestClearedFloor: number?,
	roll: number
): (string, WorkoutPropType)
	local floor = sanitizeFloor(highestClearedFloor)
	if kind == "Dumbbell" then
		local pool = { "Boss_Gym_Idle_DumbbellCurl" }
		if floor >= EXERCISE_UNLOCK_FLOOR.BicepCurl then
			table.insert(pool, "Boss_Gym_Exercise_BicepCurl")
		end
		return pickFromPool(pool, roll), "DualDumbbell"
	elseif kind == "Barbell" then
		local pool: { string } = {}
		if floor >= EXERCISE_UNLOCK_FLOOR.OverheadSquat then
			table.insert(pool, "Boss_Gym_Exercise_OverheadSquat")
		end
		if floor >= EXERCISE_UNLOCK_FLOOR.BackSquat then
			table.insert(pool, "Boss_Gym_Exercise_BackSquat")
		end
		if #pool == 0 then
			return "", "None"
		end
		return pickFromPool(pool, roll), "Barbell"
	elseif kind == "Squat" then
		local pool = { "Boss_Gym_Idle_Squat" }
		if floor >= EXERCISE_UNLOCK_FLOOR.AirSquat then
			table.insert(pool, "Boss_Gym_Exercise_AirSquat")
		end
		if floor >= EXERCISE_UNLOCK_FLOOR.AirSquatBentArms then
			table.insert(pool, "Boss_Gym_Exercise_AirSquatBentArms")
		end
		return pickFromPool(pool, roll), "None"
	elseif kind == "Kettlebell" or kind == "KettlebellSwing" then
		if floor >= EXERCISE_UNLOCK_FLOOR.KettlebellSwing then
			return "Boss_Gym_Exercise_KettlebellSwing", "Kettlebell"
		end
		return Rules.pickClipForStation("Squat", floor, roll)
	elseif kind == "PullUp" then
		return Rules.PULL_UP_CLIP_LOOP, "PullUpBar"
	elseif kind == "AirSquat" then
		return "Boss_Gym_Exercise_AirSquat", "None"
	elseif kind == "AirSquatBentArms" then
		return "Boss_Gym_Exercise_AirSquatBentArms", "None"
	elseif kind == "OverheadSquat" then
		return "Boss_Gym_Exercise_OverheadSquat", "Barbell"
	elseif kind == "BackSquat" then
		return "Boss_Gym_Exercise_BackSquat", "Barbell"
	end
	return "", "None"
end

function Rules.buildGymExerciseStations(_side: number, _depth: number): { WorkoutStation }
	return {}
end

function Rules.buildAllStations(side: number, depth: number): { WorkoutStation }
	return Rules.buildStations(side, depth)
end

function Rules.stationKind(stationId: number?): StationKind?
	if type(stationId) ~= "number" or not isFinite(stationId) then
		return nil
	end
	if stationId ~= math.floor(stationId) or stationId < 1 or stationId > Rules.MAX_STATIONS then
		return nil
	end
	return STATION_KIND_BY_ID[stationId]
end

function Rules.stationUnlockPenLevel(stationId: number?): number?
	if type(stationId) ~= "number" or not isFinite(stationId) then
		return nil
	end
	if stationId ~= math.floor(stationId) or stationId < 1 or stationId > Rules.MAX_STATIONS then
		return nil
	end
	return STATION_UNLOCK_PEN_LEVEL[stationId]
end

local function isStationFacilityUnlocked(stationId: number, maxPenSlots: number?, penLevel: number?): boolean
	local reqPenLevel = STATION_UNLOCK_PEN_LEVEL[stationId]
	local level = sanitizePenLevel(penLevel)
	if reqPenLevel ~= nil then
		if level ~= nil then
			return level >= reqPenLevel
		end
		return stationId <= Rules.unlockedStationCount(maxPenSlots)
	end
	return stationId <= Rules.unlockedStationCount(maxPenSlots)
end

function Rules.isEquipmentVisibleForStation(
	stationId: number?,
	maxPenSlots: number?,
	highestClearedFloor: number?,
	penLevel: number?
): (boolean, WorkoutPropType)
	local kind = Rules.stationKind(stationId)
	if kind == nil then
		return false, "None"
	end
	local id = stationId :: number
	if not isStationFacilityUnlocked(id, maxPenSlots, penLevel) then
		return false, "None"
	end
	local floor = sanitizeFloor(highestClearedFloor)
	local reqPenLevel = STATION_UNLOCK_PEN_LEVEL[id]
	local level = sanitizePenLevel(penLevel)
	if kind == "Dumbbell" then
		return true, "DualDumbbell"
	elseif kind == "Barbell" then
		if
			floor >= EXERCISE_UNLOCK_FLOOR.OverheadSquat
			or (reqPenLevel ~= nil and level ~= nil and level >= reqPenLevel)
		then
			return true, "Barbell"
		end
		return false, "None"
	elseif kind == "Kettlebell" then
		if floor >= EXERCISE_UNLOCK_FLOOR.KettlebellSwing then
			return true, "Kettlebell"
		end
		return false, "None"
	elseif kind == "PullUp" then
		return true, "PullUpBar"
	end
	return false, "None"
end

function Rules.isStationSelectable(
	stationId: number?,
	maxPenSlots: number?,
	highestClearedFloor: number?,
	penLevel: number?
): boolean
	local kind = Rules.stationKind(stationId)
	if kind == nil then
		return false
	end
	local id = stationId :: number
	if not isStationFacilityUnlocked(id, maxPenSlots, penLevel) then
		return false
	end
	if kind == "Barbell" then
		local reqPenLevel = STATION_UNLOCK_PEN_LEVEL[id]
		local level = sanitizePenLevel(penLevel)
		if reqPenLevel ~= nil and level ~= nil and level >= reqPenLevel then
			return true
		end
		return sanitizeFloor(highestClearedFloor) >= EXERCISE_UNLOCK_FLOOR.OverheadSquat
	end
	return kind == "Dumbbell" or kind == "Squat" or kind == "Kettlebell" or kind == "PullUp"
end

function Rules.rollDurationSec(roll: number): number
	local safeRoll = sanitizeRoll(roll)
	return Rules.WORKOUT_MIN_SEC + math.clamp(math.floor(safeRoll * 31), 0, 30)
end

function Rules.rollPullUpLoopSec(roll: number): number
	local safeRoll = sanitizeRoll(roll)
	local span = Rules.PULL_UP_MAX_LOOP_SEC - Rules.PULL_UP_MIN_LOOP_SEC
	return Rules.PULL_UP_MIN_LOOP_SEC + math.clamp(math.floor(safeRoll * (span + 1)), 0, span)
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
	highestClearedFloor: number?,
	penLevel: number?
): WorkoutPlan?
	local unlocked = Rules.unlockedStationCount(maxPenSlots)
	local level = sanitizePenLevel(penLevel)
	if unlocked <= 0 and level == nil then
		return nil
	end
	local floor = sanitizeFloor(highestClearedFloor)
	local free: { number } = {}
	for id = 1, Rules.MAX_STATIONS do
		if not (occupied and occupied[id]) and Rules.isStationSelectable(id, maxPenSlots, floor, level) then
			table.insert(free, id)
		end
	end
	if #free == 0 then
		return nil
	end
	local safeRoll = sanitizeRoll(rollStation)
	local chosen = free[1 + math.clamp(math.floor(safeRoll * #free), 0, #free - 1)]
	local kind = Rules.stationKind(chosen) :: StationKind
	local situation = STATION_SITUATION[kind] or "PenDumbbell"
	if kind == "Kettlebell" and floor < EXERCISE_UNLOCK_FLOOR.KettlebellSwing then
		situation = "PenSquat"
	end
	local durationSec = if kind == "PullUp"
		then Rules.rollPullUpLoopSec(rollDuration)
		else Rules.rollDurationSec(rollDuration)
	return {
		point = chosen,
		kind = kind,
		situation = situation,
		durationSec = durationSec,
		restSec = Rules.rollRestSec(rollRest),
	}
end

function Rules.pullUpStage(
	now: number,
	arrivedAt: number,
	gymEnd: number,
	enterSec: number?,
	hangPauseSec: number?,
	exitSec: number?,
	cycleSec: number?
): (PullUpStage, number, number)
	if not isFinite(now) or not isFinite(arrivedAt) or not isFinite(gymEnd) or now >= gymEnd then
		return "Done", 0, 0
	end
	if now < arrivedAt then
		return "Approach", 0, 0
	end
	local safeEnter = if isFinite(enterSec) and (enterSec :: number) > 0
		then enterSec :: number
		else Rules.PULL_UP_ENTER_SEC
	local safeHang = if isFinite(hangPauseSec) and (hangPauseSec :: number) >= 0
		then hangPauseSec :: number
		else Rules.PULL_UP_HANG_PAUSE_SEC
	local safeExit = if isFinite(exitSec) and (exitSec :: number) > 0 then exitSec :: number else Rules.PULL_UP_EXIT_SEC
	local safeCycle = if isFinite(cycleSec) and (cycleSec :: number) > 0 then cycleSec :: number else 2.2

	local exitStart = math.max(arrivedAt, gymEnd - safeExit)
	if now >= exitStart then
		return "Exit", 0, math.clamp((now - exitStart) / safeExit, 0, 1)
	end
	local elapsed = now - arrivedAt
	if elapsed < safeEnter then
		return "Enter", 0, math.clamp(elapsed / safeEnter, 0, 1)
	end
	if elapsed < safeEnter + safeHang then
		local hangU = if safeHang > 0 then math.clamp((elapsed - safeEnter) / safeHang, 0, 1) else 1
		return "HangPause", 0, hangU
	end
	local loopElapsed = elapsed - safeEnter - safeHang
	local cycles = loopElapsed / safeCycle
	return "Loop", math.floor(cycles) + 1, cycles % 1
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

local function resolveStationRow(station: WorkoutStation): "Top" | "Center" | "Bottom" | "Back"
	if type(station) == "table" then
		if station.row == "Top" or station.row == "Bottom" or station.row == "Center" or station.row == "Back" then
			return station.row
		end
		if station.kind == "PullUp" then
			return "Back"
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
	if row == "Back" then
		-- Rear-arc apex on the yellow loop (x = 0, z = +trackHalfZ) branches straight into the Pull-Up Bar.
		return wrapDistance(track, 2 * straightZ + (math.pi * laneHalfX) * 0.5)
	end
	if row == "Top" then
		return wrapDistance(track, topS)
	end
	if row == "Bottom" then
		-- Rear-bottom red-box Barbell (z > straightZ) branches off the lower-rear curve of the yellow loop.
		if stationZ > straightZ + 1e-4 then
			return wrapDistance(track, 2 * straightZ + laneHalfX * (math.pi * 0.82))
		end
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

-- Pure procedural pull-up kinematics: hanging grip at u = 0/1, chin-over-bar peak at u = 0.5.
-- Keep contact through bent-elbow reps. During catch/release use reach, independent of clip speed.
function Rules.pullUpGripWeight(stage: PullUpStage, rise: number, armLength: number): number
	if stage == "Loop" or stage == "HangPause" then
		return 1
	end
	if (stage ~= "Enter" and stage ~= "Exit") or not isFinite(rise) or not isFinite(armLength) or armLength <= 0 then
		return 0
	end
	local t = math.clamp((rise / armLength - 0.55) / 0.26, 0, 1)
	return t * t * (3 - 2 * t)
end

function Rules.pullUpPose(u: number, maxStrokeStuds: number?): PullUpPose
	local safeU = if isFinite(u) then math.clamp(u, 0, 1) else 0
	local pull = math.sin(math.pi * safeU) ^ 2
	local stroke = if isFinite(maxStrokeStuds) and (maxStrokeStuds :: number) > 0
		then math.min(maxStrokeStuds :: number, Rules.PULL_UP_STROKE_STUDS * 1.5)
		else Rules.PULL_UP_STROKE_STUDS
	return {
		pull = pull,
		armRaiseAngle = -(math.rad(165) - math.rad(72) * pull),
		foreArmBendAngle = math.rad(14) + math.rad(96) * pull,
		kneeBendAngle = math.rad(28) + math.rad(22) * pull,
		spineArchAngle = math.rad(6) + math.rad(10) * pull,
		liftStuds = pull * stroke,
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
