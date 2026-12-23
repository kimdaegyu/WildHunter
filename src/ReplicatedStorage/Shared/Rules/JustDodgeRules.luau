--!strict
-- Precision Just Dodge: DodgeRoll-only gauge reward, Blockable vuln refresh, Jump-ring evasion.
-- Zero Roblox engine globals.

local loadModule = require :: any
local BossPatternStageRules = if script
	then require((script.Parent :: any).BossPatternStageRules)
	else loadModule("./BossPatternStageRules")

local JustDodgeRules = {}

JustDodgeRules.JUST_DODGE_GAUGE_BONUS = 15
JustDodgeRules.BLOCKABLE_VULN_MULT = 1.10
JustDodgeRules.BLOCKABLE_VULN_DURATION_SEC = 3.0
JustDodgeRules.GROGGY_DAMAGE_MULT = 1.25
JustDodgeRules.MAX_VULN_AND_GROGGY_MULT = 1.375

export type IFrameSource = "None" | "DodgeRoll" | "Wakeup" | "Cheat"

export type JustDodgeInput = {
	defenseTag: BossPatternStageRules.DefenseTag,
	iframeSource: IFrameSource,
	dodgeSerial: number?,
	lastRewardedDodgeSerial: number?,
	currentGauge: number,
	gaugeMax: number,
}

export type JustDodgeResult = {
	evaded: boolean,
	triggeredJustDodge: boolean,
	gaugeGain: number,
	nextGauge: number,
	nextLastRewardedDodgeSerial: number?,
	triggerBlockableVuln: boolean,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function sanitizeTime(value: number): number
	if not isFiniteNumber(value) then
		return 0
	end
	return value
end

local function clampGauge(currentGauge: number, gaugeMax: number): (number, number)
	local maxGauge = if isFiniteNumber(gaugeMax) and gaugeMax > 0 then gaugeMax else 0
	local current = if isFiniteNumber(currentGauge) then currentGauge else 0
	if current < 0 then
		current = 0
	end
	if current > maxGauge then
		current = maxGauge
	end
	return current, maxGauge
end

function JustDodgeRules.canEvadeBySource(
	defenseTag: BossPatternStageRules.DefenseTag,
	iframeSource: IFrameSource
): boolean
	if iframeSource == "None" then
		return false
	end
	if iframeSource == "Cheat" or iframeSource == "Wakeup" then
		return true
	end
	if iframeSource == "DodgeRoll" then
		return defenseTag ~= "Jump"
	end
	return false
end

function JustDodgeRules.evaluateJustDodge(input: JustDodgeInput): JustDodgeResult
	local clampedCurrent = clampGauge(input.currentGauge, input.gaugeMax)
	local evaded = JustDodgeRules.canEvadeBySource(input.defenseTag, input.iframeSource)
	local triggeredJustDodge = evaded and input.iframeSource == "DodgeRoll" and input.defenseTag ~= "Jump"
	if not triggeredJustDodge then
		return {
			evaded = evaded,
			triggeredJustDodge = false,
			gaugeGain = 0,
			nextGauge = clampedCurrent,
			nextLastRewardedDodgeSerial = input.lastRewardedDodgeSerial,
			triggerBlockableVuln = false,
		}
	end

	if input.dodgeSerial ~= nil and input.lastRewardedDodgeSerial == input.dodgeSerial then
		return {
			evaded = true,
			triggeredJustDodge = true,
			gaugeGain = 0,
			nextGauge = clampedCurrent,
			nextLastRewardedDodgeSerial = input.lastRewardedDodgeSerial,
			triggerBlockableVuln = false,
		}
	end

	local _, gaugeMax = clampGauge(input.currentGauge, input.gaugeMax)
	local nextGauge = math.min(gaugeMax, clampedCurrent + JustDodgeRules.JUST_DODGE_GAUGE_BONUS)
	return {
		evaded = true,
		triggeredJustDodge = true,
		gaugeGain = nextGauge - clampedCurrent,
		nextGauge = nextGauge,
		nextLastRewardedDodgeSerial = input.dodgeSerial,
		triggerBlockableVuln = input.defenseTag == "Blockable",
	}
end

function JustDodgeRules.refreshBossVulnWindow(currentUntil: number, now: number, triggered: boolean): number
	local sanitizedCurrentUntil = sanitizeTime(currentUntil)
	if triggered ~= true then
		return sanitizedCurrentUntil
	end
	local sanitizedNow = sanitizeTime(now)
	return math.max(sanitizedCurrentUntil, sanitizedNow + JustDodgeRules.BLOCKABLE_VULN_DURATION_SEC)
end

function JustDodgeRules.resolveBossDamageMult(bossVulnUntil: number, now: number, isGroggyExpose: boolean): number
	local vulnUntil = sanitizeTime(bossVulnUntil)
	local sanitizedNow = sanitizeTime(now)
	local vulnMult = if isFiniteNumber(now) and sanitizedNow < vulnUntil
		then JustDodgeRules.BLOCKABLE_VULN_MULT
		else 1.0
	local groggyMult = if isGroggyExpose == true then JustDodgeRules.GROGGY_DAMAGE_MULT else 1.0
	return math.min(JustDodgeRules.MAX_VULN_AND_GROGGY_MULT, vulnMult * groggyMult)
end

return JustDodgeRules
