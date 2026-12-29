--!strict
-- Pure UI motion rules: ref-counted modal blur, hover/press scale, and sheen/SFX cooldowns.
-- Callers inject clocks. Zero Roblox engine globals.

local loadModule = require :: any
local UIThemeTokens = if script
	then require((script.Parent.Parent :: any).Config.UIThemeTokens)
	else loadModule("../Config/UIThemeTokens")

local UiMotionRules = {}

export type BlurLedger = {
	owners: { [string]: boolean },
	count: number,
}

export type InteractiveState = {
	enabled: boolean,
	hovered: boolean,
	pressed: boolean,
	reducedVfx: boolean?,
}

local REDUCED_PRESS_SCALE = 0.97

local function isFiniteNumber(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function isUsableOwnerId(ownerId: string): boolean
	return type(ownerId) == "string" and ownerId ~= ""
end

function UiMotionRules.createBlurLedger(): BlurLedger
	return {
		owners = {},
		count = 0,
	}
end

function UiMotionRules.setBlurOwner(ledger: BlurLedger, ownerId: string, active: boolean): boolean
	if not isUsableOwnerId(ownerId) then
		return false
	end

	local wasActive = ledger.owners[ownerId] == true
	local previousCount = ledger.count

	if active == true then
		if wasActive then
			return false
		end
		ledger.owners[ownerId] = true
		ledger.count += 1
	else
		if not wasActive then
			return false
		end
		ledger.owners[ownerId] = nil
		ledger.count -= 1
		if ledger.count < 0 then
			ledger.count = 0
		end
	end

	local nowActive = ledger.count > 0
	local previouslyActive = previousCount > 0
	return nowActive ~= previouslyActive
end

function UiMotionRules.clearBlurLedger(ledger: BlurLedger): boolean
	local wasActive = ledger.count > 0
	table.clear(ledger.owners)
	ledger.count = 0
	return wasActive
end

function UiMotionRules.computeBlurTarget(ledger: BlurLedger, reducedVfx: boolean): number
	if reducedVfx == true or ledger.count <= 0 then
		return 0
	end
	return UIThemeTokens.MOTION.blurSize
end

function UiMotionRules.computeInteractiveScale(state: InteractiveState): number
	if state.enabled ~= true then
		return 1.0
	end
	local reducedVfx = state.reducedVfx == true
	if state.pressed == true then
		if reducedVfx then
			return REDUCED_PRESS_SCALE
		end
		return UIThemeTokens.MOTION.pressScale
	end
	if state.hovered == true then
		if reducedVfx then
			return 1.0
		end
		return UIThemeTokens.MOTION.hoverScale
	end
	return 1.0
end

function UiMotionRules.canTriggerCooldown(lastTriggeredAt: number?, nowSec: number, cooldownSec: number): boolean
	if type(nowSec) ~= "number" or not isFiniteNumber(nowSec) then
		return false
	end
	if type(cooldownSec) ~= "number" or not isFiniteNumber(cooldownSec) then
		return false
	end
	if lastTriggeredAt == nil then
		return true
	end
	if type(lastTriggeredAt) ~= "number" or not isFiniteNumber(lastTriggeredAt) then
		return false
	end
	if nowSec < lastTriggeredAt then
		return true
	end
	local cooldown = if cooldownSec < 0 then 0 else cooldownSec
	return nowSec - lastTriggeredAt >= cooldown
end

return UiMotionRules
