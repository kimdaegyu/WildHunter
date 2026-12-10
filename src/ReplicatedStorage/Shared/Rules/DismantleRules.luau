--!strict
-- Monster and equipment dismantle refunds.
-- Deployed and locked monsters are never removed. Caller tables are never mutated.

local loadModule = require :: any
local BigNumberRules = if script then require((script.Parent :: any).BigNumberRules) else loadModule("./BigNumberRules")

local DismantleRules = {}

export type MaterialRefund = {
	itemId: number,
	count: number,
}

export type MonsterDismantleConfig = {
	monsterDismantleGoldSec: number,
	grades: { [number]: { penGoldMult: number } },
	monsters: { [number]: { penGoldPerSec: number } },
}

export type EquipDismantleConfig = {
	goldRatio: number,
	matRatio: number,
	accessoryBaseGold: number,
	grades: { [number]: { equipStatMult: number } },
}

export type MonsterDismantleResult = {
	remainingInventory: { any },
	dismantledUids: { string },
	goldGained: number,
	skippedCount: number,
}

local function isSafeNonNegative(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function isMaxGrade(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= 1 and value <= 5
end

local function configRejected(config: any): boolean
	return type(config) ~= "table"
		or not isSafeNonNegative(config.monsterDismantleGoldSec)
		or type(config.grades) ~= "table"
		or type(config.monsters) ~= "table"
end

local function copyMonster(monster: any): any
	local copy = {
		uid = monster.uid,
		monsterId = monster.monsterId,
		gradeId = monster.gradeId,
	}
	if type(monster.locked) == "boolean" then
		copy.locked = monster.locked
	end
	return copy
end

local function cloneMonsters(list: any): { any }
	local copy: { any } = {}
	if type(list) ~= "table" then
		return copy
	end
	for _, monster in list do
		if type(monster) == "table" then
			table.insert(copy, copyMonster(monster))
		end
	end
	return copy
end

local function deployedUidSet(deployedMonsters: any): { [string]: boolean }
	local deployed: { [string]: boolean } = {}
	if type(deployedMonsters) ~= "table" then
		return deployed
	end
	for _, monster in deployedMonsters do
		if type(monster) == "table" and type(monster.uid) == "string" then
			deployed[monster.uid] = true
		end
	end
	return deployed
end

local function emptyResult(list: any, skippedCount: number): MonsterDismantleResult
	return {
		remainingInventory = cloneMonsters(list),
		dismantledUids = {},
		goldGained = 0,
		skippedCount = skippedCount,
	}
end

local function findUid(list: { any }, uid: string): number?
	for index, monster in list do
		if type(monster) == "table" and monster.uid == uid then
			return index
		end
	end
	return nil
end

function DismantleRules.computeMonsterRefundGold(
	monsterId: number,
	gradeId: number,
	config: MonsterDismantleConfig
): number
	if configRejected(config) then
		return 0
	end
	local monsterCfg = config.monsters[monsterId]
	local gradeCfg = config.grades[gradeId]
	if type(monsterCfg) ~= "table" or type(gradeCfg) ~= "table" then
		return 0
	end
	if not isSafeNonNegative(monsterCfg.penGoldPerSec) or not isSafeNonNegative(gradeCfg.penGoldMult) then
		return 0
	end
	local raw = monsterCfg.penGoldPerSec * gradeCfg.penGoldMult * config.monsterDismantleGoldSec
	return BigNumberRules.clamp(raw)
end

function DismantleRules.dismantleMonsters(
	inventoryMonsters: { any },
	deployedMonsters: { any },
	targetUids: { string },
	config: MonsterDismantleConfig
): (boolean, MonsterDismantleResult, string?)
	if configRejected(config) then
		return false, emptyResult(inventoryMonsters, 0), "InvalidConfig"
	end

	local deployed = deployedUidSet(deployedMonsters)
	local remaining = cloneMonsters(inventoryMonsters)
	local dismantledUids: { string } = {}
	local goldGained = 0
	local skippedCount = 0
	local seen: { [string]: boolean } = {}
	if type(targetUids) == "table" then
		for _, uid in targetUids do
			if type(uid) ~= "string" or uid == "" then
				skippedCount += 1
			elseif seen[uid] ~= true then
				seen[uid] = true
				local index = findUid(remaining, uid)
				local monster = if index ~= nil then remaining[index] else nil
				local blocked = monster == nil or monster.locked == true or deployed[uid] == true
				if blocked or index == nil or monster == nil then
					skippedCount += 1
				else
					local refund = DismantleRules.computeMonsterRefundGold(monster.monsterId, monster.gradeId, config)
					goldGained = BigNumberRules.add(goldGained, refund)
					table.insert(dismantledUids, uid)
					table.remove(remaining, index)
				end
			end
		end
	end

	if #dismantledUids == 0 then
		return false,
			{
				remainingInventory = remaining,
				dismantledUids = {},
				goldGained = 0,
				skippedCount = skippedCount,
			},
			"NothingToDismantle"
	end
	return true,
		{
			remainingInventory = remaining,
			dismantledUids = dismantledUids,
			goldGained = goldGained,
			skippedCount = skippedCount,
		},
		nil
end

function DismantleRules.dismantleMonstersByMaxGrade(
	inventoryMonsters: { any },
	deployedMonsters: { any },
	maxGradeId: number,
	config: MonsterDismantleConfig
): (boolean, MonsterDismantleResult, string?)
	if configRejected(config) then
		return false, emptyResult(inventoryMonsters, 0), "InvalidConfig"
	end
	if not isMaxGrade(maxGradeId) then
		return false, emptyResult(inventoryMonsters, 0), "InvalidMaxGrade"
	end

	local targets: { string } = {}
	local seen: { [string]: boolean } = {}
	if type(inventoryMonsters) == "table" then
		for _, monster in inventoryMonsters do
			local gradeId = if type(monster) == "table" then monster.gradeId else nil
			local uid = if type(monster) == "table" then monster.uid else nil
			if
				type(uid) == "string"
				and uid ~= ""
				and type(gradeId) == "number"
				and gradeId == gradeId
				and gradeId <= maxGradeId
				and seen[uid] ~= true
			then
				seen[uid] = true
				table.insert(targets, uid)
			end
		end
	end
	return DismantleRules.dismantleMonsters(inventoryMonsters, deployedMonsters, targets, config)
end

local function ratiosRejected(config: any): boolean
	return type(config) ~= "table" or not isSafeNonNegative(config.goldRatio) or not isSafeNonNegative(config.matRatio)
end

function DismantleRules.computeCraftedEquipRefund(
	craftGold: number,
	craftMats: { MaterialRefund },
	config: EquipDismantleConfig
): (number, { MaterialRefund })
	if ratiosRejected(config) or not isSafeNonNegative(craftGold) then
		return 0, {}
	end
	local gold = BigNumberRules.clamp(math.floor(craftGold * config.goldRatio))
	local refunds: { MaterialRefund } = {}
	if type(craftMats) == "table" then
		for _, mat in craftMats do
			if type(mat) == "table" and isSafeNonNegative(mat.count) and type(mat.itemId) == "number" then
				local rawCount = mat.count * config.matRatio
				if type(rawCount) == "number" and rawCount == rawCount and rawCount < math.huge then
					local floored = math.floor(rawCount)
					if floored > 0 then
						table.insert(refunds, {
							itemId = mat.itemId,
							count = floored,
						})
					end
				end
			end
		end
	end
	return gold, refunds
end

function DismantleRules.computeAccessoryRefundGold(
	gradeId: number,
	floorTier: number,
	config: EquipDismantleConfig
): number
	if type(config) ~= "table" or type(config.grades) ~= "table" or not isSafeNonNegative(config.accessoryBaseGold) then
		return 0
	end
	local gradeCfg = config.grades[gradeId]
	if type(gradeCfg) ~= "table" or not isSafeNonNegative(gradeCfg.equipStatMult) then
		return 0
	end
	if type(floorTier) ~= "number" or floorTier ~= floorTier or floorTier == math.huge or floorTier == -math.huge then
		return 0
	end
	local tier = math.max(1, floorTier)
	local raw = config.accessoryBaseGold * gradeCfg.equipStatMult * tier
	return BigNumberRules.clamp(math.floor(raw))
end

return DismantleRules
