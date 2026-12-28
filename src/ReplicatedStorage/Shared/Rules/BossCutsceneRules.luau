--!strict
-- Gymnimals boss intro / defeat cutscene timing.
-- 100% pure Luau: no Roblox globals. Elapsed time is an argument.

local BossCutsceneRules = {}

export type BossCutsceneKind = "Intro" | "Defeat"
export type GymWorkoutRoutine =
	"DumbbellCurl"
	| "BicepCurl"
	| "AirSquat"
	| "PushUp"
	| "Burpee"
	| "Snatch"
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
		exerciseId = "BicepCurl",
		clipName = "Boss_Gym_Exercise_BicepCurl",
		propType = "DualDumbbell",
		framingMode = "UpperBody",
	},
	[3] = {
		exerciseId = "AirSquat",
		clipName = "Boss_Gym_Exercise_AirSquat",
		propType = "None",
		framingMode = "FullBody",
	},
	[5] = {
		exerciseId = "PushUp",
		clipName = "Boss_Gym_Exercise_PushUp",
		propType = "None",
		framingMode = "FullBody",
	},
	[7] = {
		exerciseId = "Burpee",
		clipName = "Boss_Gym_Exercise_Burpee",
		propType = "None",
		framingMode = "FullBody",
	},
	[9] = {
		exerciseId = "Snatch",
		clipName = "Boss_Gym_Exercise_Snatch",
		propType = "Barbell",
		framingMode = "FullBody",
	},
	[11] = {
		exerciseId = "OverheadSquat",
		clipName = "Boss_Gym_Exercise_OverheadSquat",
		propType = "Barbell",
		framingMode = "FullBody",
	},
	[13] = {
		exerciseId = "BackSquat",
		clipName = "Boss_Gym_Exercise_BackSquat",
		propType = "Barbell",
		framingMode = "FullBody",
	},
	[15] = {
		exerciseId = "KettlebellSwing",
		clipName = "Boss_Gym_Exercise_KettlebellSwing",
		propType = "Kettlebell",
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

return BossCutsceneRules
