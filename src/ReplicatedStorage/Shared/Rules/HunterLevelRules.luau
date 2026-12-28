--!strict
-- Hunter level EXP, skill-point rewards, and unlock checks.
-- Every transition returns a new state table and does not mutate the caller's state.
-- Leftover EXP stays on `hunterExp` when the next level row is missing, and is kept non-negative.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local HunterLevelRules = {}

HunterLevelRules.MILESTONE_LEVELS = {
	[5] = true,
	[10] = true,
	[15] = true,
	[30] = true,
	[50] = true,
	[75] = true,
	[99] = true,
}

export type HunterLevelConfig = {
	level: number,
	requiredExp: number,
	baseHP: number,
	baseDamage: number,
	skillPointsReward: number,
}

export type HunterProgressState = {
	hunterLevel: number,
	hunterExp: number,
	skillPoints: number,
}

export type ExpGainResult = {
	state: HunterProgressState,
	levelsGained: number,
	skillPointsGained: number,
}

local MAX_LEVEL_STEPS = 10000
local MILESTONE_ORDER = { 5, 10, 15, 30, 50, 75, 99 }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function copyState(state: HunterProgressState): HunterProgressState
	return {
		hunterLevel = state.hunterLevel,
		hunterExp = state.hunterExp,
		skillPoints = state.skillPoints,
	}
end

function HunterLevelRules.addExp(
	state: HunterProgressState,
	levelsById: { [number]: HunterLevelConfig },
	gainedExp: number
): ExpGainResult
	if not isFiniteNumber(gainedExp) or gainedExp <= 0 then
		return {
			state = copyState(state),
			levelsGained = 0,
			skillPointsGained = 0,
		}
	end

	local level = state.hunterLevel
	local exp = state.hunterExp
	local points = state.skillPoints
	if not isFiniteNumber(level) then
		level = 1
	end
	exp = BigNumberRules.clamp(exp)
	if not isFiniteNumber(points) then
		points = 0
	end

	exp = BigNumberRules.add(exp, gainedExp)
	local levelsGained = 0
	local skillPointsGained = 0

	while levelsGained < MAX_LEVEL_STEPS do
		local currentCfg = levelsById[level]
		local nextCfg = levelsById[level + 1]
		if currentCfg == nil or nextCfg == nil then
			break
		end
		local required = currentCfg.requiredExp
		if not isFiniteNumber(required) or required <= 0 or exp < required then
			break
		end
		if not isFiniteNumber(exp) then
			exp = 0
			break
		end
		exp = BigNumberRules.sub(exp, required)
		level += 1
		levelsGained += 1
		local reward = nextCfg.skillPointsReward
		if isFiniteNumber(reward) then
			points += reward
			skillPointsGained += reward
		end
	end

	exp = BigNumberRules.clamp(exp)

	return {
		state = {
			hunterLevel = level,
			hunterExp = exp,
			skillPoints = points,
		},
		levelsGained = levelsGained,
		skillPointsGained = skillPointsGained,
	}
end

function HunterLevelRules.collectReachedMilestones(oldLevel: number, newLevel: number): { number }
	local reached: { number } = {}
	local fromLevel = if isFiniteNumber(oldLevel) then oldLevel else 1
	local toLevel = if isFiniteNumber(newLevel) then newLevel else fromLevel
	for _, milestone in MILESTONE_ORDER do
		if fromLevel < milestone and milestone <= toLevel then
			table.insert(reached, milestone)
		end
	end
	return reached
end

function HunterLevelRules.getTotalEarnedSkillPoints(
	hunterLevel: number,
	levelsById: { [number]: HunterLevelConfig }
): number
	local level = hunterLevel
	if not isFiniteNumber(level) then
		level = 1
	end
	level = math.floor(level)
	if level < 1 then
		level = 1
	end
	local total = 0
	for current = 1, level do
		local row = levelsById[current]
		if row == nil then
			break
		end
		local reward = row.skillPointsReward
		if not isFiniteNumber(reward) then
			break
		end
		total += reward
	end
	return total
end

function HunterLevelRules.getBaseStats(
	hunterLevel: number,
	levelsById: { [number]: HunterLevelConfig }
): (number, number)
	local config = levelsById[hunterLevel]
	if config == nil then
		config = levelsById[1]
	end
	if config == nil then
		return 0, 0
	end
	return config.baseHP, config.baseDamage
end

function HunterLevelRules.getBaseStatDelta(
	oldLevel: number,
	newLevel: number,
	levelsById: { [number]: HunterLevelConfig }
): (number, number)
	local fromLv = if isFiniteNumber(oldLevel) then math.max(1, math.floor(oldLevel)) else 1
	local toLv = if isFiniteNumber(newLevel) then math.max(fromLv, math.floor(newLevel)) else fromLv
	if toLv <= fromLv then
		return 0, 0
	end
	local oldHp, oldDamage = HunterLevelRules.getBaseStats(fromLv, levelsById)
	local newHp, newDamage = HunterLevelRules.getBaseStats(toLv, levelsById)
	return math.max(0, newHp - oldHp), math.max(0, newDamage - oldDamage)
end

function HunterLevelRules.isUnlocked(hunterLevel: number, requiredLevel: number): boolean
	return hunterLevel >= math.max(1, requiredLevel)
end

return HunterLevelRules
