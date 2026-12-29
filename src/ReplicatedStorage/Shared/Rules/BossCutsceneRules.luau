--!strict
-- Gymnimals boss intro / defeat cutscene timing.
-- 100% pure Luau: no Roblox globals. Elapsed time is an argument.

local BossCutsceneRules = {}

export type BossCutsceneKind = "Intro" | "Defeat"
export type GymWorkoutRoutine =
	"DumbbellCurl"
	| "BicepCurl"
	| "AirSquat"
	| "AirSquatBentArms"
	| "PushUp"
	| "Burpee"
	| "OverheadSquat"
	| "BackSquat"
	| "KettlebellSwing"
export type CameraFramingMode = "UpperBody" | "FullBody"
export type BossPropType = "None" | "DualDumbbell" | "Barbell" | "Kettlebell"

export type BossIntroExerciseSpec = {
	exerciseId: GymWorkoutRoutine,
	clipName: string,
	propType: BossPropType,
	framingMode: CameraFramingMode,
}

export type IntroBeat = "PushIn" | "HeroArc" | "FaceHold" | "Return"
export type DefeatBeat = "CutIn" | "FallBack" | "DizzyCloseUp" | "Return"

export type IntroShotSample = {
	beat: IntroBeat,
	progress: number,
	cameraDistance: number,
	cameraHeightOffset: number,
	arcAngleDeg: number,
	fov: number,
	returnBlend: number,
	letterboxAlpha: number,
	bannerAlpha: number,
	shouldTriggerRoar: boolean,
	shouldTriggerShake: boolean,
	finished: boolean,
}

export type DefeatShotSample = {
	beat: DefeatBeat,
	progress: number,
	cameraDistance: number,
	cameraHeightOffset: number,
	orbitAngleDeg: number,
	fov: number,
	returnBlend: number,
	letterboxAlpha: number,
	bannerAlpha: number,
	fallPitchDeg: number,
	bounceOffsetY: number,
	dizzyActive: boolean,
	shouldTriggerCrash: boolean,
	shouldTriggerDizzySfx: boolean,
	finished: boolean,
}

export type DizzyStarPoint = {
	x: number,
	y: number,
	z: number,
	spinDeg: number,
}

export type FaceFramingSpec = {
	lookOffsetY: number, -- vertical offset from face center (slightly below eyes so ears + shoulders + banner fit)
	baseDistance: number, -- studs in front of face during HeroArc
	holdDistance: number, -- closer studs during FaceHold
	eyeHeightOffset: number, -- camera eye Y offset relative to look target (near eye-level / gentle hero tilt)
}

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type HandSide = "Left" | "Right"

export type HandPalmFrame = {
	fingerDir: Vec3,
	acrossDir: Vec3,
	palmInward: Vec3,
	curlAxis: Vec3,
}

export type OverheadPalmTargets = {
	fingerDir: Vec3,
	palmInward: Vec3,
	curlAxis: Vec3,
}

export type KettlebellSwingFrame = {
	rightAxis: Vec3,
	upAxis: Vec3,
	backAxis: Vec3,
}

export type BarbellGripProfile = {
	knuckleRatio: number,
	liftMult: number,
	wristTiltDeg: number,
}

export type FistCurlSpec = {
	wristPitchRad: number,
	mcpRad: number,
	pipRad: number,
	dipRad: number,
	thumb1Rad: number,
	thumb2Rad: number,
	thumb3Rad: number,
}

local INTRO_DURATION_SEC = 3.2
local DEFEAT_DURATION_SEC = 2.6
local INTRO_FREEZE_SEC = 3.4
local DIZZY_VFX_LIFETIME_SEC = 4.2

BossCutsceneRules.INTRO_DURATION_SEC = INTRO_DURATION_SEC
BossCutsceneRules.DEFEAT_DURATION_SEC = DEFEAT_DURATION_SEC
BossCutsceneRules.INTRO_FREEZE_SEC = INTRO_FREEZE_SEC
BossCutsceneRules.DIZZY_VFX_LIFETIME_SEC = DIZZY_VFX_LIFETIME_SEC

local INTRO_PUSH_END = 0.45
local INTRO_HERO_END = 1.35
local INTRO_FACE_END = 2.55
local INTRO_BANNER_END = 0.70
local INTRO_ROAR_AT = 0.55
local INTRO_SHAKE_AT = 0.60
local INTRO_FACE_DIST_FROM = 11.5
local INTRO_FACE_DIST_TO = 10.0

local DEFEAT_CUT_END = 0.20
local DEFEAT_FALL_END = 0.98
local DEFEAT_DIZZY_END = 2.15
local DEFEAT_CRASH_AT = 0.85
local DEFEAT_BOUNCE_WINDOW = 0.13
local DEFEAT_BANNER_END = 1.15
local DEFEAT_DIZZY_SFX_AT = 1.00
local PITCH_WINDOW = 0.65

local function finite(value: number?): boolean
	return type(value) == "number" and value == value and value < math.huge and value > -math.huge
end

local function positiveDuration(value: number?, fallback: number): number
	if finite(value) and (value :: number) > 0 then
		return value :: number
	end
	return fallback
end

local function smoothstep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function cubicOut(t: number): number
	local x = math.clamp(t, 0, 1)
	local inv = 1 - x
	return 1 - inv * inv * inv
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function canonicalTime(elapsedSec: number, durationSec: number, canonicalDuration: number): (number, boolean)
	local elapsed = 0
	if type(elapsedSec) == "number" and elapsedSec == elapsedSec then
		if elapsedSec >= math.huge then
			elapsed = durationSec
		else
			elapsed = math.clamp(elapsedSec, 0, durationSec)
		end
	end
	local finished = elapsed >= durationSec
	local span = if durationSec > 0 then durationSec else canonicalDuration
	return (elapsed / span) * canonicalDuration, finished
end

function BossCutsceneRules.select(
	scenes: { any },
	clips: { any },
	situation: string,
	roll: number,
	previous: string?
): any
	local group = nil
	for _, s in scenes do
		if s.Situation == situation then
			group = s.AnimationGroup
			break
		end
	end
	if not group then
		return nil
	end
	local total = 0
	local fallback = nil
	local choices = {}
	for _, row in clips do
		local w = tonumber(row.Weight)
		if
			row.AnimationGroup == group
			and w
			and w > 0
			and w < math.huge
			and type(row.AnimClip) == "string"
			and row.AnimClip ~= ""
		then
			fallback = row
			if row.AnimClip ~= previous then
				total += w
				table.insert(choices, { limit = total, value = row })
			end
		end
	end
	for _, option in choices do
		if roll * total < option.limit then
			return option.value
		end
	end
	return fallback
end

local ODD_FLOOR_EXERCISES: { [number]: BossIntroExerciseSpec } = {
	[1] = {
		exerciseId = "OverheadSquat",
		clipName = "Boss_Gym_Exercise_OverheadSquat",
		propType = "Barbell",
		framingMode = "FullBody",
	},
	[3] = {
		exerciseId = "AirSquat",
		clipName = "Boss_Gym_Exercise_AirSquat",
		propType = "None",
		framingMode = "FullBody",
	},
	[5] = {
		exerciseId = "BicepCurl",
		clipName = "Boss_Gym_Exercise_BicepCurl",
		propType = "DualDumbbell",
		framingMode = "UpperBody",
	},
	[7] = {
		exerciseId = "KettlebellSwing",
		clipName = "Boss_Gym_Exercise_KettlebellSwing",
		propType = "Kettlebell",
		framingMode = "FullBody",
	},
	[9] = {
		exerciseId = "AirSquatBentArms",
		clipName = "Boss_Gym_Exercise_AirSquatBentArms",
		propType = "None",
		framingMode = "FullBody",
	},
	[11] = {
		exerciseId = "PushUp",
		clipName = "Boss_Gym_Exercise_PushUp",
		propType = "None",
		framingMode = "FullBody",
	},
	[13] = {
		exerciseId = "BackSquat",
		clipName = "Boss_Gym_Exercise_BackSquat",
		propType = "Barbell",
		framingMode = "FullBody",
	},
	[15] = {
		exerciseId = "Burpee",
		clipName = "Boss_Gym_Exercise_Burpee",
		propType = "None",
		framingMode = "FullBody",
	},
}

local TUTORIAL_EXERCISE: BossIntroExerciseSpec = {
	exerciseId = "DumbbellCurl",
	clipName = "Boss_Gym_Idle_DumbbellCurl",
	propType = "DualDumbbell",
	framingMode = "UpperBody",
}

function BossCutsceneRules.resolveBossIntroExercise(floorNumber: number?): BossIntroExerciseSpec
	if not finite(floorNumber) or (floorNumber :: number) <= 0 then
		return table.clone(TUTORIAL_EXERCISE)
	end
	local floor = math.clamp(math.floor(floorNumber :: number), 1, 15)
	local oddFloor = if floor % 2 == 1 then floor else floor - 1
	local spec = ODD_FLOOR_EXERCISES[oddFloor] or TUTORIAL_EXERCISE
	return table.clone(spec)
end

function BossCutsceneRules.resolveGymWorkoutRoutine(_floorNumber: number): GymWorkoutRoutine
	return "DumbbellCurl"
end
function BossCutsceneRules.resolveGymWorkoutClipName(routine: GymWorkoutRoutine): string
	for _, spec in ODD_FLOOR_EXERCISES do
		if spec.exerciseId == routine then
			return spec.clipName
		end
	end
	return "Boss_Gym_Idle_DumbbellCurl"
end

function BossCutsceneRules.resolveCutsceneClipName(kind: BossCutsceneKind): string
	if kind == "Defeat" then
		return "Boss_Gym_Defeat_FallBack"
	end
	return "Boss_Gym_Intro_Flex"
end

function BossCutsceneRules.shouldPlayIntroCutscene(
	wasInBossZone: boolean,
	isInBossZone: boolean,
	bossAlive: boolean,
	seenResetSeq: number?,
	currentResetSeq: number
): boolean
	if isInBossZone ~= true or bossAlive ~= true or wasInBossZone == true then
		return false
	end
	if not finite(currentResetSeq) then
		return false
	end
	return seenResetSeq ~= currentResetSeq
end

function BossCutsceneRules.shouldPlayDefeatCutscene(
	isInBossZone: boolean,
	wasBossAlive: boolean,
	isBossAlive: boolean
): boolean
	return isInBossZone == true and wasBossAlive == true and isBossAlive == false
end

function BossCutsceneRules.computeFaceCloseUpFraming(bossHeightStuds: number?): FaceFramingSpec
	local height = 10.0
	if finite(bossHeightStuds) and (bossHeightStuds :: number) > 0 then
		height = math.clamp(bossHeightStuds :: number, 4.0, 28.0)
	end
	return {
		lookOffsetY = -height * 0.05,
		baseDistance = math.clamp(height * 0.92, 8.5, 16.0),
		holdDistance = math.clamp(height * 0.80, 7.5, 14.0),
		eyeHeightOffset = math.clamp(-height * 0.025, -0.45, 0),
	}
end

function BossCutsceneRules.computeFraming(bossHeightStuds: number?, mode: CameraFramingMode?): FaceFramingSpec
	if mode ~= "FullBody" then
		return BossCutsceneRules.computeFaceCloseUpFraming(bossHeightStuds)
	end
	local height = 10.0
	if finite(bossHeightStuds) and (bossHeightStuds :: number) > 0 then
		height = math.clamp(bossHeightStuds :: number, 4.0, 28.0)
	end
	return {
		lookOffsetY = -height * 0.28,
		baseDistance = math.clamp(height * 1.65, 15.0, 30.0),
		holdDistance = math.clamp(height * 1.48, 13.5, 27.0),
		eyeHeightOffset = math.clamp(height * 0.04, 0.3, 1.0),
	}
end

function BossCutsceneRules.evaluateIntroShot(elapsedSec: number, durationSec: number?): IntroShotSample
	local duration = positiveDuration(durationSec, INTRO_DURATION_SEC)
	local t, finished = canonicalTime(elapsedSec, duration, INTRO_DURATION_SEC)
	local beat: IntroBeat = "Return"
	local progress = 1
	local distance = INTRO_FACE_DIST_TO
	local height = 0
	local arc = 10
	local fov = 42
	local letterbox = 1
	local banner = 1
	local blend = 0

	if t < INTRO_PUSH_END then
		beat = "PushIn"
		progress = if INTRO_PUSH_END > 0 then t / INTRO_PUSH_END else 1
		local eased = smoothstep(progress)
		distance = lerp(22.0, INTRO_FACE_DIST_FROM, eased)
		height = lerp(1.2, -0.25, eased)
		fov = lerp(70, 46, eased)
		arc = -12
		letterbox = eased
		banner = 0
	elseif t < INTRO_HERO_END then
		beat = "HeroArc"
		local span = INTRO_HERO_END - INTRO_PUSH_END
		progress = if span > 0 then (t - INTRO_PUSH_END) / span else 1
		distance = INTRO_FACE_DIST_FROM
		height = -0.25
		arc = lerp(-12, 6, smoothstep(progress))
		fov = 46
		letterbox = 1
		if t >= INTRO_BANNER_END then
			banner = 1
		else
			local bannerSpan = INTRO_BANNER_END - INTRO_PUSH_END
			banner = smoothstep(if bannerSpan > 0 then (t - INTRO_PUSH_END) / bannerSpan else 1)
		end
	elseif t < INTRO_FACE_END then
		beat = "FaceHold"
		local span = INTRO_FACE_END - INTRO_HERO_END
		progress = if span > 0 then (t - INTRO_HERO_END) / span else 1
		local eased = smoothstep(progress)
		distance = lerp(INTRO_FACE_DIST_FROM, INTRO_FACE_DIST_TO, eased)
		height = lerp(-0.25, 0, eased)
		arc = lerp(6, 10, eased)
		fov = lerp(46, 42, eased)
		letterbox = 1
		banner = 1
	else
		local span = INTRO_DURATION_SEC - INTRO_FACE_END
		progress = if span > 0 then math.clamp((t - INTRO_FACE_END) / span, 0, 1) else 1
		blend = cubicOut(progress)
		distance = INTRO_FACE_DIST_TO
		height = 0
		arc = 10
		fov = lerp(42, 70, blend)
		letterbox = 1 - blend
		banner = 1 - blend
	end

	return {
		beat = beat,
		progress = progress,
		cameraDistance = distance,
		cameraHeightOffset = height,
		arcAngleDeg = arc,
		fov = fov,
		returnBlend = blend,
		letterboxAlpha = letterbox,
		bannerAlpha = banner,
		shouldTriggerRoar = t >= INTRO_ROAR_AT,
		shouldTriggerShake = t >= INTRO_SHAKE_AT,
		finished = finished,
	}
end

function BossCutsceneRules.evaluateDefeatShot(elapsedSec: number, durationSec: number?): DefeatShotSample
	local duration = positiveDuration(durationSec, DEFEAT_DURATION_SEC)
	local t, finished = canonicalTime(elapsedSec, duration, DEFEAT_DURATION_SEC)
	local beat: DefeatBeat = "Return"
	local progress = 1
	local distance = 11
	local height = 4.6
	local orbit = 6
	local fov = 44
	local letterbox = 1
	local banner = 1
	local blend = 0
	local fallPitch = -88
	local bounce = 0

	if t < DEFEAT_CUT_END then
		beat = "CutIn"
		progress = if DEFEAT_CUT_END > 0 then t / DEFEAT_CUT_END else 1
		distance = 15
		height = 1.5
		orbit = 32
		fov = 54
		letterbox = smoothstep(progress)
		banner = 0
		fallPitch = 0
	elseif t < DEFEAT_FALL_END then
		beat = "FallBack"
		local span = DEFEAT_FALL_END - DEFEAT_CUT_END
		progress = if span > 0 then (t - DEFEAT_CUT_END) / span else 1
		local eased = smoothstep(progress)
		distance = 15
		height = lerp(1.5, 5.0, eased)
		orbit = lerp(32, 18, eased)
		fov = lerp(54, 48, eased)
		local pitchT = math.clamp((t - DEFEAT_CUT_END) / PITCH_WINDOW, 0, 1)
		fallPitch = -88 * pitchT * pitchT
		if t >= DEFEAT_CRASH_AT then
			bounce = math.sin(((t - DEFEAT_CRASH_AT) / DEFEAT_BOUNCE_WINDOW) * math.pi) * 0.9
		end
		banner = 0
	elseif t < DEFEAT_DIZZY_END then
		beat = "DizzyCloseUp"
		local span = DEFEAT_DIZZY_END - DEFEAT_FALL_END
		progress = if span > 0 then (t - DEFEAT_FALL_END) / span else 1
		local eased = smoothstep(progress)
		distance = lerp(15, 11, eased)
		height = 4.6
		orbit = lerp(18, 6, eased)
		fov = lerp(48, 44, eased)
		if t >= DEFEAT_BANNER_END then
			banner = 1
		else
			local bannerSpan = DEFEAT_BANNER_END - DEFEAT_FALL_END
			banner = smoothstep(if bannerSpan > 0 then (t - DEFEAT_FALL_END) / bannerSpan else 1)
		end
	else
		local span = DEFEAT_DURATION_SEC - DEFEAT_DIZZY_END
		progress = if span > 0 then math.clamp((t - DEFEAT_DIZZY_END) / span, 0, 1) else 1
		blend = cubicOut(progress)
		letterbox = 1 - blend
		banner = 1 - blend
		distance = 11
		height = 4.6
		orbit = 6
		fov = 44
	end

	return {
		beat = beat,
		progress = progress,
		cameraDistance = distance,
		cameraHeightOffset = height,
		orbitAngleDeg = orbit,
		fov = fov,
		returnBlend = blend,
		letterboxAlpha = letterbox,
		bannerAlpha = banner,
		fallPitchDeg = fallPitch,
		bounceOffsetY = bounce,
		dizzyActive = t >= DEFEAT_FALL_END,
		shouldTriggerCrash = t >= DEFEAT_CRASH_AT,
		shouldTriggerDizzySfx = t >= DEFEAT_DIZZY_SFX_AT,
		finished = finished,
	}
end

function BossCutsceneRules.computeDizzyStarOffset(
	elapsedSec: number,
	starIndex: number,
	totalStars: number,
	radiusStuds: number?
): DizzyStarPoint
	local elapsed = if finite(elapsedSec) then elapsedSec else 0
	local index = if finite(starIndex) then starIndex else 1
	local count = 1
	if finite(totalStars) then
		count = math.max(1, math.floor(totalStars))
	end
	local radius = 2.4
	if finite(radiusStuds) and (radiusStuds :: number) > 0 then
		radius = radiusStuds :: number
	end
	local angle = elapsed * math.rad(240) + (index - 1) * ((math.pi * 2) / count)
	local spin = (elapsed * 360 + index * 72) % 360
	if spin < 0 then
		spin += 360
	end
	return {
		x = math.cos(angle) * radius,
		y = math.sin(elapsed * 7 + index * 1.3) * 0.35,
		z = math.sin(angle) * radius,
		spinDeg = spin,
	}
end

function BossCutsceneRules.computeFloorClampLift(lowestWorldY: number, floorY: number, marginStuds: number?): number
	if not finite(lowestWorldY) or not finite(floorY) then
		return 0
	end
	local margin = 0
	if finite(marginStuds) and (marginStuds :: number) > 0 then
		margin = marginStuds :: number
	end
	local minAllowedY = floorY + margin
	if lowestWorldY < minAllowedY then
		return minAllowedY - lowestWorldY
	end
	return 0
end

function BossCutsceneRules.computePropGroundRestY(
	propPivotY: number,
	lowestWorldY: number,
	floorY: number,
	marginStuds: number?
): number
	if not finite(propPivotY) or not finite(lowestWorldY) or not finite(floorY) then
		return if finite(propPivotY) then propPivotY else 0
	end
	local margin = 0
	if finite(marginStuds) and (marginStuds :: number) > 0 then
		margin = marginStuds :: number
	end
	return propPivotY + (floorY + margin - lowestWorldY)
end

local function isFiniteVec3(v: Vec3?): boolean
	return type(v) == "table" and finite(v.x) and finite(v.y) and finite(v.z)
end

local function normalizeVec3(v: Vec3): Vec3?
	local lenSq = v.x * v.x + v.y * v.y + v.z * v.z
	if not finite(lenSq) or lenSq <= 1e-10 then
		return nil
	end
	local inv = 1 / math.sqrt(lenSq)
	return { x = v.x * inv, y = v.y * inv, z = v.z * inv }
end

local function crossVec3(a: Vec3, b: Vec3): Vec3
	return {
		x = a.y * b.z - a.z * b.y,
		y = a.z * b.x - a.x * b.z,
		z = a.x * b.y - a.y * b.x,
	}
end

local function dotVec3(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

-- Computes an orthonormal palm frame from rest-pose finger direction (wrist -> middle/ring MCP)
-- and hand width vector (pinky MCP -> index MCP). Right-hand / left-hand chirality guarantees
-- palmInward always points into the palm regardless of T-pose or A-pose orientation, and
-- curlAxis satisfies (curlAxis x fingerDir = palmInward) so positive axis-angle rotates
-- fingers inward into a closed fist.
function BossCutsceneRules.computeHandPalmFrame(side: HandSide, fingerDir: Vec3, acrossDir: Vec3): HandPalmFrame?
	if side ~= "Left" and side ~= "Right" then
		return nil
	end
	if not isFiniteVec3(fingerDir) or not isFiniteVec3(acrossDir) then
		return nil
	end
	local fUnit = normalizeVec3(fingerDir)
	local aUnit = normalizeVec3(acrossDir)
	if fUnit == nil or aUnit == nil then
		return nil
	end
	local palmRaw = if side == "Right" then crossVec3(aUnit, fUnit) else crossVec3(fUnit, aUnit)
	local palmInward = normalizeVec3(palmRaw)
	if palmInward == nil then
		return nil
	end
	local curlAxis = normalizeVec3(crossVec3(fUnit, palmInward))
	if curlAxis == nil then
		return nil
	end
	-- Re-orthogonalize acrossDir against fingerDir while preserving pinky -> index sense.
	local proj = dotVec3(aUnit, fUnit)
	local acrossOrtho = normalizeVec3({
		x = aUnit.x - fUnit.x * proj,
		y = aUnit.y - fUnit.y * proj,
		z = aUnit.z - fUnit.z * proj,
	}) or aUnit
	return {
		fingerDir = fUnit,
		acrossDir = acrossOrtho,
		palmInward = palmInward,
		curlAxis = curlAxis,
	}
end

function BossCutsceneRules.computeFistCurlAngles(propType: BossPropType?): FistCurlSpec
	if propType == "Barbell" then
		-- Open-palm overhead support: extend the wrist back so the palm faces upward and keep
		-- fingers nearly flat with a subtle natural relaxation.
		return {
			wristPitchRad = math.rad(-68),
			mcpRad = math.rad(6),
			pipRad = math.rad(10),
			dipRad = math.rad(8),
			thumb1Rad = math.rad(8),
			thumb2Rad = math.rad(10),
			thumb3Rad = math.rad(8),
		}
	elseif propType == "DualDumbbell" or propType == "Kettlebell" then
		return {
			wristPitchRad = 0,
			mcpRad = math.rad(76),
			pipRad = math.rad(90),
			dipRad = math.rad(64),
			thumb1Rad = math.rad(40),
			thumb2Rad = math.rad(50),
			thumb3Rad = math.rad(36),
		}
	end
	return {
		wristPitchRad = 0,
		mcpRad = 0,
		pipRad = 0,
		dipRad = 0,
		thumb1Rad = 0,
		thumb2Rad = 0,
		thumb3Rad = 0,
	}
end

local DEFAULT_BARBELL_GRIP_PROFILE: BarbellGripProfile = {
	knuckleRatio = 0.62,
	liftMult = 1.75,
	wristTiltDeg = 8,
}

-- Per-monster barbell open-palm overrides keyed by normalized PrefabName (e.g. "Stage4/Boss").
-- Keep defaults for standard rigs and only add entries for species whose hand proportions
-- or Mixamo finger bone placement deviate visibly.
local BARBELL_GRIP_OVERRIDES: { [string]: { knuckleRatio: number?, liftMult: number?, wristTiltDeg: number? } } = {
	-- Stage4/Boss (MireTusk War Boar): long palm/finger bone span & thick palm mesh -> shift
	-- bar forward onto the broad palm center, lift clear of fingers, and flatten wrist slightly.
	["Stage4/Boss"] = {
		knuckleRatio = 0.38,
		liftMult = 2.15,
		wristTiltDeg = 4,
	},
}

function BossCutsceneRules.normalizePrefabKey(rawName: string?): string
	if type(rawName) ~= "string" then
		return ""
	end
	local trimmed = string.match(rawName, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return ""
	end
	if string.find(trimmed, "/", 1, true) ~= nil then
		return trimmed
	end
	local stagePrefix = string.match(trimmed, "^(.+)_Boss$")
	if stagePrefix ~= nil and stagePrefix ~= "" then
		return stagePrefix .. "/Boss"
	end
	return trimmed
end

function BossCutsceneRules.resolveBarbellGripProfile(prefabName: string?): BarbellGripProfile
	local key = BossCutsceneRules.normalizePrefabKey(prefabName)
	local override = if key ~= "" then BARBELL_GRIP_OVERRIDES[key] else nil
	if override == nil then
		return {
			knuckleRatio = DEFAULT_BARBELL_GRIP_PROFILE.knuckleRatio,
			liftMult = DEFAULT_BARBELL_GRIP_PROFILE.liftMult,
			wristTiltDeg = DEFAULT_BARBELL_GRIP_PROFILE.wristTiltDeg,
		}
	end
	return {
		knuckleRatio = if finite(override.knuckleRatio)
			then math.clamp(override.knuckleRatio :: number, 0.1, 1.2)
			else DEFAULT_BARBELL_GRIP_PROFILE.knuckleRatio,
		liftMult = if finite(override.liftMult)
			then math.clamp(override.liftMult :: number, 0.2, 4.0)
			else DEFAULT_BARBELL_GRIP_PROFILE.liftMult,
		wristTiltDeg = if finite(override.wristTiltDeg)
			then math.clamp(override.wristTiltDeg :: number, -25, 45)
			else DEFAULT_BARBELL_GRIP_PROFILE.wristTiltDeg,
	}
end

-- Computes the wrist-relative bar seat directly on top of the extended open palm
-- (shifted toward the broad palm center and lifted above the palm mesh
-- so the barbell rests cleanly on top of both palms without clipping into the fingers).
function BossCutsceneRules.computeOpenPalmBarOffset(
	knuckleOffset: Vec3,
	palmInward: Vec3,
	segLen: number,
	profile: BarbellGripProfile?
): Vec3
	local ratio = if profile ~= nil and finite(profile.knuckleRatio)
		then math.clamp(profile.knuckleRatio, 0.1, 1.2)
		else DEFAULT_BARBELL_GRIP_PROFILE.knuckleRatio
	local liftMult = if profile ~= nil and finite(profile.liftMult)
		then math.clamp(profile.liftMult, 0.2, 4.0)
		else DEFAULT_BARBELL_GRIP_PROFILE.liftMult
	local base = if isFiniteVec3(knuckleOffset) then knuckleOffset else { x = 0, y = 0, z = 0 }
	local pUnit = if isFiniteVec3(palmInward) then normalizeVec3(palmInward) else nil
	local palmMid = { x = base.x * ratio, y = base.y * ratio, z = base.z * ratio }
	if pUnit == nil then
		return palmMid
	end
	local safeSeg = if finite(segLen) and segLen > 0 then math.clamp(segLen, 0.05, 10) else 0.25
	local surfaceLift = safeSeg * liftMult
	return {
		x = palmMid.x + pUnit.x * surfaceLift,
		y = palmMid.y + pUnit.y * surfaceLift,
		z = palmMid.z + pUnit.z * surfaceLift,
	}
end

-- Computes symmetric world-space hand orientation targets for overhead barbell support
-- from the horizontal left-to-right barbell axis (Y = 0). Both Left and Right hands share
-- the same right-handed (fingerDir, palmInward, curlAxis) basis so either wrist is solved
-- symmetrically regardless of asymmetric wrist keyframes in the source R15 clip.
function BossCutsceneRules.computeOverheadPalmTargets(barAxis: Vec3, backTiltDeg: number?): OverheadPalmTargets?
	if not isFiniteVec3(barAxis) then
		return nil
	end
	local axis = normalizeVec3({ x = barAxis.x, y = 0, z = barAxis.z })
	if axis == nil then
		return nil
	end
	-- Right-handed horizontal back direction: barAxis (Left -> Right) x WorldUp (+Y) = Back.
	local worldUp: Vec3 = { x = 0, y = 1, z = 0 }
	local charBack = normalizeVec3(crossVec3(axis, worldUp))
	if charBack == nil then
		return nil
	end
	local tiltDeg = if finite(backTiltDeg) then math.clamp(backTiltDeg :: number, -25, 45) else 8
	local tiltRad = math.rad(tiltDeg)
	local c = math.cos(tiltRad)
	local s = math.sin(tiltRad)
	local targetFinger = normalizeVec3({
		x = charBack.x * c + worldUp.x * s,
		y = charBack.y * c + worldUp.y * s,
		z = charBack.z * c + worldUp.z * s,
	})
	local targetPalm = normalizeVec3({
		x = worldUp.x * c - charBack.x * s,
		y = worldUp.y * c - charBack.y * s,
		z = worldUp.z * c - charBack.z * s,
	})
	if targetFinger == nil or targetPalm == nil then
		return nil
	end
	local targetCurl = normalizeVec3(crossVec3(targetFinger, targetPalm))
	if targetCurl == nil then
		return nil
	end
	return {
		fingerDir = targetFinger,
		palmInward = targetPalm,
		curlAxis = targetCurl,
	}
end

-- Computes the wrist-relative center of the closed-fist bar cradle so a barbell or dumbbell
-- handle passes squarely inside the curled fingers and palm.
function BossCutsceneRules.computeFistGripOffset(
	knuckleOffset: Vec3,
	fingerDir: Vec3,
	palmInward: Vec3,
	segLen: number
): Vec3
	local base = if isFiniteVec3(knuckleOffset) then knuckleOffset else { x = 0, y = 0, z = 0 }
	local fUnit = if isFiniteVec3(fingerDir) then normalizeVec3(fingerDir) else nil
	local pUnit = if isFiniteVec3(palmInward) then normalizeVec3(palmInward) else nil
	if fUnit == nil or pUnit == nil then
		return { x = base.x, y = base.y, z = base.z }
	end
	local safeSeg = if finite(segLen) and segLen > 0 then math.clamp(segLen, 0.05, 10) else 0.25
	local forwardShift = safeSeg * 0.32
	local inwardShift = safeSeg * 0.50
	return {
		x = base.x + fUnit.x * forwardShift + pUnit.x * inwardShift,
		y = base.y + fUnit.y * forwardShift + pUnit.y * inwardShift,
		z = base.z + fUnit.z * forwardShift + pUnit.z * inwardShift,
	}
end

local BARBELL_WORKOUT_SCALE_MULT = 1.0
local BARBELL_HAND_SPAN_MARGIN = 1.24
local BARBELL_MIN_SCALE = 0.75
local BARBELL_MAX_SCALE = 2.8
local BARBELL_PEN_MAX_LENGTH_STUDS = 15.8

BossCutsceneRules.BARBELL_PEN_MAX_LENGTH_STUDS = BARBELL_PEN_MAX_LENGTH_STUDS

function BossCutsceneRules.computeWorkoutBarbellBaseScale(bossScale: number?): number
	local safeBoss = if finite(bossScale) and (bossScale :: number) > 0 then bossScale :: number else 1
	return math.clamp(safeBoss * BARBELL_WORKOUT_SCALE_MULT, BARBELL_MIN_SCALE, 2.2)
end

-- Projects the left-to-right hand span onto the horizontal XZ plane so the barbell stays
-- cleanly level with the ground instead of tilting asymmetrically during overhead squats.
function BossCutsceneRules.computeLevelBarbellAxis(leftPos: Vec3, rightPos: Vec3, fallbackAxis: Vec3?): Vec3
	if isFiniteVec3(leftPos) and isFiniteVec3(rightPos) then
		local dx = rightPos.x - leftPos.x
		local dz = rightPos.z - leftPos.z
		local horiz = normalizeVec3({ x = dx, y = 0, z = dz })
		if horiz ~= nil then
			return horiz
		end
	end
	if isFiniteVec3(fallbackAxis) then
		local fb = fallbackAxis :: Vec3
		local horizFb = normalizeVec3({ x = fb.x, y = 0, z = fb.z })
		if horizFb ~= nil then
			return horizFb
		end
	end
	return { x = 1, y = 0, z = 0 }
end

-- Computes a compact monotonic uniform scale for a barbell so both hands grip inside the
-- inner bar span without oversizing or invading neighboring pen workout stations.
function BossCutsceneRules.computeBarbellFitScale(
	currentScale: number,
	currentInnerSpan: number,
	handSpan: number,
	minScale: number?,
	maxScale: number?,
	currentTotalLength: number?,
	maxTotalLength: number?
): number
	local safeCur = if finite(currentScale) and currentScale > 0 then currentScale else 1
	local safeMin = if finite(minScale) and (minScale :: number) > 0 then minScale :: number else safeCur
	local safeMax = if finite(maxScale) and (maxScale :: number) >= 0.5 then maxScale :: number else BARBELL_MAX_SCALE
	if
		finite(currentTotalLength)
		and (currentTotalLength :: number) > 1e-4
		and finite(maxTotalLength)
		and (maxTotalLength :: number) > 1e-4
	then
		local lengthCapScale = safeCur * ((maxTotalLength :: number) / (currentTotalLength :: number))
		safeMax = math.min(safeMax, lengthCapScale)
	end
	safeMax = math.max(0.5, safeMax)
	local clampedMin = math.min(safeMin, safeMax)
	if not finite(currentInnerSpan) or currentInnerSpan <= 1e-4 or not finite(handSpan) or handSpan <= 0 then
		return math.clamp(clampedMin, 0.5, safeMax)
	end
	local requiredInnerSpan = handSpan * BARBELL_HAND_SPAN_MARGIN
	local fitScale = safeCur * (requiredInnerSpan / currentInnerSpan)
	return math.clamp(math.max(clampedMin, fitScale), 0.5, safeMax)
end

local KETTLEBELL_PEN_SCALE_MULT = 0.62
local KETTLEBELL_BOSS_SCALE_MULT = 0.58

function BossCutsceneRules.computePenKettlebellScale(bossScale: number?): number
	local safeBoss = if finite(bossScale) and (bossScale :: number) > 0 then bossScale :: number else 1
	return math.clamp(safeBoss * KETTLEBELL_PEN_SCALE_MULT, 0.45, 1.05)
end

function BossCutsceneRules.computeBossKettlebellScale(rawBossScale: number?): number
	local safeRaw = if finite(rawBossScale) and (rawBossScale :: number) > 0 then rawBossScale :: number else 1
	return math.clamp(safeRaw * KETTLEBELL_BOSS_SCALE_MULT, 0.50, 1.30)
end

-- Computes a physically stable kettlebell basis (Handle along +X, iron bell hanging along -Y,
-- rune faces along +-Z) so the bell swings radially outward along the arms with gravity bias
-- instead of twisting sideways from mirrored left/right hand SLERP.
function BossCutsceneRules.computeKettlebellSwingFrame(
	leftPos: Vec3?,
	rightPos: Vec3?,
	handMid: Vec3,
	shoulderMid: Vec3?,
	fallbackRight: Vec3?
): KettlebellSwingFrame
	local rightAxis: Vec3 = { x = 1, y = 0, z = 0 }
	local resolvedRight = false
	if isFiniteVec3(leftPos) and isFiniteVec3(rightPos) then
		local lp = leftPos :: Vec3
		local rp = rightPos :: Vec3
		local dx = rp.x - lp.x
		local dz = rp.z - lp.z
		if dx * dx + dz * dz >= 0.25 * 0.25 then
			local horiz = normalizeVec3({ x = dx, y = 0, z = dz })
			if horiz ~= nil then
				rightAxis = horiz
				resolvedRight = true
			end
		end
	end
	if not resolvedRight and isFiniteVec3(fallbackRight) then
		local fb = fallbackRight :: Vec3
		local horizFb = normalizeVec3({ x = fb.x, y = 0, z = fb.z })
		if horizFb ~= nil then
			rightAxis = horizFb
		end
	end

	-- Blend outward arm direction (shoulder -> hands) with gravity (-Y) in the sagittal plane
	-- perpendicular to rightAxis so the heavy bell hangs down at the bottom and swings outward at the top.
	local bellDown: Vec3 = { x = 0, y = -1, z = 0 }
	if isFiniteVec3(handMid) and isFiniteVec3(shoulderMid) then
		local sm = shoulderMid :: Vec3
		local armRaw: Vec3 = {
			x = handMid.x - sm.x,
			y = handMid.y - sm.y,
			z = handMid.z - sm.z,
		}
		local proj = dotVec3(armRaw, rightAxis)
		local armSagittal = normalizeVec3({
			x = armRaw.x - rightAxis.x * proj,
			y = armRaw.y - rightAxis.y * proj,
			z = armRaw.z - rightAxis.z * proj,
		})
		if armSagittal ~= nil then
			local blended = normalizeVec3({
				x = armSagittal.x * 0.78,
				y = armSagittal.y * 0.78 - 0.22,
				z = armSagittal.z * 0.78,
			})
			if blended ~= nil then
				bellDown = blended
			end
		end
	end

	-- Ensure bellDown stays orthogonal to rightAxis and form a right-handed basis (right, up, back).
	local downProj = dotVec3(bellDown, rightAxis)
	local orthoDown = normalizeVec3({
		x = bellDown.x - rightAxis.x * downProj,
		y = bellDown.y - rightAxis.y * downProj,
		z = bellDown.z - rightAxis.z * downProj,
	}) or { x = 0, y = -1, z = 0 }
	local upAxis: Vec3 = { x = -orthoDown.x, y = -orthoDown.y, z = -orthoDown.z }
	local backAxis = normalizeVec3(crossVec3(rightAxis, upAxis)) or { x = 0, y = 0, z = 1 }
	return {
		rightAxis = rightAxis,
		upAxis = upAxis,
		backAxis = backAxis,
	}
end

return BossCutsceneRules
