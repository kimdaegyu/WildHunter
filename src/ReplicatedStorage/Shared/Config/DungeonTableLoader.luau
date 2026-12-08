--!strict
-- Builds dungeon floor, monster, and boss-pattern configs from parsed sheet rows.
-- Pure Luau: callers pass rows. Missing consts fall back to the M5 defaults.

local loadModule = require :: any
local rulesFolder = if script then (script.Parent.Parent :: any).Rules else nil
local BossCombatFSM = if rulesFolder then require(rulesFolder.BossCombatFSM) else loadModule("../Rules/BossCombatFSM")
local DungeonSessionRules = if rulesFolder
	then require(rulesFolder.DungeonSessionRules)
	else loadModule("../Rules/DungeonSessionRules")

local DungeonTableLoader = {}

export type DungeonTablesInput = {
	consts: { { [string]: string } },
	dungeons: { { [string]: string } },
	monsters: { { [string]: string } },
	bossParts: { { [string]: string } },
	bossPatterns: { { [string]: string } },
}

export type MobSpawnEntry = {
	monsterId: number,
	count: number,
}

export type MatDropEntry = {
	itemId: number,
	minCount: number,
	maxCount: number,
	chance: number,
}

export type FloorConfig = {
	floor: number,
	nameKey: string,
	unlockHunterLv: number,
	originY: number,
	maxPlayers: number,
	mobPool: { MobSpawnEntry },
	mobRespawnSec: number,
	bossMonsterId: number,
	bossRespawnSec: number,
	hpMults: DungeonSessionRules.HpMultipliers,
}

export type MonsterConfig = {
	id: number,
	nameKey: string,
	isBoss: boolean,
	baseHp: number,
	baseDamage: number,
	hunterExp: number,
	stunThreshold: number,
	knockdownThreshold: number,
	eggDropId: number?,
	eggDropChance: number,
	matDrops: { MatDropEntry },
	prefabName: string,
}

export type LoadedDungeonData = {
	scaleDownDelaySec: number,
	dungeonSizeStuds: number,
	floorsByNumber: { [number]: FloorConfig },
	floorList: { FloorConfig },
	monstersById: { [number]: MonsterConfig },
	bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } },
	bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } },
}

local DEFAULT_CONSTS: { [string]: number } = {
	HpScaleDownDelaySec = 10,
	DungeonSizeStuds = 500,
}

local function readNumber(row: { [string]: string }, key: string): number?
	local raw = row[key]
	if type(raw) ~= "string" then
		return nil
	end
	local value = tonumber(raw)
	if value == nil or value ~= value or value >= math.huge or value <= -math.huge then
		return nil
	end
	return value
end

local function readText(row: { [string]: string }, key: string): string?
	local value = row[key]
	if type(value) ~= "string" or value == "" then
		return nil
	end
	return value
end

local function constValue(rows: { { [string]: string } }, key: string): number
	local fallback = DEFAULT_CONSTS[key]
	for _, row in rows do
		if row.Key == key then
			local value = readNumber(row, "Value")
			if value ~= nil then
				return value
			end
		end
	end
	return fallback
end

local function readBool(row: { [string]: string }, key: string): boolean
	local value = row[key]
	if type(value) ~= "string" then
		return false
	end
	local upper = string.upper(value)
	return upper == "TRUE" or upper == "1" or upper == "YES"
end

local function parseHitZone(value: string): BossCombatFSM.HitZone?
	if value == "Weak" or value == "Normal" or value == "Armored" then
		return value :: BossCombatFSM.HitZone
	end
	return nil
end

local function clampChance(value: number): number
	if value < 0 then
		return 0
	end
	if value > 1 then
		return 1
	end
	return value
end

local function parseMatDrops(raw: string?): { MatDropEntry }
	local entries: { MatDropEntry } = {}
	if type(raw) ~= "string" or raw == "" then
		return entries
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local idText, minText, maxText, chanceText = string.match(trimmed, "^(%d+):(%d+)%-(%d+):(%-?%d*%.?%d+)$")
			if idText ~= nil and minText ~= nil and maxText ~= nil and chanceText ~= nil then
				local itemId = tonumber(idText)
				local minCount = tonumber(minText)
				local maxCount = tonumber(maxText)
				local chance = tonumber(chanceText)
				if
					itemId ~= nil
					and minCount ~= nil
					and maxCount ~= nil
					and chance ~= nil
					and itemId > 0
					and minCount >= 1
					and maxCount >= minCount
					and chance == chance
					and chance < math.huge
					and chance > -math.huge
				then
					table.insert(entries, {
						itemId = itemId,
						minCount = minCount,
						maxCount = maxCount,
						chance = clampChance(chance),
					})
				end
			end
		end
	end
	return entries
end

local function parseMobPool(raw: string?): { MobSpawnEntry }
	local entries: { MobSpawnEntry } = {}
	if type(raw) ~= "string" or raw == "" then
		return entries
	end
	for segment in string.gmatch(raw, "[^;]+") do
		local trimmed = string.match(segment, "^%s*(.-)%s*$")
		if trimmed ~= nil and trimmed ~= "" then
			local idText, countText = string.match(trimmed, "^(%d+):(%d+)$")
			if idText ~= nil and countText ~= nil then
				local monsterId = tonumber(idText)
				local count = tonumber(countText)
				if monsterId ~= nil and count ~= nil and monsterId > 0 and count > 0 then
					table.insert(entries, {
						monsterId = monsterId,
						count = count,
					})
				end
			end
		end
	end
	return entries
end

local function appendList(groups: { [number]: { any } }, monsterId: number): { any }
	local list = groups[monsterId]
	if list == nil then
		list = {}
		groups[monsterId] = list
	end
	return list
end

function DungeonTableLoader.build(tables: DungeonTablesInput): LoadedDungeonData
	local scaleDownDelaySec = constValue(tables.consts, "HpScaleDownDelaySec")
	local dungeonSizeStuds = constValue(tables.consts, "DungeonSizeStuds")

	local monstersById: { [number]: MonsterConfig } = {}
	for _, row in tables.monsters do
		local id = readNumber(row, "Id")
		local nameKey = readText(row, "NameKey")
		local prefabName = readText(row, "PrefabName")
		local baseHp = readNumber(row, "BaseHP")
		local baseDamage = readNumber(row, "BaseDamage")
		local hunterExp = readNumber(row, "HunterExp")
		local stunThreshold = readNumber(row, "StunThreshold")
		local knockdownThreshold = readNumber(row, "KnockdownThreshold")
		if
			id ~= nil
			and nameKey ~= nil
			and prefabName ~= nil
			and baseHp ~= nil
			and baseDamage ~= nil
			and hunterExp ~= nil
			and stunThreshold ~= nil
			and knockdownThreshold ~= nil
		then
			local eggDropChance = readNumber(row, "EggDropChance")
			monstersById[id] = {
				id = id,
				nameKey = nameKey,
				isBoss = readBool(row, "IsBoss"),
				baseHp = baseHp,
				baseDamage = baseDamage,
				hunterExp = hunterExp,
				stunThreshold = stunThreshold,
				knockdownThreshold = knockdownThreshold,
				eggDropId = readNumber(row, "EggDropId"),
				eggDropChance = if eggDropChance ~= nil then eggDropChance else 0,
				matDrops = parseMatDrops(row.MatDrops),
				prefabName = prefabName,
			}
		end
	end

	local floorsByNumber: { [number]: FloorConfig } = {}
	for _, row in tables.dungeons do
		local floor = readNumber(row, "Floor")
		local nameKey = readText(row, "NameKey")
		local unlockHunterLv = readNumber(row, "UnlockHunterLv")
		local maxPlayers = readNumber(row, "MaxPlayers")
		local bossMonsterId = readNumber(row, "BossMonsterId")
		if floor ~= nil and nameKey ~= nil and unlockHunterLv ~= nil and maxPlayers ~= nil and bossMonsterId ~= nil then
			local originY = readNumber(row, "OriginY")
			local mobRespawnSec = readNumber(row, "MobRespawnSec")
			local bossRespawnSec = readNumber(row, "BossRespawnSec")
			local hp2 = readNumber(row, "HpMult2P")
			local hp3 = readNumber(row, "HpMult3P")
			local hp4 = readNumber(row, "HpMult4P")
			floorsByNumber[floor] = {
				floor = floor,
				nameKey = nameKey,
				unlockHunterLv = unlockHunterLv,
				originY = if originY ~= nil then originY else -dungeonSizeStuds * floor,
				maxPlayers = maxPlayers,
				mobPool = parseMobPool(row.MobPool),
				mobRespawnSec = if mobRespawnSec ~= nil then mobRespawnSec else 0,
				bossMonsterId = bossMonsterId,
				bossRespawnSec = if bossRespawnSec ~= nil then bossRespawnSec else 0,
				hpMults = {
					[1] = 1,
					[2] = if hp2 ~= nil then hp2 else 1,
					[3] = if hp3 ~= nil then hp3 else 1,
					[4] = if hp4 ~= nil then hp4 else 1,
				},
			}
		end
	end

	local floorList: { FloorConfig } = {}
	for _, floorCfg in floorsByNumber do
		table.insert(floorList, floorCfg)
	end
	table.sort(floorList, function(a: FloorConfig, b: FloorConfig): boolean
		return a.floor < b.floor
	end)

	local bossPartsByMonsterId: { [number]: { BossCombatFSM.BossPartConfig } } = {}
	for _, row in tables.bossParts do
		local monsterId = readNumber(row, "MonsterId")
		local breakPartId = readText(row, "BreakPartId")
		local hitZone = if type(row.HitZone) == "string" then parseHitZone(row.HitZone) else nil
		local hitZoneMult = readNumber(row, "HitZoneMult")
		local breakThresholdRatio = readNumber(row, "BreakThresholdRatio")
		local breakRewardItemId = readNumber(row, "BreakRewardItemId")
		local breakRewardCount = readNumber(row, "BreakRewardCount")
		if
			monsterId ~= nil
			and breakPartId ~= nil
			and hitZone ~= nil
			and hitZoneMult ~= nil
			and breakThresholdRatio ~= nil
			and breakRewardItemId ~= nil
			and breakRewardCount ~= nil
		then
			local list = appendList(bossPartsByMonsterId, monsterId)
			table.insert(list, {
				breakPartId = breakPartId,
				hitZone = hitZone,
				hitZoneMult = hitZoneMult,
				breakThresholdRatio = breakThresholdRatio,
				breakRewardItemId = breakRewardItemId,
				breakRewardCount = breakRewardCount,
			})
		end
	end

	local bossPatternsByMonsterId: { [number]: { BossCombatFSM.BossPatternConfig } } = {}
	for _, row in tables.bossPatterns do
		local id = readNumber(row, "Id")
		local monsterId = readNumber(row, "MonsterId")
		local patternCode = readText(row, "PatternCode")
		local weight = readNumber(row, "Weight")
		local minRange = readNumber(row, "MinRange")
		local maxRange = readNumber(row, "MaxRange")
		local telegraphSec = readNumber(row, "TelegraphSec")
		local hitStartSec = readNumber(row, "HitStartSec")
		local hitEndSec = readNumber(row, "HitEndSec")
		local recoveryEndSec = readNumber(row, "RecoveryEndSec")
		local damageMult = readNumber(row, "DamageMult")
		local targetThreatWeight = readNumber(row, "TargetThreatWeight")
		local targetDistWeight = readNumber(row, "TargetDistWeight")
		local animClipName = row.AnimClipName
		if
			id ~= nil
			and monsterId ~= nil
			and patternCode ~= nil
			and weight ~= nil
			and minRange ~= nil
			and maxRange ~= nil
			and telegraphSec ~= nil
			and hitStartSec ~= nil
			and hitEndSec ~= nil
			and recoveryEndSec ~= nil
			and damageMult ~= nil
			and targetThreatWeight ~= nil
			and targetDistWeight ~= nil
			and type(animClipName) == "string"
		then
			local list = appendList(bossPatternsByMonsterId, monsterId)
			table.insert(list, {
				id = id,
				patternCode = patternCode,
				weight = weight,
				minRange = minRange,
				maxRange = maxRange,
				telegraphSec = telegraphSec,
				hitStartSec = hitStartSec,
				hitEndSec = hitEndSec,
				recoveryEndSec = recoveryEndSec,
				damageMult = damageMult,
				targetThreatWeight = targetThreatWeight,
				targetDistWeight = targetDistWeight,
				animClipName = animClipName,
			})
		end
	end

	return {
		scaleDownDelaySec = scaleDownDelaySec,
		dungeonSizeStuds = dungeonSizeStuds,
		floorsByNumber = floorsByNumber,
		floorList = floorList,
		monstersById = monstersById,
		bossPartsByMonsterId = bossPartsByMonsterId :: { [number]: { BossCombatFSM.BossPartConfig } },
		bossPatternsByMonsterId = bossPatternsByMonsterId :: { [number]: { BossCombatFSM.BossPatternConfig } },
	}
end

return DungeonTableLoader
