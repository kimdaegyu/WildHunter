--!strict
-- Pure Dual Monetization rules:
-- 1) 5-tier Permanent Step-Up EXP Gamepass (3..599 R$, 2x..32x)
-- 2) 30-Day Personal Monthly Boost DevProduct (299 R$, 2x EXP + 2x Elite/Boss gear & material drops, wall-clock stackable)
-- 3) Bounded idempotent receipt ledger for ProcessReceipt safety.
-- 100% pure Luau (zero Roblox engine globals).

local loadModule = require :: any
local MonetizationConfig = if script
	then require((script.Parent.Parent :: any).Config.MonetizationConfig)
	else loadModule("../Config/MonetizationConfig")

local MonetizationRules = {}

export type StepUpTier = {
	tier: number,
	totalMult: number,
	priceRobux: number,
	gamePassId: number,
}

local SECONDS_PER_DAY = 86400
local MAX_STEP_UP_TIER = 5
local DEFAULT_DURATION_DAYS = 30
local DEFAULT_MAX_RECEIPTS = 100

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function clampTier(tier: any): number
	if not isFinite(tier) then
		return 0
	end
	return math.clamp(math.floor(tier), 0, MAX_STEP_UP_TIER)
end

local function cloneTier(entry: StepUpTier): StepUpTier
	return {
		tier = entry.tier,
		totalMult = entry.totalMult,
		priceRobux = entry.priceRobux,
		gamePassId = entry.gamePassId,
	}
end

function MonetizationRules.getStepUpTiers(): { StepUpTier }
	local copy: { StepUpTier } = {}
	for _, entry in ipairs(MonetizationConfig.StepUpTiers) do
		table.insert(copy, cloneTier(entry))
	end
	return copy
end

function MonetizationRules.getNextStepUpTier(currentTier: number): StepUpTier?
	local clamped = clampTier(currentTier)
	if clamped >= MAX_STEP_UP_TIER then
		return nil
	end
	local nextIndex = clamped + 1
	local entry = MonetizationConfig.StepUpTiers[nextIndex]
	if entry == nil then
		return nil
	end
	return cloneTier(entry)
end

function MonetizationRules.getStepUpMultiplier(currentTier: number): number
	local clamped = clampTier(currentTier)
	if clamped <= 0 then
		return 1
	end
	return 2 ^ clamped
end

function MonetizationRules.isMonthlyBoostActive(expiresAt: number, nowSec: number): boolean
	if not isFinite(expiresAt) or not isFinite(nowSec) then
		return false
	end
	return expiresAt > nowSec
end

function MonetizationRules.getMonthlyBoostRemainingDays(expiresAt: number, nowSec: number): number
	if not MonetizationRules.isMonthlyBoostActive(expiresAt, nowSec) then
		return 0
	end
	local remainingSec = expiresAt - nowSec
	if not isFinite(remainingSec) or remainingSec <= 0 then
		return 0
	end
	return math.max(1, math.ceil(remainingSec / SECONDS_PER_DAY))
end

function MonetizationRules.extendMonthlyBoost(currentExpiresAt: number, nowSec: number, durationDays: number?): number
	local now = if isFinite(nowSec) and nowSec > 0 then math.floor(nowSec) else 0
	local current = if isFinite(currentExpiresAt) and currentExpiresAt > 0 then math.floor(currentExpiresAt) else 0
	local days = DEFAULT_DURATION_DAYS
	if isFinite(durationDays) and (durationDays :: number) > 0 then
		days = math.floor(durationDays :: number)
	end
	local base = math.max(now, current)
	return base + days * SECONDS_PER_DAY
end

function MonetizationRules.getTotalExpMultiplier(expPassTier: number, monthlyExpiresAt: number, nowSec: number): number
	local stepMult = MonetizationRules.getStepUpMultiplier(expPassTier)
	local monthlyMult = if MonetizationRules.isMonthlyBoostActive(monthlyExpiresAt, nowSec) then 2 else 1
	return stepMult * monthlyMult
end

function MonetizationRules.getEliteBossDropMultiplier(monthlyExpiresAt: number, nowSec: number): number
	if MonetizationRules.isMonthlyBoostActive(monthlyExpiresAt, nowSec) then
		return 2
	end
	return 1
end

function MonetizationRules.recordReceiptIdempotent(
	ledger: { [string]: number },
	purchaseId: string,
	nowSec: number,
	maxEntries: number?
): (boolean, { [string]: number })
	local nextLedger: { [string]: number } = {}
	if type(ledger) == "table" then
		for key, value in pairs(ledger) do
			if type(key) == "string" and key ~= "" and isFinite(value) and value >= 0 then
				nextLedger[key] = value
			end
		end
	end

	if type(purchaseId) ~= "string" or purchaseId == "" then
		return false, nextLedger
	end
	if nextLedger[purchaseId] ~= nil then
		return false, nextLedger
	end

	local stamp = if isFinite(nowSec) and nowSec >= 0 then math.floor(nowSec) else 0
	nextLedger[purchaseId] = stamp

	local cap = DEFAULT_MAX_RECEIPTS
	if isFinite(maxEntries) and (maxEntries :: number) >= 1 then
		cap = math.floor(maxEntries :: number)
	end

	type LedgerEntry = { id: string, processedAt: number }
	local entries: { LedgerEntry } = {}
	for id, processedAt in pairs(nextLedger) do
		table.insert(entries, { id = id, processedAt = processedAt })
	end
	if #entries > cap then
		table.sort(entries, function(a: LedgerEntry, b: LedgerEntry): boolean
			if a.processedAt ~= b.processedAt then
				return a.processedAt < b.processedAt
			end
			return a.id < b.id
		end)
		local toRemove = #entries - cap
		local removed = 0
		for _, entry in ipairs(entries) do
			if removed >= toRemove then
				break
			end
			if entry.id ~= purchaseId then
				nextLedger[entry.id] = nil
				removed += 1
			end
		end
	end

	return true, nextLedger
end

return MonetizationRules
