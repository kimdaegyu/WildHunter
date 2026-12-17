--!strict
-- Capture Cage hatch cutscene timeline.
-- 100% pure Luau: no Roblox globals. Elapsed time and config are arguments.

local CageHatchCutsceneRules = {}

export type CutscenePhase = "Approach" | "Wobble" | "PopReveal" | "Settle" | "Done"

export type CutsceneConfig = {
	durationSec: number,
	approachEndU: number,
	wobbleEndU: number,
	revealEndU: number,
	failsafePadSec: number,
}

export type CutsceneSample = {
	phase: CutscenePhase,
	u: number,
	letterboxAlpha: number,
	cameraBlendIn: number,
	cameraFov: number,
	cageVisible: boolean,
	cageRollDeg: number,
	cageHopStuds: number,
	cageScale: number,
	cageGlowAlpha: number,
	beastVisible: boolean,
	beastScale: number,
	beastHopStuds: number,
	bannerAlpha: number,
	wobbleBeatIndex: number,
	popped: boolean,
	done: boolean,
}

local DEFAULT_DURATION = 2.25
local MIN_DURATION = 1.5
local MAX_DURATION = 4
local DEFAULT_APPROACH = 0.155
local DEFAULT_WOBBLE = 0.533
local DEFAULT_REVEAL = 0.778
local DEFAULT_PAD = 1.25
local BEAT_SPLIT_A = 0.32
local BEAT_SPLIT_B = 0.65
local BANNER_IN_U = 0.57
local BANNER_HOLD_U = 0.64
-- Stronger than the stock 1.70158 so beastScale peaks near 1.15, then settles at 1.
local BACK_OVERSHOOT = 2.2337
local BOUNDARY_SNAP_SEC = 1e-4

local function finite(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value >= math.huge or value <= -math.huge then
		return fallback
	end
	return value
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

local function easeOutBack(t: number): number
	local x = math.clamp(t, 0, 1)
	local c1 = BACK_OVERSHOOT
	local c3 = c1 + 1
	return 1 + c3 * ((x - 1) ^ 3) + c1 * ((x - 1) ^ 2)
end

local function sanitize(config: CutsceneConfig?): CutsceneConfig
	local duration = DEFAULT_DURATION
	local approach = DEFAULT_APPROACH
	local wobble = DEFAULT_WOBBLE
	local reveal = DEFAULT_REVEAL
	local pad = DEFAULT_PAD
	if config ~= nil then
		duration = finite(config.durationSec, DEFAULT_DURATION)
		approach = finite(config.approachEndU, DEFAULT_APPROACH)
		wobble = finite(config.wobbleEndU, DEFAULT_WOBBLE)
		reveal = finite(config.revealEndU, DEFAULT_REVEAL)
		pad = finite(config.failsafePadSec, DEFAULT_PAD)
	end
	duration = math.clamp(duration, MIN_DURATION, MAX_DURATION)
	if not (approach > 0 and approach < wobble and wobble < reveal and reveal < 1) then
		approach = DEFAULT_APPROACH
		wobble = DEFAULT_WOBBLE
		reveal = DEFAULT_REVEAL
	end
	if pad <= 0 then
		pad = DEFAULT_PAD
	end
	return {
		durationSec = duration,
		approachEndU = approach,
		wobbleEndU = wobble,
		revealEndU = reveal,
		failsafePadSec = pad,
	}
end

local function gradeRank(gradeId: number?): number
	local grade = finite(gradeId, 1)
	if grade < 1 or grade > 5 then
		return 1
	end
	return math.floor(grade)
end

local function snapU(elapsed: number, duration: number, config: CutsceneConfig): number
	if math.abs(elapsed - duration) <= BOUNDARY_SNAP_SEC or elapsed >= duration then
		return 1
	end
	local marks = { config.approachEndU, config.wobbleEndU, config.revealEndU }
	for _, mark in marks do
		if math.abs(elapsed - mark * duration) <= BOUNDARY_SNAP_SEC then
			return mark
		end
	end
	return math.clamp(elapsed / duration, 0, 1)
end

local function phaseFor(u: number, config: CutsceneConfig): CutscenePhase
	if u >= 1 then
		return "Done"
	elseif u >= config.revealEndU then
		return "Settle"
	elseif u >= config.wobbleEndU then
		return "PopReveal"
	elseif u >= config.approachEndU then
		return "Wobble"
	end
	return "Approach"
end

local function beatIndex(w: number): number
	if w < BEAT_SPLIT_A then
		return 1
	elseif w < BEAT_SPLIT_B then
		return 2
	end
	return 3
end

local function beatLocal(w: number, index: number): number
	if index <= 1 then
		return math.clamp(w / BEAT_SPLIT_A, 0, 1)
	elseif index == 2 then
		return math.clamp((w - BEAT_SPLIT_A) / (BEAT_SPLIT_B - BEAT_SPLIT_A), 0, 1)
	end
	return math.clamp((w - BEAT_SPLIT_B) / (1 - BEAT_SPLIT_B), 0, 1)
end

local function letterboxAlpha(u: number, config: CutsceneConfig): number
	if u <= 0 or u >= 1 then
		return 0
	elseif u < config.approachEndU then
		return smoothstep(u / config.approachEndU)
	elseif u < config.revealEndU then
		return 1
	end
	local settle = (u - config.revealEndU) / (1 - config.revealEndU)
	return 1 - smoothstep(settle)
end

local function cameraBlend(u: number, config: CutsceneConfig): number
	if u <= 0 or u >= 1 then
		return 0
	elseif u < config.approachEndU then
		return cubicOut(u / config.approachEndU)
	elseif u < config.revealEndU then
		return 1
	end
	local settle = (u - config.revealEndU) / (1 - config.revealEndU)
	return 1 - smoothstep(settle)
end

local function revealFov(t: number): number
	if t < 0.28 then
		return lerp(50, 64, cubicOut(t / 0.28))
	end
	return lerp(64, 58, smoothstep((t - 0.28) / 0.72))
end

local function cameraFov(u: number, config: CutsceneConfig, phase: CutscenePhase, w: number): number
	if u <= 0 or u >= 1 then
		return 70
	elseif u < config.approachEndU then
		return lerp(70, 56, cubicOut(u / config.approachEndU))
	elseif phase == "Wobble" then
		local index = beatIndex(w)
		if index <= 1 then
			return 56
		elseif index == 2 then
			return lerp(56, 50, smoothstep(beatLocal(w, 2)))
		end
		return 50
	elseif phase == "PopReveal" then
		local span = config.revealEndU - config.wobbleEndU
		local t = math.clamp((u - config.wobbleEndU) / span, 0, 1)
		return revealFov(t)
	end
	local settle = (u - config.revealEndU) / (1 - config.revealEndU)
	return lerp(58, 70, smoothstep(settle))
end

local function bannerAlpha(u: number, config: CutsceneConfig): number
	if u < BANNER_IN_U or u >= 1 then
		return 0
	elseif u < config.revealEndU then
		local fadeEnd = math.min(BANNER_HOLD_U, config.revealEndU)
		if u < fadeEnd then
			return smoothstep((u - BANNER_IN_U) / math.max(1e-4, fadeEnd - BANNER_IN_U))
		end
		return 1
	end
	local settle = (u - config.revealEndU) / (1 - config.revealEndU)
	return 1 - smoothstep(settle)
end

function CageHatchCutsceneRules.defaultConfig(durationOverrideSec: number?): CutsceneConfig
	local duration = DEFAULT_DURATION
	if durationOverrideSec ~= nil then
		duration = finite(durationOverrideSec, DEFAULT_DURATION)
	end
	return sanitize({
		durationSec = duration,
		approachEndU = DEFAULT_APPROACH,
		wobbleEndU = DEFAULT_WOBBLE,
		revealEndU = DEFAULT_REVEAL,
		failsafePadSec = DEFAULT_PAD,
	})
end

function CageHatchCutsceneRules.computeWatchdogSeconds(config: CutsceneConfig): number
	local safe = sanitize(config)
	return safe.durationSec + safe.failsafePadSec
end

function CageHatchCutsceneRules.evaluate(elapsedSec: number, config: CutsceneConfig, gradeId: number?): CutsceneSample
	local safe = sanitize(config)
	local elapsed = finite(elapsedSec, 0)
	if elapsed < 0 then
		elapsed = 0
	end
	local u = snapU(elapsed, safe.durationSec, safe)
	local phase = phaseFor(u, safe)
	local highGrade = gradeRank(gradeId) >= 4
	local wobbleSpan = safe.wobbleEndU - safe.approachEndU
	local w = 0
	if phase == "Wobble" then
		w = math.clamp((u - safe.approachEndU) / wobbleSpan, 0, 1)
		local beatMarks = { 0, BEAT_SPLIT_A, BEAT_SPLIT_B, 1 }
		for _, mark in beatMarks do
			if math.abs(w - mark) <= 1e-4 then
				w = mark
				break
			end
		end
	end

	local roll = 0
	local hop = 0
	local scale = 1
	local glow = 0
	local beat = 0
	if phase == "Wobble" then
		beat = beatIndex(w)
		local t = beatLocal(w, beat)
		if beat == 1 then
			roll = math.sin(t * math.pi * 2) * 12
			hop = math.sin(t * math.pi) * 0.35
			glow = lerp(0.08, 0.28, t)
		elseif beat == 2 then
			roll = math.sin(t * math.pi * 3) * 20
			hop = math.sin(t * math.pi) * 0.65
			glow = if highGrade then lerp(0.4, 0.82, t) else lerp(0.28, 0.62, t)
		else
			roll = math.sin(t * math.pi * 8) * 26
			hop = math.abs(math.sin(t * math.pi * 8)) * 0.16
			scale = lerp(1, 1.16, smoothstep(t))
			glow = if highGrade then lerp(0.82, 1, smoothstep(t)) else lerp(0.62, 1, smoothstep(t))
		end
	end

	local revealSpan = safe.revealEndU - safe.wobbleEndU
	local revealT = math.clamp((u - safe.wobbleEndU) / revealSpan, 0, 1)
	local popped = u >= safe.wobbleEndU
	local beastScale = 0.05
	local beastHop = 0
	if popped and u < safe.revealEndU then
		beastScale = 0.05 + 0.95 * easeOutBack(revealT)
		beastHop = math.sin(revealT * math.pi) * 1.4
	elseif u >= safe.revealEndU then
		beastScale = 1
	end

	return {
		phase = phase,
		u = u,
		letterboxAlpha = math.clamp(letterboxAlpha(u, safe), 0, 1),
		cameraBlendIn = math.clamp(cameraBlend(u, safe), 0, 1),
		cameraFov = math.clamp(cameraFov(u, safe, phase, w), 50, 70),
		cageVisible = u < safe.wobbleEndU,
		cageRollDeg = math.clamp(roll, -26, 26),
		cageHopStuds = math.clamp(hop, 0, 0.65),
		cageScale = math.clamp(scale, 1, 1.16),
		cageGlowAlpha = math.clamp(glow, 0, 1),
		beastVisible = popped,
		beastScale = math.clamp(beastScale, 0.05, 1.16),
		beastHopStuds = math.clamp(beastHop, 0, 1.4),
		bannerAlpha = math.clamp(bannerAlpha(u, safe), 0, 1),
		wobbleBeatIndex = beat,
		popped = popped,
		done = u >= 1,
	}
end

return CageHatchCutsceneRules
