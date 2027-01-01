--!strict
local CagePlaceCutsceneRules = {}

export type PlaceCutscenePhase = "Approach" | "FlyIn" | "Impact" | "Settle" | "Done"

export type PlaceCutsceneConfig = {
	durationSec: number,
	approachEndU: number,
	flyInEndU: number,
	impactEndU: number,
	failsafePadSec: number,
}

export type PlaceCutsceneSample = {
	phase: PlaceCutscenePhase,
	u: number,
	letterboxAlpha: number,
	cameraBlendIn: number,
	cameraFov: number,
	padRingAlpha: number,
	cageVisible: boolean,
	flyAlpha: number,
	flyArcHeightStuds: number,
	cageSpinDeg: number,
	cageScaleX: number,
	cageScaleY: number,
	cageHopStuds: number,
	cageRollDeg: number,
	cageGlowAlpha: number,
	landed: boolean,
	tamingActive: boolean,
	bannerAlpha: number,
	done: boolean,
}

local function safe(x: number?, fallback: number): number
	return if type(x) == "number" and x == x and math.abs(x) < math.huge then x else fallback
end
local function duration(x: number?): number
	return math.clamp(safe(x, 2.05), 1.4, 3.5)
end
function CagePlaceCutsceneRules.shouldPlayForAction(lastAction: string?): boolean
	return lastAction == "PlaceCarriedCage" or lastAction == "PlaceStarterEgg"
end
function CagePlaceCutsceneRules.defaultConfig(durationOverrideSec: number?): PlaceCutsceneConfig
	return {
		durationSec = duration(durationOverrideSec),
		approachEndU = 0.14,
		flyInEndU = 0.48,
		impactEndU = 0.78,
		failsafePadSec = 1.25,
	}
end
function CagePlaceCutsceneRules.computeWatchdogSeconds(config: PlaceCutsceneConfig): number
	return duration(config.durationSec) + math.max(0.1, safe(config.failsafePadSec, 1.25))
end
local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end
function CagePlaceCutsceneRules.evaluate(
	elapsedSec: number,
	config: PlaceCutsceneConfig,
	gradeId: number?
): PlaceCutsceneSample
	local a = math.clamp(safe(config.approachEndU, 0.14), 0.01, 0.97)
	local b = math.clamp(safe(config.flyInEndU, 0.48), a + 0.01, 0.98)
	local c = math.clamp(safe(config.impactEndU, 0.78), b + 0.01, 0.99)
	local seconds = duration(config.durationSec)
	local elapsed = safe(elapsedSec, 0)
	local u = math.clamp(elapsed / seconds, 0, 1)
	local landed = elapsed >= b * seconds
	local visible = elapsed >= a * seconds
	local phase: PlaceCutscenePhase = if u >= 1
		then "Done"
		elseif elapsed >= c * seconds then "Settle"
		elseif landed then "Impact"
		elseif visible then "FlyIn"
		else "Approach"
	local approach = math.min(1, u / a)
	local fly = if landed then 1 else math.clamp((u - a) / (b - a), 0, 1)
	local impact = if phase == "Settle" or phase == "Done" then 1 else math.clamp((u - b) / (c - b), 0, 1)
	local settle = smooth((u - c) / (1 - c))
	local rebound = math.min(1, impact * 3.75)
	local squash = if not landed
		then 0
		elseif rebound < 0.5 then 0.22 - 0.32 * smooth(2 * rebound)
		else -0.1 * (1 - smooth(2 * rebound - 1))
	local surge = if safe(gradeId, 1) >= 4 then 1 else 0.75
	local fov = if landed
		then 62 - 6 * smooth(impact * 2) + 14 * settle
		else 70 - 12 * smooth(approach) - 4 * smooth(fly)
	return {
		phase = phase,
		u = u,
		done = u >= 1,
		letterboxAlpha = smooth(approach) * (1 - settle),
		cameraBlendIn = (1 - (1 - approach) ^ 3) * (1 - settle),
		cameraFov = fov,
		padRingAlpha = smooth(approach) * (0.8 + 0.2 * math.cos(10 * math.pi * u)) * (1 - smooth(impact * 1.6)),
		cageVisible = visible,
		flyAlpha = fly,
		flyArcHeightStuds = 44 * fly * (1 - fly),
		cageSpinDeg = 360 * (1 - fly) ^ 2,
		cageScaleX = 1 + squash,
		cageScaleY = 1 - squash,
		cageHopStuds = 1.8 * rebound * (1 - rebound),
		cageRollDeg = 10 * math.sin(impact * 6 * math.pi) * (1 - impact) ^ 2,
		cageGlowAlpha = if landed then 0.55 + (surge - 0.55) * (1 - smooth(impact * 1.5)) else 0,
		landed = landed,
		tamingActive = u >= b + (c - b) * 4 / 15,
		bannerAlpha = smooth((impact - 4 / 15) * 4) * (1 - settle),
	}
end
return CagePlaceCutsceneRules
