--!strict
-- Sequential 3-stage Training Dummy hit-spin poses. No engine globals.
-- Adapters apply the returned joint eulers as Motor6D.Transform offsets.

local DummyReactionRules = {}

-- Cycles 1 -> 2 -> 3 -> 1. Numeric singleton unions are avoided so StyLua's parser accepts the file.
export type ReactionStage = number

export type ReactionState = {
	nextStage: ReactionStage,
	activeStage: ReactionStage?,
	elapsedSec: number,
	durationSec: number,
}

export type JointEulerDeg = { pitch: number, yaw: number, roll: number }
export type DummyPoseSample = {
	lowerTorso: JointEulerDeg,
	upperTorso: JointEulerDeg,
	head: JointEulerDeg,
	leftUpperArm: JointEulerDeg,
	rightUpperArm: JointEulerDeg,
}

local STAGE_DURATION: { [number]: number } = {
	[1] = 0.55,
	[2] = 0.55,
	[3] = 0.65,
}
local SPIN_PEAK_FRACTION = 0.34
local STAGGER_PEAK_FRACTION = 0.28
local SPIN_YAW_DEG = 360
local STAGGER_PITCH_DEG = 35
local ARM_FLARE_DEG = 52
local ARM_THROW_PITCH_DEG = 120
local MAX_ABS_DEG = 720

DummyReactionRules.STAGE_DURATION = STAGE_DURATION
DummyReactionRules.SPIN_PEAK_FRACTION = SPIN_PEAK_FRACTION
DummyReactionRules.STAGGER_PEAK_FRACTION = STAGGER_PEAK_FRACTION

local function isFinite(value: number?): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function clampAngle(value: number): number
	if not isFinite(value) then
		return 0
	end
	return math.clamp(value, -MAX_ABS_DEG, MAX_ABS_DEG)
end

local function euler(pitch: number, yaw: number, roll: number): JointEulerDeg
	return {
		pitch = clampAngle(pitch),
		yaw = clampAngle(yaw),
		roll = clampAngle(roll),
	}
end

local function zeroEuler(): JointEulerDeg
	return euler(0, 0, 0)
end

local function zeroPose(): DummyPoseSample
	return {
		lowerTorso = zeroEuler(),
		upperTorso = zeroEuler(),
		head = zeroEuler(),
		leftUpperArm = zeroEuler(),
		rightUpperArm = zeroEuler(),
	}
end

local function asStage(value: number): ReactionStage
	if value == 2 then
		return 2
	elseif value == 3 then
		return 3
	end
	return 1
end

local function safeDt(dt: number): number
	if not isFinite(dt) or dt < 0 then
		return 0
	end
	return dt
end

-- Fast rise to 1, then a damped cosine settle that is exactly 0 at t = 1.
local function spinEnvelope(t: number, peakFraction: number, decay: number): number
	if not isFinite(t) or t <= 0 or t >= 1 then
		return 0
	end
	local peak = if isFinite(peakFraction) and peakFraction > 0 and peakFraction < 1 then peakFraction else 0.34
	if t <= peak then
		local u = t / peak
		local remain = 1 - u
		return 1 - remain * remain * remain
	end
	local u = (t - peak) / (1 - peak)
	local damp = math.exp(-decay * u)
	local wave = math.cos(u * math.pi * 1.5)
	local value = damp * wave
	if not isFinite(value) then
		return 0
	end
	return value
end

local function samplePose(stage: ReactionStage, elapsedSec: number, durationSec: number): DummyPoseSample
	if not isFinite(durationSec) or durationSec <= 0 or not isFinite(elapsedSec) or elapsedSec <= 0 then
		return zeroPose()
	end
	local t = elapsedSec / durationSec
	if t >= 1 then
		return zeroPose()
	end
	if stage == 1 then
		local envelope = spinEnvelope(t, SPIN_PEAK_FRACTION, 2.4)
		local yaw = SPIN_YAW_DEG * envelope
		local flare = ARM_FLARE_DEG * envelope
		return {
			lowerTorso = euler(0, yaw, 0),
			upperTorso = euler(0, yaw, 0),
			head = euler(0, yaw * 0.35, 0),
			leftUpperArm = euler(-16 * envelope, 0, flare),
			rightUpperArm = euler(-16 * envelope, 0, -flare),
		}
	elseif stage == 2 then
		local envelope = spinEnvelope(t, SPIN_PEAK_FRACTION, 2.4)
		local yaw = -SPIN_YAW_DEG * envelope
		local lagged = spinEnvelope(math.max(0, t - 0.14), SPIN_PEAK_FRACTION, 2.4)
		local flare = ARM_FLARE_DEG * envelope
		return {
			lowerTorso = euler(0, yaw, 0),
			upperTorso = euler(0, yaw, 0),
			head = euler(8 * lagged, -SPIN_YAW_DEG * lagged * 0.55, 0),
			leftUpperArm = euler(-12 * envelope, 0, -flare),
			rightUpperArm = euler(-12 * envelope, 0, flare),
		}
	end
	local envelope = spinEnvelope(t, STAGGER_PEAK_FRACTION, 5.5)
	local throwPitch = -ARM_THROW_PITCH_DEG * envelope
	return {
		lowerTorso = euler(-8 * envelope, 140 * envelope, 0),
		upperTorso = euler(-STAGGER_PITCH_DEG * envelope, SPIN_YAW_DEG * envelope, 0),
		head = euler(-22 * envelope, 80 * envelope, 0),
		leftUpperArm = euler(throwPitch, 0, 28 * envelope),
		rightUpperArm = euler(throwPitch, 0, -28 * envelope),
	}
end

function DummyReactionRules.createState(): ReactionState
	return {
		nextStage = 1,
		activeStage = nil,
		elapsedSec = 0,
		durationSec = 0,
	}
end

function DummyReactionRules.triggerHit(state: ReactionState): ReactionState
	local stage = asStage(if state ~= nil and state.nextStage ~= nil then state.nextStage else 1)
	local duration = STAGE_DURATION[stage] or 0.55
	return {
		nextStage = asStage((stage % 3) + 1),
		activeStage = stage,
		elapsedSec = 0,
		durationSec = duration,
	}
end

function DummyReactionRules.step(state: ReactionState, dt: number): (ReactionState, DummyPoseSample)
	local current = if state ~= nil then state else DummyReactionRules.createState()
	local active = current.activeStage
	if active ~= 1 and active ~= 2 and active ~= 3 then
		return {
			nextStage = asStage(if current.nextStage ~= nil then current.nextStage else 1),
			activeStage = nil,
			elapsedSec = 0,
			durationSec = 0,
		},
			zeroPose()
	end
	local duration = current.durationSec
	if not isFinite(duration) or duration <= 0 then
		duration = STAGE_DURATION[active] or 0.55
	end
	local elapsed = if isFinite(current.elapsedSec) and current.elapsedSec > 0 then current.elapsedSec else 0
	elapsed += safeDt(dt)
	if elapsed >= duration then
		return {
			nextStage = asStage(current.nextStage),
			activeStage = nil,
			elapsedSec = 0,
			durationSec = 0,
		},
			zeroPose()
	end
	return {
		nextStage = asStage(current.nextStage),
		activeStage = active,
		elapsedSec = elapsed,
		durationSec = duration,
	},
		samplePose(active, elapsed, duration)
end

return DummyReactionRules
