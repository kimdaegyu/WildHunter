--!strict
-- Pure combat-juice spec: hitstop, camera shake, and SFX cues for SoundVoiceBudget.
-- Durations and amplitudes are data. Callers advance shake with an injected dt.

export type FeedbackEvent =
	"NormalHit"
	| "CritHit"
	| "BossPartBreak"
	| "BossStun"
	| "BossKnockdown"
	| "PlayerDamaged"
	| "PvpEvade"

export type SfxCueId =
	"HitLight"
	| "HitHeavy"
	| "HitCrit"
	| "DummyHit"
	| "Dodge"
	| "Evade"
	| "BossTelegraph"
	| "BossPartBreak"
	| "BossStun"
	| "BossSwing"
	| "BossSlam"
	| "BossRoar"
	| "Footstep"
	| "CageOpen"
	| "UiClick"
	| "SwingLight"
	| "SwingHeavy"
	| "ChargeTick"

export type HitstopSpec = {
	durationSec: number,
	timeScale: number,
}

export type ShakeImpulse = {
	amplitudeStuds: number,
	durationSec: number,
	frequencyHz: number,
}

export type SfxCuePolicy = {
	cueId: SfxCueId,
	rowId: number,
	priority: number,
	cooldownSec: number,
	volumeScale: number,
}

export type CameraShakePreset = "None" | "Light" | "Medium" | "Heavy" | "Ultra"

export type ActiveShake = {
	amplitudeStuds: number,
	durationSec: number,
	frequencyHz: number,
	elapsedSec: number,
}

export type FovPunchImpulse = {
	deltaDeg: number,
	durationSec: number,
}

export type ActiveFovPunch = {
	deltaDeg: number,
	durationSec: number,
	elapsedSec: number,
}

export type BossKillSlowMoSpec = {
	durationSec: number,
	animTimeScale: number,
	cameraFovDeltaDeg: number,
	shakePreset: CameraShakePreset,
}

export type ChargeStageFeedback = {
	stage: number, -- clamped integer 1..3
	pitchScale: number, -- rising pitch across stages (0.92 -> 1.12 -> 1.35)
	volumeMult: number, -- (0.65 -> 0.85 -> 1.05)
	shakePreset: CameraShakePreset, -- None -> Light -> Medium (downgraded under reducedVfx)
	fovPunchPreset: CameraShakePreset, -- None -> None -> Light (None under reducedVfx)
	layerHeavyThump: boolean, -- true only on stage == 3
}

export type FullChargeBurstSpec = {
	characterScalePeak: number,
	scaleExpandSec: number,
	scaleRecoverSec: number,
	fovDeltaDeg: number,
	fovDurationSec: number,
	focusVignetteAlpha: number,
	focusDurationSec: number,
	blurPeakSize: number,
	contrastPeak: number,
	saturationPeak: number,
	shakePreset: CameraShakePreset,
}

export type SwingAudioSpec = {
	cueId: SfxCueId, -- "SwingLight" or "SwingHeavy"
	playbackSpeed: number, -- pitch-shifted per weapon & move weight
	volumeMult: number,
}

local CombatFeelRules = {
	MAX_ACTIVE_VOICES = 14,
	MAX_PER_ROW_VOICES = 3,
	MAX_HITSTOP_SEC = 0.085,
	MAX_MOVE_HITSTOP_SEC = 0.12,
	MAX_ZONE_HITSTOP_SEC = 0.16,
	MAX_SHAKE_AMPLITUDE = 1.25,
	MAX_FOV_PUNCH_DEG = 6,
}

local REDUCED_HITSTOP_FACTOR = 0.5
local REDUCED_SHAKE_FACTOR = 0.4
local REDUCED_FOV_PUNCH_FACTOR = 0.45
local FOV_PUNCH_PEAK_RATIO = 0.22

type HitstopProfile = {
	durationSec: number,
	timeScale: number,
}

type ShakeProfile = {
	amplitudeStuds: number,
	durationSec: number,
	frequencyHz: number,
}

local HITSTOP: { [string]: HitstopProfile } = {
	NormalHit = { durationSec = 0.02, timeScale = 0.25 },
	CritHit = { durationSec = 0.045, timeScale = 0.15 },
	BossPartBreak = { durationSec = 0.075, timeScale = 0.08 },
	BossStun = { durationSec = 0.065, timeScale = 0.1 },
	BossKnockdown = { durationSec = 0.06, timeScale = 0.12 },
	PlayerDamaged = { durationSec = 0, timeScale = 1 },
	PvpEvade = { durationSec = 0, timeScale = 1 },
}

local SHAKE: { [string]: ShakeProfile } = {
	NormalHit = { amplitudeStuds = 0.14, durationSec = 0.1, frequencyHz = 26 },
	CritHit = { amplitudeStuds = 0.34, durationSec = 0.16, frequencyHz = 28 },
	BossPartBreak = { amplitudeStuds = 0.72, durationSec = 0.28, frequencyHz = 22 },
	BossStun = { amplitudeStuds = 0.56, durationSec = 0.24, frequencyHz = 22 },
	BossKnockdown = { amplitudeStuds = 0.62, durationSec = 0.26, frequencyHz = 20 },
	PlayerDamaged = { amplitudeStuds = 0.42, durationSec = 0.18, frequencyHz = 24 },
	PvpEvade = { amplitudeStuds = 0.1, durationSec = 0.08, frequencyHz = 30 },
}

local PRESET_SHAKE: { [string]: ShakeProfile } = {
	None = { amplitudeStuds = 0, durationSec = 0, frequencyHz = 0 },
	Light = { amplitudeStuds = 0.14, durationSec = 0.1, frequencyHz = 26 },
	Medium = { amplitudeStuds = 0.3, durationSec = 0.15, frequencyHz = 24 },
	Heavy = { amplitudeStuds = 0.55, durationSec = 0.22, frequencyHz = 22 },
	Ultra = { amplitudeStuds = 0.85, durationSec = 0.3, frequencyHz = 20 },
}

local PRESET_FOV_PUNCH: { [string]: FovPunchImpulse } = {
	None = { deltaDeg = 0, durationSec = 0 },
	Light = { deltaDeg = -1.2, durationSec = 0.11 },
	Medium = { deltaDeg = -2.2, durationSec = 0.14 },
	Heavy = { deltaDeg = -3.6, durationSec = 0.17 },
	Ultra = { deltaDeg = -5.2, durationSec = 0.22 },
}

local SFX_POLICIES: { [string]: SfxCuePolicy } = {
	HitLight = { cueId = "HitLight", rowId = 1, priority = 24, cooldownSec = 0.05, volumeScale = 0.65 },
	HitHeavy = { cueId = "HitHeavy", rowId = 2, priority = 48, cooldownSec = 0.06, volumeScale = 0.8 },
	HitCrit = { cueId = "HitCrit", rowId = 3, priority = 70, cooldownSec = 0.05, volumeScale = 0.95 },
	Dodge = { cueId = "Dodge", rowId = 4, priority = 20, cooldownSec = 0.12, volumeScale = 0.7 },
	Evade = { cueId = "Evade", rowId = 5, priority = 66, cooldownSec = 0.1, volumeScale = 0.75 },
	BossTelegraph = { cueId = "BossTelegraph", rowId = 6, priority = 84, cooldownSec = 0.2, volumeScale = 0.85 },
	BossPartBreak = { cueId = "BossPartBreak", rowId = 7, priority = 92, cooldownSec = 0.08, volumeScale = 1 },
	BossStun = { cueId = "BossStun", rowId = 8, priority = 88, cooldownSec = 0.08, volumeScale = 1 },
	CageOpen = { cueId = "CageOpen", rowId = 9, priority = 44, cooldownSec = 0.15, volumeScale = 0.9 },
	UiClick = { cueId = "UiClick", rowId = 10, priority = 16, cooldownSec = 0.04, volumeScale = 0.5 },
	SwingLight = { cueId = "SwingLight", rowId = 27, priority = 26, cooldownSec = 0.08, volumeScale = 0.72 },
	SwingHeavy = { cueId = "SwingHeavy", rowId = 28, priority = 36, cooldownSec = 0.10, volumeScale = 0.85 },
	ChargeTick = { cueId = "ChargeTick", rowId = 29, priority = 52, cooldownSec = 0.08, volumeScale = 0.78 },
	BossSwing = { cueId = "BossSwing", rowId = 30, priority = 64, cooldownSec = 0.12, volumeScale = 0.85 },
	BossSlam = { cueId = "BossSlam", rowId = 31, priority = 78, cooldownSec = 0.15, volumeScale = 0.95 },
	BossRoar = { cueId = "BossRoar", rowId = 32, priority = 82, cooldownSec = 0.35, volumeScale = 0.90 },
	Footstep = { cueId = "Footstep", rowId = 33, priority = 12, cooldownSec = 0.14, volumeScale = 0.32 },
	DummyHit = { cueId = "DummyHit", rowId = 34, priority = 30, cooldownSec = 0.06, volumeScale = 0.72 },
}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function clampRange(value: number, minimum: number, maximum: number): number
	if not isFinite(value) then
		return minimum
	end
	return math.clamp(value, minimum, maximum)
end

function CombatFeelRules.getHitstop(event: FeedbackEvent, reducedVfx: boolean?): HitstopSpec
	local profile = HITSTOP[event]
	if profile == nil then
		return {
			durationSec = 0,
			timeScale = 1,
		}
	end
	local duration = profile.durationSec
	if reducedVfx == true then
		duration *= REDUCED_HITSTOP_FACTOR
	end
	return {
		durationSec = clampRange(duration, 0, CombatFeelRules.MAX_HITSTOP_SEC),
		timeScale = profile.timeScale,
	}
end

function CombatFeelRules.getShakeImpulse(
	event: FeedbackEvent,
	cameraShake: boolean?,
	reducedVfx: boolean?
): ShakeImpulse
	if cameraShake == false then
		return {
			amplitudeStuds = 0,
			durationSec = 0,
			frequencyHz = 0,
		}
	end
	local profile = SHAKE[event]
	if profile == nil then
		return {
			amplitudeStuds = 0,
			durationSec = 0,
			frequencyHz = 0,
		}
	end
	local amplitude = profile.amplitudeStuds
	if reducedVfx == true then
		amplitude *= REDUCED_SHAKE_FACTOR
	end
	return {
		amplitudeStuds = clampRange(amplitude, 0, CombatFeelRules.MAX_SHAKE_AMPLITUDE),
		durationSec = profile.durationSec,
		frequencyHz = profile.frequencyHz,
	}
end

-- Per-move camera shake from a data-driven preset name. Unknown presets and cameraShake == false yield zero.
function CombatFeelRules.getShakeForPreset(
	preset: CameraShakePreset | string?,
	cameraShake: boolean?,
	reducedVfx: boolean?
): ShakeImpulse
	local profile = if type(preset) == "string" then PRESET_SHAKE[preset] else nil
	if cameraShake == false or profile == nil then
		return {
			amplitudeStuds = 0,
			durationSec = 0,
			frequencyHz = 0,
		}
	end
	local amplitude = profile.amplitudeStuds
	if reducedVfx == true then
		amplitude *= REDUCED_SHAKE_FACTOR
	end
	return {
		amplitudeStuds = clampRange(amplitude, 0, CombatFeelRules.MAX_SHAKE_AMPLITUDE),
		durationSec = profile.durationSec,
		frequencyHz = profile.frequencyHz,
	}
end

-- Per-move hitstop from a data-driven duration (HitstopSec). Heavier hits freeze deeper.
function CombatFeelRules.getHitstopForSeconds(hitstopSec: number?, reducedVfx: boolean?): HitstopSpec
	if hitstopSec == nil or not isFinite(hitstopSec) or hitstopSec <= 0 then
		return {
			durationSec = 0,
			timeScale = 1,
		}
	end
	local duration = hitstopSec
	if reducedVfx == true then
		duration *= REDUCED_HITSTOP_FACTOR
	end
	local timeScale = 0.22
	if hitstopSec >= 0.08 then
		timeScale = 0.06
	elseif hitstopSec >= 0.05 then
		timeScale = 0.12
	end
	return {
		durationSec = clampRange(duration, 0, CombatFeelRules.MAX_MOVE_HITSTOP_SEC),
		timeScale = timeScale,
	}
end

-- MHW hit-zone hitstop: Weak points (and broken Armored parts) drag deeply through meat (0.03x crawl),
-- Normal hits give balanced weight (0.08x), and unbroken Armored parts deflect crisply (0.25x, short).
function CombatFeelRules.getHitstopForHitZone(
	hitstopSec: number?,
	hitZone: string?,
	isBroken: boolean?,
	isCritical: boolean?,
	reducedVfx: boolean?
): HitstopSpec
	if hitstopSec == nil or not isFinite(hitstopSec) or hitstopSec <= 0 then
		return {
			durationSec = 0,
			timeScale = 1,
		}
	end
	local effectiveZone = hitZone
	if effectiveZone == "Armored" and isBroken == true then
		effectiveZone = "Weak"
	end
	local mult = 1.0
	local timeScale = 0.08
	if effectiveZone == "Weak" then
		mult = 1.45
		timeScale = 0.03
	elseif effectiveZone == "Armored" then
		mult = 0.35
		timeScale = 0.25
	end
	if isCritical == true and effectiveZone ~= "Armored" then
		mult += 0.2
		timeScale = math.min(timeScale, 0.03)
	end
	local duration = hitstopSec * mult
	if reducedVfx == true then
		duration *= REDUCED_HITSTOP_FACTOR
	end
	return {
		durationSec = clampRange(duration, 0, CombatFeelRules.MAX_ZONE_HITSTOP_SEC),
		timeScale = timeScale,
	}
end

-- Momentary FOV zoom-in punch on heavy impacts. Respects cameraShake == false and reducedVfx.
function CombatFeelRules.getFovPunchForPreset(
	preset: CameraShakePreset | string?,
	cameraShake: boolean?,
	reducedVfx: boolean?
): FovPunchImpulse
	local profile = if type(preset) == "string" then PRESET_FOV_PUNCH[preset] else nil
	if cameraShake == false or profile == nil or profile.durationSec <= 0 then
		return {
			deltaDeg = 0,
			durationSec = 0,
		}
	end
	local delta = profile.deltaDeg
	if reducedVfx == true then
		delta *= REDUCED_FOV_PUNCH_FACTOR
	end
	return {
		deltaDeg = clampRange(delta, -CombatFeelRules.MAX_FOV_PUNCH_DEG, CombatFeelRules.MAX_FOV_PUNCH_DEG),
		durationSec = profile.durationSec,
	}
end

function CombatFeelRules.mergeFovPunch(current: ActiveFovPunch?, impulse: FovPunchImpulse): ActiveFovPunch?
	if
		not isFinite(impulse.deltaDeg)
		or not isFinite(impulse.durationSec)
		or impulse.durationSec <= 0
		or math.abs(impulse.deltaDeg) <= 1e-6
	then
		if current == nil then
			return nil
		end
		return {
			deltaDeg = current.deltaDeg,
			durationSec = current.durationSec,
			elapsedSec = current.elapsedSec,
		}
	end
	local bestDelta = impulse.deltaDeg
	local bestDuration = impulse.durationSec
	if current ~= nil and isFinite(current.durationSec) and current.durationSec > 0 then
		local remain = math.max(0, current.durationSec - math.max(0, current.elapsedSec))
		if math.abs(current.deltaDeg) > math.abs(bestDelta) and remain > 0 then
			bestDelta = current.deltaDeg
		end
		bestDuration = math.max(bestDuration, remain)
	end
	return {
		deltaDeg = clampRange(bestDelta, -CombatFeelRules.MAX_FOV_PUNCH_DEG, CombatFeelRules.MAX_FOV_PUNCH_DEG),
		durationSec = bestDuration,
		elapsedSec = 0,
	}
end

-- Snaps inward during the first 22% of duration, then rebounds smoothly back to 0.
function CombatFeelRules.stepFovPunch(current: ActiveFovPunch?, dt: number): (ActiveFovPunch?, number)
	if current == nil or not isFinite(current.durationSec) or current.durationSec <= 0 then
		return nil, 0
	end
	local elapsed = if isFinite(current.elapsedSec) then current.elapsedSec else 0
	local step = if isFinite(dt) and dt > 0 then dt else 0
	local nextElapsed = elapsed + step
	if nextElapsed >= current.durationSec then
		return nil, 0
	end
	local progress = nextElapsed / current.durationSec
	local envelope: number
	if progress < FOV_PUNCH_PEAK_RATIO then
		envelope = progress / FOV_PUNCH_PEAK_RATIO
	else
		local rebound = (progress - FOV_PUNCH_PEAK_RATIO) / (1 - FOV_PUNCH_PEAK_RATIO)
		envelope = (1 - rebound) ^ 2
	end
	local delta = (if isFinite(current.deltaDeg) then current.deltaDeg else 0) * envelope
	if not isFinite(delta) then
		delta = 0
	end
	return {
		deltaDeg = current.deltaDeg,
		durationSec = current.durationSec,
		elapsedSec = nextElapsed,
	}, delta
end

function CombatFeelRules.getSfxPolicy(cueId: SfxCueId): SfxCuePolicy?
	local policy = SFX_POLICIES[cueId]
	if policy == nil then
		return nil
	end
	return {
		cueId = policy.cueId,
		rowId = policy.rowId,
		priority = policy.priority,
		cooldownSec = policy.cooldownSec,
		volumeScale = policy.volumeScale,
	}
end

-- Training Dummy strikes always use DummyHit. Other targets keep the existing crit / zone / move split.
function CombatFeelRules.resolveHitImpactCue(
	targetKind: string?,
	isCrit: boolean,
	moveSlot: string?,
	hitZone: string?,
	isBroken: boolean?
): SfxCueId
	if targetKind == "Dummy" then
		return "DummyHit"
	end
	if isCrit == true then
		return "HitCrit"
	end
	if hitZone == "Armored" and isBroken ~= true then
		return "HitLight"
	end
	if
		moveSlot == "Charge1"
		or moveSlot == "Charge2"
		or moveSlot == "Charge3"
		or moveSlot == "Special"
		or hitZone == "Weak"
		or (hitZone == "Armored" and isBroken == true)
	then
		return "HitHeavy"
	end
	return "HitLight"
end

local function cloneShake(current: ActiveShake?): ActiveShake?
	if current == nil then
		return nil
	end
	return {
		amplitudeStuds = current.amplitudeStuds,
		durationSec = current.durationSec,
		frequencyHz = current.frequencyHz,
		elapsedSec = current.elapsedSec,
	}
end

local function remainingShake(current: ActiveShake?): (number, number)
	if current == nil or not isFinite(current.durationSec) or current.durationSec <= 0 then
		return 0, 0
	end
	local elapsed = if isFinite(current.elapsedSec) then math.max(current.elapsedSec, 0) else 0
	local amplitude = if isFinite(current.amplitudeStuds) then math.max(current.amplitudeStuds, 0) else 0
	local strength = amplitude * math.max(0, 1 - elapsed / current.durationSec)
	local duration = math.max(0, current.durationSec - elapsed)
	return strength, duration
end

function CombatFeelRules.mergeShake(current: ActiveShake?, impulse: ShakeImpulse): ActiveShake?
	local amplitude = impulse.amplitudeStuds
	local duration = impulse.durationSec
	if not isFinite(amplitude) or not isFinite(duration) or amplitude <= 0 or duration <= 0 then
		return cloneShake(current)
	end
	local remainingStrength, remainingDuration = remainingShake(current)
	local frequency = if isFinite(impulse.frequencyHz) then impulse.frequencyHz else 0
	return {
		amplitudeStuds = math.min(CombatFeelRules.MAX_SHAKE_AMPLITUDE, math.max(remainingStrength, amplitude)),
		durationSec = math.max(remainingDuration, duration),
		frequencyHz = frequency,
		elapsedSec = 0,
	}
end

function CombatFeelRules.stepShake(current: ActiveShake?, dt: number): (ActiveShake?, number)
	if current == nil or not isFinite(current.durationSec) or current.durationSec <= 0 then
		return nil, 0
	end
	local elapsed = if isFinite(current.elapsedSec) then current.elapsedSec else 0
	local step = if isFinite(dt) and dt > 0 then dt else 0
	local nextElapsed = elapsed + step
	if nextElapsed >= current.durationSec then
		return nil, 0
	end
	local progress = nextElapsed / current.durationSec
	local amplitude = if isFinite(current.amplitudeStuds) then current.amplitudeStuds else 0
	local frequency = if isFinite(current.frequencyHz) then current.frequencyHz else 0
	local offset = amplitude * ((1 - progress) ^ 2) * math.sin(nextElapsed * frequency * 2 * math.pi)
	if not isFinite(offset) then
		offset = 0
	end
	return {
		amplitudeStuds = current.amplitudeStuds,
		durationSec = current.durationSec,
		frequencyHz = current.frequencyHz,
		elapsedSec = nextElapsed,
	},
		offset
end

-- Returns boss-kill finish slow-motion parameters.
-- Normal: durationSec = 0.55, animTimeScale = 0.12, cameraFovDeltaDeg = -5.5, shakePreset = "Ultra".
-- reducedVfx == true: durationSec = 0.25, animTimeScale = 0.25, cameraFovDeltaDeg = -2.2, shakePreset = "Medium".
function CombatFeelRules.getBossKillSlowMo(reducedVfx: boolean?): BossKillSlowMoSpec
	if reducedVfx == true then
		return {
			durationSec = 0.25,
			animTimeScale = 0.25,
			cameraFovDeltaDeg = -2.2,
			shakePreset = "Medium",
		}
	end
	return {
		durationSec = 0.55,
		animTimeScale = 0.12,
		cameraFovDeltaDeg = -5.5,
		shakePreset = "Ultra",
	}
end

local function positiveOrZero(value: number?, fallback: number): number
	if value ~= nil and isFinite(value) and value >= 0 then
		return value
	end
	return fallback
end

-- Computes boss corpse Transparency in [baseTransparency, 1] over time after death.
-- Defaults: holdSec = 2.6, fadeSec = 0.9, baseTransparency = 0.
-- Holds at baseTransparency for elapsedDeadSec <= holdSec, linearly fades to 1 over fadeSec,
-- and returns 1 for elapsedDeadSec >= holdSec + fadeSec.
-- Non-finite or negative elapsedDeadSec returns clamped baseTransparency.
function CombatFeelRules.computeCorpseFadeTransparency(
	elapsedDeadSec: number,
	holdSec: number?,
	fadeSec: number?,
	baseTransparency: number?
): number
	local base = if baseTransparency ~= nil then baseTransparency else 0
	if not isFinite(base) then
		base = 0
	end
	base = math.clamp(base, 0, 1)
	local hold = positiveOrZero(holdSec, 2.6)
	local fade = positiveOrZero(fadeSec, 0.9)
	if not isFinite(elapsedDeadSec) or elapsedDeadSec <= hold then
		return base
	end
	if fade <= 1e-6 or elapsedDeadSec >= hold + fade then
		return 1
	end
	local t = (elapsedDeadSec - hold) / fade
	return base + (1 - base) * t
end

local function clampChargeStage(stage: number): number
	if type(stage) ~= "number" or not isFinite(stage) or stage <= 1 then
		return 1
	end
	if stage >= 3 then
		return 3
	end
	return math.floor(stage)
end

-- Clamps stage to integer [1, 3] (non-finite -> 1).
-- Normal:
--   1: pitchScale 0.92, volumeMult 0.65, shakePreset "None",   fovPunchPreset "None",  layerHeavyThump false
--   2: pitchScale 1.12, volumeMult 0.85, shakePreset "Light",  fovPunchPreset "None",  layerHeavyThump false
--   3: pitchScale 1.35, volumeMult 1.05, shakePreset "Medium", fovPunchPreset "Light", layerHeavyThump true
-- When reducedVfx == true: stage 2 shakePreset -> "None", stage 3 shakePreset -> "Light", fovPunchPreset -> "None".
function CombatFeelRules.getChargeStageFeedback(stage: number, reducedVfx: boolean?): ChargeStageFeedback
	local clamped = clampChargeStage(stage)
	local pitchScale = 0.92
	local volumeMult = 0.65
	local shakePreset: CameraShakePreset = "None"
	local fovPunchPreset: CameraShakePreset = "None"
	local layerHeavyThump = false
	if clamped == 2 then
		pitchScale = 1.12
		volumeMult = 0.85
		shakePreset = "Light"
	elseif clamped == 3 then
		pitchScale = 1.35
		volumeMult = 1.05
		shakePreset = "Medium"
		fovPunchPreset = "Light"
		layerHeavyThump = true
	end
	if reducedVfx == true then
		if clamped == 2 then
			shakePreset = "None"
		elseif clamped == 3 then
			shakePreset = "Light"
		end
		fovPunchPreset = "None"
	end
	return {
		stage = clamped,
		pitchScale = pitchScale,
		volumeMult = volumeMult,
		shakePreset = shakePreset,
		fovPunchPreset = fovPunchPreset,
		layerHeavyThump = layerHeavyThump,
	}
end

local SWING_SLOTS: { [string]: boolean } = {
	Normal1 = true,
	Normal2 = true,
	Normal3 = true,
	Charge1 = true,
	Charge2 = true,
	Charge3 = true,
	Special = true,
	Skill1 = true,
	Skill2 = true,
}

local HEAVY_SWING_SLOTS: { [string]: boolean } = {
	Normal3 = true,
	Charge2 = true,
	Charge3 = true,
	Special = true,
	Skill1 = true,
	Skill2 = true,
}

local WEAPON_SWING_SPEED: { [string]: number } = {
	Greatsword = 0.72,
	Hammer = 0.65,
	DualBlades = 1.28,
	Staff = 1.05,
}

-- Returns pitch-shifted swing audio parameters for attack moveSlots, or nil for unknown/non-attack slots.
-- Supports: "Normal1", "Normal2", "Normal3", "Charge1", "Charge2", "Charge3", "Special", "Skill1", "Skill2".
-- Cue: "SwingHeavy" for Greatsword/Hammer or heavy slots (Normal3/Charge2/Charge3/Special/Skill1/Skill2);
--      "SwingLight" otherwise (DualBlades/Staff on Normal1/Normal2/Charge1).
-- Base playbackSpeed by weaponType (unknown -> Greatsword):
--   Greatsword: 0.72, Hammer: 0.65, DualBlades: 1.28, Staff: 1.05.
-- Move modifiers:
--   Normal1/2: 1.0x speed, volume 0.65
--   Normal3:   0.92x speed, volume 0.75
--   Charge1:   0.88x speed, volume 0.80
--   Charge2:   0.82x speed, volume 0.88
--   Charge3 / Special: 0.74x speed, volume 1.0
--   Skill1:    0.86x speed, volume 0.85
--   Skill2:    0.78x speed, volume 0.95
-- Final playbackSpeed clamped to [0.68, 1.6]; volumeMult clamped to [0.2, 1.0].
function CombatFeelRules.getSwingAudioSpec(weaponType: string?, moveSlot: string?): SwingAudioSpec?
	if type(moveSlot) ~= "string" or SWING_SLOTS[moveSlot] ~= true then
		return nil
	end
	local baseSpeed = WEAPON_SWING_SPEED.Greatsword
	if type(weaponType) == "string" and WEAPON_SWING_SPEED[weaponType] ~= nil then
		baseSpeed = WEAPON_SWING_SPEED[weaponType]
	end
	local speedMult = 1.0
	local volumeMult = 0.65
	if moveSlot == "Normal3" then
		speedMult = 0.92
		volumeMult = 0.75
	elseif moveSlot == "Charge1" then
		speedMult = 0.88
		volumeMult = 0.8
	elseif moveSlot == "Charge2" then
		speedMult = 0.82
		volumeMult = 0.88
	elseif moveSlot == "Charge3" or moveSlot == "Special" then
		speedMult = 0.74
		volumeMult = 1
	elseif moveSlot == "Skill1" then
		speedMult = 0.86
		volumeMult = 0.85
	elseif moveSlot == "Skill2" then
		speedMult = 0.78
		volumeMult = 0.95
	end
	local heavyWeapon = weaponType == "Greatsword" or weaponType == "Hammer"
	local cueId: SfxCueId = if heavyWeapon or HEAVY_SWING_SLOTS[moveSlot] == true then "SwingHeavy" else "SwingLight"
	return {
		cueId = cueId,
		playbackSpeed = math.clamp(baseSpeed * speedMult, 0.68, 1.6),
		volumeMult = math.clamp(volumeMult, 0.2, 1.0),
	}
end

local function trimText(value: string?): string
	if type(value) ~= "string" then
		return ""
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil then
		return ""
	end
	return trimmed
end

-- Computes when the fallback swing whoosh SFX should fire during an attack windup (before HitStart).
-- Rules:
--   * Non-finite or <= 0 hitStartSec -> returns 0.
--   * Default lead time = hitStartSec * 0.50.
--   * If moveStartSec is finite, > 0, and < hitStartSec:
--       lead time = math.max(moveStartSec, hitStartSec * 0.45)
--   * Final result clamped to [0, hitStartSec].
function CombatFeelRules.computeSwingCueTimeSec(hitStartSec: number, moveStartSec: number?): number
	if not isFinite(hitStartSec) or hitStartSec <= 0 then
		return 0
	end
	local lead = hitStartSec * 0.50
	if moveStartSec ~= nil and isFinite(moveStartSec) and moveStartSec > 0 and moveStartSec < hitStartSec then
		lead = math.max(moveStartSec, hitStartSec * 0.45)
	end
	return math.clamp(lead, 0, hitStartSec)
end

-- Decides whether a server CombatHitBroadcast should play impact SFX on this client.
-- Prevents late RTT duplicate booms when a single cleave hits multiple mobs or overlaps local prediction.
-- Default debounceSec = 0.12 (clamped >= 0; non-finite -> 0.12).
-- Rules:
--   * Non-local attacker (witnessing another player's hit): always returns true.
--   * Local attacker:
--       - If alreadyPredicted == true and isCrit ~= true -> returns false.
--       - If isCrit == true -> returns true (upgrade local normal hit to crit punch), UNLESS
--         lastLocalImpactAt is finite and (now - lastLocalImpactAt) < (debounceSec * 0.35) and alreadyPredicted ~= true
--         (prevents 3 simultaneous multi-mob crits in the same cleave from stacking 3 loud thunder SFX).
--       - Otherwise (alreadyPredicted == false, isCrit ~= true):
--         returns false if lastLocalImpactAt is finite, now is finite, and (now - lastLocalImpactAt) >= 0 and (now - lastLocalImpactAt) < debounceSec;
--         returns true otherwise.
function CombatFeelRules.shouldPlayBroadcastHitSfx(
	isLocalAttacker: boolean,
	isCrit: boolean,
	alreadyPredicted: boolean,
	lastLocalImpactAt: number?,
	now: number,
	debounceSec: number?
): boolean
	if isLocalAttacker ~= true then
		return true
	end
	local debounce = 0.12
	if debounceSec ~= nil then
		if isFinite(debounceSec) then
			debounce = math.max(0, debounceSec)
		end
	end
	if alreadyPredicted == true and isCrit ~= true then
		return false
	end
	if isCrit == true then
		if
			lastLocalImpactAt ~= nil
			and isFinite(lastLocalImpactAt)
			and (now - lastLocalImpactAt) < (debounce * 0.35)
			and alreadyPredicted ~= true
		then
			return false
		end
		return true
	end
	if
		lastLocalImpactAt ~= nil
		and isFinite(lastLocalImpactAt)
		and isFinite(now)
		and (now - lastLocalImpactAt) >= 0
		and (now - lastLocalImpactAt) < debounce
	then
		return false
	end
	return true
end

-- Returns true only when appliedDamage is finite and strictly > 0, then applies
-- broadcast hit SFX debounce rules (treating confirmed hits as authoritative, not pre-played).
function CombatFeelRules.shouldPlayConfirmedHitSfx(
	appliedDamage: number?,
	isLocalAttacker: boolean,
	isCrit: boolean,
	lastLocalImpactAt: number?,
	now: number,
	debounceSec: number?
): boolean
	if
		type(appliedDamage) ~= "number"
		or appliedDamage ~= appliedDamage
		or appliedDamage <= 0
		or appliedDamage >= math.huge
	then
		return false
	end
	return CombatFeelRules.shouldPlayBroadcastHitSfx(
		isLocalAttacker,
		isCrit,
		false,
		lastLocalImpactAt,
		now,
		debounceSec
	)
end

-- Resolves a boss animation Keyframe Marker (from BossLastMarker / BossMarkerParam attributes)
-- into a SoundManager cue key and optional volumeMult.
-- Rules:
--   * markerKind == "SFX":
--       - Trims param; if non-empty returns (trimmedParam, 1.0), else (nil, nil).
--   * markerKind == "Footstep":
--       - Trims param; returns (if non-empty then trimmedParam else "Footstep", 0.55).
--   * markerKind == "HitStart":
--       - Trims param (case-insensitive check):
--           - contains "slam" or "roar" -> ("BossSlam", 1.0)
--           - otherwise -> ("BossSwing", 0.9)
--   * markerKind == "Telegraph":
--       - Trims param (case-insensitive check):
--           - contains "roar" -> ("BossRoar", 0.95)
--           - otherwise -> (nil, nil) -- DungeonHudController already plays BossTelegraph on phase transition.
--   * Any other / nil / empty markerKind -> returns (nil, nil).
function CombatFeelRules.resolveBossMarkerCue(markerKind: string?, param: string?): (string?, number?)
	if type(markerKind) ~= "string" or markerKind == "" then
		return nil, nil
	end
	local trimmed = trimText(param)
	if markerKind == "SFX" then
		if trimmed == "" then
			return nil, nil
		end
		return trimmed, 1.0
	end
	if markerKind == "Footstep" then
		if trimmed == "" then
			return "Footstep", 0.55
		end
		return trimmed, 0.55
	end
	if markerKind == "HitStart" then
		local lowered = string.lower(trimmed)
		if string.find(lowered, "slam", 1, true) ~= nil or string.find(lowered, "roar", 1, true) ~= nil then
			return "BossSlam", 1.0
		end
		return "BossSwing", 0.9
	end
	if markerKind == "Telegraph" then
		local lowered = string.lower(trimmed)
		if string.find(lowered, "roar", 1, true) ~= nil then
			return "BossRoar", 0.95
		end
		return nil, nil
	end
	return nil, nil
end

local DEFAULT_FIELD_HITSTOP_CAP_SEC = 0.025
local DEFAULT_SOFT_STOP_MARGIN_STUDS = 5.5

-- Clamps field normal mob hitstop to fieldCapSec so wide cleaves stay fluid.
function CombatFeelRules.resolveFieldMobHitstop(baseSec: number, fieldCapSec: number, reducedVfx: boolean): number
	if type(baseSec) ~= "number" or not isFinite(baseSec) or baseSec <= 0 then
		return 0
	end
	local cap = fieldCapSec
	if type(cap) ~= "number" or not isFinite(cap) or cap <= 0 then
		cap = DEFAULT_FIELD_HITSTOP_CAP_SEC
	end
	local duration = baseSec
	if reducedVfx == true then
		duration *= REDUCED_HITSTOP_FACTOR
	end
	if duration > cap then
		duration = cap
	end
	if duration < 0 then
		return 0
	end
	return duration
end

-- Remaining lunge distance for a gap-closer approaching a target along the facing ray.
-- Stops stopMarginStuds (default 5.5) in front of the target; never negative.
function CombatFeelRules.computeSoftStopMoveDist(
	desiredDist: number,
	targetForwardDist: number?,
	stopMarginStuds: number?
): number
	if type(desiredDist) ~= "number" or not isFinite(desiredDist) or desiredDist <= 0 then
		return 0
	end
	if type(targetForwardDist) ~= "number" or not isFinite(targetForwardDist) or targetForwardDist <= 0 then
		return desiredDist
	end
	local margin = stopMarginStuds
	if type(margin) ~= "number" or not isFinite(margin) or margin < 0 then
		margin = DEFAULT_SOFT_STOP_MARGIN_STUDS
	end
	if targetForwardDist > desiredDist + margin then
		return desiredDist
	end
	local remaining = targetForwardDist - margin
	if remaining < 0 then
		return 0
	end
	if remaining > desiredDist then
		return desiredDist
	end
	return remaining
end

function CombatFeelRules.isSwingSfxCue(cueId: string?): boolean
	return cueId == "SwingLight" or cueId == "SwingHeavy"
end

function CombatFeelRules.shouldSuppressSwingAudio(isDummyAutoTraining: boolean, targetKind: string?): boolean
	return isDummyAutoTraining == true or targetKind == "Dummy"
end

function CombatFeelRules.getFullChargeBurstSpec(reducedVfx: boolean?): FullChargeBurstSpec
	if reducedVfx == true then
		return {
			characterScalePeak = 1.06,
			scaleExpandSec = 0.08,
			scaleRecoverSec = 0.18,
			fovDeltaDeg = -2.2,
			fovDurationSec = 0.18,
			focusVignetteAlpha = 0.24,
			focusDurationSec = 0.22,
			blurPeakSize = 0,
			contrastPeak = 0.06,
			saturationPeak = 0.08,
			shakePreset = "Light",
		}
	end
	return {
		characterScalePeak = 1.16,
		scaleExpandSec = 0.09,
		scaleRecoverSec = 0.26,
		fovDeltaDeg = -5.4,
		fovDurationSec = 0.28,
		focusVignetteAlpha = 0.56,
		focusDurationSec = 0.36,
		blurPeakSize = 6.5,
		contrastPeak = 0.18,
		saturationPeak = 0.22,
		shakePreset = "Heavy",
	}
end

function CombatFeelRules.computeFullChargeScaleFactor(elapsedSec: number, spec: FullChargeBurstSpec): number
	if not isFinite(elapsedSec) or elapsedSec <= 0 then
		return 1
	end
	local expand = if isFinite(spec.scaleExpandSec) and spec.scaleExpandSec > 0 then spec.scaleExpandSec else 0.09
	local recover = if isFinite(spec.scaleRecoverSec) and spec.scaleRecoverSec > 0 then spec.scaleRecoverSec else 0.26
	local peak = if isFinite(spec.characterScalePeak) and spec.characterScalePeak > 1
		then math.clamp(spec.characterScalePeak, 1, 1.35)
		else 1
	local total = expand + recover
	if elapsedSec >= total or peak <= 1 then
		return 1
	end
	if elapsedSec < expand then
		local t = math.clamp(elapsedSec / expand, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		return 1 + (peak - 1) * eased
	end
	local t = math.clamp((elapsedSec - expand) / recover, 0, 1)
	local eased = (1 - t) ^ 2
	return 1 + (peak - 1) * eased
end

function CombatFeelRules.makeFovPunchImpulse(
	deltaDeg: number,
	durationSec: number,
	cameraShake: boolean?,
	reducedVfx: boolean?
): FovPunchImpulse
	if cameraShake == false or not isFinite(deltaDeg) or not isFinite(durationSec) or durationSec <= 0 then
		return {
			deltaDeg = 0,
			durationSec = 0,
		}
	end
	local scaled = deltaDeg
	if reducedVfx == true then
		scaled *= REDUCED_FOV_PUNCH_FACTOR
	end
	local clamped = math.clamp(scaled, -CombatFeelRules.MAX_FOV_PUNCH_DEG, CombatFeelRules.MAX_FOV_PUNCH_DEG)
	if math.abs(clamped) <= 1e-4 then
		return {
			deltaDeg = 0,
			durationSec = 0,
		}
	end
	return {
		deltaDeg = clamped,
		durationSec = durationSec,
	}
end

export type DamagePopupTier = "Normal" | "WeakTail" | "BurstCrit"

export type ColorRgb = { r: number, g: number, b: number }

export type DamagePopupStyle = {
	tier: DamagePopupTier,
	scaleMult: number,
	colorRgb: ColorRgb,
	bounceScalePeak: number,
	lifetimeSec: number,
	hitstopBoostSec: number,
	fovPunchPreset: CameraShakePreset,
}

local function popupStyle(
	tier: DamagePopupTier,
	scaleMult: number,
	colorRgb: ColorRgb,
	bounceScalePeak: number,
	lifetimeSec: number,
	hitstopBoostSec: number,
	fovPunchPreset: CameraShakePreset
): DamagePopupStyle
	return {
		tier = tier,
		scaleMult = scaleMult,
		colorRgb = colorRgb,
		bounceScalePeak = bounceScalePeak,
		lifetimeSec = lifetimeSec,
		hitstopBoostSec = hitstopBoostSec,
		fovPunchPreset = fovPunchPreset,
	}
end

function CombatFeelRules.resolveDamagePopupTier(
	isWeakPoint: boolean?,
	isCrit: boolean?,
	isBurstWindow: boolean?,
	isFullChargeOrSpecial: boolean?
): DamagePopupStyle
	local weak = isWeakPoint == true
	local heavy = isFullChargeOrSpecial == true
	if (isBurstWindow == true and (isCrit == true or heavy)) or (weak and heavy) then
		return popupStyle("BurstCrit", 1.60, { r = 255, g = 215, b = 64 }, 1.55, 1.15, 0.035, "Medium")
	elseif weak then
		return popupStyle("WeakTail", 1.28, { r = 255, g = 145, b = 40 }, 1.35, 0.95, 0.015, "Light")
	end
	return popupStyle("Normal", 1.0, { r = 248, g = 250, b = 252 }, 1.12, 0.75, 0, "None")
end

-- Mirrors the server's max-charge rule: only the Greatsword has a third charge stage.
function CombatFeelRules.isFullChargeOrSpecial(moveSlot: string?, weaponType: string?): boolean
	return moveSlot == "Special"
		or moveSlot == "Charge3"
		or (moveSlot == "Charge2" and weaponType ~= nil and weaponType ~= "Greatsword")
end

-- Pops in at `peak` and settles back to 1.0 with one small undershoot.
function CombatFeelRules.computePopupBounceScale(elapsedSec: number, peak: number, settleSec: number?): number
	local settle = if settleSec ~= nil and isFinite(settleSec) and settleSec > 0 then settleSec else 0.24
	if not isFinite(elapsedSec) or not isFinite(peak) or peak <= 1 or elapsedSec >= settle then
		return 1
	end
	local t = math.clamp(elapsedSec / settle, 0, 1)
	return 1 + (peak - 1) * (1 - t) ^ 2 * math.cos(t * math.pi * 1.5)
end

-- Extends a hitstop by the tier boost, keeping the zone cap.
function CombatFeelRules.boostHitstop(base: HitstopSpec, boostSec: number, reducedVfx: boolean?): HitstopSpec
	if not isFinite(boostSec) or boostSec <= 0 then
		return base
	end
	local boost = if reducedVfx == true then boostSec * REDUCED_HITSTOP_FACTOR else boostSec
	return {
		durationSec = clampRange(base.durationSec + boost, 0, CombatFeelRules.MAX_ZONE_HITSTOP_SEC),
		timeScale = if base.durationSec > 0 then base.timeScale else 0.12,
	}
end

export type JustDodgeFeedbackSpec = {
	textSize: number,
	colorRgb: ColorRgb,
	bounceScalePeak: number,
	settleSec: number,
	lifetimeSec: number,
	tiltDeg: number,
	hitstopSec: number,
	fovPunchPreset: CameraShakePreset,
	shakePreset: CameraShakePreset,
	ringDiameter: number,
	sparkCount: number,
	volumeMult: number,
}

-- `perfect` marks a just dodge that also opens the boss to bonus damage.
function CombatFeelRules.resolveJustDodgeFeedbackSpec(perfect: boolean?, reducedVfx: boolean?): JustDodgeFeedbackSpec
	local strong = perfect == true
	local reduced = reducedVfx == true
	return {
		textSize = if strong then 68 else 60,
		colorRgb = if strong then { r = 255, g = 215, b = 64 } else { r = 103, g = 232, b = 249 },
		bounceScalePeak = if reduced then 1.15 elseif strong then 1.8 else 1.6,
		settleSec = 0.28,
		lifetimeSec = if strong then 1.2 else 1.0,
		tiltDeg = if reduced then 0 else -6,
		hitstopSec = if reduced then 0.02 elseif strong then 0.06 else 0.045,
		fovPunchPreset = if strong then "Heavy" else "Medium",
		shakePreset = if strong then "Medium" else "Light",
		ringDiameter = if strong then 14 else 11,
		sparkCount = if reduced then 10 elseif strong then 36 else 28,
		volumeMult = if strong then 1.3 else 1.15,
	}
end

-- Design-pixel placement inside the ResponsiveCanvas. The burst banner sits below the boss callout and
-- frost bar; the just dodge callout sits above the player, clear of the mobile combat buttons.
CombatFeelRules.BANNER_LAYOUT = table.freeze({
	burstWidth = 640,
	burstHeight = 64,
	burstTop = 170,
	burstPopPeak = 1.25,
	dodgeWidth = 560,
	dodgeHeight = 88,
	dodgeCenterY = 0.36,
})

export type BurstBannerKind = "None" | "Groggy" | "TailBreak"

export type FieldImpactDecision = {
	sound: boolean,
	spark: boolean,
}

local FIELD_IMPACT_SOUND_SEC = 0.08
local FIELD_IMPACT_SPARK_SEC = 0.05

local function fieldImpactChannelReady(now: number, lastAt: number?, windowSec: number): boolean
	if lastAt == nil then
		return true
	end
	if type(lastAt) ~= "number" or not isFinite(lastAt) then
		return false
	end
	local elapsed = now - lastAt
	if elapsed < 0 then
		return false
	end
	return elapsed + 1e-9 >= windowSec
end

-- Confirmed local field-hit throttle. Callers pass the normal or crit timestamps separately.
function CombatFeelRules.fieldImpactDecision(
	now: number,
	lastCueAt: number?,
	lastSparkAt: number?,
	_crit: boolean,
	reduced: boolean
): FieldImpactDecision
	if type(now) ~= "number" or not isFinite(now) then
		return {
			sound = false,
			spark = false,
		}
	end
	local sound = fieldImpactChannelReady(now, lastCueAt, FIELD_IMPACT_SOUND_SEC)
	local spark = reduced ~= true and fieldImpactChannelReady(now, lastSparkAt, FIELD_IMPACT_SPARK_SEC)
	return {
		sound = sound,
		spark = spark,
	}
end

function CombatFeelRules.resolveBurstBanner(
	bossPhase: string?,
	bossDamageState: string?,
	tailJustBroken: boolean?
): BurstBannerKind
	if bossPhase == "Dead" then
		return "None"
	end
	local down = bossPhase == "KnockedDown" or bossPhase == "Stunned" or bossPhase == "PartBreak"
	if tailJustBroken == true and down then
		return "TailBreak"
	end
	if bossPhase == "KnockedDown" or bossPhase == "Stunned" or bossDamageState == "GroggyExpose" then
		return "Groggy"
	end
	return "None"
end

return CombatFeelRules
