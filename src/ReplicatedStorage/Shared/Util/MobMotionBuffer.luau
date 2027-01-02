--!strict
-- Bounded client snapshot history for field-mob motion.
-- Pure Luau: no Roblox globals. Callers own the tables they pass in.

local MobMotionBuffer = {}

export type MobVisualState = "Dead" | "Idle" | "Chase" | "Attack"

export type Sample = {
	time: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
	attackSeq: number?,
	attackObservedAt: number?,
}

export type History = {
	revision: number,
	samples: { Sample },
}

export type SampledPose = {
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
	attackSeq: number,
	attackObservedAt: number?,
}

MobMotionBuffer.MAX_HISTORY_SAMPLES = 8
MobMotionBuffer.DEFAULT_INTERP_DELAY_SEC = 0.12
MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC = 0.15
MobMotionBuffer.MAX_VELOCITY_SAMPLE_GAP_SEC = 0.35
MobMotionBuffer.WALK_START_SPEED = 1.0
MobMotionBuffer.WALK_KEEP_SPEED = 0.5

local PI = math.pi
local TWO_PI = PI * 2

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function cleanState(state: MobVisualState): MobVisualState
	if state == "Idle" or state == "Chase" or state == "Attack" or state == "Dead" then
		return state
	end
	return "Dead"
end

local function attackSeqOf(sample: Sample): number
	local seq = sample.attackSeq
	if seq == nil or not isFinite(seq) then
		return 0
	end
	return math.clamp(math.floor(seq), 0, 255)
end

local function copySample(sample: Sample): Sample
	return {
		time = sample.time,
		x = sample.x,
		y = sample.y,
		z = sample.z,
		yawRad = sample.yawRad,
		hpRatio = sample.hpRatio,
		state = sample.state,
		attackSeq = attackSeqOf(sample),
		attackObservedAt = sample.attackObservedAt,
	}
end

local function copyHistory(history: History): History
	local samples: { Sample } = {}
	for _, sample in history.samples do
		table.insert(samples, copySample(sample))
	end
	return {
		revision = history.revision,
		samples = samples,
	}
end

local function emptyHistory(): History
	return {
		revision = 0,
		samples = {},
	}
end

local function poseOf(sample: Sample): SampledPose
	return {
		x = sample.x,
		y = sample.y,
		z = sample.z,
		yawRad = sample.yawRad,
		hpRatio = sample.hpRatio,
		state = sample.state,
		attackSeq = attackSeqOf(sample),
		attackObservedAt = sample.attackObservedAt,
	}
end

local function wrapDelta(delta: number): number
	local wrapped = (delta + PI) % TWO_PI - PI
	if wrapped <= -PI then
		return PI
	end
	return wrapped
end

function MobMotionBuffer.lerpAngle(fromRad: number, toRad: number, alpha: number): number
	if not isFinite(fromRad) or not isFinite(toRad) or not isFinite(alpha) then
		return 0
	end
	local t = math.clamp(alpha, 0, 1)
	return fromRad + wrapDelta(toRad - fromRad) * t
end

function MobMotionBuffer.push(
	history: History?,
	revision: number,
	sampleTime: number,
	x: number,
	y: number,
	z: number,
	yawRad: number,
	hpRatio: number,
	state: MobVisualState,
	attackSeq: number?
): (History, boolean)
	if not isFinite(revision) or not isFinite(sampleTime) then
		if history == nil then
			return emptyHistory(), false
		end
		return copyHistory(history), false
	end
	if history ~= nil and revision < history.revision then
		return copyHistory(history), false
	end

	local latest = if history ~= nil then history.samples[#history.samples] else nil
	local respawn = latest ~= nil and latest.state == "Dead" and state ~= "Dead"
	local reset = history == nil or revision > history.revision or respawn
	if not reset and history ~= nil and latest ~= nil and sampleTime <= latest.time then
		return copyHistory(history), false
	end

	local nextHistory: History = if reset or history == nil
		then {
			revision = revision,
			samples = {},
		}
		else copyHistory(history :: History)
	local seq = if attackSeq ~= nil and isFinite(attackSeq) then math.clamp(math.floor(attackSeq), 0, 255) else 0
	local observed: number? = nil
	if state == "Attack" then
		observed = sampleTime
		if not reset and latest and latest.state == "Attack" and attackSeqOf(latest) == seq then
			observed = latest.attackObservedAt or latest.time
		end
	end
	table.insert(nextHistory.samples, {
		time = sampleTime,
		x = if isFinite(x) then x else 0,
		y = if isFinite(y) then y else 0,
		z = if isFinite(z) then z else 0,
		yawRad = if isFinite(yawRad) then yawRad else 0,
		hpRatio = if isFinite(hpRatio) then math.clamp(hpRatio, 0, 1) else 0,
		state = cleanState(state),
		attackSeq = seq,
		attackObservedAt = observed,
	})
	while #nextHistory.samples > MobMotionBuffer.MAX_HISTORY_SAMPLES do
		table.remove(nextHistory.samples, 1)
	end
	return nextHistory, reset
end

function MobMotionBuffer.sample(history: History?, renderTime: number, maxExtrapolationSec: number?): SampledPose?
	if history == nil or #history.samples == 0 or not isFinite(renderTime) then
		return nil
	end

	local samples = history.samples
	if renderTime <= samples[1].time then
		return poseOf(samples[1])
	end

	for index = 2, #samples do
		local right = samples[index]
		local left = samples[index - 1]
		if renderTime <= right.time then
			if right.state == "Dead" then
				return poseOf(right)
			end
			local span = right.time - left.time
			local alpha = 0
			if span > 0 then
				alpha = math.clamp((renderTime - left.time) / span, 0, 1)
			end
			return {
				x = left.x + (right.x - left.x) * alpha,
				y = left.y + (right.y - left.y) * alpha,
				z = left.z + (right.z - left.z) * alpha,
				yawRad = MobMotionBuffer.lerpAngle(left.yawRad, right.yawRad, alpha),
				hpRatio = left.hpRatio + (right.hpRatio - left.hpRatio) * alpha,
				state = right.state,
				attackSeq = attackSeqOf(right),
				attackObservedAt = right.attackObservedAt,
			}
		end
	end

	local latest = samples[#samples]
	if latest.state == "Dead" or #samples < 2 then
		return poseOf(latest)
	end
	local previous = samples[#samples - 1]
	local dt = latest.time - previous.time
	if dt <= 0 or dt > MobMotionBuffer.MAX_VELOCITY_SAMPLE_GAP_SEC or previous.state == "Dead" then
		return poseOf(latest)
	end

	local maxExtrap = MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC
	if maxExtrapolationSec ~= nil then
		maxExtrap = if isFinite(maxExtrapolationSec) then math.max(0, maxExtrapolationSec) else 0
	end
	local duration = math.clamp(renderTime - latest.time, 0, maxExtrap)
	local scale = duration / dt
	return {
		x = latest.x + (latest.x - previous.x) * scale,
		y = latest.y + (latest.y - previous.y) * scale,
		z = latest.z + (latest.z - previous.z) * scale,
		yawRad = latest.yawRad,
		hpRatio = latest.hpRatio,
		state = latest.state,
		attackSeq = attackSeqOf(latest),
		attackObservedAt = latest.attackObservedAt,
	}
end

function MobMotionBuffer.isWalking(history: History, renderTime: number, wasWalking: boolean): boolean
	if history == nil or not isFinite(renderTime) then
		return false
	end
	local samples = history.samples
	local count = #samples
	if count < 2 then
		return false
	end

	local latest = samples[count]
	if latest.state == "Dead" then
		return false
	end

	local left: Sample? = nil
	local right: Sample? = nil
	if renderTime > latest.time then
		if renderTime - latest.time > MobMotionBuffer.DEFAULT_MAX_EXTRAPOLATION_SEC then
			return false
		end
		left = samples[count - 1]
		right = latest
	else
		for index = 2, count do
			local candidateLeft = samples[index - 1]
			local candidateRight = samples[index]
			if candidateLeft.time <= renderTime and renderTime <= candidateRight.time then
				left = candidateLeft
				right = candidateRight
			end
		end
	end
	if left == nil or right == nil then
		return false
	end
	if left.state == "Dead" or right.state == "Dead" then
		return false
	end

	local dt = right.time - left.time
	if not isFinite(dt) or dt <= 0 or dt > MobMotionBuffer.MAX_VELOCITY_SAMPLE_GAP_SEC then
		return false
	end
	if not isFinite(left.x) or not isFinite(left.z) or not isFinite(right.x) or not isFinite(right.z) then
		return false
	end

	local dx = right.x - left.x
	local dz = right.z - left.z
	local speedSq = (dx * dx + dz * dz) / (dt * dt)
	if not isFinite(speedSq) then
		return false
	end
	if wasWalking == true then
		local keep = MobMotionBuffer.WALK_KEEP_SPEED
		return speedSq > keep * keep
	end
	local start = MobMotionBuffer.WALK_START_SPEED
	return speedSq >= start * start
end

-- Repeated packets must not restart the warning window.
function MobMotionBuffer.inWindup(pose: SampledPose, serverNow: number, hitTimingSec: number): boolean
	local start = pose.attackObservedAt
	return pose.state == "Attack"
		and start ~= nil
		and isFinite(hitTimingSec)
		and serverNow >= start
		and serverNow < start + hitTimingSec
end

return MobMotionBuffer
