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
	| "Dodge"
	| "Evade"
	| "BossTelegraph"
	| "BossPartBreak"
	| "BossStun"
	| "CageOpen"
	| "UiClick"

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

local CombatFeelRules = {
	MAX_ACTIVE_VOICES = 14,
	MAX_PER_ROW_VOICES = 3,
	MAX_HITSTOP_SEC = 0.085,
	MAX_MOVE_HITSTOP_SEC = 0.12,
	MAX_SHAKE_AMPLITUDE = 1.25,
}

local REDUCED_HITSTOP_FACTOR = 0.5
local REDUCED_SHAKE_FACTOR = 0.4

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

return CombatFeelRules
