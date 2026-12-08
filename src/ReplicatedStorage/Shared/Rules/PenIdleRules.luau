--!strict
-- 1F Pen idle loop: egg queue, hatch rolls, gold accrual, and pen upgrades.
-- Every transition returns a new state table and does not mutate the caller's tables.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")
local WeightedRollRules = if script
	then require((script.Parent :: any).WeightedRollRules)
	else loadModule("./WeightedRollRules")

local PenIdleRules = {}

export type MonsterInstance = {
	uid: string,
	monsterId: number,
	gradeId: number,
}

export type IncubatingEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
}

export type PenState = {
	penLevel: number,
	gold: number,
	eggs: { IncubatingEgg },
	deployedMonsters: { MonsterInstance },
	inventoryMonsters: { MonsterInstance },
	lastGoldTickAt: number,
}

export type HatchDestination = "Pen" | "Inventory"

export type PenConfig = {
	maxEggQueue: number,
	offlineCapSeconds: number,
	grades: { [number]: { penGoldMult: number, defaultRollWeight: number } },
	monsters: { [number]: { penGoldPerSec: number } },
	eggs: {
		[number]: {
			hatchSeconds: number,
			monsterWeights: { WeightedRollRules.WeightedEntry },
			gradeWeights: { WeightedRollRules.WeightedEntry },
		},
	},
	penLevels: {
		[number]: {
			upgradeGoldCost: number,
			penSlots: number,
			penGoldMult: number,
			penHatchSpeedMult: number,
		},
	},
}

local function cloneMonsters(monsters: { MonsterInstance }): { MonsterInstance }
	local copy: { MonsterInstance } = {}
	for _, monster in monsters do
		table.insert(copy, {
			uid = monster.uid,
			monsterId = monster.monsterId,
			gradeId = monster.gradeId,
		})
	end
	return copy
end

local function cloneEggs(eggs: { IncubatingEgg }): { IncubatingEgg }
	local copy: { IncubatingEgg } = {}
	for _, egg in eggs do
		table.insert(copy, {
			uid = egg.uid,
			eggId = egg.eggId,
			placedAt = egg.placedAt,
			hatchReadyAt = egg.hatchReadyAt,
		})
	end
	return copy
end

local function cloneState(state: PenState): PenState
	return {
		penLevel = state.penLevel,
		gold = state.gold,
		eggs = cloneEggs(state.eggs),
		deployedMonsters = cloneMonsters(state.deployedMonsters),
		inventoryMonsters = cloneMonsters(state.inventoryMonsters),
		lastGoldTickAt = state.lastGoldTickAt,
	}
end

function PenIdleRules.placeEgg(
	state: PenState,
	config: PenConfig,
	eggId: number,
	eggUid: string,
	now: number
): (boolean, PenState | string)
	if #state.eggs >= config.maxEggQueue then
		return false, "EggQueueFull"
	end
	local eggCfg = config.eggs[eggId]
	if eggCfg == nil then
		return false, "UnknownEgg"
	end
	local levelCfg = config.penLevels[state.penLevel]
	if levelCfg == nil then
		return false, "UnknownPenLevel"
	end

	local speed = math.max(0.1, levelCfg.penHatchSpeedMult)
	local nextState = cloneState(state)
	table.insert(nextState.eggs, {
		uid = eggUid,
		eggId = eggId,
		placedAt = now,
		hatchReadyAt = now + (eggCfg.hatchSeconds / speed),
	})
	return true, nextState
end

function PenIdleRules.canHatch(egg: IncubatingEgg, now: number): boolean
	return now >= egg.hatchReadyAt
end

function PenIdleRules.hatchEgg(
	state: PenState,
	config: PenConfig,
	eggUid: string,
	destination: HatchDestination,
	monsterUid: string,
	now: number,
	rng: () -> number
): (boolean, PenState | string, MonsterInstance?)
	local egg: IncubatingEgg? = nil
	local eggIndex: number? = nil
	for index, candidate in state.eggs do
		if candidate.uid == eggUid then
			egg = candidate
			eggIndex = index
			break
		end
	end
	if egg == nil or eggIndex == nil then
		return false, "EggNotFound", nil
	end
	if not PenIdleRules.canHatch(egg, now) then
		return false, "NotReady", nil
	end

	local eggCfg = config.eggs[egg.eggId]
	if eggCfg == nil then
		return false, "UnknownEgg", nil
	end
	local levelCfg = config.penLevels[state.penLevel]
	if levelCfg == nil then
		return false, "UnknownPenLevel", nil
	end
	if destination ~= "Pen" and destination ~= "Inventory" then
		return false, "InvalidDestination", nil
	end
	-- Capacity is checked before the roll so a full pen does not consume rng.
	if destination == "Pen" and #state.deployedMonsters >= levelCfg.penSlots then
		return false, "PenFull", nil
	end

	local monsterId = WeightedRollRules.roll(eggCfg.monsterWeights, rng)
	local gradeId = WeightedRollRules.roll(eggCfg.gradeWeights, rng)
	local monster: MonsterInstance = {
		uid = monsterUid,
		monsterId = monsterId,
		gradeId = gradeId,
	}

	local nextState = cloneState(state)
	table.remove(nextState.eggs, eggIndex)
	if destination == "Pen" then
		table.insert(nextState.deployedMonsters, monster)
	else
		table.insert(nextState.inventoryMonsters, monster)
	end
	return true, nextState, monster
end

function PenIdleRules.calculateGoldPerSec(state: PenState, config: PenConfig): number
	local total = 0
	for _, monster in state.deployedMonsters do
		local monsterCfg = config.monsters[monster.monsterId]
		local gradeCfg = config.grades[monster.gradeId]
		if monsterCfg ~= nil and gradeCfg ~= nil then
			total += monsterCfg.penGoldPerSec * gradeCfg.penGoldMult
		end
	end
	local levelCfg = config.penLevels[state.penLevel]
	local penMult = if levelCfg ~= nil then levelCfg.penGoldMult else 0
	return BigNumberRules.clamp(total * penMult)
end

function PenIdleRules.accrueGold(
	state: PenState,
	config: PenConfig,
	now: number,
	isOffline: boolean?
): (PenState, number)
	local elapsed = now - state.lastGoldTickAt
	if elapsed ~= elapsed then
		elapsed = 0
	end
	elapsed = math.max(0, elapsed)
	if isOffline == true then
		elapsed = math.min(elapsed, math.max(0, config.offlineCapSeconds))
	end

	local earned = BigNumberRules.mul(PenIdleRules.calculateGoldPerSec(state, config), elapsed)
	local nextState = cloneState(state)
	nextState.gold = BigNumberRules.add(state.gold, earned)
	nextState.lastGoldTickAt = now
	return nextState, earned
end

function PenIdleRules.upgradePen(state: PenState, config: PenConfig): (boolean, PenState | string)
	local nextCfg = config.penLevels[state.penLevel + 1]
	if nextCfg == nil then
		return false, "MaxLevel"
	end
	if not (state.gold >= nextCfg.upgradeGoldCost) then
		return false, "InsufficientGold"
	end

	local nextState = cloneState(state)
	nextState.gold = BigNumberRules.sub(state.gold, nextCfg.upgradeGoldCost)
	nextState.penLevel = state.penLevel + 1
	return true, nextState
end

return PenIdleRules
