--!strict
-- 1F Pen idle loop: egg queue, hatch rolls, gold accrual, pen upgrades, and best deploy.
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
	locked: boolean?,
}

export type IncubatingEgg = {
	uid: string,
	eggId: number,
	placedAt: number,
	hatchReadyAt: number,
	slotIndex: number?,
	rolledGradeId: number?,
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

export type PenLevelConfig = {
	upgradeGoldCost: number,
	penSlots: number,
	penGoldMult: number,
	penHatchSpeedMult: number,
	penPrefabName: string?,
}

export type PenConfig = {
	maxEggQueue: number,
	maxInventoryMonsters: number?,
	offlineCapSeconds: number,
	grades: { [number]: { penGoldMult: number, defaultRollWeight: number } },
	monsters: { [number]: { penGoldPerSec: number } },
	eggs: {
		[number]: {
			hatchSeconds: number,
			monsterWeights: { WeightedRollRules.WeightedEntry },
			gradeWeights: { WeightedRollRules.WeightedEntry },
			gradeId: number?,
		},
	},
	penLevels: { [number]: PenLevelConfig },
}

local function copyMonster(monster: MonsterInstance): MonsterInstance
	local copy: MonsterInstance = {
		uid = monster.uid,
		monsterId = monster.monsterId,
		gradeId = monster.gradeId,
	}
	if type(monster.locked) == "boolean" then
		copy.locked = monster.locked
	end
	return copy
end

local function cloneMonsters(monsters: { MonsterInstance }): { MonsterInstance }
	local copy: { MonsterInstance } = {}
	for _, monster in monsters do
		table.insert(copy, copyMonster(monster))
	end
	return copy
end

local function safeMult(value: number?, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value >= math.huge then
		return fallback
	end
	return value
end

local function invalidUid(uid: any): boolean
	return type(uid) ~= "string" or uid == ""
end

local function isRolledGradeId(value: any): boolean
	return type(value) == "number"
		and value == value
		and value % 1 == 0
		and value >= 1
		and value <= 5
		and value < math.huge
end

local function findMonster(monsters: { MonsterInstance }, uid: string): number?
	for index, monster in monsters do
		if monster.uid == uid then
			return index
		end
	end
	return nil
end

local function cloneEggs(eggs: { IncubatingEgg }): { IncubatingEgg }
	local copy: { IncubatingEgg } = {}
	for _, egg in eggs do
		local nextEgg: IncubatingEgg = {
			uid = egg.uid,
			eggId = egg.eggId,
			placedAt = egg.placedAt,
			hatchReadyAt = egg.hatchReadyAt,
		}
		if type(egg.slotIndex) == "number" then
			nextEgg.slotIndex = egg.slotIndex
		end
		if isRolledGradeId(egg.rolledGradeId) then
			nextEgg.rolledGradeId = egg.rolledGradeId
		end
		table.insert(copy, nextEgg)
	end
	return copy
end

local function slotLimit(maxEggQueue: number): number
	if type(maxEggQueue) ~= "number" or maxEggQueue ~= maxEggQueue or maxEggQueue < 1 or maxEggQueue >= math.huge then
		return 0
	end
	return math.floor(maxEggQueue)
end

local function inventoryLimit(maxInventory: number?): number?
	if
		type(maxInventory) ~= "number"
		or maxInventory ~= maxInventory
		or maxInventory < 1
		or maxInventory >= math.huge
	then
		return nil
	end
	return math.floor(maxInventory)
end

local function readSlot(slot: number?, limit: number): number?
	if type(slot) ~= "number" or slot ~= slot or slot % 1 ~= 0 or slot < 1 or slot > limit then
		return nil
	end
	return slot
end

-- Explicit slots are claimed first. Legacy nil slots then take their array index, or the lowest free index.
local function occupyEggSlots(eggs: { IncubatingEgg }, limit: number): { [number]: boolean }
	local occupied: { [number]: boolean } = {}
	if limit < 1 then
		return occupied
	end
	local legacy: { number } = {}
	for index, egg in eggs do
		local slot = readSlot(egg.slotIndex, limit)
		if slot ~= nil and occupied[slot] ~= true then
			occupied[slot] = true
		elseif egg.slotIndex == nil then
			table.insert(legacy, index)
		end
	end
	for _, index in legacy do
		local claim: number? = nil
		if index <= limit and occupied[index] ~= true then
			claim = index
		else
			for candidate = 1, limit do
				if occupied[candidate] ~= true then
					claim = candidate
					break
				end
			end
		end
		if claim ~= nil then
			occupied[claim] = true
		end
	end
	return occupied
end

function PenIdleRules.assignFreeSlotIndex(eggs: { IncubatingEgg }, maxEggQueue: number): number?
	local limit = slotLimit(maxEggQueue)
	local occupied = occupyEggSlots(eggs, limit)
	for candidate = 1, limit do
		if occupied[candidate] ~= true then
			return candidate
		end
	end
	return nil
end

function PenIdleRules.normalizeEggSlots(eggs: { IncubatingEgg }, maxEggQueue: number): { IncubatingEgg }
	local limit = slotLimit(maxEggQueue)
	local copy = cloneEggs(eggs)
	local occupied: { [number]: boolean } = {}
	for _, egg in copy do
		local slot = readSlot(egg.slotIndex, limit)
		if slot ~= nil and occupied[slot] ~= true then
			occupied[slot] = true
		end
	end
	for index, egg in copy do
		if egg.slotIndex == nil then
			local claim: number? = nil
			if index <= limit and occupied[index] ~= true then
				claim = index
			else
				for candidate = 1, limit do
					if occupied[candidate] ~= true then
						claim = candidate
						break
					end
				end
			end
			if claim ~= nil then
				egg.slotIndex = claim
				occupied[claim] = true
			end
		end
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
	now: number,
	rolledGradeId: number?
): (boolean, PenState | string)
	if #state.eggs >= config.maxEggQueue then
		return false, "EggQueueFull"
	end
	local freeSlot = PenIdleRules.assignFreeSlotIndex(state.eggs, config.maxEggQueue)
	if freeSlot == nil then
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
	if rolledGradeId ~= nil and not isRolledGradeId(rolledGradeId) then
		return false, "InvalidGradeId"
	end

	local speed = math.max(0.1, levelCfg.penHatchSpeedMult)
	local nextState = cloneState(state)
	local placedEgg: IncubatingEgg = {
		uid = eggUid,
		eggId = eggId,
		placedAt = now,
		hatchReadyAt = now + (eggCfg.hatchSeconds / speed),
		slotIndex = freeSlot,
	}
	if isRolledGradeId(rolledGradeId) then
		placedEgg.rolledGradeId = rolledGradeId
	end
	table.insert(nextState.eggs, placedEgg)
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
): (boolean, PenState | string, MonsterInstance?, number?)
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
		return false, "EggNotFound", nil, nil
	end
	if not PenIdleRules.canHatch(egg, now) then
		return false, "NotReady", nil, nil
	end

	local eggCfg = config.eggs[egg.eggId]
	if eggCfg == nil then
		return false, "UnknownEgg", nil, nil
	end
	local levelCfg = config.penLevels[state.penLevel]
	if levelCfg == nil then
		return false, "UnknownPenLevel", nil, nil
	end
	if destination ~= "Pen" and destination ~= "Inventory" then
		return false, "InvalidDestination", nil, nil
	end
	-- Capacity is checked before the roll so a full pen or storage does not consume rng.
	if destination == "Pen" and #state.deployedMonsters >= levelCfg.penSlots then
		return false, "PenFull", nil, nil
	end
	if destination == "Inventory" then
		local limit = inventoryLimit(config.maxInventoryMonsters)
		if limit ~= nil and #state.inventoryMonsters >= limit then
			return false, "MonsterInventoryFull", nil, nil
		end
	end

	local monsterId = WeightedRollRules.roll(eggCfg.monsterWeights, rng)
	-- Acquisition already rolled the beast grade. Legacy saves with no roll still use the sheet weights.
	local gradeId = if isRolledGradeId(egg.rolledGradeId)
		then egg.rolledGradeId :: number
		else WeightedRollRules.roll(eggCfg.gradeWeights, rng)
	local monster: MonsterInstance = {
		uid = monsterUid,
		monsterId = monsterId,
		gradeId = gradeId,
	}

	local hatchedSlot = egg.slotIndex
	local nextState = cloneState(state)
	table.remove(nextState.eggs, eggIndex)
	if destination == "Pen" then
		table.insert(nextState.deployedMonsters, monster)
	else
		table.insert(nextState.inventoryMonsters, monster)
	end
	return true, nextState, monster, hatchedSlot
end

function PenIdleRules.calculateGoldPerSec(state: PenState, config: PenConfig, goldBonusMult: number?): number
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
	return BigNumberRules.clamp(total * penMult * safeMult(goldBonusMult, 1))
end

function PenIdleRules.accrueGold(
	state: PenState,
	config: PenConfig,
	now: number,
	isOffline: boolean?,
	goldBonusMult: number?,
	offlineCapMult: number?
): (PenState, number)
	local elapsed = now - state.lastGoldTickAt
	if elapsed ~= elapsed then
		elapsed = 0
	end
	elapsed = math.max(0, elapsed)
	if isOffline == true then
		elapsed = math.min(elapsed, math.max(0, config.offlineCapSeconds * safeMult(offlineCapMult, 1)))
	end

	local earned = BigNumberRules.mul(PenIdleRules.calculateGoldPerSec(state, config, goldBonusMult), elapsed)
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

function PenIdleRules.getMonsterGoldPerSec(monster: MonsterInstance, config: PenConfig, penLevel: number?): number
	local monsterCfg = config.monsters[monster.monsterId]
	local gradeCfg = config.grades[monster.gradeId]
	if monsterCfg == nil or gradeCfg == nil then
		return 0
	end
	local gold = monsterCfg.penGoldPerSec * gradeCfg.penGoldMult
	if penLevel ~= nil then
		local levelCfg = config.penLevels[penLevel]
		local penMult = if levelCfg ~= nil then levelCfg.penGoldMult else 0
		gold *= penMult
	end
	return BigNumberRules.clamp(gold)
end

function PenIdleRules.deployMonster(
	state: PenState,
	config: PenConfig,
	monsterUid: string
): (boolean, PenState | string)
	if invalidUid(monsterUid) then
		return false, "InvalidUid"
	end
	local levelCfg = config.penLevels[state.penLevel]
	if levelCfg == nil then
		return false, "UnknownPenLevel"
	end
	local inventoryIndex = findMonster(state.inventoryMonsters, monsterUid)
	if inventoryIndex == nil then
		if findMonster(state.deployedMonsters, monsterUid) ~= nil then
			return false, "AlreadyDeployed"
		end
		return false, "MonsterNotFound"
	end
	if #state.deployedMonsters >= levelCfg.penSlots then
		return false, "PenFull"
	end

	local nextState = cloneState(state)
	local removed = table.remove(nextState.inventoryMonsters, inventoryIndex) :: MonsterInstance
	table.insert(nextState.deployedMonsters, removed)
	return true, nextState
end

function PenIdleRules.recallMonster(
	state: PenState,
	monsterUid: string,
	config: PenConfig?
): (boolean, PenState | string)
	if invalidUid(monsterUid) then
		return false, "InvalidUid"
	end
	local deployedIndex = findMonster(state.deployedMonsters, monsterUid)
	if deployedIndex == nil then
		if findMonster(state.inventoryMonsters, monsterUid) ~= nil then
			return false, "NotDeployed"
		end
		return false, "MonsterNotFound"
	end
	if config ~= nil then
		local limit = inventoryLimit(config.maxInventoryMonsters)
		if limit ~= nil and #state.inventoryMonsters >= limit then
			return false, "MonsterInventoryFull"
		end
	end

	local nextState = cloneState(state)
	local removed = table.remove(nextState.deployedMonsters, deployedIndex) :: MonsterInstance
	table.insert(nextState.inventoryMonsters, removed)
	return true, nextState
end

function PenIdleRules.swapMonster(
	state: PenState,
	deployedUid: string,
	inventoryUid: string
): (boolean, PenState | string)
	if invalidUid(deployedUid) or invalidUid(inventoryUid) then
		return false, "InvalidUid"
	end
	if deployedUid == inventoryUid then
		return false, "SameMonster"
	end
	local deployedIndex = findMonster(state.deployedMonsters, deployedUid)
	local inventoryIndex = findMonster(state.inventoryMonsters, inventoryUid)
	if deployedIndex == nil or inventoryIndex == nil then
		return false, "MonsterNotFound"
	end

	local nextState = cloneState(state)
	local deployedMonster = nextState.deployedMonsters[deployedIndex]
	local inventoryMonster = nextState.inventoryMonsters[inventoryIndex]
	nextState.deployedMonsters[deployedIndex] = inventoryMonster
	nextState.inventoryMonsters[inventoryIndex] = deployedMonster
	return true, nextState
end

function PenIdleRules.autoDeployBest(state: PenState, config: PenConfig): (boolean, PenState | string, boolean)
	local levelCfg = config.penLevels[state.penLevel]
	if levelCfg == nil then
		return false, "UnknownPenLevel", false
	end

	local owned: { MonsterInstance } = {}
	for _, monster in state.deployedMonsters do
		table.insert(owned, copyMonster(monster))
	end
	for _, monster in state.inventoryMonsters do
		table.insert(owned, copyMonster(monster))
	end
	table.sort(owned, function(a: MonsterInstance, b: MonsterInstance): boolean
		local goldA = PenIdleRules.getMonsterGoldPerSec(a, config)
		local goldB = PenIdleRules.getMonsterGoldPerSec(b, config)
		if goldA ~= goldB then
			return goldA > goldB
		end
		if a.gradeId ~= b.gradeId then
			return a.gradeId > b.gradeId
		end
		if a.monsterId ~= b.monsterId then
			return a.monsterId > b.monsterId
		end
		return a.uid < b.uid
	end)

	local deployCount = math.min(levelCfg.penSlots, #owned)
	if deployCount < 0 then
		deployCount = 0
	end
	local optimal: { [string]: boolean } = {}
	for index = 1, deployCount do
		optimal[owned[index].uid] = true
	end

	local changed = #state.deployedMonsters ~= deployCount
	if not changed then
		for _, monster in state.deployedMonsters do
			if optimal[monster.uid] ~= true then
				changed = true
				break
			end
		end
	end
	if not changed then
		return true, cloneState(state), false
	end

	local deployed: { MonsterInstance } = {}
	local inventory: { MonsterInstance } = {}
	for index, monster in owned do
		if index <= deployCount then
			table.insert(deployed, monster)
		else
			table.insert(inventory, monster)
		end
	end
	local nextState = cloneState(state)
	nextState.deployedMonsters = deployed
	nextState.inventoryMonsters = inventory
	return true, nextState, true
end

function PenIdleRules.deployBest(state: PenState, config: PenConfig): PenState
	local levelCfg = config.penLevels[state.penLevel]
	local slots = 0
	local rawSlots = if levelCfg ~= nil then levelCfg.penSlots else nil
	if type(rawSlots) == "number" and rawSlots == rawSlots and rawSlots >= 0 and rawSlots < math.huge then
		slots = math.floor(rawSlots)
	end

	local owned: { MonsterInstance } = {}
	for _, monster in state.deployedMonsters do
		table.insert(owned, copyMonster(monster))
	end
	for _, monster in state.inventoryMonsters do
		table.insert(owned, copyMonster(monster))
	end
	table.sort(owned, function(a: MonsterInstance, b: MonsterInstance): boolean
		local goldA = PenIdleRules.getMonsterGoldPerSec(a, config)
		local goldB = PenIdleRules.getMonsterGoldPerSec(b, config)
		if goldA ~= goldB then
			return goldA > goldB
		end
		if a.gradeId ~= b.gradeId then
			return a.gradeId > b.gradeId
		end
		return a.uid < b.uid
	end)

	local deployCount = math.min(slots, #owned)
	if deployCount < 0 then
		deployCount = 0
	end
	local deployed: { MonsterInstance } = {}
	local inventory: { MonsterInstance } = {}
	for index, monster in owned do
		if index <= deployCount then
			table.insert(deployed, monster)
		else
			table.insert(inventory, monster)
		end
	end

	local nextState = cloneState(state)
	nextState.deployedMonsters = deployed
	nextState.inventoryMonsters = inventory
	return nextState
end

function PenIdleRules.releaseMonster(
	state: PenState,
	monsterUid: string
): (boolean, PenState | string, MonsterInstance?)
	if invalidUid(monsterUid) then
		return false, "InvalidUid", nil
	end
	if findMonster(state.deployedMonsters, monsterUid) ~= nil then
		return false, "MonsterDeployed", nil
	end
	local inventoryIndex = findMonster(state.inventoryMonsters, monsterUid)
	if inventoryIndex == nil then
		return false, "MonsterNotFound", nil
	end

	local nextState = cloneState(state)
	local removed = table.remove(nextState.inventoryMonsters, inventoryIndex) :: MonsterInstance
	return true, nextState, removed
end

return PenIdleRules
