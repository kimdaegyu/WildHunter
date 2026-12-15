--!strict
-- Training-dummy weapon mastery. Each weapon has its own pool.
-- Transitions return a new state and do not mutate the caller's tables.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local MasteryRules = {}

export type WeaponType = "Greatsword" | "Hammer" | "DualBlades" | "Staff"

export type MasteryState = {
	dummyLevel: number,
	gold: number,
	masteryByWeapon: { [WeaponType]: number },
}

export type MasteryConfig = {
	damagePctPerPoint: number,
	dummyLevels: { [number]: { upgradeGoldCost: number, masteryPerHit: number } },
}

local WEAPON_TYPES: { [string]: boolean } = {
	Greatsword = true,
	Hammer = true,
	DualBlades = true,
	Staff = true,
}

local function safeMult(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

local function cloneState(state: MasteryState): MasteryState
	return {
		dummyLevel = state.dummyLevel,
		gold = state.gold,
		masteryByWeapon = table.clone(state.masteryByWeapon),
	}
end

function MasteryRules.isValidWeaponType(weaponType: string): boolean
	return type(weaponType) == "string" and WEAPON_TYPES[weaponType] == true
end

function MasteryRules.applyDummyHit(
	state: MasteryState,
	config: MasteryConfig,
	weaponType: WeaponType,
	hitCount: number?,
	masteryBonusMult: number?
): (boolean, MasteryState | string, number?)
	if not MasteryRules.isValidWeaponType(weaponType) then
		return false, "InvalidWeapon", nil
	end
	local dummyCfg = config.dummyLevels[state.dummyLevel]
	if dummyCfg == nil then
		return false, "UnknownDummyLevel", nil
	end

	local hits = hitCount
	if type(hits) ~= "number" or hits ~= hits or hits == math.huge or hits == -math.huge then
		hits = 1
	end
	hits = math.max(1, math.floor(hits :: number))

	local gain = dummyCfg.masteryPerHit * hits * safeMult(masteryBonusMult, 1)
	local nextState = cloneState(state)
	local updated = BigNumberRules.add(nextState.masteryByWeapon[weaponType] or 0, gain)
	nextState.masteryByWeapon[weaponType] = updated
	return true, nextState, updated
end

function MasteryRules.getDamageMultiplier(masteryValue: number, damagePctPerPoint: number?): number
	local pct = damagePctPerPoint or 1
	return 1 + (BigNumberRules.clamp(masteryValue) * pct / 100)
end

function MasteryRules.upgradeDummy(state: MasteryState, config: MasteryConfig): (boolean, MasteryState | string)
	local nextCfg = config.dummyLevels[state.dummyLevel + 1]
	if nextCfg == nil then
		return false, "MaxLevel"
	end
	if not (state.gold >= nextCfg.upgradeGoldCost) then
		return false, "InsufficientGold"
	end

	local nextState = cloneState(state)
	nextState.gold = BigNumberRules.sub(state.gold, nextCfg.upgradeGoldCost)
	nextState.dummyLevel = state.dummyLevel + 1
	return true, nextState
end

return MasteryRules
